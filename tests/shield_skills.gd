extends RefCounted

const BLOCK := "shield_block"
const STANCE := "defensive_stance"
const BASH := "shield_bash"
const ORIGIN := Vector2(600, 600)
const AIM := ORIGIN + Vector2(400, 0)
var field: Control


func _step(seconds: float) -> void:
	field.clock += seconds
	field._tick_basic_attack(seconds)
	field.skills.advance(seconds)


# Use the same roll on both paths to isolate the final shield reduction.
func _incoming(s: SceneTree, percent: int, magic := false) -> void:
	var attacker := {"name":"오크", "damage":60, "magicAttack":60}
	var before: int = s.game.player.hp
	seed(791)
	var raw: int = field._monster_damage(attacker, s.game.stats(), 1.0, magic, "normal")
	seed(791)
	s.check(field._take_monster_hit(attacker, 1.0, magic)
		and before - s.game.player.hp == maxi(1, floori(raw * (100 - percent) / 100.0)),
		"shield reduction on final damage: %d%%, magic %s" % [percent, magic])


func _defense(s: SceneTree) -> void:
	var p: Dictionary = s.game.player
	var skills = field.skills
	var shield = skills.shield
	for id: String in [BLOCK, STANCE, BASH]:
		s.check(not skills.cast(id, AIM) and p.sp == 100 and field.cooldowns.is_empty(), "shield required: " + id)
	for pair in [["shield", 58], ["buckler", 60], ["kite_shield", 66], ["heater_shield", 74]]:
		s.check(shield.block_percent(s.game.data.items[pair[0]].defense) == pair[1], "base defense: " + pair[0])
	s.check(shield.block_percent(100) == 80, "block is capped at 80%")
	p.items.append({"type":"kite_shield", "slot":"right"})
	p.skills.shield = {"level":20, "xp":0}
	field._use_slot(0)
	field._update_cooldown_slots()
	s.check(field.quick_buttons[1].disabled and field.cooldown_labels[1].text == "잠금",
		"stance button shows temporary block lock")
	s.check(shield.defense == BLOCK and p.sp == 92 and field.cooldowns.get(BLOCK) == 8,
		"block starts instantly with its cooldown")
	s.check(not skills.cast(STANCE, AIM) and not field.cooldowns.has(STANCE) and p.sp == 92,
		"block locks stance without spending SP or cooldown")
	skills.dodge_until = field.clock + 0.1
	s.check(not field._take_monster_hit({"name":"오크", "damage":60}), "dodges preserve block")
	_step(0.15)
	for status in ["출혈", "중독"]:
		var hp: int = p.hp
		field._tick_periodic_damage({"damage":10, "next":field.clock, "until":field.clock}, {}, status)
		s.check(p.hp == hp - 10 and shield.defense == BLOCK, "ticks bypass block: " + status)
	_incoming(s, 0, true)
	_incoming(s, 66)
	field._update_cooldown_slots()
	s.check(not field.quick_buttons[1].disabled and not field.cooldown_labels[1].visible,
		"blocking a hit immediately releases the stance button")
	_incoming(s, 0)
	s.check(shield.defense == "" and skills.cast(STANCE, AIM) and field.cooldowns.get(STANCE) == 15
		and p.sp == 78, "one physical hit consumes block and releases stance")
	field.cooldowns.erase(BLOCK)
	s.check(not skills.cast(BLOCK, AIM) and p.sp == 78 and not field.cooldowns.has(BLOCK), "stance locks block")
	_incoming(s, 20)
	_incoming(s, 0, true)
	_step(5.99)
	_incoming(s, 20)
	_step(0.02)
	_incoming(s, 0)
	s.check(shield.defense == "" and skills.cast(BLOCK, AIM), "stance ends at six seconds")
	_step(2.99)
	s.check(shield.defense == BLOCK, "unused block still active before three seconds")
	_step(0.02)
	s.check(shield.defense == "", "unused block times out")
	field.cooldowns.clear()
	s.check(skills.cast(STANCE, AIM), "activate stance before unequipping")
	p.items.pop_back()
	field.refresh_slots()
	s.check(shield.defense == "" and field.cooldowns.has(STANCE), "unequipping ends defense without refund")


