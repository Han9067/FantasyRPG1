extends RefCounted

const FX := preload("res://scripts/field_holy_attack_fx.gd")

const IMPACT := 0.40
const DURATION := 1.03
const CONTACT := 61.0
const SPAN := TAU / 3.0
const STEPS := 156
const SHADOW := Color("#ccd2d9")
const SILK := Color("#f5fafb")
const SUN := Color("#ffc979")

static var _hammer: ImageTexture
static var _indices := PackedInt32Array()
static var _directions := PackedVector2Array()
static var _creases := PackedVector3Array()


# The shaft rotates in screen space. Only the ground wave rotates with the aim.
static func draw_ground(view: Node2D, origin: Vector2, ray: Vector2, age: float) -> void:
	if age < 0 or age > IMPACT + 0.428 or ray.is_zero_approx():
		return
	FX._prepare()
	var aim := ray.normalized()
	var target := origin + aim * CONTACT
	var elapsed := age - IMPACT
	if elapsed < 0:
		FX._glow(view, target, Vector2(36, 10), Color(FX.CREAM, 0.42 * smoothstep(0.23, IMPACT, age)))
	else:
		var shine := 1.0 - smoothstep(0.03, 0.258, elapsed)
		FX._glow(view, target, Vector2(91, 82), Color(FX.HONEY, shine * 0.89))
		FX._glow(view, target, Vector2(49, 41), Color(FX.CREAM, shine))
		if elapsed > 0.006:
			view.draw_set_transform(origin, aim.angle())
			_wave(view, elapsed)
			view.draw_set_transform(Vector2.ZERO)
	# Occlude the handle behind the caster when aiming up the screen.
	if aim.y < -0.60 and age < 0.595:
		_swing(view, origin, aim, age)


static func draw_front(view: Node2D, origin: Vector2, ray: Vector2, age: float) -> void:
	if age < 0 or age >= DURATION or ray.is_zero_approx():
		return
	FX._prepare()
	var aim := ray.normalized()
	if aim.y >= -0.60 and age < 0.595:
		_swing(view, origin, aim, age)
	if age >= IMPACT:
		_burst(view, origin, aim, age - IMPACT)


# White double-faced hammer from the preview, generated once at native scale.
static func _texture() -> ImageTexture:
	if _hammer:
		return _hammer
	var image := Image.create_empty(39, 63, false, Image.FORMAT_RGBA8)
	var head := [".WWW.....WWW.", "WFHHWSSSWHHFW", "WFHHWFFFWHHFW", "WFHHWHHHWHHFW",
		"WFHHWLLLWHHFW", "WLLLWSSSWLLLW", "WSSSWBBBWSSSW", ".WWW.....WWW."]
	var palette := {"W": Color("#f8da94"), "S": Color("#c9c9db"), "F": Color.WHITE,
		"H": Color("#fffdf6"), "L": Color("#eeeef5"), "B": Color("#ac9e96")}
	for y in head.size():
		for x in 13:
			var key: String = head[y][x]
			if key != ".":
				image.fill_rect(Rect2i(x * 3, y * 3, 3, 3), palette[key])
	for side: int in [0, 27]:
		image.fill_rect(Rect2i(side + 1, 3, 10, 17), Color("#fff6e0"))
		image.fill_rect(Rect2i(side + 2, 3, 8, 12), Color.WHITE)
		image.fill_rect(Rect2i(side + 2, 14, 8, 4), Color("#eceaf1"))
		image.fill_rect(Rect2i(side + 2, 18, 8, 2), Color("#c2bdcb"))
		image.fill_rect(Rect2i(side + 3, 2, 6, 2), Color.WHITE)
		image.fill_rect(Rect2i(side + 3, 20, 6, 2), Color("#e3dddc"))
		image.fill_rect(Rect2i(side + 8, 4, 1, 13), Color("#ffebbf"))
		image.fill_rect(Rect2i(side + 1, 6, 1, 11), Color.WHITE)
	image.fill_rect(Rect2i(12, 4, 15, 2), Color.WHITE)
	image.fill_rect(Rect2i(12, 7, 15, 5), Color("#ebeef7"))
	image.fill_rect(Rect2i(12, 12, 15, 3), Color("#d6d8e9"))
	image.fill_rect(Rect2i(12, 14, 15, 2), Color("#c6c9dc"))
	image.fill_rect(Rect2i(12, 17, 15, 1), Color("#fff3ce"))
	image.fill_rect(Rect2i(15, 19, 9, 40), Color("#d2a163"))
	image.fill_rect(Rect2i(16, 19, 7, 38), Color("#e6d2ad"))
	image.fill_rect(Rect2i(17, 19, 4, 38), Color("#fffcf0"))
	image.fill_rect(Rect2i(17, 20, 1, 37), Color.WHITE)
	image.fill_rect(Rect2i(15, 23, 9, 2), Color("#f1c574"))
	image.fill_rect(Rect2i(15, 52, 9, 2), Color("#f1c574"))
	_hammer = ImageTexture.create_from_image(image)
	return _hammer


