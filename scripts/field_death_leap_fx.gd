extends RefCounted

const ATLAS := "res://assets/effects/death_leap.png"

const Humanoid := preload("res://scripts/field_humanoid.gd")
const Weapon := preload("res://scripts/field_weapon.gd")
const Preview := preload("res://scripts/adventurer_preview.gd")
const LAUNCH := 0.56
const CONTACT := 1.28
const DURATION := 2.08
const FADE_END := CONTACT + 2.24
const REACH := 120.0
const HEIGHT := 140.0
const ICE := Color("#68efff")
const DEEP := Color("#366fff")
const DANGER := Color("#f53b45")

# Four rows of six frames at 100 fps. The bottom strip packs the ground
# textures, dust, glow and debris so these layers share a single atlas.
const FRAME := Vector2(208, 168)
const EARTH := Rect2(0, 672, 160, 108)
const GLOW := Rect2(496, 672, 64, 64)
const CRACKS := Rect2(560, 672, 220, 160)
const WAVE := Rect2(780, 672, 288, 168)
const STONE := Rect2(1068, 672, 16, 16)

var start: Vector2
var center: Vector2
var landing: Vector2
var _face: int
var _sheet: Texture2D
var _hits := PackedVector2Array()


func _init(from: Vector2, target: Vector2, feet: Vector2) -> void:
	start = from
	center = target
	landing = feet
	_face = -1 if target.x < feet.x else 1
	_sheet = load(ATLAS)


func airborne(age: float) -> bool:
	# Use the same time tolerance as the impact test at the landing frame.
	return age > LAUNCH and age + 0.000001 < CONTACT


func _progress(age: float) -> float:
	return clampf((age - LAUNCH) / (CONTACT - LAUNCH), 0, 1)


func height(age: float) -> float:
	var t := _progress(age)
	return 4 * HEIGHT * t * (1 - t)


func ground_position(age: float) -> Vector2:
	return start.lerp(landing, _progress(age))


func _position(age: float) -> Vector2:
	return ground_position(age) + Vector2.UP * height(age)


func draw_shadow(canvas: Node2D, actor: Dictionary, age: float) -> void:
	var knight: Humanoid = actor.humanoid
	var at: Vector2 = actor.at
	var h := height(age)
	if h < 1:
		knight.draw_ground_shadow(canvas, at)
		return
	canvas.draw_circle(at, 15 - 5 * h / HEIGHT, Color("#080a18", 0.28 * (1 - h / HEIGHT * 0.65)))
	var size := knight.ground_shadow.get_size() * Weapon.SCALE * (1 - h / 320)
	canvas.draw_texture_rect(knight.ground_shadow, Rect2(at - Vector2(size.x / 2, size.y), size), false, Color(Color.WHITE, 1 - h / 240))


func _sprite(canvas: Node2D, at: Vector2, region: Rect2, size: Vector2, tint: Color) -> void:
	if tint.a > 0.002:
		canvas.draw_texture_rect_region(_sheet, Rect2(at - size * 0.5, size), region, tint)


func _halo(canvas: Node2D, at: Vector2, radius: float, color: Color, alpha: float) -> void:
	_sprite(canvas, at, GLOW, Vector2.ONE * radius * 2, Color(color, alpha))


func _spark(canvas: Node2D, at: Vector2, ray: Vector2, radius: float, width: float, color: Color) -> void:
	if radius < 0.1 or color.a < 0.01:
		return
	var side := ray.orthogonal() * width
	var tip := ray * radius
	canvas.draw_colored_polygon(PackedVector2Array([at - tip, at + side, at + tip, at - side]), color)


func _square(canvas: Node2D, at: Vector2, width: float, color: Color) -> void:
	var size := Vector2.ONE * roundf(width)
	canvas.draw_rect(Rect2((at - size * 0.5).round(), size), color)


func _dust(canvas: Node2D, at: Vector2, index: int, size: Vector2, tint: Color) -> void:
	_sprite(canvas, at, Rect2(160 + index % 7 * 48, 672, 48, 48), size, tint)


