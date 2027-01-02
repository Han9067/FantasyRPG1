extends RefCounted


func _advance(field: Control, now: float) -> void:
	var delta: float = now - field.clock
	field.clock = now
	field.skills.advance(delta)


func _enemy(field: Control, at: Vector2) -> Dictionary:
	var foe: Dictionary = field._spawn("skeleton", at, "broadsword")
	foe.hp = 500
	field.enemies.append(foe)
	return foe


func run(suite: SceneTree) -> void:
	var game: Node = suite.game
	var original: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.player = original.duplicate(true)
	var p: Dictionary = game.player
	p.activeSkills = ["holy_hammer"]
	p.activeProgress = {}
	p.skills.holy_magic = {"level":4, "xp":0}
	p.skillCooldowns = {}
	p.attributes["int"] = 50
	var skill: Dictionary = game.data.active.holy_hammer
	suite.check(skill.grade == "D" and skill.school == "신성 마법" and skill.resource == "mp"
		and skill.cost == 32 and skill.multiplier == 1.65 and skill.cooldown == 7 and skill.impactDelay == 400
		and skill.castType == "cone" and skill.radius == 192 and skill.angle == 120
		and skill.get("requiredWeapon", "") == "", "Holy Hammer sheet values and no weapon restriction")
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions.filter(func(r): return r.id == "grassland")[0]
	field.size = Vector2(1920, 1080)
	suite.root.add_child(field)
	field.set_process(false)
	field.enemies.clear()
	field.clock = 0.0
	field.position_on_map = Vector2(960, 736)
	_cone(suite, field, p)
	_obstacles_and_interruptions(suite, field, p)
	field.free()
	game.player = original
	game.log_entries.assign(journal)


func _cone(suite: SceneTree, field: Control, p: Dictionary) -> void:
	var skills = field.skills
	var point: Vector2 = field.position_on_map + Vector2.UP * 320
	p.mp = 31
	suite.check(not skills.cast("holy_hammer", point) and p.mp == 31 and skills.holy_cast.is_empty(),
		"Holy Hammer rejects insufficient MP")
	p.mp = 128
	skills.select("holy_hammer", true)
	suite.check(skills.aiming == "holy_hammer" and p.mp == 128, "Holy Hammer waits for a direction")
	skills.aiming = ""
	var origin: Vector2 = field.position_on_map + Vector2.RIGHT * 64
	var enters := _enemy(field, origin + Vector2.UP * 250)
	var leaves := _enemy(field, field.position_on_map + Vector2.UP * 80)
	var hits := [enters]
	var misses := [leaves, _enemy(field, origin + Vector2.DOWN * 40)]
	for side in [-1, 1]:
		hits.append(_enemy(field, origin + Vector2.UP.rotated(side * PI / 3) * 128))
		misses.append(_enemy(field, origin + Vector2.UP.rotated(side * deg_to_rad(61)) * 128))
	suite.check(skills.cast("holy_hammer", point) and p.mp == 96 and field.cooldowns.holy_hammer == 7,
		"Holy Hammer takes a direction beyond its reach and commits its cost once")
	# Movement changes the cone's origin, but aiming elsewhere cannot rotate the windup.
	field.position_on_map = origin
	field.aim_direction = Vector2.DOWN
	_advance(field, 0.399)
	suite.check(field.enemies.all(func(e): return e.hp == 500), "Holy Hammer has no early hit")
	enters.at = origin + Vector2.UP * 192
	leaves.at = origin + Vector2.UP * 193
	_advance(field, 0.4)
	suite.check(hits.all(func(e): return e.hp < 500) and misses.all(func(e): return e.hp == 500),
		"Holy Hammer samples the current cone at 0.4s including its three-tile and both 60-degree edges")
	for foe: Dictionary in hits:
		var labels: Array = field.effects.filter(func(fx): return is_same(fx.get("actor"), foe))
		suite.check(labels.size() == 1, "Holy Hammer head and wave deal one hit per target")
	var hp: Array = field.enemies.map(func(e): return e.hp)
	_advance(field, 1.8)
	suite.check(field.enemies.map(func(e): return e.hp) == hp and p.activeProgress.holy_hammer.xp == 1
		and p.skills.holy_magic.xp == 1 and not skills.cast("holy_hammer", point) and p.mp == 96,
		"Holy Hammer afterglow cannot repeat damage, practice or casting during cooldown")


func _obstacles_and_interruptions(suite: SceneTree, field: Control, p: Dictionary) -> void:
	var skills = field.skills
	var origin: Vector2 = field.position_on_map
	var point := origin + Vector2.RIGHT * 176
	field.enemies.clear()
	var blocked := _enemy(field, point)
	var visible := _enemy(field, origin + Vector2(80, -90))
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, 50, 50)
	grid.update()
	grid.set_point_solid(Vector2i((origin + Vector2.RIGHT * 96) / 64.0))
	field.navigation = grid
	field.cooldowns.holy_hammer = 0
	skills.cast("holy_hammer", point)
	_advance(field, 2.3)
	suite.check(blocked.hp == 500 and visible.hp < 500, "Holy Hammer checks each enemy's line of sight independently")
	field.navigation = null
	for reset in [false, true]:
		field.cooldowns.holy_hammer = 0
		var mp: float = p.mp
		suite.check(skills.cast("holy_hammer", point), "Holy Hammer begins a new windup")
		if reset:
			skills.reset()
		else:
			skills.interrupt_motion()
			suite.check(p.mp == mp - 32 and field.cooldowns.holy_hammer == 7, "interrupted hammer keeps MP cost and cooldown")
		_advance(field, field.clock + 1.0)
		suite.check(skills.holy_cast.is_empty() and blocked.hp == 500, "interruption and floor changes cancel pending impact")
