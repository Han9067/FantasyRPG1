extends RefCounted

# Journey residents have stable identities. The sheet roster remains a separate catalog.
const CombatStyle := preload("res://scripts/combat_style.gd")
const TOTAL := 500
const LEGACY_TOTAL := 100
const POPULATION := {1:50, 2:30, 3:30, 4:40, 5:30, 6:50, 7:30, 8:30, 9:40, 10:30, 11:40, 12:40, 13:30, 14:30}
const RANKS := "GFEDCB"
const COUNTS := [140, 135, 110, 80, 30, 5]
# Each row is G through B. Reserve more experienced adventurers in the
# capital and raid town while keeping the national percentages exact.
const TOWN := [9, 9, 6, 4, 2, 0]
const FRONTIER := [9, 8, 7, 5, 1, 0]
const HUB := [11, 11, 9, 6, 2, 1]
const CITY_RANKS := {
	1:[14, 11, 10, 9, 5, 1], 2:TOWN, 3:FRONTIER, 4:[11, 11, 9, 6, 3, 0],
	5:TOWN, 6:[10, 12, 12, 11, 4, 1], 7:TOWN, 8:FRONTIER,
	9:HUB, 10:TOWN, 11:HUB, 12:HUB, 13:FRONTIER, 14:FRONTIER,
}
const LEVEL_MIN := [10, 40, 80, 120, 160, 220, 280]
const FAME_MIN := [0, 200, 400, 1000, 4000, 12000, 30000]
const GOLD_MIN := [150, 800, 2500, 5000, 12000, 30000, 80000]
# Percentages for f1..f7 and m1..m7, independent of gender and rank.
const HEAD_WEIGHTS := [26, 26, 26, 10, 10, 1, 1]
const HELMET_CHANCE := [10, 25, 40, 50, 60, 70]
const PERSONALITIES := ["활발함", "내성적", "친절함", "까칠함", "거만함", "신중함", "다혈질"]
const ROLES := {"sword":"검사", "axe":"도끼 전사", "mace":"둔기 전사", "spear":"창병",
	"polearm":"폴암 전사", "bow":"궁수", "staff":"마법사"}
const SPECIALTIES := {
	2:["spear", "mace"], 3:["bow", "spear"], 5:["axe", "bow"], 8:["bow", "sword"],
	9:["staff"], 10:["mace", "axe"], 11:["sword"], 12:["polearm", "axe"], 14:["spear", "polearm"],
}
# National targets for a new world. Across the 320 melee users there
# are 144 shield bearers, 32 dual wielders, and 144 single weapons.
const PREFERENCES := {
	"sword_shield":80, "axe_shield":32, "mace_shield":32, "sword":48, "axe":32,
	"mace":16, "spear":32, "polearm":16, "dual":32, "bow":110, "staff":70,
}
const PAIRS := [["sword","sword"], ["sword","axe"], ["axe","axe"],
	["sword","mace"], ["axe","mace"], ["mace","mace"]]
const PAIR_WEIGHTS := [30, 20, 15, 15, 10, 10]
# Minimum/maximum attempted combat skill count and level, G through B.
# A guard's taunt and single-hit block do not take up rolled skill slots.
const SKILL_BUDGET := [[0,1,1,1], [1,2,1,2], [2,3,1,3], [2,4,2,5], [3,5,3,7], [4,6,4,10]]
const ATTACK_MAGIC := ["fireball", "iceball", "electric_shock", "flamethrowing", "frost_cloud",
	"firestorm", "chain_lightning", "lightning_bolt", "mana_barrage", "mana_scatter", "magic_blade", "magic_cannon"]
