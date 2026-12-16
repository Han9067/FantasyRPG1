extends RefCounted

const Humanoid := preload("res://scripts/field_humanoid.gd")
const Weapon := preload("res://scripts/field_weapon.gd")
const Preview := preload("res://scripts/adventurer_preview.gd")
static var blade: ImageTexture


static func _shine(c: Node2D, pos: Vector2, r: float, tint: Color) -> void:
	var size := roundi(r) * 2
	if size < 2:
		return
	c.draw_rect(Rect2(pos.x - size / 2.0, pos.y - 1, size, 2), tint)
	c.draw_rect(Rect2(pos.x - 1, pos.y - size / 2.0, 2, size), tint)
	if size >= 10:
		c.draw_rect(Rect2(pos - Vector2(2, 2), Vector2(4, 4)), Color.WHITE)


static func charge(c: Node2D, gob: Humanoid, at: Vector2, cut: float, pct: float) -> void:
	var pose := Weapon.pose(gob.center(at), gob.aim, gob.facing, cut, false, false)
	var art := Game.texture(Preview.ROOT + gob.sprite().path + ".png")
	var tip := pose * (Vector2.UP * Weapon.blade_length(art, gob.sprite()))
	var center := tip.lerp(pose.origin, 0.3)
	for i in 8:
		var p := fposmod(2.0 * pct + i * 0.165, 1.0)
		var pt := center + Vector2.from_angle(i * 2.43) * (1 - p) * 44.0
		c.draw_rect(Rect2(pt.round(), Vector2(3, 3)), Color("#9addff", p))
	_shine(c, tip.round(), pct * 11, Color("#a0edff"))


static func _make_blade() -> ImageTexture:
	var image := Image.create_empty(32, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		var k := (y - 31.5) / 32.0
		var a := sqrt(1 - k * k)
		var x := roundi(a * 30)
		var span := roundi(1 + a * a * 9)
		image.fill_rect(Rect2i(x - span - 1, y, span + 2, 1), Color("#1b364e"))
		image.fill_rect(Rect2i(x - span, y, span, 1), Color("#519ad4"))
		for portion: float in [0.7, 0.4]:
			var width := ceili(span * portion)
			image.fill_rect(Rect2i(x - width, y, width, 1), Color("#99e4ff" if portion > 0.5 else "#f6ffff"))
	return ImageTexture.create_from_image(image)


static func crescent(c: Node2D, origin: Vector2, direction: Vector2, distance: float, age: float, size := 1.0, opacity := 1.0) -> void:
	if not blade:
		blade = _make_blade()
	var mid := origin + Vector2.UP * 21 + direction * (28 + distance)
	c.draw_set_transform(mid.round(), direction.angle(), Vector2.ONE * size)
	var op := opacity * (1.0 - smoothstep(1.0, 1.25, age))
	c.draw_texture_rect(blade, Rect2(0, -64, 64, 128), false, Color(Color.WHITE, op))
	for i in 14:
		var p := fposmod(i * 0.187 + age * 3.3, 1)
		var h := roundf(sin(float(i) * 11.14) * 54)
		var pt := Vector2(42 - h * h * 0.014 - p * 56, h)
		c.draw_rect(Rect2(pt.round(), Vector2(roundf(8 * (1 - p) + 2), 2)), Color("#9de7ff", op * (1 - p)))
	c.draw_set_transform(Vector2.ZERO)


static func warning(c: Node2D, center: Vector2, radius: float, age: float, windup: float, arrival: float, duration: float) -> void:
	if age >= arrival + duration:
		return
	var p := clampf(age / windup, 0, 1)
	var alpha := 1.0 - smoothstep(duration - 0.14, duration, age - arrival)
	c.draw_circle(center, radius, Color("#fe5346", alpha * (0.1 + 0.19 * p)))
	c.draw_arc(center, radius, 0, TAU, 96, Color("#ff6a55", alpha), 4)
	if age < windup:
		if p > 0:
			c.draw_arc(center, radius, -PI / 2, -PI / 2 + TAU * p, 96, Color("#ffdda0"), 3)
		for i in 4:
			_shine(c, center + Vector2.from_angle(i * PI * 0.5) * radius, 5, Color("#fff1be"))
	c.draw_arc(center, radius - 5, 0, TAU, 96, Color("#faa564", 0.44 * alpha), 1)


static func rush(c: Node2D, actor: Dictionary, origin: Vector2, target: Vector2, elapsed: float, duration: float) -> void:
	if elapsed < 0 or elapsed > duration + 0.17:
		return
	var body: Humanoid = actor.humanoid
	for j in 6:
		var age := elapsed - duration * j / 6.0
		if age >= 0 and age < 0.17:
			var at := origin.lerp(target, j / 6.0)
			c.draw_set_transform(at.round(), 0, Vector2(-body.facing, 1) * Weapon.SCALE)
			c.draw_texture(body.body(), -body.body_anchor(), Color(0.8, 0.91, 1.0, 0.58 * (1 - age / 0.17)))
			c.draw_set_transform(Vector2.ZERO)
			actor.dash.fx._draw_dust(c, at, age, j)


static func _cut(c: Node2D, at: Vector2, angle: float, span: float, age: float, fin: bool) -> void:
	var lifespan := 0.22 if fin else 0.14
	if age < 0 or age > lifespan:
		return
	var t := age / lifespan
	var fade := 1.0 - smoothstep(0.44, 1.0, t)
	var axis := Vector2.from_angle(angle)
	var normal := axis.orthogonal()
	var start := smoothstep(0.52, 1, t)
	var end := smoothstep(0, 0.35, t)
	var width := (9 if fin else 5) * (1 - 0.55 * t)
	for i in 3:
		var pts := PackedVector2Array()
		var col: Color = [Color("#253958"), Color("#70cefc"), Color("#fffef4")][i]
		col.a = fade
		for side in [-1, 1]:
			for j in 17:
				var progress := lerpf(start, end, j / 16.0 if side == -1 else 1 - j / 16.0)
				var across := maxf(0.05, sin(PI * progress))
				var offset: float = across * (side * width * (1.28 - i * 0.45) + 5)
				pts.append(at + axis * (progress - 0.5) * span + normal * offset)
		if end - start > 0.09:
			c.draw_colored_polygon(pts, col)
	for side in [-1, 1]:
		var s: Vector2 = at + axis * (side * 0.44 * span) + normal * side * t * 10
		_shine(c, s.round(), (1 - t) * (7 if fin else 3), Color("#d8faff", fade))


static func cuts(c: Node2D, center: Vector2, age: float) -> void:
	if age >= 0 and age < 0.92:
		for i in 13:
			var ang := i * 2.39996 + 0.53
			var off := Vector2.from_angle(ang + PI / 2) * sin(i * 4.318) * 80
			var span := 2.0 * sqrt(130 * 130 - off.length_squared())
			_cut(c, center + off, ang, span, age - i * 0.048, false)
		_cut(c, center, PI * 0.25, 276, age - 0.63, true)
		_cut(c, center, -PI * 0.25, 276, age - 0.68, true)
		if age > 0.65:
			var f := (age - 0.65) / 0.27
			for i in 18:
				var pos := center + Vector2.from_angle(i * 2.40) * (36 + (i % 5) * 13 + f * 56)
				_shine(c, pos.round(), (1 - f) * 4, Color("#ceefff"))
