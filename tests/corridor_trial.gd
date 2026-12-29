extends RefCounted

# Movement-only replay shared by the headless runner and a test-only Web entry.
const OWNERS := ["adventurer_197", "adventurer_207", "adventurer_283"]
const CRYPT := [Vector2(768,896), Vector2(768,512), Vector2(1664,512),
	Vector2(1664,1184), Vector2(2112,1184), Vector2(2112,896)]
const CAVE := [Vector2(434,900), Vector2(810,450), Vector2(1550,450), Vector2(1900,900), Vector2(2070,900)]
const TURN := [Vector2(768,896), Vector2(768,512), Vector2(1260,512),
	Vector2(768,512), Vector2(768,896), Vector2(390,896)]
const SINGLE := [Vector2(1056,928),Vector2(1056,416),Vector2(2016,416)]

var base: Dictionary
var path: Array
var index := 0


func setup(ui: Control) -> void:
	seed(187214)
	Game.start({"name":"레온","age":23,"gender":0,"skin":1,"eye":2,"hair":7,"color":2,
		"attributes":{"vit":44,"str":44,"agi":35,"end":37,"for":10,"int":5,"cha":36,"luk":5},
		"armor":"Shirt","weapon":ui.sheet.weapons.TrainingSword,"difficulty":Game.NORMAL}, 1, 3978)
	var p: Dictionary = Game.player
	p.party = {"members":[]}
	p.npcCompanions = {}
	p.companions = []
	for j in 3:
		var id: String = OWNERS[j]
		p.party.members.append({"id":id,"name":Game.social.person(id).name})
		p.npcCompanions[id] = [_pet(["slime","swamp_slime","wolf"][j])]
		p.companions.append(_pet(["wolf","slime","mine_slime"][j]))
	base = p.duplicate(true)


func _pet(kind: String) -> Dictionary:
	var m: Dictionary = Game.data.monsters[kind]
	return {"kind":kind,"level":m.level,"hp":m.max,"bond":35,"experience":0}


func enter(root: Node, scenario: String, scene: Script) -> Control:
	Game.player = base.duplicate(true)
	var site := "spider_cave" if scenario == "cave" else "crypt"
	path = {"crypt":CRYPT,"cave":CAVE,"turn":TURN,"single":SINGLE,"halt":[Vector2(1010,928)]}[scenario]
	index = 0
	var f := scene.new() as Control
	f.region = Game.data.regions.filter(func(r):return r.id == site)[0].duplicate(true)
	Game.player.city = f.region.city
	var floor_data: Dictionary = f.region.floors[0]
	floor_data.monsters.clear()
	if scenario in ["single", "halt"]:
		for y in 29:
			for x in 38:
				floor_data.walls[y * 38 + x] = (x <= 6 and y >= 11 and y <= 16) or (y == 14 and x <= 16) or (x == 16 and y >= 6 and y <= 14) or (y == 6 and x >= 16) or (x >= 27 and y >= 4 and y <= 9)
	f.size = Vector2(1920,1080)
	root.add_child(f)
	f.set_process(false)
	return f


func step(f: Control, delta: float) -> int:
	if index < path.size():
		f.walk_target = path[index]
		if f.position_on_map.distance_to(f.walk_target) < (1.0 if f.obstacles else 8.0):
			index += 1
			f.walk_target = path[index] if index < path.size() else Vector2(-1,-1)
	var t := Time.get_ticks_usec()
	f._process(delta)
	return Time.get_ticks_usec() - t


# For a temporary Web export only. Call after the main scene's first frame.
# Measure one simulation step per rendered frame, then benchmark the field
# logic in batches on each route. No profiler is included in the release.
func run_web(ui: Control) -> void:
	ui.hide()
	setup(ui)
	var scene = load("res://scripts/expedition.gd")
	var f: Control = enter(ui.get_tree().root, "crypt", scene)
	var draw_time := [0]
	f.world_view.draw.disconnect(f._draw_world)
	f.world_view.draw.connect(func():
		var start := Time.get_ticks_usec()
		f._draw_world()
		draw_time[0] = Time.get_ticks_usec() - start)
	var prev := 0
	var spans := []
	var draw := []
	var cost := []
	for tick in 196:
		if tick >= 60:
			await ui.get_tree().process_frame
		var t := Time.get_ticks_usec()
		var elapsed := step(f, 1.0 / 30)
		if tick >= 76:
			spans.append(t - prev)
			draw.append(draw_time[0])
			cost.append(elapsed)
		prev = t
		if tick % 40 == 0:
			print("WEBSTEP ",tick," ",f.position_on_map)
	print("WEBFRAME ",JSON.stringify({"span":spans,"us":cost,"draw":draw,"party":f.party.actors.size()+1,
		"pets":f.field_companions.size(),"last":[f.position_on_map.x,f.position_on_map.y]}))
	f.free()
	for place in ["crypt","turn","single","cave","halt"]:
		var times := []
		f = enter(ui.get_tree().root,place,scene)
		for tick in 720:
			if tick % 40 == 0:
				await ui.get_tree().process_frame
			var elapsed := step(f, 1.0 / 30)
			if index == path.size():
				break
			if tick >= 30:
				times.append(elapsed)
		print("WEBROUTE ",JSON.stringify({"name":place,"us":times,"ok":index == path.size()}))
		f.free()
	print("WEBPERF done")
