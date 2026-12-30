extends RefCounted

const ATLAS := "res://assets/effects/black_lightning.png"

const Humanoid := preload("res://scripts/field_humanoid.gd")
const Weapon := preload("res://scripts/field_weapon.gd")
const Preview := preload("res://scripts/adventurer_preview.gd")
const WARN := 1.32
const REACH := 75.0
const FADE_END := 0.74

# Seven lightning frames above a strip of pre-baked radial textures.
const CELL := Vector2(116, 354)
const RIM := Rect2(0, 354, 196, 196)
const CORE := Rect2(196, 354, 196, 196)
const SPOT := Rect2(392, 354, 196, 196)
const GLOW := Rect2(588, 354, 128, 128)
const VIOLET := Color("#7c36ff")
const ORCHID := Color("#be70ff")
const ICE := Color("#fcf7ff")
const LILAC := Color("#c39aff")
const DANGER := Color("#f53b45")

# The expanding edge and the longer-lived core are sampled independently at 30 fps.
const WAVE_SIZE := [0.335, 0.616, 0.816, 0.938, 0.990, 0.997, 1.0]
const WAVE_ALPHA := [0.35, 0.72, 1.0, 0.87, 0.60, 0.36, 0.19, 0.08, 0.03, 0.0]
const CORE_ALPHA := [0.90, 0.96, 1.0, 1.0, 0.99, 0.99, 1.0, 1.0, 1.0, 0.995, 0.985, 0.977, 0.96, 0.91, 0.78, 0.63, 0.42, 0.21, 0.0]

var _sheet: Texture2D = load(ATLAS)


func _sample(values: Array, t: float) -> float:
	var frame := minf(t * 30, values.size() - 1)
	var low := floori(frame)
	return lerpf(values[low], values[mini(low + 1, values.size() - 1)], frame - low)


# The particles depend only on the bolt index and its local time, never the battle RNG.
func _noise(n: int) -> float:
	return fposmod(sin(n * 276.731 + 8.149) * 44512.371, 1.0)


func _layer(canvas: Node2D, at: Vector2, region: Rect2, radius: Vector2, tint: Color) -> void:
	if tint.a > 0.002:
		canvas.draw_texture_rect_region(_sheet, Rect2(at - radius, radius * 2), region, tint)


func _halo(canvas: Node2D, at: Vector2, radius: float, color: Color, alpha: float) -> void:
	_layer(canvas, at, GLOW, Vector2.ONE * radius, Color(color, alpha))


func _spark(canvas: Node2D, at: Vector2, ray: Vector2, radius: float, width: float, color: Color) -> void:
	var side := ray.orthogonal() * width
	var tip := ray * radius
	canvas.draw_colored_polygon(PackedVector2Array([at - tip, at + side, at + tip, at - side]), color)


func _square(canvas: Node2D, at: Vector2, width: float, color: Color) -> void:
	var size := Vector2.ONE * maxf(1, roundf(width))
	canvas.draw_rect(Rect2((at - size * 0.5).round(), size), color)


# Both layers use t relative to this bolt's single impact, not the start of the spell.
func draw_ground(canvas: Node2D, center: Vector2, t: float, index: int) -> void:
	if t >= -0.000001:
		if t < 0.60:
			_impact(canvas, center, maxf(t, 0), index)
		return
	if t < -WARN - 0.000001:
		return
	var age := t + WARN
	var alpha := smoothstep(-0.024, 0.078, age)
	var radius := REACH * clampf(age / WARN, 0, 1)
	canvas.draw_circle(center, REACH, Color(DANGER, 0.245 * alpha))
	if radius > 0.2:
		canvas.draw_circle(center, radius, Color(DANGER, 0.147 * alpha))
	if radius > 2 and radius < REACH * 0.99:
		canvas.draw_arc(center, radius, 0, TAU, 100, Color("#ffd29c", 0.94 * alpha), 1.45)
	canvas.draw_arc(center, REACH, 0, TAU, 112, Color("#51172a", alpha), 3.8)
	canvas.draw_arc(center, REACH, 0, TAU, 112, Color("#ff7051", alpha), 2)
	for i in 24:
		var ray := Vector2.from_angle(TAU * i / 24)
		_spark(canvas, center + ray * REACH, ray, 4.25 if i % 3 == 0 else 2.15, 1.3, Color("#ffe1a5", alpha))
		if i % 6 == 0:
			canvas.draw_line(center + ray * 5, center + ray * 11, Color("#ffbd8a", alpha * 0.83), 1.55)
	canvas.draw_arc(center, 7.5, 0, TAU, 30, Color("#ffe0c9", alpha * 0.68), 1)


