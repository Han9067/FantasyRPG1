extends RefCounted

const Records := preload("res://scripts/social_records.gd")
const Muster := preload("res://scripts/raid_muster.gd")
const LIMIT := 1 + Muster.MAX_ALLIES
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
			return roster[index]
		for npc: Dictionary in roster:
			if npc.id == id:
				return npc
	else:
		for npc: Dictionary in Game.data.npcs:
			if npc.id == id:
				return npc
	return {}


func _members() -> Array:
	var party: Variant = Game.player.get("party")
	return party.members if party is Dictionary and party.get("members") is Array else []


# Resolve old name-only entries without rewriting them or moving raid slots.
func human_ids() -> Array:
	var ids := []
	for member: Variant in _members():
		if member is Dictionary and member.get("id") is String and not member.id.is_empty():
			ids.append(member.id)
			continue
		var name: String = member.get("name", "") if member is Dictionary else str(member)
		for npc: Dictionary in Game.data.npcs + Game.player.get("randomNpcs", []):
			if npc.name == name:
				ids.append(npc.id)
				break
	return ids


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


func _party_size() -> int:
	var count := 1 + _members().size()
	for pet: Dictionary in Game.player.get("companions", []):
		if Game.data.monsters.has(pet.get("kind", "")) and Muster._fit(pet):
			count += 1
	return count


# One decision for filtering, the detail view and confirmation. A relationship
# affects only the affinity requirement, never the other eligibility gates.
func offer(candidate: Dictionary) -> Dictionary:
	var id: String = candidate.get("id", "")
	var npc := person(id)
	var companions := human_ids()
	var result := {"ok":false, "reason":"", "joined":id in companions, "count":_party_size(),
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
	if int(npc.city) != int(Game.player.city) or not Muster._fit(npc):
		return "현재 도시에 있는 생존 모험가에게만 제안할 수 있습니다."
	var raid: Dictionary = Game.raid.state
	if raid.get("status") in ["open", "standby"] and (npc.id in raid.npcs or npc.id in raid.allies):
		return "이미 레이드에 참가한 모험가입니다."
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
	Game.mark_unread("companions")
	Game.add_activity("guild", "동료 합류", "%s · %s" % [Game.city(Game.player.city).name, npc.name])
	return true
