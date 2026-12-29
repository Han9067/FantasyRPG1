extends RefCounted

const Records := preload("res://scripts/social_records.gd")
const Muster := preload("res://scripts/raid_muster.gd")
const LIMIT := Records.PARTY_LIMIT
const THRESHOLDS := [0, 10, 30, 50, 70, 90]
const STAGES := ["낯선 사이", "지인", "친근함", "친구", "신뢰", "깊은 신뢰"]
const REDUCTIONS := [0, 0, 2, 5, 8, 10]


func _stage(value: int) -> int:
	var index := THRESHOLDS.size() - 1
	while index > 0 and value < THRESHOLDS[index]:
		index -= 1
	return index


func label(value: int) -> String:
	return STAGES[_stage(value)]


func score(id: String) -> int:
	return Records.score(Game.player, id)


# Do not retain references across save slots. Older rosters need not be in serial order.
func person(id: String) -> Dictionary:
	if id.begins_with("adventurer_"):
		var roster: Array = Game.player.get("randomNpcs", [])
		var index := int(id.trim_prefix("adventurer_")) - 1
		if index >= 0 and index < roster.size() and roster[index].id == id:
			return _resident(roster[index])
		for npc: Dictionary in roster:
			if npc.id == id:
				return _resident(npc)
	else:
		for npc: Dictionary in Game.data.npcs:
			if npc.id == id:
				return _resident(npc)
	return {}


# A parted companion stays in the town where the party separated. Do not
# change the shared catalog or the generated roster's initial census.
func _resident(npc: Dictionary) -> Dictionary:
	npc = Game.gear.resolve(npc)
	var town := int(Game.player.get("npcCities", {}).get(npc.id, npc.city))
	if town == int(npc.city):
		return npc
	var copy := npc.duplicate()
	copy.city = town
	return copy


func _members() -> Array:
	var party: Variant = Game.player.get("party")
	return party.members if party is Dictionary and party.get("members") is Array else []


# Slot indexes are meaningful in old raid registrations. Keep the raw entry
# even when its name can no longer be matched to a catalog or generated NPC.
func _member_id(entry: Variant) -> String:
	if entry is Dictionary and not entry.get("id", "").is_empty():
		return entry.id
	var name: String = entry.get("name", "") if entry is Dictionary else str(entry)
	for npc: Dictionary in Game.data.npcs + Game.player.get("randomNpcs", []):
		if npc.name == name:
			return npc.id
	return ""


func human_ids() -> Array:
	var ids := []
	for entry: Variant in _members():
		var id := _member_id(entry)
		if not id.is_empty():
			ids.append(id)
	return ids


func member_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var members := _members()
	for i in members.size():
		var entry: Variant = members[i]
		var id := _member_id(entry)
		var npc := person(id)
		var name: String = entry.get("name", id) if entry is Dictionary else str(entry)
		if not npc.is_empty():
			npc = npc.duplicate()
			npc.city = Game.player.city
			name = npc.name
		rows.append({"index":i, "entry":entry, "id":id, "name":name, "npc":npc})
	return rows


func pets(id := "player") -> Array:
	if id == "player":
		return Game.player.get("companions", [])
	return Game.player.get("npcCompanions", {}).get(id, [])


func joined(id: String) -> bool:
	return id in human_ids()


func contacts(id: String) -> Array:
	var bonds := Records.contacts(Game.player, id)
	var rows := []
	var companions := human_ids()
	for other: String in bonds:
		var npc := person(other)
		if npc.is_empty():
			continue
		if other in companions:
			npc = npc.duplicate()
			npc.city = Game.player.city
		rows.append({"npc":npc, "label":label(bonds[other])})
	rows.sort_custom(func(a, b):
		if bonds[a.npc.id] != bonds[b.npc.id]:
			return bonds[a.npc.id] > bonds[b.npc.id]
		return a.npc.name < b.npc.name if a.npc.name != b.npc.name else a.npc.id < b.npc.id)
	return rows


func can_talk(candidate: Dictionary) -> bool:
	var npc := person(candidate.get("id", ""))
	return not npc.is_empty() and Muster._fit(npc) and (npc.city == Game.player.city or joined(npc.id))


func talk(candidate: Dictionary) -> Dictionary:
	if not can_talk(candidate):
		return {"ok":false, "reason":"현재 대화할 수 없는 모험가입니다.", "gain":0}
	var id: String = candidate.id
	var first := int(Game.player.npcAffinity.get(id, {}).get("lastTalkDay", -1)) < 0
	var gain := Records.talk(Game.player, id)
	return {"ok":true, "reason":"", "gain":gain, "score":score(id), "first":first}


func manage_block(in_city: bool) -> String:
	if not in_city or Game.city(Game.player.get("city", 0)).is_empty():
		return "동료 관리는 도시에서만 가능합니다."
	var raid: Dictionary = Game.raid.state
	if raid.get("joined", false) and raid.status in ["open", "standby"]:
		return "레이드에 참가한 동안은 일행을 변경할 수 없습니다."
	return ""


# Some old party entries hold the only copy of an adventurer's wounds.
# Freeze them before changing maxima or removing the entry from the roster.
func meters(id: String, maximum: Dictionary, entry: Variant = null) -> Dictionary:
	var saved: Dictionary = Game.player.get("npcResources", {}).get(id, {})
	if saved.is_empty() and entry == null:
		for member: Variant in _members():
			if member is Dictionary and _member_id(member) == id:
				entry = member
				break
	var current := {}
	for key in ["hp", "sp", "mp"]:
		var fallback: Variant = entry.get(key, maximum[key]) if entry is Dictionary else maximum[key]
		var value: Variant = saved.get(key, fallback)
		current[key] = clampf(value, 0.0, maximum[key]) if Game._number(value) else maximum[key]
	return current


