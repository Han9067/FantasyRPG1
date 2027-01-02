extends "res://scripts/field_holy_fx.gd"

const ARROW := "holy_arrow"
const BUSTER := "holy_buster"
const HAMMER := "holy_hammer"
const TIP := 104.0
const HIT_TIME := 0.52
const PEARL := Color("#fffef9")
const CREAM := Color("#fff6e1")
const HONEY := Color("#ffe3af")
const CANDLE := Color("#ffbd54")
const ASH := Color("#dce2eb")
const ICE := Color("#f4f6fa")

static var _rim: GradientTexture2D


# Deterministic particles independent of combat and loot rolls.
static func _noise(i: float) -> float:
	return fposmod(sin(i * 71.73 + 12.948) * 7412.657, 1.0)


static func _ring(view: Node2D, at: Vector2, radius: float, color: Color, alpha: float) -> void:
	if alpha < 0.004:
		return
	if not _rim:
		_rim = GradientTexture2D.new()
		_rim.width = 224
		_rim.height = 224
		_rim.fill = GradientTexture2D.FILL_RADIAL
		_rim.fill_from = Vector2(0.5, 0.5)
		_rim.fill_to = Vector2(1, 0.5)
		_rim.gradient = Gradient.new()
		_rim.gradient.offsets = PackedFloat32Array([0, 0.65, 0.79, 0.845, 0.875, 0.91, 1.0])
		_rim.gradient.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.035),
			Color(1, 1, 1, 0.24), Color(1, 1, 1, 0.7), Color.WHITE, Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	var size := Vector2.ONE * roundf(radius)
	view.draw_texture_rect(_rim, Rect2(at.round() - size, 2 * size), false, Color(color, alpha))


static func _pin(view: Node2D, at: Vector2, r: float, color: Color, alpha: float) -> void:
	if alpha < 0.01:
		return
	if r > 1.5:
		_glow(view, at, Vector2.ONE * r * 3.6, Color(color, alpha * 0.48))
		_diamond(view, at, clampi(roundi(r * 0.64), 1, 4), Color(PEARL, alpha))
	else:
		var w := 1.0 + floorf(r * 0.74)
		_bar(view, at, w, w, Color(color, alpha))


static func _light(view: Node2D, at: Vector2, radius: float, color: Color, alpha: float) -> void:
	if alpha < 0.01 or radius < 0.2:
		return
	var r := Vector2.ONE * radius
	_glow(view, at, r * 2.20, Color(color, alpha * 0.54))
	_glow(view, at, r * 1.40, Color(color, alpha * 0.76))
	_glow(view, at, r * 0.95, Color(PEARL, alpha * 0.95))
	_glow(view, at, r * 0.66, Color(Color.WHITE, alpha))


static func _ray(view: Node2D, at: Vector2, dir: Vector2, reach: float, width: float, color: Color, alpha: float) -> void:
	if alpha < 0.005 or width < 0.01:
		return
	var tail := at + dir * reach
	var h := dir.orthogonal() * width
	var clear := Color(color, 0)
	var colors := PackedColorArray([Color(color, alpha), clear, clear])
	view.draw_polygon(PackedVector2Array([at, at + h, tail]), colors)
	view.draw_polygon(PackedVector2Array([at, at - h, tail]), colors)


static func _flare(view: Node2D, at: Vector2, radius: float, hue: Color, alpha: float, phase: float) -> void:
	if alpha < 0.01:
		return
	for i in 13:
		var dir := Vector2.from_angle(i * 2.39996 + 0.6 * phase)
		var k := _noise(i + phase * 9)
		var width := radius * (0.051 + 0.18 * _noise(i + phase))
		_ray(view, at, dir, radius * (0.46 + 0.66 * k), width, hue, alpha * 0.81)
		_ray(view, at, dir, radius * (0.55 + 0.57 * k), radius * 0.034, Color.WHITE, alpha * 0.80)


static func draw_windup(field: Control, cast: Dictionary) -> void:
	_prepare()
	var view: Node2D = field.world_view
	var age: float = field.clock - cast.start
	var progress: float = clampf(age / (cast.due - cast.start), 0, 1)
	var staff: Vector2 = field.skills.healing.caster_point
	var tint := ASH if cast.id == ARROW else HONEY
	var alpha := smoothstep(0, 0.06, age)
	_light(view, staff, 8.0, tint, alpha * 0.95)
	for i in 11:
		var u := clampf((age + 0.145 - _noise(i) * 0.12) / 0.315, 0, 1)
		var dir := Vector2.from_angle(i * 2.40 + u * 0.37)
		var p := staff + dir * (1 - u) * (20 + _noise(i + 7) * 19)
		_pin(view, p, 1 + _noise(i + 12) * 1.5, PEARL, sin(u * PI) * alpha)
	if cast.id == BUSTER:
		var center: Vector2 = cast.point + Vector2.UP * 8
		var k := smoothstep(0, 1, progress)
		_light(view, center, 6.0 + 10.0 * k, HONEY, k)
		for i in 20:
			var off := Vector2.from_angle(i * 2.4 + age * 1.1) * (1 - k) * (15 + _noise(i) * 36)
			_pin(view, center + off, 1 + _noise(i) * 1.66, PEARL, sin(k * PI))
	else:
		var k := smoothstep(0, 0.928, progress)
		var dir: Vector2 = cast.ray
		var origin: Vector2 = field._weapon_center()
		var tip := origin + dir * (TIP - (1.0 - k) * 7)
		view.draw_set_transform(tip.round(), dir.angle())
		_arrow(view, age, k)
		for i in 18:
			var p := Vector2(-12 - _noise(i) * 49, (1 - k) * sin(i * 2.4) * 25)
			_pin(view, p, 2 + _noise(i) * 0.72, ICE, sin(k * PI))
		view.draw_set_transform(Vector2.ZERO)


