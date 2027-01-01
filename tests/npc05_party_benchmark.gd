extends "res://tests/npc04_party_benchmark.gd"

# Copy both NPC05 drivers and npc05_metrics.gd to the same location in the
# old checkout with the updated party20_field.gd hit counter. Run field timings
# separately from actor tracing. "control" keeps taunt but omits shield skills.
# godot --headless --script tests/npc05_party_benchmark.gd -- 3
# godot --headless --script tests/npc05_party_benchmark.gd -- 1 perf
# godot --headless --script tests/npc05_party_benchmark.gd -- 4 pressure
# godot --headless --script tests/npc05_party_benchmark.gd -- 3 control
const Metrics := preload("res://tests/npc05_metrics.gd")
var orcs := false
var pressure := false
var cleared := false
var control := false


func _prepare(i: int) -> Dictionary:
	var roles := super(i)
	if control:
		return roles
	for npc in game.player.randomNpcs.slice(0, 3):
		if roles[npc.id].ends_with("_shield"):
			Metrics.train(npc)
	return roles


func _battle(encounter: String, lineup: int, repeat: int) -> void:
	cleared = false
	control = OS.get_cmdline_user_args().has("control")
	if control and encounter != "queen_spider":
		return
	pressure = OS.get_cmdline_user_args().has("pressure")
	if pressure:
		if encounter == "woodland":
			super(encounter, lineup, repeat + 200)
		return
	super(encounter, lineup, repeat)
	if encounter == "woodland":
		# Reuse the same hunting controller, changing only the map and its seed.
		orcs = true
		super(encounter, lineup, repeat + 100)
		orcs = false


func _enter_site(i: int) -> Control:
	if orcs or pressure:
		site = "grassland" if pressure else "orc_forest"
		region = game.data.regions.filter(func(r): return r.id == site)[0]
		game.player.city = region.city
	# "case" in the NPC04 output labels both forests woodland.
	print("SITE ", "ambush" if pressure else site)
	var field := super(i)
	for actor in field.party.actors:
		_check(actor.potion_counts.hp == 5, "initial HP stock")
	if pressure:
		# Synthetic stress, reported separately from natural maps. Use four regular
		# giant spiders with normal player-count HP scaling at radius 104px.
		field.enemies.clear()
		field.position_on_map = Vector2(1360, 920)
		field.party.formation.place(field, field.party.actors, false)
		for j in 4:
			var angle := i * TAU / 10 + (j - 1.5) * 0.60
			var at: Vector2 = field.position_on_map + Vector2.RIGHT.rotated(angle) * 104
			_check(field._passable(at), "blocked pressure spawn")
			field.enemies.append(field._spawn("giant_spider", at))
	return field


func _observe_windows(f: Control, rows: Dictionary, elapsed: int) -> void:
	# Once the last spider dies, there is no next target. Exclude empty
	# windows and measure supplies at the end of combat.
	if cleared:
		return
	if pressure:
		cleared = not f.enemies.any(func(enemy): return enemy.hp > 0)
	super(f, rows, elapsed)
	for actor in f.party.actors:
		var row: Dictionary = rows[actor.id]
		row.hp_used = 5 - actor.potion_counts.hp
		Metrics.sample(actor, row)