func dismiss(index: int, entry: Variant, in_city: bool) -> bool:
	var members := _members()
	if not manage_block(in_city).is_empty() or index < 0 or index >= members.size():
		return false
	if not is_same(members[index], entry):
		return false
	var row := member_rows()[index]
	if Game.loot.owes(row.id) or not Game.gear.return_loans(row.id):
		return false
	if entry is Dictionary and not row.npc.is_empty() and not Game.player.get("npcResources", {}).has(row.id):
		if entry.has("hp") or entry.has("sp") or entry.has("mp"):
			Game.store_npc_resources(row.id, meters(row.id, Game.npc_stats(row.npc), entry))
	if Game.loot.recipient() == row.id:
		Game.loot.choose("player")
	Game.raid.keep_expired_roster()
	if not row.npc.is_empty():
		Game.player.get_or_add("npcCities", {})[row.id] = int(Game.player.city)
	members.remove_at(index)
	Game.personal_notice_changed.emit("character")
	Game.add_activity("guild", "동료와 헤어짐", "%s · %s" % [Game.city(Game.player.city).name, row.name])
	return true


# Identical species, names and health are common. Recheck object identity and
# owner rather than removing a matching dictionary or trusting a stale index.
func release_pet(index: int, entry: Dictionary, in_city: bool) -> bool:
	var roster := pets()
	if not manage_block(in_city).is_empty() or index < 0 or index >= roster.size():
		return false
	if not is_same(roster[index], entry):
		return false
	Game.raid.keep_expired_roster()
	roster.remove_at(index)
	Game.personal_notice_changed.emit("companions")
	var kind: Dictionary = Game.data.monsters.get(entry.get("kind", ""), {})
	var name: String = entry.get("name", kind.get("name", "몬스터"))
	Game.add_activity("explore", "몬스터 풀어주기", "%s · %s" % [Game.city(Game.player.city).name, name])
	return true


# One decision for filtering, the detail view and confirmation. A relationship
# affects only the affinity requirement, never the other eligibility gates.
func offer(candidate: Dictionary) -> Dictionary:
	var id: String = candidate.get("id", "")
	var npc := person(id)
	var companions := human_ids()
	var result := {"ok":false, "reason":"", "joined":id in companions, "count":1 + _members().size(),
		"score":score(id), "base":0, "required":0, "discount":0, "friend":{}, "stage":""}
	if npc.is_empty():
		result.reason = "모험가 정보를 찾을 수 없습니다."
		return result
	var gap := int(npc.level) - Game.level()
	var base := 5 if gap <= 10 else (10 if gap <= 20 else 20)
	if not id.begins_with("adventurer_"):
		base += 10
	var best := 0
	for other: String in companions:
		var points := Records.bond(Game.player, id, other)
		if points > best and points >= THRESHOLDS[2]:
			best = points
			result.friend = person(other)
			result.stage = label(points)
	result.base = base
	result.discount = mini(base, REDUCTIONS[_stage(best)])
	result.required = base - result.discount
	result.reason = _restriction(npc, result)
	result.ok = result.reason.is_empty()
	return result


func _restriction(npc: Dictionary, result: Dictionary) -> String:
	if result.joined:
		return "이미 내 파티에 합류한 동료입니다."
	if not Game.npc_is_solo(npc.id):
		return "다른 파티 소속인 모험가입니다."
	if Game.NpcParties.prefers_solo(pets(npc.id)):
		return "길들인 몬스터가 2마리 이상이라 단독 활동을 선호합니다."
	if int(npc.city) != int(Game.player.city) or not Muster._fit(npc):
		return "현재 도시에 있는 생존 모험가에게만 제안할 수 있습니다."
	var raid: Dictionary = Game.raid.state
	if raid.get("status") in ["open", "standby"] and (npc.id in raid.npcs or npc.id in raid.allies):
		return "이미 레이드에 참가한 모험가입니다."
	var blocked := manage_block(true)
	if not blocked.is_empty():
		return blocked
	var rank := Guild.rank_index()
	if rank < 0:
		return "길드에 가입한 뒤 제안할 수 있습니다."
	var needed := Game.GRADES.find(npc.adventurerRank)
	if needed < 0 or npc.adventurerRank.length() != 1 or rank < needed:
		return "모험가 %s등급 이상부터 제안할 수 있습니다." % npc.adventurerRank
	if result.count >= LIMIT:
		return "파티 정원 %d명이 모두 찼습니다." % LIMIT
	if result.score < result.required:
		return "호감도가 부족합니다. 현재 %d / 필요 %d" % [result.score, result.required]
	return ""


func recruit(candidate: Dictionary) -> bool:
	if not offer(candidate).ok:
		return false
	var npc := person(candidate.id)
	var members: Array = Game.player.get_or_add("party", {}).get_or_add("members", [])
	members.append({"id":npc.id, "name":npc.name})
	Game.personal_notice_changed.emit("character")
	Game.mark_unread("companions")
	Game.add_activity("guild", "동료 합류", "%s · %s" % [Game.city(Game.player.city).name, npc.name])
	return true
