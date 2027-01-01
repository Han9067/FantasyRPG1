extends RefCounted

const FONT: Font = preload("res://assets/fonts/game_font.tres")
const MINT := Color("#8affaa")
const LIME := Color("#dcff94")
const TEAL := Color("#18d68b")
const IVORY := Color("#fff6d6")
const DURATION := 1.34
const CROSS := [
	".....ww.....", "....wggw....", "....wggw....", "....wggw....",
	".wwwggggwww.", "wggggggggggw", "wggggggggggw", ".wwwggggwww.",
	"....wggw....", "....wggw....", "....wggw....", ".....ww.....",
]
static var _plus: Texture2D
static var _halo: GradientTexture2D

var _start := -1.0
var _age := 0.0
var _target := {}
var _amount := ""
var _holy := false
var _short_cast := false
var _gesture_only := false
var gesture := 0.0
var caster_point := Vector2.ZERO


func begin(now: float, target: Dictionary, gain: int, holy := false, short_cast := false) -> void:
	_start = now
	_holy = holy
	_gesture_only = false
	_short_cast = short_cast
	_target = target
	_amount = "+%d" % gain
	advance(now)


# Blessing lights only the recipient, even when targeting the caster.
func gesture_only(now: float) -> void:
	begin(now, {}, 0, true)
	_gesture_only = true


func reset() -> void:
	_start = -1.0
	_target = {}
	gesture = 0.0


func advance(now: float) -> void:
	if _start < 0:
		return
	_age = now - _start
	if _age >= DURATION or _target.get("hp", 1) <= 0:
		reset()
		return
	gesture = smoothstep(-0.04, 0.10, _age) * (1.0 - smoothstep(0.20, 0.54, _age))


# Move the existing equipment and both hands together. The actual hit pose
# and attack timings are untouched, including when the player attacks again.
func staff_pose(pose: Transform2D, facing: int, scale: float) -> Transform2D:
	var turn := pose.y.angle_to(Vector2.DOWN.rotated(0.32 * facing)) * gesture
	pose.x = pose.x.rotated(turn)
	pose.y = pose.y.rotated(turn)
	pose.origin += Vector2(4 * facing, -8) * scale * gesture
	return pose


static func _prepare() -> void:
	if _plus:
		return
	var image := Image.create_empty(12, 12, false, Image.FORMAT_RGBA8)
	for y in CROSS.size():
		for x in CROSS[y].length():
			var key: String = CROSS[y][x]
			if key != ".":
				image.set_pixel(x, y, Color("#fffcdf") if key == "w" else Color("#48f289"))
	_plus = ImageTexture.create_from_image(image)
	_halo = GradientTexture2D.new()
	_halo.width = 192
	_halo.height = 192
	_halo.fill = GradientTexture2D.FILL_RADIAL
	_halo.fill_from = Vector2(0.5, 0.5)
	_halo.fill_to = Vector2(1, 0.5)
	_halo.gradient = Gradient.new()
	_halo.gradient.offsets = PackedFloat32Array([0, 0.27, 0.65, 1])
	_halo.gradient.colors = PackedColorArray([Color.WHITE, Color(Color.WHITE, 0.65),
		Color(Color.WHITE, 0.19), Color(Color.WHITE, 0)])


static func _glow(canvas: Node2D, at: Vector2, radius: Vector2, color: Color) -> void:
	canvas.draw_texture_rect(_halo, Rect2((at - radius).round(), (2 * radius).round()), false, color)


static func _spark(canvas: Node2D, at: Vector2, radius: float, color: Color) -> void:
	var r := roundi(radius)
	if r < 1:
		return
	var p := at.round()
	canvas.draw_rect(Rect2(p - Vector2(r, 1), Vector2(r * 2, 2)), color)
	canvas.draw_rect(Rect2(p - Vector2(1, r), Vector2(2, r * 2)), color)
	if r >= 4:
		canvas.draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color(IVORY, color.a))