# Same attribute order and starting budget as the NPC sheet. Level = sum - 49.
const BASE := {"vit":8, "end":6, "str":6, "agi":6, "for":6, "int":6, "cha":6, "luk":6}
const WEIGHTS := {
	"guard":   [30, 22, 24, 10, 4, 3, 3, 4],
	"dual":    [18, 20, 27, 21, 4, 3, 3, 4],
	"sword":   [21, 16, 26, 21, 4, 4, 4, 4],
	"axe":     [22, 18, 33, 13, 4, 3, 3, 4],
	"mace":    [26, 18, 32, 10, 4, 3, 3, 4],
	"spear":   [21, 17, 26, 22, 4, 3, 3, 4],
	"polearm": [19, 17, 31, 19, 4, 3, 3, 4],
	"bow":     [16, 18, 15, 33, 5, 4, 4, 5],
	"staff":   [16,  8,  7,  6, 24, 30, 5, 4],
}
# A curated pool excludes monster, named and raid equipment. Rank is a ceiling.
const WEAPONS := {
	"sword":["sword", "bauernwehr", "footman_sword", "broadsword", "footman_longsword",
		"langes_messer", "falchion", "footman_longsword_new", "claymore", "flamberge", "kriegsmesser"],
	"axe":["axe", "bearded_axe", "logging_axe", "footman_axe", "militia_longaxe", "footman_longaxe"],
	"mace":["mace", "spiked_club", "large_wooden_mallet", "iron_club", "large_club", "iron_mace"],
	"spear":["spear", "military_fork", "winged_spear", "boar_spear", "langdebeve", "spetum", "ranseur", "swordstaff", "partisan"],
	"polearm":["bill", "fauchard", "voulge", "bardiche", "poleaxe"],
	"bow":["bow", "militia_bow", "hunting_bow", "longbow", "eastern_composite_bow", "sniper_longbow"],
	"staff":["staff", "iron_decorated_staff", "bronze_decorated_staff", "silver_decorated_staff"],
}
const ARMOR := {
	"front":{
		"body":["shirt", "carpenter_tunic", "gambeson", "chain_mail", "brigandine", "red_brigandine", "plate_armor"],
		"hands":["militia_gloves", "footman_gloves", "chainmail_gloves", "gauntlet"],
		"feet":["leather_shoes", "footman_boots", "chain_boots", "greave"],
		"head":["hood", "chainmail_coif", "spangenhelm", "kettle_hat", "bascinet"],
	},
	"light":{
		"body":["shirt", "peasant_tunic", "gambeson", "hunter_gambeson"],
		"hands":["leather_gloves", "hunter_gloves"], "feet":["leather_shoes", "leather_boots"],
		"head":["hood", "gambeson_coif", "kettle_hat"],
	},
	"magic":{
		"body":["shirt", "merchant_tunic", "outdated_mage_outfit", "blue_mage_tunic"],
		"hands":["leather_gloves", "blue_mage_gloves"], "feet":["leather_shoes", "leather_boots"],
		"head":["hood", "blue_mage_hat"],
	},
}
const SHIELDS := ["shield", "buckler", "kite_shield", "heater_shield"]

var game: Node
var rng := RandomNumberGenerator.new()
var names: Dictionary
var weapons := {}
var one_handed := {}
var skill_pools := {}
var armor := {}
var shields: Array


func _init(state: Node) -> void:
	game = state


func _pick(options: Array) -> Variant:
	return options[rng.randi_range(0, options.size() - 1)]


func _draw(options: Array) -> Variant:
	return options.pop_at(rng.randi_range(0, options.size() - 1))


func _ranks(existing: Array) -> Dictionary:
	var vacancies := {}
	for city in CITY_RANKS:
		var slots := []
		for rank in RANKS.length():
			for i in CITY_RANKS[city][rank]:
				slots.append(rank)
		vacancies[city] = slots
	# Match all old residents first. An old B in Norden, for instance, can
	# exceed the new local quota. Exchange vacant slots, never move or edit people.
	var overflow := []
	for npc: Dictionary in existing:
		var rank := RANKS.find(npc.adventurerRank)
		var local: Array = vacancies[npc.city]
		if local.has(rank):
			local.erase(rank)
		else:
			overflow.append(npc)
	for npc: Dictionary in overflow:
		var rank := RANKS.find(npc.adventurerRank)
		var local: Array = vacancies[npc.city]
		if local.has(rank):
			local.erase(rank)
			continue
		for other: Array in vacancies.values():
			if not other.has(rank):
				continue
			var closest := 0
			for i in local.size():
				if absi(local[i] - rank) < absi(local[closest] - rank):
					closest = i
			other.erase(rank)
			other.append(local.pop_at(closest))
			break
	return vacancies


