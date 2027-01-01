extends SceneTree

const SEEDS := [3978, 1, 2, 6, 7, 99, 168, 2000, 37244, 40103, 1077777, 100000023]
var game: Node
var failed := 0
var pairs := {}
var skills := {}

func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, reason: String) -> void:
	if not ok:
		failed += 1
		if failed <= 8:
			push_error(reason)


func verify(npc: Dictionary) -> void:
	var gear: Dictionary = npc.equipment
	var pref: String = npc.preferredWeapon
	var rank: int = game.AdventurerRoster.RANKS.find(npc.adventurerRank)
	var limits: Array = game.AdventurerRoster.SKILL_BUDGET[rank]
	check(game.AdventurerRoster.CombatStyle.loadout(gear, game.data.items) == pref, "loadout " + npc.id)
	check(game.AdventurerRoster.CombatStyle.style(pref) == npc.combatStyle, "style " + npc.id)
	check(game.data.items[gear.left].kind == npc.role, "primary role " + npc.id)
	var points := 0
	for key in npc.attributes:
		points += int(npc.attributes[key])
	check(points == 49 + npc.level, "level " + npc.id)
	for slot in gear:
		var item: Dictionary = game.data.items[gear[slot]]
		check(slot in item.slots and game.meets_requirements(item, npc.attributes), "invalid gear " + npc.id)
	if pref == "dual":
		var pair := [npc.role, game.data.items[gear.right].kind]
		pair.sort()
		pairs["/".join(pair)] = true
		check(game.npc_stats(npc).attacks.size() == 2, "second attack " + npc.id)
	var known := {}
	var has_attack := false
	for entry in npc.skills:
		var id: String = entry.id
		check(id not in known and id in game.data.active, "skill " + npc.id + " " + id)
		known[id] = true
		skills[id] = skills.get(id, 0) + 1
		if id == "taming":
			continue
		var skill: Dictionary = game.data.active[id]
		if skill.get("requiredWeapon") in [npc.role, "melee"]:
			has_attack = true
		var grade: String = skill.get("grade", game.data.items.get("book_" + id, {}).get("grade", ""))
		check(id == "magic_arrow" or game.AdventurerRoster.RANKS.find(grade) in range(rank + 1), "skill rank " + id)
		check(entry.level >= limits[2] and entry.level <= limits[3], "skill level " + id)
		check(id in ["dash", "magic_arrow", "taunt"] or skill.get("requiredWeapon") == npc.role
			or (skill.get("requiredWeapon") == "shield" and pref.ends_with("_shield"))
			or (skill.get("requiredWeapon") == "melee" and npc.role in ["sword", "axe", "mace", "spear", "polearm"])
			or (npc.role == "staff" and id in game.AdventurerRoster.ATTACK_MAGIC), "skill role " + id)
	var guard := rank > 0 and pref.ends_with("_shield")
	check(known.has("taunt") == guard and known.has("shield_block") == guard, "guard basics " + npc.id)
	var advanced := int(known.has("defensive_stance")) + int(known.has("shield_bash"))
	check(advanced == (mini(2, rank - 1) if guard else 0), "shield skill by rank " + npc.id)
	if guard:
		check(has_attack, "shield skills leave an attack slot " + npc.id)
		known.erase("taunt")
		known.erase("shield_block")
	check(known.has("magic_arrow") == (pref == "staff"), "magic arrow " + npc.id)
	check(known.has("taming") == (not game.social.pets(npc.id).is_empty()), "taming " + npc.id)
	known.erase("taming")
	check(known.size() <= limits[1] and (rank == 0 or not known.is_empty()), "skill count " + npc.id)


func verify_catalog() -> void:
	var items: Dictionary = game.data.items
	var labels := {}
	for npc: Dictionary in game.data.npcs:
		var pref: String = game.CombatStyle.loadout(npc.equipment, items)
		check(npc.preferredWeapon == pref and npc.combatStyle == game.CombatStyle.style(pref), "catalog " + npc.name)
		labels[npc.id] = pref
	check(labels.size() == 13 and Array(labels.values()).count("") == 5, "unarmed residents stay unassigned")
	check(labels.luke == "sword_shield" and labels.russ == "sword" and labels.theoreon == "polearm", "unique weapons")
	var party: GDScript = load("res://scripts/field_party.gd")
	var preview: Control = load("res://scripts/adventurer_preview.gd").new()
	var luke: Dictionary = game.social.person("luke")
	for id in ["shield_block", "taunt"]:
		check(luke.skills.any(func(skill): return skill.id == id and skill.level == 4),
			"Luke's guard skills come from the catalog")
	var actor: Dictionary = party.combatant(preview, party.Profiles.profile({"id":"luke", "npc":luke}), 0)
	check(actor.combatBehavior == "melee_defense" and not actor.ranged, "shield starts as guard")
	var bags: Dictionary = game.player.get_or_add("npcBags", {})
	for weapon: Array in [["broadsword", "dual", "melee_attack"], ["hunting_bow", "bow", "ranged"], ["jade_staff", "staff", "magic"]]:
		var equipment := [{"type":"footman_sword","slot":"left"},{"type":weapon[0],"slot":"right"}] if weapon[1] == "dual" else [{"type":weapon[0],"slot":"left"}]
		bags.luke = {"items":equipment}
		var changed: Dictionary = game.social.person("luke")
		party._apply_loadout(actor, preview, party.Profiles.profile({"id":"luke","npc":changed}))
		check(game.CombatStyle.loadout(changed.equipment, items) == weapon[1] and actor.combatBehavior == weapon[2], "on swap " + weapon[1])
		check(changed.combatStyle == "melee" and changed.preferredWeapon == "sword_shield", "keep personal preference")
	bags.erase("luke")
	preview.free()


