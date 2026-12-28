extends RefCounted

const MARK := preload("res://assets/skills/taunt.png")
const GOLD := Color("#ffcf63")
const WHITE := Color("#fff6d6")

static var glow: GradientTexture2D
var started := -INF
var gesture := 0.0


func reset() -> void:
	started = -INF
	gesture = 0.0


func advance(now: float) -> void:
	var age := now - started
	gesture = smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(0.22, 0.47, age))


func draw_ground(canvas: Node2D, feet: Vector2, now: float) -> void:
	var age := now - started
	if age >= 0.47:
		return
	if not glow:
		glow = GradientTexture2D.new()
		glow.fill = GradientTexture2D.FILL_RADIAL
		glow.fill_from = Vector2(0.5, 0.5)
		glow.fill_to = Vector2(1, 0.5)
		glow.gradient = Gradient.new()
		glow.gradient.colors = PackedColorArray([Color.WHITE, Color.TRANSPARENT])
	var alpha := 0.42 * smoothstep(0, 0.065, age) * (1.0 - smoothstep(0.21, 0.47, age))
	canvas.draw_texture_rect(glow, Rect2(feet - Vector2(65, 85), Vector2(130, 106)), false, Color(Color("#ff753a"), alpha))


# Only short voice accents. The base face and head sprites are unchanged.
func draw(canvas: Node2D, feet: Vector2, now: float) -> void:
	var age := now - started
	if age > 0.45:
		return
	var origin := feet + Vector2(3, -24)
	for side in [-1, 1]:
		for i in 3:
			var angle: float = [-0.88, -0.38, 0.22][i] if side < 0 else [-0.9, -0.42, 0.31][i]
			var distance: float = [32, 30, 28][i] if side < 0 else [43, 45, 44][i]
			var ray := Vector2(side * cos(angle), sin(angle))
			var t: float = (age - 0.04 - (0.028 if side < 0 else 0.0) - 0.012 * i) / [0.36, 0.33, 0.35][i]
			_accent(canvas, origin, ray, distance, 33, t, [25, 38, 26][i], i == 1)
	for i in 3:
		var ray := Vector2.from_angle(-PI / 2 + (i - 1) * 0.38)
		_accent(canvas, origin, ray, 36, 21, (age - 0.04 - 0.018 * i) / 0.345, 21 if i == 1 else 13, i == 1)


static func _accent(canvas: Node2D, origin: Vector2, ray: Vector2, distance: float,
		travel: float, t: float, length: float, bright: bool) -> void:
	if t <= 0 or t >= 1:
		return
	var extent := length * sin(PI * t)
	if extent < 3:
		return
	var alpha := smoothstep(0, 0.12, t) * (1 - smoothstep(0.45, 1, t))
	var start := origin + ray * (distance + travel * t * t)
	var end := start + ray * extent
	var width := ray.orthogonal() * 4.3
	canvas.draw_colored_polygon(PackedVector2Array([start, end + width, end + ray * 3 - width]), Color(Color("#721a1c"), alpha))
	canvas.draw_colored_polygon(PackedVector2Array([start + ray * 2, end - ray + width * 0.7,
		end + ray - width * 0.65]), Color(WHITE if bright else GOLD, alpha))


static func draw_mark(canvas: Node2D, anchor: Vector2, age: float, remaining: float) -> void:
	var fade := smoothstep(-0.01, 0.065, age) * smoothstep(0, 0.12, remaining)
	var size := 25.0 + 7.0 * smoothstep(0, 0.06, age) + 4.0 * sin(PI * minf(1, age / 0.18))
	var extent := Vector2.ONE * roundf(size)
	canvas.draw_texture_rect(MARK, Rect2((anchor + Vector2(0, 2) - extent / 2).round(), extent), false, Color(Color.WHITE, fade))
