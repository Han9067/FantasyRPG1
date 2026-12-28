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
	field.free()
	game.player = original
	game.log_entries.assign(journal)
