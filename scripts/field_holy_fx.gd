extends RefCounted

const FONT: Font = preload("res://assets/fonts/game_font.tres")
const ORANGE := Color("#ed590f")
const AMBER := Color("#fe901c")
const GOLD := Color("#ffc047")
const PALE := Color("#fff192")
const IVORY := Color("#fffce1")
const MINT := Color("#9affb2")
const BLESSING_FLASH_SECONDS := 1.125

static var _halo: GradientTexture2D
static var _beam: GradientTexture2D
static var _diamonds: Array[ImageTexture] = []


static func _prepare() -> void:
	if _halo:
		return
	_halo = GradientTexture2D.new()
	_halo.width = 128
	_halo.height = 128
	_halo.fill = GradientTexture2D.FILL_RADIAL
	_halo.fill_from = Vector2(0.5, 0.5)
	_halo.fill_to = Vector2(1.0, 0.5)
	_halo.gradient = Gradient.new()
	_halo.gradient.offsets = PackedFloat32Array([0, 0.26, 0.62, 1])
	_halo.gradient.colors = PackedColorArray([Color.WHITE, Color(Color.WHITE, 0.67),
		Color(Color.WHITE, 0.16), Color(Color.WHITE, 0.0)])
	_beam = GradientTexture2D.new()
	_beam.width = 8
	_beam.height = 128
	_beam.fill_from = Vector2.DOWN
	_beam.fill_to = Vector2.ZERO
	_beam.gradient = Gradient.new()
	_beam.gradient.offsets = PackedFloat32Array([0, 0.17, 0.53, 1])
	_beam.gradient.colors = PackedColorArray([Color.WHITE, Color(Color.WHITE, 0.8),
		Color(Color.WHITE, 0.38), Color(Color.WHITE, 0.0)])
	# One cached sprite per pixel radius, including the small glints on the rim.
	for radius in range(1, 5):
		var size := 2 * radius + 1
		var image := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
		for y in size:
			var gap := absi(radius - y)
			image.fill_rect(Rect2i(gap, y, size - 2 * gap, 1), Color.WHITE)
		_diamonds.append(ImageTexture.create_from_image(image))


static func _fade(age: float, rise: float, hold: float, end: float) -> float:
	return smoothstep(0.0, rise, age) * (1.0 - smoothstep(hold, end, age))


static func _glow(canvas: Node2D, at: Vector2, radii: Vector2, color: Color) -> void:
	if color.a > 0.005:
		canvas.draw_texture_rect(_halo, Rect2((at - radii).round(), (2 * radii).round()), false, color)


static func _bar(canvas: Node2D, at: Vector2, w: float, h: float, color: Color) -> void:
	canvas.draw_rect(Rect2((at - Vector2(w, h) * 0.5).round(), Vector2(w, h).round()), color)


static func _diamond(canvas: Node2D, at: Vector2, radius: int, color: Color) -> void:
	canvas.draw_texture(_diamonds[radius - 1], at.round() - Vector2.ONE * radius, color)


static func _spark(canvas: Node2D, at: Vector2, size: float, alpha: float) -> void:
	if size < 0.8 or alpha < 0.01:
		return
	_glow(canvas, at, Vector2.ONE * size * 2.7, Color(AMBER, alpha * 0.72))
	_bar(canvas, at, 1, 2.65 * size, Color(PALE, alpha))
	_bar(canvas, at, 1.9 * size, 1, Color(PALE, alpha))
	_diamond(canvas, at, clampi(roundi(size * 0.41), 1, 4), Color(PALE, alpha))
	_bar(canvas, at, 1, size * 1.4, Color(IVORY, alpha))
	_bar(canvas, at, size, 1, Color(IVORY, alpha))
	_diamond(canvas, at, clampi(roundi(size * 0.21), 1, 4), Color(IVORY, alpha))


