extends RefCounted
const Humanoid := preload("res://scripts/field_humanoid.gd")
const W := preload("res://scripts/field_weapon.gd")
const P := preload("res://scripts/adventurer_preview.gd")
const ActionFx := preload("res://scripts/field_action_fx.gd")
const WARNING := 0.8
const REACH := 170.0
const FINAL_REACH := 150.0
const HALF_ANGLE := 0.76
var h: Humanoid
var view: Node2D
var weapon: Dictionary
var art: Texture2D
var swing: W.Swing
var blade: float
var idle: Vector2
var dust := ActionFx.new()
var side: int
var feet: Vector2
var tint: Color
var dirs: Array[float] = []
var cut_dir: Vector2


func _init(actor: Humanoid) -> void:
	h = actor
	side = h.facing
	weapon = h.sprite()
	art = Game.texture(P.ROOT + weapon.path + ".png")
	blade = W.blade_length(art, weapon)
	idle = (P.preview_weapon_center(weapon) + P.palm_offset(weapon) - P.FEET) * Vector2(-2, 2)
	swing = W.basic_swing(weapon, .6)


func unit(a: float, b: float, v: float) -> float:
	return clampf((v - a) / (b - a), 0, 1)


func ramp(a: float, b: float, v: float) -> float:
	return smoothstep(a, b, v)


func ground(
	canvas: Node2D, origins: Array[Vector2], aims: Array[Vector2], age: float, interval: float, last: float
) -> void:
	view = canvas
	if age < 0:
		warning(origins[0], aims[0], age + WARNING, REACH, false)
	if aims.size() == 4:
		if age < last:
			warning(origins[3], aims[3], age - last + WARNING, FINAL_REACH, true)
		else:
			earth_fan(age - last, origins[3], aims[3].angle())
	for i in mini(3, origins.size()):
		var elapsed := age - i * interval
		if elapsed >= 0 and elapsed < ActionFx.DUST_LIFE:
			dust.dash_direction = aims[i]
			dust._draw_dust(canvas, origins[i], elapsed, i)


func warning(center: Vector2, ray: Vector2, age: float, reach: float, final: bool) -> void:
	var u := clampf(age / WARNING, 0., 1.)
	var alpha := unit(0, .045, age)
	if final:
		alpha *= 1 - ramp(WARNING - .045, WARNING, age)
	var pts = tell_shape(center, reach, HALF_ANGLE, ray.angle())
	view.draw_colored_polygon(pts, Color("#a51e25" if final else "#861c21", .35 * alpha))
	if u > .04:
		var inner = tell_shape(center, reach * u, HALF_ANGLE, ray.angle())
		view.draw_colored_polygon(inner, Color("#ff4325", .39 * alpha))
		if not final:
			view.draw_polyline(inner.slice(1, inner.size() - 1), Color("#ffb499", .77 * alpha), 2)
	if not final:
		view.draw_polyline(pts, Color("#761f22", .79 * alpha), 5)
		view.draw_polyline(pts, Color("#ff6658", alpha), 2)


# Draw in right-facing coordinates and mirror the weapon and the trail together.
func draw(
	canvas: Node2D, at: Vector2, aims: Array[Vector2], age: float, interval: float, last: float, color: Color
) -> void:
	view = canvas
	feet = at.round()
	tint = color
	dirs.clear()
	for ray in aims:
		dirs.append((ray * Vector2(side, 1)).angle())
	if age >= .93:
		cut_dir = Vector2.from_angle(dirs[3])
		regular_finish(age - last)
	else:
		flurry(age, interval)


func poly(p, c):
	view.draw_colored_polygon(PackedVector2Array(p), c)


func rect(c, pos, w, he):
	view.draw_rect(Rect2((pos - Vector2(w, he) * 0.5).round(), Vector2(w, he)), c)


func tell_shape(center, rad, half_angle, angle):
	var pts = PackedVector2Array([center])
	for i in 43:
		pts.append(center + Vector2.from_angle(angle + half_angle * (i / 21.0 - 1)) * rad)
	pts.append(center)
	return pts