# Hold at the apex, accelerate through the last 136 ms, then recoil after contact.
static func _pose(origin: Vector2, aim: Vector2, age: float) -> Transform2D:
	var side := -1.0 if aim.x < -0.00001 else 1.0
	var lift := smoothstep(0.01, 0.208, age)
	var swing := clampf((age - 0.264) / 0.136, 0, 1)
	var drive := swing * swing * (0.36 + 0.64 * swing)
	var angle := lerpf(lerpf(-1.53, -2.214, lift), 0, drive)
	var recoil := clampf((age - 0.444) / 0.175, 0, 1)
	angle -= 0.215 * sin(PI * recoil) * pow(1 - recoil, 0.75)
	var size := 0.83 + 0.17 * smoothstep(0.005, 0.11, age)
	var start := Vector2(40 * side, -6)
	var apex := Vector2(35 * side, -42 + minf(aim.y, 0) * 41)
	var grip := aim * CONTACT - Vector2(39 * side, 19.5)
	var pivot := start.lerp(apex, lift).lerp(grip, drive)
	var axis := Vector2(cos(angle) * side, sin(angle)) * size
	return Transform2D(Vector2(-axis.y, axis.x) * side, -axis, origin + pivot)


static func _trail(view: Node2D, origin: Vector2, aim: Vector2, age: float) -> void:
	var alpha := FX._fade(age - 0.295, 0.065, 0.105, 0.158)
	if alpha < 0.005:
		return
	var edge := Vector2.ZERO
	var inner := Vector2.ZERO
	var bright := Color(FX.PEARL, 0)
	var transparent := Color(FX.HONEY, 0)
	for i in 25:
		var f := i / 24.0
		var pose := _pose(origin, aim, minf(age, IMPACT) - 0.053 * (1 - f))
		var tip := pose * Vector2(0, -50)
		var base := pose * Vector2(0, -48 + 31 * f)
		var color := Color(FX.PEARL, f * alpha * 0.87)
		if i > 0 and edge.distance_squared_to(tip) > 0.000009:
			view.draw_primitive(PackedVector2Array([edge, tip, base, inner]),
				PackedColorArray([bright, color, transparent, transparent]), PackedVector2Array())
			view.draw_line(edge, tip, Color(Color.WHITE, f * alpha), 1.8)
		edge = tip
		inner = base
		bright = color
		if i % 3 == 0:
			FX._glow(view, pose * Vector2(0, -39), Vector2(20, 20), Color(FX.CREAM, alpha * 0.26 * f))


static func _swing(view: Node2D, origin: Vector2, aim: Vector2, age: float) -> void:
	var alpha := FX._fade(age, 0.075, 0.49, 0.595)
	var pose := _pose(origin, aim, age)
	var head := pose * Vector2(0, -39)
	_trail(view, origin, aim, age)
	FX._glow(view, head, Vector2(42, 42), Color("#efac48", 0.58 * alpha))
	FX._glow(view, head, Vector2(27, 27), Color("#fff2c1", 0.6 * alpha))
	pose.origin = pose.origin.round()
	view.draw_set_transform_matrix(pose)
	view.draw_texture(_texture(), Vector2(-19.5, -51), Color(Color.WHITE, alpha))
	view.draw_set_transform(Vector2.ZERO)
	if age < 0.18:
		for i in 12:
			var t := clampf((age - 0.019 * FX._noise(i)) / 0.161, 0, 1)
			var p := head + Vector2.from_angle(i * 2.4) * (1 - t) * (21 + FX._noise(i + 78) * 22)
			FX._pin(view, p, 1 + FX._noise(i) * 2, FX.CREAM, 0.76 * sin(t * PI))
	var charge := FX._fade(age - 0.13, 0.076, 0.15, 0.216)
	FX._spark(view, head + Vector2(14 if aim.x < -0.00001 else -14, -8), 6.8 * charge, charge)