static func _cross(canvas: Node2D, at: Vector2, alpha: float, large := false) -> void:
	_glow(canvas, at, Vector2.ONE * (29 if large else 14), Color(AMBER, alpha * 0.83))
	for i in 3:
		var color := Color([ORANGE, GOLD, IVORY][i], alpha)
		var width := (8 if large else 6) - i * 2
		var height := (21 if large else 12) - i * 2
		_bar(canvas, at, width, height, color)
		_bar(canvas, at, height, width, color)


static func _arc(canvas: Node2D, at: Vector2, radii: Vector2, color: Color, width: float,
		start := 0.0, span := TAU) -> void:
	if color.a < 0.01 or minf(radii.x, radii.y) < 0.8:
		return
	var steps := clampi(ceili(radii.x * span * 0.58), 10, 186)
	if radii.x == radii.y:
		canvas.draw_arc(at, radii.x, start, start + span, steps + 1, color, width)
		return
	var points := PackedVector2Array()
	for i in steps + 1:
		var p := (at + radii * Vector2.from_angle(start + span * i / steps)).round()
		if i == 0 or p != points[-1]:
			points.append(p)
	if points.size() > 1:
		canvas.draw_polyline(points, color, width)


# Unlike the stationary spring, regeneration follows its recipient without a ground ring.
static func draw_aim(canvas: Node2D, skill: String, at: Vector2, age: float, radius := 160.0) -> void:
	_prepare()
	if skill in ["divine_ward", "divine_blessing"]:
		for side in [-1, 1]:
			for edge in [-1, 1]:
				var point := at + Vector2((31 + 4 * sin(age * 6)) * side, -29 + edge * 15)
				_bar(canvas, point, 5, 1, IVORY)
				_bar(canvas, point + Vector2(side * 2, -edge * 2), 1, 5, GOLD)
		return
	if skill == "hemostasis":
		_bleeding(canvas, at, age, 1.0)
		return
	if skill == "regeneration":
		_glow(canvas, at + Vector2.UP * 26, Vector2(37, 40), Color(GOLD, 0.42 + 0.09 * sin(age * 5)))
		return
	var radii := Vector2(45, 21) if skill == "holy_heal" else Vector2.ONE * radius
	_glow(canvas, at, radii * 1.25, Color(GOLD, 0.34))
	_arc(canvas, at, radii, Color(AMBER, 0.8), 3.2)
	_arc(canvas, at, radii, Color(IVORY, 0.95), 1.1)
	for i in 4:
		var angle := i * PI * 0.5 + age * 0.65
		var p := at + Vector2.from_angle(angle) * radii * (1.15 - 0.08 * smoothstep(0, 0.65, age))
		_diamond(canvas, p, 4, AMBER)
		_diamond(canvas, p, 2, IVORY)
		_arc(canvas, at, radii * 0.89, Color(GOLD, 0.85), 1.5, angle - 0.29, 0.58)


# A single chest flash. The broad halo sits behind the recipient and the core
# fades independently of the longer buff, without leaving a mark on the floor.
static func draw_blessing(view: Node2D, at: Vector2, age: float, behind := false) -> void:
	if age <= 0.0 or age >= BLESSING_FLASH_SECONDS:
		return
	_prepare()
	var alpha := _fade(age, 0.25, 0.33, BLESSING_FLASH_SECONDS)
	var chest := at + Vector2.UP * 10
	if behind:
		_glow(view, chest, Vector2(33, 23), Color(AMBER, alpha * 0.47))
		_glow(view, chest, Vector2(23, 16), Color(GOLD, alpha * 0.59))
		return
	_glow(view, chest, Vector2(27, 18), Color(AMBER, alpha * 0.55))
	_glow(view, chest, Vector2(18, 12), Color(GOLD, alpha * 0.83))
	_glow(view, chest, Vector2(12, 9), Color(PALE, alpha * 0.92))
	_glow(view, chest, Vector2(8, 7), Color(IVORY, alpha * 0.97))
	_glow(view, chest, Vector2(5, 4), Color(Color.WHITE, alpha * 0.88))