func verify_guard_migration() -> void:
	var saved: Dictionary = game.player.duplicate(true)
	var existing := {}
	var borrowed := ""
	for npc in saved.randomNpcs:
		npc.skills = npc.skills.filter(func(s): return s.id not in ["shield_block", "defensive_stance", "shield_bash"])
		if existing.is_empty() and npc.adventurerRank == "E" and npc.preferredWeapon.ends_with("_shield"):
			existing = npc
			npc.skills.append({"id":"shield_bash", "level":7})
		if borrowed.is_empty() and npc.adventurerRank == "E" and npc.preferredWeapon == "sword":
			borrowed = npc.id
	check(not existing.is_empty() and not borrowed.is_empty(), "E guard and swordsman fixtures")
	saved.npcBags = {existing.id:{"gold":1, "items":[]}, borrowed:{"gold":1, "items":[
		{"type":"sword", "slot":"left", "quantity":1}, {"type":"buckler", "slot":"right", "quantity":1}]}}
	var migrated := saved.duplicate(true)
	var replay := saved.duplicate(true)
	check(game._prepare_journey(migrated, []) and game._prepare_journey(replay, []), "pre-shield journey loads")
	check(migrated.randomNpcs == replay.randomNpcs, "repeated migration is deterministic")
	check(game._prepare_journey(replay, []) and migrated.randomNpcs == replay.randomNpcs, "no duplicate shield awards")
	for i in saved.randomNpcs.size():
		var before: Dictionary = saved.randomNpcs[i]
		var after: Dictionary = migrated.randomNpcs[i]
		check(after.skills.slice(0, before.skills.size()) == before.skills, "keeps previous skill order and levels")
		if before.id == existing.id:
			check(after.skills.size() == before.skills.size() + 1 and after.skills.back().id == "shield_block",
				"E specialist keeps its choice and gains block even with shield unequipped")
		elif before.id == borrowed:
			check(after.skills == before.skills, "equipping a shield later does not grant skills")
		else:
			for entry in game.player.randomNpcs[i].skills:
				check(entry in after.skills, "backfill only the missing techniques")


func run() -> void:
	game = root.get_node("Game")
	var ui: Node = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	var identity := {"name":"테스트", "age":22, "gender":0, "skin":1, "eye":1, "hair":1, "color":0, "armor":"Shirt",
		"attributes":game.AdventurerRoster.BASE.duplicate(), "weapon":ui.sheet.weapons.TrainingSword}
	for seed_value in SEEDS:
		game.start(identity.duplicate(true), 1, seed_value)
		var residents: Array = game.player.randomNpcs
		var totals := {}
		var cities := {}
		check(game.AdventurerRoster.valid(residents, game.data.items), "invalid roster")
		check(game.player.npcParties.size() == 70, "party count")
		for npc: Dictionary in residents:
			verify(npc)
			totals[npc.preferredWeapon] = totals.get(npc.preferredWeapon, 0) + 1
			var local: Dictionary = cities.get_or_add(npc.city, {})
			local[npc.combatStyle] = true
			if npc.skills.any(func(s): return s.id == "taunt"):
				local.guard = true
		check(totals == game.AdventurerRoster.PREFERENCES, "population mix")
		for city in game.AdventurerRoster.POPULATION:
			check(cities[city].has_all(["melee", "ranged", "magic", "guard"]), "missing specialty city %d" % city)
		if seed_value == SEEDS[0]:
			verify_catalog()
			verify_guard_migration()
			print("seed ", seed_value, " profiles ", totals, " skills ", skills)
	check(pairs.size() == 6, "all pairings are reachable")
	var builder = game.AdventurerRoster.new(game)
	var fresh: Array = builder.generate(101)
	check(fresh == builder.generate(101), "profile determinism")
	var old := fresh.slice(0, game.AdventurerRoster.LEGACY_TOTAL)
	for npc in old:
		npc.erase("preferredWeapon")
		npc.erase("combatStyle")
	var saved := old.duplicate(true)
	var expanded: Array = builder.generate(202, old)
	check(expanded.slice(0, old.size()) == saved and game.AdventurerRoster.valid(expanded, game.data.items), "legacy expansion keeps every original record")
	print("ROSTER STYLES ", SEEDS.size() * game.AdventurerRoster.TOTAL, " NPCs, ", pairs.size(), " dual combinations, errors ", failed)
	quit(1 if failed else 0)
