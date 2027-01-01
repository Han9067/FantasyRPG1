extends RefCounted


func run(suite: SceneTree) -> void:
	var game: Node = suite.game
	var original: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.player = original.duplicate(true)
	var p: Dictionary = game.player
	p.quickSlots[0] = null
	p.gold = 100000
	p.cityReputation[str(p.city)] = 0
	suite.check(game.buy("bookstore", "book_taunt") and game.use_item(p.items.back())
		and p.activeSkills.has("taunt") and p.quickSlots[0] == "skill:taunt", "learn Taunt from the F book")
	p.sp = 40
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions.filter(func(r): return r.id == "grassland")[0]
	field.size = Vector2(1920, 1080)
	suite.root.add_child(field)
	field.set_process(false)
	field.enemies.clear()
	var origin: Vector2 = field.position_on_map
	var outside: Dictionary = field._spawn("wolf", origin + Vector2(120, 120))
	var dead: Dictionary = field._spawn("wolf", origin + Vector2(70, 60))
	dead.hp = 0
	field.enemies.append_array([outside, dead, {"egg":true, "hp":1, "at":origin}])
	field._use_slot(0)
	suite.check(p.sp == 40 and not field.cooldowns.has("taunt"), "no valid Taunt targets")
	var first: Dictionary = field._spawn("wolf", origin + Vector2(160, 0))
	var second: Dictionary = field._spawn("slime", origin + Vector2(0, 90))
	second.behavior = field.Behavior.CHASE
	field.skills.apply_status(second, "중독", 0)
	var hp: float = first.hp
	field.enemies.append_array([first, second])
	field._cast_wheel_skill(Vector2.ZERO)
	suite.check(first.behavior == field.Behavior.CHASE and first.hp == hp and first.notice_until == field.clock + 1.1
		and first.taunt_until == field.clock + 3 and second.taunt_until == first.taunt_until
		and second.status.has("중독") and not outside.has("taunt_until") and not dead.has("taunt_until"),
		"circular Taunt alerts idle and engaged enemies without damaging or clearing status")
	suite.check(p.sp == 36 and field.cooldowns.taunt == 8 and not field.skills.cast("taunt", origin)
		and p.activeProgress.taunt.xp == 1, "Taunt cost, cooldown and experience")
	field.clock += 0.14
	field.skills.advance(0.14)
	suite.check(field.skills.taunt.gesture > 0.9, "Taunt lifts the arms")
	field.clock += 1.2
	field.skills.advance(1.2)
	suite.check(field.skills.taunt.gesture == 0 and field.clock > first.notice_until and field.clock < first.taunt_until,
		"target marker follows the exclamation")
	field.clock += 1.7
	field._tick_enemy(first, 0.01)
	suite.check(not first.has("taunt_until"), "Taunt lock expires")
	field._reset_behavior(second)
	suite.check(not second.has("taunt_until"), "no taunt on respawn")
	field.enemies.clear()
	field.cooldowns.clear()
	var boss: Dictionary = field._spawn("gray_wolf", origin + Vector2(100, 0), "", true)
	field.enemies.append(boss)
	field.provoke(boss, 3.0)
	field.clock += 4
	field.threat.review(field, boss)
	suite.check(not field.skills.cast("taunt", origin) and p.sp == 36 and not field.cooldowns.has("taunt"),
		"immune boss alone costs neither SP nor cooldown")
	var add: Dictionary = field._spawn("wolf", origin + Vector2(120, 0))
	field.enemies.append(add)
	suite.check(field.skills.cast("taunt", origin) and add.has("taunt_until") and not boss.has("taunt_until") and p.sp == 32,
		"ordinary adds can still be taunted during boss immunity")
	field.free()
	game.player = original
	game.log_entries.assign(journal)
