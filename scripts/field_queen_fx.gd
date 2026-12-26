extends RefCounted

const Common := preload("res://scripts/field_white_mane_fx.gd")
const SWEEP := preload("res://resource/Sprites/VFX/monster/spider_sweep.png")
const MIST := preload("res://resource/Sprites/VFX/monster/queen_mist.png")
const MIST_DURATION := 0.76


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


static func volley(canvas: Node2D, at: Vector2, age: float, fired: int, interval: float, windup: float) -> void:
	var flash := age - (fired - 1) * interval
	if fired > 0 and flash < 0.25:
		canvas.draw_circle(at, 35 + flash * 160, Color("ffdfff", 0.85 * (1 - flash / 0.25)), false, 2)
	if fired == 6:
		return
	for i in 12:
		var angle := deg_to_rad(30 * i + 4 * fired)
		var u := clampf(1 + (age - fired * interval) / (windup if fired == 0 else interval), 0, 1)
		dot(canvas, at + Vector2.from_angle(angle) * (95 - 57 * u), 1 + 3 * u, Color("f4bcff", u))


static func sweep(canvas: Node2D, at: Vector2, aim: Vector2, age: float) -> void:
	if age < 0 or age >= 0.48:
		return
	canvas.draw_set_transform(at.round() + Vector2.UP * 14, Vector2.LEFT.angle_to(aim))
	canvas.draw_texture_rect_region(SWEEP, Rect2(-225, -189, 225, 378), Rect2(100 * floori(age * 25), 0, 100, 168), Color("ffeabc"))
	canvas.draw_set_transform(Vector2.ZERO)


static func warning_circle(canvas: Node2D, p: Vector2, radius: float, fill: float) -> void:
	dot(canvas, p, radius, Color("b0183e45"))
	dot(canvas, p, radius * fill, Color("ee3c4261"))
	canvas.draw_circle(p, radius, Color("ff9183"), false, 2)


static func mist(canvas: Node2D, p: Vector2, radius: float, age: float, windup: float, front: bool) -> void:
	if age < 0:
		if front:
			sparkle(canvas, p + Vector2.UP * 43, age + windup)
		else:
			var fill := clampf(1.0 + age / windup, 0, 1)
			warning_circle(canvas, p, radius, fill)
			if fill > 0.03:
				canvas.draw_circle(p, radius * fill, Color("ffc6ae7a"), false, 2)
		return
	if age >= MIST_DURATION:
		return
	var grow := sqrt(minf(age / 0.17, 1.0))
	var alpha := 1.0 - smoothstep(0.25, MIST_DURATION, age)
	if not front:
		dot(canvas, p, radius * grow, Color("8d2db9", 0.34 * alpha))
		canvas.draw_circle(p, radius * grow, Color("e790fa", 0.7 * alpha), false, 2)
	# Split the puffs at the queen's feet so the back half stays behind her.
	for i in 40:
		var offset := Vector2.from_angle(i * 2.4) * sqrt((i + 1) / 40.0) * grow * (radius - 32 + 29 * age)
		if (offset.y > 7) != front:
			continue
		offset.y -= age * (32 + (i % 5) * 9)
		var point := ((p + offset) / 2).round() * 2
		var size := 3 if i % 3 == 0 else 2
		var opacity := alpha * (0.58 + 0.38 * sin(2.8 * age + i * 0.39) ** 2)
		var box := Rect2(point - Vector2(16, 13) * size, MIST.get_size() * size)
		canvas.draw_texture_rect(MIST, box, false, Color(1, 1, 1, opacity))
		if i % 2 == 0:
			var star := point + Vector2(4, -28)
			canvas.draw_rect(Rect2(star - Vector2(1, 4), Vector2(2, 8)), Color("fde3ff", alpha))
			canvas.draw_rect(Rect2(star - Vector2(4, 1), Vector2(8, 2)), Color("fde3ff", alpha))


static func rain_ground(canvas: Node2D, p: Vector2, radius: float, age: float, warning: float) -> void:
	if age < -warning or age >= 0.84:
		return
	if age < 0:
		warning_circle(canvas, p, radius, 1 + age / warning)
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
