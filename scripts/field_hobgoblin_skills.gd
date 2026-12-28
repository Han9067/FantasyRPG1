extends RefCounted

const Humanoid := preload("res://scripts/field_humanoid.gd")
const Visuals := preload("res://scripts/field_hobgoblin_fx.gd")
const Dash := preload("res://scripts/field_hobgoblin_dash.gd")
const MOON_WINDUP := 0.65
const MOON_SPEED := 480.0
const MOON_RANGE := 600.0
const MOON_RECOVERY := 0.5
const WARNING := 1.0
const RUSH := 0.15
const ARRIVAL := WARNING + RUSH
const FLURRY := 0.8
const RECOVERY := 1.5
const RADIUS := 140.0
const STRIKES := 5

enum Phase { READY, CRESCENT, FLURRY }
var phase := Phase.READY
var started := 0.0
var moon_ready := 0.0
var flurry_ready := 0.0
var origin := Vector2.ZERO
var target := Vector2.ZERO
var direction := Vector2.RIGHT
var hits := 0
var wave := false
var distance := 0.0
var previous_time := 0.0
var targets: Array[Dictionary] = []


func active() -> bool:
	return phase != Phase.READY


func _watch(field: Control) -> void:
	targets.clear()
	targets.append({"ally": {}, "at": field.position_on_map, "hit": false})
	for ally: Dictionary in field.allied_units():
		if ally.hp > 0:
			targets.append({"ally": ally, "at": ally.at, "hit": false})


func try_skill(field: Control, actor: Dictionary, gap: float) -> bool:
	var now: float = field.clock
	if active() or wave or actor.humanoid.duration > 0 or actor.dash.active():
		return false
	if now < actor.dash.dodge_until + Dash.RECOVERY and actor.dash.dodge_until > 0:
		return false
	var can_flurry: bool = actor.hp <= Game.data.monsters.hobgoblin.max * 0.4 and now >= flurry_ready
	if can_flurry and gap < 100:
		return actor.dash.make_space(field, actor)
	if can_flurry and gap >= 100 and gap <= 400 and field._open_segment(actor.at, field.target_feet(actor)):
		phase = Phase.FLURRY
		flurry_ready = now + 15.0
		hits = 0
	elif gap >= 120 and gap <= 450 and now >= moon_ready:
		# Keep the existing opening dash at close range. Further out, lead with the wave.
		if gap >= Dash.MIN_RANGE and gap <= 240 and now >= actor.dash.ready_at and field._open_segment(actor.at, field.target_feet(actor)):
			return false
		phase = Phase.CRESCENT
		moon_ready = now + 7.0
		distance = 0
	else:
		return false
	origin = actor.at
	target = field.target_feet(actor)
	direction = origin.direction_to(target)
	started = now
	previous_time = now
	actor.route.clear()
	actor.repath_at = 0.0
	actor.humanoid.walking = false
	actor.humanoid.motion = 0
	actor.humanoid.aim = direction
	actor.humanoid.facing = 1 if direction.x >= 0 else -1
	_watch(field)
	return true


func _position(field: Control, victim: Dictionary, time: float) -> Vector2:
	var current: Vector2 = victim.ally.get("at", field.position_on_map)
	if field.clock <= previous_time:
		return current
	var t := clampf((time - previous_time) / (field.clock - previous_time), 0, 1)
	return victim.at.lerp(current, t)


func _damage(field: Control, attacker: Dictionary, victim: Dictionary, fraction: float, at: float) -> void:
	if victim.ally.is_empty():
		if at >= field.skills.dodge_until:
			field._take_monster_hit(attacker, fraction)
	elif victim.ally.hp > 0:
		field._hit_companion(victim.ally, attacker, fraction)


func _hold(age: float) -> float:
	return smoothstep(0, 0.42, age) * (1.0 - smoothstep(ARRIVAL + 0.78, ARRIVAL + 0.96, age))


