extends RefCounted

const EGG := preload("res://resource/Sprites/VFX/monster/queen_egg.png")
const Fx := preload("res://scripts/field_queen_fx.gd")
const LIMIT := 4
const CLUTCH := 3
const STAGGER := 0.21
const FLIGHT := 0.52
const HATCH := 4.0
const EGG_HP := 25


# A slot stays occupied from launch until the egg or hatchling dies.
static func available(field: Control, queen: Dictionary) -> int:
	var free: int = LIMIT - queen.get("flights", []).size()
	for enemy: Dictionary in field.enemies:
		if enemy.hp > 0 and is_same(enemy.get("brood_owner"), queen):
			free -= 1
	return maxi(0, free)


static func launch(field: Control, queen: Dictionary, when: float) -> void:
	var flights: Array = queen.get_or_add("flights", [])
	var count := mini(CLUTCH, available(field, queen))
	var rotation := randf() * TAU
	for i in count:
		var point := _site(field, queen.at, rotation + i * TAU / count, flights)
		flights.append({"at": point, "origin": queen.at, "start": when + i * STAGGER})


static func advance(field: Control, queen: Dictionary) -> void:
	var flights: Array = queen.get_or_add("flights", [])
	while not flights.is_empty() and field.clock >= flights.front().start + FLIGHT:
		var info: Dictionary = flights.pop_front()
		var egg: Dictionary = field._spawn("giant_spider", info.at)
		egg.hp = EGG_HP
		egg.brood_owner = queen
		egg.egg = {"start": info.start}
		field.enemies.append(egg)


static func _site(field: Control, origin: Vector2, angle: float, flights: Array) -> Vector2:
	for i in 72:
		var radius := randf_range(112, 230) if i < 48 else randf_range(65, 110)
		var at := origin + Vector2.from_angle(angle + i * 2.4) * radius
		if not field._passable(at) or not field._open_segment(origin, at):
			continue
		if flights.any(func(f: Dictionary): return at.distance_to(f.at) < 58):
			continue
		if not field.enemies.any(func(e: Dictionary): return e.hp > 0 and at.distance_to(e.at) < 58):
			return at
	return origin


static func tick_egg(field: Control, enemy: Dictionary) -> void:
	var info: Dictionary = enemy.egg
	if enemy.brood_owner.hp <= 0:
		enemy.hp = 0
		return
	if field.clock < info.start + HATCH:
		return
	enemy.erase("egg")
	enemy.erase("status")
	enemy.hp = Game.data.monsters.giant_spider.max
	enemy.born = field.clock
	enemy.behavior = field.Behavior.CHASE
	enemy.notice_until = field.clock + field.NOTICE_DURATION
	enemy.animal_skills.first_ready = field.clock + 1.0
	enemy.cooldown = 0.5


static func draw_flights(canvas: Node2D, queen: Dictionary, now: float) -> void:
	for info: Dictionary in queen.get("flights", []):
		var age: float = now - info.start
		if age < 0:
			break
		var u := minf(1, age / FLIGHT)
		var origin: Vector2 = info.origin + Vector2(-15, -19)
		var foot := origin.lerp(info.at, u) + Vector2.UP * 70 * sin(PI * u)
		canvas.draw_set_transform(info.at.round(), 0, Vector2(1, 0.5))
		canvas.draw_circle(Vector2.ZERO, 26 * u, Color("bdd7e0", u), false, 2)
		canvas.draw_set_transform(Vector2.ZERO)
		canvas.draw_texture_rect(EGG, Rect2(foot.round() - Vector2(21, 40), Vector2(42, 42)), false)


static func draw(canvas: Node2D, actor: Dictionary, now: float, tint: Color) -> void:
	var p: Vector2 = actor.at
	var age: float = now - actor.egg.start
	if actor.hp <= 0:
		Fx.burst(canvas, p + Vector2.UP * 20, (now - actor.broken) / 0.42, 39)
		return
	var foot := p
	var u := clampf((age - FLIGHT) / (HATCH - FLIGHT), 0, 1)
	foot.x += roundf(sin(41 * age) * 2.6 * smoothstep(0.4, 0.8, u))
	canvas.draw_set_transform(p.round(), 0, Vector2(1, 0.5))
	canvas.draw_circle(Vector2.ZERO, 26, Color("bdd7e0ae"), false, 2)
	for i in 9:
		canvas.draw_line(Vector2.ZERO, Vector2.from_angle(TAU * i / 9) * 35, Color("b4d8ee8a"), 2)
	canvas.draw_set_transform(Vector2.ZERO)
	canvas.draw_texture_rect(EGG, Rect2(foot.round() - Vector2(21, 40), Vector2(42, 42)), false, tint)
	canvas.draw_rect(Rect2(p + Vector2(-19, 5), Vector2(38, 6)), Color("211628"))
	canvas.draw_rect(Rect2(p + Vector2(-18, 6), Vector2(36 * u, 4)), Color("ffd278"))
	if u > 0.45:
		var crack := [Vector2(0,-40), Vector2(-5,-31), Vector2(2,-27), Vector2(-6,-18), Vector2(-3,-15), Vector2(-8,-8)]
		for j in mini(5, 1 + int((u - 0.45) * 9)):
			canvas.draw_line(foot + crack[j], foot + crack[j + 1], Color("3a2453"), 3)