func generate(world_seed: int, existing: Array = []) -> Array[Dictionary]:
	rng.seed = world_seed
	names = JSON.parse_string(FileAccess.get_file_as_string("res://data/adventurer_names.json"))
	var reserved := {game.player.name.to_lower():true}
	var ids := {}
	for group: Array in [game.data.npcs, existing]:
		for npc: Dictionary in group:
			reserved[npc.name] = true
			reserved[npc.english.to_lower()] = true
			ids[npc.id] = true
	for gender in names:
		names[gender] = names[gender].filter(func(pair): return pair[0] not in reserved and pair[1].to_lower() not in reserved)
	# Filter the equipment catalog once for this generation, after sheet sync.
	skill_pools.clear()
	for role in WEAPONS:
		weapons[role] = _tiers(WEAPONS[role], "left")
		if role in ["sword", "axe", "mace"]:
			one_handed[role] = _tiers(WEAPONS[role], "right")
	shields = _tiers(SHIELDS, "right")
	for style in ARMOR:
		armor[style] = {}
		for slot in ARMOR[style]:
			armor[style][slot] = _tiers(ARMOR[style][slot], slot)
	var recruits := _draft(_ranks(existing), existing)
	var residents: Array[Dictionary] = []
	residents.assign(existing)
	var serial := 1
	for slot: Dictionary in recruits:
		while ids.has("adventurer_%03d" % serial):
			serial += 1
		residents.append(_person(slot.city, slot.rank, serial, slot.preference))
		serial += 1
	_specialize_trainers(residents, existing.size())
	for i in range(existing.size(), residents.size()):
		_teach(residents[i])
	return residents


# Fill rank vacancies only. A legacy roster can already exceed a weapon
# quota, so subtract incumbents and draw only from the remaining deficits.
func _draft(ranks: Dictionary, existing: Array) -> Array:
	var remaining := PREFERENCES.duplicate()
	for npc: Dictionary in existing:
		var pref: String = npc.get("preferredWeapon", CombatStyle.loadout(npc.equipment, game.data.items))
		if remaining.has(pref):
			remaining[pref] = maxi(0, remaining[pref] - 1)
	var slots := []
	var open := []
	var advanced := []
	for city: int in ranks:
		var available: Array = ranks[city]
		var first := slots.size()
		# Reserve a basic spread in every city before applying its specialty.
		for pref in ["sword_shield", "bow", "staff"]:
			if available.is_empty() or remaining[pref] == 0:
				continue
			var eligible := available.filter(func(r): return r > 0) if pref == "sword_shield" else available
			var pick: int = _pick(eligible if not eligible.is_empty() else available)
			available.erase(pick)
			slots.append({"city":city, "rank":pick, "preference":pref})
			remaining[pref] -= 1
		while not available.is_empty():
			var slot := {"city":city, "rank":_draw(available), "preference":""}
			slots.append(slot)
			open.append(slot)
			if slot.rank > 0:
				advanced.append(slot)
		# Don't bind the three reserved roles to the same resident IDs each game.
		for i in range(first + 1, slots.size()):
			var j := rng.randi_range(first, i)
			var temp: Dictionary = slots[i]
			slots[i] = slots[j]
			slots[j] = temp
	# Bill requires F rank and 18 strength. Pick eligible holders first.
	while remaining.polearm > 0 and not advanced.is_empty():
		var local := PackedFloat32Array()
		for slot: Dictionary in advanced:
			local.append(4.0 if "polearm" in SPECIALTIES.get(slot.city, []) else 1.0)
		var chosen: Dictionary = advanced.pop_at(rng.rand_weighted(local))
		chosen.preference = "polearm"
		remaining.polearm -= 1
	remaining.polearm = 0
	var keys := remaining.keys()
	while not open.is_empty():
		var slot: Dictionary = _draw(open)
		if not slot.preference.is_empty():
			continue
		var weights := PackedFloat32Array(remaining.values())
		if SPECIALTIES.has(slot.city) and rng.randf() < 0.4:
			var local := weights.duplicate()
			for i in keys.size():
				if keys[i].trim_suffix("_shield") not in SPECIALTIES[slot.city]:
					local[i] = 0
			if local.count(0.0) < keys.size():
				weights = local
		slot.preference = keys[rng.rand_weighted(weights)]
		remaining[slot.preference] -= 1
	return slots


