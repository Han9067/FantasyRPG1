extends "res://scripts/field_thrust_pose.gd"

const TRAIL := preload("res://assets/skills/piercing_thrust_trail.png")
const CELL := Vector2(192, 48)


func _init(direction: Vector2, two_handed: bool) -> void:
	super(direction, two_handed)
	contact = 0.238


func _pull(t: float) -> float:
	return smoothstep(0.0, 0.125, t) - smoothstep(0.125, 0.22, t)


func _drive(t: float) -> float:
	return smoothstep(0.125, contact, t) - smoothstep(0.31, 0.63, t)


func offset(t: float) -> Vector2:
	return (_aim * (9.0 * _drive(t) - 3.0 * _pull(t))).round() * Weapon.SCALE


func lean(t: float) -> Vector2:
	return Vector2(-3.0 * _drive(t) + _pull(t), _drive(t) + _pull(t)).round()


func pose(_rest: Transform2D, center: Vector2, facing: int, t: float) -> Transform2D:
	var grip := center + _aim * (8.0 + 12.5 * _drive(t) - 6.0 * _pull(t)) * Weapon.SCALE
	var shaft := _aim.rotated(-0.085 * _pull(t) * facing)
	return Transform2D(shaft.orthogonal() * Weapon.SCALE, -shaft * Weapon.SCALE, grip)


func draw_trail(canvas: CanvasItem, current: Transform2D, elapsed: float, blade_length: float) -> void:
	var t := elapsed - 0.145
	if t <= 0 or t > 0.215:
		return
	var fade := smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.08, 0.215, t))
	var tip := current * (Vector2.UP * blade_length)
	canvas.draw_set_transform(tip.round(), (-current.y).angle(), Vector2.ONE * 2)
	canvas.draw_rect(Rect2(-3, 0, 6, 1), Color(Color.WHITE, fade))
	canvas.draw_set_transform(Vector2.ZERO)


# One atlas, timed to reach the end of the rectangle at contact (frame 7).
static func draw_flash(canvas: CanvasItem, shape: Transform2D, size: Vector2, elapsed: float) -> void:
	var frame := roundi(elapsed * 60.0) - 8
	if frame < 0 or frame >= 16:
		return
	var cell := Rect2(Vector2(frame % 4, floori(frame / 4.0)) * CELL, CELL)
	# Keep the core at grip height when changing facing.
	var rise := -7.5 if shape.x.x > 0 else -4.8
	var height := size.y - 3.6 - absf(rise) * 2.0
	if shape.x.x <= 0:
		shape.y = -shape.y
	canvas.draw_set_transform_matrix(shape)
	var top := rise - 24.5 * height / CELL.y
	canvas.draw_texture_rect_region(TRAIL, Rect2(0, top, size.x, height), cell)
	canvas.draw_set_transform(Vector2.ZERO)
