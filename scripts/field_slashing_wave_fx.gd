extends RefCounted

const CRESCENT := preload("res://assets/skills/slashing_wave_projectile.png")
const MID := Vector2(0, -26)
const ICE := Color("#74dfff")
const AZURE := Color("#319cff")
const COBALT := Color("#0873fe")
const PALE := Color("#9ae5ff")
const LIGHT := Color("#a3ebff")
const FLECKS := [AZURE, ICE, COBALT, LIGHT]
const BURST := [PALE, AZURE, ICE, COBALT]
const HIT_DURATION := 0.177
const FADE_DURATION := 0.36
static var _glow: GradientTexture2D


func _init() -> void:
	if _glow:
		return
	_glow = GradientTexture2D.new()
	_glow.width = 96
	_glow.height = 96
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(1, 0.5)
	_glow.gradient = Gradient.new()
	_glow.gradient.offsets = PackedFloat32Array([0, 0.25, 0.5, 0.75, 1])
	_glow.gradient.colors = PackedColorArray([Color.WHITE, Color(Color.WHITE, 0.70),
		Color(Color.WHITE, 0.375), Color(Color.WHITE, 0.11), Color(Color.WHITE, 0)])


static func draw_range(canvas: CanvasItem, origin: Vector2, ray: Vector2, reach: float, width: float) -> void:
	if reach <= 0:
		return
	canvas.draw_set_transform(origin, ray.angle())
	var box := Rect2(0, -width * 0.5, reach, width)
	canvas.draw_rect(box, Color("#de0f1f4f"))
	canvas.draw_rect(box, Color("#832631"), false, 2.5)
	canvas.draw_rect(box, Color("#ff8a70"), false, 1.2)
	for i in ceili(reach / 64.0):
		for side: float in [-1.0, 1.0]:
			var notch := Vector2(64 * i, side * width * 0.5)
			canvas.draw_line(notch, notch - Vector2(0, side * 4), Color("#ffc5ad"))
	for i in 3:
		var x := reach - 8 - 6 * i
		if x >= 5:
			canvas.draw_polyline(PackedVector2Array([Vector2(x - 5, 6), Vector2(x, 0), Vector2(x - 5, -6)]),
				Color(PALE, 0.84 - i * 0.16), 1.4)
	canvas.draw_set_transform(Vector2.ZERO)


func _light(canvas: CanvasItem, at: Vector2, size: Vector2, tint: Color, alpha: float) -> void:
	if alpha > 0.001:
		canvas.draw_texture_rect(_glow, Rect2((at - size * 0.5).round(), size), false, Color(tint, alpha))


func _star(canvas: CanvasItem, at: Vector2, size: float, tint: Color, alpha: float) -> void:
	if size < 0.6 or alpha < 0.01:
		return
	var p := at.round()
	var r := roundi(size)
	_light(canvas, p, Vector2.ONE * size * 3.8, tint, alpha * 0.78)
	canvas.draw_line(p - Vector2(0, r), p + Vector2(0, r + 1), Color(tint, alpha))
	canvas.draw_line(p - Vector2(r * 0.71, 0), p + Vector2(r * 0.71 + 1, 0), Color(tint, alpha))
	var core := Vector2.ONE * (3 if size > 3 else 1)
	canvas.draw_rect(Rect2((p - core * 0.5).round(), core), Color(LIGHT, alpha))


func _shard(canvas: CanvasItem, at: Vector2, axis: Vector2, length: float, width: float, tint: Color, alpha: float) -> void:
	if alpha <= 0.02 or length < 0.1:
		return
	var tip := axis * length
	var side := axis.orthogonal() * width
	canvas.draw_colored_polygon(PackedVector2Array([at + tip * 0.4, at + side, at - tip * 0.72, at - side]), Color(tint, alpha))


