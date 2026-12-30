extends "res://tests/party18_balance.gd"

# Offline only. Copy this driver to the old checkout to compare the same seeds.
# godot --headless --path . --script res://tests/npc04_party_benchmark.gd -- 3
# Add "perf" to time the field without damage instrumentation.
const LOADOUTS := {
	"sword_shield":"falchion", "axe_shield":"footman_axe", "mace_shield":"iron_club",
	"dual":"falchion", "single":"falchion", "twohand":"claymore",
	"spear":"boar_spear", "polearm":"fauchard", "bow":"longbow", "staff":"bronze_decorated_staff"
}
const ENCOUNTERS := ["woodland", "gray_wolf", "redmane_boar", "queen_spider"]
const WINDOW := HZ * 3
const LIMIT := HZ * 15
var perf := false


func run() -> void:
	game = root.get_node("Game")
	guild = root.get_node("Guild")
	var ui: Node = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	ui.hide()
	var args := OS.get_cmdline_user_args()
	var rounds := maxi(1, int(args[0])) if args else 3
	perf = args.has("perf")
	field_scene = load("res://scripts/expedition.gd" if perf else "res://tests/party20_field.gd")
	seed(ROSTER_SEED)
	game.start({"name":"레온","age":23,"gender":0,"skin":1,"eye":2,"hair":7,"color":2,
		"attributes":{"vit":44,"str":44,"agi":35,"end":37,"for":10,"int":5,"cha":15,"luk":5},
		"armor":"Shirt","weapon":ui.sheet.weapons.TrainingSword,"difficulty":game.NORMAL}, 1, ROSTER_SEED)
	var p: Dictionary = game.player
	p.adventurerRank = "D"
	p.items.clear()
	for slot: String in ["body", "left"]:
		var item: Dictionary = game._new_item("chain_mail" if slot == "body" else "footman_longsword_new")
		item.slot = slot
		p.items.append(item)
	for j in 5:
		game.add_item("health")
	for stat: String in ["hp","sp","mp","actionPoints"]:
		p[stat] = game.stats()[stat]
	base = p.duplicate(true)
	print("VERSION ", ProjectSettings.get_setting("application/config/version"))
	for repeat in rounds:
		for encounter: String in ENCOUNTERS:
			for lineup in LOADOUTS.size():
				_battle(encounter, lineup, repeat)
				if failures:
					quit(1)
					return
			await process_frame
	print("FAILURES ", failures)
	quit(int(failures > 0))


# In-memory copies only. Rotate each loadout through all three formation seats.
func _prepare(i: int) -> Dictionary:
	game.player = base.duplicate(true)
	game.log_entries.clear()
	var p: Dictionary = game.player
	p.party = {"members":[]}
	p.companions = []
	p.npcCompanions = {}
	p.npcBags = {}
	team.clear()
	var choices := {}
	for slot in 3:
		var npc: Dictionary = p.randomNpcs[slot]
		var role: String = LOADOUTS.keys()[(i + 3 * slot) % LOADOUTS.size()]
		var gear := {"left":LOADOUTS[role],"body":"chain_mail"}
		npc.skills = []
		npc.attributes = {"vit":36,"str":36,"agi":32,"end":32,"for":10,"int":5,"cha":5,"luk":5}
		if role.ends_with("_shield"):
			gear.right = "kite_shield"
			npc.skills = [{"id":"taunt","level":1}]
		elif role == "dual":
			gear.right = "footman_axe"
		elif role == "bow":
			gear.right = "arrow"
		elif role == "staff":
			npc.attributes.merge({"str":16,"agi":15,"for":20,"int":32}, true)
			npc.skills = [{"id":"magic_arrow","level":5}]
		npc.level = 112
		npc.equipment = gear
		npc.erase("equipmentOptions")
		npc.erase("passives")
		for key in ["hp","mp","sp"]:
			npc.erase(key)
		choices[npc.id] = role
		team.append(npc.id)
		p.party.members.append({"id":npc.id,"name":npc.name})
		p.npcBags[npc.id] = {"items":{"health":5,"magic":5}, "gold":0}
		game.gear.items(npc.id)
	return choices


