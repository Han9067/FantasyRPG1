extends RefCounted

const Humanoid := preload("res://scripts/field_humanoid.gd")
const Weapon := preload("res://scripts/field_weapon.gd")
const Preview := preload("res://scripts/adventurer_preview.gd")


static func warning(canvas: Node2D, origin: Vector2, radius: float, age: float, windup: float) -> void:
	if age >= windup + 0.2:
		return
	var opacity := minf(age / 0.12, 1.0 - maxf(0, age - windup) / 0.2)
	var fill := radius * minf(1, age / windup)
	canvas.draw_circle(origin, radius, Color("#861c21", 0.32 * opacity))
	canvas.draw_circle(origin, fill, Color("#ff3829", 0.34 * opacity))
	if fill > 1:
		canvas.draw_circle(origin, fill, Color("#ffb499", 0.75 * opacity), false, 2)
	canvas.draw_circle(origin, radius, Color("#761f22", 0.8 * opacity), false, 6)
	canvas.draw_circle(origin, radius, Color("#ff6658", opacity), false, 2)


# Swing in local right-facing coordinates, then mirror the entire pose and its trail together.
static func draw_spin(canvas: Node2D, body: Humanoid, feet: Vector2, time: float, duration: float, tint: Color) -> void:
	var lift := smoothstep(-1.18, -0.37, time)
	var reset := smoothstep(duration + 0.17, duration + 0.75, time)
	var turn := TAU * clampf(time / duration, 0, 1)
	var angle := -PI * 0.5 * (1 + lift - reset) + turn
	var hand := Vector2(22, -20).lerp(Vector2(-24 * cos(turn), -20 - 17 * sin(turn)), lift - reset)
	hand.y += 13 * sin(PI * reset) + 12 * sin(PI * lift)
	draw_pose(canvas, body, feet, hand, angle, hand.x < -3, sin(turn) > 0.23, time, tint, Color("#ffe7a1"))


static func draw_pose(canvas: Node2D, body: Humanoid, feet: Vector2, hand: Vector2, angle: float,
		reverse: bool, behind: bool, time: float, tint: Color, glint: Color) -> void:
	var mirror := Transform2D(0, Vector2(body.facing, 1), 0, feet)
	var torso := mirror * Transform2D(0, Vector2(1 if reverse else -1, 1) * Weapon.SCALE, 0, Vector2.ZERO)
	var grip := mirror * Transform2D(angle + PI * 0.5, Vector2.ONE * Weapon.SCALE, 0, hand.round())
	var item := body.sprite()
	var art := Game.texture(Preview.ROOT + item.path + ".png")
	for front: bool in [false, true]:
		if front:
			canvas.draw_set_transform_matrix(torso)
			canvas.draw_texture(body.body(), -body.body_anchor(), tint)
		if front != behind:
			canvas.draw_set_transform_matrix(grip)
			canvas.draw_texture_rect(art, Weapon.held_rect(art, item), false, tint)
			Preview.draw_centered(canvas, body.hand, Vector2.ZERO, false, tint)
			Preview.draw_centered(canvas, body.hand, Preview.support_offset(item), false, tint)
	canvas.draw_set_transform(Vector2.ZERO)
	if time > -0.25 and time < 0.02:
		var tip := (grip * (Vector2.UP * Weapon.blade_length(art, item))).round()
		var r := roundf(10 * sin(PI * (time + 0.25) / 0.27))
		canvas.draw_rect(Rect2(tip - Vector2(r, 1), Vector2(2 * r, 2)), glint)
		canvas.draw_rect(Rect2(tip - Vector2(1, r), Vector2(2, 2 * r)), Color("#fffdeb"))


static func ribbon(canvas: Node2D, radii: Vector2, start: float, end: float, width: float, color: Color) -> void:
	var steps := maxi(4, ceili((end - start) * 15))
	var points := PackedVector2Array()
	points.resize(steps * 2)
	for i in steps + 1:
		var t := float(i) / steps
		var axis := Vector2.from_angle(lerpf(start, end, t))
		points[i] = axis * radii
		if i > 0 and i < steps:
			var inset := width * pow(sin(PI * t), 0.72) * (0.52 + t * 0.7)
			points[steps * 2 - i] = axis * (radii - Vector2(1, 0.83) * inset)
	canvas.draw_colored_polygon(points, color)


static func trail(canvas: Node2D, feet: Vector2, time: float, duration: float, radius: float, facing: int) -> void:
	if time <= 0 or time >= duration + 0.22:
		return
	var start := PI + TAU * clampf((time - duration * 0.5) / (duration * 0.5 + 0.22), 0, 1)
	var end := PI + TAU * minf(1, time / duration)
	if end - start < 0.04:
		return
	var alpha := clampf((duration + 0.22 - time) / 0.22, 0, 1)
	var radii := Vector2(radius, radius * 0.825)
	canvas.draw_set_transform(feet + Vector2.UP * 13, 0, Vector2(facing, 1))
	ribbon(canvas, radii, start, end, 45, Color("#dc6e2f", 0.4 * alpha))
	ribbon(canvas, radii, start, end, 25, Color("#b14a1c", alpha))
	ribbon(canvas, radii * 0.987, start, end, 23, Color("#ffb238", alpha))
	ribbon(canvas, radii * 0.97, start, end, 15, Color("#fff5be", alpha))
	ribbon(canvas, radii * 0.96, start, end, 7, Color("#ffffef", alpha))
	ribbon(canvas, radii * 1.058, start - 0.11, end - 0.11, 3, Color("#ffe6a0", alpha))
	ribbon(canvas, radii * 0.78, start - 0.06, end - 0.06, 10, Color("#ffb238", 0.65 * alpha))
	ribbon(canvas, radii * 0.76, start - 0.06, end - 0.06, 5, Color("#fff5be", 0.7 * alpha))
	canvas.draw_set_transform(Vector2.ZERO)
