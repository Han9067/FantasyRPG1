extends RefCounted

const MAX_ALLIES := 3
const WEIGHT := {"활발함":140, "다혈질":130, "친절함":120, "거만함":100, "신중함":80, "까칠함":75, "내성적":65}


static func _fit(actor: Dictionary) -> bool:
	return actor.get("alive", true) and not actor.get("dead", false) and actor.get("hp", 1) > 0


# Also used to check a detached save. Resolve references without inspecting the
# current journey or filtering out allies who fell after registration.
static func ally_map(player: Dictionary, residents: Array) -> Dictionary:
	var result := {}
	var party: Dictionary = player.party if player.get("party") is Dictionary else {}
	var members: Array = party.members if party.get("members") is Array else []
	if not members.is_empty():
		var by_key := {}
		for person: Dictionary in residents:
			by_key[person.id] = person
			by_key[person.name] = person
		for i in members.size():
			var entry: Variant = members[i]
			var member: Dictionary = entry if entry is Dictionary else {"name":str(entry)}
			var person: Dictionary = by_key.get(member.get("id", ""), by_key.get(member.get("name", ""), {}))
			if not person.is_empty():
				result[person.id] = person
			elif member.get("name", "") != "":
				result["member:%d" % i] = member
	# Only used for validating pre-capacity saves and reading expired archives.
	var pets: Array = player.get("companions", [])
	for i in pets.size():
		result["pet:%d" % i] = pets[i]
	return result


# Expired contracts still show their original participants. Human IDs resolve
# through the world roster after separation. Only index-based rows need a copy.
static func registered(player: Dictionary, residents: Array) -> Dictionary:
	var raid: Dictionary = player.raid
	var result := ally_map(player, residents)
	if raid.status == "expired":
		for npc: Dictionary in residents:
			if npc.id in raid.allies:
				result[npc.id] = npc
		result.merge(raid.get("archivedSlots", {}), true)
	return result


# Use the same stable keys as ally_map, even for a name-only legacy party.
static func member_key(row: Dictionary) -> String:
	return row.id if not row.id.is_empty() else "member:%d" % row.index


static func allies() -> Array:
	var selected := []
	for row: Dictionary in Game.social.member_rows():
		var actor: Dictionary = row.npc if not row.npc.is_empty() else (row.entry if row.entry is Dictionary else {})
		var meters: Dictionary = Game.player.get("npcResources", {}).get(row.id, {})
		if _fit(actor) and meters.get("hp", 1) > 0 and not Game.data.monsters.has(actor.get("kind", "")):
			selected.append(member_key(row))
	return selected


# Ownership limits only apply to outside volunteers. The player's own
# companions enroll through allies(), including members of an older party.
static func accepts_raid(id: String) -> bool:
	return not Game.NpcParties.prefers_solo(Game.social.pets(id))


# One weighted draw per team. The leader decides and all members join together.
static func recruit(enrolled: Array, rng: RandomNumberGenerator, seats: int) -> Array:
	if seats <= 0:
		return []
	var locals := Game.npc_roster(Game.player.raid.city)
	var parties := Game.npc_party_index(locals)
	var reserved := ally_map(Game.player, locals)
	var teams := []
	var weights := PackedFloat32Array()
	for actor: Dictionary in locals:
		var team: Array = parties.get(actor.id, [actor])
		if team[0].id != actor.id or team.size() > seats:
			continue
		var ids := []
		for member: Dictionary in team:
			if member.id in enrolled or reserved.has(member.id) or not _fit(member) or not accepts_raid(member.id):
				break
			ids.append(member.id)
		if ids.size() == team.size():
			teams.append(ids)
			weights.append(WEIGHT.get(actor.personality, 100))
	# Do not spend the last solo on an early draw if that would leave
	# an unfillable remainder. Bit k represents an achievable total of k.
	var totals := 1
	for team: Array in teams:
		totals |= totals << team.size()
	if totals & (1 << seats):
		var allowed := {}
		for i in teams.size():
			var n: int = teams[i].size()
			if not allowed.has(n):
				var rest := 1
				for j in teams.size():
					if j != i:
						rest |= rest << teams[j].size()
				allowed[n] = (rest & (1 << (seats - n))) != 0
			if not allowed[n]:
				weights[i] = 0
	return [] if teams.is_empty() else teams[rng.rand_weighted(weights)]


static func _row(actor: Dictionary, role: String, party: String, is_player := false, is_ally := false) -> Dictionary:
	return {"actor":actor, "role":role, "party":party, "is_player":is_player, "is_ally":is_ally}


static func participants() -> Array:
	var raid: Dictionary = Game.player.get("raid", {})
	var rows := []
	if raid.is_empty():
		return rows
	if raid.joined:
		var label := "" if raid.allies.is_empty() else "%s 파티" % Game.player.name
		rows.append(_row(Game.player, "플레이어", label, true))
		var allies_by_id := registered(Game.player, Game.npc_roster())
		for id: String in raid.allies:
			rows.append(_row(allies_by_id[id], "동료", label, false, true))
	var locals := Game.npc_roster(0 if raid.status == "expired" else raid.city)
	var parties := Game.npc_party_index(locals)
	var people := {}
	for npc: Dictionary in locals:
		people[npc.id] = npc
	for id: String in raid.npcs:
		var team: Array = parties.get(id, [])
		var role := "단독 활동" if team.is_empty() else ("파티장" if team[0].id == id else "파티원")
		rows.append(_row(people[id], role, Game.npc_party_name(team)))
	return rows
