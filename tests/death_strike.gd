extends "res://tests/raid_targeting.gd"

# Freeze the volunteers' AI and step only the real boss at the decision frames.
func tick(now: float) -> void:
	field.clock = now
	field._tick_enemy(boss, 0.0)


func first_cast() -> bool:
	reset()
	var strike = boss.technique
	guard.at = MID + Vector2.RIGHT * 150
	archer.at = MID + Vector2.UP * 180
	field.company.tactics.acquire(field, boss)
	boss.technique.lightning_ready_at = INF  # Isolate the sword rotation.
	# Isolate repeated sector attacks. The two-skill rotation has its own test.
	strike.flurry_ready_at = INF
	tick(7.99)
	check(not strike.active(), "four seconds from engagement")
	guard.at.x += 1
	tick(8.0)
	check(not strike.active(), "outside trigger distance")
	guard.at.x -= 1
	tick(8.0)
	check(strike.active() and boss.get("cast_key") == guard.id, "raid target at 150 px")
	for side in [-1, 1]:
		check(strike.contains(MID + Vector2(-100, side * 100)), "inclusive 135 degree edge")
		check(not strike.contains(MID + Vector2(-101, side * 100)), "rear safe quarter")
	check(not strike.contains(MID + Vector2.RIGHT * 181), "outside radius")

	# Only free melee fighters can back out between swings.
	var fighter: Dictionary = field.party.actors.filter(func(a): return a.has("melee"))[0]
	var previous: Vector2 = fighter.at
	fighter.at = MID + Vector2.RIGHT * 88
	field.clock = 8.1
	var front = field.company.front
	check(not front._retreat(field, fighter, strike, 0.1), "no instant reaction")
	field.clock = 8.8
	var start: Vector2 = fighter.at
	check(front._retreat(field, fighter, strike, 0.1) and fighter.at.x > start.x, "retreat from the telegraph")
	check(fighter.at.distance_to(start) <= fighter.combat.walkSpeed * 0.1 + 0.001, "limited by walking speed")
	fighter.at = previous

	# Both the original victim and the new taunter move during the warning.
	guard.at = MID + Vector2.LEFT * 64
	field.position_on_map = MID + Vector2.LEFT * 90
	field.provoke(boss, 3.0)
	tick(9.51)
	check(field.Threat.current(boss) == "player" and strike.direction == Vector2.RIGHT, "taunt cannot rotate the warning")
	check(archer.hp == archer.max_hp and game.player.hp == 400, "no early damage")
	field.position_on_map = MID + Vector2.DOWN * 100
	tick(9.52)
	check(guard.hp == guard.max_hp, "original victim escaped behind")
	check(archer.hp < archer.max_hp and game.player.hp < 400, "NPC on radius and player stepping in")
	var after := [game.player.hp, archer.hp]
	tick(9.87)
	tick(10.23)
	check(after == [game.player.hp, archer.hp], "no repeat damage during recovery")
	check(not strike.active() and not boss.has("cast_key") and not boss.has("cast_at"), "release aim")
	return true


func later_casts() -> bool:
	var strike = boss.technique
	# A west brazier blocks the line to a volunteer inside the sector.
	boss.at = Vector2(292, 330)
	archer.at = Vector2(292, 490)
	archer.hp = archer.max_hp
	guard.at = boss.at + Vector2(55, -25)
	guard.safe_until = 22.0
	field.position_on_map = boss.at + Vector2.RIGHT * 90
	tick(19.99)
	check(not strike.active(), "cooldown")
	tick(20.0)
	check(strike.active() and strike.contains(archer.at), "ready twelve seconds from cast start")
	field.skills.dodge_until = 22.0
	var before := [game.player.hp, archer.hp, guard.hp]
	tick(21.65)
	check(before == [game.player.hp, archer.hp, guard.hp], "dodge, blocked line, protected ally")
	tick(22.3)
	tick(32.0)
	check(strike.active(), "cast after recovery")
	boss.status = {"type":"기절", "damage":0, "until":34.0}
	tick(33.0)
	tick(33.6)
	check(not strike.active() and not boss.has("cast_key") and game.player.hp == before[0], "stun interrupts before contact")
	tick(44.0)
	check(strike.active(), "cast after stun expires")
	field._deal_damage(boss, int(boss.hp))
	check(not strike.active() and not boss.has("cast_key"), "defeat clears pending strike")
	return true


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
	check(first_cast(), "completed first cast tests")
	check(later_casts(), "completed later cast tests")
	print("Death strike failures ", failures)
	quit(1 if failures else 0)
