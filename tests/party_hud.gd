extends RefCounted


func run(suite: SceneTree) -> void:
	var game: Node = suite.game
	var original: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.player = original.duplicate(true)
	var p: Dictionary = game.player
	p.party = {"members":["루크", "리아", "실버스텔라"]}
	p.erase("npcResources")
	p.companions = [{"kind":"wolf", "hp":70}, {"kind":"wolf", "hp":40, "name":"별이"}]
	p.npcCompanions = {"luke":[{"kind":"boar", "hp":67}]}
	var field := _enter(suite)
	var hud: Control = field.party_hud
	var overlay := hud.get_parent()
	suite.check(overlay is CanvasGroup and is_equal_approx(overlay.self_modulate.a, 0.8),
		"portraits and HP bars share one 80 percent opacity layer")
	suite.check(hud.visible and hud.members == 3 and hud.rows.size() == 5 and field.field_companions.size() == 3,
		"calendar roster omits player and NPC-owned pets")
	suite.check(hud.size.x >= 246 and hud.size.y >= 5 * hud.STEP + hud.GAP,
		"opacity group includes all portrait and meter pixels")
	suite.check(hud.rows[0].title == "루크" and hud.rows[3].title == "늑대" and hud.rows[4].title == "별이"
		and not hud.scroll.visible, "party and named pets keep their roster order")
	var npc: Dictionary = field.party.actors[0]
	var pet: Dictionary = field.field_companions[0]
	field._hurt_companion(npc, 7)
	field._hurt_companion(pet, 5)
	field._update_hud()
	suite.check([hud.rows[0].hp, hud.rows[0].maximum, hud.rows[3].hp, hud.rows[3].maximum, hud.rows[4].hp]
		== [81, 88, 65, 80, 40], "damage and maximum HP are individual even for identical species")
	field.skills._heal(npc, 3)
	field.skills._heal(pet, 4)
	field._update_hud()
	suite.check(hud.rows[0].hp == 84 and hud.rows[3].hp == 69, "healing updates both gauges")
	var boss: Dictionary = field._spawn("gray_wolf", npc.at, "", true)
	field.enemies.append(boss)
	field._update_hud()
	suite.check(field.boss_targets.centers.is_empty(), "unaware bosses have no marker")
	field._engage(boss)
	field._update_hud()
	suite.check(field.boss_targets.centers.size() == 1, "boss marks the player during pursuit")
	npc.potion_counts.hp = 1
	field.threat.lock(field, boss, npc.id, 3.0)
	field._update_hud()
	suite.check(field.boss_targets.centers == PackedVector2Array([Vector2(286, 112)]), "taunt moves marker to Luke")
	npc.potion_counts.hp = 0
	field._update_hud()
	suite.check(hud.rows[0].empty_hp and hud.size.x >= hud.BOTTLE_X + hud.BOTTLE_SIZE
		and field.boss_targets.centers == PackedVector2Array([Vector2(318, 112)]),
		"the empty bottle fits the opacity group and the boss marker moves clear of it")
	field.threat.record(field, boss, pet, 500)
	field.clock += 3.1
	field.threat.review(field, boss)
	field._update_hud()
	suite.check(field.boss_targets.centers == PackedVector2Array([Vector2(286, 319)]), "only the selected wolf is marked")
	boss.hp = 0
	field._update_hud()
	suite.check(field.boss_targets.centers.is_empty(), "defeated bosses leave no marker")
	field._enter_floor(1, false)
	suite.check(is_same(hud.rows[3].actor, field.field_companions[0]) and not is_same(hud.rows[3].actor, pet)
		and hud.rows[3].hp == 69, "floor change rebinds new actors without resetting their HP")
	p.attributes.cha = 200
	var slime: Dictionary = field._spawn("slime", field.position_on_map + Vector2(43, 0))
	field.enemies.append(slime)
	field.skills.tame(slime, 0)
	field._update_hud()
	suite.check(hud.rows.size() == 6 and hud.rows.back().actor.kind == "slime", "taming appends a new portrait")
	for i in 12:
		field.add_field_companion({"kind":"boar", "hp":123}, field.position_on_map, 20 + i)
	field._update_hud()
	hud.scroll.value = hud.scroll.max_value
	suite.check(hud.scroll.visible and hud.scroll.value > 0 and hud.scroll.value + hud.scroll.page == 15
		and is_same(hud.rows[0].actor, npc), "only pets scroll when the list is long")
	suite.check(hud.position.y + hud.scroll.position.y + hud.scroll.size.y < field.combat_log.position.y,
		"pet list stops above the combat log")
	suite.check(hud.target_center(field.field_companions[0]) == Vector2.ZERO
		and hud.target_center(field.field_companions[2]) == Vector2.ZERO,
		"offscreen and NPC-owned pets have no target row")
	hud.scroll.value = 0
	suite.check(hud.target_center(field.field_companions[0]).x > hud.position.x + hud.scroll.position.x + hud.scroll.size.x + 17,
		"pet mark clears the scrollbar")
	hud.scroll.value = hud.scroll.max_value
	var previous_page: float = hud.scroll.page
	field.party.orders.toggle(field)
	field.player_stun_until = field.clock + 2.0
	field.player_stun_duration = 2.0
	field._update_hud()
	suite.check(hud.scroll.page < previous_page and hud.scroll.value + hud.scroll.page <= 15,
		"status cards shrink the visible pet rows")
	field.free()
	p.party = {"members":[]}
	p.companions = []
	p.npcCompanions = {}
	field = _enter(suite)
	suite.check(not field.party_hud.visible, "solo exploration has no empty roster")
	field.add_field_companion({"kind":"goblin", "hp":28}, field.position_on_map, 0)
	field._update_hud()
	suite.check(field.party_hud.visible and field.party_hud.members == 0 and field.party_hud.rows.size() == 1,
		"own pet can appear alone")
	field.free()
	game.player = original
	game.log_entries.assign(journal)


func _enter(suite: SceneTree) -> Control:
	var field: Control = load("res://scripts/expedition.gd").new()
	field.size = Vector2(1920, 1080)
	field.region = suite.game.data.regions.filter(func(r): return r.id == "grassland")[0]
	suite.root.add_child(field)
	field.set_process(false)
	field.enemies.clear()
	return field