func _impact(canvas: Node2D, at: Vector2, t: float, index: int) -> void:
	if t < 0.30:
		var wave := REACH * _sample(WAVE_SIZE, t)
		var shine := _sample(WAVE_ALPHA, t)
		var tone := minf(1, 0.49 + shine * 0.56)
		_layer(canvas, at, RIM, Vector2(1, 0.62) * wave * 1.03, Color(tone, 0.8 * tone + 0.2, 1, shine))
	var alpha := _sample(CORE_ALPHA, t)
	var tail := smoothstep(0.315, 0.575, t)
	var core := REACH * (0.52 + 0.11 * smoothstep(0, 0.055, t) + 0.021 * sin(t * 41))
	_layer(canvas, at, SPOT, Vector2(0.74, 0.459) * REACH * 1.03, Color(Color.WHITE, alpha * (0.58 - 0.18 * tail)))
	_layer(canvas, at, CORE, Vector2(1, 0.613) * core * 1.03, Color(Color.WHITE, alpha * (1 - tail * 0.95)))
	_layer(canvas, at, SPOT, Vector2(1.03, 0.67) * core * 1.03, Color(Color.WHITE, alpha * tail))
	var hot := 1 - smoothstep(0.23, 0.43, t)
	_layer(canvas, at + Vector2.UP * 2.6, SPOT, Vector2(0.26, 0.231) * REACH * 1.03, Color(Color.WHITE, hot * 0.58))
	for i in 4:
		var k := index * 293 + i * 27
		var phase := (t - 0.02 * _noise(k + 22)) / (0.415 + 0.157 * _noise(k + 9))
		if phase < 0 or phase >= 1:
			continue
		var ray := Vector2.from_angle(TAU * i * 0.25 + 0.16 + _noise(k + 47) * 0.6)
		var distance := REACH * (0.065 + (0.62 + _noise(k + 16) * 0.35) * (1 - pow(1 - phase, 2)))
		var point := at + ray * Vector2(1, 0.62) * distance
		var burn := smoothstep(0, 0.08, phase) * (1 - smoothstep(0.66, 1, phase))
		_halo(canvas, point, 8.3, Color("#ff9a5a"), 0.48 * burn)
		_spark(canvas, point, ray, 2.67, 1.08, Color("#fff2b0", burn))


func _bolt(canvas: Node2D, at: Vector2, t: float, index: int) -> void:
	# A brief descending leader and two return strokes share the same foot point.
	var frame := 0
	var opacity := 1.0
	var height := CELL.y
	if t < 0:
		opacity = smoothstep(-0.04, 0, t)
		height = roundf(CELL.y * clampf(1 + t / 0.036, 0, 1))
	elif t < 0.068:
		opacity = 1 - smoothstep(0.031, 0.068, t)
	elif t < 0.154:
		frame = 1
		opacity = smoothstep(0.068, 0.089, t)
	elif t < 0.185:
		frame = 2
	elif t < 0.241:
		frame = 3
		opacity = 1 - smoothstep(0.205, 0.241, t)
	elif t < 0.300:
		frame = 4
		opacity = smoothstep(0.241, 0.265, t)
	elif t < 0.336:
		frame = 5
		opacity = 0.92
	else:
		frame = 6
		opacity = 1 - smoothstep(0.35, 0.438, t)
	if opacity < 0.012 or height < 1:
		return
	var side := 1 if index % 3 == 0 or index % 5 == 2 else -1
	var stretch := Vector2(side * (1.33 + 0.23 * _noise(index + 84)), 1.48 + 0.08 * _noise(index + 22))
	canvas.draw_set_transform(at.round(), 0, stretch)
	var region := Rect2(CELL.x * frame, 0, CELL.x, height)
	canvas.draw_texture_rect_region(_sheet, Rect2(-CELL.x * 0.5, -CELL.y, CELL.x, height), region, Color(Color.WHITE, opacity))
	canvas.draw_set_transform(Vector2.ZERO)


func draw_front(canvas: Node2D, center: Vector2, t: float, index: int) -> void:
	if t < -0.04 or t >= FADE_END:
		return
	if t < 0.438:
		_bolt(canvas, center, t, index)
	if t >= 0 and t < 0.38:
		var pulse := (1 - smoothstep(0.257, 0.38, t)) * (0.58 + 0.20 * cos(t * 40))
		_layer(canvas, center, SPOT, Vector2(13, 8) * 1.03, Color(Color.WHITE, pulse))
		_halo(canvas, center + Vector2.UP * 4, 11, Color("#e8d6ff"), 0.53 * pulse)
		_square(canvas, center, 2.6, Color(Color.WHITE, pulse))
	if t < 0.145:
		return
	for i in 25:
		var k := 191 * index + 13 * i
		var delay := 0.148 + 0.235 * _noise(k + 7)
		var phase := (t - delay) / (0.21 + 0.15 * _noise(k + 10))
		if phase < 0 or phase >= 1:
			continue
		var rise := 16 + pow(_noise(k + 29), 1.5) * 302
		var drift := 2 * _noise(k + 19) - 1
		var offset := Vector2((_noise(k + 25) - 0.5) * 35, -rise)
		offset += Vector2(drift * (37 - 12 * phase), -29 - 55 * _noise(k + 35)) * phase
		var at := center + offset
		var alpha := smoothstep(0, 0.09, phase) * (1 - smoothstep(0.23, 1, phase))
		var size := 1.8 + 2.8 * _noise(k + 72)
		_halo(canvas, at, size * 3.25, VIOLET, 0.62 * alpha)
		if i % 5 == 0:
			var ray := Vector2.from_angle(_noise(k) * TAU + 1.8 * phase)
			var side := Vector2(-ray.y, ray.x)
			var s := size * (1 - 0.67 * phase)
			var points := PackedVector2Array([
				(at - ray * 2 * s - side * 0.66 * s).round(), (at + ray * 0.1 * s).round(),
				(at - ray * 0.68 * s + side * 0.78 * s).round(), (at + ray * 1.3 * s + side * 1.59 * s).round()])
			canvas.draw_polyline(points, Color(ORCHID, 0.68 * alpha), 2.9)
			canvas.draw_polyline(points, Color(ICE, alpha), 1.4)
		else:
			_halo(canvas, at, size * 1.7, ORCHID, 0.74 * alpha)
			_square(canvas, at, size * (1 - phase * 0.75), Color(ICE, 0.92 * alpha))


