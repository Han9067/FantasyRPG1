extends RefCounted

const WarningStrip := preload("res://scripts/field_charge_warning.gd")
const Stomp := preload("res://scripts/field_white_mane_stomp.gd")
const Fx := preload("res://scripts/field_white_mane_fx.gd")
const CHARGE_WINDUP := 1.2
const CHARGE_COOLDOWN := 9.0
const CHARGE_RANGE := 520.0
const MIN_TRAVEL := 360.0
const OVERRUN := 120.0
const SPEED := 824.0
const HALF_WIDTH := 49.0
const NOSE := 61.0
const RECOVERY := 0.8
const TUSK_WINDUP := 0.8
const TUSK_COOLDOWN := 6.0
const RADIUS := 180.0
const HALF_ANGLE := PI / 3
const BLEED_CHANCE := 0.5

enum Phase { READY, CHARGE, TUSK, STOMP }
var stomp: Stomp
var stomp_ready := 0.0
var phase := Phase.READY
var first_ready := 0.0
var charge_ready := 0.0
var tusk_ready := 0.0
var origin: Vector2
var direction: Vector2
var impact := 0.0
var distance := 0.0
var previous := 0.0
var warning: WarningStrip
var victims: Array[Dictionary] = []
var pushes: Array[Dictionary] = []


func active() -> bool:
	return phase != Phase.READY


func cancel() -> void:
	phase = Phase.READY
	stomp = null
	warning = null
	victims.clear()
	pushes.clear()


func try_skill(field: Control, actor: Dictionary, gap: float) -> bool:
	var now: float = field.clock
	if active() or actor.has("strike") or now < first_ready or gap > CHARGE_RANGE:
		return false
	origin = actor.at
	direction = origin.direction_to(field.position_on_map)
	if direction.is_zero_approx():
		direction = Vector2(actor.animal.facing, 0)
	if gap <= Stomp.TRIGGER and now >= stomp_ready:
		phase = Phase.STOMP
		stomp_ready = now + Stomp.COOLDOWN
	elif gap <= RADIUS and now >= tusk_ready:
		phase = Phase.TUSK
		impact = now + TUSK_WINDUP
		tusk_ready = now + TUSK_COOLDOWN
	elif gap > RADIUS and now >= charge_ready:
		# The lane is locked before the warning. A miss always ends in recovery.
		distance = 0.0
		var travel := clampf(gap + OVERRUN, MIN_TRAVEL, CHARGE_RANGE)
		while distance < travel:
			var step := minf(distance + 8, travel)
			var point := origin + direction * step
			if field._clamp_position(point) != point or not field._open_segment(origin + direction * distance, point):
				break
			distance = step
		if distance + NOSE < gap:
			return false
		phase = Phase.CHARGE
		warning = WarningStrip.new(origin, direction, distance + NOSE, HALF_WIDTH, CHARGE_WINDUP)
		impact = now + CHARGE_WINDUP
		charge_ready = now + CHARGE_COOLDOWN
	else:
		return false
	actor.route.clear()
	actor.repath_at = 0.0
	actor.animal.advance(Vector2.ZERO, 0)
	actor.animal.facing = 1 if direction.x > 0 else -1
	previous = now
	if phase == Phase.STOMP:
		stomp = Stomp.new(actor, now)
		impact = stomp.landings[0]
		return true
	victims.append({"ally": {}, "feet": field.position_on_map})
	for ally: Dictionary in field.field_companions:
		if ally.hp > 0:
			victims.append({"ally": ally, "feet": ally.at})
	return true


func _hit(field: Control, ally: Dictionary, point: Vector2, when: float) -> void:
	var player := ally.is_empty()
	if player and (when < field.skills.dodge_until or field.clock < field.skills.dodge_until):
		return
	var charging := phase == Phase.CHARGE
	var damage := Stomp.DAMAGE if stomp else (1.5 if charging else 1.3)
	var attacker: Dictionary = Game.data.monsters.redmane_boar
	if player:
		field._take_monster_hit(attacker, damage)
		if field.closed:
			return
	else:
		field._hit_companion(ally, attacker, damage)
		if ally.hp <= 0:
			return
	if stomp:
		var ray := stomp.center.direction_to(point)
		if ray.is_zero_approx():
			ray = direction
		field.stun_party_member(ally, when + Stomp.STUN)
		pushes.append({"ally": ally, "start": when, "moved": 0.0, "ray": ray,
			"distance": 14.0 if stomp.resolved == 0 else 22.0, "duration": 0.29})
		_lift(field, ally, {"start": when, "duration": 0.26, "height": 12})
		return
	field.action_fx.melee_hit(point + Vector2.UP * 28, direction, field.clock, false)
	if not charging and randf() < BLEED_CHANCE:
		field._apply_bleed(ally, attacker.name)
	_lift(field, ally, {"start": when, "duration": 0.36 if charging else 0.4, "height": 26 if charging else 41})
	pushes.append({"ally": ally, "start": when, "moved": 0.0, "ray": direction,
		"distance": 136.0 if charging else 53.0, "duration": 0.36 if charging else 0.38})


func _lift(field: Control, ally: Dictionary, lift: Dictionary) -> void:
	if ally.is_empty():
		field.player_lift = lift
	else:
		ally.lift = lift


func _resolve_stomp(field: Control) -> void:
	# Sample the live party independently on each landing, even if a frame crosses both.
	while stomp.resolved < stomp.landings.size() and field.clock >= stomp.landings[stomp.resolved]:
		var when := stomp.landings[stomp.resolved]
		_move_targets(field, when)
		for ally: Dictionary in [{}] + field.field_companions:
			if not ally.is_empty() and ally.hp <= 0:
				continue
			var point: Vector2 = field.position_on_map if ally.is_empty() else ally.at
			if point.distance_squared_to(stomp.center) <= Stomp.RADIUS * Stomp.RADIUS and field._clear_line(stomp.center, point):
				_hit(field, ally, point, when)
				if field.closed:
					return
		stomp.resolved += 1


