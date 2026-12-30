extends "res://scripts/expedition.gd"

class CountingArena extends "res://scripts/raid_arena.gd":
	var queries := 0
	var elapsed := 0

	func clear_segment(from: Vector2, to: Vector2, sight := false) -> bool:
		queries += 1
		var start := Time.get_ticks_usec()
		var result := super.clear_segment(from, to, sight)
		elapsed += Time.get_ticks_usec() - start
		return result


class MeasuredScore extends "res://scripts/raid_score.gd":
	var events := 0
	var elapsed := 0
	var final_us := 0

	func damage(id: String, lost: int) -> void:
		events += 1
		var start := Time.get_ticks_usec()
		super.damage(id, lost)
		elapsed += Time.get_ticks_usec() - start

	func heal(id: String, restored: int) -> void:
		events += 1
		var start := Time.get_ticks_usec()
		super.heal(id, restored)
		elapsed += Time.get_ticks_usec() - start

	func fall(id: String, now: float) -> void:
		events += 1
		var start := Time.get_ticks_usec()
		super.fall(id, now)
		elapsed += Time.get_ticks_usec() - start

	func taunt(caster: String, rescued: bool) -> void:
		events += 1
		var start := Time.get_ticks_usec()
		super.taunt(caster, rescued)
		elapsed += Time.get_ticks_usec() - start

	func commit(key: String, taunted: bool) -> void:
		events += 1
		var start := Time.get_ticks_usec()
		super.commit(key, taunted)
		elapsed += Time.get_ticks_usec() - start

	func resolve() -> void:
		events += 1
		var start := Time.get_ticks_usec()
		super.resolve()
		elapsed += Time.get_ticks_usec() - start

	func finish(field: Control) -> Array[Dictionary]:
		var start := Time.get_ticks_usec()
		var results := super.finish(field)
		final_us += Time.get_ticks_usec() - start
		return results


var times := PackedInt32Array()
var signature := 0


func _process(delta: float) -> void:
	var start := Time.get_ticks_usec()
	super._process(delta)
	times.append(Time.get_ticks_usec() - start)
	if times.size() % 30 == 0 or closed:
		var boss: Dictionary = enemies[0]
		signature = hash([signature, position_on_map, Game.player.hp, boss.at, boss.hp, threat.current(boss)])
		for actor: Dictionary in party.actors:
			signature = hash([signature, actor.at, actor.hp, actor.sp, actor.mp])


func _exit_tree() -> void:
	if obstacles is CountingArena:
		print("PROBE queries=", obstacles.queries, " collision_us=", obstacles.elapsed,
			" events=", raid_score.events, " contribution_us=", raid_score.elapsed, " rank_us=", raid_score.final_us)
	get_tree().record(times, signature)