func _battle(encounter: String, lineup: int, repeat: int) -> void:
	var roles := _prepare(lineup)
	var hunt := encounter == "woodland"
	site = "woodland" if hunt else "grassland"
	region = game.data.regions.filter(func(r): return r.id == site)[0]
	game.player.city = region.city
	var index := repeat * LOADOUTS.size() + lineup
	var f := _enter_site(index)
	_check(f.field_companions.is_empty(), "unexpected pet")
	var boss := {}
	if not hunt:
		# Normal field mode with party HP scaling. Isolate one boss and its summons.
		f.enemies.clear()
		f.position_on_map = Vector2(1360,920)
		f.party.formation.place(f, f.party.actors, false)
		boss = f._spawn(encounter, f.position_on_map + Vector2.RIGHT.rotated(index * TAU / 10) * 258, "", true)
		f.enemies.append(boss)
	var rows := {}
	for a: Dictionary in f.party.actors:
		var role: String = roles[a.id]
		_check(a.equipment.left == LOADOUTS[role] and a.max_hp == 144, role + " stats")
		_check(a.combat.attacks.size() == (2 if role == "dual" else 1), role + " hands")
		_check(a.ranged == (role in ["bow","staff"]), role + " class")
		if role == "bow":
			_check(a.equipment.get("right") == "arrow", "missing arrow")
		elif role.ends_with("_shield"):
			_check(a.equipment.get("right") == "kite_shield" and f.Threat.taunt_level(a) == 1, "guard")
		rows[a.id] = {"role":role,"hits":0,"windows":0,"active":0,"casts":0,"survived":0,"failed":0}
	var samples_us := PackedInt32Array()
	var elapsed := 0
	for tick in LIMIT + HZ * 8:
		if f.closed or elapsed >= LIMIT or (not hunt and boss.hp <= 0):
			break
		if tick % 3 == 0:
			if not f.loot_panel.pouch.is_empty():
				f._pickup()
			orders(f, false)
		var start := Time.get_ticks_usec()
		f._process(1.0 / HZ)
		var micros := Time.get_ticks_usec() - start
		if elapsed == 0 and not f.enemies.any(func(e): return e.behavior == f.Behavior.CHASE):
			continue
		if perf:
			samples_us.append(micros)
		else:
			_observe_windows(f, rows, elapsed)
		elapsed += 1
	_check(elapsed > 0, "no encounter")
	var result := {"case":encounter,"seed":TRIAL_SEED + index,"frames":elapsed,"kills":_kills(),
		"defeated":not hunt and boss.hp <= 0,"closed":f.closed}
	if perf:
		result.us = Array(samples_us)
	else:
		for a: Dictionary in f.party.actors:
			var row: Dictionary = rows[a.id]
			row.alive = a.hp > 0
			row.received = f.counters.get(a.id,{}).get("received",0)
			row.erase("pending")
			row.erase("last_window")
			row.erase("down")
		result.actors = rows.values()
	print("PARTY04 ", JSON.stringify(result))
	if not f.closed:
		f._finish()
	f.free()


# Each living NPC enters one denominator per fixed 3 s window. The final
# partial window counts too. Track the full 3 s after a guard's taunt, with
# unresolved casts at the end censored. Hits include summoned targets.
func _observe_windows(f: Control, rows: Dictionary, elapsed: int) -> void:
	@warning_ignore("integer_division")
	var window := elapsed / WINDOW
	for a: Dictionary in f.party.actors:
		var row: Dictionary = rows[a.id]
		if row.has("down"):
			continue
		if elapsed % WINDOW == 0:
			row.windows += 1
		var hits: int = f.counters.get(a.id,{}).get("hits",0)
		if hits > row.hits and row.get("last_window",-1) != window:
			row.active += 1
			row.last_window = window
		row.hits = hits
		if a.get("taunt_started",-1) == f.clock:
			row.casts += 1
			row.pending = elapsed + WINDOW
		if row.has("pending") and (a.hp <= 0 or elapsed >= row.pending):
			if a.hp <= 0:
				row.failed += 1
			else:
				row.survived += 1
			row.erase("pending")
		if a.hp <= 0:
			row.down = true
