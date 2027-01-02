extends "res://scripts/field_holy_attack_fx.gd"

const EDGE := Color("#eeb34f")
const WARM := Color("#fff2c1")


static func draw_orb(view: Node2D, at: Vector2, age: float) -> void:
	_prepare()
	var skill: Dictionary = Game.data.active.holy_orb
	var duration: float = skill.effectDuration / 1000.0
	var since_first: float = age - skill.castDuration / 1000.0
	var pulse := 0.0
	if since_first >= 0 and age < duration:
		pulse = 1.0 - smoothstep(0, 0.17, fposmod(since_first, skill.burstInterval))
	var alpha := _fade(age, 0.24, duration - 0.14, duration)
	if alpha > 0.003:
		var scale := sqrt(_fade(age, 0.27, duration - 0.18, duration))
		var r := (16.0 + 0.72 * sin(age * 5.0) + pulse * 1.55) * scale
		_glow(view, at, Vector2.ONE * 43, Color(CANDLE, alpha * 0.65))
		_glow(view, at, Vector2.ONE * 32, Color(HONEY, alpha * 0.73))
		_glow(view, at, Vector2.ONE * r * 1.44, Color(CREAM, alpha * 0.94))
		view.draw_circle(at.round(), r, Color(WARM, alpha))
		view.draw_circle(at.round(), r * 0.936, Color(PEARL, alpha))
		view.draw_circle((at + Vector2(1.6, 2.1)).round(), r * 0.72, Color(HONEY, alpha * 0.75))
		_glow(view, at - Vector2(2, 2), Vector2.ONE * r * 1.25, Color(Color.WHITE, alpha))
		view.draw_circle((at - Vector2(2, 2)).round(), r * 0.59, Color(Color.WHITE, alpha))
		_flare(view, at, 31, CREAM, alpha * pulse, 1.0)
		# Keep the circular silhouette intact through the flash.
		view.draw_circle(at.round(), r + 0.55, Color(EDGE, alpha), false, 2.1 * scale, true)
		for i in 19:
			var u := fposmod(_noise(i) + age * (0.38 + _noise(i + 40) * 0.52), 1.0)
			var shine := sin(u * PI) * alpha
			var p := at + Vector2.from_angle(i * 2.39996 + age * 0.7) * (18 + u * 11)
			_pin(view, p, 1 + _noise(i + 6) * 1.5, PEARL, shine)
			if i % 7 == 0:
				_spark(view, p, 3.3 * shine, shine)
	if age < 0.33:
		for i in 28:
			var u := clampf((age - 0.02 * _noise(i)) / 0.31, 0, 1)
			var p := at + Vector2.from_angle(i * 2.4) * (1 - u) * 46
			_pin(view, p, 1.6 + _noise(i) * 2.1, CREAM, sin(u * PI))
	if age > duration - 0.2:
		var end := age - duration + 0.2
		_light(view, at, 13, CREAM, _fade(end, 0.125, 0.23, 0.41))
		for i in 24:
			var u := clampf((end - 0.03) / (0.4 + 0.21 * _noise(i)), 0, 1)
			var p := at + Vector2.from_angle(i * 2.4) * (1 - pow(1 - u, 2)) * (13 + _noise(i) * 24)
			_pin(view, p + Vector2.UP * u * 11, 1.1 + _noise(i + 9) * 1.7, PEARL, sin(u * PI))


static func draw_flight(view: Node2D, at: Vector2, ray: Vector2, distance: float) -> void:
	if distance < 0.1 or ray.is_zero_approx():
		return
	_prepare()
	var length := minf(56, distance)
	_glow(view, at, Vector2.ONE * 10, Color(CREAM, 0.92))
	_glow(view, at - ray * 6, Vector2.ONE * 12, Color(HONEY, 0.55))
	_ray(view, at, -ray, length, 5, HONEY, 0.95)
	_ray(view, at, -ray, length * 1.32, 2, Color.WHITE, 1)
	view.draw_line(at, at - ray * length * 0.62, Color.WHITE, 1.6)
	view.draw_line(at, at + ray * 4, CREAM, 1)
	_diamond(view, at, 2, Color.WHITE)
	for i in 8:
		var p := at - ray * (_noise(i + 29) * length * 1.45) + ray.orthogonal() * (_noise(i) * 2 - 1) * 5
		_pin(view, p, 0.8 + _noise(i) * 0.8, PEARL, 0.81)


static func draw_impact(view: Node2D, at: Vector2, age: float) -> void:
	draw_effect(view, {"id":"holy_orb", "at":at}, age)