func star(at, r, c):
	if r < 1:
		return
	var a = []
	for i in 8:
		var d = Vector2.from_angle(i * PI / 4) * (r if i % 2 == 0 else r * .26)
		a.append(at + d * Vector2(0.86, 1.05))
	poly(a, c)
	rect(Color("#fffee4", c.a), at, round(r * 0.40), round(r * 0.40))


func earth_fan(age, start: Vector2, angle: float):
	if age < 0 or age > .54:
		return
	for i in range(-2, 3):
		var ray = Vector2.from_angle(angle + i * .344)
		var base = start + Vector2(0, 4)
		var local = age - .01 * abs(i)
		if local < 0:
			continue
		var reach = 147 - abs(i) * 4
		var progress = 1 - pow(1 - unit(0, .20, local), 2.4)
		var front = lerpf(40, reach, progress)
		var back = lerpf(40, reach, ramp(.042, .29, local))
		var norm = ray.orthogonal()
		if front > back + 2:
			var tip = base + ray * front
			var mid = base + ray * lerpf(back, front, .72)
			var end = base + ray * back
			var a = 1 - ramp(.13, .29, local)
			poly([end, mid + norm * 4, tip, mid - norm * 4], Color("#875235", .52 * a))
			poly([end, mid + norm * 2, tip, mid - norm * 2], Color("#ffdc97", .94 * a))
		for j in 3:
			var t = local - [.018, .064, .135][j]
			if t < 0 or t > .36:
				continue
			var p = unit(0, .36, t)
			var center = base + ray * ([72, 100, reach - 16][j] + 14 * ramp(0, .3, t))
			for k in range(-1, 2):
				var pos = (
					center + norm * (k * (3 + 5 * p)) - Vector2.DOWN * (sin(p * PI) * (5 + (i + j + k + 6) % 4))
				)
				var size = roundf((3.5 + j * 1.3 - abs(k)) * sin(pow(p, .65) * PI))
				if size < 1:
					continue
				rect(Color("#915d36", .78 * (1 - p)), pos + Vector2.DOWN * 2, 2 * size + 2, size * 1.6)
				rect(Color("#d6a565", .95 * (1 - p * p)), pos, 2 * size + 1, size * 1.5)
				rect(Color("#ffe1a3", .88 * (1 - p * p)), pos - Vector2(1, size * .5), size + 1, 2)


func torso(lean):
	view.draw_set_transform(feet.round(), 0, Vector2(-2 * side, 2))
	h._draw_body(view, tint, Vector2(-round(2 * lean), round(lean)))
	view.draw_set_transform(Vector2.ZERO)


func pose(hand, angle, lean, glow = 0.0, reverse = false):
	var transf = Transform2D(angle + PI / 2, Vector2(-2 if reverse else 2, 2), 0, hand)
	transf = Transform2D(Vector2(side, 0), Vector2(0, 1), feet.round()) * transf
	transf.origin = transf.origin.round()
	var behind = sin(angle) < -.55 and hand.y > -38
	if not behind:
		torso(lean)
	view.draw_set_transform_matrix(transf)
	view.draw_texture_rect(art, W.held_rect(art, weapon), false, tint)
	P.draw_centered(view, h.hand, Vector2.ZERO, false, tint)
	P.draw_centered(view, h.hand, P.support_offset(weapon), false, tint)
	view.draw_set_transform(Vector2.ZERO)
	if glow > 0:
		star(transf * Vector2(2, -20), glow * 12, Color("#ffdf81"))
	if behind:
		torso(lean)


func edge_point(i, u):
	var ray: Vector2
	var hand: Vector2
	var turn = 1 if i != 1 else -1
	if i < 3:
		var a = turn * lerpf(-1.48, 1.48, u) + dirs[i]
		if i == 0:
			a -= .48 * (1 - ramp(.015, .11, .072 + .152 * u))
		ray = Vector2.from_angle(a)
		hand = Vector2(13 + 7 * sin(PI * u), -24) + ray * 20
	else:
		var angle = W.Swing.rest_angle(cut_dir) + W.APPROACH_ANGLE + u * W.CUT_ANGLE
		ray = Vector2.from_angle(angle)
		hand = h.center(feet) - feet + Vector2(W.PRIMARY_GRIP_OUTSET * 2, 0) + ray * 22
	return feet + hand + ray * (2 * blade - 3) + Vector2(-ray.y, ray.x) * turn * 11


