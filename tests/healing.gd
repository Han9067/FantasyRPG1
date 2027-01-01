extends RefCounted


func run(suite: SceneTree) -> void:
	var game: Node = suite.game
	var original: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.player = original.duplicate(true)
	var p: Dictionary = game.player
	p.cityReputation[str(p.city)] = 0
	p.gold = 3000
	p.quickSlots[0] = null
	p.attributes["int"] = 30
	p.attributes.vit = 34
	p.mp = 100
	var book: Dictionary = game.data.items.book_heal
	var skill: Dictionary = game.data.active.heal
	suite.check(book.inventoryId == "SkillBook_Heal" and book.grade == "F" and book.weight == 0.5
		and book.effect == "회복 스킬 획득" and game.texture(skill.icon) != null, "Heal sheet and skill icon")
	suite.check(game.stock("bookstore").has("book_heal") and game.buy("bookstore", "book_heal")
		and p.gold == 0 and game.use_item(p.items.back()) and game.quantity("book_heal") == 0
		and p.activeSkills.has("heal") and p.quickSlots[0] == "skill:heal", "learn Heal at zero reputation")
	p.party = {"members":["루크"]}
	p.companions = [{"kind":"wolf", "hp":2}]
	p.npcCompanions = {"luke":[{"kind":"boar", "hp":3}]}
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions.filter(func(r): return r.id == "grassland")[0]
	field.size = Vector2(1920, 1080)
	suite.root.add_child(field)
	field.set_process(false)
	var skills = field.skills
	for pair: Array in [[0, 40], [10, 48], [20, 56]]:
		suite.check(skills.heal_amount(skill, 25, pair[0]) == pair[1] and skills.resource_cost(skill, pair[0]) == 20,
			"Heal growth with fixed MP at level %d" % pair[0])
	var npc: Dictionary = field.party.actors[0]
	var feet: Vector2 = npc.at
	var origin: Vector2 = field.position_on_map
	var enemy: Dictionary = field.enemies[0]
	enemy.at = origin + Vector2(110, 0)
	var enemy_hp: int = enemy.hp
	var own: Vector2 = field._player_body_bounds().get_center()
	p.hp = game.stats().hp
	npc.hp = 0
	suite.check(not skills.cast("heal", own) and not skills.cast("heal", feet)
		and not skills.cast("heal", enemy.at), "full HP, dead allies and enemies cannot be healed")
	npc.hp = npc.max_hp - 5
	npc.at = origin + Vector2(321, 0)
	suite.check(not skills.cast("heal", npc.at) and p.mp == 100 and not field.cooldowns.has("heal"),
		"invalid casts do not use MP or trigger cooldown")
	npc.at = feet
	p.mp = 19
	suite.check(not skills.cast("heal", feet) and p.mp == 19 and npc.hp == npc.max_hp - 5
		and not field.cooldowns.has("heal"), "insufficient MP leaves the ally untouched")
	p.mp = 100
	skills.select("heal", false)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = field.world_view.transform * (feet - Vector2(0, 24))
	field._gui_input(click)
	suite.check(skills.aiming == "" and npc.hp == npc.max_hp and p.mp == 80 and field.cooldowns.get("heal") == 4.0
		and enemy.hp == enemy_hp, "click heals only the selected ally, capped at missing HP")
	field.clock += 0.12
	skills.advance(0.12)
	suite.check(skills.healing.gesture > 0.9, "Heal casting gesture")
	p.hp -= 2
	suite.check(not skills.cast("heal", own) and p.mp == 80, "Heal cooldown")
	field.cooldowns.heal = 0.0
	field._cast_wheel_skill(own)
	suite.check(p.hp == game.stats().hp and p.mp == 60, "wheel self-heal")
	var expected := {}
	for pet: Dictionary in field.field_companions:
		field.cooldowns.heal = 0.0
		var key: Variant = pet.roster_index
		expected[key] = mini(skills.heal_limit(pet), pet.hp + skills.heal_amount(skill, game.stats().magicAttack, 0))
		suite.check(skills.cast("heal", field._enemy_bounds(pet).get_center()) and pet.hp == expected[key]
			and field.companion_hp[key] == pet.hp, "heal each owner's monster")
	suite.check(p.activeProgress.heal.xp == 4, "only successful heals advance skill XP")
	field._enter_floor(1, false)
	suite.check(expected.size() == 2 and field.field_companions.size() == 2
		and field.field_companions.all(func(pet): return pet.hp == expected[pet.roster_index])
		and skills.healing.gesture == 0 and p.mp == 20, "healed HP crosses floors, animation does not")
	_holy(suite, field)
	field.free()
	game.player = original
	game.log_entries.assign(journal)


func _step(field: Control, seconds: float) -> void:
	field.clock += seconds
	field.skills.advance(seconds)


