extends RefCounted

const Humanoid := preload("res://scripts/field_humanoid.gd")
const BladeFx := preload("res://scripts/field_bandit_spin_fx.gd")
const MoonFx := preload("res://scripts/field_hobgoblin_fx.gd")
const Dash := preload("res://scripts/field_hobgoblin_dash.gd")
const WINDUP := 0.9
const RELEASE := WINDUP + 0.124
const RECOVERY := 0.86
const COOLDOWN := 7.0
const DAMAGE := 1.3
const RADIUS := 130.0
const HALF_ANGLE := 0.87
const SPREAD := 0.395
const SPEED := 480.0
const REACH := 600.0
const STEP := 15.0

var ready_at := 0.0
var casting := false
var started := 0.0
var previous := 0.0
var origin := Vector2.ZERO
var direction := Vector2.RIGHT
var released := false
var waves: Array[Vector2] = []
var targets: Array[Dictionary] = []


func pending() -> bool:
	return casting or not waves.is_empty()


func try_skill(field: Control, actor: Dictionary, gap: float) -> bool:
	if pending() or field.clock < ready_at or gap < 90 or gap > 450:
		return false
	# Let the opening dash bring the boss into spin range when the lane is clear.
	if gap >= Dash.MIN_RANGE and gap <= 240 and field.clock >= actor.dash.ready_at and field._open_segment(actor.at, field.position_on_map):
		return false
	started = field.clock
	previous = started
	ready_at = started + COOLDOWN
	origin = actor.at
	direction = origin.direction_to(field.position_on_map)
	casting = true
	released = false
	actor.humanoid.facing = -1 if direction.x < 0 else 1
	actor.humanoid.aim = direction
	actor.humanoid.walking = false
	actor.humanoid.motion = 0.0
	actor.route.clear()
	actor.repath_at = 0.0
	targets.assign([{"ally": {}, "at": field.position_on_map}])
	for ally: Dictionary in field.field_companions:
		if ally.hp > 0:
			targets.append({"ally": ally, "at": ally.at})
	return true


# Anchor the leading edge while both the artwork and the collision arc grow.
static func _size(travel: float) -> float:
	return minf(1.0, (88.0 + travel) * 0.00236)


static func _base(travel: float) -> float:
	return 28.0 + travel + 60.0 * (1.0 - _size(travel))


func _hit(field: Control, axis: Vector2, center: Vector2, travel: float, when: float, melee: bool) -> void:
	var size := _size(travel)
	var fraction := clampf((when - previous) / maxf(0.000001, field.clock - previous), 0, 1)
	for i in range(targets.size() - 1, -1, -1):
		var victim := targets[i]
		var player: bool = victim.ally.is_empty()
		if not player and victim.ally.hp <= 0:
			targets.remove_at(i)
			continue
		var current: Vector2 = field.position_on_map if player else victim.ally.at
		var feet: Vector2 = victim.at.lerp(current, fraction)
		var offset := feet - center
		if melee:
			if offset.length() > RADIUS or absf(axis.angle_to(offset)) > HALF_ANGLE:
				continue
		else:
			var side := maxf(0, absf(offset.cross(axis)) - 12.0) / (64 * size)
			if side >= 1.0:
				continue
			var front := 60.0 * size * sqrt(1 - side * side)
			var along := offset.dot(axis)
			if along > front + 14 or along < front - 14 - 20 * size:
				continue
		if not field._clear_line(center, feet):
			continue
		# Each victim rolls damage or evades only once across the cut and all three waves.
		targets.remove_at(i)
		if player and when < field.skills.dodge_until:
			continue
		var attacker: Dictionary = Game.data.monsters.bandit_leader
		field.action_fx.melee_hit(feet + Vector2.UP * 21, axis, field.clock, false)
		if player:
			field._take_monster_hit(attacker, DAMAGE)
			if field.closed:
				return
		else:
			field._hit_companion(victim.ally, attacker, DAMAGE)