static func draw_ground(canvas: Node2D, skill: String, at: Vector2, age: float, radius := 160.0) -> void:
	if skill == "divine_blessing":
		draw_blessing(canvas, at, age, true)
		return
	_prepare()
	if skill == "hemostasis":
		var alpha := _fade(age, 0.046, 0.22, 0.50)
		_glow(canvas, at + Vector2.UP * 26, Vector2(37, 40), Color(GOLD, alpha * 0.48))
		return
	if skill == "regeneration":
		var pulse := _fade(fmod(age, 1.0), 0.063, 0.12, 0.70)
		var alpha := _fade(age, 0.15, 8.0, 8.44) * (0.29 + 0.71 * pulse)
		_glow(canvas, at + Vector2.UP * 26, Vector2(37, 40), Color(GOLD, alpha * 0.48))
		return
	var wave := _fade(age, 0.085, 0.15, 0.64)
	if wave > 0.01:
		var radii := Vector2(78, 32) if skill == "holy_heal" else Vector2.ONE * radius
		radii *= 1.0 - pow(1.0 - age / 0.65, 3)
		_arc(canvas, at, radii, Color(PALE, 0.8 * wave), 1.6)
		_arc(canvas, at, radii * 0.89, Color(AMBER, wave), 1)
	if skill == "holy_heal":
		_heal(canvas, at, age, false)
	elif skill == "healing_spring":
		_spring(canvas, at, age, radius)
	elif skill == "mass_heal":
		_mass_heal(canvas, at, age, radius, wave)


static func _sigil(canvas: Node2D, at: Vector2, radii: Vector2, age: float, alpha: float, area := false) -> void:
	_glow(canvas, at, radii * 1.65, Color(ORANGE, alpha * 0.85))
	_glow(canvas, at, radii * 1.1, Color(GOLD, alpha * 0.78))
	_arc(canvas, at, radii, Color(AMBER, alpha), 3.8)
	_arc(canvas, at, radii, Color(IVORY, alpha), 1.45)
	_arc(canvas, at, radii * 0.86, Color(PALE, 0.87 * alpha), 1)
	var count := 12 if area else 8
	for i in count:
		var angle := i * TAU / count + age * 0.36
		var p := at + radii * Vector2.from_angle(angle)
		_diamond(canvas, p, 4, Color(ORANGE, alpha))
		_diamond(canvas, p, 3, Color(GOLD, alpha))
		_diamond(canvas, p, 2, Color(IVORY, alpha))
		if i % 2 == 0:
			_spark(canvas, p, 5.1, alpha)
		_arc(canvas, at, radii * 0.935, Color(GOLD, alpha), 1.3, angle + 0.07, 0.37 if area else 0.64)
	if area:
		_arc(canvas, at, radii * 0.70, Color(IVORY, alpha * 0.66), 1.5)
		_arc(canvas, at, radii * 0.73, Color(AMBER, alpha * 0.87), 1)


static func _heal(canvas: Node2D, at: Vector2, age: float, small: bool) -> void:
	var alpha := _fade(age, 0.11, 0.61, 1.45)
	if alpha < 0.01:
		return
	var radii := Vector2(40, 14.4) * smoothstep(0, 0.15, age) if small else Vector2(65, 23.4) * smoothstep(0, 0.20, age)
	_sigil(canvas, at, radii, age, alpha)
	var beam := Vector2(52, 145) if small else Vector2(75, 156)
	var core := Vector2(30, 145) if small else Vector2(43, 156)
	_glow(canvas, at + Vector2.UP * 33, Vector2(beam.x, floorf(beam.y * 0.65)), Color(AMBER, alpha * 0.83))
	canvas.draw_texture_rect(_beam, Rect2(at - Vector2(floorf(beam.x / 2), beam.y), beam), false, Color(AMBER, 0.34 * alpha))
	canvas.draw_texture_rect(_beam, Rect2(at - Vector2(floorf(core.x / 2), core.y), core), false, Color(IVORY, 0.5 * alpha))
	for i in 9:
		var height := roundf(beam.y * (0.54 + 0.44 * absf(cos(i * 3.64 + age * 2.4))))
		var w := 2 if i % 2 else 4
		var pos := (at + Vector2((i - 4) * (6.968 if small else 10.05) - w * 0.5, -height)).round()
		canvas.draw_texture_rect(_beam, Rect2(pos, Vector2(w, height)), false, Color(PALE if i % 2 else GOLD, 0.76 * alpha))


