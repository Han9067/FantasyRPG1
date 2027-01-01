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
		suite.check(skills.support_amount(skill, 25, pair[0]) == pair[1] and skills.resource_cost(skill, pair[0]) == 20,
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
		expected[key] = mini(skills.heal_limit(pet), pet.hp + skills.support_amount(skill, game.stats().magicAttack, 0))
		suite.check(skills.cast("heal", field._enemy_bounds(pet).get_center()) and pet.hp == expected[key]
			and field.companion_hp[key] == pet.hp, "heal each owner's monster")
	suite.check(p.activeProgress.heal.xp == 4, "only successful heals advance skill XP")
	field._enter_floor(1, false)
	suite.check(expected.size() == 2 and field.field_companions.size() == 2
		and field.field_companions.all(func(pet): return pet.hp == expected[pet.roster_index])
		and skills.healing.gesture == 0 and p.mp == 20, "healed HP crosses floors, animation does not")
	_ward(suite, field)
	_instant_holy(suite, field)
	_holy(suite, field)
	_blessing(suite, field)
	field.free()
	game.player = original
	game.log_entries.assign(journal)


func _step(field: Control, seconds: float) -> void:
	field.clock += seconds
	field.skills.advance(seconds)


func _instant_holy(suite: SceneTree, field: Control) -> void:
	var game: Node = suite.game
	var p: Dictionary = game.player
	var skills = field.skills
	var npc: Dictionary = field.party.actors[0]
	var pet: Dictionary = field.field_companions[0]
	var other: Dictionary = field.field_companions[1]
	var enemy: Dictionary = field.enemies[0]
	var center := Vector2(640, 640)
	field.position_on_map = center
	p.mp = 100
	p.hp = game.stats().hp
	p.skills.holy_magic = {"level":0, "xp":0}
	for id in ["hemostasis", "mass_heal"]:
		if id not in p.activeSkills:
			p.activeSkills.append(id)
		p.activeProgress[id] = {"level":0, "xp":0}
		field.cooldowns.erase(id)
	var own: Vector2 = field._player_body_bounds().get_center()
	npc.hp = npc.max_hp - 3
	npc.at = center + Vector2.RIGHT * 80
	suite.check(not skills.cast("hemostasis", npc.at, npc) and not field.cooldowns.has("hemostasis")
		and p.mp == 100 and npc.hp == npc.max_hp - 3, "hemostasis requires bleeding")
	field._apply_bleed({}, "test")
	field._apply_poison({}, "test")
	suite.check(skills.cast("hemostasis", own) and field.player_bleed.is_empty() and not field.player_poison.is_empty()
		and p.mp == 90 and field.cooldowns.hemostasis == 5 and p.hp == game.stats().hp, "cleanse only bleed, including at full HP")
	field.player_poison.clear()
	_step(field, 0.51)
	suite.check(not skills.holy.effects.has("hemostasis"), "brief bandage fades within half a second")
	npc.erase("safe_until")
	field._apply_bleed(npc, "test")
	field.cooldowns.hemostasis = 0.0
	p.mp = 9
	suite.check(not skills.cast("hemostasis", npc.at, npc) and not npc.bleed.is_empty(), "not enough MP leaves bleed in place")
	p.mp = 100
	suite.check(skills.cast("hemostasis", npc.at, npc) and npc.hp == npc.max_hp and npc.bleed.is_empty(),
		"portrait cast stops NPC bleed and caps HP gain")
	_step(field, 1.6)
	field._tick_periodic_damage(npc.bleed, npc, "출혈")
	suite.check(npc.hp == npc.max_hp, "no remaining bleed tick after cure")
	pet.at = center + Vector2(64, 0)
	pet.hp = 1
	pet.erase("safe_until")
	field._apply_bleed(pet, "test")
	field.cooldowns.hemostasis = 0.0
	suite.check(skills.cast("hemostasis", pet.at, pet) and pet.bleed.is_empty() and pet.hp > 1
		and field.companion_hp[pet.roster_index] == pet.hp, "pet bleed cure syncs HP")
	_step(field, 1.6)
	var zone := center + Vector2.RIGHT * 320
	enemy.at = zone
	enemy.hp = 1
	npc.at = zone + Vector2.LEFT * 128
	pet.at = zone + Vector2.DOWN * 129
	other.at = zone + Vector2.UP * 36
	other.hp = 0
	p.mp = 100
	suite.check(not skills.cast("mass_heal", zone) and p.mp == 100 and not field.cooldowns.has("mass_heal"),
		"enemies, fallen allies and full HP allies alone cannot trigger a mass heal")
	npc.hp = 1
	pet.hp = 1
	pet.at.y -= 1
	var amount: int = skills.support_amount(game.data.active.mass_heal, game.stats().magicAttack, 0)
	suite.check(not skills.cast("mass_heal", zone + Vector2.RIGHT) and skills.cast("mass_heal", zone)
		and p.mp == 52 and field.cooldowns.mass_heal == 14, "mass heal uses five tile range and pays once")
	suite.check(skills.holy.gains.size() == 2 and npc.hp == mini(npc.max_hp, 1 + amount)
		and pet.hp == mini(pet.combat.max, 1 + amount) and other.hp == 0 and enemy.hp == 1,
		"both radius edges included, only living allies recover")
	p.hp = 1
	field.position_on_map = zone
	_step(field, 2.0)
	suite.check(p.hp == 1 and skills.holy.effects.is_empty() and skills.holy.gains.is_empty()
		and p.skills.holy_magic.xp == 4 and p.activeProgress.mass_heal.xp == 1, "mass heal is instant and trains only once")
	other.hp = 1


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
	var regen: int = skills.support_amount(game.data.active.regeneration, game.stats().magicAttack, 0)
	var spring: int = skills.support_amount(game.data.active.healing_spring, game.stats().magicAttack, 0)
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
	p.hp = 1
	p.mp = 200
	field.position_on_map = center
	for pass_index in 2:
		# Bypass cooldowns for the refresh probe only. Production cooldowns outlast both spells.
		field.cooldowns.clear()
		suite.check(skills.cast("regeneration", center, p) and skills.cast("healing_spring", center),
			"two independent holy buffs, cast %d" % (pass_index + 1))
		_step(field, 0.5)
		if pass_index == 0:
			suite.check(p.hp == 1, "no immediate periodic healing")
	suite.check(p.hp == 1 + regen + spring and skills.holy.effects.size() == 2,
		"recasts preserve both tick schedules without duplicating healing")
	_step(field, 8.0)
	suite.check(p.hp == 1 + 8 * regen + 9 * spring, "spring continues after regeneration expires")
	_step(field, 2.0)
	suite.check(p.hp == 1 + 8 * regen + 10 * spring, "overlapping effects stop at their own expiry")


func _ward(suite: SceneTree, field: Control) -> void:
	var game: Node = suite.game
	var p: Dictionary = game.player
	var skills = field.skills
	var holy = skills.holy
	var spell: Dictionary = game.data.active.divine_ward
	var npc: Dictionary = field.party.actors[0]
	var pet: Dictionary = field.field_companions[0]
	var center := Vector2(640, 640)
	field.position_on_map = center
	p.activeSkills.append(spell.id)
	p.skills.holy_magic = {"level":0, "xp":0}
	p.activeProgress[spell.id] = {"level":0, "xp":0}
	p.hp = game.stats().hp
	p.mp = 100
	npc.hp = npc.max_hp
	npc.erase("safe_until")
	npc.at = center + Vector2.RIGHT * 321
	suite.check(not skills.cast(spell.id, npc.at, npc) and p.mp == 100 and not field.cooldowns.has(spell.id),
		"ward rejects targets outside five tiles without spending MP")
	npc.at.x -= 1
	suite.check(skills.cast(spell.id, npc.at, npc) and p.mp == 74 and field.cooldowns[spell.id] == 16
		and p.skills.holy_magic.xp == 1 and p.activeProgress[spell.id].xp == 1 and not skills.cast(spell.id, npc.at, npc),
		"ward on a healthy NPC at max range, cooldown and practice")
	var cap: int = skills.support_amount(spell, game.stats().magicAttack, 0)
	suite.check(holy.ward_remaining(field, npc) == cap and skills.support_amount(spell, 25, 10, 20) == 57,
		"ward uses cast-time stats, both levels and floor")
	# Match the preview irrespective of fixture equipment.
	holy.begin(field, spell, npc, npc.at, 40)
	field._hurt_companion(npc, 15)
	suite.check(holy.ward_remaining(field, npc) == 25 and npc.hp == npc.max_hp, "ward refresh replaces capacity")
	field._hurt_companion(npc, 20)
	suite.check(holy.ward_remaining(field, npc) == 5 and npc.hp == npc.max_hp, "second hit absorbed")
	field._hurt_companion(npc, 30)
	suite.check(npc.hp == npc.max_hp - 25 and holy.ward_remaining(field, npc) == 0 and holy.ward.broken,
		"30 minus 5 reaches the warded NPC")
	suite.check(holy.ward.notice.label == "흡수 40", "simultaneous hits display total absorbed only")
	_step(field, 1.0)
	suite.check(holy.ward.is_empty() and npc.hp == npc.max_hp - 25, "broken ward never produces healing ticks")
	field.cooldowns.erase(spell.id)
	pet.at = center + Vector2.LEFT * 80
	pet.erase("safe_until")
	pet.hp = 2
	suite.check(skills.cast(spell.id, pet.at, pet), "ward a pet on low HP")
	field._hurt_companion(pet, 2)
	suite.check(pet.hp == 2 and holy.ward_remaining(field, pet) == cap - 2, "pet survives lethal hit")
	field.cooldowns.erase(spell.id)
	suite.check(skills.cast(spell.id, field._player_body_bounds().get_center()) and holy.ward_remaining(field, pet) == 0,
		"self cast does not leave another active ward")
	var initial: int = p.hp
	field._update_hud()
	suite.check(field.resources.hp.ward_bar.visible and field.status_cards.cards.any(func(c): return c.title == spell.name),
		"self ward appears on HUD and timed cards at full HP")
	field._apply_bleed({}, "test")
	field._apply_poison({}, "test")
	field.clock += 1
	field._tick_periodic_damage(field.player_bleed, {}, "출혈")
	field._tick_periodic_damage(field.player_poison, {}, "중독")
	suite.check(p.hp == initial and holy.ward_remaining(field, p) < cap and not field.player_bleed.is_empty()
		and not field.player_poison.is_empty(), "ward absorbs ticks and leaves both ailments")
	field.player_bleed.clear()
	field.player_poison.clear()
	holy.begin(field, spell, p, center, 40)
	field._take_monster_hit({"name":"test", "magicAttack":1}, 1.0, true)
	suite.check(p.hp == initial and holy.ward_remaining(field, p) == 39, "ward absorbs final magic damage")
	field.clock += 8.0
	field._hurt_player(3)
	field._update_hud()
	suite.check(p.hp == initial - 3 and not field.resources.hp.ward_bar.visible,
		"ward expires even when struck before next skill update")
	holy.begin(field, spell, p, center, 40)
	skills.reset()
	suite.check(holy.ward.is_empty() and not p.has("ward"), "reset clears ward without adding saved state")


func _blessing(suite: SceneTree, field: Control) -> void:
	var game: Node = suite.game
	var p: Dictionary = game.player
	var skills = field.skills
	var npc: Dictionary = field.party.actors[0]
	var pet: Dictionary = field.field_companions[0]
	var id := "divine_blessing"
	skills.reset()
	field.cooldowns.clear()
	for spell in [id, "body_enhancement", "divine_ward"]:
		if spell not in p.activeSkills:
			p.activeSkills.append(spell)
		p.activeProgress[spell] = {"level":0, "xp":0}
	p.attributes["for"] = 48
	p.skills.holy_magic = {"level":0, "xp":0}
	p.skills.aura = {"level":0, "xp":0}
	p.items = [{"type":"axe", "slot":"left"}, {"type":"sword", "slot":"right"}, {"type":"red_brigandine", "slot":"body"}]
	var base: Dictionary = game.stats()
	p.hp = base.hp
	p.mp = 192
	npc.hp = npc.max_hp
	npc.at = field.position_on_map + Vector2.RIGHT * 321
	suite.check(not skills.cast(id, npc.at, npc) and p.mp == 192 and not field.cooldowns.has(id),
		"blessing outside five tiles costs nothing")
	var own: Vector2 = field._player_body_bounds().get_center()
	suite.check(skills.cast(id, own) and not skills.cast(id, own) and p.mp == 160 and field.cooldowns[id] == 20
		and p.skills.holy_magic.xp == 1 and p.activeProgress[id].xp == 1, "blessing charges MP and trains once at full HP")
	field._update_hud()
	suite.check(field.status_cards.cards.any(func(card): return card.title == "신성한 축복" and card.buff),
		"self blessing shows a timed buff card")
	p.quickSlots[0] = "skill:" + id
	var saved := p.duplicate(true)
	suite.check(game._prepare_journey(saved, game.log_entries) and saved.quickSlots[0] == "skill:" + id
		and saved.activeProgress[id] == p.activeProgress[id] and saved.skillCooldowns[id] == 20
		and not saved.has("physical_buffs"), "blessing saves progress and cooldown without a permanent buff")
	var boosted: Dictionary = game.stats()
	suite.check(is_equal_approx(boosted.attack, base.attack * 1.10)
		and is_equal_approx(boosted.offhandAttack, base.offhandAttack * 1.10)
		and is_equal_approx(boosted.defense, base.defense * 1.15)
		and boosted.magicAttack == base.magicAttack and boosted.magicDefense == base.magicDefense,
		"blessing boosts physical defense and each hand exactly once")
	suite.check(skills.cast("divine_ward", own) and skills.cast("body_enhancement", own),
		"ward and body enhancement can coexist with blessing")
	field._hurt_player(1)
	var stronger: Dictionary = game.stats()
	suite.check(p.hp == base.hp and is_equal_approx(stronger.attack, base.attack * 1.12)
		and is_equal_approx(stronger.defense, base.defense * 1.20), "ward still absorbs and physical bonuses do not stack")
	_step(field, 11.99)
	suite.check(game.stats() == boosted, "blessing resumes after the stronger ten-second bonus ends")
	_step(field, 0.02)
	suite.check(game.stats() == base and not game.physical_buffs.has(id), "blessing expires after twelve seconds")

	# The original NPC stats and any in-flight attacks must remain unchanged.
	field.cooldowns.erase(id)
	npc.at.x -= 1
	var original: Dictionary = npc.combat
	var snapshot := original.duplicate(true)
	p.activeProgress[id].level = 25
	p.skills.holy_magic.level = 20
	suite.check(skills.cast(id, npc.at, npc) and is_equal_approx(npc.combat.attack, snapshot.attack * 1.14)
		and is_equal_approx(npc.combat.attacks[0].power, snapshot.attacks[0].power * 1.14)
		and is_equal_approx(npc.combat.defense, snapshot.defense * 1.19) and original == snapshot
		and game.stats() == base, "NPC receives capped skill and passive bonuses at exactly five tiles")
	# Simulate a different loadout arriving while a buffed arrow is already flying.
	var launched: Dictionary = npc.combat.attacks[0]
	var replacement := original.duplicate(true)
	replacement.attacks[0].power = 50.0
	replacement.attack = 50.0
	replacement.defense = 40.0
	npc.combat = replacement
	_step(field, 0.5)
	suite.check(is_equal_approx(npc.combat.attacks[0].power, 57.0)
		and is_equal_approx(npc.combat.defense, 47.6)
		and is_equal_approx(launched.power, snapshot.attacks[0].power * 1.14), "new gear is buffed once and old spec survives")
	_step(field, 11.51)
	suite.check(is_same(npc.combat, replacement) and npc.combat.attacks[0].power == 50.0
		and npc.combat.defense == 40.0, "expiration restores the new gear, not the pre-cast gear")
	field.cooldowns.erase(id)
	pet.at = field.position_on_map + Vector2.LEFT * 64
	pet.hp = 1
	var pet_base: Dictionary = pet.combat.duplicate(true)
	suite.check(skills.cast(id, pet.at, pet) and is_equal_approx(pet.combat.damage, pet_base.damage * 1.14)
		and is_equal_approx(pet.combat.defense, pet_base.defense * 1.19), "blessing boosts a pet's species attack and defense")
	_step(field, 2.0)
	skills.reset()
	suite.check(pet.hp == 1 and pet.combat == pet_base and field.cooldowns[id] == 20,
		"blessing never heals, and reset restores the pet without erasing cooldown")