static func arrow_ground(view: Node2D, at: Vector2, dir: Vector2) -> void:
	_prepare()
	_glow(view, at + Vector2.DOWN * 30 - dir * 28, Vector2(61, 16), Color(ICE, 0.22))


static func draw_arrow(view: Node2D, shot: Dictionary) -> void:
	_prepare()
	var skill: Dictionary = Game.data.active[ARROW]
	var age: float = shot.age + skill.castDuration / 1000.0 - TIP / skill.speed
	view.draw_set_transform(shot.at.round(), shot.ray.angle())
	_arrow(view, age, 1.0)
	view.draw_set_transform(Vector2.ZERO)


# The drawing origin is the arrowhead. Three brightness steps give the
# featherless white shaft a soft edge without turning the tail into a beam.
static func _arrow(view: Node2D, age: float, alpha: float) -> void:
	if alpha < 0.01:
		return
	var length := 83 + roundi(2.8 * sin(age * 29))
	var head := 31 + roundi(sin(age * 11))
	_glow(view, Vector2.LEFT * 27, Vector2(54, 31), Color(ASH, 0.42 * alpha))
	_glow(view, Vector2.LEFT * 21, Vector2(27, 21), Color(ICE, 0.73 * alpha))
	_glow(view, Vector2.LEFT * 47, Vector2(44, 12), Color(ASH, 0.61 * alpha))
	for i in length:
		var u := float(i) / length
		var wave := sin(age * 28 + i * 0.13) * 0.99 + sin(age * 20 + i * 0.21) * 0.62
		var p := Vector2(-i, roundf(wave * smoothstep(0.29, 0.89, u)))
		var w := 1.35 + 0.49 * sin(age * 33 + i * 0.18) + 0.16 * sin(age * 19 + i * 0.44)
		w *= 1 - smoothstep(0.77, 1, u)
		var a := alpha * (1 - smoothstep(0.76, 1, u))
		if i <= head:
			w = (10.7 + sin(age * 23 + i * 0.06) * 0.64) * i / head
			w = lerpf(w, 1.2, clampf((i - 22.0) / 3, 0, 1))
		_bar(view, p, 1, w * 2 + 6, Color(ASH, 0.11 * a))
		_bar(view, p, 1, w * 2 + 3, Color(ICE, 0.29 * a))
		_bar(view, p, 1, maxf(1, w * 2), Color(Color.WHITE, a))
	for side: int in [-1, 1]:
		var h := 10.8 + sin(age * 21 + side * 1.34) * 0.78
		var q := Vector2(-head, h * side)
		view.draw_colored_polygon(PackedVector2Array([Vector2.ZERO, q.round(), Vector2(-22, 0)]), Color(Color.WHITE, alpha))
		_ray(view, Vector2(-17, 0), Vector2(-0.89, 0.46 * side).normalized(), 23, 5, Color.WHITE, 0.89 * alpha)
		_glow(view, q + Vector2(4, -side * 3), Vector2(10, 10), Color(ICE, 0.55 * alpha))
	for i in 14:
		var u := fposmod(_noise(i + 31) + age * (2.26 + 0.59 * _noise(i)), 1)
		var y := (1.5 + 14 * u) * sin(i * 12.4 + _noise(i) * 4 + age * 3.2)
		var p := Vector2(-29 - u * (45 + 29 * _noise(i + 8)), y)
		_pin(view, p, 0.94 + _noise(120 + i) * 1.44, PEARL, alpha * sin(u * PI))


