extends RefCounted

const Volley := preload("res://scripts/field_slime_volley.gd")
const SKILL_GAP := 2.0
const FIRST_DELAY := 0.6
const RANGE_PX := 360.0
const COOLDOWN := 6.0
const TAKEOFF := 0.4
const IMPACT := 1.25
const RADIUS := 110.0
const HEIGHT := 160.0
const FOLLOW_UP := 0.4
const RECOVERY := 0.7
const DOUBLE_RECOVERY := 1.2

enum Phase { READY, JUMP, LANDED, VOLLEY }
var volley := Volley.new()
var next_skill := INF
var last_skill := Phase.READY
var streak := 0
var volley_ready := 0.0
var phase := Phase.READY
var leap_ready := 0.0
var origin := Vector2.ZERO
var target := Vector2.ZERO
var started := -INF
var double_jump := false
var follow_up := false
var impact_at := -INF
var impact_center := Vector2.ZERO

static var jelly: Texture2D
static var crown: Texture2D
static var dust: Texture2D


func _init(frame: Texture2D) -> void:
	if jelly == null:
		_split_sprite(frame)
		_make_dust()


func active() -> bool:
	return phase != Phase.READY


func leaping() -> bool:
	return phase == Phase.JUMP or phase == Phase.LANDED


func try_skill(at: Vector2, player: Vector2, now: float, half_hp: bool) -> bool:
	if active() or now < next_skill:
		return false
	var distance := at.distance_to(player)
	var can_jump := now >= leap_ready and distance <= RANGE_PX
	var can_fire := now >= volley_ready and distance >= Volley.MIN_RANGE and distance <= Volley.RANGE_PX
	if not can_jump and not can_fire:
		return false
	var fire := can_fire
	if can_jump and can_fire:
		# Prevent a third repeat when the other skill is also available.
		fire = last_skill == Phase.JUMP if streak >= 2 else randf() < 0.5
	if fire:
		phase = Phase.VOLLEY
		volley.begin(at, player, now)
		volley_ready = now + Volley.LAST_SHOT + Volley.COOLDOWN
		next_skill = now + Volley.LAST_SHOT + SKILL_GAP
	else:
		begin(at, player, now, half_hp)
	streak = streak + 1 if last_skill == phase else 1
	last_skill = phase
	return true


func advance_volley(goal: Vector2, now: float, field: Control = null) -> Array[Dictionary]:
	var hits := volley.advance(goal, now, field)
	# Stay planted until even the last shot would have travelled its full range.
	if now >= volley.started + Volley.LAST_SHOT + Volley.LIFETIME:
		volley.targets.clear()
		phase = Phase.READY
	return hits


func airborne(now: float) -> bool:
	return phase == Phase.JUMP and now - started >= TAKEOFF


func begin(at: Vector2, aim: Vector2, now: float, twice: bool) -> void:
	double_jump = twice
	follow_up = twice
	_jump(at, aim, now)


func _jump(at: Vector2, aim: Vector2, now: float) -> void:
	origin = at
	target = aim
	started = now
	phase = Phase.JUMP


# Return true exactly once per touchdown, even when a long frame skips the apex.
func advance(enemy: Dictionary, player: Vector2, now: float) -> bool:
	if phase == Phase.JUMP:
		var elapsed := now - started
		enemy.at = origin.lerp(target, clampf((elapsed - TAKEOFF) / (IMPACT - TAKEOFF), 0, 1))
		if elapsed >= IMPACT:
			enemy.at = target
			impact_center = target
			impact_at = now
			phase = Phase.LANDED
			leap_ready = now + COOLDOWN
			next_skill = now + SKILL_GAP
			return true
	elif phase == Phase.LANDED:
		var since := now - impact_at
		if follow_up:
			if since >= FOLLOW_UP:
				follow_up = false
				_jump(enemy.at, player, now)
		elif since >= (DOUBLE_RECOVERY if double_jump else RECOVERY):
			phase = Phase.READY
	return false


func shake(now: float) -> Vector2:
	var age := now - impact_at
	if age < 0 or age >= 0.2:
		return Vector2.ZERO
	return (Vector2(4 * cos(age * 155), 5 * sin(age * 134)) * pow(1 - age / 0.2, 2)).round()


# Frame 1 includes a shadow and a crown. Keep the base sprite intact for normal movement.
static func _split_sprite(frame: Texture2D) -> void:
	var image := frame.get_image().get_region(Rect2i(0, 0, 50, 40))
	var hat := image.get_region(Rect2i(13, 2, 22, 14))
	for x in [0, 1, 20, 21]:
		hat.fill_rect(Rect2i(x, 12, 1, 2), Color.TRANSPARENT)
	crown = ImageTexture.create_from_image(hat)
	image.fill_rect(Rect2i(13, 0, 22, 8), Color.TRANSPARENT)
	image.fill_rect(Rect2i(13, 8, 22, 2), image.get_pixel(35, 8))
	image.fill_rect(Rect2i(13, 10, 22, 6), image.get_pixel(35, 10))
	image.fill_rect(Rect2i(14, 14, 21, 2), image.get_pixel(14, 16))
	for y in range(30, 40):
		for x in [1, 2, 46, 47]:
			image.set_pixel(x, y, Color.TRANSPARENT)
	jelly = ImageTexture.create_from_image(image)


