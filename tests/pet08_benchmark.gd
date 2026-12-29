extends "res://tests/party20_benchmark.gd"

# Paired NPC-only outcomes. Run the same driver at both revisions.
# godot --headless --script res://tests/pet08_benchmark.gd -- 24 all
# Add "veteran" to repeat the two early rescue cases with a sturdier player.
const KINDS := ["slime", "wolf", "swamp_slime", "mine_slime"]
const SITES_08 := ["woodland", "orc_forest", "gray_wolf", "redmane_boar", "queen_spider"]
# Seed 3978. Leandro (staff), Blaine (axe) and Willow (bow) all own one pet.
const OWNERS := ["adventurer_197", "adventurer_207", "adventurer_283"]


func run() -> void:
	game = root.get_node("Game")
	guild = root.get_node("Guild")
	var ui: Node = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	ui.hide()
	var args := OS.get_cmdline_user_args()
	var rounds := int(args[0]) if args else 24
	var veteran := args.has("veteran")
	field_scene = load("res://tests/pet07_field.gd")
	seed(ROSTER_SEED)
	game.start({"name":"레온","age":23,"gender":0,"skin":1,"eye":2,"hair":7,"color":2,
		"attributes":{"vit":99 if veteran else 44,"str":80 if veteran else 44,"agi":35,"end":37,"for":10,"int":5,"cha":36,"luk":5},
		"armor":"Shirt","weapon":ui.sheet.weapons.TrainingSword,"difficulty":game.NORMAL}, 1, 3978)
	var p: Dictionary = game.player
	p.adventurerRank = "C"
	p.items.clear()
	var armor := "plate_armor" if veteran else "chain_mail"
	for slot: String in ["body", "left"]:
		var item: Dictionary = game._new_item(armor if slot == "body" else "footman_longsword_new")
		item.slot = slot
		p.items.append(item)
	for j in 5:
		game.add_item("health")
	for stat: String in ["hp","sp","mp"]:
		p[stat] = game.stats()[stat]
	for id in OWNERS:
		_check(game.social.pets(id).size() == 1 and game.npc_is_solo(id), "owner eligibility")
		var npc: Dictionary = game.social.person(id)
		_check(npc.skills.has({"id":"taming", "level":1}), "owner skill")
	base = p.duplicate(true)
	print("VERSION ", ProjectSettings.get_setting("application/config/version"))
	for scenario in SITES_08:
		if veteran and scenario not in ["queen_spider", "orc_forest"]:
			continue
		if args.size() > 1 and args[1] not in ["all", scenario]:
			continue
		for i in rounds:
			for count in [1, 3, 6]:
				_trial_pets(scenario, count, i)
			await process_frame
	print("FAILURES ", failures)
	quit(int(failures > 0))


func _pet(kind: String) -> Dictionary:
	var info: Dictionary = game.data.monsters[kind]
	return {"kind":kind,"name":info.name,"level":int(info.level),"hp":int(info.max),"bond":35,"experience":0}


func _trial_pets(scenario: String, count: int, i: int) -> void:
	var hunt := scenario in ["woodland", "orc_forest"]
	site = scenario if hunt else "grassland"
	game.player = base.duplicate(true)
	game.log_entries.clear()
	var p: Dictionary = game.player
	team = OWNERS.slice(0, mini(3,count))
	p.party = {"members":[]}
	p.companions = []
	p.npcCompanions = {}
	p.npcBags = {}
	# Each NPC gets each species equally often. Extra player pets create
	# crowding but are excluded from both numerators and denominators.
	for j in team.size():
		var id: String = team[j]
		p.party.members.append({"id":id,"name":game.social.person(id).name})
		p.npcBags[id] = {"items":{"health":5,"magic":5}, "gold":0}
		game.gear.items(id)
		p.npcCompanions[id] = [_pet(KINDS[(i+j)%4])]
		if count == 6:
			p.companions.append(_pet(KINDS[(i+j+2)%4]))
	region = game.data.regions.filter(func(r): return r.id == site)[0]
	p.city = region.city
	var f := _enter_site(i)
	_check(f.field_companions.size() == count, "pet count")
	var boss := {}
	if not hunt:
		f.enemies.clear()
		f.position_on_map = Vector2(1360,920)
		f.party.formation.place(f, f.party.actors, false)
		boss = f._spawn(scenario, f.position_on_map + Vector2(258,0), "", true)
		f.enemies.append(boss)
	var roster: Array = f.field_companions.filter(func(a): return a.owner_id != "player")
	_check(roster.size() == team.size(), "owner count")
	var rows := []
	for a in roster:
		rows.append({"owner":a.owner_id,"kind":a.kind,"targeted":false,"retreat":false,"last_hp":a.hp,"losses":[]})
	for tick in (900 if hunt else 1500):
		if f.closed or (not hunt and boss.hp <= 0):
			break
		if tick % 6 == 0:
			if not f.loot_panel.pouch.is_empty():
				f._pickup()
			orders(f, false)
		f._process(STEP)
		for j in roster.size():
			var a: Dictionary = roster[j]
			var row: Dictionary = rows[j]
			if a.has("focus"):
				row.targeted = true
			if row.last_hp > a.hp:
				row.losses.append([tick, row.last_hp, a.hp, row.retreat])
			row.last_hp = a.hp
			if a.get("retreating", false):
				row.retreat = true
	for j in roster.size():
		var a: Dictionary = roster[j]
		var key := str(a.roster_index)
		rows[j].alive = a.hp > 0
		rows[j].hits = f.counters.get(key,{}).get("hits",0) if hunt else f.boss_hits.get(key,0)
	print("PET08 ", JSON.stringify({"case":scenario, "n":count, "seed":TRIAL_SEED+i,"seconds":f.clock,
		"defeated":not hunt and boss.hp<=0, "closed":f.closed, "pets":rows}))
	if not f.closed:
		f._finish()
	f.free()
