extends "res://tests/party18_balance.gd"

# godot --headless --path . --script res://tests/party20_benchmark.gd -- perf 3
# Use "trace" for attribution or "tail" for a long file entering combat.
# Do not mix their instrumentation with timing samples.
const AREAS := ["grassland", "woodland", "camp", "fort", "crypt", "spider_cave"]
const ROLES := ["luke", "silverstella", "lia"]
const STEP := 1.0 / 60
var trace := false
var frames := 600


func run() -> void:
	game = root.get_node("Game")
	guild = root.get_node("Guild")
	var ui: Node = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	ui.hide()
	var args := OS.get_cmdline_user_args()
	var tail := args.size() > 0 and args[0] == "tail"
	trace = tail or (args.size() > 0 and args[0] == "trace")
	var rounds := int(args[1]) if args.size() > 1 else 3
	frames = int(args[2]) if args.size() > 2 else 600
	field_scene = load("res://tests/party20_field.gd" if trace else "res://scripts/expedition.gd")
	seed(ROSTER_SEED)
	game.start({"name":"레온","age":23,"gender":0,"skin":1,"eye":2,"hair":7,"color":2,
		"attributes":{"vit":44,"str":44,"agi":35,"end":37,"for":10,"int":5,"cha":15,"luk":5},
		"armor":"Shirt","weapon":ui.sheet.weapons.TrainingSword,"difficulty":game.NORMAL}, 1)
	var p: Dictionary = game.player
	p.adventurerRank = "D"
	p.items.clear()
	for slot: String in ["body", "left"]:
		var item: Dictionary = game._new_item("chain_mail" if slot == "body" else "footman_longsword_new")
		item.slot = slot
		p.items.append(item)
	for j in 5:
		game.add_item("health")
	for stat: String in ["hp","sp","mp"]:
		p[stat] = game.stats()[stat]
	base = p.duplicate(true)
	print("VERSION ", ProjectSettings.get_setting("application/config/version"))
	for i in rounds:
		if tail:
			_trial("grassland", 12, 1, i)
		else:
			for area: String in AREAS:
				_trial(area, 4, 0, i)
			for n in [1, 6, 8, 12]:
				_trial("woodland", n, 0, i)
			_trial("grassland", 4, 24, i)
		await process_frame
		print("MEM ", i, " ", Performance.get_monitor(Performance.OBJECT_NODE_COUNT), " ", OS.get_static_memory_usage())
	print("FAILURES ", failures)
	quit(int(failures > 0))


func _trial(area: String, n: int, crowd: int, i: int) -> void:
	site = area
	game.player = base.duplicate(true)
	game.log_entries.clear()
	var p: Dictionary = game.player
	team = ROLES.slice(0, mini(n - 1, 3))
	p.party = {"members":MEMBERS.slice(0, team.size())}
	p.companions = []
	p.npcCompanions = {}
	p.npcBags = {}
	for id in team:
		p.npcBags[id] = {"items":{"health":5,"magic":5}, "gold":0}
		game.gear.items(id)
	for j in maxi(n - 4, 0):
		var pets: Array = p.companions if j % 4 == 0 else p.npcCompanions.get_or_add(ROLES[j % 4 - 1], [])
		pets.append({"kind":"wolf","hp":80} if j % 2 == 0 else {"kind":"boar","hp":174})
	if area in ["camp","fort"]:
		p.city = 1
	else:
		region = game.data.regions.filter(func(r): return r.id == area)[0]
		p.city = region.city
	var f := _enter_site(i)
	_check(f.field_companions.size() == maxi(n - 4, 0), "pet count")
	if crowd:
		f.enemies.clear()
		f.position_on_map = Vector2(1360,920)
		f.party.formation.place(f, f.party.actors, false)
		if crowd == 1:
			# Stage the instant a column clears a corridor and the leader stops.
			var formation = f.party.formation
			formation.column = 1.0
			formation._hold_until = 1200
			formation.advance(f, f.party.actors, STEP)
			for a in f.allied_units():
				a.at = a.goal
		for j in crowd:
			var at: Vector2 = f.position_on_map + Vector2.RIGHT.rotated(j * TAU / 12) * (120 if j < 12 else 247)
			var foe: Dictionary = f._spawn(["goblin","wolf","bandit","giant_spider"][j % 4], at, ["axe","","bow",""][j % 4])
			foe.hp = 99999
			f.enemies.append(foe)
			f._engage(foe)
			f.party.orders.contact(f, foe, f.party.orders.epoch)
	var hp: int = p.hp
	var pets_observed := {}
	var samples := PackedInt32Array()
	var actors := {}
	for tick in frames + 60:
		if f.closed:
			break
		if crowd:
			p.hp = hp
			for actor in f.party.actors:
				actor.hp = actor.max_hp
		elif tick % 6 == 0:
			if not f.loot_panel.pouch.is_empty():
				f._pickup()
			orders(f, false)
		var start := Time.get_ticks_usec()
		f._process(STEP)
		var micros := Time.get_ticks_usec() - start
		if tick >= 60 and not trace:
			samples.append(micros)
		if trace:
			_observe(f, actors)
			for pet in f.field_companions:
				var row: Dictionary = pets_observed.get_or_add(str(pet.roster_index), {"blocked":0, "focus":0, "down":false})
				if pet.hp <= 0:
					row.down = true
				elif pet.has("focus"):
					row.focus += 1
				if pet.get("blocked_time", 0.0) >= 1.0:
					row.blocked += 1
	var result := {"area":area, "n":n, "crowd":crowd, "seed":i, "seconds":f.clock, "kills":_kills()}
	if trace:
		var farthest := 0.0
		for pet in f.field_companions:
			if pet.hp > 0:
				farthest = maxf(farthest, pet.at.distance_to(f.position_on_map))
		result.farthest_pet = farthest
		for id: String in actors:
			actors[id].erase("target")
		result.actors = actors
		result.contacts = f.counters
		result.pets = pets_observed
	else:
		result.us = Array(samples)
	print("TRIAL ", JSON.stringify(result))
	if not f.closed:
		f._finish()
	f.free()


