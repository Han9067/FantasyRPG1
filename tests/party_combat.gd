extends RefCounted

const Profiles := preload("res://scripts/companion_profiles.gd")


func run(suite: SceneTree) -> void:
	var game: Node = suite.game
	var original: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.player = original.duplicate(true)
	var p: Dictionary = game.player
	p.satiety = 100
	p.skills = {}
	var roster: Array = game.data.npcs + p.randomNpcs
	suite.check(roster.size() == 513, "all NPCs in the comparison roster")
	for npc: Dictionary in roster:
		var totals: Dictionary = game.npc_stats(npc)
		suite.check(totals.attacks.size() >= 1 and totals.attacks[0].power > 0, "attack for " + npc.id)
		if npc.equipment.values().has("jade_staff"):
			suite.check(totals.attacks[0].type == "jade_staff" and totals.magicAttack > 0, "NPC-only jade staff")
			continue
		p.items.clear()
		for slot: String in npc.equipment:
			p.items.append({"type":npc.equipment[slot], "slot":slot})
		p.attributes = npc.attributes.duplicate(true)
		var player_stats: Dictionary = game.stats()
		totals.erase("attacks")
		totals.erase("passives")
		suite.check(totals == player_stats, "player and NPC formulas agree for " + npc.id)

	game.player = original.duplicate(true)
	p = game.player
	p.party = {"members":["루크","리아","실버스텔라"]}
	p.erase("npcResources")
	p.satiety = 0
	p.skills = {"sword":{"level":20}, "shield":{"level":20}}
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions.filter(func(r): return r.id == "grassland")[0]
	field.size = Vector2(1920, 1080)
	suite.root.add_child(field)
	field.set_process(false)
	field.enemies.clear()
	var luke: Dictionary = field.party.actors[0]
	var lia: Dictionary = field.party.actors[1]
	var archer: Dictionary = field.party.actors[2]
	var stats: Dictionary = luke.combat
	suite.check(stats.attacks.size() == 1 and is_equal_approx(stats.attack, 14.55) and stats.defense == 25 and stats.magicDefense == 3, "shield and independent proficiencies")
	suite.check(lia.combat.magicAttack == 67.75 and lia.mp == 200, "individual magic equipment")
	suite.check(archer.combat.attacks.size() == 1 and is_equal_approx(archer.combat.attack, 33.9), "arrow applied once")
	var items: Array = p.items.duplicate(true)
	var stamina: float = p.sp
	var swing: Dictionary = field.party.begin_attack(luke, field.clock)
	suite.check(not field.party.begin_attack(archer, field.clock).is_empty() and p.items == items and p.sp == stamina, "NPC attacks never spend player inventory or SP")
	suite.check(luke.sp == 80 - swing.spCost and field.party.begin_attack(luke, field.clock).is_empty(), "hand timer and attack cost")
	var target: Dictionary = field._spawn("slime", field.position_on_map + Vector2(64, 0))
	target.hp = 100000
	field.enemies.append(target)
	suite.check(field.npc_weapon_hit(luke, target, swing) > 0, "companion contact resolves damage")
	field._hit_companion(luke, {"magicAttack":10}, 1.0, true)
	suite.check(luke.hp < 88 and lia.hp == 120, "companion takes own damage")
	luke.sp = 3.5
	game.recover_stamina(luke, stats, 0.7, 0.1)
	suite.check(luke.sp == 3.5, "post-swing recovery delay")
	game.recover_stamina(luke, stats, 0.8, 0.1)
	suite.check(is_equal_approx(luke.sp, 4.6), "own endurance after delay")
	lia.hp = 10
	lia.mp = 0
	lia.last_combat = field.clock
	field.party.recover_second(field.clock + 4)
	suite.check(lia.hp == 10 and lia.mp == 1, "equipment MP recovery in combat")
	field.party.recover_second(field.clock + 5)
	suite.check(lia.hp == 11 and lia.mp == 3, "natural recovery without player hunger")
	var row: Dictionary = game.social.member_rows()[0]
	var live: Dictionary = Profiles.profile(row, luke)
	suite.check(live.current[1] == 4 and live.stamina == luke.sp, "live stamina display floors only the label")
	field._enter_floor(1, false)
	suite.check(is_same(luke, field.party.actors[0]), "floor transfer preserves combat resources")
	field.party.store_resources()
	suite.check(Profiles.profile(row).stamina == luke.sp and p.npcResources.luke.size() == 3, "only current meters persist")
	field.free()
	game.player = original
	game.log_entries.assign(journal)