# Thin shards can collapse to subpixel triangles. Draw directly without triangulation.
static func _shard(view: Node2D, point: Vector2, dir: Vector2, length: float, width: float, color: Color) -> void:
	var end := point + dir * length
	var h := dir.orthogonal() * width
	var clear := Color(color, 0)
	var colors := PackedColorArray([color, clear, clear])
	view.draw_primitive(PackedVector2Array([point, point + h, end]), colors, PackedVector2Array())
	view.draw_primitive(PackedVector2Array([point, point - h, end]), colors, PackedVector2Array())


static func _burst(view: Node2D, origin: Vector2, aim: Vector2, elapsed: float) -> void:
	var target := origin + aim * CONTACT
	var flash := 1.0 - smoothstep(0.015, 0.129, elapsed)
	FX._light(view, target, 23, FX.CREAM, flash)
	FX._flare(view, target, 75, FX.CREAM, flash, 4)
	for i in 58:
		var t := (elapsed - 0.061 * FX._noise(i)) / (0.26 + 0.3 * FX._noise(i + 17))
		if t <= 0 or t >= 1:
			continue
		var alpha := sin(pow(t, 0.63) * PI)
		var dir := aim.rotated((FX._noise(i) - 0.5) * SPAN)
		var dest := origin + dir * (120 + 119 * FX._noise(i + 71))
		var at := target.lerp(dest, 1 - pow(1 - t, 3.47)) + Vector2.UP * 4 * t * (1 - t) * (7 + FX._noise(i + 4) * 24)
		if i % 3 == 0 and alpha > 0.155:
			var heading := target.direction_to(dest).rotated(0.14 * sin(i))
			var color := Color(Color.WHITE, alpha)
			_shard(view, at, -heading, (13 + FX._noise(i + 34) * 24) * alpha, 2.4 * alpha, color)
			_shard(view, at, heading, 4 * alpha, 2.4 * alpha, color)
		FX._pin(view, at, 1 + FX._noise(i + 2) * 2.4, FX.CREAM, alpha)


# Cache the tear pattern and triangle connectivity, then submit the full fan in one batch.
static func _prepare_wave() -> void:
	if not _indices.is_empty():
		return
	for i in STEPS + 1:
		var u := i / float(STEPS)
		var a := u * TAU
		var wobble := 0.55 * sin(13 * a + 2) + 0.22 * sin(21 * a - 1) + 0.16 * sin(39 * a + 0.6) + 0.07 * sin(57 * a)
		var crease := absf(sin(4.5 * a + 0.89 + 0.38 * sin(a * 7) + wobble * 0.20))
		var slit := pow(1 - crease, 1.57)
		var section := clampf(0.19 + 0.81 * smoothstep(0.015, 0.54, crease) + 0.16 * wobble, 0, 1)
		_directions.append(Vector2.from_angle((u - 0.5) * SPAN))
		_creases.append(Vector3(wobble, slit, section))
		if i < STEPS:
			for j in 7:
				var n := i * 8 + j
				_indices.append_array(PackedInt32Array([n, n + 1, n + 9, n, n + 9, n + 8]))