# Only newly created residents can change their build. Keep their original
# rank, level, combat role and total points, then fit gear to the new stats.
func _specialize_trainers(residents: Array, first_new: int) -> void:
	var rare := rng.randf() < 0.2
	var cities := []
	for i in rng.randi_range(2, 3):
		var special := rare and i == 0
		var pool := []
		var weights := PackedFloat32Array()
		for index in range(first_new, residents.size()):
			var npc: Dictionary = residents[index]
			if npc.city in cities or npc.adventurerRank not in ["D", "C", "B"]:
				continue
			if special and npc.adventurerRank == "D":
				continue
			pool.append(npc)
			weights.append(2.0 if npc.role in ["bow", "staff"] else 1.0)
		if pool.is_empty():
			continue
		var trainer: Dictionary = pool[rng.rand_weighted(weights)]
		cities.append(trainer.city)
		var charm := rng.randi_range(36, 40) if special else rng.randi_range(24, 30)
		var stats := _stats(trainer.role, trainer.level - (charm - BASE.cha), trainer.preferredWeapon)
		stats.vit += stats.cha - BASE.cha
		stats.cha = charm
		trainer.trainer = true
		trainer.attributes = stats
		var other: String = game.data.items.get(trainer.equipment.get("right", ""), {}).get("kind", "")
		trainer.equipment = _equipment(trainer.role, RANKS.find(trainer.adventurerRank), stats, trainer.preferredWeapon, other)


# Apply only to generated residents' original equipment, never a borrowed
# loadout. Stable rolls make loading an older slot independent of combat RNG.
static func grant_starting_skill(npc: Dictionary, items: Dictionary) -> void:
	var weapon: Dictionary = items.get(npc.equipment.get("left", ""), {})
	var shield: Dictionary = items.get(npc.equipment.get("right", ""), {})
	var rank := mini(Game.GRADES.find(npc.adventurerRank), SKILL_BUDGET.size() - 1)
	var required := []
	if weapon.get("kind") == "staff":
		required = ["magic_arrow"]
	elif rank > 0 and weapon.get("hands") == 1 and weapon.has("kind") and shield.get("weaponClass") == "방패":
		required = ["taunt", "shield_block"]
	else:
		return
	var entries: Array = npc.get_or_add("skills", [])
	var known := {}
	for skill in entries:
		if skill is Dictionary:
			known[skill.get("id", "")] = true
	if "shield_block" in required:
		if rank >= RANKS.find("D"):
			required.append_array(["defensive_stance", "shield_bash"])
		elif rank == RANKS.find("E") and not ("defensive_stance" in known or "shield_bash" in known):
			var roll := hash([npc.id, npc.english, "guard"]) % 100
			required.append("defensive_stance" if roll < 70 else "shield_bash")
	for id: String in required:
		if id in known:
			continue
		var level := 1
		if id not in ["magic_arrow", "taunt"]:
			var limits: Array = SKILL_BUDGET[rank]
			level = limits[2] + hash([npc.id, npc.english, id]) % (limits[3] - limits[2] + 1)
		entries.append({"id":id, "level":level})


func _skill_pool(role: String, rank: int) -> Array:
	var key := role + RANKS[rank]
	if skill_pools.has(key):
		return skill_pools[key]
	var candidates := []
	for id: String in game.data.active:
		var skill: Dictionary = game.data.active[id]
		var grade: String = skill.get("grade", game.data.items.get("book_" + id, {}).get("grade", ""))
		var required := RANKS.find(grade)
		if grade.is_empty() or required < 0 or required > rank:
			continue
		var weapon: String = skill.get("requiredWeapon", "")
		if id == "dash" or (role == "staff" and id in ATTACK_MAGIC) or weapon == role \
				or (weapon == "melee" and CombatStyle.style(role) == "melee"):
			candidates.append(id)
	skill_pools[key] = candidates
	return candidates


