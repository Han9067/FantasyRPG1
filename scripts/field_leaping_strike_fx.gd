extends RefCounted

const LAUNCH := 0.15
const CONTACT := 0.55
const FRAME := Vector2(208, 168)
const GLOW := Rect2(496, 672, 64, 64)
const WAVE := Rect2(780, 672, 288, 168)
const STONE := Rect2(1068, 672, 16, 16)
const CHIPS := [Color("#b49566"), Color("#614634"), Color("#e0c390")]
const MARK := Vector2(104, 56)

var _start: Vector2
var _center: Vector2
var _scale: Vector2
var _radius: float
var _factor: float
var _mark_row: int
var _sheet: Texture2D
var _cracks: Texture2D


func _init(start: Vector2, center: Vector2, radius: float, face: int) -> void:
	_start = start
	_center = center
	# Work in native sprite pixels. The two crack patterns are rasterized
	# separately to keep the individual fissures one pixel wide at either reach.
	_scale = Vector2(face, 1) * 2
	_radius = radius / 2.0
	_factor = _radius / 120.0
	_mark_row = 4 if radius > 80 else 0
	_sheet = Game.texture("assets/effects/death_leap.png")
	_cracks = Game.texture("assets/effects/leaping_strike.png")


func draw_ground(canvas: Node2D, age: float) -> void:
	if age >= LAUNCH and age < LAUNCH + 0.42:
		canvas.draw_set_transform(_start, 0, _scale)
		_launch(canvas, age - LAUNCH)
		canvas.draw_set_transform(Vector2.ZERO)
	if age + 0.000001 < CONTACT or age >= CONTACT + 1.3:
		return
	var t := maxf(0, age - CONTACT)
	canvas.draw_set_transform(_center, 0, _scale)
	_ground(canvas, t)
	_burst(canvas, t, false)
	if t < 0.241:
		_impact(canvas, t)
	canvas.draw_set_transform(Vector2.ZERO)


func draw_front(canvas: Node2D, age: float) -> void:
	if age + 0.000001 < CONTACT or age >= CONTACT + 0.95:
		return
	var t := maxf(0, age - CONTACT)
	canvas.draw_set_transform(_center, 0, _scale)
	if t < 0.095:
		var strength := 1 - smoothstep(0.006, 0.095, t)
		_sprite(canvas, Vector2.ZERO, GLOW, Vector2(32, 26), Color(1, 0.78, 0.34, 0.9 * strength))
		_spark(canvas, Vector2.ZERO, 8 * strength, Color("#ffdc69"))
		if t < 0.036:
			_sprite(canvas, Vector2(-7, -4), GLOW, Vector2(66, 64), Color(1, 0.83, 0.6, 0.56 * (1 - t / 0.036)))
	_burst(canvas, t, true)
	canvas.draw_set_transform(Vector2.ZERO)


func _sprite(canvas: Node2D, at: Vector2, region: Rect2, size: Vector2, tint: Color) -> void:
	if tint.a > 0.008:
		var pixels := size.round()
		canvas.draw_texture_rect_region(_sheet, Rect2(at.round() - (pixels * 0.5).floor(), pixels), region, tint)


func _dust(canvas: Node2D, at: Vector2, index: int, size: Vector2, tint: Color) -> void:
	_sprite(canvas, at, Rect2(160 + index % 7 * 48, 672, 48, 48), size, tint)


func _launch(canvas: Node2D, t: float) -> void:
	for i in 9:
		var k := t / (0.269 + 0.034 * (i % 5))
		if k >= 1:
			continue
		var spread := 1 - pow(1 - k, 3)
		var at := Vector2.from_angle(i * 2.42) * Vector2(3 + 14 * spread, 1 + 5 * spread)
		at -= Vector2(6, 6 + i % 5) * k
		var radius := 3 + (i % 4) * 1.3 + 3 * spread
		_dust(canvas, at, i, Vector2(2, 1.66) * radius, Color(1.14, 1.05, 0.98, (1 - smoothstep(0.2, 1, k)) * 0.85))
	for i in 9:
		var k := t / (0.162 + 0.026 * (i % 5))
		if k >= 1:
			continue
		var at := Vector2((i * 17 % 21 - 14) * k * 2, -(6 + i % 6) * 4 * k * (1 - k))
		canvas.draw_rect(Rect2(at.round(), Vector2(1 + i % 2, 1)), CHIPS[i % 3])


func _ground(canvas: Node2D, t: float) -> void:
	var light := 0.43 * (1 - smoothstep(0.046, 0.27, t)) + 0.17 * (1 - smoothstep(0.46, 1.15, t))
	_sprite(canvas, Vector2.ZERO, GLOW, Vector2(340, 296) * _factor, Color(1, 0.62, 0.25, light))
	var shadow := 0.88 * (1 - smoothstep(0.6, 1.24, t))
	_sprite(canvas, Vector2.ZERO, GLOW, Vector2(275, 185) * _factor, Color(0.13, 0.055, 0.1, shadow))
	# Open at 60 fps, hold the white cut, then cool at 24 fps.
	var frame := mini(8, roundi(t * 60)) + roundi(maxf(0, t - 1.0 / 3) * 24)
	var cell := Vector2(frame % 8, _mark_row + floori(frame / 8.0))
	canvas.draw_texture_rect_region(_cracks, Rect2(Vector2(-52, -26), MARK), Rect2(cell * MARK, MARK))
	if t < 0.285:
		var radius := _radius * (1 - 0.7 * pow(maxf(0, 1 - t / 0.17), 2.7))
		_sprite(canvas, Vector2.ZERO, WAVE, Vector2(2.06, 1.35) * radius, Color(Color.WHITE, 1 - smoothstep(0.08, 0.285, t)))


