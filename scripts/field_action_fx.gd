extends RefCounted

const Weapon := preload("res://scripts/field_weapon.gd")
const ARROW := preload("res://resource/Sprites/Weapons/projectile/Arrow.png")
const DASH_SPEED := 960.0
const ECHO_GAP := 24.0
const ECHO_LIFE := 0.22
const DUST_LIFE := 0.28
const TRAIL_LENGTH := 96.0
const TRAIL_FADE := 0.08
const SPARK_LIFE := 0.14
const SPARK_TIME := 0.095
const THRUST_SPARK_TIME := 0.105
const RECOIL_TIME := 0.10
const TRAIL_COLOR := Color("#fff6c8d9")
const TRAIL_END := Color("#f6e7bc00")

var dash_start := -1.0
var dash_origin := Vector2.ZERO
var dash_direction := Vector2.ZERO
var dash_distance := 0.0
var dash_facing := 1
var silhouette: Texture2D
var fired_at := -1.0
var impacts: Array[Dictionary] = []
var sparks: Array[Dictionary] = []


func reset() -> void:
	dash_start = -1.0
	dash_distance = 0.0
	silhouette = null
	fired_at = -1.0
	impacts.clear()
	sparks.clear()


func begin_dash(now: float, feet: Vector2, direction: Vector2, facing: int, echo: Texture2D) -> void:
	dash_start = now
	dash_origin = feet
	dash_direction = direction
	dash_facing = facing
	dash_distance = 0
	silhouette = echo


func advance(now: float) -> void:
	if silhouette and now > dash_start + dash_distance / DASH_SPEED + DUST_LIFE:
		silhouette = null
	while not impacts.is_empty() and now - impacts.front().start >= SPARK_LIFE:
		impacts.pop_front()
	for i in range(sparks.size() - 1, -1, -1):
		if now - sparks[i].start >= sparks[i].life:
			sparks.remove_at(i)


func melee_hit(at: Vector2, aim: Vector2, now: float, thrust: bool, center := Vector2.ZERO, radius := 0.0) -> void:
	if at.is_finite():
		sparks.append({"at": at, "aim": aim, "start": now, "thrust": thrust, "center": center, "radius": radius,
			"life": THRUST_SPARK_TIME if thrust else SPARK_TIME})


static func draw_jab_streaks(canvas: Node2D, at: Vector2, aim: Vector2) -> void:
	var normal := aim.orthogonal() * Weapon.SCALE
	canvas.draw_line(at - aim * 16 - normal, at - aim * 6 - normal, Color("#ffe4b2"), 2)
	canvas.draw_line(at - aim * 12 + normal, at - aim * 6 + normal, Color("#ffc289"), 2)


func jab_hit(at: Vector2, aim: Vector2, now: float) -> void:
	sparks.append({"at": at, "aim": aim, "start": now, "jab": true, "life": 0.17})


func _jab_flash(canvas: Node2D, hit: Dictionary, t: float) -> void:
	var center: Vector2 = hit.at.round()
	if t < 0.31:
		canvas.draw_rect(Rect2(center - Vector2(7, 1), Vector2(14, 2)), Color("#fff4c4"))
		canvas.draw_rect(Rect2(center - Vector2(1, 7), Vector2(2, 14)), Color("#fff4c4"))
	for angle: float in [0.84, -1.22, 2.15, -2.18, 0.10]:
		var ray: Vector2 = hit.aim.rotated(angle)
		var point := center + ray * (7 + 10 * t)
		var color := Color("#ffdd75") if angle < 0 else Color("#fff9da")
		canvas.draw_line((point - ray * (5 - 4 * t)).round(), point.round(), color, 2)


# A skill may clip a target at the very edge of its circle. Keep the flecks
# inside it, including the far corner of each small pixel square.
static func _inside(hit: Dictionary, point: Vector2, size: int) -> bool:
	return hit.radius <= 0 or point.distance_to(hit.center) + size * 1.42 <= hit.radius


