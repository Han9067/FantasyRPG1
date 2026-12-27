extends "res://scripts/field_spider_venom.gd"

const Fx := preload("res://scripts/field_queen_fx.gd")
const MASS_SPEED := 230.0

var radial: bool
var wave_hits: Array[Dictionary]


func _init(origin: Vector2, aim: Vector2, now: float, mass: bool, hits: Array[Dictionary]) -> void:
	# Start beyond the body for the radial attack. Standing under the queen
	# must not cause all twelve projectiles to collide at the same point.
	radial = mass
	wave_hits = hits
	direction = aim
	launched = now
	start = origin + aim * 38 if mass else origin
	at = start
	speed = MASS_SPEED if mass else 550.0
	hit_radius = 18.0 if mass else 22.0
	reach = 600.0 if mass else 510.0


static func poison_hit(field: Control, victim: Dictionary, when: float, fraction: float) -> bool:
	var stats: Dictionary = Game.data.monsters.queen_spider
	if victim.is_empty():
		if when < field.skills.dodge_until or not field._take_monster_hit(stats, fraction, true) or field.closed:
			return false
	else:
		field._hit_companion(victim, stats, fraction, true)
		if victim.hp <= 0:
			return true
	field._apply_poison(victim, stats.name)
	return true


func impact(field: Control, victim: Dictionary, when: float) -> bool:
	if radial:
		for other in wave_hits:
			if is_same(other, victim) or (other.is_empty() and victim.is_empty()):
				return false
		wave_hits.append(victim)
	return poison_hit(field, victim, when, 0.19 if radial else 0.36)


func draw(canvas: Node2D, now: float) -> void:
	var point := at + Vector2.UP * 24
	if is_finite(burst):
		Fx.burst(canvas, point, (now - burst) / 0.42, 36)
		return
	if not radial:
		for i in 3:
			var off := -direction * (14 + 8 * i) + direction.orthogonal() * sin(now * 18 + i * 2) * 4
			Fx.dot(canvas, point + off, 4 - i, Color("dc7fff", 0.92 - i * 0.18))
	_draw_shot(canvas, point, Glob.QUEEN_VOLLEY if radial else Glob.QUEEN)
