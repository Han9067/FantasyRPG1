extends RefCounted

const WarningFx := preload("res://scripts/field_hobgoblin_fx.gd")
const ActionFx := preload("res://scripts/field_action_fx.gd")
const FANGS := preload("res://resource/Sprites/VFX/monster/red_wolf_bite.png")
const CLAWS := preload("res://scripts/monster_attack.gd").CLAWS

const BITE_RADIUS := 127.0
const BITE_WINDUP := 1.10
const BITE_COOLDOWN := 8.0
const CLAW_RADIUS := 140.0
const CLAW_WINDUP := 1.02
const RUN_TIME := 0.30
const CLAW_COOLDOWN := 10.0
const SWIPE_INTERVAL := 0.19
const RECOVERY := 0.65
const CLOSE_RANGE := 105.0
const MAX_RANGE := 400.0

enum Phase { READY, BITE, CLAWS }
var phase := Phase.READY
var first_ready := 0.0
var bite_ready := 0.0
var claws_ready := 0.0
var started := 0.0
var impact := 0.0
var origin := Vector2.ZERO
var target := Vector2.ZERO
var facing := -1
var hits := 0
var dust := ActionFx.new()
var bite_points: Array[Vector2] = []


func active() -> bool:
	return phase != Phase.READY


func cancel() -> void:
	phase = Phase.READY
	bite_points.clear()


func try_skill(field: Control, actor: Dictionary, gap: float) -> bool:
	if active() or actor.has("strike") or field.clock < first_ready:
		return false
	var now: float = field.clock
	origin = actor.at
	var player: Vector2 = field.position_on_map
	if gap <= CLOSE_RANGE and now >= bite_ready:
		phase = Phase.BITE
		target = origin
		impact = now + BITE_WINDUP
		bite_ready = now + BITE_COOLDOWN
	elif gap > CLOSE_RANGE and gap <= MAX_RANGE and now >= claws_ready:
		# Lock the landing point before the warning. Leave space for the two sprites.
		target = player.move_toward(origin, minf(72.0, gap * 0.35))
		if not field._open_segment(origin, target) or not field._passable(target):
			return false
		phase = Phase.CLAWS
		dust.dash_direction = origin.direction_to(target)
		impact = now + CLAW_WINDUP + RUN_TIME
		claws_ready = now + CLAW_COOLDOWN
	else:
		return false
	started = now
	hits = 0
	facing = 1 if player.x > origin.x else -1
	actor.route.clear()
	actor.repath_at = 0.0
	actor.wolf.advance(Vector2.ZERO, 0.0)
	actor.wolf.facing = facing
	return true


func _in_area(field: Control, feet: Vector2) -> bool:
	var radius := BITE_RADIUS if phase == Phase.BITE else CLAW_RADIUS
	return target.distance_squared_to(feet) <= radius * radius and field._clear_line(target, feet)


func _victims(field: Control, hit_time: float, deal: bool) -> void:
	if phase == Phase.BITE:
		bite_points.clear()
	var scale := 1.8 if phase == Phase.BITE else 0.55
	if _in_area(field, field.position_on_map) and hit_time >= field.skills.dodge_until:
		if phase == Phase.BITE:
			bite_points.append(field._player_body_bounds().get_center())
		if deal:
			field._wolf_hit({}, scale)
			if field.closed:
				return
	for ally: Dictionary in field.field_companions:
		if ally.hp <= 0 or not _in_area(field, ally.at):
			continue
		if phase == Phase.BITE:
			bite_points.append(field._enemy_bounds(ally).get_center())
		if deal:
			field._wolf_hit(ally, scale)


func advance(field: Control, actor: Dictionary, delta: float) -> void:
	var elapsed: float = field.clock - impact
	var before: Vector2 = actor.at
	if phase == Phase.CLAWS:
		actor.at = origin.lerp(target, clampf(1.0 + elapsed / RUN_TIME, 0, 1))
	actor.wolf.advance(actor.at - before, delta)
	actor.wolf.facing = -facing if phase == Phase.CLAWS and elapsed >= 0.17 and elapsed < 0.37 else facing
	if phase == Phase.BITE and elapsed >= -0.38 and elapsed < -0.000001:
		_victims(field, impact, false)
	# Resolve each slash independently. Leaving the circle avoids later hits.
	var count := 1 if phase == Phase.BITE else 3
	while hits < count and elapsed + 0.000001 >= hits * SWIPE_INTERVAL:
		var at := impact + hits * SWIPE_INTERVAL
		hits += 1
		_victims(field, at, true)
		if field.closed:
			return
	if elapsed >= RECOVERY + (0.22 if phase == Phase.BITE else 0.66):
		cancel()


func draw_ground(canvas: Node2D, now: float) -> void:
	if phase == Phase.BITE:
		WarningFx.warning(canvas, target, BITE_RADIUS, now - started, BITE_WINDUP, BITE_WINDUP, 0.19)
	elif phase == Phase.CLAWS:
		WarningFx.warning(canvas, target, CLAW_RADIUS, now - started, CLAW_WINDUP, CLAW_WINDUP + RUN_TIME, 0.66)
		for i in 7:
			var fraction := i / 7.0
			var age := now - started - CLAW_WINDUP - RUN_TIME * fraction
			if age >= 0 and age < ActionFx.DUST_LIFE:
				dust._draw_dust(canvas, origin.lerp(target, fraction), age, i)


func offset(now: float) -> Vector2:
	if phase != Phase.BITE:
		return Vector2.ZERO
	var t := now - impact
	return Vector2(facing * 5.0 * (smoothstep(-0.08, 0.0, t) - smoothstep(0.06, 0.24, t)), 0)


func draw_front(canvas: Node2D, now: float) -> void:
	var elapsed := now - impact
	if phase == Phase.BITE and elapsed >= -0.38 and elapsed < 0.22:
		var frame := clampi(roundi(elapsed * 30) + 11, 0, 17)
		for point in bite_points:
			canvas.draw_texture_rect_region(FANGS, Rect2(point.round() - Vector2(64, 64), Vector2(128, 128)), Rect2(64 * frame, 0, 64, 64))
	elif phase == Phase.CLAWS:
		for i in 3:
			var age := elapsed - i * SWIPE_INTERVAL
			if age < 0 or age >= 0.20:
				continue
			var scale := 3.7 if i == 2 else 3.1
			var x: int = [-54, 42, -18][i]
			var flip := 1 if i == 1 else -1
			var angle := -0.28 if i == 2 else 0.0
			canvas.draw_set_transform(target + Vector2(-facing * x, -20), -facing * angle, Vector2(-facing * scale * flip, scale))
			canvas.draw_texture_rect_region(CLAWS, Rect2(-24, -24, 48, 48), Rect2(48 * mini(5, int(age * 30)), 0, 48, 48))
			canvas.draw_set_transform(Vector2.ZERO)


static func draw_drops(canvas: Node2D, center: Vector2, age: float) -> void:
	var t := age / 0.36
	if t >= 1:
		return
	for i in 8:
		var ray := Vector2.from_angle(TAU * i / 8.0 + 0.2)
		var pt := (center + ray * (12 + 24 * (1 - pow(1 - t, 2))) + Vector2.DOWN * 14 * t * t).round()
		canvas.draw_rect(Rect2(pt, Vector2(4, 4)), Color("a5112e", 1 - t))
		canvas.draw_rect(Rect2(pt, Vector2(2, 2)), Color("fb4b36", 1 - t))