func _thrust_flash(canvas: Node2D, hit: Dictionary, t: float) -> void:
	canvas.draw_set_transform(hit.at, hit.aim.angle())
	var tint := Color("#fffce3")
	tint.a = 1.0 - t * t
	var radius := roundi(11 * (1.0 - 2.0 * t))
	if hit.radius > 0:
		radius = mini(radius, floori(hit.radius - hit.at.distance_to(hit.center)) - 2)
	if radius > 0:
		canvas.draw_rect(Rect2(-radius, -2, radius * 2, 4), tint)
		canvas.draw_rect(Rect2(-2, -radius, 4, radius * 2), tint)
	var size := 2 if t > 0.65 else 4
	tint = Color("#fff3c1", tint.a)
	for angle: float in [-1.4, -0.7, 0.18, 0.8, 1.45]:
		var point := Vector2.from_angle(angle) * (4 + t * 23)
		if _inside(hit, hit.at + point.round().rotated(hit.aim.angle()), size):
			canvas.draw_rect(Rect2(point.round(), Vector2.ONE * size), tint)
	canvas.draw_set_transform(Vector2.ZERO)


func thrust_hit(at: Vector2, aim: Vector2, now: float, spear: bool) -> void:
	sparks.append({"at":at, "aim":aim, "start":now, "counter":true, "spear":spear, "life":0.39})


func _counter_flash(canvas: Node2D, hit: Dictionary, t: float) -> void:
	var center: Vector2 = hit.at.round()
	var life := 1.0 - t
	var fade := Color(1, 1, 1, minf(1.0, life * 3))
	# Keep the burst local to each target. Vary the scatter without using combat RNG.
	var angle: float = hit.aim.angle() + fmod(center.x + center.y, TAU)
	var accent := Color("#fff0b2") if hit.spear else Color("#7be3ff")
	for i in 11:
		var ray := Vector2.from_angle(angle + i * 2.4)
		var reach := (18 + i * 7 % 30) * (1.0 - 0.88 * life * life)
		var tip := center + ray * reach + Vector2.DOWN * (18 * t * t)
		var tail := tip - ray * minf(reach, (10 + i % 5 * 3) * life * life)
		var color := Color.WHITE if i % 3 == 0 else accent
		canvas.draw_line(tail.round(), tip.round(), color * fade, 1 + 3 * life)
	if t < 1.0 / 3:
		var radius := 21.0 * (1.0 - 3 * t)
		var star := PackedVector2Array()
		for i in 16:
			var ray := Vector2.from_angle(angle + i * PI / 8)
			star.append(ray * (0.33 if i % 2 else 1.0))
		canvas.draw_set_transform(center, 0, Vector2.ONE * radius)
		canvas.draw_colored_polygon(star, Color("#ffcc72") if hit.spear else Color("#63d3fa"))
		canvas.draw_set_transform(center, 0, Vector2.ONE * radius * 0.74)
		canvas.draw_colored_polygon(star, Color.WHITE)
		canvas.draw_set_transform(Vector2.ZERO)


func draw_sparks(canvas: Node2D, now: float) -> void:
	for hit in sparks:
		var t: float = clampf((now - hit.start) / hit.life, 0, 1)
		if hit.get("counter", false):
			_counter_flash(canvas, hit, t)
			continue
		if hit.get("jab", false):
			_jab_flash(canvas, hit, t)
			continue
		if hit.thrust:
			_thrust_flash(canvas, hit, t)
			continue
		var size := 4 if t < 0.55 else 2
		for angle: float in [-1.6, -0.72, 0.28, 1.23]:
			var point: Vector2 = hit.at + hit.aim.rotated(angle) * (6 + 20 * t)
			if _inside(hit, point.round(), size):
				canvas.draw_rect(Rect2(point.round(), Vector2.ONE * size), Color(1, 0.97, 0.84, 1.0 - t * t))


func draw_dash(canvas: Node2D, now: float) -> void:
	if not silhouette:
		return
	# Sample the actual traversed segment, even on frames crossing several intervals.
	for i in mini(8, ceili(dash_distance / ECHO_GAP)):
		var distance := i * ECHO_GAP
		var age := now - dash_start - distance / DASH_SPEED
		if age < 0 or age >= DUST_LIFE:
			continue
		var feet := (dash_origin + dash_direction * distance).round()
		if age < ECHO_LIFE:
			var tint := Color("#fffad9")
			tint.a = 0.62 * (1.0 - age / ECHO_LIFE)
			canvas.draw_set_transform(feet, 0, Vector2(-dash_facing, 1) * Weapon.SCALE)
			canvas.draw_texture(silhouette, -silhouette.get_size() * Vector2(0.5, 1), tint)
			canvas.draw_set_transform(Vector2.ZERO)
		if i == 0 or i % 2 == 1:
			_draw_dust(canvas, feet, age, i)


