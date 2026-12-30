extends "res://tests/death_strike.gd"

# Reproduce the wall, rear wedge and unmarked archer failures with real
# attack shapes, actor speeds and arena collision. No automatic party AI
# in these isolated checks. The last case advances the entire company.
const STEP := 1.0 / 30.0
var fighter: Dictionary


func _cast(center: Vector2, target: Vector2, kind: String) -> void:
	reset()
	boss.at = center
	boss.technique = field.DeathStrike.new()
	var skill = boss.technique
	field.position_on_map = target
	field.threat.record(field, boss, {}, 1000)
	field.clock = 24.0
	skill.ready_at = field.clock if kind == "strike" else INF
	skill.flurry_ready_at = field.clock if kind == "flurry" else INF
	skill.leap_ready_at = field.clock if kind == "leap" else INF
	skill.lightning_ready_at = INF
	check(skill.try_skill(field, boss, center.distance_to(target)), "cast " + kind)
	for actor: Dictionary in field.party.actors:
		actor.hp = 0
		actor.erase("station")
		actor.focus = boss
		actor.raid_hold = false
		if actor.ranged:
			actor.shooter.cancel()
		else:
			actor.melee.cancel()


func _escape(actor: Dictionary, start: Vector2) -> Vector2:
	var skill = boss.technique
	actor.hp = actor.max_hp
	actor.at = start
	check(skill.contains(start), "start inside telegraph")
	var safe := false
	for i in 90:
		field.clock = skill.started + i * STEP
		skill.advance(field, boss)
		if skill.released:
			break
		var before: Vector2 = actor.at
		if actor.ranged:
			actor.shooter._retreat(field, actor, boss, actor.at.distance_to(boss.at), STEP)
		else:
			field.company.front._retreat(field, actor, skill, STEP)
		check(before.distance_to(actor.at) <= actor.combat.walkSpeed * STEP + 0.001, "walk speed")
		check(field._open_segment(before, actor.at), "walkable segment")
		check(not safe or not skill.contains(actor.at), "stay outside during all cuts")
		safe = safe or not skill.contains(actor.at)
	check(safe and skill.released and actor.hp == actor.max_hp, "safe through last impact")
	var result: Vector2 = actor.at
	skill.cancel(field, boss)
	return result


func geometry() -> void:
	_cast(Vector2(200,740), Vector2(200,840), "strike")
	var exit := _escape(fighter, Vector2(147,740))
	check(exit.y < 740 and exit.distance_to(boss.at) < 180, "use rear quarter at west wall")
	_cast(MID, MID + Vector2.DOWN * 100, "strike")
	_escape(archer, MID + Vector2.RIGHT * 160)
	_cast(Vector2(1152,940), Vector2(1152,1040), "flurry")
	exit = _escape(fighter, Vector2(1152,1120))
	check(exit.y > 1180 and exit.y < 1186, "reduce padding at south wall")
	var mage: Dictionary = field.party.actors[1]
	var center := MID + Vector2.RIGHT * 300
	_cast(MID, center, "leap")
	exit = _escape(mage, center)
	var ordinal: int = mage.ordinal
	mage.ordinal = 5
	_cast(MID, center, "leap")
	check(exit.is_equal_approx(_escape(mage, center)), "roster order does not change reflexes")
	mage.ordinal = ordinal


func timing() -> void:
	_cast(MID, MID + Vector2.DOWN * 90, "flurry")
	var skill = boss.technique
	var front = field.company.front
	fighter.hp = fighter.max_hp
	fighter.at = MID + Vector2.RIGHT * 53
	fighter.station = {"index":0, "offset":Vector2.RIGHT * 53, "blocked":0.0}
	fighter.sp = fighter.combat.sp
	fighter.next_attack = field.clock
	var sp: int = fighter.sp
	field.clock += 0.36
	front.advance(field, fighter, STEP)
	check(not fighter.melee.active and fighter.sp == sp, "skip a swing that leaves no escape time")
	var hand = fighter.melee.hands[0]
	fighter.melee.active = hand
	field.clock += 0.5
	check(not front._retreat(field, fighter, skill, STEP) and fighter.melee.active != null, "preserve paid contact")
	fighter.melee.elapsed = hand.duration * 0.9
	check(front._retreat(field, fighter, skill, STEP) and not fighter.melee.active, "leave after contact")
	skill.cancel(field, boss)


func company() -> void:
	_cast(Vector2(182,506), Vector2(182,606), "flurry")
	var skill = boss.technique
	var volunteers: Array[Dictionary] = field.party.actors
	var before := PackedVector2Array()
	for actor in volunteers:
		actor.hp = actor.max_hp
		actor.at = boss.at + Vector2.RIGHT.rotated((actor.ordinal - 1) * TAU / 11) * 53
		actor.goal = actor.at
		actor.next_attack = 28.0
		before.append(actor.at)
	var escaped := {}
	for step in 82:
		field.clock = skill.started + STEP * step
		skill.advance(field, boss)
		if skill.released:
			break
		field.company.advance(field, STEP, game.stats())
		check(field.company._paths <= 2, "ordinary path budget")
		for i in volunteers.size():
			var actor: Dictionary = volunteers[i]
			check(field._open_segment(before[i], actor.at), "corner segment including separation")
			before[i] = actor.at
			if not skill.contains(actor.at):
				escaped[i] = true
			else:
				check(not escaped.has(i), "no re-entry while trying to return to station")
	check(escaped.size() >= 6, "escape in crowded corner")
	skill.cancel(field, boss)
	field.company.advance(field, STEP, game.stats())
	check(field.company.front.evasion._plans.is_empty(), "forget cancelled warnings")


func run() -> void:
	game = root.get_node("Game")
	ui = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	role = "bow"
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
	fighter = field.party.actors[3]
	geometry()
	timing()
	company()
	print("Raid evasion failures ", failures)
	quit(1 if failures else 0)