func _holy(suite: SceneTree, field: Control) -> void:
	var game: Node = suite.game
	var p: Dictionary = game.player
	var skills = field.skills
	var npc: Dictionary = field.party.actors[0]
	var pet: Dictionary = field.field_companions[0]
	var enemy: Dictionary = field.enemies[0]
	var center := Vector2(640, 640)
	field.position_on_map = center
	p.mp = 200
	p.hp = game.stats().hp
	p.skills.holy_magic = {"level":0, "xp":0}
	for id in ["holy_heal", "regeneration", "healing_spring"]:
		if not p.activeSkills.has(id):
			p.activeSkills.append(id)
		p.activeProgress[id] = {"level":0, "xp":0}
		field.cooldowns.erase(id)
	npc.hp = npc.max_hp - 4
	npc.at = center + Vector2(321, 0)
	suite.check(not skills.cast("holy_heal", npc.at, npc) and not skills.cast("holy_heal", center)
		and not skills.cast("healing_spring", npc.at) and p.mp == 200 and p.skills.holy_magic.xp == 0,
		"out-of-range or full instant heal and invalid spring are free")
	npc.at.x -= 1
	suite.check(skills.cast("holy_heal", npc.at, npc) and npc.hp == npc.max_hp and p.mp == 168
		and field.cooldowns.holy_heal == 6 and skills.holy.gains[0].amount == 4, "holy heal at five tiles counts only restored HP")
	npc.hp -= 10
	suite.check(not skills.cast("holy_heal", npc.at, npc), "holy heal independent cooldown")
	var regen: int = skills.heal_amount(game.data.active.regeneration, game.stats().magicAttack, 0)
	var spring: int = skills.heal_amount(game.data.active.healing_spring, game.stats().magicAttack, 0)
	p.hp = 1
	suite.check(skills.cast("regeneration", field._player_body_bounds().get_center()) and p.mp == 150,
		"select self for regeneration")
	field.position_on_map += Vector2(410, 0)
	_step(field, 0.99)
	suite.check(p.hp == 1 and skills.healing.gesture == 0, "regeneration waits one second")
	_step(field, 2.01)
	suite.check(p.hp == 1 + 3 * regen, "regeneration follows the target and catches up after a slow frame")
	_step(field, 6.0)
	suite.check(p.hp == 1 + 8 * regen and p.mp == 150 and skills.holy.effects.is_empty(),
		"exactly eight HP pulses, no MP restoration")
	field.position_on_map = center
	npc.at = center + Vector2(160, 0)
	npc.hp = 1
	pet.at = center + Vector2(161, 0)
	pet.hp = 1
	enemy.at = center + Vector2(16, 0)
	enemy.hp = 1
	var start := int(p.hp)
	suite.check(skills.cast("healing_spring", center) and p.mp == 94 and field.cooldowns.healing_spring == 24,
		"plant a stationary healing spring")
	_step(field, 1.0)
	suite.check(p.hp == start + spring and npc.hp == 1 + spring and pet.hp == 1 and enemy.hp == 1,
		"spring includes radius boundary and excludes hostiles")
	field.position_on_map = center + Vector2(360, 0)
	npc.at = center + Vector2(200, 0)
	pet.at = center
	_step(field, 1.0)
	suite.check(p.hp == start + spring and npc.hp == 1 + spring and pet.hp == 1 + spring
		and field.companion_hp[pet.roster_index] == pet.hp, "check exits and entrants on each pulse and sync pet HP")
	npc.at = center
	pet.hp = 0
	_step(field, 9.0)
	suite.check(npc.hp == mini(npc.max_hp, 1 + 9 * spring) and pet.hp == 0 and skills.holy.effects.is_empty()
		and skills.holy.gains.is_empty(), "spring ends after ten pulses and never revives a pet")
	suite.check(p.skills.holy_magic.xp == 3 and p.activeProgress.healing_spring.xp == 1
		and p.activeProgress.regeneration.xp == 1, "practice once per cast regardless of ticks or targets")
	field.cooldowns.regeneration = 0.0
	npc.at = field.position_on_map + Vector2.LEFT * 48
	suite.check(skills.cast("regeneration", npc.at, npc), "cast regeneration on an NPC")
	npc.hp = 0
	_step(field, 1.0)
	suite.check(not skills.holy.effects.has("regeneration") and npc.hp == 0, "fallen target loses regeneration")
	field.cooldowns.healing_spring = 0.0
	suite.check(skills.cast("healing_spring", center + Vector2(360, 0)), "place spring before changing floors")
	field._enter_floor(0, true)
	suite.check(skills.holy.effects.is_empty() and skills.holy.gains.is_empty() and field.cooldowns.healing_spring == 24,
		"spring cleared on changing floors, cooldown retained")
