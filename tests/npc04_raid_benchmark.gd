extends "res://tests/raid_roles.gd"

# godot --headless --path . --script res://tests/npc04_raid_benchmark.gd -- trace 11
# Use perf in a separate invocation to time the production field without counters.
# Rotate through all 11 starting slots. Each trial is a fresh, unmodified knight.
const WEAPONS := [
	["sword_shield", "falchion", "kite_shield"], ["dual", "falchion", "footman_axe"],
	["axe_shield", "footman_axe", "kite_shield"], ["twohand", "claymore", ""],
	["staff", "silver_decorated_staff", ""], ["single", "falchion", ""],
	["spear", "langdebeve", ""], ["mace_shield", "iron_mace", "kite_shield"],
	["dual", "footman_axe", "falchion"], ["polearm", "fauchard", ""], ["bow", "longbow", "arrow"],
]
const STARTS := {
	"center":Vector2(1152, 640), "wall":Vector2(120, 635),
	"corner":Vector2(182, 506), "brazier":Vector2(352, 412),
}
const WINDOW := 3 * HZ
# Optional third argument for RAID 11-5. Run an identical driver on both builds.
# "equal" changes only the mace's outgoing power to the sword's. "dry" removes
# private consumables. "stock" supplies each adventurer from a private test bag.
var experiment := ""
var traced := true
var base: Dictionary
var scene: GDScript


func run() -> void:
	game = root.get_node("Game")
	ui = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	ui.hide()
	var args := OS.get_cmdline_user_args()
	experiment = args[2] if args.size() > 2 else ""
	traced = args.is_empty() or args[0] == "trace"
	var repeats := int(args[1]) if args.size() > 1 else 11
	scene = load("res://tests/party20_field.gd" if traced else "res://scripts/expedition.gd")
	role = "bow"
	seed(824501)
	if loadout(0).is_empty() or game.raid.count() != 12:
		printerr("Missing 12-person raid")
		quit(1)
		return
	game.raid.acknowledge("ready")
	if not game.raid.depart():
		printerr("Cannot depart")
		quit(1)
		return
	base = game.player.duplicate(true)
	print("VERSION ", ProjectSettings.get_setting("application/config/version"))
	for turn in repeats:
		for terrain: String in STARTS:
			if not _trial(terrain, turn):
				printerr("Invalid setup ", terrain, " ", turn)
				quit(1)
				return
		await process_frame
	quit()


func _equip(npc: Dictionary, kit: Array) -> void:
	# Standardized recruits. No dependence on initial volunteer gear or passives.
	npc.equipment = {"head":"bascinet", "body":"plate_armor", "feet":"greave", "hands":"gauntlet", "left":kit[1]}
	if not kit[2].is_empty():
		npc.equipment.right = kit[2]
	npc.equipmentOptions = {}
	npc.passives = {}
	npc.attributes = {"vit":50, "str":40, "agi":35, "end":35, "for":26, "int":5, "cha":10, "luk":10}
	npc.skills = []
	if kit[2] == "kite_shield":
		npc.attributes.vit = 90
		npc.skills = [{"id":"taunt", "level":1}]
	elif kit[0] == "staff":
		npc.attributes.str = 10
		npc.attributes.int = 40
		npc.skills = [{"id":"magic_arrow", "level":5}]
	elif kit[0] == "bow":
		npc.attributes.agi = 45
		npc.attributes.str = 30
	for key in ["hp", "mp", "sp"]:
		npc.erase(key)