static func _make_dust() -> void:
	var atlas := Image.create(192, 32, false, Image.FORMAT_RGBA8)
	for i in 4:
		for j in 3:
			var c := Vector2i(i * 48 + 24 + (j - 1) * 10, 16 + roundi(3 * sin(j + i)))
			var r := roundi(10 + 3 * cos(j * 2 + i))
			for layer in 3:
				var w := r - layer
				var h := roundi(r * (0.8 - layer * 0.12))
				var color: Color = [Color("#92673f"), Color("#d8b377"), Color("#fff0bf")][layer]
				for y in range(-h, h):
					var half := roundi(w * sqrt(1.0 - pow(float(y) / h, 2)))
					atlas.fill_rect(Rect2i(c.x - half, c.y + y + 2 - layer * 3, 2 * half, 1), color)
	dust = ImageTexture.create_from_image(atlas)


func _rise(now: float) -> float:
	var k := clampf((now - started - TAKEOFF) / (IMPACT - TAKEOFF), 0, 1)
	return HEIGHT * 4 * k * (1 - k)


# x/y = body stretch, z = crown offset in screen pixels.
func _pose(now: float) -> Vector3:
	var t := now - started
	if phase == Phase.LANDED:
		var age := now - impact_at
		var squash := smoothstep(0, 0.055, age)
		var bounce := clampf((age - 0.055) / 0.22, 0, 1)
		var settle := smoothstep(0, 1, bounce)
		var wobble := 0.055 * sin(33 * (age - 0.275)) * exp(-6 * (age - 0.275)) if age > 0.275 else 0.0
		var sx := lerpf(0.9, 1.4, squash) - 0.4 * settle - 0.125 * sin(PI * bounce) + wobble
		var sy := lerpf(1.14, 0.6, squash) + 0.4 * settle + 0.15 * sin(PI * bounce) - wobble
		var lift := 9 * (1 - squash) + 18 * sin(PI * clampf(age / 0.235, 0, 1))
		lift += 6 * sin(PI * clampf((age - 0.235) / 0.16, 0, 1))
		return Vector3(sx, sy, -lift)
	if t < TAKEOFF:
		var k := smoothstep(0, 0.33, t)
		return Vector3(1 + 0.25 * k, 1 - 0.3 * k, 0)
	if t < 0.6:
		return Vector3(1.25, 0.7, 0).lerp(Vector3(0.8, 1.3, 0), smoothstep(TAKEOFF, 0.55, t))
	var relax := smoothstep(0.6, 0.79, t)
	var down := smoothstep(1.1, IMPACT, t)
	return Vector3(0.8 + 0.2 * relax - 0.1 * down, 1.3 - 0.3 * relax + 0.14 * down, -7 * down)


func bounds(at: Vector2, now: float) -> Rect2:
	var pose := _pose(now)
	var width := roundf(43 * pose.x) * 2
	var height := roundf(40 * pose.y) * 2
	var top := maxf(height * 0.8, roundf(height * 0.6 + 28 - pose.z))
	return Rect2(at - Vector2(width / 2, 12 + _rise(now) + top), Vector2(width, top))


func draw_body(canvas: Node2D, at: Vector2, now: float, tint: Color) -> void:
	var pose := _pose(now)
	var size := Vector2(50 * pose.x, 40 * pose.y).round() * 2
	var foot := at - Vector2(0, 12 + roundf(_rise(now)))
	if phase == Phase.JUMP and now - started > 1.08:
		for side in [-1, 1]:
			for i in 3:
				var offset := Vector2(side * (44 + 7 * i), -84 + i * 12)
				canvas.draw_rect(Rect2(foot + offset, Vector2(2, 18 + i * 5)), Color("#fff9d3a0"))
	canvas.draw_texture_rect(jelly, Rect2(foot - size * Vector2(0.5, 1), size), false, tint)
	canvas.draw_texture_rect(crown, Rect2(foot + Vector2(-24, roundf(-size.y * 0.6 - 28 + pose.z)), Vector2(44, 28)), false, tint)