static func _arc(center: Vector2, radii: Vector2, angle: float, span: float, steps: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in steps + 1:
		points.append((center + Vector2.from_angle(angle + span * i / steps) * radii).round())
	return points


func draw_ground(canvas: Node2D, player: Vector2) -> void:
	if _holy or _start < 0 or _age >= 1.12:
		return
	_prepare()
	var feet: Vector2 = player if _target.is_empty() else _target.at
	var alpha := 1.0 - smoothstep(0.46, 1.12, _age)
	var radius := 64.0 - 48.0 * pow(1.0 - minf(1.0, _age / 0.31), 2)
	var radii := Vector2(radius, radius * 0.41)
	_glow(canvas, feet, Vector2(90, 36), Color(TEAL, alpha * 0.9))
	var outline := _arc(feet, radii, 0, TAU, 80)
	canvas.draw_polyline(outline, Color(Color("#00775b"), alpha), 4)
	canvas.draw_polyline(outline, Color(LIME, alpha), 1.8)
	for i in 4:
		var angle := TAU / 4 * i + _age * 2.4
		var points := _arc(feet, radii - Vector2(7, 4), angle, 1.2, 23)
		canvas.draw_polyline(points, Color(MINT, alpha), 2)
		_spark(canvas, points[0], 3.5, Color(IVORY, alpha))
	for i in 19:
		var t := (_age - (i % 5) * 0.051) / (0.61 + (i % 3) * 0.13)
		if t <= 0 or t >= 1:
			continue
		var glow := sin(PI * t)
		var p := feet + Vector2((i * 31) % 103 - 50, (i * 23) % 19 - 10)
		var up := Vector2.UP * (12 + (i * 13) % 69) * t
		var color := MINT if i % 2 else LIME
		for j in 4:
			canvas.draw_line((p + up * j / 4).round(), (p + up * (j + 1) / 4).round(),
				Color(color, 0.055 * (j + 1) * glow), 2 + i % 5)
		_spark(canvas, p + up, glow * 3.5, Color(color, glow))


func draw_front(canvas: Node2D, player: Vector2) -> void:
	if _start < 0 or _gesture_only:
		return
	if _holy:
		preload("res://scripts/field_holy_fx.gd").draw_cast(canvas, caster_point, _age, _short_cast)
		return
	_prepare()
	var feet: Vector2 = player if _target.is_empty() else _target.at
	if _age < 0.46:
		var power := 1.0 - smoothstep(0.12, 0.46, _age)
		_glow(canvas, caster_point, Vector2(35, 35) * power, Color(TEAL, 0.78 * power))
		_spark(canvas, caster_point, 10 * power, Color(LIME, power))
		for i in 5:
			var ray := Vector2.from_angle(TAU * i / 5 + _age * 3.2)
			_spark(canvas, caster_point + ray * (35 - power * 27), 3 * power, Color(IVORY, power))
	if _age < 0.58:
		var flash := 1.0 - smoothstep(0.08, 0.58, _age)
		_glow(canvas, feet - Vector2(0, 26), Vector2(56, 72), Color(MINT, 0.74 * flash))
	for i in 3:
		var t := (_age - 0.106 * i) / 0.84
		if t <= 0 or t >= 1:
			continue
		var pulse := sin(t * PI)
		var alpha := smoothstep(0.0, 0.11, t) * (1.0 - smoothstep(0.56, 1.0, t))
		var p: Vector2 = feet + [Vector2(-39, -9), Vector2(41, -17), Vector2(0, -42)][i] + Vector2.UP * t * 51
		_glow(canvas, p, Vector2(21, 21) * pulse, Color(TEAL, alpha * 0.63))
		var size: Vector2 = Vector2.ONE * [18, 16, 22][i] * (0.71 + pulse * 0.29)
		canvas.draw_texture_rect(_plus, Rect2((p - size / 2).round(), size), false, Color(Color.WHITE, alpha))
	for i in 14:
		var u := (_age - (i % 7) * 0.065) / 0.92
		if u <= 0 or u >= 1:
			continue
		var phase := (i * 37 % 19) * TAU / 19 + u * 1.7
		var p := feet + Vector2(56 * cos(phase), 12 * sin(phase) - 106 * u)
		_spark(canvas, p, 4 * sin(PI * u), Color(IVORY if i % 3 else MINT, sin(PI * u)))
	var px := 20 + roundi(2.4 * sin(PI * minf(1, _age / 0.23)))
	var width := FONT.get_string_size(_amount, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var pos := (feet + Vector2(-width * 0.5, -115 + 28 * pow(1.0 - minf(1, _age / 0.91), 2))).round()
	var opacity := 1.0 - smoothstep(0.92, 1.33, _age)
	canvas.draw_string_outline(FONT, pos, _amount, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 5, Color(Color("#261723"), opacity))
	canvas.draw_string(FONT, pos, _amount, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(MINT, opacity))
