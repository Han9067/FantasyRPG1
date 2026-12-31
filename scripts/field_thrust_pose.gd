extends RefCounted

const Weapon := preload("res://scripts/field_weapon.gd")
const CONTACT := 0.18

var duration: float
var _aim: Vector2
var _heavy: bool


func _init(direction: Vector2, two_handed: bool) -> void:
	_aim = direction.normalized()
	_heavy = two_handed
	duration = 0.72 if two_handed else 0.64


# Brace the hilt with the blade pointing forward. A short draw transitions
# into the same lunge whether the incoming attack came from ahead or behind.
static func brace(rest: Transform2D, center: Vector2, facing: int, amount: float) -> Transform2D:
	var ray := Vector2(facing, -0.42).normalized()
	var grip := center + Vector2(8 * facing, -1) * Weapon.SCALE
	var lifted := Transform2D(-ray.orthogonal() * facing * Weapon.SCALE, -ray * Weapon.SCALE, grip)
	return rest.interpolate_with(lifted, amount)


func _pull(t: float) -> float:
	return smoothstep(0.0, 0.072, t) - smoothstep(0.08, CONTACT - 0.01, t)


func _drive(t: float) -> float:
	return smoothstep(CONTACT - 0.105, CONTACT, t) - smoothstep(CONTACT + 0.07, CONTACT + 0.32, t)


# The counter steps back and springs forward without displacing the hit box.
func offset(t: float) -> Vector2:
	return (_aim * (3.0 * _drive(t) - 3.0 * _pull(t))).round() * Weapon.SCALE


func lean(t: float) -> Vector2:
	var forward := 1.5 * _drive(t) - _pull(t)
	return Vector2(-absf(_aim.x) * forward, _aim.y * forward + _pull(t)).round()


func pose(rest: Transform2D, center: Vector2, facing: int, t: float) -> Transform2D:
	rest = brace(rest, center, facing, 1.0 - smoothstep(0.0, 0.12, t))
	var ready := smoothstep(0.0, 0.10, t) - smoothstep(CONTACT + 0.125, duration, t)
	var extension := smoothstep(CONTACT - 0.10, CONTACT, t) - smoothstep(CONTACT + 0.02, CONTACT + 0.20, t)
	var reach := (11.0 if _heavy else 10.0) + 5.0 * extension - 2.0 * _pull(t)
	var grip := center + _aim * reach * Weapon.SCALE
	# Start from the equipped hand's own ready angle, including a vertical offhand.
	var idle := atan2(-rest.y.y, -rest.y.x * facing)
	var angle := atan2(_aim.y, absf(_aim.x)) - deg_to_rad(16.0) * _pull(t)
	var y := rest.y.rotated((angle - idle) * facing * ready)
	return Transform2D(y.orthogonal() * facing, y, rest.origin.lerp(grip, ready))


# A short point of light follows the blade. Hits elsewhere in the rectangle
# have their own sparks, so the streak never stretches to a target's position.
func draw_trail(canvas: CanvasItem, current: Transform2D, elapsed: float, blade_length: float) -> void:
	var t := elapsed - CONTACT
	if t <= -0.08 or t >= 0.29:
		return
	var alpha := 1.0 - smoothstep(0.045, 0.29, t)
	var length := (blade_length + 3.0) * smoothstep(-0.08, 0.02, t)
	var tail := length * (1.0 - alpha)
	if length - tail < 1.0:
		return
	var tint := Color(1, 1, 1, alpha)
	canvas.draw_set_transform((current * Vector2(0, -3)).round(), (-current.y).angle(), Vector2.ONE * Weapon.SCALE)
	for i in range(roundi(tail), roundi(length)):
		var u := (i + 0.5 - tail) / (length - tail)
		var width := alpha * minf(u / 0.38, (1.0 - u) / 0.62)
		var edge := roundi(width * 4.0)
		var rim := roundi(width * 3.0)
		var core := roundi(width * 1.7)
		canvas.draw_rect(Rect2(i, -edge, 1, 2 * edge + 1), Color("#399bbb") * tint)
		canvas.draw_rect(Rect2(i, -rim, 1, 2 * rim + 1), Color("#81dffa") * tint)
		canvas.draw_rect(Rect2(i, -core, 1, 2 * core + 1), tint)
	for side in [-1.0, 1.0]:
		var a := Vector2(length * 0.28, side * (3.0 + t * 26.0))
		var b := Vector2(length * 0.82, side * (3.0 + t * 10.0))
		canvas.draw_line(a.round(), b.round(), Color("#e4fbff") * tint, 1.0)
	canvas.draw_set_transform(Vector2.ZERO)