static func _wave(view: Node2D, t: float) -> void:
	_prepare_wave()
	var spread := 1.0 - pow(1 - clampf((t - 0.006) / 0.223, 0, 1), 4.5)
	var center := Vector2.RIGHT * CONTACT * (1 - spread)
	var reach := (192 - 38 * pow(1 - clampf((t - 0.02) / 0.28, 0, 1), 1.68)) * spread
	var join := smoothstep(0.021, 0.117, t)
	var life := FX._fade(t, 0.035, 0.158, 0.42)
	var fill := FX._fade(t, 0.035, 0.13, 0.344)
	var early := 1.0 - smoothstep(0.072, 0.163, t)
	var breakup := smoothstep(0.153, 0.33, t)
	var thin := (1.0 - smoothstep(0.175, 0.392, t)) * spread
	var ridge := Color.WHITE.lerp(Color("#ffe2ac"), 0.14 * (1 - early))
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	points.resize((STEPS + 1) * 8)
	colors.resize(points.size())
	for i in STEPS + 1:
		var dir := _directions[i]
		var wobble := _creases[i].x
		var slit := _creases[i].y
		var section := _creases[i].z
		var a := i * TAU / STEPS
		var crest_noise := 0.5 + 0.26 * sin(9 * a + 33 * t) + 0.19 * sin(19 * a - 31 * t) + 0.11 * sin(37 * a + 21 * t)
		var burst := lerpf(section, 1, join)
		var alpha := burst * (1 - smoothstep(0.216 + 0.095 * crest_noise, 0.383 + 0.05 * wobble, t))
		var radius := reach + spread * (3.7 * wobble + 4.9 * (crest_noise - 0.5) - slit * 20 * (1 - join))
		var rim := (16 + 15 * crest_noise + 3.5 * early) * thin
		var core := (62 + 18 * crest_noise + 15 * absf(wobble) + 14 * early) * spread
		var split := core * lerpf(0.52, 0.98, clampf(section + join * 0.6, 0, 1))
		var hole := clampf(slit * 0.69 + maxf(0, 1 - crest_noise) * 0.30, 0, 1)
		var warm := Color("#fff0cd").lerp(Color.WHITE, 0.58 + 0.42 * crest_noise)
		var body := SHADOW.lerp(SILK, clampf(0.20 + early + 0.45 * crest_noise, 0, 1))
		var thick := alpha * fill * burst
		var crest := alpha * life * lerpf(1, smoothstep(0.32, 0.62, crest_noise + wobble * 0.18), breakup)
		var n := i * 8
		var lip := center + dir * radius
		points[n] = lip - dir * split * 1.18
		points[n + 1] = lip - dir * split * 0.81
		points[n + 2] = lip - dir * split * 0.65
		points[n + 3] = lip - dir * rim * 1.38
		points[n + 4] = lip - dir * rim * 0.74
		points[n + 5] = lip - dir * rim * 0.24
		points[n + 6] = lip
		points[n + 7] = lip + dir * 7.9 * spread
		colors[n] = Color(warm, 0)
		colors[n + 1] = Color(warm, thick * 0.75 * (1 - hole))
		colors[n + 2] = Color(body, thick * (0.96 - 0.30 * hole))
		colors[n + 3] = Color(body, thick * (1 - hole * 0.75))
		colors[n + 4] = Color(warm, crest)
		colors[n + 5] = Color(ridge, crest)
		colors[n + 6] = Color(FX.CREAM, crest * 0.94)
		colors[n + 7] = Color(FX.CREAM, 0)
		if i % 5 == 0:
			FX._glow(view, lip - dir * 6 * spread, Vector2.ONE * 24 * spread, Color(FX.PEARL, crest * 0.44))
			FX._glow(view, lip - dir * 3 * spread, Vector2.ONE * 15 * spread, Color(SUN, crest * 0.16))
	RenderingServer.canvas_item_add_triangle_array(view.get_canvas_item(), _indices, points, colors, PackedVector2Array())
	_fragments(view, center, t, reach, spread, life)


static func _fragments(view: Node2D, center: Vector2, t: float, reach: float, spread: float, life: float) -> void:
	for i in 16:
		var alpha := FX._fade(t - 0.038 * FX._noise(i + 59), 0.042, 0.145, 0.269 + 0.045 * FX._noise(i)) * spread
		if alpha <= 0.005:
			continue
		var dir := Vector2.from_angle((2 * FX._noise(i + 77) - 1) * 1.02)
		var p := center + dir * (reach - spread * (4 + 19 * FX._noise(i + 91)))
		var side := dir.orthogonal() * (6 + 12 * FX._noise(i)) * spread
		var tail := p - dir * spread * (28 + 39 * FX._noise(i + 21)) + side * (FX._noise(i + 15) - 0.5) * 2.4
		view.draw_primitive(PackedVector2Array([p + side, tail, p - side]),
			PackedColorArray([Color(Color.WHITE, 0.98 * alpha), Color(Color.WHITE, 0.02), Color(FX.CREAM, 0.89 * alpha)]),
			PackedVector2Array())
	for i in 17:
		var u := clampf((t - 0.095 - FX._noise(i + 24) * 0.084) / 0.26, 0, 1)
		var f := sin(u * PI) * life
		if f > 0.125:
			var dir := Vector2.from_angle((i / 16.0 - 0.5) * SPAN)
			var pt := center + dir * (reach + u * 24 * FX._noise(i + 71))
			var along := dir.orthogonal().rotated(0.37 * (FX._noise(i + 3) - 0.5))
			_shard(view, pt, along, (11 + 28 * FX._noise(i)) * f, 3 * f, Color(Color.WHITE, 0.94 * f))
			_shard(view, pt, -along, (4 + 14 * FX._noise(i)) * f, 3 * f, Color(FX.PEARL, 0.96 * f))