# distance is the simulated leading edge. Keep the same tip anchor when the width
# changes or an obstacle shortens the flight. Only the artwork is raised to chest level.
func draw(canvas: CanvasItem, origin: Vector2, ray: Vector2, distance: float, width: float, age: float, flight: float) -> void:
	if age < -0.055 or age >= flight + FADE_DURATION:
		return
	var tip := origin + MID + ray * distance
	var fade := clampf((age - flight) / 0.13, 0, 1)
	var size := width / 96.0 * (0.42 + 0.58 * smoothstep(-0.018, 0.093, age)) * (1 - 0.74 * fade)
	var alpha := smoothstep(-0.055, 0.014, age) * (1 - smoothstep(0, 0.12, age - flight))
	if alpha > 0.01:
		_light(canvas, tip - ray * 12, Vector2(94, 106), Color("#1263ed"), alpha * 0.72)
		_light(canvas, tip - ray * 2, Vector2(64, 98), AZURE, alpha * 0.35)
		_flecks(canvas, tip, ray, size, age, alpha)
		canvas.draw_set_transform(tip.round(), ray.angle(), Vector2.ONE * size)
		canvas.draw_texture(CRESCENT, Vector2(-66, -64), Color(Color.WHITE, alpha))
		canvas.draw_set_transform(Vector2.ZERO)
	var flash := sin(clampf((age + 0.04) / 0.24, 0, 1) * PI)
	_star(canvas, origin + MID + ray * minf(51, distance), 11 * flash, ICE, flash)
	if age >= flight - 0.03:
		_scatter(canvas, tip - ray * 9, ray, age - flight + 0.03)


# Keep the wake clear down the centre. The blue sparks follow the two edges.
func _flecks(canvas: CanvasItem, tip: Vector2, ray: Vector2, size: float, age: float, alpha: float) -> void:
	var side := ray.orthogonal()
	var center := tip - ray * 18 * size
	for i in 13:
		var phase := fposmod(i * 0.4362 + age * 4.2, 1.0)
		var offset := (1 if i % 2 else -1) * (13 + 18 * absf(sin(i * 6.7)))
		var p := center + (side * offset * (0.72 + 0.51 * phase) - ray * (11 + 56 * phase)) * size
		var brightness := sin(phase * PI) * alpha
		var tint: Color = FLECKS[i % 4]
		_shard(canvas, p, (ray - side * offset * 0.004).normalized(), 3 + absf(sin(1.54 * i)) * 5, 1.23, tint, brightness)
		if i % 4 == 0:
			_light(canvas, p, Vector2(17, 6), tint, brightness * 0.57)
	for i in 6:
		var phase := fposmod(0.545 * i + age * 3.9, 1.0)
		var p := center + (side * (33 + sin(i * 4) * 5) - ray * (55 * phase + 4)) * size
		_star(canvas, p, (2.9 + sin(i * 7.4)) * sin(phase * PI), COBALT, sin(phase * PI) * alpha)


func _scatter(canvas: CanvasItem, at: Vector2, ray: Vector2, age: float) -> void:
	var side := ray.orthogonal()
	_star(canvas, at, 16 * (1 - smoothstep(0, 0.153, age)), ICE, 1 - smoothstep(0.075, 0.135, age))
	for i in 32:
		var phase := (age - 0.006 * (i % 8)) / (0.21 + 0.14 * absf(sin(i * 3.65)))
		if phase <= 0 or phase >= 1:
			continue
		var offset := sin(0.89 * i)
		var direction := (ray * cos(i * 4.73) + side * (offset + 0.38 * sin(i * 3.9))).normalized()
		var p := at + side * offset * (26 + 16 * phase) - ray * 17 * offset * offset * (1 - phase) + direction * (2 + 26 * phase)
		var color: Color = BURST[i % 4]
		_shard(canvas, p, direction, 1 + 9 * (1 - phase), 1.56 - phase, color, 1 - phase * phase)
		if i % 4 == 0:
			_star(canvas, p, 3.2 * (1 - phase), color, 1 - phase)


func draw_hit(canvas: CanvasItem, at: Vector2, ray: Vector2, age: float) -> void:
	if age < 0 or age >= HIT_DURATION:
		return
	var phase := age / HIT_DURATION
	var alpha := 1 - phase * phase
	_star(canvas, at, 11 * (1 - phase), ICE, alpha)
	for i in 8:
		var direction := ray.rotated(i * 2.434 + sin(i))
		_shard(canvas, at + direction * (6 + 16 * sqrt(phase)), direction, 13 * (1 - phase), 1.21, PALE, alpha)