func _warning(canvas: Node2D, age: float) -> void:
	var alpha := smoothstep(0, 0.1, age) * (1 - smoothstep(-0.045, 0.062, age - CONTACT))
	var radius := REACH * clampf(age / CONTACT, 0, 1)
	canvas.draw_circle(center, REACH, Color(DANGER, 0.245 * alpha))
	if radius > 0.2:
		canvas.draw_circle(center, radius, Color(DANGER, 0.147 * alpha))
	if radius > 2 and radius < REACH * 0.99:
		canvas.draw_arc(center, radius, 0, TAU, 132, Color("#ffd29c", alpha * 0.94), 1.45)
	canvas.draw_arc(center, REACH, 0, TAU, 144, Color("#51172a", alpha), 3.8)
	canvas.draw_arc(center, REACH, 0, TAU, 144, Color("#ff7051", alpha), 2)
	for i in 24:
		var ray := Vector2.from_angle(TAU * i / 24)
		_spark(canvas, center + ray * REACH, ray, 6 if i % 3 == 0 else 3.7, 1.7, Color("#ffe1a5", alpha))
		if i % 6 == 0:
			canvas.draw_line(center + ray * 7, center + ray * 16, Color("#ffbd8a", alpha * 0.83), 2)
	canvas.draw_arc(center, 11, 0, TAU, 30, Color("#ffe0c9", alpha * 0.68), 1)


func _launch(canvas: Node2D, t: float) -> void:
	var alpha := smoothstep(-0.48, -0.18, t) * (1 - smoothstep(0, 0.32, t))
	_halo(canvas, start, 89, DEEP, 0.38 * alpha)
	for i in 16:
		var phase := fposmod(1.5 * t + i * 0.541, 1)
		var ray := Vector2.from_angle(deg_to_rad(i * 137 + 17))
		var pt := start + ray * Vector2(45, 24) * (1 - 0.4 * phase) + Vector2.UP * 47 * phase * phase
		pt += Vector2(-_face, -0.45) * maxf(0, t) * (92 + i % 6 * 41)
		_square(canvas, pt, 1.7 + i % 3, Color(ICE, alpha * sin(phase * PI)))
	if t <= 0:
		return
	var w := t / 0.43
	for i in 9:
		var ray := Vector2.from_angle(deg_to_rad(i * 40 + 2))
		var pt := start + ray * Vector2(1, 0.45) * (9 + 35 * (1 - pow(1 - w, 3))) - Vector2(5 * _face, 22) * w
		var size := Vector2(33, 24) * (0.53 + w) * (1 + 0.12 * (i % 3))
		_dust(canvas, pt, i, size, Color(0.61, 0.90, 1.36, 0.61 * (1 - w)))
	var fade := 1 - clampf(t / 0.39, 0, 1)
	for i in 18:
		var ray := Vector2.from_angle(deg_to_rad(i * 20 + 11))
		var at := start + ray * Vector2(1, 0.5) * (11 + (1 - fade * fade) * (16 + 5 * (i % 5)))
		_square(canvas, at, fade * (8 + i % 4) * 1.55, Color("#6388ae", 0.53 * fade))
		_square(canvas, at + ray * 3 + Vector2.DOWN * 2, fade * (8 + i % 4) * 0.75, Color(ICE, fade * 0.77))


func draw_warning(canvas: Node2D, age: float) -> void:
	if age < LAUNCH + 0.43:
		_launch(canvas, age - LAUNCH)
	if age < CONTACT + 0.062:
		_warning(canvas, age)
	if age + 0.000001 < CONTACT or age >= FADE_END:
		return
	var t := maxf(0, age - CONTACT)
	_ground(canvas, t)
	if t < 1.6:
		_debris(canvas, t, false)


func _sword_ray(age: float) -> Vector2:
	var angle := -90 - 51 * smoothstep(0, 0.57, age) - 17 * smoothstep(LAUNCH, 1.06, age)
	angle += 187.5 * smoothstep(1.083, CONTACT, age) - 119.5 * smoothstep(1.72, DURATION, age)
	return Vector2.from_angle(deg_to_rad(angle)) * Vector2(_face, 1)


