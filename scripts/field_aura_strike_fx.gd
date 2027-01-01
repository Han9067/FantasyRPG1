extends RefCounted

const BEARD := preload("res://resource/Sprites/Weapons/one_axe/BeardAxe.png")
const PALE := Color("#9ae5ff")
const SKY := Color("#2f9bff")
const DEEP := Color("#085be9")
const ICE := Color("#74dfff")
const BLUE := Color("#1263ed")
const LIGHT := Color("#a3ebff")
const CORE := Color("#e3faff")
const HIT_DURATION := 0.158
const AXE_FADE := 0.175
const WAVE_FADE := 0.31

static var _halo: GradientTexture2D
static var _blade: ImageTexture
static var _pivot: Vector2


# Width is the full contact strip. For the three overlapping axes, B draws
# only a narrow guide down each strip and never changes the hit test.
static func draw_lane(canvas: CanvasItem, origin: Vector2, ray: Vector2, length: float, width: float, axe: bool) -> void:
	if length <= 0.0:
		return
	canvas.draw_set_transform(origin, ray.angle())
	var shown := width * 0.4 if axe else width
	var box := Rect2(0, -shown * 0.5, length, shown)
	canvas.draw_rect(box, Color("#d94343", 0.34 if axe else 0.31))
	canvas.draw_rect(box, Color("#8f1a29") if axe else Color("#901727"), false, 2.4 if axe else 2.3)
	canvas.draw_rect(box, Color("#ff7560") if axe else Color("#ff7660"), false, 1.4)
	if not axe:
		for j in 2:
			var x := length - 7 - j * 8
			if x >= 9:
				canvas.draw_polyline(PackedVector2Array([Vector2(x - 9, 9), Vector2(x, 0), Vector2(x - 9, -9)]),
					Color("#ffe2cd", 1.0 - j * 0.24), 2)
	canvas.draw_set_transform(Vector2.ZERO)


static func draw_origin(canvas: CanvasItem, origin: Vector2) -> void:
	canvas.draw_circle(origin, 4, Color("#ffe1b6"))


static func coat(canvas: CanvasItem, tip: Vector2, elapsed: float, start: float, contact: float) -> void:
	var flash := smoothstep(0, start, elapsed) * (1.0 - smoothstep(-0.025, 0.14, elapsed - contact))
	if flash <= 0.0:
		return
	canvas.draw_set_transform(tip.round())
	_light(canvas, Vector2.ZERO, Vector2(47, 47), BLUE, 0.9 * flash)
	_light(canvas, Vector2.ZERO, Vector2(25, 25), SKY, 0.6 * flash)
	if elapsed < start:
		for i in 8:
			var t := clampf(elapsed / start * 1.65 - i * 0.083, 0, 1)
			var axis := Vector2.from_angle(i * 2.4 + elapsed * 1.2)
			_shard(canvas, axis * (30 - 24 * t), axis, 7, 1.65, ICE, sin(PI * t))
	_star(canvas, Vector2.ZERO, 6 * flash, PALE, flash)
	canvas.draw_set_transform(Vector2.ZERO)


static func draw_hit(canvas: CanvasItem, pos: Vector2, ray: Vector2, age: float, axe: bool) -> void:
	if age < 0 or age >= HIT_DURATION:
		return
	var t := age / HIT_DURATION
	var alpha := 1.0 - t * t
	canvas.draw_set_transform(pos.round())
	_star(canvas, Vector2.ZERO, 10 * (1 - t), LIGHT, alpha)
	if axe:
		_shard(canvas, Vector2.ZERO, ray.rotated(-0.74), 39 * alpha, 2.7 * (1 - t), LIGHT, alpha)
	for i in 7:
		var axis := Vector2.from_angle(i * 2.43 + sin(i) + 1)
		_shard(canvas, axis * (6 + 19 * sqrt(t)), axis, 13 * (1 - t), 1.38, PALE, alpha)
	canvas.draw_set_transform(Vector2.ZERO)


