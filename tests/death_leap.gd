extends "res://tests/death_strike.gd"


func fixed_target() -> void:
	reset()
	var skill = boss.technique
	var center := MID + Vector2.RIGHT * 220
	archer.at = center
	field.threat.record(field, boss, archer, 100)
	boss.technique.lightning_ready_at = INF  # Isolate the sword rotation.
	tick(9.99)
	check(not skill.active(), "six seconds from engagement")
	archer.at.x -= 1
	tick(10.0)
	check(not skill.active(), "219 px too close")
	archer.at = MID + Vector2.RIGHT * 481
	tick(10.0)
	check(not skill.active(), "481 px too far")
	archer.at = center
	tick(10.0)
	check(skill.leap != null and skill.sound == null, "silent leap at 220 px")
	check(skill.origin == center and boss.get("cast_key") == archer.id, "current target even with nearby guard")
	check(skill.leap_ready_at == 28.0, "18 seconds from cast start")
	tick(10.55)
	check(boss.at == MID, "grounded during windup")
	field.clock = 10.8
	var shooter = archer.shooter
	check(shooter._retreat(field, archer, boss, 220, 0.1) and archer.at.x > center.x, "retreat from the fixed point")
	archer.at = center + Vector2.RIGHT * 121
	field.position_on_map = center + Vector2.DOWN * 120
	field.provoke(boss, 3.0)
	tick(10.92)
	check(field.Threat.current(boss) == "player" and skill.origin == center, "taunt cannot move the landing circle")
	check(boss.at.x > MID.x and boss.at.x < center.x, "travel between launch and impact")
	check(field._airborne(boss) and is_equal_approx(field._enemy_bounds(boss, true).position.y - field._enemy_bounds(boss).position.y, 140.0),
		"airborne hit box follows the knight above its shadow")
	tick(11.27)
	check(game.player.hp == 400 and skill.cuts == 0, "no damage in flight")
	# Reuse the same physical damage roll with the player as the only victim.
	seed(1234)
	var expected: int = field._monster_damage(boss.combat, game.stats(), 1.15, false, "normal")
	seed(1234)
	tick(11.28)
	check(game.player.hp == 400 - expected, "115% physical damage on the rim")
	check(not field._airborne(boss), "grounded at impact")
	check(archer.hp == archer.max_hp, "target escaped the fixed circle")
	check(boss.at.distance_to(center) < 120 and field._passable(boss.at), "land inside circle on valid ground")
	tick(11.28)
	tick(12.09)
	check(game.player.hp == 400 - expected and skill.cuts == 1, "single hit even on a repeated tick")
	check(not skill.active() and not boss.has("cast_key"), "aim released after recovery")
	field.position_on_map = boss.at + Vector2.RIGHT * 130
	tick(14.99)
	check(not skill.active(), "at least five seconds before the next sword skill")


func cover_and_interruptions() -> void:
	var skill = boss.technique
	# The west brazier blocks pursuit from the south and shields the guard on impact.
	field.position_on_map = Vector2(292, 352)
	guard.at = Vector2(292, 468)
	archer.at = Vector2(367, 352)
	boss.at = Vector2(772, 352)
	tick(27.99)
	check(not skill.active(), "cooldown still running")
	boss.at = Vector2(292, 650)
	tick(28.0)
	check(not skill.active(), "no leap through brazier")
	boss.at = Vector2(772, 352)
	tick(28.0)
	check(skill.leap != null and boss.humanoid.facing == -1, "leftward leap at 480 px")
	field.skills.dodge_until = 29.5
	var before: int = game.player.hp
	tick(29.4)
	check(skill.released and archer.hp < archer.max_hp, "slow frame still hits nearby NPC")
	check(game.player.hp == before and guard.hp == guard.max_hp, "player dodge and NPC cover")
	tick(30.1)
	field.position_on_map = boss.at + Vector2.RIGHT * 300
	field.clock = 46.0
	field.provoke(boss, 3.0)
	tick(48.9)
	check(not skill.active(), "no leap under active taunt")
	tick(49.0)
	check(skill.leap != null, "leap after taunt expires")
	tick(49.8)
	check(field._airborne(boss), "cross the floor before the interruption")
	boss.status = {"type":"기절", "damage":0, "until":50.5}
	tick(49.9)
	tick(50.3)
	check(not field._airborne(boss) and field._passable(boss.at), "cancel on walkable ground")
	check(not skill.active() and not boss.has("cast_key") and game.player.hp == before, "stun cancels pending landing")
	check(skill.leap_ready_at == 67.0, "stun retains cooldown")
	field.position_on_map = boss.at + Vector2.RIGHT * 300
	tick(67.0)
	check(skill.leap != null, "ready again")
	field._deal_damage(boss, int(boss.hp))
	check(not skill.active() and not boss.has("cast_key"), "defeat clears leap")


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
	fixed_target()
	cover_and_interruptions()
	print("Death leap failures ", failures)
	quit(1 if failures else 0)
