extends RefCounted

const Humanoid := preload("res://scripts/field_humanoid.gd")
const Preview := preload("res://scripts/adventurer_preview.gd")
const Weapon := preload("res://scripts/field_weapon.gd")
const LENGTH := 384.0
const HALF_WIDTH := 48.0
const CONTACT := 48.0
const SPEED := 960.0
# Fixed offsets keep the opening crack in place as the leading edge travels.
const SEAM = [
	0,
	3,
	-2,
	-1,
	6,
	3,
	0,
	-6,
	-3,
	4,
	2,
	7,
	0,
	1,
	-4,
	-1,
	-7,
	-2,
	5,
	3,
	9,
	0,
	-2,
	-7,
	-4,
	1,
	0,
	6,
	2,
	4,
	-3,
	-2,
	3,
	-1,
	0
]

var pivot: Vector2
var aim: Vector2
var side: int
var view: Node2D
var feet: Vector2
var body: Humanoid
var tint: Color
var phase: float


func _init(origin: Vector2, direction: Vector2) -> void:
	pivot = origin
	aim = direction
	side = -1 if aim.x < 0 else 1


func wave_front(age: float) -> float:
	return clampf(CONTACT + age * SPEED, CONTACT, LENGTH)


func ground(canvas: Node2D, age: float, windup: float) -> void:
	view = canvas
	if age < .145:
		var ratio := clampf((age + windup) / windup, 0, 1)
		var fade := unit(0, .08, age + windup) * (1 - unit(0, .145, age))
		view.draw_set_transform(pivot, aim.angle())
		var area := Rect2(0, -HALF_WIDTH, LENGTH, 2 * HALF_WIDTH)
		view.draw_rect(area, Color("#861c21", .32 * fade))
		var fill := area
		fill.size.x *= ratio
		view.draw_rect(fill, Color("#ff3829", .34 * fade))
		view.draw_line(fill.end, Vector2(fill.end.x, -HALF_WIDTH), Color("#ffb499", .77 * fade), 2)
		view.draw_rect(area, Color("#761f22", .79 * fade), false, 5)
		view.draw_rect(area, Color("#ff6658", fade), false, 2)
		view.draw_set_transform(Vector2.ZERO)
	if age >= 0:
		fault(age)


func swing(canvas: Node2D, actor: Humanoid, age: float, color: Color) -> void:
	if age >= .97:
		actor.draw_rest(canvas, pivot, color)
		return
	view = canvas
	body = actor
	tint = color
	phase = age
	# Move just the drawn sprite during the weight transfer.
	feet = pivot + aim * 9 * (ramp(-.16, .0, age) - ramp(.43, .84, age))
	directed(age)


func ramp(a: float, b: float, v: float) -> float:
	return smoothstep(a, b, v)


func unit(a: float, b: float, v: float) -> float:
	return clampf((v - a) / (b - a), 0, 1)


func poly(p, c):
	view.draw_colored_polygon(PackedVector2Array(p), c)


func rect(c, pos, w, he):
	view.draw_rect(Rect2((pos - Vector2(w, he) * .5).round(), Vector2(w, he)), c)


func star(at, r, c):
	if r < 1:
		return
	var a = []
	for i in 8:
		var d = Vector2.from_angle(i * PI / 4) * (r if i % 2 == 0 else r * .26)
		a.append(at + d * Vector2(0.86, 1.05))
	poly(a, c)
	rect(Color("#fffee4", c.a), at, round(r * 0.40), round(r * 0.40))


func arc(at, xr, yr, first, last, w, c):
	if abs(last - first) < 0.04 or w < 0.35:
		return
	var points = []
	for i in range(0, 41):
		var a = float(i) / 40
		points.append(at + Vector2.from_angle(lerpf(first, last, a)) * Vector2(xr, yr))
	for i in range(39, 0, -1):
		var a = i / 40.0
		var inset = w * pow(sin(a * PI), 0.7) * (0.4 + 0.92 * a)
		points.append(at + Vector2.from_angle(lerpf(first, last, a)) * Vector2(xr - inset, yr - inset * 0.82))
	poly(points, c)


func trail(at, rx, ry, start, end, w, alpha):
	var col = Color("#b6e4ef")
	var bright = Color("#fff6cc")
	arc(at, rx, ry, start, end, w * 1.45, Color(col, alpha * .44))
	arc(at, rx, ry, start, end, w, Color(col, alpha * .94))
	arc(at, rx, ry, lerpf(start, end, .06), end, w * .66, Color(bright, alpha))
	arc(at, rx, ry, lerpf(start, end, .16), end, w * .25, Color("#fffbe2", alpha))


