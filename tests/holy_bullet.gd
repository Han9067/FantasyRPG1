extends RefCounted


func run(suite: SceneTree) -> void:
	var game: Node = suite.game
	var original: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.player = original.duplicate(true)
	var p: Dictionary = game.player
	var skill: Dictionary = game.data.active.holy_bullet
	suite.check(skill.grade == "E" and skill.school == "신성 마법" and skill.cost == 6 and skill.cooldown == 0.5
		and skill.multiplier == 1.1 and skill.range == 640 and skill.speed == 480, "Holy Bullet sheet values")
	p.activeSkills = ["holy_bullet"]
	p.activeProgress = {"holy_bullet":{"level":0, "xp":0}}
	p.skills.holy_magic = {"level":4, "xp":0}
	p.skillCooldowns = {}
	p.attributes["int"] = 50
	p.attributes.luk = 5
	p.mp = 5
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions.filter(func(r): return r.id == "grassland")[0]
	field.size = Vector2(1920, 1080)
	suite.root.add_child(field)
	field.set_process(false)
	var skills = field.skills
	var origin: Vector2 = field._weapon_center()
	var point := origin + Vector2.RIGHT * 500
	var front: Dictionary = field._spawn("skeleton", field.position_on_map + Vector2(128, 0), "broadsword")
	var back: Dictionary = field._spawn("skeleton", field.position_on_map + Vector2(220, 0), "broadsword")
	field.enemies.assign([back, front])
	var hp: float = front.hp
	var other_hp: float = back.hp
	front.combat = front.combat.duplicate(true)
	front.combat.magicResistance = {"normal":75}
	suite.check(not skills.cast("holy_bullet", point) and p.mp == 5 and skills.missiles.is_empty(), "Holy Bullet requires MP")
	p.mp = 12
	suite.check(skills.cast("holy_bullet", point) and skills.missiles.size() == 1 and p.mp == 6
		and not skills.cast("holy_bullet", point) and p.skills.holy_magic.xp == 1 and p.activeProgress.holy_bullet.xp == 1,
		"Holy Bullet spends MP and awards practice only on successful cast")
	var power: float = game.stats().magicAttack * 1.1 * 1.08
	var shot: Dictionary = skills.missiles.front()
	suite.check(shot.at == origin and shot.remaining == 640 and is_equal_approx(shot.damage, power), "Holy Bullet uses holy passive")
	skills.advance(0.1)
	suite.check(shot.at.is_equal_approx(origin + Vector2.RIGHT * 48), "Holy Bullet moves 480 px/s")
	seed(638)
	var roll: float = field._damage_roll(power, front.combat.magicDefense)
	var luck: Dictionary = game.luck_stats()
	if randf() * 100.0 < luck.criticalChance:
		roll *= luck.criticalRate / 100.0
	var expected := maxi(1, floori(roll))
	seed(638)
	skills.advance(0.6)
	suite.check(skills.missiles.is_empty() and front.hp == hp - expected and back.hp == other_hp
		and front.get("status", {}).is_empty() and skills.visuals.back().id == "holy_bullet",
		"Holy Bullet ignores normal resistance and bursts only at the first hit, even across a slow frame")
	field.clock += 1.0
	skills.advance(1.0)
	suite.check(skills.visuals.is_empty() and game.element_multiplier({"magicResistance":{"holy":25}}, game.magic_element(skill.school)) == 0.75,
		"Holy Bullet flash expires and uses its own resistance")
	field.free()
	game.player = original
	game.log_entries.assign(journal)
