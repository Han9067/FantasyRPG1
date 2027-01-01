extends RefCounted

const Stomp := preload("res://scripts/field_white_mane_stomp.gd")
const BLOCK := preload("res://assets/skills/shield_block.png")
const STANCE := preload("res://assets/skills/defensive_stance.png")
const LIGHT := Color("#fffce5")
const SUN := Color("#ffcd5e")
const AQUA := Color("#6cffff")
const BASH_CONTACT := 0.30
const BASH_DURATION := 0.68


# Reuse the native pixel icons. No body animation or ground effect for either guard.
static func draw_crest(canvas: Node2D, feet: Vector2, is_stance: bool, elapsed: float,
		remaining: float, hit_age := INF) -> void:
	if elapsed < 0 or remaining <= 0:
		return
	var center := feet.round() + Vector2.UP * 76
	var rise := smoothstep(0.0, 0.10, elapsed)
	var alpha := 0.72 if is_stance else 1.0
	alpha *= (0.4 + 0.6 * rise) * smoothstep(0.0, 0.10, remaining)
	var brightness := 1.0 + 0.52 * maxf(0.0, 1.0 - minf(elapsed / 0.23, hit_age / 0.17))
	var pos := center + Vector2(0, roundf(4.0 * (1.0 - rise)))
	canvas.draw_texture(STANCE if is_stance else BLOCK, pos - Vector2(16, 16), Color(brightness, brightness, brightness, alpha))
	if elapsed < 0.27:
		var t := sin(elapsed / 0.27 * PI)
		_flare(canvas, center + Vector2(-12, -7), 3 * t, Color(LIGHT, t))
		_flare(canvas, center + Vector2(12, 5), 2 * t, Color(AQUA if is_stance else SUN, t))


static func draw_guard_hit(canvas: Node2D, at: Vector2, is_stance: bool, age: float) -> void:
	if is_stance:
		_hit(canvas, at, age / 0.17, 12, AQUA, 6)
	else:
		_hit(canvas, at, age / 0.19, 14, SUN, 7)


# One movement curve drives the shield, torso and feet. The sword stays in its resting pose.
# Components are the initial brace, shield extension and body weight transfer.
static func _motion(elapsed: float) -> Vector3:
	if elapsed < 0 or elapsed >= BASH_DURATION:
		return Vector3.ZERO
	var thrust := smoothstep(0.16, BASH_CONTACT, elapsed)
	var reach := thrust - smoothstep(0.385, BASH_DURATION, elapsed)
	var recoil := smoothstep(0.345, 0.396, elapsed) - smoothstep(0.396, 0.51, elapsed)
	return Vector3(smoothstep(0.0, 0.135, elapsed) - thrust, reach - 0.105 * recoil, reach - 0.27 * recoil)


static func step_offset(facing: float, elapsed: float, direction := Vector2.ZERO) -> Vector2:
	var aim := Vector2(facing, 0) if direction.is_zero_approx() else direction.normalized()
	return (aim * 12 * _motion(elapsed).z).round()


static func lean(elapsed: float) -> Vector2:
	var motion := _motion(elapsed)
	return Vector2(-2 * motion.z, motion.x + motion.z).round()


static func shield_pose(base: Transform2D, grip: Vector2, elapsed: float,
		direction := Vector2.ZERO) -> Transform2D:
	if elapsed <= 0 or elapsed >= BASH_DURATION:
		return base
	var motion := _motion(elapsed)
	# In the mirrored local sprite, cross the 10 px from the resting grip to the
	# torso, then reach 17 px along the aimed direction. Pivot about the palm.
	var aim := Vector2.RIGHT if direction.is_zero_approx() else direction.normalized()
	var reach := Vector2(-10.0 - 17.0 * absf(aim.x), -7.0 + 17.0 * aim.y)
	var offset := Vector2(1, -3) * motion.x + reach * motion.y
	offset.y += 1.5 * sin(PI * motion.y)
	var tilt := 0.15 * motion.x - 0.06 * motion.z
	return base.translated_local(grip + offset.round()).rotated_local(tilt).translated_local(-grip)


static func draw_bash(canvas: Node2D, feet: Vector2, direction: Vector2, facing: float,
		elapsed: float, action_fx) -> void:
	if elapsed < 0 or elapsed >= BASH_DURATION:
		return
	var age := elapsed - BASH_CONTACT
	var aim := Vector2(facing, 0) if direction.is_zero_approx() else direction.normalized()
	if age >= -0.09 and age < 0.085:
		var center := feet + step_offset(facing, elapsed, aim) + Vector2.UP * 18
		var intensity := sin(PI * (age + 0.09) / 0.175)
		for i in 3:
			var at := center + aim * (21 - absi(i - 1) * 3) + aim.orthogonal() * (i - 1) * 8
			var length := (12.0 + 6.0 * sin(i * 4.0)) * intensity
			canvas.draw_line(at.round(), (at - aim * length).round(), Color(LIGHT, intensity), 1.6)
	for i in 3:
		var dust_age := age + 0.115 - i * 0.049
		if dust_age >= 0 and dust_age < 0.26:
			action_fx._draw_dust(canvas, feet + aim * (-4 + i * 5) + Vector2.DOWN * 2, dust_age, i, aim)
	_hit(canvas, feet + aim * 49 + Vector2.UP * 23, age / 0.205, 24, SUN, 10)


static func draw_stun(canvas: Node2D, feet: Vector2, remaining: float) -> void:
	Stomp.draw_stun(canvas, feet + Vector2.DOWN * 23, remaining)


static func _flare(canvas: Node2D, point: Vector2, size: float, color: Color) -> void:
	var r := roundi(size)
	if r < 1:
		return
	canvas.draw_rect(Rect2(point.round() - Vector2(0, r), Vector2(1, 2 * r + 1)), color)
	canvas.draw_rect(Rect2(point.round() - Vector2(r, 0), Vector2(2 * r + 1, 1)), color)
	if r >= 3:
		canvas.draw_rect(Rect2(point.round() - Vector2.ONE, Vector2(3, 3)), Color(LIGHT, color.a))


static func _hit(canvas: Node2D, at: Vector2, t: float, radius: float, color: Color, count: int) -> void:
	if t < 0 or t >= 1:
		return
	for i in count:
		var ray := Vector2.from_angle(i * TAU / count + 0.23 * sin(i * 5.21) - 0.1)
		var length := radius * (0.8 + 0.25 * sin(i * 1.4))
		var tip := at + ray * length * (0.44 + 0.56 * sqrt(t))
		var tail := at + ray * length * (t * 0.83 + 0.16)
		canvas.draw_line(tail.round(), tip.round(), Color(color, 1.0 - t * t), roundf(3.5 - 2.5 * t))
		canvas.draw_line(tail.round(), tail.lerp(tip, 0.7).round(), Color(LIGHT, 1.0 - t), 1)
		if i % 3 == 1:
			canvas.draw_rect(Rect2((tip + ray * 3).round() - Vector2.ONE, Vector2(2, 2)), Color(LIGHT, 1.0 - t))
	if t < 0.38:
		var size := Vector2.ONE * roundf(radius * 0.29 * (1 - t * 1.7))
		canvas.draw_rect(Rect2((at - size * 0.5).round(), size), Color(LIGHT, 0.93))
		_flare(canvas, at, radius * 0.8 * (1 - 2 * t), LIGHT)