func ribbon(i, p, tail, f):
	if p - tail < .005 or f < .015:
		return
	var center = feet + Vector2(10, -23) if i < 3 else h.center(feet) + Vector2(2, 0)
	var points = []
	var outer = []
	var widths = []
	for j in 45:
		var u = float(j) / 44.
		var loc = edge_point(i, lerpf(tail, p, u))
		points.append(loc)
		outer.append((loc - center).normalized())
		widths.append(pow(maxf(0, sin(PI * u)), .72) * (.62 + .73 * u) * minf(1, 4 * (p - tail)))
	var base = 13 if i < 3 else 19
	if side < 0:
		view.draw_set_transform(Vector2(feet.x * 2, 0), 0, Vector2(-1, 1))
	for layer in [
		[.44, -1.06, "#f34c21", .65],
		[.35, -.77, "#fd6526", .97],
		[.29, -.48, "#ffb338", 1.0],
		[.21, -.13, "#fff4ac", 1.0],
		[.15, .035, "#ffffde", 1.0]
	]:
		var pts = PackedVector2Array()
		for j in 45:
			pts.append(points[j] + outer[j] * widths[j] * base * layer[0])
		for j in range(43, 0, -1):
			pts.append(points[j] + outer[j] * widths[j] * base * layer[1])
		view.draw_colored_polygon(pts, Color(layer[2], f * layer[3]))

	view.draw_set_transform(Vector2.ZERO)


func regular_finish(since_hit: float):
	# The heavy attack crosses its aim 0.1875s after it starts.
	var z = since_hit + 1.6
	var reset = ramp(.93, 1.235, z)
	if z < 1.044:
		ribbon(2, 1, ramp(.908, 1.044, z), 1 - ramp(.922, 1.044, z))
	if z < 1.235:
		var prev = Vector2(13, -24) + Vector2.from_angle(dirs[2] + 1.48) * 20
		var hand = prev.lerp(idle, reset) + Vector2(14, -4) * sin(PI * reset)
		pose(hand, lerpf(dirs[2] + 1.48, -PI / 2, reset), 0.)
		return
	if z < 1.33 or z >= 2.045:
		h.draw_rest(view, feet.round(), tint)
		return
	var ph = unit(1.4125, 2.0125, z)
	var tr = W.pose(h.center(feet), cut_dir, 1, ph, false, false, true, 0, false, swing)
	var join = ramp(1.33, 1.4125, z) * (1 - ramp(1.968, 2.045, z))
	var angle = lerpf(-PI / 2, (-tr.y).angle(), join)
	var hand = idle.lerp(tr.origin - feet, join)
	var p = swing.progress(ph)
	var tail = ramp(1.674, 1.812, z)
	if p > 0:
		ribbon(3, p, tail, 1 - ramp(1.66, 1.814, z))
	pose(hand, angle, swing.extension(ph) * (1.5 * p - .5), sin(PI * unit(1.40, 1.56, z)), false)


func flurry(z, interval):
	var i = dirs.size() - 1
	if i == 3:
		i = 2
	var dt = z - i * interval
	var signum = 1.0 if i % 2 == 0 else -1.0
	var wind = ramp(-.8, -.17, z)
	var p = ramp(.072, .224, dt)
	var angle = signum * lerpf(-1.48, 1.48, p) + dirs[i]
	if i > 0:
		angle += (dirs[i - 1] - dirs[i]) * (1 - ramp(0, .07, dt))
	var hand = Vector2(13, -24) + Vector2.from_angle(angle) * 20
	hand.x += 7 * sin(p * PI)
	if i == 0:
		angle = lerpf(-PI / 2, angle, wind) - .48 * wind * (1 - ramp(.015, .11, dt))
		hand = Vector2(22, -28).lerp(hand, wind)
	if dt > .072 and dt < .344:
		ribbon(i, p, ramp(.208, .344, dt), 1 - ramp(.222, .344, dt))
	pose(hand, angle, sin(p * PI), sin(PI * unit(-.31, -.02, z)), i == 1)
