extends RefCounted

# One live effect per spell for this caster. Recasting replaces the old effect.
# Targets are live field actors, never copies stored on an adventurer's save.
const HEAL := "holy_heal"
const REGEN := "regeneration"
const SPRING := "healing_spring"
const Fx := preload("res://scripts/field_holy_fx.gd")

var effects: Dictionary = {}
var gains: Array[Dictionary] = []
var aim_started := 0.0


func reset() -> void:
	effects.clear()
	gains.clear()


static func feet(field: Control, ally: Dictionary) -> Vector2:
	return field.position_on_map if is_same(ally, Game.player) else ally.at


static func can_place(field: Control, point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, field.world_size).has_point(point) and field._passable(point)


func begin(field: Control, skill: Dictionary, ally: Dictionary, point: Vector2, amount: int) -> void:
	var duration := int(skill.get("effectDuration", 0)) / 1000.0
	var effect := {"id":skill.id, "start":field.clock, "ally":ally, "center":point,
		"amount":amount, "duration":duration, "radius":skill.get("radius", 0), "next":1}
	effects[skill.id] = effect
	if skill.id == HEAL:
		_restore(field, effect, ally, field.clock)


func _restore(field: Control, effect: Dictionary, ally: Dictionary, when: float) -> void:
	var gain: int = field.skills.restore_hp(ally, effect.amount)
	if gain > 0:
		gains.append({"ally":ally, "id":effect.id, "at":when, "amount":gain})


func _spring_tick(field: Control, effect: Dictionary, when: float) -> void:
	var origin: Vector2 = effect.center
	# Raid combatants are already in party.actors. Check distance and walls
	# from the fixed pool again on each pulse, never from the moving caster.
	for group: Array in [[Game.player], field.party.actors, field.field_companions]:
		for ally: Dictionary in group:
			if ally.hp <= 0:
				continue
			var at := feet(field, ally)
			if origin.distance_squared_to(at) <= effect.radius * effect.radius and field._clear_line(origin, at):
				_restore(field, effect, ally, when)


func advance(field: Control) -> void:
	if effects.is_empty() and gains.is_empty():
		return
	var now: float = field.clock
	for id: String in effects.keys():
		var effect: Dictionary = effects[id]
		var age: float = now - effect.start
		if id != SPRING and effect.ally.hp <= 0:
			effects.erase(id)
			continue
		# Account for all missed seconds on a slow frame, including the final tick.
		while effect.next <= effect.duration and age + 0.000001 >= effect.next:
			var due: float = effect.start + effect.next
			if id == SPRING:
				_spring_tick(field, effect, due)
			else:
				_restore(field, effect, effect.ally, due)
			effect.next += 1
		if age >= effect.duration + (1.45 if id == HEAL else 0.62):
			effects.erase(id)
	for i in range(gains.size() - 1, -1, -1):
		var gain := gains[i]
		if gain.ally.hp <= 0 or now - gain.at >= (1.45 if gain.id == HEAL else 0.86):
			gains.remove_at(i)


func draw_ground(field: Control) -> void:
	for id: String in effects:
		var effect: Dictionary = effects[id]
		var at: Vector2 = effect.center if id == SPRING else feet(field, effect.ally)
		Fx.draw_ground(field.world_view, id, at, field.clock - effect.start, effect.radius)


func draw_front(field: Control) -> void:
	for id: String in effects:
		if id != SPRING:
			var effect: Dictionary = effects[id]
			Fx.draw_front(field.world_view, id, feet(field, effect.ally), field.clock - effect.start)
	for gain in gains:
		var facing: int = gain.ally.get("facing", field.facing)
		Fx.draw_gain(field.world_view, gain.id, feet(field, gain.ally), field.clock - gain.at, gain.amount, facing)