# Only the downswing leaves a trail. Sample its past positions on the same
# arc as the moving knight so a vertical or leftward jump also stays connected.
func _trail(canvas: Node2D, age: float, tip: Vector2, reach: float) -> void:
	var t := age - CONTACT
	var alpha := smoothstep(-0.123, -0.067, t) * (1 - smoothstep(-0.018, 0.016, t))
	var previous := tip
	for i in 18:
		var w := (i + 1) / 18.0
		var sample := age - w * 0.066
		var pt := _position(sample) + Vector2(5 * _face, -23) + _sword_ray(sample) * (14 + reach)
		var power := alpha * (1 - w)
		_halo(canvas, previous.lerp(pt, 0.5), 21 - w * 8, Color("#ffc870"), 0.16 * power)
		if pt.distance_squared_to(previous) > 0.0625:
			canvas.draw_line(previous, pt, Color("#ffbd5b", 0.56 * power), 13 * (1 - w) + 0.8)
			canvas.draw_line(previous, pt, Color("#fff5ce", 0.87 * power), 6 * (1 - w) + 0.6)
			canvas.draw_line(previous, pt, Color("#fffdf3", power), 2.3)
		previous = pt


func draw_body(canvas: Node2D, actor: Dictionary, age: float, tint: Color) -> void:
	var knight: Humanoid = actor.humanoid
	var at: Vector2 = actor.at + Vector2.UP * height(age)
	var t := age - CONTACT
	var strength := smoothstep(0, 0.4, age) * (1 - smoothstep(-0.32, -0.06, t))
	_halo(canvas, at + Vector2.UP * 27, 66, DEEP, 0.23 * strength)
	if airborne(age) and strength > 0:
		var flight := _progress(age)
		for i in 13:
			var phase := fposmod(flight * 3.4 + i * 0.347, 1)
			var trail := _position(age - 0.21 * phase * (CONTACT - LAUNCH))
			trail += Vector2.UP * 20 + Vector2.from_angle(deg_to_rad(i * 64 + 9)) * 15
			_square(canvas, trail, 1.8 + i % 3, Color(ICE, sin(PI * flight) * 0.84 * (1 - phase) * strength))
	var swing := smoothstep(-0.21, -0.015, t) - smoothstep(0.44, 0.8, t)
	var ready := smoothstep(0, 0.45, age) * (1 - smoothstep(0.43, 0.8, t))
	var crouch := (smoothstep(0, 0.43, age) - smoothstep(0.43, 0.58, age)) * 1.6
	crouch += (smoothstep(-0.036, 0.035, t) - smoothstep(0.125, 0.42, t)) * 2.65
	var lean := Vector2(1.5 * ready - 3.5 * swing, crouch + swing).round()
	var ray := _sword_ray(age)
	var grip := knight.center(at) + Vector2(19 * _face, -4).lerp(ray * 14 + Vector2(5 * _face, -5), ready)
	grip.y -= 4 * (1 - swing) * ready
	var equipment := knight.sprite()
	var sword := Game.texture(Preview.ROOT + equipment.path + ".png")
	if t > -0.123 and t < 0.016:
		var reach := Weapon.blade_length(sword, equipment) * Weapon.SCALE * 0.89
		_trail(canvas, age, grip + ray * reach, reach)
	var pulse := smoothstep(-0.51, -0.1, t) * (1 - smoothstep(0.02, 0.2, t))
	var in_front := ray.x * _face > -0.28
	for front: bool in [false, true]:
		if front:
			canvas.draw_set_transform(at.round(), 0, Vector2(-_face, 1) * Weapon.SCALE)
			knight._draw_body(canvas, tint * Color(1 + pulse * 0.5, 1 + pulse * 0.48, 1 + pulse * 0.4), lean)
			canvas.draw_set_transform(Vector2.ZERO)
		if front != in_front:
			continue
		var rect := Weapon.held_rect(sword, equipment)
		rect.position += Preview.weapon_art_offset(equipment)
		canvas.draw_set_transform(grip.round(), ray.angle() + PI * 0.5, Vector2(_face, 1) * Weapon.SCALE)
		canvas.draw_texture_rect(sword, rect, false, tint)
		var palm := Preview.field_palm(sword, equipment)
		var hand := knight.grip_hand(equipment)
		Preview.draw_centered(canvas, hand, palm, false, tint)
		Preview.draw_centered(canvas, hand, palm + Preview.support_offset(equipment), false, tint)
		canvas.draw_set_transform(Vector2.ZERO)


