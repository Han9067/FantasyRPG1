extends RefCounted

# Journey residents have stable identities. The sheet roster remains a separate catalog.
const POPULATION := {1:10, 2:7, 3:7, 4:9, 5:6, 6:5, 7:7, 8:5, 9:9, 10:6, 11:9, 12:8, 13:6, 14:6}
const RANKS := "GFEDCB"
const COUNTS := [30, 30, 22, 12, 5, 1]
const LEVEL_MIN := [10, 40, 80, 120, 160, 220, 280]
const FAME_MIN := [0, 200, 400, 1000, 4000, 12000, 30000]
const GOLD_MIN := [150, 800, 2500, 5000, 12000, 30000, 80000]
const HELMET_CHANCE := [10, 25, 40, 50, 60, 70]
const PERSONALITIES := ["활발함", "내성적", "친절함", "까칠함", "거만함", "신중함", "다혈질"]
const ROLES := {"sword":"검사", "axe":"도끼 전사", "mace":"둔기 전사", "spear":"창병",
	"polearm":"폴암 전사", "bow":"궁수", "staff":"마법사"}
const SPECIALTIES := {
	2:["spear", "mace"], 3:["bow", "spear"], 5:["axe", "bow"], 8:["bow", "sword"],
	9:["staff"], 10:["mace", "axe"], 11:["sword"], 12:["polearm", "axe"], 14:["spear", "polearm"],
}
# Same attribute order and starting budget as the NPC sheet. Level = sum - 49.
const BASE := {"vit":8, "end":6, "str":6, "agi":6, "for":6, "int":6, "cha":6, "luk":6}
const WEIGHTS := {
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


func _init(state: Node) -> void:
	game = state


func _pick(options: Array) -> Variant:
	return options[rng.randi_range(0, options.size() - 1)]


func _draw(options: Array) -> Variant:
	return options.pop_at(rng.randi_range(0, options.size() - 1))


func _ranks() -> Dictionary:
	# Guarantee one G and one F in each city. Draw the six veterans without replacement.
	var remaining := []
	for rank in 4:
		var reserved := POPULATION.size() if rank < 2 else 0
		for i in COUNTS[rank] - reserved:
			remaining.append(rank)
	var towns := POPULATION.keys()
	var result := {}
	for city in towns:
		result[city] = [0, 1]
	var elite: int = _pick([1, 9, 11, 12, 14])
	result[elite].append(5)
	towns.erase(elite)
	for i in COUNTS[4]:
		result[_draw(towns)].append(4)
	for city in POPULATION:
		while result[city].size() < POPULATION[city]:
			result[city].append(_draw(remaining))
	return result


func generate(world_seed: int) -> Array[Dictionary]:
	rng.seed = world_seed
	names = JSON.parse_string(FileAccess.get_file_as_string("res://data/adventurer_names.json"))
	var reserved := [game.player.name.to_lower()]
	for fixed: Dictionary in game.data.npcs:
		reserved.append(fixed.name)
		reserved.append(fixed.english.to_lower())
	for gender in names:
		names[gender] = names[gender].filter(func(pair): return pair[0] not in reserved and pair[1].to_lower() not in reserved)
	var ranks := _ranks()
	var residents: Array[Dictionary] = []
	for city: int in POPULATION:
		var available: Array = ranks[city]
		while not available.is_empty():
			residents.append(_person(city, _draw(available), residents.size() + 1))
	return residents


func _person(city: int, rank: int, serial: int) -> Dictionary:
	var gender := "여" if rng.randi_range(0, 1) else "남"
	if names[gender].is_empty():
		gender = "남" if gender == "여" else "여"
	var pair: Array = _draw(names[gender])
	var level := rng.randi_range(LEVEL_MIN[rank], LEVEL_MIN[rank + 1] - 1)
	var pool: Array = ROLES.keys()
	if SPECIALTIES.has(city) and rng.randf() < 0.4:
		pool = SPECIALTIES[city]
	var role: String = _pick(pool)
	# The first polearm is an F-rank bill requiring 18 strength. Apprentices carry a spear.
	if role == "polearm" and rank == 0:
		role = "spear"
	var stats := _stats(role, level)
	var gear := _equipment(role, rank, stats)
	var origin := city
	if rng.randf() >= 0.7:
		var other_cities := POPULATION.keys()
		other_cities.erase(city)
		origin = _pick(other_cities)
	return {
		"id":"adventurer_%03d" % serial, "name":pair[0], "english":pair[1], "gender":gender,
		"role":role, "title":ROLES[role], "personality":_pick(PERSONALITIES),
		"age":rng.randi_range(16 + rank * 2, 28 + rank * 4),
		"fame":rng.randi_range(FAME_MIN[rank], FAME_MIN[rank + 1] - 1),
		"gold":rng.randi_range(GOLD_MIN[rank], GOLD_MIN[rank + 1] - 1),
		"status":"준귀족" if rank >= 4 and rng.randf() < 0.3 else "평민",
		"origin":origin, "city":city, "adventurerRank":RANKS[rank], "grade":RANKS[rank],
		"level":level, "attributes":stats, "equipment":gear, "skills":[], "hideHelmet":false,
		"appearance":{"skin":rng.randi_range(1, 7), "eye":rng.randi_range(1, 8),
			"hair":rng.randi_range(1, 10 if gender == "여" else 17), "color":rng.randi_range(0, game.HAIR_COLORS.size() - 1)},
	}


func _stats(role: String, level: int) -> Dictionary:
	var stats := BASE.duplicate()
	var weights := PackedFloat32Array(WEIGHTS[role])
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


func _equipment(role: String, rank: int, stats: Dictionary) -> Dictionary:
	var weapon := _best(WEAPONS[role], "left", rank, stats)
	var gear := {}
	if not weapon.is_empty():
		gear.left = weapon
		# A grip override must not pair a two-handed sprite with a shield.
		var family: String = game.weapon_sprites[weapon].family
		if role == "bow":
			gear.right = "arrow"
		elif family.begins_with("one_") and int(game.data.items[weapon].hands) == 1:
			var shield := _best(SHIELDS, "right", rank, stats)
			if not shield.is_empty():
				gear.right = shield
	var style := "front"
	if role == "staff":
		style = "magic"
	elif role == "bow" or (role in ["sword", "spear"] and rng.randf() < 0.4):
		style = "light"
	for slot: String in ARMOR[style]:
		if slot == "head" and rng.randi_range(1, 100) > HELMET_CHANCE[rank]:
			continue
		var piece := _best(ARMOR[style][slot], slot, rank, stats)
		if not piece.is_empty():
			gear[slot] = piece
	return gear


func _best(pool: Array, slot: String, rank: int, stats: Dictionary) -> String:
	var best := -1
	var options := []
	for key: String in pool:
		var item: Dictionary = game.data.items.get(key, {})
		if slot not in item.get("slots", []):
			continue
		var tier := RANKS.find(item.grade)
		if tier < 0 or tier > rank or tier < best or not game.meets_requirements(item, stats):
			continue
		if slot == "body" and not game.armor_types.values().has(key):
			continue
		if slot == "head" and not game.helmet_ids.has(key):
			continue
		if slot in ["left", "right"] and not game.weapon_sprites.has(key):
			continue
		if tier > best:
			options.clear()
			best = tier
		options.append(key)
	return "" if options.is_empty() else _pick(options)


# Validate the saved snapshot without rerolling or reapplying today's balance to old gear.
static func valid(residents: Variant, items: Dictionary) -> bool:
	if not residents is Array or residents.size() != 100:
		return false
	var seen := {}
	for npc: Variant in residents:
		if not npc is Dictionary or not npc.has_all(["city", "equipment", "attributes", "appearance", "hideHelmet", "level", "age", "fame"]):
			return false
		for key in ["id", "name", "english", "gender", "role", "title", "adventurerRank", "status", "personality"]:
			if not npc.get(key) is String:
				return false
		if not npc.id.begins_with("adventurer_") or not npc.id.is_valid_identifier() or seen.has(npc.id) or not POPULATION.has(npc.city):
			return false
		seen[npc.id] = true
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
		for id in npc.equipment.values():
			if not id is String or not items.has(id):
				return false
	return true
