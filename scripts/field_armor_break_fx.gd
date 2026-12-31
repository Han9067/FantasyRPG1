extends RefCounted

const SCALE := Vector2(2, 2)
const STEEL := [Color("#667e9f"), Color("#e29424"), Color("#304464")]
const LIGHT := Color("#ffdc81")
const BADGE := [Vector2(0, -11), Vector2(10, -7), Vector2(10, 1), Vector2(7, 6),
	Vector2(0, 11), Vector2(-7, 6), Vector2(-10, 1), Vector2(-10, -7)]
const CRACK := [Vector2(4, -10), Vector2(-2, -1), Vector2(2, 0), Vector2(-4, 9)]
const PLATES := [
	[Vector2(4, -10), Vector2(-2, -1), Vector2(2, 0), Vector2(-4, 9),
		Vector2(-8, 5), Vector2(-10, 1), Vector2(-10, -7), Vector2(0, -11)],
	[Vector2(4, -10), Vector2(-2, -1), Vector2(2, 0), Vector2(-4, 9),
		Vector2(0, 11), Vector2(7, 6), Vector2(10, 1), Vector2(10, -7)],
]


# Draw inside the enemy health bar's existing screen-space transform.
static func badge(canvas: Node2D, at: Vector2) -> void:
	var pose := Transform2D(0, at.round())
	var rim := PackedVector2Array(BADGE)
	canvas.draw_colored_polygon(pose * rim, Color("#231820"))
	canvas.draw_colored_polygon(pose.scaled_local(Vector2.ONE * 0.88) * rim, Color("#ffcc7e"))
	canvas.draw_colored_polygon(pose.scaled_local(Vector2.ONE * 0.68) * rim, Color("#ca452d"))
	var crack := pose * PackedVector2Array(CRACK)
	canvas.draw_polyline(crack, Color("#7e2824"), 4)
	canvas.draw_polyline(crack, Color("#fff6c7"), 2)


static func draw(canvas: Node2D, fx: Dictionary, age: float) -> void:
	if age < 0.0:
		return
	if age < 0.38:
		var radius: float = fx.radius * (1.0 - pow(1.0 - age / 0.38, 3))
		var tint := Color(1, 1, 1, 0.9 * (1.0 - smoothstep(0.054, 0.354, age)))
		canvas.draw_set_transform(fx.at, 0, Vector2(1, 0.55))
		for i in 7:
			var angle := i * TAU / 7
			var color := LIGHT if i % 3 else Color("#fff4cc")
			canvas.draw_arc(Vector2.ZERO, radius, angle, angle + 0.69, 14, color * tint, 4 if age < 0.1 else 2)
		canvas.draw_set_transform(fx.at, 0, SCALE)
		for i in 9:
			var u := age / 0.38
			var at := Vector2((i * 7 % 15 - 7) * (1 + 4 * u), -sin(u * PI) * (i % 4 + 2))
			canvas.draw_circle(at.round(), 3.0 * (1 - u), Color("#e6c39b88") * tint)
	for i in fx.hits.size():
		var at: Vector2 = fx.hits[i]
		_shatter(canvas, at.round(), age, i, fx.radius > 64)
	canvas.draw_set_transform(Vector2.ZERO)


static func _shatter(canvas: Node2D, at: Vector2, age: float, index: int, heavy: bool) -> void:
	canvas.draw_set_transform(at, 0, SCALE)
	var force := 1.15 if heavy else 1.0
	var tint := Color(1, 1, 1, 1.0 - smoothstep(0.32, 0.61, age))
	# Vary shard trajectories between targets without advancing combat RNG.
	for i in (18 if heavy else 14):
		var angle := -3.5 + fposmod(i * 2.4 + index * 0.82, 3.84)
		var speed := (36 + (i * 23 + index * 7) % 65) * force
		var point := Vector2.from_angle(angle) * speed * age + Vector2.DOWN * 147 * age * age
		if point.y > 17:
			continue
		var axis := Vector2.from_angle(angle + ((i * 13) % 19 - 9) * age)
		var size := (1.2 + i % 3 * 0.75) * tint.a
		var head := point + axis * size
		canvas.draw_line((point - axis * size).round(), head.round(), STEEL[i % 3] * tint, 2)
		canvas.draw_line(head.round(), (point + axis.orthogonal() * size).round(), LIGHT * tint, 1)
	if age < 0.13:
		var radius := 14.0 * force * (1.0 - age / 0.13)
		var star := PackedVector2Array()
		for i in 16:
			var axis := Vector2.from_angle(i * PI / 8.0 + index * 0.27)
			star.append(axis * (0.33 if i % 2 else 1.0))
		canvas.draw_set_transform(at, 0, SCALE * radius)
		canvas.draw_colored_polygon(star, Color("#ffa638"))
		canvas.draw_set_transform(at, 0, SCALE * radius * 0.76)
		canvas.draw_colored_polygon(star, Color.WHITE)
	if age < 0.012 or age >= 0.485:
		return
	var v := clampf((age - 0.06) / 0.42, 0.0, 1.0)
	tint.a = smoothstep(0.012, 0.06, age) - smoothstep(0.22, 0.485, age)
	for i in 2:
		var side := i * 2 - 1
		var offset := Vector2(side * (1 + 15 * (2 * v - v * v) * force), v * v * 21 - 17 * sin(v * 2.72))
		canvas.draw_set_transform(at + offset.round() * SCALE, side * v * deg_to_rad(78), SCALE)
		var plate := PackedVector2Array(PLATES[i])
		canvas.draw_colored_polygon(plate, Color("#1b1c2a") * tint)
		canvas.draw_colored_polygon(Transform2D.IDENTITY.scaled(Vector2.ONE * 0.90) * plate, LIGHT * tint)
		canvas.draw_colored_polygon(Transform2D.IDENTITY.scaled(Vector2.ONE * 0.71) * plate, STEEL[i * 2] * tint)
		canvas.draw_polyline(PackedVector2Array(CRACK), Color("#fff6c7") * tint, 1.5)
