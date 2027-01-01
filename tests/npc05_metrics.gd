extends RefCounted

# Freeze skills on both sides to compare the combat AI independently of roster
# rolls. No production stats or skill definitions are altered.
static func train(npc: Dictionary) -> void:
	for skill in ["shield_block", "defensive_stance", "shield_bash"]:
		npc.skills.append({"id":skill, "level":2})


static func sample(actor: Dictionary, row: Dictionary) -> void:
	if actor.hp > 0:
		row.alive_ticks = row.get("alive_ticks", 0) + 1
	var ai = actor.get("shield_ai")
	if ai != null:
		row.shield = ai.casts
