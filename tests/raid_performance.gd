extends "res://tests/npc04_raid_benchmark.gd"

# godot --headless --path . --script res://tests/raid_performance.gd -- 3
# Add "count" to profile collision and contribution separately from production timings.
# Replay NPC 04's four 12-person scenarios. CPU only, without rendering,
# test input, loading, hashing or settlement. Use the same seeds on both builds.
var samples := {}
var place := ""
var counting := false


func command(field: Control, boss: Dictionary, frame: int) -> void:
	if frame == 0 and counting:
		field.obstacles = scene.CountingArena.new()
		field.navigation = field.obstacles.movement
		# Keep the original ledger for pre-combat setup, before the test
		# clock skips to the first decision and the real actors are swapped in.
		var score = scene.MeasuredScore.new()
		score.begin(field)
		score._start = field.raid_score._start
		field.raid_score = score
	if not field.raid_spectating:
		super.command(field, boss, frame)


func record(times: PackedInt32Array, signature: int) -> void:
	print("CHECK ", place, " ", times.size(), " ", signature)
	samples[place].append_array(times)
	samples.all.append_array(times)


func run() -> void:
	game = root.get_node("Game")
	ui = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	ui.hide()
	traced = false
	scene = load("res://tests/raid_performance_field.gd")
	role = "bow"
	seed(824501)
	if loadout(0).is_empty() or game.raid.count() != 12:
		quit(1)
		return
	game.raid.acknowledge("ready")
	if not game.raid.depart():
		quit(1)
		return
	base = game.player.duplicate(true)
	var args := OS.get_cmdline_user_args()
	var rounds := int(args[0]) if not args.is_empty() else 3
	counting = args.has("count")
	samples.all = PackedInt32Array()
	for terrain: String in STARTS:
		samples[terrain] = PackedInt32Array()
	for turn in rounds:
		for terrain: String in STARTS:
			place = terrain
			if not _trial(terrain, turn):
				quit(1)
				return
		await process_frame
	for key: String in samples:
		var times: PackedInt32Array = samples[key]
		if times.is_empty():
			quit(1)
			return
		times.sort()
		var total := 0
		for t in times:
			total += t
		print("PROBE_US " if counting else "CPU_US ", key, " n=", times.size(), " mean=", snappedf(float(total) / times.size(), 0.01),
			" p50=", times[ceili(times.size() * 0.5) - 1], " p95=", times[ceili(times.size() * 0.95) - 1],
			" p99=", times[ceili(times.size() * 0.99) - 1])
	quit()
