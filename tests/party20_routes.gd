extends RefCounted

const Orders := preload("res://scripts/party_orders.gd")
const Positions := preload("res://scripts/party_positions.gd")
const STEP := 1.0 / 60
const START := Vector2(672, 672)


func run(s: SceneTree) -> void:
	var original: Dictionary = s.game.player
	var history: Array = s.game.log_entries.duplicate()
	s.game.player = original.duplicate(true)
	var p: Dictionary = s.game.player
	p.party = {"members": ["루크", "실버스텔라", "리아"]}
	p.erase("npcResources")
	p.companions = [{"kind":"wolf", "hp":80}]
	p.npcCompanions = {}
	p.hp = s.game.stats().hp
	var f: Control = load("res://scripts/expedition.gd").new()
	f.size = Vector2(1920, 1080)
	f.region = s.game.data.regions.filter(func(r): return r.id == "grassland")[0]
	s.root.add_child(f)
	f.set_process(false)
	f.enemies.clear()
	f.floor_data.trees.clear()
	f.position_on_map = START
	var party = f.party
	party.formation.place(f, party.actors, false)
	_route_change(s, f)
	_narrow_pass(s, f)
	_rescue(s, f)
	_long_file(s, f)
	f.free()
	s.game.player = original
	s.game.log_entries.assign(history)


func _route_change(s: SceneTree, f: Control) -> void:
	var archer: Dictionary = f.party.actors[1]
	var foe: Dictionary = f._spawn("orc", START + Vector2(195, 0))
	archer.route = PackedVector2Array([START + Vector2(-120, 0)])
	archer.repath_at = f.clock + 0.8
	Orders._assign(archer, Orders.State.ENGAGE, foe)
	s.check(archer.route.is_empty() and archer.repath_at == 0, "new focus drops old formation detour")
	archer.route.append(START)
	Orders._assign(archer, Orders.State.ENGAGE, foe)
	s.check(archer.route.size() == 1, "retained focus keeps its current route")
	Orders._assign(archer, Orders.State.FOLLOW)
	# Reserve the other seven sectors for the same target. The last legal
	# approach may need a new route, but shouldn't be released every 350 ms.
	var a: Dictionary = f.party.actors[0]
	Orders._assign(a, Orders.State.ENGAGE, foe)
	Positions._reserve(f, a)
	var claim: int = a.station.index
	for i in 8:
		if i != claim:
			f.field_companions.append({"hp":1, "focus":foe, "station":{"index":i, "offset":Vector2.RIGHT.rotated(i*TAU/8)*180}})
	a.station.blocked = Positions.BLOCKED
	Positions._reserve(f, a)
	s.check(a.has("station") and a.station.index == claim and a.station.blocked == 0, "retry only legal melee approach")
	f.field_companions.resize(1)
	Orders._assign(a, Orders.State.FOLLOW)


func _narrow_pass(s: SceneTree, f: Control) -> void:
	var grid := AStarGrid2D.new()
	grid.cell_size = Vector2(64, 64)
	grid.offset = Vector2(32, 32)
	grid.region = Rect2i(0, 0, 40, 26)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	# One-tile high passage running east, then turning south.
	for x in range(5, 17):
		grid.set_point_solid(Vector2i(x, 9))
		if x != 16:
			grid.set_point_solid(Vector2i(x, 11))
	f.navigation = grid
	s.check(f._floor_clear(START, START + Vector2(64, 19)), "tile clearance accepts an open swept rectangle")
	s.check(not f._floor_clear(START, START + Vector2(64, 21)), "tile clearance keeps the foot margin at a wall")
	s.check(not f._floor_clear(START, START + Vector2(384, 192)), "no shortcut through the inside of a turn")
	var end := START + Vector2(384, 192)
	f._set_destination(end)
	var waypoint: Vector2 = f.walk_target
	s.check(not f.waypoints.is_empty(), "corner requires a detour")
	f.position_on_map += Vector2(48, 0)
	f._set_destination(end)
	s.check(f.walk_target == waypoint, "clicking the same goal preserves a reachable waypoint")
	f.position_on_map = START
	f.walk_target = Vector2(-1,-1)
	f.waypoints.clear()
	f.party.formation.place(f, f.party.actors, false)
	f.skills.dash_direction = Vector2.RIGHT
	f.skills.dash_left = 96.0
	var column := false
	var through_wall := false
	for tick in 320:
		var direction := Vector2.DOWN if tick < 150 else Vector2.UP
		if f.skills.dash_left > 0:
			f.skills.advance_dash(STEP)
		elif tick < 90:
			f.position_on_map.x = minf(end.x, f.position_on_map.x + 4)
		elif tick < 210:
			f.position_on_map = f._move(f.position_on_map, direction * 3)
		f.clock += STEP
		f._tick_companions(STEP, 185)
		column = column or f.party.column > 0.8
		for actor in f.allied_units():
			through_wall = through_wall or not f._passable(actor.at)
	s.check(column and not through_wall, "dash, single file, corner and U-turn stay on walkable ground")
	s.check(f.allied_units().all(func(a): return a.at.distance_to(f.position_on_map) < 450),
		"no follower left at entrance after U-turn")
	f.navigation = null


