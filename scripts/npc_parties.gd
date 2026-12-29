extends RefCounted

const Roster := preload("res://scripts/adventurer_roster.gd")
# Allocate the largest groups first. Remaining adventurers travel alone.
const SIZES := {30: [4, 3, 3, 2], 40: [4, 3, 3, 2, 2, 2], 50: [4, 4, 3, 3, 2, 2, 2]}
const POSITION := {"sword":0, "axe":0, "mace":0, "spear":1, "polearm":1, "bow":2, "staff":2}
const SOCIAL := {"활발함":1.5, "친절함":1.4, "내성적":0.6, "까칠함":0.7}
const COMPATIBLE := {"활발함":"내성적", "친절함":"까칠함", "신중함":"다혈질"}
const B_SOLO := 3

var rng := RandomNumberGenerator.new()


# Decide when forming a party. Never disband an existing group on load.
static func prefers_solo(pets: Array) -> bool:
	return pets.size() >= 2


func generate(residents: Array, npc_pets := {}) -> Array:
	# Stable on an old save even before its first resave. Don't consume gameplay RNG.
	var towns := {}
	var veterans := []
	var names := PackedStringArray()
	for npc: Dictionary in residents:
		names.append(npc.name)
		if prefers_solo(npc_pets.get(npc.id, [])):
			continue
		var rank := Roster.RANKS.find(npc.adventurerRank)
		if rank < 0:
			continue
		if rank == Roster.RANKS.length() - 1:
			veterans.append(npc.city)
		if not towns.has(npc.city):
			var buckets := []
			for i in Roster.RANKS.length():
				buckets.append([])
			towns[npc.city] = buckets
		towns[npc.city][rank].append(npc)
	rng.seed = hash(names)
	# B is scarce. Reserve three across the whole world, not one in every town.
	var b_slots := {}
	while veterans.size() > B_SOLO:
		var city: int = veterans.pop_at(rng.randi_range(0, veterans.size() - 1))
		b_slots[city] = b_slots.get(city, 0) + 1
	var groups := []
	for city: int in towns:
		var buckets: Array = towns[city]
		var capacity := buckets.map(func(pool: Array): return pool.size() >> 1)
		capacity[-1] = b_slots.get(city, 0)
		var targets: Array = SIZES[Roster.POPULATION[city]].duplicate()
		var plan := []
		# Legacy residents may exceed a town's usual quota in a particular rank.
		# In an exceptional distribution keep solos rather than forcing bad matches.
		while not _plan(targets, capacity, plan):
			targets.pop_front()
		for ranks: Array in plan:
			var team := []
			for rank: int in ranks:
				var pool: Array = buckets[rank]
				var weights := PackedFloat32Array()
				for npc: Dictionary in pool:
					weights.append(_affinity(npc, team))
				team.append(pool.pop_at(rng.rand_weighted(weights)))
			# The first ID is the leader. Store no duplicate names, stats or portraits.
			team.sort_custom(func(a, b): return _leadership(a) > _leadership(b))
			groups.append(team.map(func(npc): return npc.id))
	return groups


# Plan only grades before drawing people. Backtrack when one choice would
# strand the final slots in non-adjacent grades.
func _plan(targets: Array, capacity: Array, plan: Array) -> bool:
	if plan.size() == targets.size():
		return true
	var count: int = targets[plan.size()]
	var options := []
	var weights := PackedFloat32Array()
	for rank in capacity.size():
		for first in range(1, mini(count, capacity[rank]) + 1):
			var rest := count - first
			if rest > 0 and (rank + 1 == capacity.size() or rest > capacity[rank + 1]):
				continue
			var ranks := []
			for i in count:
				ranks.append(rank if i < first else rank + 1)
			options.append(ranks)
			weights.append(3.0 if rest == 0 else 1.0)
	while not options.is_empty():
		var choice := rng.rand_weighted(weights)
		weights.remove_at(choice)
		var ranks: Array = options.pop_at(choice)
		plan.append(ranks)
		for rank: int in ranks:
			capacity[rank] -= 1
		if _plan(targets, capacity, plan):
			return true
		plan.pop_back()
		for rank: int in ranks:
			capacity[rank] += 1
	return false


func _affinity(npc: Dictionary, team: Array) -> float:
	var weight: float = SOCIAL.get(npc.personality, 1.0)
	for other: Dictionary in team:
		var gap := absi(npc.level - other.level)
		weight *= 1.0 / (1.0 + gap / 35.0)
		if npc.role == other.role:
			weight *= 0.65
		elif POSITION[npc.role] != POSITION[other.role]:
			weight *= 1.6
		if npc.get("origin", 0) == other.get("origin", -1):
			weight *= 1.25
		if COMPATIBLE.get(npc.personality) == other.personality or COMPATIBLE.get(other.personality) == npc.personality:
			weight *= 1.3
	return weight


func _leadership(npc: Dictionary) -> float:
	var rank := Roster.RANKS.find(npc.adventurerRank)
	var renown: float = float(npc.fame) / Roster.FAME_MIN[rank + 1]
	return rank * 8 + npc.level + 12 * renown + (6 if npc.personality in ["신중함", "활발함"] else 0)


# Validate references, not current balance weights. Saved membership is authoritative.
static func valid(groups: Variant, residents: Array) -> bool:
	if not groups is Array or groups.size() > residents.size() / 2:
		return false
	var cities := {}
	for npc: Dictionary in residents:
		cities[npc.id] = npc.city
	for ids: Variant in groups:
		if not ids is Array or ids.size() < 2 or ids.size() > 4:
			return false
		var city: int = 0
		for id: Variant in ids:
			if not id is String or not cities.has(id):
				return false
			if city != 0 and city != cities[id]:
				return false
			city = cities[id]
			cities.erase(id)
	return true
