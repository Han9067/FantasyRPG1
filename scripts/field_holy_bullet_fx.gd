extends "res://scripts/field_holy_fx.gd"

const ID := "holy_bullet"
const IMPACT_TIME := 0.56
const SUN := Color("#ffb225")
const HOT := Color("#fff6ae")
const WHITE := Color("#fffff6")
const AMBER_EDGE := Color("#ff7316")
static var _cores: Array[ImageTexture] = []


# Keep the pixel edges round at all firing angles. Only the flecks follow the ray.
static func _make_cores() -> void:
	for radius in [10, 11, 12]:
		var image := Image.create_empty(27, 27, false, Image.FORMAT_RGBA8)
		for y in 27:
			for x in 27:
				var p := Vector2(x - 13, y - 13)
				var edge: float = p.length() - radius
				if edge > 1.18:
					continue
				var color := ORANGE
				if p.distance_to(Vector2(1, -1)) < radius - 4:
					color = WHITE
				elif edge < -2.8:
					color = HOT
				elif edge < -1.5:
					color = AMBER
				elif edge < 0.18:
					color = Color("#ffe465")
				image.set_pixel(x, y, color)
		_cores.append(ImageTexture.create_from_image(image))


# Visual noise must not advance the combat RNG.
static func _noise(i: int) -> float:
	return fposmod(sin(i * 71.73 + 12.948) * 7412.657, 1.0)


static func _shine(view: Node2D, at: Vector2, radius: float, alpha: float) -> void:
	_glow(view, at, Vector2.ONE * radius * 3.0, Color(AMBER_EDGE, 0.82 * alpha))
	_glow(view, at, Vector2.ONE * radius * 1.75, Color("#ffe465", 0.78 * alpha))
	_glow(view, at, Vector2.ONE * radius, Color(HOT, 0.90 * alpha))


static func draw_flight(view: Node2D, at: Vector2, ray: Vector2, age: float, speed: float) -> void:
	_prepare()
	if _cores.is_empty():
		_make_cores()
	var distance := speed * age
	var side := ray.orthogonal()
	for i in 14:
		var u := fposmod(age * 5.0 + _noise(i), 1.0)
		var dx := u * 52.0
		if dx > distance:
			continue
		var pos := at - ray * dx + side * ((_noise(i + 72) - 0.5) * (15 + u * 23))
		var alpha := sin(u * PI)
		if i % 4 == 1:
			_spark(view, pos, 3.3 * alpha, alpha)
		else:
			var end := pos - ray * (2.0 + 4.0 * alpha)
			view.draw_line(pos.round(), end.round(), Color(IVORY if i % 3 else GOLD, alpha), 1 + i % 2)
	var step := roundi(sin(age * 35.0) * 0.56)
	var light := smoothstep(0.0, 25.0, distance)
	var radius := 11.0 + step
	_glow(view, at - ray * 6, Vector2(38, 23), Color(ORANGE, 0.67 * light))
	_shine(view, at, 14, 0.93 * light)
	view.draw_texture(_cores[step + 1], at.round() - Vector2(13, 13), Color(Color.WHITE, light))
	for i in 3:
		var spin := age * 7.5 + i * TAU / 3
		_arc(view, at, Vector2.ONE * (radius + 0.4), Color(HOT, light), 1.7, spin, 1.30)
		_arc(view, at, Vector2.ONE * (radius - 2), Color(IVORY, light), 1, spin + 0.56, 0.9)
	_spark(view, at + Vector2(6, -8), 3.6 + 1.1 * sin(age * 26), light)


static func draw_impact(view: Node2D, at: Vector2, age: float) -> void:
	_prepare()
	var expansion := 1.0 - pow(1.0 - minf(1.0, age / 0.45), 3.0)
	var flash := 1.0 - smoothstep(0.025, 0.225, age)
	if flash > 0.01:
		_shine(view, at, 14.6, flash)
		for i in 9:
			var ray := Vector2.from_angle(2.01 + i * 2.4)
			var tip := (at + ray * (18 + _noise(i + 6) * 31) * (0.45 + 0.77 * expansion)).round()
			var wing := ray.orthogonal() * (4.1 * flash)
			view.draw_colored_polygon(PackedVector2Array([at + wing, tip, at - wing]), Color(SUN, flash))
			view.draw_line(at, tip, Color(WHITE, flash), 1.8 * flash)
		view.draw_circle(at, (6 + 10 * expansion) * flash, Color(WHITE, flash))
		for i in 4:
			_arc(view, at, Vector2.ONE * (8 + 21 * expansion), Color(HOT, 0.8 * flash), 1.2, i * PI / 2 + 0.57 * expansion, 0.85)
	for i in 14:
		var u := (age - _noise(i + 6) * 0.045) / (0.29 + _noise(i + 67) * 0.22)
		if u <= 0 or u >= 1:
			continue
		var alpha := sin(pow(u, 0.63) * PI)
		var ray := Vector2.from_angle(2.28 + i * 2.4)
		var pos := at + ray * (10 + (1.0 - pow(1.0 - u, 2.3)) * (12 + 25 * _noise(i + 7))) + Vector2.DOWN * 12 * u * u
		if i % 3 == 0:
			_spark(view, pos, alpha * (1.7 + _noise(i + 31) * 2.9), alpha)
		else:
			var tail := (pos - ray * (1 + 5 * (1.0 - u))).round()
			view.draw_line(pos.round(), tail, Color(AMBER_EDGE, alpha), 2)
			view.draw_line(pos.round(), tail, Color(IVORY, alpha), 1)
