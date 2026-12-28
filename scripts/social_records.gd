extends RefCounted

const Parties := preload("res://scripts/npc_parties.gd")
const TALK_LIMIT := 30
const MAX_SCORE := 100
const MIN_BOND := 0


static func score(saved: Dictionary, id: String) -> int:
	return int(saved.get("npcAffinity", {}).get(id, {}).get("score", 0))


# The day belongs to this journey. Reopening a dialog or a save cannot earn it twice.
static func talk(saved: Dictionary, id: String) -> int:
	var records: Dictionary = saved.get_or_add("npcAffinity", {})
	var today := int(saved.elapsedDays)
	var last := int(records.get(id, {}).get("lastTalkDay", -1))
	if last >= today:
		return 0
	var charisma := int(saved.attributes.cha)
	var gain := 5 if last < 0 or charisma >= 15 else (4 if charisma >= 10 else 3)
	var before := score(saved, id)
	gain = mini(gain, maxi(0, TALK_LIMIT - before))
	var record: Dictionary = records.get_or_add(id, {})
	record.score = before + gain
	record.lastTalkDay = today
	return gain


# A pair has one value. Only the lower ID owns a row, regardless of party order.
static func set_bond(saved: Dictionary, id: String, other: String, value: int) -> void:
	if id == other or id.is_empty() or other.is_empty():
		return
	var pairs: Dictionary = saved.get_or_add("npcBonds", {})
	var row: Dictionary = pairs.get_or_add(id if id < other else other, {})
	row[other if id < other else id] = clampi(value, MIN_BOND, MAX_SCORE)


static func bond(saved: Dictionary, id: String, other: String) -> int:
	var pairs: Dictionary = saved.get("npcBonds", {})
	var row: Dictionary = pairs.get(id if id < other else other, {})
	return int(row.get(other if id < other else id, 0))


static func contacts(saved: Dictionary, id: String) -> Dictionary:
	var pairs: Dictionary = saved.get("npcBonds", {})
	var result: Dictionary = pairs.get(id, {}).duplicate()
	for first: String in pairs:
		if first < id and pairs[first].has(id):
			result[first] = pairs[first][id]
	return result


# Hash the two identities, never the frame, party leader or gameplay RNG.
static func _initial(a: Dictionary, b: Dictionary) -> int:
	var seed_value := hash([a.id, b.id, a.name, b.name])
	var points := 20 + seed_value % 21
	if Parties.COMPATIBLE.get(a.personality) == b.personality or Parties.COMPATIBLE.get(b.personality) == a.personality:
		points += 5 + (seed_value >> 8) % 6
	if a.get("origin", 0) == b.get("origin", -1):
		points += 5
	return mini(points, 50)


static func _whole(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or (value is float and is_finite(value) and value == floorf(value))) \
			and value >= minimum and value <= maximum


# Never transfer a stale relationship to a new occupant of an ID after expanding
# an old 0/100-person roster. In a complete roster a dangling ID is corruption.
static func _valid_ids(rows: Dictionary, people: Dictionary, expanding: bool) -> bool:
	for id: Variant in rows.keys():
		if not id is String:
			return false
		if not people.has(id):
			if not expanding or not id.begins_with("adventurer_"):
				return false
			rows.erase(id)
	return true


# Called on detached slot data after validating the roster and party membership.
static func prepare(saved: Dictionary, uniques: Array) -> bool:
	var residents: Array = saved.get("randomNpcs", [])
	var expanding := residents.size() < Parties.Roster.TOTAL
	var people := {}
	for npc: Dictionary in uniques + residents:
		people[npc.id] = npc
	if not saved.get("npcAffinity", {}) is Dictionary or not saved.get("npcBonds", {}) is Dictionary:
		return false
	var records: Dictionary = saved.get_or_add("npcAffinity", {})
	var pairs: Dictionary = saved.get_or_add("npcBonds", {})
	if not _valid_ids(records, people, expanding) or not _valid_ids(pairs, people, expanding):
		return false
	for record: Variant in records.values():
		if not record is Dictionary or not _whole(record.get("score"), 0, MAX_SCORE):
			return false
		if not _whole(record.get("lastTalkDay", -1), -1, int(saved.get("elapsedDays", 0))):
			return false
		record.score = int(record.score)
		record.lastTalkDay = int(record.get("lastTalkDay", -1))
	for first: String in pairs.keys():
		if not pairs[first] is Dictionary or not _valid_ids(pairs[first], people, expanding):
			return false
		var row: Dictionary = pairs[first]
		for other: String in row:
			if other <= first or not _whole(row[other], MIN_BOND, MAX_SCORE):
				return false
			row[other] = int(row[other])
		if row.is_empty():
			pairs.erase(first)
	for team: Array in saved.get("npcParties", []):
		for first: String in team:
			for other: String in team:
				if first < other and not pairs.get(first, {}).has(other):
					set_bond(saved, first, other, _initial(people[first], people[other]))
	return true
