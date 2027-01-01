extends "res://tests/npc04_raid_benchmark.gd"

# godot --headless --script tests/npc05_raid_benchmark.gd -- trace 11 stock
# godot --headless --script tests/npc05_raid_benchmark.gd -- perf 3 stock
const Metrics := preload("res://tests/npc05_metrics.gd")


func _equip(npc: Dictionary, kit: Array) -> void:
	super(npc, kit)
	if kit[2] == "kite_shield":
		Metrics.train(npc)


func _sample(field: Control, boss: Dictionary, actor: Dictionary, row: Dictionary, frame: int) -> void:
	super(field, boss, actor, row, frame)
	Metrics.sample(actor, row)


# The headless driver fast-forwards combat but the dummy audio backend still
# releases the last sword sound asynchronously, outside combat measurements.
func _trial(terrain: String, turn: int) -> bool:
	var ok := super(terrain, turn)
	if terrain == "brazier":
		OS.delay_msec(100)
	return ok