func _rescue(s: SceneTree, f: Control) -> void:
	f.clock += 10.0
	f._update_camera()
	var a: Dictionary = f.party.actors[2]
	var formation = f.party.formation
	s.check(not formation._rejoin(f, a), "no visible teleport")
	a.at = f.world_size - Vector2(80, 80)
	a.last_combat = f.clock
	s.check(not formation._rejoin(f, a), "no rescue while in combat")
	f.clock += 5.0
	f.enemies.append(f._spawn("wolf", a.at + Vector2.LEFT * 150))
	s.check(not formation._rejoin(f, a), "no rescue beside a hostile")
	f.enemies.clear()
	a.progress_at = a.at
	a.blocked_time = 4.99
	formation._recover_path(f, a, STEP)
	s.check(a.at.distance_to(f.position_on_map) < 300 and f._passable(a.at), "safe offscreen rejoin after five seconds")


func _long_file(s: SceneTree, f: Control) -> void:
	# A full column has stopped just beyond the doorway. Trigger F without
	# another player step. Rear pets must not be routed back out of combat.
	for i in 7:
		var owner: String = ["player", "luke", "silverstella", "lia"][(i + 1) % 4]
		f.add_field_companion({"kind":"wolf", "hp":60}, START + Vector2(i * 62, 0), i + 1, owner)
	f.position_on_map = START
	var formation = f.party.formation
	formation.place(f, f.party.actors, false)
	formation.column = 1.0
	formation._hold_until = 900
	# Establish a real trail before checking the last rank. On floor entry
	# the rear now waits in the spawn lanes until there is room to follow.
	for i in 125:
		f.position_on_map += Vector2(6, 0)
		formation.advance(f, f.party.actors, STEP)
	formation.advance(f, f.party.actors, STEP)
	var tail: Dictionary = f.field_companions[-1]
	s.check(tail.goal.distance_to(f.position_on_map) > Orders.RECALL, "long column reproduces a distant tail")
	f.party.orders.toggle(f)
	formation.advance(f, f.party.actors, STEP)
	s.check(tail.goal.distance_to(f.position_on_map) < Orders.RANGED and f._passable(tail.goal),
		"rally brings the rear back within participation distance")
	f.party.orders.toggle(f)
	formation.advance(f, f.party.actors, STEP)
	var foe: Dictionary = f._spawn("orc", f.position_on_map + Vector2(128,0))
	f.enemies.append(foe)
	f._engage(foe)
	f.party.orders.contact(f, foe, f.party.orders.epoch)
	formation.advance(f, f.party.actors, STEP)
	s.check(tail.goal.distance_to(f.position_on_map) < Orders.RANGED, "contact also brings the tail forward")

	f.party.orders.enter(f.party.actors)
	f.field_companions.resize(6)
	formation.advance(f, f.party.actors, STEP)
	s.check(f.field_companions[-1].goal.distance_to(f.position_on_map) <= Orders.RECALL,
		"four adventurers and six pets fit within recall distance")
	for i in 32:
		formation.advance(f, f.party.actors, STEP)
	var slots := PackedVector2Array([f.position_on_map])
	for actor in f.allied_units():
		var goal: Vector2 = actor.goal
		s.check(goal.distance_to(f.position_on_map) < Orders.RANGED and f._passable(goal)
			and formation._free(goal, slots, 38), "stationary party can gather in free lanes")
		slots.append(goal)
