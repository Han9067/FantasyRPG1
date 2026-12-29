extends "res://tests/party20_benchmark.gd"

# 10 seeds rotate each species through every seat, including the NPC-owned ones.
# godot --headless --path . --script res://tests/pet07_benchmark.gd -- 10 woodland
# The perf mode runs the same field without event capture.
const SPECIES := ["wolf", "slime", "skeleton", "armored_spider", "boar", "orc",
	"giant_spider", "goblin", "blade_spider", "skeleton_elite"]
# Use -- 9 all extra for the remaining nine species in the catalog.
const EXTRA := ["mine_slime", "warg", "giant_warg", "gnoll", "bear", "dire_wolf",
	"swamp_slime", "lizardman", "forest_troll"]
var species := SPECIES


func run() -> void:
	game = root.get_node("Game")
	guild = root.get_node("Guild")
	var ui: Node = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	ui.hide()
	var args := OS.get_cmdline_user_args()
	if args.has("extra"):
		species = EXTRA
	var rounds := int(args[0]) if args else species.size()
	trace = not args.has("perf")
	field_scene = load("res://tests/pet07_field.gd" if trace else "res://scripts/expedition.gd")
	seed(ROSTER_SEED)
	game.start({"name":"레온","age":23,"gender":0,"skin":1,"eye":2,"hair":7,"color":2,
		"attributes":{"vit":44,"str":44,"agi":35,"end":37,"for":10,"int":5,"cha":15,"luk":5},
		"armor":"Shirt","weapon":ui.sheet.weapons.TrainingSword,"difficulty":game.NORMAL}, 1)
	base = game.player.duplicate(true)
	base.adventurerRank = "D"
	base.items.clear()
	for slot: String in ["body", "left"]:
		var item: Dictionary = game._new_item("chain_mail" if slot == "body" else "footman_longsword_new")
		item.slot = slot
		base.items.append(item)
	game.player = base
	for j in 5:
		game.add_item("health")
	for stat: String in ["hp","sp","mp"]:
		base[stat] = game.stats()[stat]
	print("VERSION ", ProjectSettings.get_setting("application/config/version"))
	for scenario in ["woodland", "gray_wolf", "redmane_boar", "queen_spider"]:
		if args.size() > 1 and args[1] not in ["all", scenario]:
			continue
		for i in rounds:
			for count in [1, 2, 3, 4, 8]:
				if not trace and count not in [2, 8]:
					continue
				_sample(scenario, count, i)
			await process_frame
	print("FAILURES ", failures)
	quit(int(failures > 0))


func _sample(scenario: String, count: int, i: int) -> void:
	var hunt := scenario == "woodland"
	site = "woodland" if hunt else "grassland"
	game.player = base.duplicate(true)
	game.log_entries.clear()
	var p: Dictionary = game.player
	team = [] if count in [1, 3] else ROLES.duplicate()
	p.party = {"members":MEMBERS.slice(0, team.size())}
	p.companions = []
	p.npcCompanions = {}
	p.npcBags = {}
	for id in team:
		p.npcBags[id] = {"items":{"health":5,"magic":5}, "gold":0}
		game.gear.items(id)
	for j in count:
		var pets: Array = p.companions if team.is_empty() or j % 4 == 0 else p.npcCompanions.get_or_add(ROLES[j % 4 - 1], [])
		var stride := 3 if species == SPECIES else 4
		var kind: String = species[(i + j * stride) % species.size()]
		pets.append({"kind":kind,"hp":game.data.monsters[kind].max})
	region = game.data.regions.filter(func(r): return r.id == site)[0]
	p.city = region.city
	var f := _enter_site(i)
	_check(f.field_companions.size() == count, "missing pet")
	var boss := {}
	if not hunt:
		# Normal expedition to retain party HP scaling, no other enemies or respawns.
		f.enemies.clear()
		f.position_on_map = Vector2(1360,920)
		f.party.formation.place(f, f.party.actors, false)
		boss = f._spawn(scenario, f.position_on_map + Vector2(258, 0), "", true)
		f.enemies.append(boss)
	var roster: Array = f.field_companions.duplicate()
	var times := PackedInt32Array()
	var focused := {}
	for tick in (660 if hunt else 1500):
		if f.closed or (not hunt and boss.hp <= 0):
			break
		if tick % 6 == 0:
			if not f.loot_panel.pouch.is_empty():
				f._pickup()
			orders(f, false)
		var start := Time.get_ticks_usec()
		f._process(STEP)
		if not trace and tick >= 60:
			times.append(Time.get_ticks_usec() - start)
		elif trace:
			for a in roster:
				if a.has("focus"):
					focused[str(a.roster_index)] = true
	var result := {"case":scenario, "party":1+team.size(),"n":count,"seed":TRIAL_SEED+i,
		"seconds":f.clock, "defeated":not hunt and boss.hp<=0, "pets":[], "closed":f.closed}
	if trace:
		result.routes = 0
		for row in f.counters.values():
			result.routes += row.routes
		for a in roster:
			var key := str(a.roster_index)
			var hits: int = f.counters.get(key,{}).get("hits",0) if hunt else f.boss_hits.get(key,0)
			result.pets.append({"key":key,"kind":a.kind,"alive":a.hp>0,"focus":focused.has(key),"hits":hits})
	else:
		result.us = Array(times)
	print("PET07 ",JSON.stringify(result))
	if not f.closed:
		f._finish()
	f.free()