# The area stays on the cast point. Only the smaller columns follow their individual recipients.
static func _mass_heal(canvas: Node2D, at: Vector2, age: float, radius: float, wave: float) -> void:
	var alpha := _fade(age, 0.14, 0.69, 1.68)
	if alpha < 0.01:
		return
	_sigil(canvas, at, Vector2.ONE * radius * smoothstep(0, 0.26, age), age, alpha, true)
	var base := _fade(age, 0.11, 0.61, 1.45)
	var glint := _fade(age, 0.09, 0.68, 1.37)
	for i in 12:
		var angle := i * PI / 6
		var p := at + Vector2.from_angle(angle + age * 0.18) * (radius - 11)
		canvas.draw_texture_rect(_beam, Rect2(p.round() - Vector2(2, 48), Vector2(4, 48)), false, Color(GOLD, base * 0.53))
		_spark(canvas, at + Vector2.from_angle(angle) * radius, 6.7 * glint, glint)
	_glow(canvas, at, Vector2.ONE * 116, Color(IVORY, wave * 0.32))


static func draw_mass_target(canvas: Node2D, at: Vector2, age: float) -> void:
	_prepare()
	_heal(canvas, at, age, true)


static func _spring(canvas: Node2D, at: Vector2, age: float, radius: float) -> void:
	var alpha := _fade(age, 0.15, 10.0, 10.62)
	var r := radius * smoothstep(0.0, 0.33, age)
	if alpha < 0.01 or r < 1:
		return
	canvas.draw_circle(at, r, Color(AMBER, alpha * 0.10))
	_glow(canvas, at, Vector2.ONE * r * 1.29, Color(AMBER, alpha * 0.43))
	_arc(canvas, at, Vector2.ONE * r, Color(ORANGE, 0.77 * alpha), 4)
	_arc(canvas, at, Vector2.ONE * r, Color(PALE, alpha), 1.6)
	_arc(canvas, at, Vector2.ONE * (r - 5), Color(GOLD, 0.88 * alpha), 1)
	for i in 16:
		var angle := i * PI / 8 - 0.08 * age
		var p := at + Vector2.from_angle(angle) * r
		_diamond(canvas, p, 3, Color(AMBER, alpha))
		_diamond(canvas, p, 2, Color(IVORY, alpha))
		if i % 4 == 0:
			_spark(canvas, p, 6, alpha)
		_arc(canvas, at, Vector2.ONE * (r - 11), Color(PALE, alpha * 0.65), 1, angle + 0.06, 0.28)
	for i in 3:
		var u := (i + fmod(age, 1.0)) / 3.0
		var pulse := alpha * (1.0 - u) * smoothstep(0.055, 0.15, u)
		_arc(canvas, at, Vector2.ONE * r * u, Color(GOLD, pulse * 0.8), 2)
		_arc(canvas, at, Vector2.ONE * r * u * 0.95, Color(PALE, pulse * 0.7), 1)
	for i in 51:
		var u := fposmod(i * 1.853 + age * 0.47, 1.0)
		var distance := r * (0.23 + 0.67 * fposmod(i * 0.3102, 1.0))
		var p := at + Vector2.from_angle(i * 2.4 + u * 0.1) * distance + Vector2.UP * u * 16
		var opacity := alpha * sin(u * PI)
		if i % 4 == 0:
			_spark(canvas, p, 3.5, opacity)
		else:
			_bar(canvas, p, 2, 3, Color(PALE, opacity))