static func axe_ground(canvas: CanvasItem, ground_pos: Vector2) -> void:
	_light(canvas, ground_pos, Vector2(48, 15), DEEP, 0.54)
	_light(canvas, ground_pos, Vector2(31, 10), SKY, 0.52)


# The sprite lifts to chest level. A short sideways separation on release
# keeps the three heads readable. It rotates with the aim, not the screen.
static func _flight(ray: Vector2, dist: float, index: int, side: float) -> Vector2:
	var spread := smoothstep(3, 43, dist) * (1.0 - smoothstep(60, 105, dist))
	var lift := lerpf(18, 24, smoothstep(0, 38, dist))
	return ray * dist - ray.orthogonal() * (side * index * 12 * spread) + Vector2.UP * lift


static func axe_front(canvas: CanvasItem, origin: Vector2, ray: Vector2, dist: float, index: int,
		heavy: bool, age: float, ended_age := -1.0, side := 1.0) -> void:
	if age < 0 or ended_age >= AXE_FADE:
		return
	if index == 0 and age < 0.167:
		_star(canvas, origin + Vector2.UP * 18, 12 * (1 - age / 0.167), CORE, 0.83)
	var tip := _flight(ray, dist, index, side)
	var pos := (origin + tip).round()
	if ended_age >= 0:
		var t := ended_age / AXE_FADE
		_light(canvas, pos, Vector2(47, 47), SKY, 1 - t)
		for j in 11:
			var axis := Vector2.from_angle(j * TAU / 11)
			var distance := 5 + (15 + sin(j * 8) * 9) * sqrt(t)
			_speck(canvas, pos + axis * distance, 3.6 * (1 - t), Color(ICE if j % 3 == 1 else BLUE, 1 - t))
		return
	var strength := smoothstep(0.0, 0.103, age)
	var size := (2.25 if heavy else 2.00) * (0.39 + 0.61 * strength)
	var rotation := side * (1.65 + age * TAU * 2.18 + 0.27 * index)
	canvas.draw_set_transform(pos)
	_light(canvas, Vector2.ZERO, Vector2(90, 90), DEEP, 0.65)
	_light(canvas, Vector2.ZERO, Vector2(63, 63), SKY, 0.75)
	for j in 9:
		var f := fposmod(7.0 * age + 0.618 * j, 1.0)
		var trailing := _flight(ray, maxf(0, dist - f * 52), index, side) - tip
		var offset := ray.orthogonal() * sin(2.4 * j + index) * (4 + f * 13)
		_shard(canvas, trailing + offset, ray, (1 - f) * 14, 1.27, PALE if j % 2 else SKY, (1 - f) * strength)
	var angle := rotation - PI * 0.5
	var radius := Vector2.ONE * (10.6 * size)
	_band(canvas, radius, angle - 1.68 * side, 1.97 * side, 3.4, BLUE, 0.9 * strength)
	_band(canvas, radius, angle - 1.15 * side, 1.61 * side, 1.7, ICE, strength)
	_band(canvas, radius * 1.14, angle - 0.91 * side, 0.8 * side, 1.0, PALE, 0.75 * strength)
	_band(canvas, radius * 0.92, angle + PI - 0.73 * side, 0.78 * side, 1.3, SKY, 0.84 * strength)
	if not _blade:
		_cache_blade()
	canvas.draw_set_transform(pos, rotation, Vector2(-side, 1) * size)
	canvas.draw_texture(_blade, -_pivot)
	canvas.draw_set_transform(Vector2.ZERO)
	_star(canvas, pos + Vector2.from_angle(angle + 0.38 * side) * 9.1 * size, 3.6, PALE, 0.9 * strength)


