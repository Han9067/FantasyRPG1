extends "res://tests/death_strike.gd"


func check_damage(before: int, hits: int) -> void:
	var attack: float = boss.combat.damage
	var base := attack * attack / (attack + float(game.stats().defense))
	var low := maxi(1, roundi(floorf(base * 0.90) * 0.20))
	var high := maxi(1, roundi(floorf(base * 1.10) * 0.20))
	var damage: int = before - game.player.hp
	check(damage >= low * hits and damage <= high * hits, "20%% physical damage for %d cuts" % hits)


func six_cuts() -> void:
	reset()
	var skill = boss.technique
	guard.at = MID + Vector2.RIGHT * 180
	archer.at = MID + Vector2.UP * 241
	field.company.tactics.acquire(field, boss)
	boss.technique.lightning_ready_at = INF  # Isolate the sword rotation.
	tick(13.99)
	check(not skill.active(), "wait ten seconds after engagement")
	guard.at.x += 1
	tick(14.0)
	check(not skill.active(), "181 px outside activation")
	guard.at.x -= 1
	tick(14.0)
	check(skill.flurry != null and skill.sound == null, "silent flurry at 180 px")
	check(skill.flurry_ready_at == 38.0, "24 second cooldown from cast start")
	guard.safe_until = 15.9
	field.position_on_map = MID + Vector2.LEFT * 240
	field.provoke(boss, 3.0)
	tick(15.81)
	check(field.Threat.current(boss) == "player" and boss.at == MID, "taunt keeps flurry in place")
	check(game.player.hp == 400 and skill.cuts == 0, "sword gesture adds no hit")
	tick(15.82)
	check_damage(400, 1)
	check(guard.hp == guard.max_hp and archer.hp == archer.max_hp, "ally protection and 241 px")
	check(not skill.released and skill.cuts == 1, "circle stays dangerous after first hit")
	var before: int = game.player.hp
	tick(15.82)
	check(game.player.hp == before, "same clock cannot hit twice")
	field.position_on_map.x -= 1
	tick(15.98)
	check(game.player.hp == before and guard.hp < guard.max_hp, "leave radius while protection expires")
	field.position_on_map = MID + Vector2.UP * 80
	field.skills.dodge_until = 16.25
	tick(16.14)
	check(game.player.hp == before, "dash avoids one cut")
	# One slow frame spans all three remaining hits.
	tick(16.62)
	check_damage(before, 3)
	check(skill.released and skill.cuts == 6 and skill.sound == null, "six cuts without audio")
	before = game.player.hp
	tick(17.13)
	check(game.player.hp == before and not skill.active() and not boss.has("cast_key"), "clean recovery")


func cooldown_and_interrupt() -> void:
	var skill = boss.technique
	tick(18.99)
	check(not skill.active(), "no immediate sector follow-up")
	tick(19.0)
	check(skill.active() and skill.flurry == null, "sector allowed after five seconds")
	tick(21.3)
	boss.at = Vector2(292, 330)
	field.position_on_map = boss.at + Vector2.RIGHT * 160
	archer.at = Vector2(292, 490)
	tick(37.99)
	check(not skill.active(), "flurry cooldown still running")
	field.position_on_map = boss.at + Vector2.RIGHT * 120
	tick(38.0)
	check(skill.flurry != null and skill.cuts == 0, "flurry takes priority when both skills are ready")
	tick(40.0)
	check(skill.cuts == 2 and archer.hp == archer.max_hp, "brazier covers both hits")
	var before: int = game.player.hp
	boss.status = {"type":"기절", "damage":0, "until":42.0}
	tick(40.05)
	tick(41.2)
	check(not skill.active() and game.player.hp == before, "stun cancels remaining hits")
	check(skill.flurry_ready_at == 62.0, "interruption keeps cooldown")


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
	six_cuts()
	cooldown_and_interrupt()
	print("Death flurry failures ", failures)
	quit(1 if failures else 0)