static func draw_cast(canvas: Node2D, caster_point: Vector2, age: float, short_cast := false) -> void:
	if age < 0 or age >= 0.54:
		return
	_prepare()
	var alpha := _fade(age, 0.085, 0.20, 0.50) if short_cast else _fade(age, 0.085, 0.23, 0.53)
	_glow(canvas, caster_point, Vector2.ONE * 26, Color(AMBER, alpha * 0.78))
	_spark(canvas, caster_point, 10.5 * alpha, alpha)
	for i in 6:
		var direction := Vector2.from_angle(i * PI / 3 + age * 3)
		_spark(canvas, caster_point + direction * (9.0 + 21.0 * age), 3.1 * alpha, alpha)


static func _bleeding(canvas: Node2D, at: Vector2, age: float, alpha: float) -> void:
	var p := at + Vector2.UP * (75.0 + sin(age * 6.0) * 2.0)
	var red := Color(Color("#ff4860"), alpha)
	var dark := Color(Color("#751936"), alpha)
	_glow(canvas, p, Vector2.ONE * 18, Color(red, alpha * 0.5))
	for y in 19:
		var half := floori(y * 0.5) + 1 if y <= 11 else roundi(sqrt(49.0 - pow(y - 11, 2)))
		_bar(canvas, p + Vector2.DOWN * (y - 10), 3 + 2 * half, 3, dark)
	for y in 18:
		var half := floori(y * 0.5) + 1 if y <= 11 else roundi(sqrt(49.0 - pow(y - 11, 2)))
		_bar(canvas, p + Vector2.DOWN * (y - 10), 1 + 2 * half, 1, red if y < 13 else Color(Color("#db173e"), alpha))
	_bar(canvas, p + Vector2(-3, 1), 2, 4, Color(IVORY, alpha))
	_bar(canvas, p + Vector2(-2, -2), 2, 2, Color(IVORY, alpha))
	for i in 5:
		var u := fposmod(age * 1.45 + i * 0.227, 1.0)
		var drop := at + Vector2(20 * cos(5 * i), -40 + 40 * u)
		_bar(canvas, drop, 3, 5, Color(dark, alpha * sin(u * PI)))
		_bar(canvas, drop + Vector2.UP, 2, 3, Color(red, alpha * sin(u * PI)))


static func _hemostasis(canvas: Node2D, at: Vector2, age: float) -> void:
	if age < 0.085:
		_bleeding(canvas, at, age, 1.0 - smoothstep(0, 0.085, age))
	var alpha := _fade(age, 0.05, 0.24, 0.50)
	if alpha < 0.01:
		return
	# Two short, opposing ribbons wrap the torso without drawing a ground mark.
	for side in 2:
		for i in 37:
			var u := i / 36.0
			var angle := age * 13.7 + side * PI + u * 2.7
			var p := at + Vector2(31 * cos(angle), -3 - 22 * u + 4 * sin(angle))
			var opacity := alpha * (0.2 + 0.8 * u)
			_bar(canvas, p, 3, 5, Color(AMBER, opacity))
			_bar(canvas, p + Vector2.UP, 3, 3, Color(PALE, opacity))
			_bar(canvas, p + Vector2.UP * 1.5, 2, 2, Color(IVORY, opacity))
			if i == 36:
				_spark(canvas, p, 6.2, alpha)
	_motes(canvas, at, age * 1.5, 38, 72, 12, alpha)


static func _motes(canvas: Node2D, at: Vector2, age: float, radius: int, height: int,
		count: int, alpha: float, phase := 0.0) -> void:
	if alpha < 0.01:
		return
	for i in count:
		var u := fposmod(i * 0.61803 + age * (0.66 + fmod(i * 0.376, 0.68)), 1.0)
		var angle := i * 5.96 + phase + u * 0.76
		var p := at + Vector2(cos(angle) * (0.38 + 0.62 * fposmod(i * 0.7646, 1.0)) * radius,
			sin(angle) * radius * 0.25 - u * height)
		var opacity := sin(u * PI) * alpha
		if i % 4 == 0:
			_spark(canvas, p, 4.7 * opacity, opacity)
		else:
			_glow(canvas, p, Vector2.ONE * 6, Color(AMBER, opacity * 0.67))
			_bar(canvas, p, 2, 2 + (i % 3) * 2, Color(IVORY if i % 3 else GOLD, opacity))