# Remap the actual BeardAxe pixels once. Every subsequent projectile is
# drawn as one texture, keeping the shape and palette of the selected preview.
static func _cache_blade() -> void:
	var source := BEARD.get_image()
	var bounds := source.get_used_rect()
	var image := source.get_region(bounds)
	_pivot = Vector2(bounds.get_center() - bounds.position)
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			if c.a <= 0.1:
				continue
			var tint := Color("#033688")
			if c.r > c.b + 0.05:
				tint = Color("#54cdfc") if c.r8 > 110 else Color("#0d6bee")
			elif c.r8 > 130:
				tint = Color("#b5f0ff")
			elif c.r8 > 95:
				tint = Color("#77dbff")
			elif c.r8 > 80:
				tint = Color("#3dbaff")
			elif c.r8 > 60:
				tint = Color("#128bff")
			elif c.r8 > 20:
				tint = Color("#0d69ee")
			image.set_pixel(x, y, tint)
	_blade = ImageTexture.create_from_image(image)


# The contact ring always lies flat on the map. Rotate only the wave itself.
static func wave_ground(canvas: CanvasItem, origin: Vector2, ray: Vector2, length: float, width: float,
		age: float, travel: float) -> void:
	if age < 0 or age > travel + WAVE_FADE:
		return
	if age < 0.255:
		canvas.draw_set_transform(origin.round())
		_slam(canvas, age)
		canvas.draw_set_transform(Vector2.ZERO)
	if length <= 0 or travel <= 0:
		return
	canvas.draw_set_transform(origin, ray.angle())
	var half_width := width * 0.5
	for i in 44:
		var u := i / 44.0
		var dt := age - travel * u
		if dt < 0:
			break
		if dt > WAVE_FADE:
			continue
		var fade := 1.0 - smoothstep(0, WAVE_FADE, dt)
		var pos := Vector2.RIGHT * (u * length)
		_light(canvas, pos, Vector2(58, half_width * 2.7), BLUE, 0.53 * fade)
		_light(canvas, pos, Vector2(46, half_width * 1.35), SKY, 0.58 * fade)
	var front := length * clampf(age / travel, 0, 1)
	var strength := _crest_strength(age, travel)
	if strength > 0.02:
		_wake(canvas, front, half_width, age, travel, strength)
		_crest(canvas, front, half_width, age, strength, false)
	canvas.draw_set_transform(Vector2.ZERO)


static func _slam(canvas: CanvasItem, age: float) -> void:
	var alpha := 1.0 - smoothstep(0.02, 0.255, age)
	var expansion := 1.0 - pow(1.0 - clampf(age / 0.25, 0, 1), 2.5)
	var size := Vector2(16 + 59 * expansion, 7 + 24 * expansion)
	_light(canvas, Vector2.ZERO, Vector2(170, 64), BLUE, 0.97 * alpha)
	_light(canvas, Vector2.ZERO, Vector2(103, 47), ICE, 0.96 * alpha)
	for i in 4:
		var corner := PI * 0.5 * i
		_band(canvas, size, corner, 1.54, 6 * alpha, DEEP, 0.81 * alpha)
		_band(canvas, size, corner, 1.47, 3.7 * alpha, SKY, alpha)
		_band(canvas, size, corner + 0.12, 1.28, 1.6 * alpha, CORE, alpha)
		_band(canvas, size * 0.78, corner, 1.15, 1.7 * alpha, PALE, alpha)
	for i in 15:
		var axis := Vector2.from_angle(i * 2.4) * Vector2(1, 0.43)
		_shard(canvas, axis * (9 + expansion * 77), axis, 28 * alpha, 1.4, ICE, 0.99 * alpha)


static func wave_front(canvas: CanvasItem, origin: Vector2, ray: Vector2, length: float, width: float,
		age: float, travel: float) -> void:
	if age < 0 or age > travel + WAVE_FADE:
		return
	if length > 0 and travel > 0:
		canvas.draw_set_transform(origin, ray.angle())
		var strength := _crest_strength(age, travel)
		if strength > 0.02:
			_crest(canvas, length * clampf(age / travel, 0, 1), width * 0.5, age, strength, true)
		_sparks(canvas, length, width * 0.5, age, travel)
		canvas.draw_set_transform(Vector2.ZERO)
	# D keeps the flash centred at ground contact, with no diagonal shards.
	if age < 0.231:
		var flash := 1.0 - smoothstep(0.026, 0.231, age)
		_light(canvas, origin, Vector2(123, 115), BLUE, 0.8 * flash)
		_light(canvas, origin, Vector2(85, 74), ICE, flash)
		_star(canvas, origin, 22 * flash, CORE, flash)


