extends RefCounted

const Weapon := preload("res://scripts/field_weapon.gd")
const CONTACT := 0.55
const TRAIL_STEPS := 24

var _heavy: bool
var _blade: Vector2


func _init(sprite: Dictionary, image: Texture2D, two_handed: bool) -> void:
	_heavy = two_handed
	# The field mirrors the axe around its grip. Two pixels in from the
	# leading edge and three down from the top is metal on every axe.
	if image:
		var width := floorf(image.get_width() * 0.5) - Weapon.visible_rect(image).position.x
		_blade = Vector2(width - 1.5, 3.5 - Weapon.blade_length(image, sprite))
	else:
		_blade = Vector2(7.5, -16.5) if _heavy else Vector2(4.5, -11.5)


# A negative step selects the standing frame. Otherwise use the walk set
# for the tucked legs, feet forward, and landing brace.
func body_step(elapsed: float) -> int:
	if elapsed <= 0.17 or elapsed >= 0.675:
		return -1
	if elapsed < 0.36:
		return 1
	if elapsed < 0.468:
		return 0
	return 3 if elapsed < 0.549 else 2


func _ready_pose(t: float) -> float:
	return smoothstep(0.0, 0.15, t) - smoothstep(0.405, 0.51, t)


func _strike(t: float) -> float:
	return smoothstep(0.443, CONTACT, t) - smoothstep(0.665, 0.895, t)


func lean(elapsed: float) -> Vector2:
	var crouch := smoothstep(0.0, 0.10, elapsed) - smoothstep(0.109, 0.163, elapsed)
	var ready := _ready_pose(elapsed)
	var strike := _strike(elapsed)
	var bob := 0.55 * cos(4 * elapsed) * (1 - maxf(ready, strike))
	# The body texture faces left before the field transform is applied.
	return Vector2(1.45 * ready - 2 * strike, 2 * crouch + 1.75 * strike + bob).round()


func free_hand(at: Vector2, facing: int, elapsed: float) -> Vector2:
	var ready := _ready_pose(elapsed)
	var strike := _strike(elapsed)
	var offset := Vector2(-8 + 17 * ready - strike, -8 + roundf(0.64 * cos(4 * elapsed)) - 3 * (ready + strike))
	return at + offset.round() * Vector2(facing, 1) * Weapon.SCALE


func pose(at: Vector2, facing: int, elapsed: float) -> Transform2D:
	var brace := smoothstep(0.0, 0.142, elapsed)
	var lift := smoothstep(0.092, 0.345, elapsed)
	var slam := smoothstep(0.415, CONTACT, elapsed)
	var recover := smoothstep(0.662, 0.915 if _heavy else 0.885, elapsed)
	var rest := Vector2(10 if _heavy else 9, -10 + 0.58 * cos(elapsed * 4))
	var grip := rest.lerp(Vector2(-7 if _heavy else -5, -14), brace)
	grip -= Vector2(1.2, 3 if _heavy else 2) * lift
	grip = grip.lerp(Vector2(11, -9) if _heavy else Vector2(10, -8), slam) + Vector2(5, -8) * sin(PI * slam)
	grip = grip.lerp(rest, recover)

	var idle := -99.0 if _heavy else -104.0
	var angle := idle - (45 if _heavy else 41) * brace - (20 if _heavy else 13) * lift
	angle = lerpf(angle, 20 if _heavy else 29, slam)
	var ray := Vector2.from_angle(deg_to_rad(lerpf(angle, idle, recover)))
	var mirror := Vector2(facing, 1) * Weapon.SCALE
	return Transform2D(-ray.orthogonal() * mirror, -ray * mirror, at + grip * mirror)


func in_front(at: Vector2, facing: int, current: Transform2D) -> bool:
	return (current.origin.x - at.x) * facing >= 7 * Weapon.SCALE \
		or -current.y.x * facing >= cos(deg_to_rad(-82)) * Weapon.SCALE


func contact_offset(facing: int) -> Vector2:
	return pose(Vector2.ZERO, facing, CONTACT) * _blade


func draw_trail(canvas: Node2D, at: Vector2, facing: int, elapsed: float, current: Transform2D,
		feet_at: Callable = Callable()) -> void:
	if elapsed <= 0.427 or elapsed >= 0.557:
		return
	var alpha := smoothstep(0.427, 0.474, elapsed) * (1 - smoothstep(0.54, 0.557, elapsed))
	# Include the dive in the path even when the frame rate is low. Anchor
	# the last point directly to the transform used to draw the weapon.
	var points := PackedVector2Array()
	for i in TRAIL_STEPS:
		var t := maxf(0.418, elapsed - 0.059 * (1.0 - float(i) / TRAIL_STEPS))
		var feet: Vector2 = feet_at.call(t) if feet_at.is_valid() else at
		points.append(pose(feet, facing, t) * _blade)
	points.append(current * _blade)
	_strip(canvas, points, 5.1 if _heavy else 4.2, Color("#eddfc0b6"), alpha)
	_strip(canvas, points, 3.27 if _heavy else 2.8, Color("#fff8dfef"), alpha)
	_strip(canvas, points, 1.4, Color("#fffffe"), alpha)


func _strip(canvas: Node2D, points: PackedVector2Array, radius: float, color: Color, alpha: float) -> void:
	for i in TRAIL_STEPS:
		var u := float(i + 1) / TRAIL_STEPS
		var width := roundf(2 * radius * pow(u, 0.77)) * Weapon.SCALE
		if width == 0 or points[i] == points[i + 1]:
			continue
		var tint := Color(color, color.a * alpha * minf(1, 2 * u))
		canvas.draw_line(points[i], points[i + 1], tint, width)