func advance(field: Control, actor: Dictionary) -> void:
	var age: float = field.clock - started
	if not released and actor.get("status", {}).get("type", "") == "기절":
		casting = false
		targets.clear()
		return
	if not released and age >= RELEASE:
		released = true
		waves.assign([direction.rotated(-SPREAD), direction, direction.rotated(SPREAD)])
		_hit(field, direction, origin, 0, started + RELEASE, true)
		if field.closed:
			return
	if released:
		var from := maxf(0, (previous - started - RELEASE) * SPEED)
		var to := minf(REACH, (age - RELEASE) * SPEED)
		var steps := maxi(1, ceili((to - from) / 6.0))
		for step in range(1, steps + 1):
			var travel := lerpf(from, to, float(step) / steps)
			for i in range(waves.size() - 1, -1, -1):
				var axis := waves[i]
				var center := origin + direction * STEP + axis * _base(travel)
				var tip := center + axis * 60 * _size(travel)
				if field._clamp_position(tip) != tip or not field._clear_line(origin, tip):
					waves.remove_at(i)
					continue
				_hit(field, axis, center, travel, started + RELEASE + travel / SPEED, false)
				if field.closed:
					return
		if to >= REACH:
			waves.clear()
		if age >= RELEASE + RECOVERY:
			casting = false
	for victim in targets:
		victim.at = field.position_on_map if victim.ally.is_empty() else victim.ally.at
	if not pending():
		targets.clear()
	previous = field.clock


func draw_ground(canvas: Node2D, now: float) -> void:
	var age := now - started
	if age <= 0 or age >= WINDUP + 0.2:
		return
	var alpha := minf(clampf(age / 0.12, 0, 1), clampf((WINDUP + 0.2 - age) / 0.2, 0, 1))
	var fill := minf(1, age / WINDUP)
	canvas.draw_set_transform(origin.round(), direction.angle())
	var edge := PackedVector2Array([Vector2.ZERO])
	for i in 41:
		edge.append(Vector2.from_angle(lerpf(-HALF_ANGLE, HALF_ANGLE, i / 40.0)) * RADIUS)
	canvas.draw_colored_polygon(edge, Color("#861c21", 0.32 * alpha))
	if fill > 0.02:
		var inside := Transform2D.IDENTITY.scaled(Vector2.ONE * fill) * edge
		canvas.draw_colored_polygon(inside, Color("#ff3829", 0.34 * alpha))
		canvas.draw_arc(Vector2.ZERO, RADIUS * fill, -HALF_ANGLE, HALF_ANGLE, 40, Color("#ffb499", 0.75 * alpha), 2)
	edge.append(Vector2.ZERO)
	canvas.draw_polyline(edge, Color("#761f22", 0.8 * alpha), 6)
	canvas.draw_polyline(edge, Color("#ff6658", alpha), 2)
	canvas.draw_set_transform(Vector2.ZERO)


func draw_body(canvas: Node2D, body: Humanoid, now: float, tint: Color) -> void:
	var t := now - started - WINDUP
	var lift := smoothstep(-WINDUP, -0.32, t)
	var cut := smoothstep(0, 0.19, t)
	var reset := smoothstep(0.57, 1.04, t)
	var aim := atan2(direction.y, absf(direction.x)) * (lift - reset)
	var hand := Vector2(22 - 17 * lift + 22 * cut - 5 * reset, -26 * lift + 36 * cut - 10 * reset)
	var angle := -PI * 0.5 - 0.6 * lift + 2.52 * cut - 1.92 * reset + aim
	var feet := (origin + direction * STEP * (cut - reset)).round()
	BladeFx.draw_pose(canvas, body, feet, hand.rotated(aim) + Vector2.UP * 20, angle, false, false, t, tint, Color("#9de7ff"))


func draw_front(canvas: Node2D, now: float) -> void:
	var t := now - started - WINDUP
	var tip := origin + direction * STEP
	if t > 0 and t < 0.34:
		var start := -1.87 + 2.54 * smoothstep(0.14, 0.34, t)
		var end := -1.87 + 2.54 * smoothstep(0, 0.19, t)
		if end - start > 0.04:
			var alpha := clampf((0.35 - t) / 0.16, 0, 1)
			var radii := Vector2(95, 77)
			canvas.draw_set_transform(tip + Vector2.UP * 20, direction.angle(), Vector2(1, -1 if direction.x < 0 else 1))
			BladeFx.ribbon(canvas, radii, start, end, 32, Color("#dc6e2f", 0.4 * alpha))
			BladeFx.ribbon(canvas, radii, start, end, 19, Color("#b14a1c", alpha))
			BladeFx.ribbon(canvas, radii * 0.987, start, end, 17, Color("#ffb238", alpha))
			BladeFx.ribbon(canvas, radii * 0.97, start, end, 12, Color("#fff5be", alpha))
			BladeFx.ribbon(canvas, radii * 0.96, start, end, 6, Color("#ffffef", alpha))
			canvas.draw_set_transform(Vector2.ZERO)
	var age := now - started - RELEASE
	var travel := age * SPEED
	for axis in waves:
		MoonFx.crescent(canvas, tip, axis, _base(travel) - 28, age, _size(travel), clampf(age / 0.04, 0, 1))