func burst(at, age, scale = 1.0):
	if age < 0 or age > .285:
		return
	var p = age / .285
	var a = 1 - p * p
	star(at, (1 - p * 2.6) * 24 * scale, Color("#ffef9e"))
	for i in 10:
		var d = Vector2.from_angle(i * TAU / 10 + .53 + 0.16 * sin(i * 7))
		var end = at + d * (11 + ((i * 31) % 23)) * (1 - (1 - p) * (1 - p)) * scale
		var l = d.orthogonal() * 1.9 * (1 - p) * scale
		poly(
			[end + d * 2, end + l, end - d * 12 * (1 - p) * scale, end - l],
			Color("#ffcd60" if i % 2 == 0 else "#fffede", a)
		)


func sand(at, age, scale = 1.0):
	if age < 0 or age > .54:
		return
	for i in 9:
		var q = unit(0, .32 + i % 4 * .064, age)
		if q >= 1:
			continue
		var x = (i - 4) * 11.5
		var pt = (
			at + Vector2(x * (.3 + .7 * (1 - pow(1 - q, 3))), sin(i * 14.3) * 5 - 12 * q - 4 * sin(q * PI)) * scale
		)
		var r = maxf(1, round((5 + i % 3 * 2) * scale * (1 - q * q)))
		rect(Color("#96683e", .77 * (1 - q * q)), pt + Vector2.DOWN * 2, 2 * r, 1.5 * r)
		rect(Color("#d5a76e", .91 * (1 - q * q)), pt, r * 2 + 3, 1.2 * r)
		rect(Color("#f5d499", .95 * (1 - q * q)), pt - Vector2(1, r * .43), 1.45 * r, r)
		rect(Color("#fff1c2", .87 * (1 - q * q)), pt - Vector2(2, r * .9), r * .91, 2)


func fracture_edge(a, b, thick, opacity, hot):
	var offset = Vector2(0, 2)
	var albedo = Color("#c39d61", opacity * .9)
	view.draw_line(a + offset, b + offset, albedo, thick + 3)
	view.draw_line(a, b, Color("#82522f", opacity), thick + 3)
	view.draw_line(a, b, Color("#39251d", opacity), thick)
	if hot > .03:
		view.draw_line(a, b, Color("#ffe49a", hot * opacity), maxf(1, thick - 2))


func fault(age):
	if age < 0 or age > 1.18:
		return
	var d = aim
	var v = Vector2(-d.y, d.x)
	var distance = wave_front(age)
	var start = pivot + d * CONTACT + Vector2(0, 4)
	if absf(d.y) > .9:
		start.x += 8
	var step = (LENGTH - CONTACT) / (SEAM.size() - 1)
	for i in SEAM.size() - 1:
		var x = i * step
		if x >= distance - CONTACT:
			break
		var t = age - x / SPEED
		var opacity = 1 - ramp(.43, .8, t)
		if opacity <= 0:
			continue
		var a = start + d * x + v * SEAM[i]
		var b = start + d * (x + step) + v * SEAM[i + 1]
		b = a.lerp(b, clampf((distance - CONTACT - x) / step, 0, 1))
		var thick = (3 + 1.65 * sin(i * 2.65) + 1.75 * (1 - x / (LENGTH - CONTACT))) * (1 - ramp(.36, .85, t))
		var hot = 1 - ramp(.02, .105, t)
		var p = a.round()
		if i % 4 == 2 and t > .012:
			var side_sign = 1 if i % 8 == 2 else -1
			var corner = (a + d * 7 + v * side_sign * (10 + i % 5)).round()
			var branch = (corner + d * (i % 3 * 5 + 5) + v * side_sign * (8 + i % 7)).round()
			var f = unit(.012, .05, t)
			fracture_edge(p, p.lerp(corner, f), 2, opacity * .76, hot)
			if f >= 1:
				view.draw_line(corner, corner.lerp(branch, unit(.05, .072, t)), Color("#53351f", opacity), 2)
		fracture_edge(p, b.round(), maxf(1, round(thick)), opacity, hot)
		if t < .34 and i % 2 == 0:
			var sgn = 1 if i % 4 == 0 else -1
			var q = t / .34
			var stone = (
				(
					p
					+ v * sgn * (6 + (12 + i % 11) * q)
					+ d * 6 * q
					- Vector2.DOWN * (11 + i % 12) * 4 * q * (1 - q)
				)
				. round()
			)
			var size = 2 + 2 * (i % 3)
			rect(Color("#543824", 1 - ramp(.74, 1, q)), stone, size + 2, size + 2)
			rect(Color("#b18250", 1 - ramp(.74, 1, q)), stone - Vector2(1, 1), size, size)
			rect(Color("#eac188", 1 - ramp(.74, 1, q)), stone - Vector2(2, 2), 2, 2)
	for n in 9:
		var off = 36 * n
		var t = age - off / SPEED
		if t > 0 and t < .42:
			var f = 1 if n % 2 == 0 else -1
			var dust_at = start + d * off + v * f * (8 + 14 * ramp(0, .3, t))
			sand(dust_at, t * 1.38, .48 if n != 0 else .68)
	if age < .36:
		var lead = start + d * (distance - CONTACT)
		star(lead, 9 * (1 - ramp(.3, .36, age)), Color("#ffe49a", .89))
	burst(start, age, .84)