# The hot fissure stays under the point of the sword until it cools. Neither
# this layer nor the particles have any timing or collision role in combat.
func _ground(canvas: Node2D, t: float) -> void:
	var core := center + Vector2(14 * _face, 3)
	var energy := (1 - smoothstep(0.83, 2.24, t)) * (0.93 + 0.07 * cos(20 * t))
	var grow := 1 - 0.44 * pow(1 - minf(t / 0.081, 1), 3)
	_halo(canvas, center, 170, Color("#ffb343"), 0.49 * (1 - smoothstep(0.05, 0.35, t)) + 0.16 * energy)
	_halo(canvas, center, 138, Color("#2c1824"), 0.87 * (1 - smoothstep(1.2, 2.18, t)))
	var fissures := smoothstep(-0.002, 0.04, t) * (1 - smoothstep(0.77, 2.09, t))
	_sprite(canvas, core, CRACKS, CRACKS.size, Color(Color.WHITE, fissures))
	_sprite(canvas, core, EARTH, Vector2(200, 135) * grow, Color(1, 0.7 + 0.3 * energy, 0.46 + 0.54 * energy, energy))
	if t < 0.41:
		var scale := 1 - 0.70 * pow(maxf(0, 1 - t / 0.29), 2.7)
		_sprite(canvas, center, WAVE, WAVE.size * scale, Color(Color.WHITE, 1 - smoothstep(0.13, 0.41, t)))
	if t < 0.88:
		var spread := smoothstep(-0.03, 0.46, t)
		var fade := 1 - smoothstep(0.32, 0.88, t)
		for i in 22:
			var ray := Vector2.from_angle(deg_to_rad(i * 137.52 + 32))
			var pt := center + ray * Vector2(1, 0.51) * (26 + spread * (48 + i % 7 * 5.3))
			_halo(canvas, pt, 33 + spread * 31, Color("#926c50"), fade * 0.21)


func _clouds(canvas: Node2D, t: float, front: bool) -> void:
	for i in 39:
		var ray := Vector2.from_angle(deg_to_rad(i * 137.51 + 8))
		if front != (ray.y > 0.43):
			continue
		var age := t - (i * 23 + 5) % 17 * 0.004
		var k := age / (0.51 + (i * 79 + 36) % 31 * 0.013)
		if k <= 0 or k >= 1:
			continue
		var spread := 1 - pow(1 - k, 3.9)
		var radius := (0.41 + 0.84 * smoothstep(0, 0.49, k)) * (7 + i * 13 % 16) * (1 - 0.28 * k)
		var distance := 61 + (i * 53 + 22) % 54
		var at := center + ray * Vector2(1, 0.69) * (9 + spread * distance)
		at += Vector2(sin(i * 27 + 4 * k) * 3, -(12 + absf(ray.x) * 14 + i * 17 % 27) * sqrt(k))
		if front:
			at.y += 23 * spread
			radius *= 0.79
		var alpha := (0.3 if front else 0.78) * smoothstep(0, 0.093, k) * (1 - smoothstep(0.36, 1, k))
		var light := 1 - smoothstep(0.02, 0.28, age)
		var tint := Color(1 + 0.64 * light, 0.95 + 0.48 * light, 0.94 + 0.35 * light, alpha)
		_dust(canvas, at, i, Vector2(2.3, 1.96) * radius, tint)