static func _crest_strength(age: float, travel: float) -> float:
	return (1.0 - smoothstep(travel, travel + 0.155, age)) * smoothstep(0, 0.039, age)


# The local X coordinate follows the same clipped front as the damage sweep.
static func _wake(canvas: CanvasItem, front: float, half_width: float, age: float, travel: float, strength: float) -> void:
	var line := PackedVector2Array()
	var colors := PackedColorArray()
	line.resize(13)
	colors.resize(13)
	for j in 11:
		var lane := j - 5.0
		var y := half_width * lane * 0.16
		var gap := 5 + 0.51 * lane * lane + 8 * sin(4.24 * j + age * 34)
		var extent := 95 + cos(j * 3.7) * 33 - 4 * absf(lane)
		var head := front - gap - maxf(0, age - travel) * (260 + 20 * j)
		var tail := maxf(0, head - extent)
		if head <= tail:
			continue
		var tint := CORE if j == 5 else (PALE if j % 3 == 0 else SKY)
		for n in 13:
			var u := n / 12.0
			var x := lerpf(tail, head, u)
			line[n] = Vector2(x, y * (0.77 + 0.23 * u) + 3 * sin(lane + 0.026 * x - 14 * age))
			colors[n] = Color(tint, u * strength)
		canvas.draw_polyline_colors(line, colors, 1.2 if j % 3 == 0 else 2.6)


static func _crest(canvas: CanvasItem, front: float, half_width: float, age: float, strength: float, upper: bool) -> void:
	var radius := half_width * (0.48 + 0.52 * smoothstep(0, 0.11, age))
	var center := Vector2.RIGHT * front
	if not upper:
		_light(canvas, center, Vector2(109, radius * 3.7), SKY, strength)
		_light(canvas, center, Vector2(72, radius * 2.9), ICE, 0.74 * strength)
	for i in 3:
		var lead := front - i * 12.0
		if lead <= 0:
			break
		var line := PackedVector2Array()
		var alpha := strength * (1 - 0.39 * i)
		var scale_factor := 1.0 - 0.17 * i
		for j in 33:
			var u := j / 16.0 - 1.0
			var x := lead - u * u * (32 + 8 * i)
			if x >= 0:
				line.append(Vector2(x, u * radius * scale_factor).round())
		if line.size() < 2:
			continue
		if upper:
			canvas.draw_polyline(line, Color(CORE, alpha if i == 0 else alpha * 0.48), 2.5 if i == 0 else 1.3)
		else:
			canvas.draw_polyline(line, Color(DEEP, 0.69 * alpha), 9.5 * scale_factor)
			canvas.draw_polyline(line, Color(SKY, 0.96 * alpha), 7.8 * scale_factor)
			canvas.draw_polyline(line, Color(ICE, alpha), 4.8 * scale_factor)
	if upper:
		_ribbons(canvas, front, radius, age, strength)
		_shard(canvas, center - Vector2(19, 0), Vector2.RIGHT, 68, 5.3, ICE, 0.8 * strength)
		_shard(canvas, center - Vector2(11, 0), Vector2.RIGHT, 52, 1.8, CORE, strength)


static func _ribbons(canvas: CanvasItem, front: float, radius: float, age: float, strength: float) -> void:
	for j in 4:
		var pulse := cos(35 * age + 1.4 * j) * 0.5 + 0.5
		var trail := 41 + j * 14 + pulse * 20
		var span := radius * (0.36 + j * 0.18)
		var lead := front - j * 6
		var bend := 0.22 * sin(29 * age + 0.8 * j)
		var tint := Color(ICE if j % 2 else PALE, (0.29 + pulse * 0.67) * strength)
		var prev := Vector2(lead, 0)
		for k in range(1, 13):
			var u := k / 12.0
			var point := Vector2(lead - u * trail, span * (sin(u * 1.48) + bend * sin(PI * u)))
			if point.x < 0:
				break
			var weight := 0.42 + sin(PI * (k - 1) / 12.0) * 1.62
			canvas.draw_line(prev, point, tint, weight)
			canvas.draw_line(prev * Vector2(1, -1), point * Vector2(1, -1), tint, weight)
			prev = point


