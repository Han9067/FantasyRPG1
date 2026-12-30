extends "res://tests/death_strike.gd"


func layout_checks() -> void:
	seed(5089)
	# Centre, northern ledge, west brazier, southern passage and a bevel.
	for point: Vector2 in [MID, Vector2(1152, 269), Vector2(292, 362), Vector2(1152, 1184), Vector2(126, 490)]:
		boss.at = point
		check(field._passable(point), "valid test position")
		for trial in 32:
			var storm = boss.technique.Lightning.new(field, boss)
			check(storm.centers.size() == 8, "eight bolts at %s" % point)
			check(storm.visible_count(0) == 1 and storm.impacts[0] == 1.32, "independent warning clock")
			for i in storm.centers.size():
				var center: Vector2 = storm.centers[i]
				check(field._passable(center) and field._clear_line(point, center), "walkable, visible center")
				check(storm.visible_count(storm.impacts[i] - 1.32) == i + 1, "staggered appearance")
				if i:
					var gap: float = storm.impacts[i] - storm.impacts[i - 1]
					check(gap >= 0.07999 and gap <= 0.18001, "bounded interval")
				for j in i:
					check(center.distance_to(storm.centers[j]) >= 161, "clear separation")


func cast_and_evade() -> void:
	reset()
	var skill = boss.technique
	archer.at = MID + Vector2.RIGHT * 200
	field.threat.record(field, boss, archer, 100)
	tick(18.99)
	check(not skill.active(), "no storm before 15 seconds from engagement")
	archer.at.x = MID.x + 481
	tick(19.0)
	check(not skill.active(), "481 outside range")
	archer.at.x -= 1
	tick(19.0)
	var storm = skill.lightning
	check(storm != null and skill.sound == null, "silent spell at 480, priority over leap")
	if not storm:
		return
	check(skill.lightning_ready_at == 41.0, "22 seconds from start")
	check(storm.spell.magicAttack == 100 and boss.combat.magicAttack == 5, "spell power isolated from boss stats")
	check(storm.visible_count(-0.01) == 0, "no warning before the cast")
	var locked: PackedVector2Array = storm.centers.duplicate()
	field.provoke(boss, 3.0)
	var center: Vector2 = storm.centers[0]
	guard.at = center
	archer.at = center
	field.clock = 19.0 + 0.35
	check(not field.company.front._retreat(field, guard, skill, 0.1), "melee reaction delay")
	field.clock = 19.0 + 0.75
	check(field.company.front._retreat(field, guard, skill, 0.1) and guard.at != center, "melee moves")
	check(archer.shooter._retreat(field, archer, boss, 300, 0.1) and archer.at != center, "ranged moves")
	check(archer.at.distance_to(center) <= archer.combat.walkSpeed * 0.1 + 0.001, "walk speed limit")

	guard.at = center
	guard.safe_until = 21.0
	archer.at = MID
	field.position_on_map = center + center.direction_to(MID) * 75.0
	tick(20.31)
	check(skill.cuts == 0 and game.player.hp == 400, "no hit from descending leader")
	seed(807)
	var expected: int = field._monster_damage(storm.spell, game.stats(), 1.0, true, "electric")
	seed(807)
	tick(20.32)
	check(skill.cuts == 1 and game.player.hp == 400 - expected, "electric magic on the rim")
	check(guard.hp == guard.max_hp and storm.centers == locked, "protected ally and fixed positions after taunt")
	tick(20.32)
	field.position_on_map = storm.centers[1]
	archer.at = storm.centers[-1]
	var original: Dictionary = archer.combat
	archer.combat = original.duplicate()
	archer.combat.magicResistance = {"electric":50.0}
	seed(607)
	var loss: int = field._monster_damage(storm.spell, archer.combat, 1.0, true, "electric")
	seed(607)
	tick(19.0 + storm.impacts[-1])
	check(archer.hp == archer.max_hp - loss, "NPC electric resistance applies")
	archer.combat = original
	check(skill.cuts == 8 and skill.released and archer.hp < archer.max_hp, "all due strikes resolved on slow frame")
	check(storm.victims.size() == 2 and game.player.hp == 400 - expected, "no second hit after changing circles")
	guard.at = archer.at
	tick(19.0 + storm.impacts[-1] + 0.45)
	check(guard.hp == guard.max_hp, "floor glow has no damage")
	tick(22.5)
	check(not skill.active() and not boss.has("cast_key"), "finish and release aim")
	field.position_on_map = MID + Vector2.DOWN * 60
	tick(23.99)
	check(not skill.active(), "five seconds between different spells")
	tick(24.0)
	check(skill.flurry != null, "available sword technique follows storm")
	tick(27.2)


func interruptions() -> void:
	var skill = boss.technique
	guard.hp = 0
	archer.hp = 0
	field.position_on_map = MID + Vector2.UP * 195
	tick(40.99)
	check(not skill.active(), "cooldown still running")
	tick(41.0)
	check(skill.lightning != null, "ready again at 22 seconds")
	if not skill.lightning:
		return
	field.position_on_map = skill.lightning.centers[0]
	field.skills.dodge_until = 42.35
	var before: int = game.player.hp
	tick(42.32)
	check(game.player.hp == before and skill.cuts == 1, "dash dodges first bolt")
	field.position_on_map = skill.lightning.centers[1]
	boss.status = {"type":"기절", "damage":0, "until":44.0}
	tick(42.36)
	tick(43.8)
	check(not skill.active() and game.player.hp == before and skill.lightning_ready_at == 63.0, "stun cancels remaining hits only")
	field.position_on_map = MID + Vector2.RIGHT * 90
	tick(63.0)
	check(skill.lightning != null, "storm priority in melee")
	field._deal_damage(boss, int(boss.hp))
	check(skill.lightning == null and not skill.active() and not boss.has("cast_key"), "death clears pending hits")


func run() -> void:
	game = root.get_node("Game")
	ui = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	role = "mace"
	if loadout(0).is_empty():
		quit(1)
		return
	game.raid.acknowledge("ready")
	check(game.raid.depart(), "depart")
	ui._enter_field(ui.Expedition.RAID_TEST)
	field = ui.field
	field.set_process(false)
	boss = field.enemies[0]
	guard = field.party.actors[2]
	archer = field.party.actors[0]
	layout_checks()
	cast_and_evade()
	interruptions()
	print("Black lightning failures ", failures)
	quit(1 if failures else 0)