func _resolve(field: Control, elapsed: float) -> void:
	# Intersect the moving front edge with each target's path, even across a skipped frame.
	var charging := phase == Phase.CHARGE
	var from := maxf(previous - impact, 0)
	var to := minf(distance / SPEED, elapsed)
	for i in range(victims.size() - 1, -1, -1):
		var victim := victims[i]
		var ally: Dictionary = victim.ally
		if not ally.is_empty() and ally.hp <= 0:
			victims.remove_at(i)
			continue
		var feet: Vector2 = field.position_on_map if ally.is_empty() else ally.at
		var before: Vector2 = victim.feet
		victim.feet = feet
		var when := impact + 0.06
		var point: Vector2
		if charging:
			if to < 0 or from > to:
				continue
			var start := before.lerp(feet, _fraction(impact + from, field.clock))
			var end := before.lerp(feet, _fraction(impact + to, field.clock))
			var gap := (start - origin).dot(direction) - from * SPEED - NOSE
			var closing := (to - from) * SPEED - (end - start).dot(direction)
			if gap > maxf(0, closing):
				continue
			var factor := clampf(gap / closing, 0, 1) if closing > 0 else 0.0
			point = start.lerp(end, factor)
			when = impact + lerpf(from, to, factor)
			victims.remove_at(i)
			if gap < 0 and (from > 0 or gap < -NOSE):
				continue
			if absf((point - origin).cross(direction)) > HALF_WIDTH:
				continue
		else:
			if field.clock < when:
				continue
			point = before.lerp(feet, _fraction(when, field.clock))
			victims.remove_at(i)
			if point.distance_squared_to(origin) > RADIUS * RADIUS or absf(direction.angle_to(point - origin)) > HALF_ANGLE:
				continue
		if not field._open_segment(origin, point):
			continue
		_hit(field, ally, point, when)
		if field.closed:
			return
	# Finish a successful rush at the point of contact, before the target is knocked away.
	if charging and not pushes.is_empty():
		for push in pushes:
			distance = minf(distance, (push.start - impact) * SPEED + NOSE)


func _fraction(when: float, now: float) -> float:
	return clampf((when - previous) / maxf(now - previous, 0.000001), 0, 1)


func _move_targets(field: Control, now: float) -> void:
	for push in pushes:
		var t := clampf((now - push.start) / push.duration, 0, 1)
		var travel: float = push.distance * (1 - pow(1 - t, 3))
		var step: Vector2 = push.ray * (travel - float(push.moved))
		push.moved = travel
		if step.is_zero_approx():
			continue
		if push.ally.is_empty():
			field.position_on_map = field._move(field.position_on_map, step)
		elif push.ally.hp > 0:
			push.ally.at = field._move(push.ally.at, step)


func advance(field: Control, actor: Dictionary, delta: float) -> void:
	var elapsed: float = field.clock - impact
	if stomp:
		stomp.advance(field, actor, delta)
		_resolve_stomp(field)
	else:
		_resolve(field, elapsed)
	if field.closed:
		return
	previous = field.clock
	_move_targets(field, field.clock)
	if stomp:
		if field.clock >= stomp.landings.back() + Stomp.FADE:
			cancel()
		return
	if phase == Phase.CHARGE:
		var before: Vector2 = actor.at
		actor.at = origin + direction * clampf(elapsed * SPEED, 0, distance)
		actor.animal.advance(actor.at - before, delta)
		if actor.animal.moving:
			actor.animal.phase = fposmod(floorf(elapsed * 33) / 8.0, 1.0)
		if elapsed >= distance / SPEED + RECOVERY:
			cancel()
	else:
		actor.animal.advance(Vector2.ZERO, delta)
		if elapsed >= 0 and elapsed < 0.54:
			actor.animal.phase = 0.0
		if elapsed >= RECOVERY:
			cancel()


static func lift_offset(lift: Dictionary, now: float) -> Vector2:
	if lift.is_empty():
		return Vector2.ZERO
	var t := clampf((now - lift.start) / lift.duration, 0, 1)
	return Vector2.UP * roundf(lift.height * 4 * t * (1 - t))


func _extension(now: float) -> float:
	if phase != Phase.TUSK or now < impact:
		return 0.0
	var t := now - impact
	return 1 - pow(1 - minf(t / 0.1, 1), 3) - smoothstep(0.19, 0.54, t)


func lunge(now: float) -> Vector2:
	return direction * 58 * _extension(now)


func offset(now: float) -> Vector2:
	if stomp:
		return stomp.offset(now)
	return (direction * 58 + Vector2.UP * 4) * _extension(now)


func draw_ground(canvas: Node2D, now: float) -> void:
	var age := now - impact
	if stomp:
		stomp.draw_ground(canvas, now)
	elif phase == Phase.CHARGE:
		if age < 0:
			warning.draw_warning(canvas, age)
		else:
			Fx.trail(canvas, origin, direction, distance, SPEED, age)
	elif phase == Phase.TUSK:
		if age < 0.105:
			Fx.fan(canvas, origin, direction, RADIUS, HALF_ANGLE, age, TUSK_WINDUP)
		Fx.brake(canvas, origin - direction * 24, direction, age)


func draw_front(canvas: Node2D, now: float) -> void:
	if stomp:
		stomp.draw_front(canvas, now)
	elif phase == Phase.TUSK:
		Fx.tusk(canvas, origin, direction, now - impact)
