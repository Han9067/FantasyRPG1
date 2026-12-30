extends RefCounted

const Humanoid := preload("res://scripts/field_humanoid.gd")
const Weapon := preload("res://scripts/field_weapon.gd")
const Preview := preload("res://scripts/adventurer_preview.gd")
const SHEET := preload("res://assets/effects/death_strike.png")
const WARNING := 1.4
const CONTACT := WARNING + 3.0 / 25.0
const DURATION := WARNING + 0.82
const HALF_ANGLE := PI * 0.75
const REACH := 180.0
const FRAME := Vector2(208, 208)
const ICE := Color("#55cdff")
const DEEP := Color("#3c64eb")
const FIRE := Color("#fa6b53")
const DANGER := Color("#ea3640")

static var _glow: Texture2D
static var _sector := PackedVector2Array()
var _hits := PackedVector2Array()


func _init() -> void:
	# A single local fan is reused for the fixed border and expanding time indicator.
	if _sector.is_empty():
		_sector.append(Vector2.ZERO)
		for i in 136:
			_sector.append(Vector2.from_angle(HALF_ANGLE * (2.0 * i / 135.0 - 1.0)) * REACH)
	if not _glow:
		var image := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var radius := Vector2(x - 31.5, y - 31.5).length() / 32.0
				image.set_pixel(x, y, Color(1, 1, 1, pow(maxf(0, 1 - radius * radius), 3.5)))
		_glow = ImageTexture.create_from_image(image)


func _halo(canvas: CanvasItem, at: Vector2, radius: float, color: Color, alpha: float) -> void:
	if alpha > 0.002:
		var size := Vector2.ONE * radius
		canvas.draw_texture_rect(_glow, Rect2(at - size, size * 2.0), false, Color(color, alpha))


func _spark(canvas: CanvasItem, at: Vector2, ray: Vector2, radius: float, width: float, color: Color) -> void:
	var side := ray.orthogonal() * width
	var tip := ray * radius
	canvas.draw_colored_polygon(PackedVector2Array([at - tip, at + side, at + tip, at - side]), color)


func _star(canvas: CanvasItem, at: Vector2, radius: float, color: Color, alpha := 1.0) -> void:
	if radius < 0.5:
		return
	_halo(canvas, at, radius * 2, color, 0.6 * alpha)
	_spark(canvas, at, Vector2.UP, radius, radius * 0.16, Color(color, alpha))
	_spark(canvas, at, Vector2.RIGHT, radius * 0.73, radius * 0.14, Color(1, 1, 1, alpha))


func draw_warning(canvas: CanvasItem, at: Vector2, direction: Vector2, elapsed: float) -> void:
	var age := elapsed - WARNING
	var alpha := smoothstep(0.0, 0.13, elapsed) * (1 - smoothstep(0.0, 0.13, age))
	if alpha > 0.001:
		var angle := direction.angle()
		var fill := clampf(elapsed / WARNING, 0, 1)
		canvas.draw_set_transform(at, angle)
		canvas.draw_colored_polygon(_sector, Color(DANGER, alpha * 0.205))
		if fill * REACH >= 4:
			canvas.draw_set_transform(at, angle, Vector2.ONE * fill)
			canvas.draw_colored_polygon(_sector, Color(DANGER, alpha * 0.135))
			canvas.draw_set_transform(at, angle)
			if fill < 1:
				canvas.draw_arc(Vector2.ZERO, REACH * fill, -HALF_ANGLE, HALF_ANGLE, 136, Color("#ffc18d", alpha * 0.79), 1.4)
		canvas.draw_arc(Vector2.ZERO, REACH, -HALF_ANGLE, HALF_ANGLE, 164, Color("#531c35", alpha), 4)
		canvas.draw_arc(Vector2.ZERO, REACH, -HALF_ANGLE, HALF_ANGLE, 164, Color(FIRE, alpha), 2.05)
		canvas.draw_polyline(PackedVector2Array([_sector[1], Vector2.ZERO, _sector[-1]]), Color(FIRE, alpha), 1.7)
		for i in 19:
			var ray := Vector2.from_angle(HALF_ANGLE * (i / 9.0 - 1.0))
			_spark(canvas, ray * REACH, ray, 6 if i % 3 == 0 else 3, 2, Color("#ffd59d", alpha))
		canvas.draw_set_transform(Vector2.ZERO)
	if age > 0.05 and age < 0.44:
		var pulse := smoothstep(0.05, 0.12, age) * (1 - smoothstep(0.12, 0.44, age))
		_halo(canvas, at + direction * 104, 180, ICE, 0.24 * pulse)
		_halo(canvas, at + direction * 119, 111, DEEP, 0.35 * pulse)


# Both the blade trail and the sprite start at the upper edge of the same locked arc.
func _swing_ray(age: float, face: int, turn: float) -> Vector2:
	var lift := smoothstep(-WARNING, -0.5, age)
	var angle := -90.0 + 40 * lift + 5 * smoothstep(-0.48, -0.04, age)
	angle -= 270 * smoothstep(-0.016, 0.19, age)
	return (Vector2(-face, 1) * Vector2.from_angle(deg_to_rad(angle))).rotated(turn * lift)


func _blade_trail(canvas: CanvasItem, center: Vector2, reach: float, age: float, face: int, turn: float) -> void:
	var points := PackedVector2Array()
	var start := maxf(0, age - 0.053)
	for i in 23:
		var t := lerpf(start, age, i / 22.0)
		points.append(center + _swing_ray(t, face, turn) * reach)
	if points[0].distance_squared_to(points[-1]) > 1:
		canvas.draw_polyline(points, Color(DEEP, 0.66), 7)
		canvas.draw_polyline(points, Color(ICE, 0.87), 3)


