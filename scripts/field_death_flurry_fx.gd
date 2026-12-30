extends RefCounted

const Humanoid := preload("res://scripts/field_humanoid.gd")
const Weapon := preload("res://scripts/field_weapon.gd")
const REACH := 240.0
const WARNING := 1.60
const START := 1.76
const CONTACT := 1.82
const INTERVAL := 0.16
const COUNT := 6
const DURATION := 3.12
const LAST := CONTACT + (COUNT - 1) * INTERVAL
const FRAME := Vector2(284, 284)
const GOLD := Color("#ffd857")
const AMBER := Color("#e67526")
const RED := Color("#ea3640")

# Each row holds eight frames of the sweep and two frames of trailing sparks.
# Each vector gives the angle in degrees and the two signed ellipse axes.
const PLANES := [
	Vector3(36, 1, 0.76), Vector3(150, 1, 0.86), Vector3(-105, -1, 0.118),
	Vector3(-64, 1, 0.56), Vector3(126, -1, 0.68), Vector3(-20, -1, 0.17),
]

static var _glow: Texture2D
var _sheet: Texture2D
var _knight: Humanoid
var _hits := PackedVector3Array()


func _init() -> void:
	# Decode the atlas once on the first telegraph, outside the hit loop.
	_sheet = Game.texture("assets/effects/death_flurry.png")
	if not _glow:
		var image := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var radius_squared := Vector2(x - 31.5, y - 31.5).length_squared() / 1024.0
				image.set_pixel(x, y, Color(1, 1, 1, pow(maxf(0, 1 - radius_squared), 3.5)))
		_glow = ImageTexture.create_from_image(image)


func _halo(canvas: Node2D, at: Vector2, radius: float, color: Color, alpha: float) -> void:
	if alpha > 0.002:
		var size := Vector2.ONE * radius
		canvas.draw_texture_rect(_glow, Rect2(at - size, size * 2), false, Color(color, alpha))


func _spark(canvas: Node2D, at: Vector2, ray: Vector2, radius: float, width: float, color: Color) -> void:
	var side := ray.orthogonal() * width
	var tip := ray * radius
	canvas.draw_colored_polygon(PackedVector2Array([at - tip, at + side, at + tip, at - side]), color)


func _star(canvas: Node2D, at: Vector2, radius: float) -> void:
	if radius < 0.5:
		return
	var color := Color("#fffdcf")
	_halo(canvas, at, radius * 2, color, 0.6)
	_spark(canvas, at, Vector2.UP, radius, radius * 0.16, color)
	_spark(canvas, at, Vector2.RIGHT, radius * 0.73, radius * 0.14, Color.WHITE)


func draw_warning(canvas: Node2D, origin: Vector2, age: float) -> void:
	var alpha := smoothstep(0.0, 0.14, age) * (1 - smoothstep(LAST, LAST + INTERVAL, age))
	if alpha < 0.001:
		return
	var charge := smoothstep(WARNING - 0.02, START + 0.03, age)
	var phase := fposmod(age - START, INTERVAL) / INTERVAL
	var pulse := 1 - smoothstep(0.4, 0.94, phase) if age >= START else 0.0
	var strength := lerpf(1, 0.35, charge)
	var rim := Color("#fa6b53").lerp(Color("#ff9b39"), charge)
	canvas.draw_circle(origin, REACH, Color(RED, alpha * strength * 0.24))
	if age < WARNING + 0.04:
		var radius := maxf(0.1, REACH * smoothstep(0.0, WARNING, age))
		canvas.draw_circle(origin, radius, Color(RED, alpha * 0.093))
		canvas.draw_arc(origin, radius, 0, TAU, 160, Color("#ffb378", alpha * 0.84), 1.44)
	canvas.draw_arc(origin, REACH, 0, TAU, 180, Color("#58162b", alpha), 4)
	canvas.draw_arc(origin, REACH, 0, TAU, 180, Color(rim, alpha * (strength + 0.21 * pulse)), 2)
	for i in 24:
		var ray := Vector2.from_angle(TAU * i / 24)
		_spark(canvas, origin + ray * REACH, ray, 7 if i % 3 == 0 else 3, 2, Color("#ffd59d", alpha * (strength + 0.25 * pulse)))
	if age >= START and age < START + COUNT * INTERVAL:
		var flash := smoothstep(0.08, 0.38, phase) - smoothstep(0.38, 0.9, phase)
		_halo(canvas, origin, 243, Color("#f67f13"), 0.16 * alpha + 0.083 * flash)
		_halo(canvas, origin, 75, AMBER, 0.29 * alpha)


