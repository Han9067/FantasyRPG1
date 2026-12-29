extends "res://tests/party20_field.gd"

# Count direct hits to the boss separately from hits to summons.
var boss_hits := {}


func _direct_hit(enemy: Dictionary, damage: float, magic: bool, multiplier := 1.0, companion := false,
		element := "normal", caster: Dictionary = {}, launched := -1, source: Dictionary = {}) -> Dictionary:
	var hp: float = enemy.hp
	var result := super(enemy, damage, magic, multiplier, companion, element, caster, launched, source)
	if source.has("companion") and enemy.boss and hp > enemy.hp:
		var key := str(source.roster_index)
		boss_hits[key] = boss_hits.get(key, 0) + 1
	return result
