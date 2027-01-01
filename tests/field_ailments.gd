extends RefCounted


func run(s: SceneTree) -> void:
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = field.BOSS_TEST
	s.root.add_child(field)
	field.set_process(false)
	field.enemies.clear()
	var skills = field.skills
	var enemy: Dictionary = field._spawn("wolf", field.position_on_map + Vector2(90, 0))
	enemy.combat = enemy.combat.duplicate(true)
	enemy.combat.max = 200
	enemy.hp = 200
	field.enemies.append(enemy)
	field.clock = 0.0
	for kind in ["중독", "화상", "출혈", "감전", "기절", "동상"]:
		skills.apply_status(enemy, kind, 30)
	s.check(enemy.status.size() == 6 and field.combat_log.rows.size() == 3,
		"six independent enemy conditions, one entry per periodic effect")
	s.check(skills.Ailments.tint(enemy, field.clock) == skills.Ailments.COLORS["기절"],
		"control tint has priority over damage")
	field.clock = 0.25
	skills.apply_status(enemy, "기절", 0, 0.5)
	s.check(enemy.status["기절"].until == 2.0, "a shorter stun cannot cancel the longer one")
	skills.apply_status(enemy, "출혈", 0)
	s.check(enemy.status["출혈"].until == 4.25 and enemy.status["출혈"].next == 0.5,
		"refresh bleed without moving first tick")
	field.clock = 1.0
	field._tick_enemy(enemy, 0.1)
	s.check(enemy.hp == 188 and enemy.at == enemy.home, "stun holds while three damage clocks keep ticking")
	field.clock = 2.0
	skills.tick_status(enemy)
	s.check(not enemy.status.has("기절") and skills.has_status(enemy, "동상") and enemy.hp == 176,
		"stun expires before frost and dots")
	field.clock = 5.0
	skills.tick_status(enemy)
	s.check(enemy.hp == 144 and enemy.status.size() == 1 and enemy.status.has("감전")
		and field.combat_log.rows.size() == 3, "catch up 8 bleeds, 10 burns, 5 poison ticks without log spam")
	field.clock = 6.0
	skills.tick_status(enemy)
	s.check(not enemy.has("status"), "last status expires")
	skills.apply_status(enemy, "중독", 1)
	skills.apply_status(enemy, "화상", 40)
	skills.apply_status(enemy, "감전", 1)
	skills.hit(enemy, s.game.data.active.electric_shock, 3)
	s.check(not enemy.status.has("감전") and enemy.status.has("기절") and enemy.status.size() == 3,
		"only shock is consumed by an electric hit")
	var before: int = enemy.hp
	field.clock = 6.25
	skills.apply_status(enemy, "화상", 20, 0.0, "npc")
	field.clock = 6.5
	skills.tick_status(enemy)
	s.check(enemy.hp == before - 2 and enemy.status["화상"].source == "npc" and enemy.status["화상"].next == 7.0,
		"latest burn hit and owner, one tick on original schedule")
	field.clock = 7.0
	skills.apply_status(enemy, "중독", 0)
	s.check(enemy.hp == before - 6 and enemy.status["중독"].next == 8.0,
		"refresh at a tick settles it exactly once")
	var dead: Dictionary = field._spawn("slime", enemy.at)
	dead.hp = 1
	skills.apply_status(dead, "출혈", 0)
	skills.apply_status(dead, "화상", 30)
	var rows: int = field.combat_log.rows.size()
	field.clock += 2.0
	skills.tick_status(dead)
	skills.tick_status(dead)
	s.check(dead.hp == 0 and not dead.has("status") and field.combat_log.rows.size() == rows + 1,
		"simultaneous lethal ticks end once without stale states")
	field.free()
