extends RefCounted

const PALE := Color("#9ae5ff")
const SKY := Color("#2f9bff")
const DEEP := Color("#085be9")
const CERULEAN := Color("#73d6ff")
const LIGHT := Color("#a3ebff")
const FADE_DURATION := 0.36
static var _glow: ImageTexture


func _init() -> void:
	if _glow:
		return
	var image := Image.create(96, 96, false, Image.FORMAT_RGBA8)
	for y in 96:
		for x in 96:
			var intensity := maxf(0, 1 - Vector2(x - 47.5, y - 47.5).length() / 48.0)
			image.set_pixel(x, y, Color(Color.WHITE, intensity * intensity * (2.0 - intensity)))
	_glow = ImageTexture.create_from_image(image)


static func gesture(elapsed: float) -> float:
	return smoothstep(0, 0.125, elapsed) - smoothstep(0.36, 0.68, elapsed)


# The glow sits behind the actor. Only the rising ribbons in front have hard edges.
func draw_ground(canvas: CanvasItem, at: Vector2, elapsed: float, duration := 10.0) -> void:
	if elapsed < 0 or elapsed >= duration:
		return
	var burst := sin(PI * clampf(elapsed / 0.82, 0, 1))
	var fade := 1 - smoothstep(duration - 0.6, duration, elapsed)
	var pulse := sin(elapsed * 4.3)
	_light(canvas, at + Vector2.UP * 24, Vector2(100, 124) + Vector2.ONE * 50 * burst,
		SKY, (0.48 + 0.12 * pulse + 0.65 * burst) * fade)
	_light(canvas, at, Vector2(96 + 44 * burst, 29 + 21 * burst), DEEP, (0.62 + 0.15 * pulse) * fade)
	_light(canvas, at, Vector2(64, 19), CERULEAN, 0.82 * fade)
	if elapsed < 0.84:
		for i in 18:
			var direction := Vector2.from_angle(TAU * i / 18)
			var f := clampf((elapsed - 0.03 * (i % 5)) / 0.6, 0, 1)
			var level := sin(f * PI)
			var p := at + direction * Vector2(35, 8) * (1.2 - f * 0.54) + Vector2.UP * 78 * f * f
			_light(canvas, p, Vector2(9, 55 * level), SKY, level)
			_shard(canvas, p, Vector2.UP, level * (26 + sin(i * 32) * 18), 1.3, CERULEAN, level)


func draw_front(canvas: CanvasItem, at: Vector2, elapsed: float, duration := 10.0) -> void:
	if elapsed < 0 or elapsed > duration + FADE_DURATION:
		return
	if elapsed < duration:
		var fade := 1 - smoothstep(duration - 0.4, duration, elapsed)
		var onset := smoothstep(0, 0.38, elapsed)
		var flash := sin(PI * clampf((elapsed - 0.12) / 0.39, 0, 1))
		_light(canvas, at + Vector2.UP * 24, Vector2(76, 92), CERULEAN, flash * 0.58)
		for i in 13:
			var p := fposmod(0.85 * elapsed + i * 0.569, 1.0)
			var alpha := sin(PI * p) * fade * onset
			var x := (1 if i % 2 else -1) * (20 + 7 * sin(p * 5 + i * 2.78) + sin(i * 12) * 4)
			var pos := at + Vector2(x, -73 * p + 4 * sin(i * 3.9))
			if i % 3 == 0:
				_star(canvas, pos, 3.1 * alpha, alpha)
			else:
				_speck(canvas, pos, 2.2 * alpha, Color(PALE if i % 2 else SKY, alpha))
				_light(canvas, pos, Vector2(8, 12), SKY, alpha * 0.6)
		if elapsed <= 0.92:
			_draw_burst(canvas, at, elapsed)
	if elapsed >= duration - 0.3:
		var p := (elapsed - (duration - 0.3)) / (0.3 + FADE_DURATION)
		for j in 9:
			var pos := at + Vector2(sin(j * 42.3) * 25, -54 * p - cos(j * 1.41) * 17)
			_speck(canvas, pos, 1.7, Color(CERULEAN, sin(PI * p)))


func _draw_burst(canvas: CanvasItem, at: Vector2, elapsed: float) -> void:
	for i in 2:
		var f := clampf((elapsed - i * 0.13) / 0.66, 0, 1)
		var alpha := sin(PI * f)
		if alpha < 0.18 / 3.7:
			continue
		var center := at + Vector2.UP * 57 * f * f
		var angle := f * TAU * 1.17 + PI * i
		var radius := Vector2(39 - 11 * f, 8)
		var points := PackedVector2Array()
		points.resize(40)
		for j in 40:
			var step := j / 39.0
			points[j] = (center + Vector2.from_angle(angle + step * 2.96) * radius + Vector2.UP * 8 * step).round()
		canvas.draw_polyline(points, Color(SKY, alpha * 0.75), 3.7 * alpha)
		if 1.7 * alpha >= 0.18:
			canvas.draw_polyline(points, Color(PALE, alpha), 1.7 * alpha)
		_star(canvas, points[39], 6 * alpha, alpha)
	for i in 19:
		var f := clampf((elapsed - 0.17 - (i % 4) * 0.026) / 0.5, 0, 1)
		var direction := Vector2.from_angle(i * TAU / 19.0)
		var p := at + Vector2.UP * 28 + direction * Vector2(48, 51) * sqrt(f)
		_shard(canvas, p, direction, 10 * (1 - f), 1.4, PALE, sin(PI * f))
		if i % 5 == 2:
			_star(canvas, p, 6 * sin(PI * f), sin(PI * f))


func _light(canvas: CanvasItem, at: Vector2, size: Vector2, tint: Color, alpha: float) -> void:
	if alpha > 0.001:
		canvas.draw_texture_rect(_glow, Rect2((at - size * 0.5).round(), size), false, Color(tint, minf(alpha, 1)))


func _speck(canvas: CanvasItem, at: Vector2, size: float, tint: Color) -> void:
	if size >= 0.42:
		canvas.draw_rect(Rect2((at - Vector2.ONE * size * 0.5).round(), Vector2.ONE * maxf(1, roundf(size))), tint)


func _star(canvas: CanvasItem, at: Vector2, size: float, alpha: float) -> void:
	if size < 0.6 or alpha < 0.01:
		return
	var p := at.round()
	var r := roundi(size)
	_light(canvas, p, Vector2.ONE * size * 3.8, CERULEAN, alpha * 0.78)
	canvas.draw_line(p - Vector2(0, r), p + Vector2(0, r + 1), Color(CERULEAN, alpha))
	canvas.draw_line(p - Vector2(r * 0.71, 0), p + Vector2(r * 0.71 + 1, 0), Color(CERULEAN, alpha))
	_speck(canvas, p, 3 if size > 3 else 1, Color(LIGHT, alpha))


func _shard(canvas: CanvasItem, at: Vector2, axis: Vector2, length: float, width: float, tint: Color, alpha: float) -> void:
	if alpha <= 0.02 or length <= 0.1:
		return
	var tip := axis * length
	var side := axis.orthogonal() * width
	canvas.draw_colored_polygon(PackedVector2Array([at + tip * 0.4, at + side, at - tip * 0.72, at - side]), Color(tint, alpha))
