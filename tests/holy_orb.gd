extends RefCounted


func _advance(field: Control, now: float) -> void:
	var delta: float = now - field.clock
	field.clock = now
	field.skills.advance(delta)


func run(suite: SceneTree) -> void:
	var game: Node = suite.game
	var original: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.player = original.duplicate(true)
	var p: Dictionary = game.player
	p.activeSkills = ["holy_orb", "holy_buster"]
	p.activeProgress = {}
	p.skills.holy_magic = {"level":4, "xp":0}
	p.skillCooldowns = {}
	p.attributes["int"] = 50
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions.filter(func(r): return r.id == "grassland")[0]
	field.size = Vector2(1920, 1080)
	suite.root.add_child(field)
	field.set_process(false)
	field.clock = 0.0
	var origin := Vector2(960, 736)
	field.position_on_map = origin
	var near: Dictionary = field._spawn("skeleton", origin + Vector2(190, 0), "broadsword")
	var far: Dictionary = field._spawn("skeleton", origin + Vector2(230, 0), "broadsword")
	near.hp = 999
	far.hp = 999
	field.enemies.assign([far, near])
	var skills = field.skills
	var skill: Dictionary = game.data.active.holy_orb
	suite.check(skill.grade == "D" and skill.radius == 320 and skill.speed == 810 and skill.castDuration == 500
		and skill.effectDuration == 6000 and skill.burstInterval == 1 and skill.burstCount == 6, "Holy Orb sheet values")
	p.mp = 47
	suite.check(not skills.cast(skill.id, origin) and p.mp == 47 and skills.holy_cast.is_empty(), "Holy Orb requires 48 MP")
	p.mp = 120
	skills.select(skill.id, true)
	_advance(field, 0.15)
	suite.check(skills.aiming.is_empty() and skills.healing.gesture > 0 and p.mp == 72 and field.cooldowns.holy_orb == 16
		and not skills.can_use("holy_buster") and skills.missiles.is_empty(), "Holy Orb starts a self cast without click targeting")
	_advance(field, 0.5)
	var power: float = game.stats().magicAttack * 0.7 * 1.08
	suite.check(skills.can_use("holy_buster") and skills.missiles.size() == 1 and is_same(skills.missiles[0].target, near)
		and is_equal_approx(skills.missiles[0].damage, power), "Holy Orb releases the caster and aims at the nearest enemy")
	near.at.y += 45
	_advance(field, 0.85)
	suite.check(near.hp < 999 and far.hp == 999 and skills.missiles.is_empty(), "Holy Orb tracks one moving enemy")
	field.position_on_map = far.at
	_advance(field, 1.5)
	suite.check(skills.missiles.size() == 1 and is_same(skills.missiles[0].target, far)
		and skills.missiles[0].origin == far.at, "Holy Orb retargets from the caster's new position")
	field.party.orders.protect(field, far)
	_advance(field, 1.9)
	suite.check(far.hp == 999 and skills.missiles.is_empty(), "taming protection cancels a flying bolt")
	field.position_on_map = origin
	near.at = origin + Vector2(320, 0)
	_advance(field, 2.5)
	suite.check(skills.orb.shots == 3 and skills.missiles.size() == 1, "Holy Orb includes the exact five-tile boundary")
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, 50, 50)
	grid.update()
	grid.set_point_solid(Vector2i((origin + Vector2.RIGHT * 145) / 64.0))
	field.navigation = grid
	var hp: float = near.hp
	_advance(field, 3.5)
	suite.check(near.hp == hp and skills.orb.shots == 3 and skills.missiles.is_empty(), "walls block flying and future bolts")
	field.navigation = null
	near.at.x += 1
	_advance(field, 4.5)
	suite.check(skills.orb.shots == 3, "Holy Orb does not shoot beyond five tiles")
	near.at.x -= 1
	_advance(field, 6.0)
	suite.check(skills.orb.shots == 4 and skills.orb.next_index == 6 and near.hp < hp and p.mp == 72
		and p.activeProgress.holy_orb.xp == 1 and p.skills.holy_magic.xp == 1, "six chances, no saved shots or extra costs and XP")
	_advance(field, 6.5)
	suite.check(not skills.orb and skills.missiles.is_empty() and skills.visuals.is_empty(), "Holy Orb fades completely")
	_interruptions(suite, field, p)
	field.free()
	game.player = original
	game.log_entries.assign(journal)


func _interruptions(suite: SceneTree, field: Control, p: Dictionary) -> void:
	var skills = field.skills
	p.mp = 144
	field.cooldowns.holy_orb = 0
	skills.cast("holy_orb", field.position_on_map)
	skills.interrupt_motion()
	_advance(field, 7.5)
	suite.check(not skills.orb and skills.holy_cast.is_empty() and skills.missiles.is_empty()
		and p.mp == 96 and field.cooldowns.holy_orb == 16, "interrupted summon preserves cost and cooldown")
	for reset in [true, false]:
		field.cooldowns.holy_orb = 0
		skills.cast("holy_orb", field.position_on_map)
		_advance(field, field.clock + 0.5)
		skills.interrupt_motion()
		suite.check(skills.orb and skills.missiles.size() == 1, "released orb remains independent of the casting gesture")
		if reset:
			skills.reset()
		else:
			p.hp = 0
		_advance(field, field.clock + 0.1)
		suite.check(not skills.orb and skills.missiles.is_empty(), "floor reset or caster death ends orb and flight")
