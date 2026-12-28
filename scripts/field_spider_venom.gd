extends RefCounted

enum Glob { QUEEN_VOLLEY, QUEEN, SPIDER }
const GLOBS := preload("res://resource/Sprites/VFX/monster/venom_globs.png")
const GLOB_SIZE := Vector2(40, 40)
const SPEED := 530.0
const RANGE_PX := 460.0
const HEIGHT := Vector2.UP * 20
const RADIUS := 22.0

var source: Dictionary = {}
var speed := SPEED
var reach := RANGE_PX
var hit_radius := RADIUS
var start: Vector2
var direction: Vector2
var launched: float
var at: Vector2
var burst := INF


static func mouth(facing: int) -> Vector2:
	return Vector2(31 * facing, -20)


# Track the ground projection for collision so a wall behind the sprite cannot
# block a shot in an open corridor. Only drawing adds the projectile's height.
func _init(origin: Vector2, target: Vector2, facing: int, now: float) -> void:
	at = origin
	start = origin + mouth(facing) - HEIGHT
	direction = start.direction_to(target)
	launched = now


func advance(field: Control) -> bool:
	if is_finite(burst):
		return field.clock < burst + 0.42
	var next := clampf((field.clock - launched) * speed, 0, reach)
	var end := start + direction * next
	var victim := {}
	var nearest := INF
	var candidates: Array = [{}] + field.field_companions
	if source.get("kind") == "giant_spider" and not source.get("boss", false):
		candidates.append_array(field.party.actors)
	for ally: Dictionary in candidates:
		if not ally.is_empty() and ally.hp <= 0:
			continue
		var feet: Vector2 = field.position_on_map if ally.is_empty() else ally.at
		var entry := Geometry2D.segment_intersects_circle(at, end, feet, hit_radius)
		if at.distance_squared_to(feet) <= hit_radius * hit_radius:
			entry = 0.0
		if entry >= 0 and entry < nearest and field._clear_line(at, at.lerp(end, entry)) and field._clear_line(at.lerp(end, entry), feet):
			victim = ally
			nearest = entry
	if is_finite(nearest):
		at = at.lerp(end, nearest)
		var when := launched + maxf(0.0, (at - start).dot(direction)) / speed
		if not impact(field, victim, when):
			return false
		burst = field.clock
	elif not field._clear_line(at, end) or next >= reach:
		return false
	else:
		at = end
	return true


func impact(field: Control, victim: Dictionary, when: float) -> bool:
	var attacker: Dictionary = Game.data.monsters.giant_spider
	if victim.is_empty():
		if when < field.skills.dodge_until or not field._take_monster_hit(attacker, 0.8) or field.closed:
			return false
		at = field.position_on_map
		field.position_on_map = field._move(at, direction * 5)
	else:
		field._hit_companion(victim, attacker, 0.8)
		at = victim.at
		if victim.hp > 0:
			victim.at = field._move(at, direction * 5)
	if victim.is_empty() or victim.hp > 0:
		field._apply_poison(victim, attacker.name)
	return true


static func _dot(canvas: Node2D, pos: Vector2, radius: float, color: Color) -> void:
	canvas.draw_circle((pos / 2).round() * 2, radius, color)


static func _glob(canvas: Node2D, pos: Vector2, radius: float) -> void:
	_dot(canvas, pos, radius + 1, Color("23352b"))
	_dot(canvas, pos, radius, Color("28763c"))
	_dot(canvas, pos - Vector2.ONE, radius * 0.82, Color("75da35"))
	_dot(canvas, pos - Vector2.ONE * 2, radius * 0.6, Color("c4fb51"))
	_dot(canvas, pos - Vector2.ONE * 3, radius * 0.3, Color("f4ffbc"))


# Each row contains the four possible highlight offsets when the original
# concentric circles snap separately to a 2px grid. Charging still varies in size.
static func _draw_shot(canvas: Node2D, pos: Vector2, style: Glob) -> void:
	var center := (pos / 2).round() * 2
	var column := int(pos.x < center.x) + 2 * int(pos.y < center.y)
	var source := Rect2(Vector2(column, style) * GLOB_SIZE, GLOB_SIZE)
	canvas.draw_texture_rect_region(GLOBS, Rect2(center - GLOB_SIZE / 2, GLOB_SIZE), source)


static func draw_charge(canvas: Node2D, pos: Vector2, progress: float) -> void:
	for i in 10:
		var t := fposmod(progress * 1.25 + i * 0.19, 1.0)
		var ray := Vector2.from_angle(i * 2.4 + 0.2 * progress)
		_dot(canvas, pos + ray * (1 - t) * 34, 1 + floori(t * 2), Color("bbff65", minf(progress * 4, 1) * sin(t * PI)))
	_glob(canvas, pos, 2 + floori(8 * progress))


func draw(canvas: Node2D, now: float) -> void:
	var center := at + HEIGHT
	if is_finite(burst):
		var u := clampf((now - burst) / 0.42, 0, 1)
		for i in 12:
			var ray := Vector2.from_angle(i * 2.4)
			var pt := center + ray * (7 + (1 - pow(1 - u, 2)) * (20 + i * 13 % 26)) + Vector2(0, 26 * u * u - 13 * u)
			_dot(canvas, pt, ceilf(3 * (1 - u)), Color("d4ff61") if i % 2 else Color("68c445"))
		return
	canvas.draw_rect(Rect2(at.round() - Vector2(9, 2), Vector2(18, 4)), Color("24152155"))
	for i in 3:
		var off := -direction * (15 + i * 8) + direction.orthogonal() * roundf(sin((now - launched) * 15 + i * 2) * 4)
		_dot(canvas, center + off, 4 - i, Color("94ec49", 0.95 - i * 0.23))
	_draw_shot(canvas, center, Glob.SPIDER)


static func draw_poison(canvas: Node2D, feet: Vector2, now: float) -> void:
	for i in 7:
		var u := fposmod(i * 0.271 + now * 1.5, 1.0)
		var pt := feet + Vector2(16 * sin(i * 2.4 + now * 3), -9 - 42 * u)
		_dot(canvas, pt, 2, Color("bafa56", sin(u * PI)))