func _trial(terrain: String, turn: int) -> bool:
	var battle_seed := 84000 + turn * 37 + STARTS.keys().find(terrain)
	seed(battle_seed)
	game.player = base.duplicate(true)
	game.log_entries.clear()
	game.player.npcResources = {}
	var field: Control = scene.new()
	field.region = ui.Expedition.RAID_TEST
	root.add_child(field)
	field.set_process(false)
	var boss: Dictionary = field.enemies[0]
	var center: Vector2 = STARTS[terrain]
	boss.at = center
	boss.home = center
	# The player starts in danger, then walks away and fires as a bow user.
	var line := Vector2.DOWN if terrain == "center" else Vector2.RIGHT
	if terrain in ["corner", "brazier"]:
		line = line.rotated(0.35)
	field.position_on_map = center + line * 120
	var slots := PackedVector2Array([field.position_on_map])
	var people: Array = game.raid.participants().duplicate(true)
	var results := {}
	for i in 11:
		var kit: Array = WEAPONS[(i + turn) % 11]
		var npc: Dictionary = people[i + 1].actor
		_equip(npc, kit)
		if experiment in ["dry", "stock"]:
			var bag := []
			if experiment == "stock":
				bag.append({"type":"health_greater","quantity":3})
				if kit[0] == "staff":
					bag.append({"type":"magic_lesser","quantity":3})
			game.player.get_or_add("npcBags", {})[npc.id] = {"items":bag}
		var dist := 155 if i < 5 else 235
		var angle := (i - 2) * 0.39 if i < 5 else (i - 7.5) * 0.32
		slots.append(center + line.rotated(angle) * dist)
		results[npc.id] = {"role":kit[0], "windows":0, "active":0, "offhand":0}
	for point in slots:
		if not field._passable(point):
			printerr("Blocked starting position ", point)
			return false
	field.party.actors.clear()
	field.company = field.RaidCompany.new(field, people, slots)
	field.threat.enter(field)
	var actors: Array = field.party.actors
	if actors.size() != 11 or results.size() != 11:
		return false
	for actor: Dictionary in actors:
		if actor.hp != actor.max_hp or actor.combat.attacks.size() != (2 if results[actor.id].role == "dual" else 1):
			return false
	if not experiment.is_empty():
		var reference := 0.0
		for a: Dictionary in actors:
			if results[a.id].role == "sword_shield":
				reference = a.combat.attacks[0].power
		for a: Dictionary in actors:
			var row: Dictionary = results[a.id]
			if experiment == "equal" and row.role == "mace_shield":
				a.combat.attacks[0].power = reference
			row.merge({"ally":a.member.is_ally,"power":a.combat.attacks[0].power,
				"target":0,"provoke":0,"hits_taken":[], "hp_used":0,"mp_used":0,
				"hp_left":a.get("potion_counts", {}).get("hp", 0),"mp_left":a.get("potion_counts", {}).get("mp", 0)})
	field.clock = 3.0
	field._set_destination(center + line * 315)
	var times := PackedInt32Array()
	var pending := {}
	var casts := 0
	var full := 0
	var frames := 0
	var worst := 0
	seed(battle_seed)
	for frame in 60 * HZ:
		if field.closed or boss.hp <= 0:
			break
		command(field, boss, frame)
		var start := Time.get_ticks_usec()
		field._process(1.0 / HZ)
		var elapsed := Time.get_ticks_usec() - start
		frames += 1
		worst = maxi(worst, field.company._paths)
		if not traced:
			times.append(elapsed)
			continue
		for actor: Dictionary in actors:
			var row: Dictionary = results[actor.id]
			if not experiment.is_empty():
				_sample(field, boss, actor, row, frame)
			var hits: int = field.counters.get(actor.id, {}).get("hits", 0)
			if hits > row.get("hits", 0):
				if not row.has("last") or row.last != floori(float(frame) / WINDOW):
					row.active += 1
					row.last = floori(float(frame) / WINDOW)
				if row.role == "dual" and actor.hand == 0:
					row.offhand += 1
				row.hits = hits
			if actor.get("taunt_started", -INF) == field.clock:
				casts += 1
				pending[actor.id] = frame
			if pending.has(actor.id):
				if actor.hp <= 0:
					pending.erase(actor.id)
				elif frame - pending[actor.id] >= WINDOW:
					full += 1
					pending.erase(actor.id)
			if actor.hp > 0:
				row.living = frames
	for actor: Dictionary in actors:
		var row: Dictionary = results[actor.id]
		row.alive = int(actor.hp > 0)
		if traced:
			# A unit killed during a window was alive at its start. Short final
			# windows count as well, including the lethal attack on the knight.
			row.windows = ceili(float(row.get("living", 0) + 1 - row.alive) / WINDOW)
			row.merge(field.counters.get(actor.id, {}), true)
			row.erase("last")
			if row.active > row.windows:
				return false
	var run_data := {"terrain":terrain, "turn":turn, "seed":battle_seed, "ticks":frames,
		"win":boss.hp <= 0, "closed":field.closed, "boss_hp":boss.hp, "paths":worst,
		"casts":casts, "full":full, "pending":pending.size(), "actors":results.values() if traced else [], "us":Array(times)}
	print("TRIAL ", JSON.stringify(run_data))
	field.free()
	return worst <= 2 and frames > 0


func _sample(field: Control, boss: Dictionary, actor: Dictionary, row: Dictionary, frame: int) -> void:
	var now: float = field.clock
	if field.threat.current(boss) == actor.id:
		row.target += 1
	if actor.get("taunt_started", -INF) == now:
		row.provoke += 1
	if actor.has("potion_counts"):
		for kind in ["hp", "mp"]:
			var count: int = actor.potion_counts[kind]
			if count > row[kind + "_left"]:
				push_error("Unexplained potion refill")
			row[kind + "_used"] += row[kind + "_left"] - count
			row[kind + "_left"] = count
	var received: int = field.counters.get(actor.id, {}).get("received", 0)
	if received > row.hits_taken.size():
		var phase := "lock" if boss.has("taunt_until") else ("grace" if boss.get("guard_after", 0) > now else "free")
		var source := "skill" if boss.technique.active() else "attack"
		while row.hits_taken.size() < received:
			row.hits_taken.append([frame, int(actor.hp), phase, source, row.hp_left, actor.get("hp_potion_until", -INF) > now])
