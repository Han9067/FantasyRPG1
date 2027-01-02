extends RefCounted


func run(suite: SceneTree) -> void:
	var game: Node = suite.game
	var original: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.player = original.duplicate(true)
	var p: Dictionary = game.player
	p.activeSkills = ["holy_arrow", "holy_buster"]
	p.activeProgress = {}
	p.skills.holy_magic = {"level":4, "xp":0}
	p.skillCooldowns = {}
	p.attributes["int"] = 50
	p.mp = 39
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions.filter(func(r): return r.id == "grassland")[0]
	field.size = Vector2(1920, 1080)
	suite.root.add_child(field)
	field.set_process(false)
	field.position_on_map = Vector2(960, 736)
	field.clock = 0.0
	_arrow(suite, field, p)
	_buster(suite, field, p)
	field.free()
	game.player = original
	game.log_entries.assign(journal)


func _arrow(suite: SceneTree, field: Control, p: Dictionary) -> void:
	var skill: Dictionary = suite.game.data.active.holy_arrow
	suite.check(skill.grade == "B" and skill.cost == 40 and skill.cooldown == 8 and skill.range == 640
		and skill.speed == 960 and skill.multiplier == 2.8 and skill.castDuration == 250, "Holy Arrow sheet values")
	var skills = field.skills
	var point: Vector2 = field._weapon_center() + Vector2.RIGHT * 500
	var front: Dictionary = field._spawn("skeleton", field.position_on_map + Vector2(216, 0), "broadsword")
	var back: Dictionary = field._spawn("skeleton", field.position_on_map + Vector2(305, 0), "broadsword")
	field.enemies.assign([back, front])
	var hp: float = front.hp
	var other_hp: float = back.hp
	suite.check(not skills.cast(skill.id, point) and p.mp == 39 and skills.holy_cast.is_empty(), "Holy Arrow requires 40 MP")
	p.mp = 120
	p.quickSlots[0] = "skill:holy_arrow"
	skills.select(skill.id, true)
	suite.check(skills.aiming == skill.id and p.mp == 120, "Holy Arrow waits for confirmation from skill bar")
	skills.aiming = ""
	suite.check(skills.cast(skill.id, point) and p.mp == 80 and field.cooldowns.holy_arrow == 8, "Holy Arrow commits MP and cooldown once")
	skills.held_slot = 0
	field.clock = 0.24
	skills.advance(0.24)
	suite.check(skills.missiles.is_empty() and not skills.holy_cast.is_empty() and not skills.can_use("holy_buster"),
		"Holy Arrow has no early hit or concurrent cast")
	field.clock = 0.26
	skills.advance(0.02)
	var power: float = suite.game.stats().magicAttack * 2.8 * 1.08
	suite.check(skills.missiles.size() == 1 and skills.missiles[0].ray.is_equal_approx(Vector2.RIGHT)
		and is_equal_approx(skills.missiles[0].damage, power), "Holy Arrow locks original aim and passive power")
	field.clock = 0.6
	skills.advance(0.34)
	suite.check(skills.missiles.is_empty() and front.hp < hp and back.hp == other_hp and skills.visuals.size() == 1,
		"Holy Arrow hits once in reverse spawn order without piercing")
	suite.check(p.mp == 80 and p.skills.holy_magic.xp == 1 and p.activeProgress.holy_arrow.xp == 1
		and not skills.cast(skill.id, point), "held key cannot bypass Holy Arrow cooldown")
	skills.held_slot = -1
	field.cooldowns.holy_arrow = 0
	front.at = field.position_on_map + Vector2(55, 0)
	hp = front.hp
	skills.cast(skill.id, point)
	field.clock = 0.86
	skills.advance(0.26)
	suite.check(front.hp < hp and back.hp == other_hp, "Holy Arrow also checks the space occupied by the forming arrow")
	field.cooldowns.holy_arrow = 0
	skills.cast(skill.id, point)
	skills.interrupt_motion()
	field.clock = 2.0
	skills.advance(1.14)
	suite.check(skills.holy_cast.is_empty() and skills.missiles.is_empty() and skills.visuals.is_empty()
		and p.mp == 0 and field.cooldowns.holy_arrow == 8, "interrupt cancels windup but preserves cost and cooldown")


func _buster(suite: SceneTree, field: Control, p: Dictionary) -> void:
	var skill: Dictionary = suite.game.data.active.holy_buster
	suite.check(skill.grade == "D" and skill.cost == 24 and skill.cooldown == 5 and skill.radius == 96
		and skill.castDistance == 384 and skill.multiplier == 1.2 and skill.impactDelay == 300, "Holy Buster sheet values")
	var skills = field.skills
	var center: Vector2 = field.position_on_map + Vector2.RIGHT * 384
	p.mp = 48
	field.enemies.clear()
	for offset in [Vector2.ZERO, Vector2.UP * 96, Vector2.DOWN * 96, Vector2.RIGHT * 96, Vector2.LEFT * 97]:
		var foe: Dictionary = field._spawn("skeleton", center + offset, "broadsword")
		foe.hp = 500
		field.enemies.append(foe)
	suite.check(not skills.cast(skill.id, center + Vector2.RIGHT) and p.mp == 48, "Holy Buster rejects targets beyond six tiles")
	suite.check(skills.cast(skill.id, center) and p.mp == 24 and field.cooldowns.holy_buster == 5,
		"Holy Buster confirms the destination and spends MP once")
	field.clock = 2.29
	skills.advance(0.29)
	suite.check(field.enemies.all(func(e): return e.hp == 500), "Holy Buster has no damage during windup")
	# One target leaves, another enters. A wall shields the one on the right.
	field.enemies[2].at.y += 1
	field.enemies[4].at.x += 1
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, 50, 50)
	grid.update()
	grid.set_point_solid(Vector2i((center + Vector2.RIGHT * 80) / 64.0))
	field.navigation = grid
	field.clock = 2.31
	skills.advance(0.02)
	var hp: Array = field.enemies.map(func(e): return e.hp)
	suite.check(hp[0] < 500 and hp[1] < 500 and hp[2] == 500 and hp[3] == 500 and hp[4] < 500
		and skills.visuals.size() == 4, "Holy Buster samples radius and sight at impact with a flash for each hit")
	field.navigation = null
	field.clock = 4.0
	skills.advance(1.69)
	suite.check(field.enemies.map(func(e): return e.hp) == hp and skills.visuals.is_empty()
		and p.activeProgress.holy_buster.xp == 1, "one explosion, no lingering damage or extra practice")
	field.cooldowns.holy_buster = 0
	skills.cast(skill.id, center)
	skills.reset()
	field.clock = 5.0
	skills.advance(1.0)
	suite.check(field.enemies.map(func(e): return e.hp) == hp and skills.holy_cast.is_empty(), "floor reset cancels pending explosion")