static func buster_ground(view: Node2D, at: Vector2, age: float) -> void:
	_prepare()
	if age < 0:
		var charge := smoothstep(-0.30, 0, age)
		_glow(view, at, Vector2.ONE * (24 + 48 * charge), Color(CANDLE, 0.53 * charge))
		_glow(view, at, Vector2.ONE * (12 + 35 * charge), Color(HONEY, 0.69 * charge))
		return
	var fade := 1.0 - smoothstep(0.135, 0.51, age)
	var spread := 1.0 - pow(1.0 - minf(age / 0.18, 1.0), 3.0)
	_glow(view, at, Vector2.ONE * 151, Color(CANDLE, 0.78 * fade))
	_glow(view, at, Vector2.ONE * (32 + 82 * spread), Color(HONEY, 0.87 * fade))
	_glow(view, at, Vector2.ONE * (28 + 68 * spread), Color(CREAM, 0.88 * fade))
	_ring(view, at, 104 * (0.27 + spread * 0.73), HONEY, 0.33 * fade)
	_ring(view, at, 110 * (0.27 + spread * 0.73), CREAM, 0.28 * fade)
	_glow(view, at, Vector2(66, 25), Color(HONEY, 0.73 * (1 - smoothstep(0.22, 1.01, age))))
	_glow(view, at, Vector2(36, 14), Color(CREAM, 0.81 * (1 - smoothstep(0.21, 0.87, age))))
	_glow(view, at + Vector2.DOWN * 15, Vector2(26, 50), Color(HONEY, 0.46 * (1 - smoothstep(0, 0.70, age))))


static func draw_effect(view: Node2D, fx: Dictionary, age: float) -> void:
	_prepare()
	if fx.id == BUSTER and not fx.has("spark"):
		_explosion(view, fx.at + Vector2.UP * 8, age)
		return
	var at: Vector2 = fx.at
	var arrow: bool = fx.id == ARROW
	var size := 1.0 if arrow else 0.53
	var u := minf(age / 0.31, 1.0)
	var alpha := 1.0 - smoothstep(0.029, 0.21, age)
	var tone := ICE if arrow else HONEY
	if arrow:
		_ray(view, at, -fx.ray, 85, 6 * alpha, ICE, alpha)
		_ray(view, at, -fx.ray, 105, 2 * alpha, Color.WHITE, alpha)
		_ring(view, at, 8 + 27 * (1 - pow(1 - u, 3)), ICE, alpha * 0.47)
	_flare(view, at, (31 + 24 * u) * size, tone, alpha, 1.1)
	_light(view, at, 21 * size, tone, alpha)
	for i in 23:
		var t := clampf((age - _noise(i + 92) * 0.03) / (0.29 + _noise(i) * 0.21), 0, 1)
		var a := sin(pow(t, 0.62) * PI)
		var reach := size * (12 + _noise(i + 79) * 37) * (1 - pow(1 - t, 2.5))
		var p := at + Vector2.from_angle(i * 2.4) * reach + Vector2.DOWN * 12 * t * t
		_pin(view, p, 1.01 + _noise(i + 60) * 1.62, tone, a * 0.98)


static func _explosion(view: Node2D, at: Vector2, age: float) -> void:
	var u := minf(age / 0.33, 1.0)
	var wave := 1.0 - pow(1.0 - u, 2.9)
	var flash := 1.0 - smoothstep(0.09, 0.40, age)
	var light := 1.0 - smoothstep(0.18, 0.88, age)
	var center := at + Vector2.UP * 9 * u
	var r := (14 + 18 * sin(u * PI) + 5 * flash) * light
	_ring(view, at, 24 + 85 * wave, CREAM, 0.39 * (1 - smoothstep(0.095, 0.29, age)))
	_glow(view, center, Vector2.ONE * 120, Color(CREAM, flash * 0.16))
	for i in 9:
		var dir := Vector2.from_angle(0.415 + i * 2.4 + u * 0.08)
		var reach := (69 + _noise(i + 9) * 48) * (0.59 + 0.41 * wave)
		_ray(view, center, dir, reach, 13 + _noise(i) * 27, CREAM, 0.8 * flash)
		_ray(view, center, dir, reach * 1.15, 6 + _noise(i) * 6, PEARL, 0.91 * flash)
		_ray(view, center, dir, reach * 1.07, 2.11, PEARL, 0.96 * flash)
	_flare(view, center, 69 * (0.61 + 0.43 * wave), CREAM, flash * 0.71, 4.4)
	_light(view, center, r * 1.61, HONEY, light)
	_glow(view, center, Vector2.ONE * (r * 1.06), Color(PEARL, 0.98 * light))
	_glow(view, center, Vector2.ONE * (r * 0.86), Color(Color.WHITE, 0.99 * light))
	_glow(view, center + Vector2.UP * 18, Vector2(30, 52), Color(HONEY, 0.47 * light))
	for i in 102:
		var start := 0.083 + 0.45 * _noise(i + 123)
		var t := (age - start) / (0.42 + _noise(i + 4) * 0.33)
		if t <= 0 or t >= 1:
			continue
		var alpha := sin(PI * pow(t, 0.74))
		var spread := (13 + 33 * _noise(i + 99)) * (0.41 + 0.53 * t)
		var pos := center + Vector2(sin(i * 2.39996 + t * 0.85) * spread, 6 + sin(i * 2.7) * 11 - t * (28 + _noise(i + 16) * 57))
		if i % 8 == 1:
			_light(view, pos, 3.6 + _noise(i + 98) * 3, HONEY, alpha)
		_pin(view, pos, (1.17 + _noise(i + 3) * 2.1) * (0.7 + 0.3 * alpha), CREAM, alpha)