static func draw_front(canvas: Node2D, skill: String, at: Vector2, age: float) -> void:
	if skill == "healing_spring":
		return
	if skill == "divine_blessing":
		draw_blessing(canvas, at, age)
		return
	_prepare()
	if skill == "hemostasis":
		_hemostasis(canvas, at, age)
		return
	if skill == "regeneration":
		_motes(canvas, at, age, 34, 61, 9, _fade(age, 0.12, 8.12, 8.49))
		return
	var alpha := _fade(age, 0.09, 0.68, 1.37)
	if alpha < 0.01:
		return
	if skill == "mass_heal":
		var mark := at + Vector2.UP * (72 + 4 * age)
		_cross(canvas, mark, alpha, true)
		for side in [-1, 1]:
			_spark(canvas, mark + Vector2(21 * side, 3 + cos(4 * age) * 4), 5, alpha)
		_motes(canvas, at, age, 44, 89, 17, alpha, floorf(at.x / 64))
	else:
		_motes(canvas, at, age, 62, 107, 27, alpha)
		for side in [-1, 1]:
			var p := at + Vector2(side * (30.0 + 17.0 * age), -26.0 - 29.0 * age)
			_cross(canvas, p, _fade(age, 0.26, 0.52, 0.9))


# Draw a pulse only on an actual heal. Age here starts at the tick, not the initial cast.
static func draw_gain(canvas: Node2D, skill: String, at: Vector2, age: float, gain: int, facing := 1, offset := 0) -> void:
	var instant := skill != "regeneration" and skill != "healing_spring"
	if gain <= 0 or age < 0 or age >= (1.45 if instant else 0.86):
		return
	_prepare()
	var alpha := _fade(age + 0.015, 0.12, 0.78, 1.45) if instant else _fade(age + 0.015, 0.092, 0.51, 0.86)
	var lift := 16.0 * smoothstep(0.0, 0.95 if instant else 0.65, age)
	if not instant:
		var side := -1 if facing > 0 else 1
		_spark(canvas, at + Vector2(-32 * side, -18.0 - 36.0 * age), 4.4, alpha)
		if skill == "healing_spring":
			_cross(canvas, at + Vector2(32 * side, -23.0 - 24.0 * age), alpha * 0.87)
			_glow(canvas, at + Vector2.UP * 8, Vector2(35, 23), Color(GOLD, alpha * 0.26))
		else:
			for i in 5:
				var phase := fposmod(age * 1.03 + i * 0.43, 1.0)
				var x := (22.0 + 2.0 * i + 3.5 * sin(i + 5 * age)) * (-1 if i % 2 else 1)
				var p := at + Vector2(x, -7 - 46.0 * phase)
				var opacity := sin(phase * PI) * alpha
				_glow(canvas, p, Vector2(5, 11), Color(AMBER, 0.67 * opacity))
				_bar(canvas, p, 2, 4.0 + 4.0 * opacity, Color(GOLD, opacity))
				_bar(canvas, p + Vector2.UP * 2, 1, 3, Color(IVORY, opacity))
	var text := "+%d" % gain
	var size := 23 if instant else 19
	var height := 90 if instant else 75
	if skill == "hemostasis":
		size = 20
		height = 78
	elif skill == "mass_heal":
		size = 21
		height = 98
	var width := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var pos := (at + Vector2(offset - width * 0.5, size * 0.35 - height - lift)).round()
	canvas.draw_string_outline(FONT, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(Color("#1d1124"), alpha))
	canvas.draw_string(FONT, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(MINT, alpha))