func _observe(f: Control, actors: Dictionary) -> void:
	for a in f.party.actors:
		var row: Dictionary = actors.get_or_add(a.id, {"attacks":0,"taunts":0,"focuses":0,"before_attack":0,
			"first_sec":[], "blocked":0, "resource":0, "unclaimed":0, "cancelled":0, "stunned":0, "retreat":0,
			"no_sight":0, "cooldown":0, "approach":0, "delay":0, "range_wait":0, "draw":0, "charge":0.0})
		var foe: Dictionary = a.get("focus", {})
		var attack: bool = a.last_attack == f.clock and a.get("taunt_started", -INF) != f.clock
		if a.get("taunt_started", -INF) == f.clock:
			row.taunts += 1
		if a.ranged:
			if row.charge > 0 and a.shooter.charge == 0 and not attack:
				row.cancelled += 1
			row.charge = a.shooter.charge
		if not is_same(row.get("target"), a.get("focus")):
			if row.has("target") and not row.started and row.target.hp <= 0:
				row.before_attack += 1
			row.erase("target")
			if not foe.is_empty():
				row.target = foe
				row.focuses += 1
				row.since = f.clock
				row.started = false
		if a.hp <= 0:
			continue
		if a.get("blocked_time", 0.0) >= 1.0 or a.get("station", {}).get("blocked", 0.0) >= 0.35:
			row.blocked += 1
		if attack:
			row.attacks += 1
			if not foe.is_empty() and not row.started:
				row.first_sec.append(f.clock - row.since)
				row.started = true
		elif not foe.is_empty() and foe.hp > 0:
			if f.clock < a.get("stun_until", 0.0):
				row.stunned += 1
			elif a.ranged and a.shooter.retreating:
				row.retreat += 1
			elif f.clock < a.next_attack or f.clock - a.get("taunt_started", -INF) < 0.47:
				row.cooldown += 1
			elif not a.ranged and not a.has("station"):
				row.unclaimed += 1
			elif not f._clear_line(a.at, foe.at):
				row.no_sight += 1
			elif _short_on_resources(f, a):
				row.resource += 1
			elif a.ranged and a.shooter.charge > 0:
				row.draw += 1
			elif _too_far(f, a, foe):
				row.range_wait += 1
			elif a.walking:
				row.approach += 1
			else:
				row.delay += 1


func _short_on_resources(f: Control, actor: Dictionary) -> bool:
	if actor.ranged and not actor.shooter.bow:
		var level: int = actor.shooter._magic_level(actor)
		return level <= 0 or actor.mp < f.skills.resource_cost(game.data.active.magic_arrow, level)
	return actor.spRecovering or actor.sp < actor.combat.attacks[actor.hand].spCost


func _too_far(f: Control, actor: Dictionary, foe: Dictionary) -> bool:
	if actor.ranged:
		return actor.at.distance_to(foe.at) > (600.0 if f.party.orders.stationary() else actor.shooter.preferred)
	var hand = actor.melee.hands[actor.hand]
	var center: Vector2 = hand.center(actor)
	var bounds: Rect2 = f._enemy_bounds(foe)
	return center.distance_to(center.clamp(bounds.position, bounds.end)) > hand.reach + 1