func draw_body(canvas: CanvasItem, actor: Dictionary, direction: Vector2, elapsed: float, tint: Color) -> void:
	var knight: Humanoid = actor.humanoid
	var at: Vector2 = actor.at
	var face := -1 if direction.x < 0 else 1
	var turn := Vector2(face, 0).angle_to(direction)
	var age := elapsed - WARNING
	var ready := smoothstep(-WARNING, -0.64, age) * (1 - smoothstep(0.36, 0.79, age))
	var recovery := smoothstep(0.34, 0.82, age)
	var swing := smoothstep(0.018, 0.174, age)
	var center := knight.center(at)
	var idle := Vector2(19 * face, -4)
	var ray := _swing_ray(age, face, turn)
	var grip := center + idle.lerp(ray * 19 + Vector2.UP * 3 * (1 - swing), ready)
	var aim := ray.angle()
	if recovery > 0:
		# Keep the recovery on the outside of the body, also for oblique swings.
		aim = lerpf(deg_to_rad(-315.0 if face < 0 else 135.0) + turn, -PI * 0.5, recovery)
		grip += direction * 11 * sin(recovery * PI)
		ray = Vector2.from_angle(aim)
	var lean := Vector2((2 - 5 * swing) * ready, ready * (3 * swing - 1)).round()
	var pivot := at + direction * (roundf(5 * swing * ready) - roundf(1.5 * ready))
	grip += pivot - at
	if age >= 0.094 and age < 0.17:
		tint *= Color(1.5, 1.45, 1.34)
	var equipment := knight.sprite()
	var sword := Game.texture(Preview.ROOT + equipment.path + ".png")
	var length := Weapon.blade_length(sword, equipment) * Weapon.SCALE
	var tip := grip + ray * length
	var pulse := smoothstep(-0.46, -0.04, age) * (1 - smoothstep(0.14, 0.36, age))
	if age >= -1.32 and age < 0.20:
		var alpha := smoothstep(-1.32, -0.44, age) * (1 - smoothstep(0.05, 0.20, age))
		for i in 13:
			var phase := fposmod((age + 1.3) * 1.25 + i * 0.277, 1.0)
			var drift := Vector2.from_angle(deg_to_rad(61 * i + 22 * elapsed)) * 33 + Vector2.DOWN * 17
			var point := tip + drift * (1 - phase)
			var size := Vector2.ONE * (2 if i % 3 else 3)
			canvas.draw_rect(Rect2(point.round(), size), Color(ICE, alpha * phase))
		_halo(canvas, tip, 40, ICE, 0.25 * alpha + 0.35 * pulse)
	if age > 0 and age < 0.215:
		_blade_trail(canvas, center, length + 18, age, face, turn)
	var in_front := ray.y > -0.31 or ray.x * face > 0.38 or ready < 0.27
	for front: bool in [false, true]:
		if front:
			canvas.draw_set_transform(pivot.round(), 0, Vector2(-face, 1) * Weapon.SCALE)
			knight._draw_body(canvas, tint, lean)
			canvas.draw_set_transform(Vector2.ZERO)
		if front != in_front:
			continue
		var rect := Weapon.held_rect(sword, equipment)
		rect.position += Preview.weapon_art_offset(equipment)
		if ready > 0.03:
			canvas.draw_line(grip.lerp(tip, 0.20), tip, Color(DEEP, 0.72 * ready), 14)
			canvas.draw_line(grip.lerp(tip, 0.20), tip, Color(ICE, 0.86 * ready), 11)
		canvas.draw_set_transform(grip.round(), aim + PI * 0.5, Vector2.ONE * Weapon.SCALE)
		canvas.draw_texture_rect(sword, rect, false, tint)
		var palm := Preview.field_palm(sword, equipment)
		var hand := knight.grip_hand(equipment)
		Preview.draw_centered(canvas, hand, palm, false, tint)
		Preview.draw_centered(canvas, hand, palm + Preview.support_offset(equipment), false, tint)
		canvas.draw_set_transform(Vector2.ZERO)
		if ready > 0.02:
			canvas.draw_line(grip.lerp(tip, 0.34), tip, Color(ICE, ready * 0.74), 2.6)
			_star(canvas, tip, 8 + 6 * pulse, ICE, ready)


func hit(point: Vector2) -> void:
	_hits.append(point + Vector2.UP * 21)


func draw_slash(canvas: CanvasItem, at: Vector2, direction: Vector2, elapsed: float) -> void:
	var index := floori((elapsed - WARNING) * 25 + 0.0001)
	if index >= 0 and index < 12:
		var face := -1 if direction.x < 0 else 1
		var turn := Vector2(face, 0).angle_to(direction)
		canvas.draw_set_transform(at, turn, Vector2(-face, 1) * Weapon.SCALE)
		var cell := Vector2(index % 4, floorf(index / 4.0))
		canvas.draw_texture_rect_region(SHEET, Rect2(-FRAME * 0.5, FRAME), Rect2(cell * FRAME, FRAME))
		canvas.draw_set_transform(Vector2.ZERO)
	var time := (elapsed - CONTACT) / 0.36
	if time < 0 or time >= 1:
		return
	for point in _hits:
		for i in 14:
			if time >= 0.86:
				break
			var ray := Vector2.from_angle(deg_to_rad(i * 137.0))
			var position := point + ray * lerpf(5, 32 + sin(i * 113.0) * 17, time * (2 - time)) + Vector2.DOWN * time * time * 14
			_spark(canvas, position, ray, 5 - time * 4, 1.7 - time, Color(Color.WHITE if i % 2 else ICE, 1 - time))
		_star(canvas, point, 18 * (1 - smoothstep(0, 0.2 / 0.36, time)), Color("#bcfdff"))