# Only at birth. Keep the guaranteed starter, then choose compatible, implemented
# skills without replacement. Taming is added independently by pet ownership.
func _teach(npc: Dictionary) -> void:
	grant_starting_skill(npc, game.data.items)
	var rank := RANKS.find(npc.adventurerRank)
	var limits: Array = SKILL_BUDGET[rank]
	var count := rng.randi_range(limits[0], limits[1])
	var candidates := _skill_pool(npc.role, rank).duplicate()
	if npc.skills.any(func(skill): return skill.id == "shield_block"):
		# Stance/bash count against the budget. Leave at least one attack,
		# even for a D-rank guard who rolled just two optional slots.
		count = maxi(count + 2, npc.skills.size() + 1)
		if count == npc.skills.size() + 1:
			candidates.erase("dash")
	while npc.skills.size() < count and not candidates.is_empty():
		npc.skills.append({"id":_draw(candidates), "level":1})
	for skill: Dictionary in npc.skills:
		if game.data.active[skill.id].get("requiredWeapon") != "shield":
			skill.level = rng.randi_range(limits[2], limits[3])


func _person(city: int, rank: int, serial: int, preference: String) -> Dictionary:
	var gender := "여" if rng.randi_range(0, 1) else "남"
	if names[gender].is_empty():
		gender = "남" if gender == "여" else "여"
	var pair: Array = _draw(names[gender])
	var level := rng.randi_range(LEVEL_MIN[rank], LEVEL_MIN[rank + 1] - 1)
	var role := preference.trim_suffix("_shield")
	var other := ""
	if preference == "dual":
		var hands: Array = PAIRS[rng.rand_weighted(PackedFloat32Array(PAIR_WEIGHTS))]
		var main := rng.randi_range(0, 1)
		role = hands[main]
		other = hands[1 - main]
	var stats := _stats(role, level, preference)
	var gear := _equipment(role, rank, stats, preference, other)
	var origin := city
	if rng.randf() >= 0.7:
		var other_cities := POPULATION.keys()
		other_cities.erase(city)
		origin = _pick(other_cities)
	return {
		"id":"adventurer_%03d" % serial, "name":pair[0], "english":pair[1], "gender":gender,
		"role":role, "title":ROLES[role], "personality":_pick(PERSONALITIES),
		"combatStyle":CombatStyle.style(preference), "preferredWeapon":preference,
		"age":rng.randi_range(16 + rank * 2, 28 + rank * 4),
		"fame":rng.randi_range(FAME_MIN[rank], FAME_MIN[rank + 1] - 1),
		"gold":rng.randi_range(GOLD_MIN[rank], GOLD_MIN[rank + 1] - 1),
		"status":"준귀족" if rank >= 4 and rng.randf() < 0.3 else "평민",
		"origin":origin, "city":city, "adventurerRank":RANKS[rank], "grade":RANKS[rank],
		"level":level, "attributes":stats, "equipment":gear, "skills":[], "hideHelmet":false,
		"appearance":_appearance(gender),
	}


static func _head_for_roll(roll: int) -> int:
	for i in HEAD_WEIGHTS.size():
		roll -= HEAD_WEIGHTS[i]
		if roll <= 0:
			return i + 1
	return HEAD_WEIGHTS.size()


static func apply_eye_rule(look: Dictionary) -> void:
	if look.skin in [6, 7]:
		look.eye = 1


func _appearance(gender: String) -> Dictionary:
	# Keep the same draw order even when the head determines the eyes.
	var look := {"skin":_head_for_roll(rng.randi_range(1, 100)), "eye":rng.randi_range(1, 8),
		"hair":rng.randi_range(1, 10 if gender == "여" else 17), "color":rng.randi_range(0, game.HAIR_COLORS.size() - 1)}
	apply_eye_rule(look)
	return look


func _stats(role: String, level: int, preference: String) -> Dictionary:
	var stats := BASE.duplicate()
	var build := "guard" if preference.ends_with("_shield") else ("dual" if preference == "dual" else role)
	var weights := PackedFloat32Array(WEIGHTS[build])
	var keys := BASE.keys()
	var remaining := level - 1
	for i in keys.size():
		var points := floori((level - 1) * weights[i] * 0.008)
		stats[keys[i]] += points
		remaining -= points
	# Allocate every remaining point once, with the same role bias.
	for i in remaining:
		stats[keys[rng.rand_weighted(weights)]] += 1
	if role == "polearm" and stats.str < 18:
		stats.vit -= 18 - stats.str
		stats.str = 18
	return stats


