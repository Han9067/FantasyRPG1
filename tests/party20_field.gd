extends "res://scripts/expedition.gd"

# Test-only instrumentation. Performance runs instantiate the unmodified field.
var counters := {}


func _row(actor: Dictionary) -> Dictionary:
	var id := str(actor.get("id", actor.get("roster_index", "unknown")))
	return counters.get_or_add(id, {"hits":0, "damage":0, "received":0, "routes":0, "empty_routes":0})


func _direct_hit(enemy: Dictionary, damage: float, magic: bool, multiplier := 1.0, companion := false,
		element := "normal", caster: Dictionary = {}, launched := -1, source: Dictionary = {},
		penetration := 0.0) -> Dictionary:
	var prior: int = enemy.hp
	var result := super(enemy, damage, magic, multiplier, companion, element, caster, launched, source, penetration)
	if companion and not source.is_empty() and prior > enemy.hp:
		var row := _row(source)
		row.hits += 1
		row.damage += prior - maxi(0, enemy.hp)
	return result


func _hurt_companion(ally: Dictionary, damage: int) -> void:
	var prior: int = ally.hp
	super(ally, damage)
	if prior > ally.hp:
		_row(ally).received += 1


func _pursue_point(actor: Dictionary, destination: Vector2, step: float) -> void:
	super(actor, destination, step)
	if (actor.kind == "party_member" or actor.has("companion")) and actor.repath_at == clock + 0.8:
		var row := _row(actor)
		row.routes += 1
		if actor.route.is_empty():
			row.empty_routes += 1