static func _sparks(canvas: CanvasItem, length: float, half_width: float, age: float, travel: float) -> void:
	for i in 37:
		var u := fposmod(i * 0.618, 1.0)
		var t := (age - u * travel) / 0.29
		if t <= 0 or t >= 1:
			continue
		var alpha := (1 - t) * (1 - t)
		var pos := Vector2(minf(length, length * u + 36 * t), cos(i * 7.28) * half_width * (0.64 + 0.63 * t))
		_shard(canvas, pos, Vector2.RIGHT, 20 * alpha + 3, 1.28 * alpha, ICE if i % 2 == 0 else CORE, alpha)
		if i % 4 == 0:
			_star(canvas, pos, 3.8 * alpha, PALE, alpha)


static func _light(canvas: CanvasItem, pos: Vector2, size: Vector2, tint: Color, alpha: float) -> void:
	if alpha <= 0.001:
		return
	if not _halo:
		_halo = GradientTexture2D.new()
		_halo.width = 96
		_halo.height = 96
		_halo.fill = GradientTexture2D.FILL_RADIAL
		_halo.fill_from = Vector2(0.5, 0.5)
		_halo.fill_to = Vector2(1, 0.5)
		_halo.gradient = Gradient.new()
		_halo.gradient.offsets = PackedFloat32Array([0, 0.25, 0.5, 0.75, 1])
		_halo.gradient.colors = PackedColorArray([Color.WHITE, Color(Color.WHITE, 0.70),
			Color(Color.WHITE, 0.375), Color(Color.WHITE, 0.11), Color(Color.WHITE, 0)])
	canvas.draw_texture_rect(_halo, Rect2((pos - size * 0.5).round(), size), false, Color(tint, alpha))


static func _speck(canvas: CanvasItem, pos: Vector2, size: float, tint: Color) -> void:
	if size >= 0.42:
		canvas.draw_rect(Rect2((pos - Vector2.ONE * size * 0.5).round(), Vector2.ONE * maxf(1, roundf(size))), tint)


static func _star(canvas: CanvasItem, pos: Vector2, size: float, tint: Color, alpha: float) -> void:
	if size < 0.6 or alpha < 0.01:
		return
	var p := pos.round()
	var r := roundi(size)
	_light(canvas, p, Vector2.ONE * size * 3.8, tint, alpha * 0.78)
	canvas.draw_line(p - Vector2(0, r), p + Vector2(0, r + 1), Color(tint, alpha))
	canvas.draw_line(p - Vector2(r * 0.71, 0), p + Vector2(r * 0.71 + 1, 0), Color(tint, alpha))
	_speck(canvas, p, 3 if size > 3 else 1, Color(LIGHT, alpha))


static func _shard(canvas: CanvasItem, pos: Vector2, axis: Vector2, length: float, width: float, tint: Color, alpha: float) -> void:
	if alpha <= 0.025 or length < 0.8 or width < 0.38:
		return
	var tip := axis * length
	var edge := axis.orthogonal() * width
	canvas.draw_colored_polygon(PackedVector2Array([pos + tip * 0.4, pos + edge, pos - tip * 0.72, pos - edge]), Color(tint, alpha))


static func _band(canvas: CanvasItem, radius: Vector2, start: float, span: float, width: float, tint: Color, alpha: float) -> void:
	if alpha < 0.02 or width < 0.18:
		return
	var points := PackedVector2Array()
	points.resize(40)
	for i in 40:
		points[i] = (Vector2.from_angle(start + (i / 39.0) * span) * radius).round()
	canvas.draw_polyline(points, Color(tint, alpha), width)
