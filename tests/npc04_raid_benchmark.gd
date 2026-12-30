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
