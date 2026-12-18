extends RefCounted

const REVEAL := 0.84
const RESULT_TIME := 0.95
const DURATION := REVEAL + RESULT_TIME
const FOLLOW_DELAY := 0.59
const LIME := Color("ceff73")
const IVORY := Color("fffdd4")
const GOLD := Color("ffdc83")
const PALETTE := {"o": Color("593040"), "d": Color("cd3659"), "r": Color("ff6884"),
	"w": IVORY, "g": Color("77dc63"), "l": LIME}
const ORB := ["..ggg..", ".glllg.", "glwwwlg", "glwwwlg", "glwwwlg", ".glllg.", "..ggg.."]
const HEART := [
	"..ooo...ooo..", ".orrro.orrro.", "orwwrrorrrrro", "orwrrrrrrrrro",
	"orrrrrrrrrrro", "orrrrrrrrrrdo", ".orrrrrrrrdo.", "..orrrrrrdo..",
	"...orrrrdo...", "....orddo....", ".....odo.....", "......o......",
]
const CRACK := [6, 6, 6, 5, 6, 7, 6, 5, 6, 7, 6, 6]
const CURVES := [-25.0, -12.0, 10.0, 16.0]
static var orb: Texture2D
static var heart: Texture2D
static var halves: Array[Texture2D] = []


# Build the four pixel sprites once. Both halves keep the whole heart's origin.
static func _texture(rows: Array, side := 0) -> Texture2D:
	var image := Image.create(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in rows[y].length():
			var key: String = rows[y][x]
			if key == ".":
				continue
			if side != 0:
				if (x < CRACK[y]) != (side < 0):
					continue
				if x == CRACK[y] or x == CRACK[y] - 1:
					key = "o"
			image.set_pixel(x, y, PALETTE[key])
	return ImageTexture.create_from_image(image)


static func _sprite(canvas: Node2D, texture: Texture2D, at: Vector2, scale: float, alpha := 1.0) -> void:
	var size := (texture.get_size() * scale).round()
	canvas.draw_texture_rect(texture, Rect2((at - size * 0.5).round(), size), false, Color(Color.WHITE, alpha))


static func _spark(canvas: Node2D, at: Vector2, radius: float, color: Color) -> void:
	var r := roundi(radius)
	if r < 1:
		return
	var p := at.round()
	canvas.draw_rect(Rect2(p - Vector2(r, 0), Vector2(2 * r + 1, 1)), color)
	canvas.draw_rect(Rect2(p - Vector2(0, r), Vector2(1, 2 * r + 1)), color)
	if r >= 2:
		canvas.draw_rect(Rect2(p - Vector2.ONE, Vector2(3, 3)), IVORY)


static func _path(index: int, start: Vector2, center: Vector2, radius: Vector2, t: float) -> Vector2:
	var angle := index * TAU / 4
	var offset := Vector2.from_angle(angle) * radius
	if t < 0.39:
		var travel := inverse_lerp(index * 0.026, 0.39, t)
		return start.lerp(center + offset, travel) + Vector2.DOWN * CURVES[index] * sin(PI * travel)
	var turn := clampf((t - 0.39) / 0.48, 0, 1)
	var orbit := Vector2.from_angle(angle + TAU * turn) * radius
	return center + orbit * (1.0 - smoothstep(0.5, 1.0, turn)) + Vector2.UP * 7 * sin(PI * turn)


static func _orbs(canvas: Node2D, start: Vector2, center: Vector2, radius: Vector2, t: float) -> void:
	for i in 4:
		if t < i * 0.026:
			continue
		for j in range(5, 0, -1):
			var previous := t - 0.014 * j
			if previous < i * 0.026:
				continue
			var trail := _path(i, start, center, radius, previous)
			var size := Vector2.ONE if j > 3 else Vector2(2, 2)
			canvas.draw_rect(Rect2((trail - size * 0.5).round(), size), Color(LIME, 0.92 - 0.14 * j))
		var p := _path(i, start, center, radius, t)
		_sprite(canvas, orb, p, 1.0 if t < 0.82 else 0.5)
		if t < 0.79:
			_spark(canvas, p + Vector2(-6, -6 if i % 2 else 6), 1.4 + 1.3 * sin(t * 28 + i * 3), LIME)
	if t < 0.28:
		_spark(canvas, start, 5 * sin(t * PI / 0.28), LIME)


static func _result(canvas: Node2D, at: Vector2, t: float, success: bool) -> void:
	at.y -= smoothstep(0, 0.94, t) * 9.5
	var scale := 1.0 if t < 0.055 else (2.0 if t < 0.19 else 1.5)
	if success:
		var rise := clampf((t - 0.13) / 0.64, 0, 1)
		if rise > 0:
			for side in [-1, 1]:
				var offset := Vector2(side * (9 + 13.5 * rise), 6.5 - 17.5 * rise + side * 3)
				_sprite(canvas, heart, at + offset, 1.0 if rise < 0.62 else 0.5, 1.0 - smoothstep(0.65, 1, rise))
		for i in 5:
			var phase := clampf((t - 0.052 * (i % 3)) / 0.59, 0, 1)
			var ray := Vector2.from_angle(TAU * i / 5 + 0.25)
			_spark(canvas, at + ray * (11 + 13 * phase), sin(phase * PI) * 3.5, IVORY if i % 2 else GOLD)
		_sprite(canvas, heart, at, scale, 1.0 - smoothstep(0.7, 0.95, t))
	elif t <= 0.16:
		_sprite(canvas, heart, at, scale)
	else:
		var fall := clampf((t - 0.16) / 0.55, 0, 1)
		for i in 2:
			var side := i * 2 - 1
			var offset := Vector2(side * (1 + 7 * fall), 15 * fall * fall + side * 2.5 * fall)
			_sprite(canvas, halves[i], at + offset, scale, 1.0 - smoothstep(0.5, 1, fall))
			if fall < 0.65:
				_spark(canvas, at + Vector2(side * (8.5 + 16 * fall), -4.5 - 9 * fall), 2.5 * (1 - fall), IVORY)


static func draw(field: Control, fx: Dictionary) -> void:
	if not orb:
		orb = _texture(ORB)
		heart = _texture(HEART)
		halves.assign([_texture(HEART, -1), _texture(HEART, 1)])
	var actor: Dictionary = fx.target
	var age: float = field.clock - fx.start
	var bounds: Rect2 = field._enemy_bounds(actor, true)
	var head: Vector2 = field._enemy_overhead_anchor(actor)
	if actor.has("animal"):
		head.x += actor.animal.facing * bounds.size.x * 0.19
	if age < 0.92:
		var radius := (bounds.size * 0.5 + Vector2(7, 2)).max(Vector2(26, 18))
		_orbs(field.world_view, fx.at, bounds.get_center(), radius, age)
	if age >= REVEAL:
		_result(field.world_view, head + Vector2.UP * 17, age - REVEAL, actor.has("companion"))
