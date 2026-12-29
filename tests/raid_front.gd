extends SceneTree

# Real equipment, hit boxes and obstacles. Freeze only the knight's movement
# and retaliation to isolate the two rows and the timing of a handover.
const CENTER := Vector2(1152, 622)
const WALL := Vector2(1152, 295)
const DT := 1.0 / 30.0
var failures := 0
var field: Control
var boss: Dictionary
var fighters: Array
var hits := {}


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL ", message)
		failures += 1


func tick(frames: int) -> void:
	for frame in frames:
		field.clock += DT
		var hero: Vector2 = field.position_on_map
		field.company.advance(field, DT)
		check(field.position_on_map == hero, "an NPC moved the player")
		var used := {}
		for actor: Dictionary in fighters:
			check(field._passable(actor.at), "walkable position")
			if actor.has("station"):
				check(not used.has(actor.station.index), "duplicate claim")
				used[actor.station.index] = true
		if boss.has("pursuit"):
			for hit: Dictionary in boss.pursuit.hits:
				hits[hit.key] = true


func layout() -> Array:
	var counts := [0, 0, 0]
	for actor: Dictionary in fighters:
		if not actor.has("station"):
			counts[2] += 1
		elif actor.station.index < 8:
			counts[0] += 1
		else:
			counts[1] += 1
	print("inner / outer / waiting ", counts, "  attackers ", hits.size())
	return counts


func run() -> void:
	var game := root.get_node("Game")
	var ui: Control = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	game.start({"name":"레온","age":20,"gender":0,"skin":1,"eye":1,"armor":"Shirt","hair":1,"color":0,
		"attributes":{"vit":18,"str":26,"agi":23,"end":18,"for":10,"int":5,"cha":12,"luk":5},
		"weapon":ui.sheet.weapons.TrainingSword}, 1, 3978)
	game.player.adventurerRank = "G"
	game.raid.start()
	game.raid.join()
	while game.raid.recruit(0):
		pass
	game.raid.acknowledge("ready")
	game.raid.depart()
	ui._enter_field(ui.Expedition.RAID_TEST)
	field = ui.field
	field.set_process(false)
	check(field.party.actors.size() == game.raid.count() - 1, "registered humans only")
	boss = field.enemies[0]
	var rows := [{"actor":game.player}]
	var locals: Array = game.npc_roster(1)
	for i in 12:
		var npc: Dictionary = locals[i].duplicate(true)
		npc.equipment = {"left":"warhammer" if i < 8 else ["winged_spear", "poleaxe", "bardiche", "partisan"][i - 8]}
		npc.attributes.end = 100
		rows.append({"actor":npc, "is_ally":i == 0})
	field.party.actors.clear()
	field.company = field.RaidCompany.new(field, rows, field.RaidArena.formation(rows.size()))
	field.threat.enter(field)
	fighters = field.party.actors
	boss.at = CENTER
	boss.hp = 100000
	field.position_on_map = CENTER + Vector2.DOWN * 250
	field._engage(boss)
	tick(89)
	check(not field.company.engaged and hits.is_empty(), "opening grace")
	tick(140)
	check(layout() == [8, 4, 0] and hits.size() == 12, "center has twelve real hits")
	var front = field.company.front
	var owners: Array = fighters.map(func(a): return a.station.index if a.has("station") else -1)
	for i in 60:
		field.position_on_map = CENTER + Vector2(i * 5 - 150, 53)
		tick(1)
	check(front.player_blocks.count(1) == 0 and fighters.map(func(a): return a.get("station", {}).get("index", -1)) == owners, "passing through does not reshuffle")
	field.position_on_map = CENTER + front.offsets[2]
	tick(26)
	check(front.player_blocks[2] == 1 and not fighters.any(func(a): return a.get("station", {}).get("index") == 2), "yield after a stop")
	field.position_on_map += Vector2.DOWN * 155
	tick(30)
	check(layout() == [8, 4, 0], "reclaim after departure")
	for i in 65:
		boss.at = CENTER.lerp(WALL, (i + 1) / 65.0)
		tick(1)
	tick(95)
	check(layout() == [5, 4, 3], "north wall")
	var bench: Array = fighters.filter(func(a): return not a.has("station"))
	bench.sort_custom(func(a,b): return a.waiting_since < b.waiting_since or (a.waiting_since == b.waiting_since and a.ordinal < b.ordinal))
	var outgoing: Array = fighters.filter(func(a): return a.get("station", {}).get("index") == 0)
	if not outgoing.is_empty() and not bench.is_empty():
		var actor: Dictionary = outgoing[0]
		for i in 60:
			if actor.melee.active:
				break
			tick(1)
		check(actor.melee.active != null, "swing started")
		actor.sp = 0
		actor.spRecovering = true
		tick(1)
		check(not actor.melee.active or actor.has("station"), "finish the swing")
		tick(65)
		check(bench[0].get("station", {}).get("index") == 0 and not actor.has("station"), "oldest waiting replacement")
		check(bench[0].last_attack > field.clock - 1.2, "replacement actually attacks")
		actor.sp = actor.combat.sp
	else:
		check(false, "missing handover participants")
	boss.at = CENTER
	tick(130)
	check(layout() == [8, 4, 0], "return from wall")
	var ally: Dictionary = fighters[0]
	var point: Vector2 = ally.at
	field._party_command(field.party.orders.Command.STOP)
	tick(20)
	check(ally.at == point and not ally.has("focus") and fighters[1].has("focus"), "stop is local")
	field._party_command(field.party.orders.Command.HOLD)
	tick(15)
	check(ally.at == point and ally.raid_hold, "hold without advancing")
	field._party_command(field.party.orders.Command.RALLY)
	tick(15)
	check(ally.at != point and not ally.has("focus") and fighters[1].has("focus"), "recall only own ally")
	boss.hp = 0
	tick(2)
	check(not field.company.engaged and not fighters.any(func(a): return a.has("station") or a.has("focus")), "release on death")
	# A bottleneck can request twelve detours on one frame. Everyone must
	# eventually receive one, without ever blocking the player's own path.
	var routed := {}
	for actor: Dictionary in fighters:
		actor.at = Vector2(292, 336)
		actor.goal = Vector2(292, 516)
		actor.route.clear()
		actor.repath_at = 0.0
	for i in 12:
		# Isolate requests from the avoidance step, which otherwise moves
		# some of the test actors outside the shadow of the brazier.
		for actor: Dictionary in fighters:
			if not routed.has(actor.id):
				actor.at = Vector2(292, 336)
		tick(1)
		check(field.company._paths <= 2, "detour budget")
		for actor: Dictionary in fighters:
			if actor.repath_at > field.clock:
				routed[actor.id] = true
	check(routed.size() == fighters.size(), "path queue is fair")
	print("Raid front failures ", failures)
	quit(int(failures > 0))
