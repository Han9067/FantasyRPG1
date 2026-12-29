extends SceneTree

# godot --headless --script res://tests/corridor_benchmark.gd -- 3 60
# Pass trace as the third argument to include per-second positions.
func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var ui: Control = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	ui.hide()
	var replay = load("res://tests/corridor_trial.gd").new()
	replay.setup(ui)
	var args := OS.get_cmdline_user_args()
	var rounds := int(args[0]) if args else 1
	var rate := int(args[1]) if args.size() >= 2 else 60
	var bad := false
	for i in rounds:
		for name in ["crypt","turn","single","cave","halt"]:
			var f: Control = replay.enter(root, name, load("res://scripts/expedition.gd"))
			var team: Array = f.party.actors + f.field_companions
			if team.size() != 9 or f.field_companions.size() != 6:
				quit(1)
				return
			var us := PackedInt64Array()
			var prev := PackedVector2Array()
			var lag := PackedFloat32Array()
			var at_rest := -1
			var walls := 0
			var jumps := 0
			var overlaps := 0
			var long_frames := 0
			var routes := 0
			var final_gap := 0.0
			var rear := 0
			var peak := 0.0
			for actor: Dictionary in team:
				prev.append(actor.at)
			for tick in 28 * rate:
				var cost: int = replay.step(f, 1.0 / rate)
				if replay.index == replay.path.size() and at_rest == -1:
					at_rest = tick
				if tick >= rate and at_rest < 0:
					us.append(cost)
				var largest := 0.0
				var tight := false
				var trace := ""
				for j in team.size():
					var actor: Dictionary = team[j]
					var pos: Vector2 = actor.at
					if not f._passable(pos):
						walls += 1
					if pos.distance_to(prev[j]) > 90:
						jumps += 1
					prev[j] = pos
					if actor.repath_at == f.clock + 0.8:
						routes += 1
					largest = maxf(largest, pos.distance_to(f.position_on_map))
					for k in j:
						if pos.distance_squared_to(prev[k]) < 32 * 32:
							tight = true
					if args.has("trace") and tick % rate == 0:
						trace += " %d,%d" % [pos.x,pos.y]
				if tick % rate == 0 and args.has("trace"):
					print(name," ",tick / rate," ",f.position_on_map.round()," ",snappedf(f.party.column,0.1)," ",trace)
				if tight:
					overlaps += 1
				if largest > 512:
					long_frames += 1
				if at_rest == -1:
					lag.append(largest)
				peak = maxf(peak, largest)
				if at_rest >= 0 and tick >= at_rest + 4 * rate:
					final_gap = largest
					for a in team:
						if a.at.distance_to(f.position_on_map) > 384:
							rear += 1
					break
			us.sort()
			lag.sort()
			print("ROUTE ",JSON.stringify({"name":name,"run":i,"hz":rate,"arrived":at_rest,"walls":walls,
				"jumps":jumps,"routes":routes,"peak":roundi(peak),"p95_gap":roundi(lag[int(lag.size()*0.95)]),
				"long":long_frames,"overlap":overlaps,"end":roundi(final_gap),"rear":rear,
				"p50":us[us.size()/2],"p95":us[int(us.size()*0.95)],"frames":us.size()}))
			bad = bad or at_rest < 0 or walls > 0 or jumps > 0
			if args.has("verify"):
				bad = bad or peak > 512 or (rear > 0 and name != "halt")
			f.free()
	quit(int(bad))