func _dummy(offset: Vector2, boss := false) -> Dictionary:
	var enemy: Dictionary = field._spawn("slime_king" if boss else "slime", ORIGIN + offset, "", boss)
	enemy.hp = 10000
	field.enemies.append(enemy)
	return enemy


func _bash(s: SceneTree) -> void:
	var p: Dictionary = s.game.player
	p.items.append({"type":"buckler", "slot":"right"})
	p.sp = 100
	field.cooldowns.clear()
	var skills = field.skills
	var target := _dummy(Vector2(64, 0))
	var flank := _dummy(Vector2(14, 80))
	var far := _dummy(Vector2(160, 0))
	var rear := _dummy(Vector2(-50, 0))
	var boss := _dummy(Vector2(65, -12), true)
	var data: Dictionary = s.game.data.active[BASH]
	s.check(data.multiplier == 0.6 and data.radius == 96 and data.angle == 90 and data.statusChance == 0.3,
		"bash power, fan and stun chance")
	# Force the proc to exercise both the normal and immune branch without a luck-dependent test.
	s.game.data.active[BASH] = data.duplicate()
	s.game.data.active[BASH].statusChance = 1.0
	s.check(skills.cast(BASH, AIM) and skills.shield.bashing() and p.sp == 86 and field.cooldowns.get(BASH) == 8,
		"bash pays for one wind-up")
	_step(0.29)
	s.check(target.hp == 10000 and target.at == target.home, "no early shield contact")
	_step(0.02)
	s.game.data.active[BASH] = data
	var after: float = target.hp
	var status: Dictionary = target.get("status", {})
	s.check(after < 10000 and status.get("type") == "기절" and absf(status.until - field.clock - 2.0) < 0.02,
		"bash hits and stuns on contact")
	s.check(flank.hp == 10000 and rear.hp == 10000 and far.hp == 10000, "bash respects angle, facing and range")
	_step(0.42)
	s.check(target.hp == after and target.at.is_equal_approx(target.home + Vector2.RIGHT * 64)
		and not skills.shield.bashing(), "one hit and one tile of knockback")
	s.check(boss.hp < 10000 and boss.at == boss.home and not boss.has("status"), "boss takes damage only")
	field.cooldowns.clear()
	target.at = target.home
	s.check(skills.cast(BASH, AIM), "start interruptible bash")
	_step(0.1)
	field.stun_party_member({}, field.clock + 0.2)
	_step(0.7)
	s.check(not skills.shield.bashing() and target.hp == after and target.at == target.home,
		"stun interrupts the bash without delayed damage")


func run(s: SceneTree) -> void:
	var original: Dictionary = s.game.player
	var journal: Array = s.game.log_entries.duplicate()
	var p := original.duplicate(true)
	s.game.player = p
	p.attributes.vit = 200
	p.attributes.end = 25
	p.hp = 800
	p.sp = 100
	p.spRecovering = false
	p.items = [{"type":"sword", "slot":"left"}]
	p.activeSkills = [BLOCK, STANCE, BASH]
	p.activeProgress = {}
	p.skillCooldowns = {}
	p.quickSlots.fill(null)
	p.quickSlots[0] = "skill:" + BLOCK
	p.quickSlots[1] = "skill:" + STANCE
	field = load("res://scripts/expedition.gd").new()
	field.region = s.game.data.regions.filter(func(r): return r.id == "grassland")[0]
	field.size = Vector2(1920, 1080)
	s.root.add_child(field)
	field.set_process(false)
	field.position_on_map = ORIGIN
	field.enemies.clear()
	_defense(s)
	_bash(s)
	field.free()
	s.game.player = original
	s.game.log_entries.assign(journal)