func torso(lean):
	view.draw_set_transform(feet.round(), 0, Vector2(-2 * side, 2))
	body._draw_body(view, tint, Vector2(-round(2 * lean), round(lean)))
	view.draw_set_transform(Vector2.ZERO)


func pose(hand, angle, lean, glow = 0.0):
	var weapon := body.sprite()
	var art := Game.texture(Preview.ROOT + weapon.path + ".png")
	var transf = Transform2D(angle + PI / 2, Vector2(2, 2), 0, hand)
	transf = Transform2D(Vector2(side, 0), Vector2(0, 1), feet.round()) * transf
	transf.origin = transf.origin.round()
	var behind = aim.y < -.35 and phase > -.039 and phase < .62
	if not behind:
		torso(lean)
	view.draw_set_transform_matrix(transf)
	view.draw_texture_rect(art, Weapon.held_rect(art, weapon), false, tint)
	Preview.draw_centered(view, body.hand, Vector2.ZERO, false, tint)
	Preview.draw_centered(view, body.hand, Preview.support_offset(weapon), false, tint)
	view.draw_set_transform(Vector2.ZERO)
	if glow > 0:
		star(transf * Vector2(2, -20), glow * 12, Color("#ffdf81"))
	if behind:
		torso(lean)


func directed(z):
	var up = ramp(-1, -.43, z)
	var cock = ramp(-.46, -.16, z)
	var down = pow(unit(-.175, 0, z), 1.65)
	var recovery = ramp(.42, .93, z)
	var local = Vector2(absf(aim.x), aim.y)
	var a = lerpf(-PI / 2, -2.07, up) - (.32 + maxf(0, -aim.y) * .52) * cock
	var hand = Vector2(22, -28).lerp(Vector2(1, -49), up) + Vector2(10, -7) * sin(PI * up)
	hand += Vector2(-5, -4) * cock
	var end = Vector2(4, -11) + Vector2(local.x * 18, local.y * 23)
	if local.y > .9:
		end.x = 12
	if local.y < -.9:
		end = Vector2(9, -42)
	var tip_angle = atan2(local.y * 48 + 18, local.x * 48 + 2)
	if local.y < -.9:
		tip_angle = -1.66
	hand = hand.lerp(end, down) + Vector2(17, -3) * sin(PI * down)
	hand.y -= sin(unit(0, .16, z) * PI) * 3
	hand = hand.lerp(Vector2(22, -28), recovery) + Vector2(16, 3) * sin(PI * recovery)
	a = lerpf(lerpf(a, tip_angle, down), -PI / 2, recovery)
	if z > -.17 and z < .13:
		var f = 1 - ramp(.012, .13, z)
		var center = Vector2(1, -23)
		var diff = hand + Vector2.from_angle(a) * 38 - center
		var begin = lerpf(-2.18, tip_angle - .07, ramp(-.064, .116, z))
		var finish = diff.angle()
		if finish - begin > .04:
			view.draw_set_transform(feet.round(), 0, Vector2(side, 1))
			trail(center, diff.length(), diff.length(), begin, finish, 10 * f, f)
			view.draw_set_transform(Vector2.ZERO)
	pose(hand, a, (down - recovery) * 1.65, sin(PI * unit(-.34, -.145, z)))
