extends RefCounted

# A single cast owns only positions, relative times and the keys of victims.
# Nothing tracks a moving target once the first warning appears.
const Effect := preload("res://scripts/field_black_lightning_fx.gd")
const WARN := Effect.WARN
const REACH := Effect.REACH
const COUNT := 8
const SEPARATION := 161.0
const RANGE := 480.0
const INNER := 103.0
const BASE_POWER := 95

var centers := PackedVector2Array()
var impacts := PackedFloat64Array()
var victims := {}
var spell: Dictionary
var effect := Effect.new()


func _init(field: Control, actor: Dictionary) -> void:
	spell = {"name":actor.combat.name, "magicAttack":BASE_POWER + actor.combat.magicAttack}
	var origin: Vector2 = actor.at
	# Bias at most half of the drops towards different living adventurers.
	# In tight formations the remaining drops are free to fall on empty ground.
	var targets := [field.position_on_map]
	for ally: Dictionary in field.allied_units():
		if ally.hp > 0:
			targets.append(ally.at)
	targets.shuffle()
	for feet: Vector2 in targets:
		if origin.distance_squared_to(feet) > RANGE * RANGE:
			continue
		for attempt in 8:
			var p := feet + Vector2.from_angle(randf() * TAU) * randf_range(18, 59)
			if origin.distance_squared_to(p) <= RANGE * RANGE and _place(field, origin, p):
				break
		if centers.size() == COUNT / 2:
			break

	# Bound the work even when the boss is in a corner. Search progressively
	# wider rings on the open side of the room if random packing falls short.
	for attempt in 96:
		if centers.size() == COUNT:
			break
		var radius := sqrt(randf_range(INNER * INNER, RANGE * RANGE))
		_place(field, origin, origin + Vector2.from_angle(randf() * TAU) * radius)
	if centers.size() < COUNT:
		for radius in [180, 330, 480, 580, 680, 780]:
			for i in 36:
				_place(field, origin, origin + Vector2.from_angle(i * TAU / 36) * radius)
				if centers.size() == COUNT:
					break
			if centers.size() == COUNT:
				break

	# Shuffle independently of placement so aimed drops are not always first.
	var time := WARN
	for i in centers.size():
		var j := randi_range(i, centers.size() - 1)
		var p := centers[i]
		centers[i] = centers[j]
		centers[j] = p
		impacts.append(time)
		time += randi_range(4, 9) * 0.02


func _place(field: Control, origin: Vector2, p: Vector2) -> bool:
	if p != field._clamp_position(p) or origin.distance_squared_to(p) < INNER * INNER:
		return false
	for other in centers:
		if p.distance_squared_to(other) < SEPARATION * SEPARATION:
			return false
	if not field._passable(p) or not field._clear_line(origin, p):
		return false
	centers.append(p)
	return true


func visible_count(age: float) -> int:
	return impacts.bsearch(age + WARN + 0.000001, false)


func contains(feet: Vector2, index: int) -> bool:
	return centers[index].distance_to(feet) <= REACH + 0.0001


func strike(field: Control, index: int) -> void:
	var center := centers[index]
	for ally: Dictionary in field.allied_units():
		if ally.hp <= 0 or not contains(ally.at, index) or not field._clear_line(center, ally.at):
			continue
		var key: String = field.Threat.Orders._key(ally)
		if victims.has(key):
			continue
		var before: int = ally.hp
		field._hit_companion(ally, spell, 1.0, true, "electric")
		if ally.hp < before:
			victims[key] = true
	if not victims.has(field.Threat.PLAYER) and contains(field.position_on_map, index) \
			and field._clear_line(center, field.position_on_map) and field._take_monster_hit(spell, 1.0, true, "electric"):
		victims[field.Threat.PLAYER] = true


func shake(canvas: Node2D, age: float, landed: int) -> void:
	var offset := Vector2.ZERO
	for i in range(landed - 1, -1, -1):
		var t := age - impacts[i]
		if t >= 0.12:
			break
		offset += Vector2(sin(t * 102 + 1.2), cos(t * 90)) * Vector2(1.5, 3.0) * pow(1.0 - t / 0.12, 2)
	canvas.position += offset.round()
