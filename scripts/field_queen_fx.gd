extends RefCounted

const Common := preload("res://scripts/field_white_mane_fx.gd")
const SWEEP := preload("res://resource/Sprites/VFX/monster/spider_sweep.png")


static func dot(canvas: Node2D, at: Vector2, radius: float, color: Color) -> void:
	canvas.draw_circle((at / 2).round() * 2, maxf(1, roundf(radius)), color)


static func orb(canvas: Node2D, at: Vector2, radius: float) -> void:
	dot(canvas, at, radius + 5, Color("d463ff25"))
	dot(canvas, at, radius + 2, Color("38174b"))
	dot(canvas, at, radius, Color("9731d1"))
	dot(canvas, at - Vector2.ONE, radius * 0.75, Color("d65bff"))
	dot(canvas, at - Vector2.ONE * 2, radius * 0.5, Color("f9b9ff"))
	dot(canvas, at - Vector2(3, 4), 2, Color("fffcff"))


static func burst(canvas: Node2D, at: Vector2, u: float, radius: float) -> void:
	if u < 0 or u >= 1:
		return
	for i in 17:
		var offset := Vector2.from_angle(i * 2.397) * radius * (0.43 + 0.54 * fposmod(i * 0.379, 1.0)) * u * (2 - u)
		var point := at + offset + Vector2(0, 52 * u * u - 42 * u)
		dot(canvas, point, (5 if i % 2 else 3) * (1 - u), Color("f7acff" if i % 4 else "ba43e4", 1 - u * u))


static func sparkle(canvas: Node2D, point: Vector2, now: float) -> void:
	for i in 6:
		var u := fposmod(now * 1.3 + i * 0.173, 1.0)
		var p := point + Vector2(cos(3.29 * i) * 19, -9 - u * 29)
		var span := 5 * sin(PI * u)
		canvas.draw_line(p - Vector2.UP * span, p + Vector2.UP * span, Color("f0d4ff"), 2)
		canvas.draw_line(p - Vector2.LEFT * span, p + Vector2.LEFT * span, Color("e398ff"), 2)


static func charge(canvas: Node2D, at: Vector2, u: float) -> void:
	for i in 8:
		var f := fposmod(0.21 * i + u * 1.2, 1)
		dot(canvas, at + Vector2.from_angle(i * 2.4) * 36 * (1 - f), 2, Color("f6acff", sin(PI * f)))
	orb(canvas, at, 3 + u * 9)


static func volley(canvas: Node2D, at: Vector2, age: float, fired: int, interval: float) -> void:
	var flash := age - (fired - 1) * interval
	if fired > 0 and flash < 0.25:
		canvas.draw_circle(at, 35 + flash * 160, Color("ffdfff", 0.85 * (1 - flash / 0.25)), false, 2)
	if fired == 6:
		return
	for i in 12:
		var angle := deg_to_rad(30 * i + 4 * fired)
		var u := clampf(1 + (age - fired * interval) / (1.1 if fired == 0 else interval), 0, 1)
		dot(canvas, at + Vector2.from_angle(angle) * (95 - 57 * u), 1 + 3 * u, Color("f4bcff", u))


static func sweep(canvas: Node2D, at: Vector2, aim: Vector2, age: float) -> void:
	if age < 0 or age >= 0.48:
		return
	canvas.draw_set_transform(at.round() + Vector2.UP * 14, Vector2.LEFT.angle_to(aim))
	canvas.draw_texture_rect_region(SWEEP, Rect2(-225, -189, 225, 378), Rect2(100 * floori(age * 25), 0, 100, 168), Color("ffeabc"))
	canvas.draw_set_transform(Vector2.ZERO)


static func rain_ground(canvas: Node2D, p: Vector2, radius: float, age: float, warning: float) -> void:
	if age < -warning or age >= 0.84:
		return
	if age < 0:
		dot(canvas, p, radius, Color("b0183e45"))
		dot(canvas, p, radius * (1 + age / warning), Color("ee3c4261"))
		canvas.draw_circle(p, radius, Color("ff9183"), false, 2)
	else:
		var extent := radius * sqrt(minf(1.0, age / 0.25))
		var alpha := 1 - smoothstep(0.19, 0.84, age)
		dot(canvas, p, extent, Color("662392", 0.6 * alpha))
		canvas.draw_circle(p, extent, Color("eb96ff", alpha), false, 3)
		for i in 6:
			var point := p + Vector2.from_angle(i * 2.44) * extent * (0.3 + 0.14 * (i % 4))
			dot(canvas, point, 4 + 3 * sin(age * 8 + i), Color("c14bfc", alpha * 0.73))


static func rain_front(canvas: Node2D, p: Vector2, radius: float, age: float) -> void:
	if age >= -0.32 and age < 0:
		var tip := p + Vector2.UP * 355 * (1 - pow(1 + age / 0.32, 1.45))
		for j in 5:
			dot(canvas, tip + Vector2.UP * (10 + j * 9), 9 - j * 1.4, Color("df76ff", 0.81 - j * 0.15))
		orb(canvas, tip, 12)
	elif age >= 0:
		burst(canvas, p, age / 0.48, radius * 1.2)
		if age < 0.18:
			canvas.draw_circle(p, radius * age / 0.18, Color("ffedff", 1 - age / 0.18), false, 4)