func draw_ground(canvas: Node2D, at: Vector2, now: float) -> void:
	var elapsed := now - started
	if phase == Phase.JUMP:
		var p := clampf(elapsed / IMPACT, 0, 1)
		canvas.draw_circle(target, RADIUS, Color("#8c241f4d"))
		canvas.draw_circle(target, RADIUS * p, Color("#ff493d64"))
		canvas.draw_circle(target, RADIUS * p, Color("#ff9b77"), false, 2)
		canvas.draw_circle(target, RADIUS, Color("#6c1b27"), false, 8)
		canvas.draw_circle(target, RADIUS, Color("#ff584d"), false, 4)
		if p > 0:
			canvas.draw_arc(target, RADIUS, -PI / 2, TAU * p - PI / 2, 100, Color("#fff2bd"), 4)
		for i in 4:
			canvas.draw_set_transform(target, i * PI / 2)
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(-8, -121), Vector2(8, -121), Vector2(0, -112)]), Color("#fff2bd"))
		canvas.draw_set_transform(Vector2.ZERO)
	var age := now - impact_at
	if age < 0.76:
		_shock(canvas, age)
		_particles(canvas, age, false)
	if leaping():
		var weight := 1.0 - _rise(now) / HEIGHT * 0.38
		canvas.draw_set_transform(at.round() - Vector2(0, 6), 0, Vector2(47, 12) * weight)
		canvas.draw_circle(Vector2.ZERO, 1, Color(0.08, 0.14, 0.12, 0.44 * weight))
		canvas.draw_set_transform(Vector2.ZERO)
		var u := (elapsed - TAKEOFF) / 0.46
		if u >= 0 and u < 1:
			for side in [-1, 1]:
				_puff(canvas, origin + Vector2(side * (38 + 51 * u), -4), u, side + 1, 0.84)


func draw_front(canvas: Node2D, now: float) -> void:
	if now - impact_at < 0.76:
		_particles(canvas, now - impact_at, true)


func _shock(canvas: Node2D, age: float) -> void:
	if age < 0.34:
		var p := age / 0.34
		var r := RADIUS * (1.0 - pow(1 - p, 2.5))
		canvas.draw_circle(impact_center, RADIUS, Color(1, 0.85, 0.63, 0.55 * (1 - minf(age / 0.13, 1))))
		canvas.draw_circle(impact_center, RADIUS, Color(1, 0.97, 0.75, 1 - minf(age / 0.2, 1)), false, 5)
		if r > 6:
			canvas.draw_circle(impact_center, r, Color(1, 0.93, 0.74, 1 - p * p), false, 11 - 9 * p)
			canvas.draw_circle(impact_center, r * 0.82, Color(1, 0.98, 0.84, 1 - p), false, 3)
	var color := Color(0.41, 0.28, 0.18, 0.6 * (1 - smoothstep(0.26, 0.72, age)))
	for j in 9:
		var previous := Vector2.ZERO
		for k in 5:
			var ray := Vector2.from_angle(j * 2.4 + 0.4 * sin(k * 12 + j * 7))
			var point := impact_center + (ray * (25 + 13 * k + 7 * sin(j))).round()
			if k > 0:
				canvas.draw_line(previous, point, color, 3)
			previous = point


func _puff(canvas: Node2D, at: Vector2, u: float, index: int, scale: float) -> void:
	var r := roundf(scale * (4 + 10 * sin(u * PI)) * (1 - 0.48 * u))
	var ext := Vector2(roundf(9 * scale + r), r + 2)
	var rect := Rect2(at.round() - ext - Vector2(0, roundf(8 * u * scale)), ext * 2)
	canvas.draw_texture_rect_region(dust, rect, Rect2(48 * (index % 4), 0, 48, 32), Color(1, 1, 1, 0.9 * (1 - u * u)))


func _particles(canvas: Node2D, t: float, front: bool) -> void:
	# Nine jelly drops, 25 earth fragments and 16 dust clumps, with no per-particle nodes.
	for j in 34:
		var ray := Vector2.from_angle(j * 2.4)
		if (ray.y > 0) != front:
			continue
		var u := t / (0.33 + 0.08 * (j % 5))
		if u >= 1:
			continue
		var at := impact_center + ray * (23 + u * (72 + 18 * sin(j * 7))) * Vector2(1, 0.76)
		at.y -= (18 + 8 * (j % 6)) * 4 * u * (1 - u)
		var r := 2 * (1 + j % 3)
		var col := Color("#397183") if j % 4 == 0 else Color("#7c5738")
		var high := Color("#b1ecf7") if j % 4 == 0 else Color("#ffc985")
		col.a = 1.0 - pow(u, 5)
		high.a = col.a
		canvas.draw_rect(Rect2(at.round(), Vector2(r, r)), col)
		canvas.draw_rect(Rect2(at.round() - Vector2(0, 2), Vector2(r, 2)), high)
	for i in 16:
		var ray := Vector2.from_angle((i + 0.3) * PI / 8)
		if (ray.y > 0) != front:
			continue
		var u := (t - 0.025 * (i % 3)) / (0.46 + 0.08 * (i % 4))
		if u > 0 and u < 1:
			var at := impact_center + ray * (39 + (62 + 12 * sin(23 * i)) * (1 - pow(1 - u, 3))) * Vector2(1, 0.65)
			_puff(canvas, at, u, i, 0.8 + 0.24 * cos(i * 7))
