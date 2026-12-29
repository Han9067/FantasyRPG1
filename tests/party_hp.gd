extends RefCounted

const Brood := preload("res://scripts/field_queen_brood.gd")


func run(s: SceneTree) -> void:
	var game: Node = s.game
	var old: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	var catalog: Dictionary = game.data.monsters.duplicate(true)
	var xp: int = game.kill_xp("queen_spider")
	for n in 4:
		var p := old.duplicate(true)
		game.player = p
		p.party = {"members":["루크", "리아", "실버스텔라"].slice(0, n)}
		p.companions = [{"kind":"wolf", "hp":80}]
		for key in ["npcResources", "npcCompanions", "raid"]:
			p.erase(key)
		var f: Control = load("res://scripts/expedition.gd").new()
		f.region = game.data.regions.filter(func(a): return a.id == "grassland")[0]
		f.size = Vector2(1920, 1080)
		s.root.add_child(f)
		f.set_process(false)
		s.check(f.party.actors.size() == n and f.field_companions[0].combat.max == 80, "only deployed NPCs count")
		var ordinary: int = [100, 105, 110, 115][n]
		for enemy in f.enemies:
			var base: Dictionary = game.monster_stats(enemy.kind, enemy.weapon)
			s.check(enemy.hp == floori(base.max * ordinary / 100.0) and enemy.hp == enemy.combat.max
				and enemy.combat.damage == base.damage and enemy.combat.defense == base.defense, "first-floor HP only")
		for kind: String in f.TEST_BOSSES:
			var boss: Dictionary = f._spawn(kind, f.position_on_map)
			var percent: int = 100 if kind == "death_knight" else [100, 110, 120, 145][n]
			s.check(boss.hp == floori(catalog[kind].max * percent / 100.0) and boss.hp == boss.combat.max, "boss HP " + kind)
			if kind == "queen_spider":
				s.check(boss.hp == [1040, 1144, 1248, 1508][n] and game.kill_xp(kind) == xp, "same scaling for queen, fixed XP")
				boss.animal_skills.engage(0)
				boss.animal_skills.last_brood = 0
				boss.hp = floori(boss.combat.max * 0.7)
				s.check(boss.animal_skills._brood_ready(boss, 12), "queen brood at 70% of combat HP")
				boss.hp += 1
				s.check(not boss.animal_skills._brood_ready(boss, 12), "queen brood above 70%")
				boss.flights = [{"start": -5.0, "at": boss.at}]
				Brood.advance(f, boss)
				var egg: Dictionary = f.enemies.pop_back()
				s.check(egg.hp == Brood.EGG_HP, "egg keeps fixed HP")
				Brood.tick_egg(f, egg)
				s.check(egg.hp == floori(190 * ordinary / 100.0), "hatched spider receives ordinary HP")
		if n == 3:
			_test_transitions(s, f)
		f._finish()
		f.free()
		if n == 3:
			var again: Control = load("res://tests/party_care.gd").new()._enter(s)
			s.check(again.party.actors.size() == 2 and again._spawn("queen_spider", Vector2.ZERO).hp == 1248,
				"recount only on next expedition, excluding the wounded")
			again._finish()
			again.free()
	s.check(game.data.monsters == catalog, "party scaling never mutates monster definitions")
	game.player = old
	game.log_entries.assign(journal)


func _test_transitions(s: SceneTree, f: Control) -> void:
	f._hurt_companion(f.party.actors[0], 10000)
	var slime: Dictionary = f._spawn("slime", f.position_on_map + Vector2.RIGHT * 400)
	slime.hp = 0
	f.clock = 2.0
	f._advance_enemy(slime, 0.1)
	s.check(slime.hp == 32 and slime.combat.max == 32, "respawn retains departure count and floors once")
	var wolf: Dictionary = f._spawn("wolf", f.position_on_map)
	f.enemies.append(wolf)
	s.check(wolf.hp == 92, "wild wolf gets party HP")
	wolf.hp = 69
	s.game.player.attributes.cha = 200
	f.skills.tame(wolf, 1)
	s.check(s.game.player.companions.back().hp == 60 and f.field_companions.back().combat.max == 80,
		"taming transfers percentage, not bonus HP")
	var first: Dictionary = f.enemies[0]
	first.hp -= 1
	f._enter_floor(1, false)
	s.check(f._spawn("queen_spider", f.position_on_map).hp == 1508, "party KO and new floor retain four-person HP")
	f._enter_floor(0, true)
	s.check(is_same(first, f.enemies[0]) and first.hp == first.combat.max - 1, "returning does not heal or stack")