func _impact(canvas: Node2D, t: float) -> void:
	var frame := mini(23, roundi(t * 100))
	var cell := Vector2(frame % 6, floori(frame / 6.0))
	var size := (FRAME * (1.6 * _factor)).round()
	var pivot := Vector2(floorf(size.x / 2), roundf(size.y * 103 / 168))
	canvas.draw_texture_rect_region(_sheet, Rect2(-pivot, size), Rect2(cell * FRAME, FRAME), Color(Color.WHITE, 0.97))
	if t < 0.105:
		var strength := pow(1 - t / 0.105, 1.4)
		_spark(canvas, Vector2(0, -2), 10 * strength, Color("#fff2b8"))
		canvas.draw_rect(Rect2(-roundf(14 * strength), 0, 1 + roundf(32 * strength), 1), Color("#fffad6"))


func _spark(canvas: Node2D, at: Vector2, radius: float, color: Color) -> void:
	if radius <= 0.5:
		return
	var x := roundf(radius)
	var y := roundf(radius * 1.45)
	canvas.draw_rect(Rect2(at - Vector2(x, 0), Vector2(2 * x + 1, 1)), color)
	canvas.draw_rect(Rect2(at - Vector2(0, y), Vector2(1, 2 * y + 1)), color)
	if radius >= 3:
		canvas.draw_rect(Rect2(at - Vector2.ONE, Vector2(3, 3)), Color.WHITE)


func _burst(canvas: Node2D, t: float, front: bool) -> void:
	if t < 0.7:
		_clouds(canvas, t, front)
	if t < 0.95:
		_stones(canvas, t, front)


func _clouds(canvas: Node2D, t: float, front: bool) -> void:
	for i in 33:
		var ray := Vector2.from_angle(deg_to_rad(i * 137.51 + 8))
		if (ray.y > 0.43) != front:
			continue
		var age := t - (i * 23 + 5) % 17 * 0.003
		var k := age / (0.335 + (i * 79 + 36) % 31 * 0.0105)
		if k <= 0 or k >= 1:
			continue
		var spread := 1 - pow(1 - k, 3.9)
		var size := (0.48 + 0.84 * smoothstep(0, 0.48, k)) * (8 + i * 13 % 17) * (1 - 0.28 * k) * _factor
		var distance := 10 + spread * (61 + (i * 53 + 22) % 49)
		var at := ray * Vector2(1, 0.69) * distance
		at += Vector2(sin(i * 27 + 4 * k) * 3, -(12 + absf(ray.x) * 14 + i * 17 % 27) * sqrt(k))
		if front:
			at.y += 19 * spread
			size *= 0.82
		var alpha := (0.58 if front else 0.87) * smoothstep(0, 0.073, k) * (1 - smoothstep(0.37, 1, k))
		var heat := roundf((1 - smoothstep(0.01, 0.22, age)) * 5) / 5
		var tint := Color(1.15 + 0.66 * heat, 1 + 0.41 * heat, 0.9 + 0.21 * heat, alpha)
		_dust(canvas, at * _factor, i, Vector2(2.3, 1.97) * size, tint)


func _stones(canvas: Node2D, t: float, front: bool) -> void:
	for i in 29:
		var ray := Vector2.from_angle(deg_to_rad(i * 137.51 + 10))
		if (ray.y > 0.06) != front:
			continue
		var age := t - (i * 7 + 6) % 13 * 0.002
		var duration := 0.23 + 0.008 * ((i * 53 + 17) % 51)
		if age < 0 or age > duration * 1.36 + 0.08:
			continue
		var k := minf(1, age / duration)
		var bounce := clampf((age / duration - 1) / 0.26, 0, 1)
		var height := 4 * (k * (1 - k) + 0.105 * bounce * (1 - bounce)) * (27 + duration * duration * (105 + i % 5 * 18))
		var travel := k + 0.39 * k * (1 - k) + bounce * 0.185
		var at := ray * Vector2(1, 0.69) * (11 + (46 + i * 47 % 83) * travel) * _factor
		if height > 3:
			canvas.draw_rect(Rect2(at.round(), Vector2(2, 1)), Color("#4b3b38"))
		var size := 1.6 + (i * 53 + 13) % 37 * 0.145 * _factor
		var tint := Color(1.68, 1.42, 1.08) if age < 0.135 else Color.WHITE
		tint.a = 1 - smoothstep(duration * 1.16, duration * 1.36 + 0.08, age)
		_sprite(canvas, at + Vector2.UP * height * _factor, STONE, Vector2.ONE * size, tint)