func _advance_flurry(field: Control, actor: Dictionary, age: float) -> void:
	actor.at = origin.lerp(target, clampf((age - WARNING) / RUSH, 0, 1))
	actor.humanoid.aim = direction.rotated(actor.humanoid.facing * 0.576 * _hold(age))
	# The 15 visible cuts share five damage instants. Check all crossed instants
	# independently so a late frame cannot skip hits or trap someone who has left.
	while hits < STRIKES:
		var when := started + ARRIVAL + 0.03 + hits * 0.17
		if field.clock + 0.000001 < when:
			break
		hits += 1
		for victim in targets:
			var feet := _position(field, victim, when)
			if feet.distance_squared_to(target) <= RADIUS * RADIUS and field._clear_line(target, feet):
				_damage(field, actor.combat, victim, 0.4, when)
				if field.closed:
					return
	if age >= ARRIVAL + FLURRY + RECOVERY:
		phase = Phase.READY
		targets.clear()


func _advance_wave(field: Control, attacker: Dictionary, age: float) -> void:
	var next := minf(MOON_RANGE, age * MOON_SPEED)
	var normal := direction.orthogonal()
	# Sweep the curved blade in local coordinates, not the empty rectangle behind it.
	# Steps are shorter than the narrowest target, even across a dropped frame.
	var steps := maxi(1, ceili((next - distance) / 6))
	for i in range(1, steps + 1):
		var travel := lerpf(distance, next, float(i) / steps)
		var when := started + MOON_WINDUP + travel / MOON_SPEED
		var center := origin + direction * (28 + travel)
		if center != field._clamp_position(center) or not field._walkable_tile(field._tile_at(center)):
			wave = false
			break
		for victim in targets:
			if victim.hit:
				continue
			var feet := _position(field, victim, when)
			var local := feet - center
			var side := maxf(0.0, absf(local.dot(normal)) - 12.0)
			if side >= 64:
				continue
			var front := 60 * sqrt(1.0 - (side / 64.0) ** 2)
			var along := local.dot(direction)
			if along <= front + 14 and along >= front - 34 and field._clear_line(center, feet):
				victim.hit = true
				_damage(field, attacker, victim, 1.5, when)
				if field.closed:
					return
	distance = next
	if distance >= MOON_RANGE:
		wave = false
	if not wave:
		targets.clear()


func advance(field: Control, actor: Dictionary) -> void:
	# Compare both ticks to one deadline so rounding cannot skip the launch frame.
	var launch := started + MOON_WINDUP
	if phase == Phase.FLURRY:
		_advance_flurry(field, actor, field.clock - started)
	elif phase == Phase.CRESCENT and field.clock >= launch:
		if previous_time < launch:
			wave = true
		if field.clock >= launch + MOON_RECOVERY:
			phase = Phase.READY
	if wave:
		_advance_wave(field, actor.combat, field.clock - launch)
	for victim in targets:
		victim.at = victim.ally.get("at", field.position_on_map)
	previous_time = field.clock


func draw_ground(canvas: Node2D, actor: Dictionary, now: float) -> void:
	if phase == Phase.FLURRY:
		Visuals.warning(canvas, target, RADIUS, now - started, WARNING, ARRIVAL, FLURRY)
		Visuals.rush(canvas, actor, origin, target, now - started - WARNING, RUSH)


func draw_body(canvas: Node2D, actor: Dictionary, now: float, tint: Color) -> void:
	var gob: Humanoid = actor.humanoid
	var age := now - started
	var pose := -1.0
	if phase == Phase.CRESCENT:
		var release := now - (started + MOON_WINDUP)
		pose = 0.22 * smoothstep(0, 0.35, age) + 0.43 * smoothstep(-0.09, 0.09, release) + 0.35 * smoothstep(0.12, 0.46, release)
	else:
		pose = 0.22 * _hold(age)
	gob.draw(canvas, actor.at.round(), tint, pose)
	if phase == Phase.CRESCENT and now < started + MOON_WINDUP:
		Visuals.charge(canvas, gob, origin.round(), pose, age / MOON_WINDUP)


func draw_front(canvas: Node2D, now: float) -> void:
	if wave:
		Visuals.crescent(canvas, origin, direction, distance, now - (started + MOON_WINDUP))
	if phase == Phase.FLURRY:
		Visuals.cuts(canvas, target, now - started - ARRIVAL)