func _equipment(role: String, rank: int, stats: Dictionary, preference: String, other: String) -> Dictionary:
	var guard := preference.ends_with("_shield")
	var pool: Array = one_handed[role] if guard or preference == "dual" else weapons[role]
	var gear := {"left":_best(pool, rank, stats)}
	if role == "bow":
		gear.right = "arrow"
	elif guard:
		gear.right = _best(shields, rank, stats)
	elif preference == "dual":
		gear.right = _best(one_handed[other], rank, stats)
	var style := "front"
	if role == "staff":
		style = "magic"
	elif role == "bow" or preference == "dual" or (not guard and role in ["sword", "spear"] and rng.randf() < 0.4):
		style = "light"
	for slot: String in ARMOR[style]:
		if slot == "head" and rng.randi_range(1, 100) > HELMET_CHANCE[rank]:
			continue
		var piece := _best(armor[style][slot], rank, stats)
		if not piece.is_empty():
			gear[slot] = piece
	return gear


func _tiers(pool: Array, slot: String) -> Array:
	var tiers := []
	for i in RANKS.length():
		tiers.append([])
	for key: String in pool:
		var item: Dictionary = game.data.items.get(key, {})
		if slot not in item.get("slots", []):
			continue
		var tier := RANKS.find(item.grade)
		if tier < 0:
			continue
		if slot == "body" and not game.armor_types.values().has(key):
			continue
		if slot == "head" and not game.helmet_ids.has(key):
			continue
		if slot in ["left", "right"] and not game.weapon_sprites.has(key):
			continue
		if slot == "right" and not game.weapon_sprites[key].family.begins_with("one_"):
			continue
		tiers[tier].append(key)
	return tiers


func _best(tiers: Array, rank: int, stats: Dictionary) -> String:
	var options := []
	for tier in range(rank, -1, -1):
		for key: String in tiers[tier]:
			if game.meets_requirements(game.data.items[key], stats):
				options.append(key)
		if not options.is_empty():
			return _pick(options)
	return ""


# Validate the saved snapshot without rerolling or reapplying today's balance to old gear.
static func valid(residents: Variant, items: Dictionary) -> bool:
	if not residents is Array or residents.size() not in [LEGACY_TOTAL, TOTAL]:
		return false
	var seen := {}
	var cities := {}
	var counts := {}
	for npc: Variant in residents:
		if not npc is Dictionary or not npc.has_all(["city", "equipment", "attributes", "appearance", "hideHelmet", "level", "age", "fame"]):
			return false
		for key in ["id", "name", "english", "gender", "role", "title", "adventurerRank", "status", "personality"]:
			if not npc.get(key) is String:
				return false
		if not npc.id.begins_with("adventurer_") or not npc.id.is_valid_identifier() or seen.has(npc.id) or not POPULATION.has(npc.city):
			return false
		seen[npc.id] = true
		if residents.size() == LEGACY_TOTAL:
			# Check that all original people can fit before attempting migration.
			var rank := RANKS.find(npc.adventurerRank)
			if rank < 0 or npc.adventurerRank.length() != 1:
				return false
			cities[npc.city] = cities.get(npc.city, 0) + 1
			counts[rank] = counts.get(rank, 0) + 1
			if cities[npc.city] > POPULATION[npc.city] or counts[rank] > COUNTS[rank]:
				return false
		if not npc.level is int or not npc.age is int or not npc.fame is int or not npc.attributes is Dictionary:
			return false
		for key in BASE:
			if not npc.attributes.get(key) is int:
				return false
		if not npc.appearance is Dictionary or not npc.equipment is Dictionary:
			return false
		for key in ["skin", "eye", "color", "hair"]:
			if not npc.appearance.get(key) is int:
				return false
		if npc.appearance.color < 0 or npc.appearance.color >= Game.HAIR_COLORS.size():
			return false
		if npc.gender not in ["여", "남"] or not ROLES.has(npc.role) or not npc.hideHelmet is bool:
			return false
		if npc.appearance.hair < 1 or npc.appearance.hair > (10 if npc.gender == "여" else 17):
			return false
		if npc.appearance.skin not in range(1, 8) or npc.appearance.eye not in range(1, 9):
			return false
		if not npc.get("skills", []) is Array or not npc.get("trainer", false) is bool:
			return false
		for id in npc.equipment.values():
			if not id is String or not items.has(id):
				return false
	return true
