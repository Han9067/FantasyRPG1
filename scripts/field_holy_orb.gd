extends RefCounted

const ID := "holy_orb"
const Fx := preload("res://scripts/field_holy_orb_fx.gd")
const HEIGHT := 91.0
const FADE := 0.5

var started: float
var shots := 0
var next_index := 0
var _damage: float
var _epoch: int


func _init(cast: Dictionary) -> void:
	started = cast.start
	_damage = cast.damage
	_epoch = cast.epoch


static func center(feet: Vector2, age: float) -> Vector2:
	return feet + Vector2(0, -HEIGHT + sin(age * 4.1) * 1.8)


static func _hostile(enemy: Dictionary, epoch: int) -> bool:
	return enemy.hp > 0 and not enemy.has("companion") and epoch >= enemy.get("party_protected_epoch", 0)


func _nearest(field: Control, radius: float) -> Dictionary:
	var feet: Vector2 = field.position_on_map
	var best := {}
	var limit := radius * radius
	for enemy: Dictionary in field.enemies:
		if not _hostile(enemy, _epoch):
			continue
		var distance := feet.distance_squared_to(enemy.at)
		if distance > limit or (distance == limit and not best.is_empty()):
			continue
		# Height is purely visual. Sight and the five-tile radius are ground distances.
		if field._clear_line(feet, enemy.at):
			best = enemy
			limit = distance
	return best


func advance(field: Control) -> bool:
	if field.closed or Game.player.hp <= 0:
		return true
	var skill: Dictionary = Game.data.active[ID]
	var age: float = field.clock - started
	var duration: float = skill.effectDuration / 1000.0
	# Resolve due intervals even on slow frames. A pulse without a target is spent.
	while next_index < skill.burstCount:
		var due: float = skill.castDuration / 1000.0 + next_index * skill.burstInterval
		if age + 0.000001 < due or due >= duration:
			break
		next_index += 1
		var target := _nearest(field, skill.radius)
		if target.is_empty():
			continue
		shots += 1
		var start := center(field.position_on_map, due)
		var bolt := {"id": ID, "target": target, "origin": field.position_on_map,
			"epoch": _epoch, "damage": _damage, "at": start, "distance": 0.0}
		if not advance_bolt(field, bolt, maxf(0.0, age - due)):
			field.skills.missiles.append(bolt)
	return age >= duration + FADE


# Follow only the original enemy. Moving the caster cannot pull a bolt through
# a wall, and a fleeing target cannot keep a projectile alive indefinitely.
static func advance_bolt(field: Control, bolt: Dictionary, delta: float) -> bool:
	var target: Dictionary = bolt.target
	if field.closed or Game.player.hp <= 0 or not _hostile(target, bolt.epoch):
		return true
	if not field._clear_line(bolt.origin, target.at):
		return true
	var skill: Dictionary = Game.data.active[ID]
	var destination: Vector2 = field._enemy_bounds(target).get_center()
	var from: Vector2 = bolt.at
	var remaining: float = skill.radius + HEIGHT + 32.0 - bolt.distance
	var step := minf(remaining, skill.speed * delta)
	bolt.ray = from.direction_to(destination)
	bolt.at = from.move_toward(destination, step)
	bolt.distance += from.distance_to(bolt.at)
	if bolt.at != destination:
		return step >= remaining
	if target in field.enemies:
		field.skills.hit(target, skill, bolt.damage, {}, bolt.epoch)
	return true