func _stones(canvas: Node2D, t: float, front: bool) -> void:
	var light := 1 - smoothstep(0.02, 0.27, t)
	for i in 32:
		var ray := Vector2.from_angle(deg_to_rad(i * 137.51 + 10))
		if front != (ray.y > 0.06):
			continue
		var age := t - (i * 7 + 6) % 13 * 0.003
		var duration := 0.34 + 0.012 * ((i * 53 + 17) % 60)
		var alpha := 1 - smoothstep(duration * 1.2, duration * 1.28 + 0.18, age)
		if age < 0 or alpha < 0.01:
			continue
		var peak := 19 + duration * duration * (82 + (i % 5) * 12)
		var k := minf(1, age / duration)
		var radius := 1.52 + (i * 53 + 13) % 37 * 0.1
		var h := peak * 4 * k * (1 - k)
		var travel := k + 0.39 * k * (1 - k)
		if age > duration:
			var bounce := minf(1, (age / duration - 1) * 3.8)
			h = peak * 0.093 * 4 * bounce * (1 - bounce)
			travel = 1 + bounce * 0.165
		var at := center + ray * Vector2(1, 0.64) * (12 + (48 + i * 47 % 100) * travel)
		if not front or age > 0.28:
			var w := radius * (1.14 - 0.36 * k)
			canvas.draw_rect(Rect2(at - Vector2(w, w * 0.5), Vector2(2 * w, w * 0.8)), Color("#0a0c18", alpha * 0.45))
		var angle := i * 1.38 + minf(age, duration * 1.24) * (8 + i % 5) * (1 - 2 * (i % 2))
		canvas.draw_set_transform(at + Vector2.UP * h, angle)
		var tint := Color(1 + 0.94 * light, 1 + 0.65 * light, 1 + 0.30 * light, alpha)
		_sprite(canvas, Vector2.ZERO, STONE, Vector2(2.3, 1.36 + 0.30 * (i % 4)) * radius, tint)
	canvas.draw_set_transform(Vector2.ZERO)


func _debris(canvas: Node2D, t: float, front: bool) -> void:
	if t < 0.91:
		_clouds(canvas, t, front)
	_stones(canvas, t, front)
	if t > 0.63:
		return
	for i in 65:
		var ray := Vector2.from_angle(deg_to_rad(i * 137.51 + 16))
		var k := t / (0.22 + 0.013 * (i * 7 % 32))
		if k > 1 or front != (ray.y > -0.15):
			continue
		var at := center + ray * Vector2(1, 0.74) * (7 + (i * 61 % 108 + 56) * k * (2 - k))
		at.y -= (14 + i * 19 % 68) * k * (2 - 1.27 * k)
		var alpha := 1 - smoothstep(0.49, 1, k)
		if i % 5 == 0:
			_halo(canvas, at, 8, Color("#ffad54"), alpha * 0.67)
		if k < 0.48:
			var dir := (ray * Vector2(1, 0.68) + Vector2.UP * 0.38).normalized()
			_spark(canvas, at, dir, (0.5 - k) * (12 + i % 9), 0.8 + i % 2 * 0.3, Color("#ffdd91", alpha))
		_square(canvas, at, 1 + i % 3 * 0.73, Color("#fff3c8", alpha))


func hit(feet: Vector2) -> void:
	_hits.append(feet + Vector2.UP * 26)


func draw_slash(canvas: Node2D, age: float) -> void:
	if age + 0.000001 < CONTACT:
		return
	var t := maxf(0, age - CONTACT)
	if t < 1.6:
		_debris(canvas, t, true)
	var frame := roundi(t * 100)
	if frame < 24:
		var cell := Vector2(frame % 6, floorf(frame / 6.0))
		var at := center - Vector2(104, 103) * 1.6
		canvas.draw_texture_rect_region(_sheet, Rect2(at, FRAME * 1.6), Rect2(cell * FRAME, FRAME))
	if t < 0.055:
		var flash := 1 - smoothstep(0.003, 0.055, t)
		var pivot := center + Vector2(12 * _face, 1)
		_halo(canvas, center, 87, Color("#fff5b2"), flash * 0.64)
		_halo(canvas, center, 164, Color("#ffeaaa"), flash * 0.30)
		_spark(canvas, pivot, Vector2.RIGHT, 76 * flash, 2, Color("#fffcef", flash))
		_spark(canvas, pivot, Vector2.from_angle(deg_to_rad(97)), 42 * flash, 2.4, Color("#fffbe7", flash))
		var visible := canvas.get_global_transform_with_canvas().affine_inverse() * canvas.get_viewport_rect()
		canvas.draw_rect(visible, Color("#ffdda3", 0.088 * flash))
	if t < 0.2:
		var fade := 0.56 * (1 - smoothstep(0.04, 0.2, t))
		for at in _hits:
			_halo(canvas, at, 28 * fade, Color("#ffebac"), 0.60 * fade)
			for i in 8:
				var ray := Vector2.from_angle(deg_to_rad(45 * i + 22))
				_spark(canvas, at + ray * (4 + 32 * (1 - fade)), ray, 6 * fade, 1.4, Color("#fff6b9", fade))