func _charge(canvas: Node2D, at: Vector2, age: float, strength: float) -> void:
	if strength <= 0:
		return
	_halo(canvas, at + Vector2.UP * 27, 64, Color("#7d3dff"), 0.35 * strength)
	for i in 24:
		var phase := fposmod(i * 0.618 + age * 1.42, 1)
		var ray := Vector2.from_angle(deg_to_rad(i * 137.5 + (age - WARN) * 110))
		var point := at + ray * Vector2(32, 12) + Vector2.UP * phase * 78
		var shine := sin(phase * PI) * strength
		_square(canvas, point, 2 + i % 3, Color(LILAC, 0.94 * shine))
		if i % 6 == 0:
			_halo(canvas, point, 10, LILAC, shine * 0.6)
			_spark(canvas, point, Vector2.UP, 5, 0.8, Color(LILAC, shine))
			_spark(canvas, point, Vector2.RIGHT, 3.65, 0.7, Color(Color.WHITE, shine))


# One sword gesture releases the first bolt. Later bolts fall independently.
func draw_body(canvas: Node2D, actor: Dictionary, age: float, _last_impact: float, tint: Color) -> void:
	var knight: Humanoid = actor.humanoid
	var at: Vector2 = actor.at
	var t := age - WARN
	if t >= 0.50:
		knight.draw(canvas, at, tint)
		return
	var face := knight.facing
	var ready := smoothstep(0, 0.39, age) * (1 - smoothstep(0.19, 0.5, t))
	var strength := ready * (1 - smoothstep(-0.14, 0.1, t))
	_charge(canvas, at, age, strength)
	var swing := smoothstep(-0.146, 0.037, t)
	var release := smoothstep(0.17, 0.5, t)
	var angle := lerpf(lerpf(-90, -94, smoothstep(0, 0.5, age)), 33, swing)
	angle = lerpf(angle, -90, release)
	var lean := Vector2(1.5 * ready - 4.5 * (swing - release), 1.1 * strength + 2 * (swing - release)).round()
	var ray := Vector2.from_angle(deg_to_rad(angle)) * Vector2(face, 1)
	var center := knight.center(at)
	var grip := center + Vector2(19 * face, -4).lerp(ray * 14 + Vector2(5 * face, -5), ready)
	grip.y -= 6 * (1 - swing + release) * ready
	var equipment := knight.sprite()
	var sword := Game.texture(Preview.ROOT + equipment.path + ".png")
	if t > -0.128 and t < 0.145:
		var power := (1 - smoothstep(0, 0.145, t)) * smoothstep(-0.128, -0.039, t)
		var length := Weapon.blade_length(sword, equipment) * Weapon.SCALE
		canvas.draw_set_transform(center + Vector2(7 * face, -7), 0, Vector2(face, 1))
		for i in 6:
			var start := deg_to_rad(angle - swing * (84 - i * 7))
			var color := Color(LILAC if i > 0 else Color.WHITE, power * pow(0.65, i))
			canvas.draw_arc(Vector2.ZERO, length + 17 - i * 4, start, deg_to_rad(angle), 48, color, 3.4)
		canvas.draw_set_transform(Vector2.ZERO)
	var pulse := smoothstep(-0.25, -0.025, t) * (1 - smoothstep(0.02, 0.2, t))
	canvas.draw_set_transform(at.round(), 0, Vector2(-face, 1) * Weapon.SCALE)
	knight._draw_body(canvas, tint * Color(1 + pulse * 0.5, 1 + pulse * 0.48, 1 + pulse * 0.4), lean)
	var rect := Weapon.held_rect(sword, equipment)
	rect.position += Preview.weapon_art_offset(equipment)
	canvas.draw_set_transform(grip.round(), ray.angle() + PI * 0.5, Vector2(face, 1) * Weapon.SCALE)
	canvas.draw_texture_rect(sword, rect, false, tint)
	var palm := Preview.field_palm(sword, equipment)
	var hand := knight.grip_hand(equipment)
	Preview.draw_centered(canvas, hand, palm, false, tint)
	Preview.draw_centered(canvas, hand, palm + Preview.support_offset(equipment), false, tint)
	canvas.draw_set_transform(Vector2.ZERO)