func draw_body(canvas: Node2D, actor: Dictionary, direction: Vector2, age: float, tint: Color) -> void:
	# The combat actor must never swing or deal an extra melee hit during this cast.
	# A display-only double plays one ordinary two-handed attack on the cast clock.
	if not _knight:
		_knight = Humanoid.new("death_knight", actor.humanoid.weapon)
		_knight.swing = Weapon.basic_swing(_knight.sprite(), 0.60)
	_knight.facing = -1 if direction.x < 0 else 1
	_knight.aim = Vector2(_knight.facing, 0.1).normalized()
	_knight.motion = fposmod((age + 0.60) * 6, 4)
	var elapsed := age - (WARNING - 0.20)
	_knight.duration = 0.60 if elapsed >= 0.0 and elapsed < 0.60 else 0.0
	_knight.elapsed = clampf(elapsed, 0.0, _knight.duration)
	var center := _knight.center(actor.at)
	var ready := smoothstep(0.10, 1.24, age) - smoothstep(1.40, WARNING, age)
	if ready > 0.001:
		_halo(canvas, center, 66, GOLD, 0.26 * ready)
		for i in 14:
			var phase := fposmod(age * 1.34 + i * 0.247, 1.0)
			var ray := Vector2.from_angle(deg_to_rad(61 * i + 22 * (age + 0.60)))
			var point := center + ray * lerpf(62, 22, phase)
			var size := Vector2.ONE * (2 if i % 3 else 3)
			canvas.draw_rect(Rect2(point.round(), size), Color(GOLD, ready * sin(phase * PI) * 0.85))
	var light := smoothstep(1.54, 1.61, age) - smoothstep(1.64, 1.83, age)
	if light > 0.001:
		var tip := center + Vector2(55 * _knight.facing, 9)
		_halo(canvas, center, 92, GOLD, 0.42 * light)
		_halo(canvas, tip, 43, AMBER, 0.45 * light)
		_star(canvas, tip, 15 * light)
	_knight.draw(canvas, actor.at, tint)


func hit(feet: Vector2, age: float) -> void:
	_hits.append(Vector3(feet.x, feet.y - 19, age))


func draw_slash(canvas: Node2D, origin: Vector2, direction: Vector2, age: float) -> void:
	var mirror := 1.0 if direction.x < 0 else -1.0
	var progress := (age - START) / INTERVAL + 0.000001
	var stroke := floori(progress)
	for i in [stroke - 1, stroke]:
		if i < 0 or i >= COUNT:
			continue
		var phase: float = progress - i
		var frame := floori(phase * 8)
		if frame >= 10:
			continue
		canvas.draw_set_transform(origin, 0, Vector2(mirror, 1) * Weapon.SCALE)
		canvas.draw_texture_rect_region(_sheet, Rect2(-FRAME * 0.5, FRAME), Rect2(Vector2(frame, i) * FRAME, FRAME))
		canvas.draw_set_transform(Vector2.ZERO)
		if phase < 0.72:
			var plane: Vector3 = PLANES[i]
			var angle := -0.34 + 3.88 * (1 - pow(1 - minf(1, (phase + 0.055) / 0.65), 2)) + 0.28 * phase
			var ray := Vector2(plane.y * cos(angle), -plane.z * sin(angle)).rotated(deg_to_rad(plane.x))
			ray.x *= mirror
			_halo(canvas, origin + ray * 229, 58, Color("#ffae33"), 0.42 * (1 - smoothstep(0.2, 0.72, phase)))
	for h in _hits:
		var time := (age - h.z) / 0.15
		if time < 0 or time >= 1:
			continue
		var at := Vector2(h.x, h.y)
		if time < 0.86:
			for i in 9:
				var ray := Vector2.from_angle(deg_to_rad(i * 137.0))
				var position := at + ray * lerpf(3, 22 + sin(i * 113.0) * 9, time * (2 - time)) + Vector2.DOWN * time * time * 11
				_spark(canvas, position, ray, 4 - time * 3, 1.6 - time, Color(Color.WHITE if i % 2 else GOLD, 1 - time))
		_star(canvas, at, 13 * (1 - smoothstep(0, 0.16, age - h.z)))