func _draw_dust(canvas: Node2D, feet: Vector2, age: float, index: int, travel: Vector2 = dash_direction) -> void:
	# Eight pixel-stepped poses. Clumps fan out against travel, then rise and break up.
	var phase := mini(7, floori(8 * age / DUST_LIFE))
	var t := phase / 7.0
	var radius: int = [2, 3, 4, 4, 3, 3, 2, 1][phase]
	var light := Color("#fff3cf")
	var sand := Color("#e8cc98")
	var shade := Color("#b38756")
	light.a = 0.92 - 0.8 * t * t
	sand.a = light.a
	shade.a = light.a
	for j in 3:
		var side := 1 if (index + j) % 2 else -1
		var at := feet - travel * (3 + j * 7) * t
		at += travel.orthogonal() * side * (2 + j * 3) * t
		at.y -= (6 + (index + 2 * j) % 5 * 2) * t
		var r := maxi(1, radius - j)
		canvas.draw_set_transform((at / 2).round() * 2, 0, Vector2.ONE * 2)
		canvas.draw_rect(Rect2(-r, -r + 1, 2 * r, 2 * r - 1), sand)
		canvas.draw_rect(Rect2(1 - r, -r, 2 * r - 1, r), light)
		canvas.draw_rect(Rect2(1 - r, r - 1, 2 * r - 1, 1), shade)
	canvas.draw_set_transform(Vector2.ZERO)


func recoil(now: float) -> float:
	return roundf(4.0 * (1.0 - smoothstep(0.0, RECOIL_TIME, now - fired_at)))


func impact(at: Vector2, direction: Vector2, travel: float, now: float) -> void:
	impacts.append({"at": at, "direction": direction, "travel": travel, "start": now})


func _trail(canvas: Node2D, travel: float, fade := 1.0) -> void:
	# The arrow's tip is the collision point. Keep the trail behind the fletching.
	var shaft := (Weapon.visible_rect(ARROW).size.x - 1) * Weapon.SCALE
	var length := minf(TRAIL_LENGTH, travel - shaft) * fade
	if length <= 0:
		return
	var x := -shaft * fade
	var color := TRAIL_COLOR
	color.a *= fade
	canvas.draw_polygon(PackedVector2Array([Vector2(x, -2), Vector2(x, 2),
		Vector2(x - length, 1), Vector2(x - length, -1)]),
		PackedColorArray([color, color, TRAIL_END, TRAIL_END]))


func draw_arrows(canvas: Node2D, shots: Array[Dictionary], now: float) -> void:
	for shot: Dictionary in shots:
		canvas.draw_set_transform(shot.at, shot.direction.angle())
		_trail(canvas, shot.origin.distance_to(shot.at))
		canvas.draw_set_transform(shot.at, shot.direction.angle(), Vector2.ONE * Weapon.SCALE)
		canvas.draw_texture(ARROW, -Vector2(Weapon.visible_rect(ARROW).end.x - 1, ARROW.get_height() / 2.0))
	for hit: Dictionary in impacts:
		var age: float = now - hit.start
		canvas.draw_set_transform(hit.at, hit.direction.angle())
		_trail(canvas, hit.travel, 1.0 - age / TRAIL_FADE)
		canvas.draw_set_transform(hit.at.round())
		var t := clampf(age / SPARK_LIFE, 0, 1)
		for i in 8:
			var ray := Vector2.RIGHT.rotated(i * TAU / 8)
			var offset := ray * (3 + (18 if i % 2 else 24) * (1 - (1 - t) * (1 - t)))
			var tint := Color("#ffe291") if i % 2 else Color("#fffbe2")
			tint.a = 1.0 - t * t
			var size := 4 if t < 0.65 else 2
			canvas.draw_rect(Rect2(offset.round() - Vector2.ONE, Vector2.ONE * size), tint)
	canvas.draw_set_transform(Vector2.ZERO)
