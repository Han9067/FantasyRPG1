extends RefCounted

const DOUBLE := "double_attack"
const RUSH := "dash_attack"
const ORIGIN := Vector2(600, 600)
const HEALTH := 10000
var field: Control


# Advance the player's actions in field order without allowing the dummies to move.
func _step(dt: float) -> void:
	field.clock += dt
	if field.skills.dash_left > 0.0:
		field.skills.advance_dash(dt)
	field._tick_basic_attack(dt)
	field.skills.advance(dt)


func _dummy(distance: float, kind := "slime") -> Dictionary:
	var enemy: Dictionary = field._spawn(kind, ORIGIN + Vector2.RIGHT * distance)
	enemy.hp = HEALTH
	field.enemies.append(enemy)
	return enemy


# A stationary humanoid has stable, subpixel bounds even between the two strikes.
func _edge_dummy(top_left: Vector2) -> Dictionary:
	var enemy: Dictionary = field._spawn("goblin", top_left, "axe")
	enemy.at += top_left - field._enemy_bounds(enemy).position
	enemy.hp = HEALTH
	field.enemies.append(enemy)
	return enemy


func _check_areas(s: SceneTree) -> void:
	var p: Dictionary = s.game.player
	var original_skills: Dictionary = s.game.data.active.duplicate(true)
	p.activeSkills.append_array(["wide_slash", "chop", "smash"])
	# Swap back to light weapons after heavy casts to catch leaked or stacked bonuses.
	for kit in [
		["claymore", "", true, "wide_slash"], ["sword", "kite_shield", false, "wide_slash"],
		["footman_longaxe", "", true, "chop"], ["axe", "warhammer", false, "chop", "smash"],
		["large_wooden_mallet", "", true, "smash"], ["spear", "", true], ["bardiche", "", true],
		["mace", "", false, "smash"], ["sword", "", false, "wide_slash"],
	]:
		p.items = [{"type":kit[0], "slot":"left"}]
		if kit[1] != "":
			p.items.append({"type":kit[1], "slot":"right"})
		var heavy: bool = kit[2]
		for id: String in [DOUBLE, RUSH] + kit.slice(3):
			var skill: Dictionary = s.game.data.active[id]
			field.position_on_map = ORIGIN
			field.enemies.clear()
			field.cooldowns.clear()
			field.effects.clear()
			p.sp = 100
			var label := "%s with %s" % [id, kit.slice(0, 2)]
			var scale_factor := 1.2 if heavy else 1.0
			s.check(is_equal_approx(field.skills.melee_area_scale(skill), scale_factor), "area by weapon: " + label)
			var point := ORIGIN + Vector2.RIGHT * 400
			var edge: Vector2
			var side := {}
			if id == "wide_slash":
				# The rectangle starts 20px in front of the pivot. Check both axes.
				point.y -= 12
				edge = ORIGIN + Vector2(20, -12) + (Vector2(153.6, 115.2) if heavy else Vector2(128, 96))
				side = _edge_dummy(edge + Vector2(-1, 0.1))
				edge.y -= 0.1
			else:
				var reach := 192 if id == RUSH or (heavy and id == DOUBLE) else 128
				var radius := 57.6 if heavy else 48.0
				if id == "chop" or id == "smash":
					radius = 76.8 if heavy else 64.0
				s.check(is_equal_approx(field.skills.cast_distance(skill), reach)
					and is_equal_approx(field.skills.melee_radius(skill), radius), "aim radius and cast limit: " + label)
				edge = ORIGIN + Vector2(reach + radius, -10)
			var inside := _edge_dummy(edge - Vector2(0.1, 0))
			var outside := _edge_dummy(edge + Vector2(0.1, 0))
			s.check(field.skills.cast(id, point), "area cast accepted: " + label)
			if id == "wide_slash":
				s.check(not field.skills.visuals.is_empty() and is_equal_approx(field.skills.visuals.back().area_scale, scale_factor),
					"slash visual: " + label)
			elif id == DOUBLE or id == RUSH:
				s.check(field.skills.melee != null and is_equal_approx(field.skills.melee.radius, field.skills.melee_radius(skill)),
					"cast matches aim: " + label)
			_step(0.65)
			s.check(inside.hp < HEALTH and outside.hp == HEALTH and (side.is_empty() or side.hp == HEALTH)
				and field.effects.size() == (2 if id == DOUBLE else 1), "exact area and hit count: " + label)
			if id == RUSH:
				s.check(field.position_on_map.is_equal_approx(ORIGIN + Vector2.RIGHT * 192), "area does not change dash travel: " + label)
	s.check(s.game.data.active == original_skills, "area scaling leaves base skill data unchanged")


func _check_swing_kits(s: SceneTree, id: String, kind: String, kits: Array) -> void:
	var p: Dictionary = s.game.player
	var skill: Dictionary = s.game.data.active[id]
	s.check(skill.castType == "meleeArea" and is_equal_approx(skill.multiplier, 1.2),
		"aimed swing deals 120% physical damage: " + id)
	p.activeSkills.append(id)
	var pivot := ORIGIN + Vector2.UP * 12
	var aim := pivot + Vector2.RIGHT * 400
	field.position_on_map = ORIGIN
	field.cooldowns.clear()
	p.sp = 100
	p.items = [{"type":"bardiche" if kind == "axe" else "axe", "slot":"left"}]
	s.check(not field.skills.cast(id, aim) and p.sp == 100 and field.cooldowns.is_empty(),
		"wrong weapon cannot cast " + id)
	for kit in kits:
		p.items = [{"type":kit[0], "slot":"left"}]
		if kit[1] != "":
			p.items.append({"type":kit[1], "slot":"right"})
		p.sp = 100
		field.enemies.clear()
		field.effects.clear()
		field.cooldowns.clear()
		var edge := pivot + Vector2(kit[2], -10)
		var inside := _edge_dummy(edge - Vector2.RIGHT * 0.1)
		var outside := _edge_dummy(edge + Vector2.RIGHT * 0.1)
		var start: Vector2 = inside.at
		var beyond: Vector2 = outside.at
		# Only the upper-right corner of this body clips the lower edge of the fan.
		var wing := pivot + Vector2(64, 64 * tan(asin(0.75)))
		var clipped := _edge_dummy(wing - Vector2.DOWN)
		var missed := _edge_dummy(wing + Vector2.DOWN)
		for enemy in [clipped, missed]:
			enemy.at.x -= field._enemy_bounds(enemy).size.x
		var rear := _edge_dummy(pivot + Vector2(-80, -10))
		s.check(field.skills.cast(id, aim) and p.sp == 80 and field.cooldowns.get(id) == 6,
			"swing spends 20 SP and starts a six-second cooldown: " + str(kit))
		s.check(field.attack_kind == kind and field.attack_slot == ("left" if kit[1] == "" else "right"),
			"swing uses the hand holding the required weapon: " + str(kit))
		_step(0.1)
		s.check(field.effects.is_empty(), "no windup damage: " + id)
		_step(0.55)
		s.check(inside.hp < HEALTH and clipped.hp < HEALTH and outside.hp == HEALTH
			and missed.hp == HEALTH and rear.hp == HEALTH and field.effects.size() == 2,
			"swing hits each intersecting body once in the forward fan: " + str(kit))
		_step(0.35)
		s.check(field.effects.size() == 2, "no repeat damage during recovery: " + id)
		if id == "knockback_swing":
			s.check(not inside.has("status") and inside.at.is_equal_approx(start + ORIGIN.direction_to(start) * 64)
				and outside.at == beyond, "one tile of radial push only on hit: " + str(kit))


func _check_heavy_swing(s: SceneTree) -> void:
	var p: Dictionary = s.game.player
	var skill: Dictionary = s.game.data.active.heavy_swing
	s.check(skill.statusEffect == "출혈" and is_equal_approx(skill.statusChance, 0.35), "Heavy Swing has 35% bleed")
	_check_swing_kits(s, "heavy_swing", "axe",
		[["axe", "", 128.0], ["footman_longaxe", "", 153.6], ["sword", "axe", 128.0]])
	var aim := ORIGIN + Vector2(400, -12)

	# Recheck occupants on the impact frame. A stunned caster loses the strike.
	field.enemies.clear()
	field.effects.clear()
	field.cooldowns.clear()
	p.sp = 100
	var escaping := _dummy(68)
	var entering := _dummy(240)
	s.check(field.skills.cast("heavy_swing", aim), "Heavy Swing can start after recovery")
	_step(0.1)
	escaping.at = ORIGIN + Vector2.RIGHT * 240
	entering.at = ORIGIN + Vector2.RIGHT * 68
	_step(0.6)
	s.check(escaping.hp == HEALTH and entering.hp < HEALTH, "only current occupants take damage")
	field.cooldowns.clear()
	field.effects.clear()
	s.check(field.skills.cast("heavy_swing", aim), "begin interruption test")
	_step(0.1)
	field.stun_party_member({}, field.clock + 0.2)
	_step(0.8)
	s.check(field.skills.heavy_swing == null and field.effects.is_empty(), "no delayed hit after stun")


func _check_knockback_swing(s: SceneTree) -> void:
	var id := "knockback_swing"
	s.check(s.game.data.active[id].get("statusEffect", "") == "", "Knockback Swing deals no status")
	_check_swing_kits(s, id, "mace",
		[["mace", "", 128.0], ["large_wooden_mallet", "", 153.6], ["sword", "warhammer", 128.0]])
	var aim := ORIGIN + Vector2(400, -12)
	field.enemies.clear()
	field.effects.clear()
	field.cooldowns.clear()
	var target := _dummy(68)
	var origin: Vector2 = target.at
	var boss: Dictionary = field._spawn("slime_king", ORIGIN + Vector2(68, -24), "", true)
	boss.hp = HEALTH
	field.enemies.append(boss)
	s.check(field.skills.cast(id, aim), "begin gradual knockback")
	for frame in 40:
		_step(1.0 / 60)
		if target.hp < HEALTH:
			break
	_step(0.12)
	s.check(target.at.x > origin.x and target.at.x < origin.x + 64, "push is gradual after contact")
	_step(0.18)
	s.check(target.at.is_equal_approx(origin + Vector2.RIGHT * 64), "push finishes within 300 ms of contact")
	_step(0.5)
	s.check(boss.hp < HEALTH and boss.at == boss.home, "grounded bosses take damage without knockback")
	field.enemies.erase(boss)
	field.cooldowns.clear()
	target.at = origin
	target.hp = HEALTH
	# Both endpoints are clear, but the trunk blocks the middle of the displacement.
	field.floor_data.trees.append({"x":origin.x + 36, "y":origin.y, "style":0})
	s.check(field.skills.cast(id, aim), "begin obstructed push")
	_step(1.0)
	s.check(target.hp < HEALTH and target.at.x > origin.x and target.at.x < origin.x + 36
		and field._passable(target.at), "a long frame cannot push a target through the trunk")
	field.floor_data.trees.pop_back()
	field.cooldowns.clear()
	target.at = origin
	target.hp = HEALTH
	s.check(field.skills.cast(id, aim), "begin interruptible knockback")
	_step(0.1)
	field.stun_party_member({}, field.clock + 0.2)
	_step(0.9)
	s.check(target.hp == HEALTH and target.at == origin, "stun before contact prevents damage and displacement")


func _check_leaping_strike(s: SceneTree) -> void:
	var id := "leaping_strike"
	var p: Dictionary = s.game.player
	var skill: Dictionary = s.game.data.active[id]
	var skills = field.skills
	var aim := ORIGIN + Vector2.RIGHT * 400
	var center := ORIGIN + Vector2.RIGHT * 192
	s.check(skill.category == "무기" and skill.grade == "D" and skill.requiredWeapon == "axe"
		and skill.castType == "area" and skill.radius == 80 and skills.cast_distance(skill) == 192
		and skill.multiplier == 1.45 and skill.additionalDamage == 0.02 and skill.resource == "sp"
		and skill.cost == 25 and skill.additionalCost == 0.5 and s.game.texture(skill.icon) != null, "Leaping Strike axe skill and growth")
	p.activeSkills.append(id)
	p.activeProgress[id] = {"level":0, "xp":0}
	p.items = [{"type":"bardiche", "slot":"left"}]
	p.sp = 100
	field.position_on_map = ORIGIN
	field.enemies.clear()
	field.effects.clear()
	field.cooldowns.clear()
	s.check(not skills.cast(id, aim) and p.sp == 100 and field.cooldowns.is_empty(), "a polearm cannot leap")
	p.items[0].type = "axe"
	p.sp = 24
	s.check(not skills.cast(id, aim) and p.sp == 24 and field.cooldowns.is_empty(), "insufficient SP prevents a leap")
	p.sp = 100
	field.floor_data.trees.append({"x":ORIGIN.x + 64, "y":ORIGIN.y, "style":0})
	s.check(not skills.cast(id, aim) and skills.leap == null and field.position_on_map == ORIGIN
		and p.sp == 100 and field.cooldowns.is_empty() and p.activeProgress[id].xp == 0,
		"a trunk between clear endpoints prevents the leap without charging")
	field.floor_data.trees.pop_back()
	var wall := AStarGrid2D.new()
	wall.region = Rect2i(0, 0, 38, 29)
	wall.update()
	wall.set_point_solid(Vector2i(10, 9))
	field.navigation = wall
	s.check(not skills.cast(id, aim) and skills.leap == null and field.position_on_map == ORIGIN
		and p.sp == 100 and field.cooldowns.is_empty() and p.activeProgress[id].xp == 0,
		"a dungeon wall blocks the leap without charging")
	field.navigation = null

	# The warhammer has much higher attack than the offhand axe.
	for kit in [["axe", "", 80, 0], ["footman_longaxe", "", 96, 0], ["warhammer", "axe", 80, 3]]:
		var slot := "left" if kit[1] == "" else "right"
		var radius: int = kit[2]
		var level: int = kit[3]
		var label := str(kit)
		p.items = [{"type":kit[0], "slot":"left"}]
		if slot == "right":
			p.items.append({"type":kit[1], "slot":"right"})
		p.activeProgress[id] = {"level":level, "xp":0}
		p.skills.axe = {"level":0, "xp":0}
		p.sp = 100
		field.position_on_map = ORIGIN
		field.enemies.clear()
		field.effects.clear()
		field.cooldowns.clear()
		field.action_fx.reset()
		var skipped := _dummy(48)
		var escaping := _dummy(192)
		var entering := _dummy(320)
		var rim := _dummy(192 + radius)
		var outside := _dummy(192 + radius + 0.1)
		var goblin := _dummy(192 + 88, "goblin")
		s.check(skills.cast(id, aim) and skills.leap != null, "leap accepted: " + label)
		if skills.leap == null:
			return
		var leap = skills.leap
		s.check(leap.center.is_equal_approx(center) and leap.radius == radius and skills.melee_radius(skill) == radius,
			"leap preview and impact share a three-tile reach and axe radius: " + label)
		s.check(field.attack_kind == "axe" and field.attack_slot == slot
			and is_equal_approx(leap.damage, s.game.attack_power(s.game.stats(), slot) * (1.45 + 0.02 * level)),
			"leap uses the casting axe's attack power: " + label)
		s.check(p.sp == (75 if level == 0 else 74) and field.cooldowns.get(id) == 10
			and p.activeProgress[id].xp == 1 and not skills.cast(RUSH, aim), "one paid, exclusive leap: " + label)
		if slot == "left":
			_step(0.54)
			s.check(field.effects.is_empty() and p.skills.axe.xp == 0 and leap.center.is_equal_approx(center),
				"no damage or practice before impact: " + label)
		escaping.at = entering.at
		entering.at = center
		# Cross both impact and recovery in one frame for the offhand cast.
		_step(0.01 if slot == "left" else 1.0)
		s.check(field.position_on_map.is_equal_approx(leap.landing) and field.position_on_map.x > skipped.at.x
			and skipped.hp == HEALTH and escaping.hp == HEALTH and entering.hp < HEALTH,
			"leap passes enemies and hits current occupants at 550 ms: " + label)
		s.check(rim.hp < HEALTH and outside.hp == HEALTH and (goblin.hp < HEALTH) == (radius == 96),
			"leap checks feet against the edge of the circle: " + label)
		s.check(field.action_fx.sparks.size() == (3 if radius == 96 else 2),
			"sparks only for valid occupants of the leap: " + label)
		for spark: Dictionary in field.action_fx.sparks:
			s.check(spark.at.distance_to(center) <= radius and spark.radius == radius, "leap spark inside circle")
		_step(0.5)
		s.check(skills.leap == null and field.effects.size() == (3 if radius == 96 else 2)
			and p.skills.axe.xp == 1 and p.activeProgress[id].xp == 1 and not skills.cast(id, aim),
			"one strike per enemy, one axe practice and no recast on cooldown: " + label)

	field.position_on_map = ORIGIN
	field.cooldowns.clear()
	field.effects.clear()
	s.check(skills.cast(id, center), "begin interruptible leap")
	_step(0.3)
	field.stun_party_member({}, field.clock + 0.2)
	_step(1.0)
	s.check(skills.leap == null and field.effects.is_empty() and p.skills.axe.xp == 1, "stun cancels pending leap impact")


func _check_armor_break(s: SceneTree) -> void:
	var id := "armor_break"
	var skills = field.skills
	var p: Dictionary = s.game.player
	var skill: Dictionary = s.game.data.active[id]
	s.check(skill.grade == "D" and skill.requiredWeapon == "mace" and skill.castType == "area"
		and skills.cast_distance(skill) == 128 and skill.multiplier == 1.25 and skill.additionalDamage == 0.02
		and skill.additionalCost == 0.5 and skill.armorPenetration == 0.3 and skill.armorReduction == 0.2
		and skill.armorSeconds == 5 and s.game.texture(skill.icon) != null, "Armor Break sheet and icon")
	p.activeSkills.append(id)
	field.position_on_map = ORIGIN
	field.cooldowns.clear()
	var aim := ORIGIN + Vector2.RIGHT * 400
	var center := ORIGIN + Vector2.RIGHT * 128
	p.items = [{"type":"axe", "slot":"left"}]
	p.sp = 100
	s.check(not skills.cast(id, aim) and p.sp == 100 and field.cooldowns.is_empty(), "Armor Break requires a mace")
	p.items[0].type = "warhammer"
	p.sp = 19
	s.check(not skills.cast(id, aim) and p.sp == 19 and field.cooldowns.is_empty(), "insufficient SP for Armor Break")
	for kit in [["warhammer", "", 64.0, 0.30], ["large_wooden_mallet", "", 76.8, 0.45], ["sword", "mace", 64.0, 0.30]]:
		var label := str(kit)
		var slot := "left" if kit[1] == "" else "right"
		var level := 0 if slot == "left" else 2
		p.items = [{"type":kit[0], "slot":"left"}]
		if slot == "right":
			p.items.append({"type":kit[1], "slot":"right"})
		p.activeProgress[id] = {"level":level, "xp":0}
		p.skills.mace = {"level":0, "xp":0}
		p.sp = 100
		field.enemies.clear()
		field.effects.clear()
		field.cooldowns.clear()
		var edge := center + Vector2(kit[2], -10)
		var inside := _edge_dummy(edge - Vector2.RIGHT * 0.1)
		var outside := _edge_dummy(edge + Vector2.RIGHT * 0.1)
		var entering := _dummy(250)
		var leaving := _dummy(128)
		s.check(skills.cast(id, aim) and skills.heavy_swing != null, "Armor Break starts: " + label)
		if skills.heavy_swing == null:
			return
		var power: float = s.game.attack_power(s.game.stats(), slot) * (1.25 + level * 0.02)
		s.check(field.attack_slot == slot and is_equal_approx(skills.heavy_swing.damage, power)
			and is_equal_approx(skills.melee_radius(skill), kit[2]) and p.sp == 80 - level / 2.0
			and field.cooldowns.get(id) == 10, "mace hand, reach, cost and cooldown: " + label)
		_step(kit[3] - 0.01)
		s.check(field.effects.is_empty() and not inside.has("armor_until"), "no early armor break: " + label)
		entering.at = center
		leaving.at = ORIGIN
		_step(0.011)
		s.check(inside.hp < HEALTH and entering.hp < HEALTH and outside.hp == HEALTH and leaving.hp == HEALTH
			and inside.has("armor_until") and entering.has("armor_until") and not outside.has("armor_until")
			and not inside.has("status") and not entering.has("status"), "only occupants hit and no stun: " + label)
		_step(0.9)
		s.check(field.effects.size() == 2 and p.skills.mace.xp == 1 and skills.heavy_swing == null,
			"one mace practice and one hit per target: " + label)

	field.cooldowns.clear()
	field.effects.clear()
	s.check(skills.cast(id, aim), "begin interruptible armor break")
	_step(0.1)
	field.stun_party_member({}, field.clock + 0.2)
	_step(0.8)
	s.check(field.effects.is_empty() and skills.heavy_swing == null, "stun interrupts Armor Break")

	# The first impact ignores 30% before the 20% debuff applies. Repeated hits refresh the timer.
	field.enemies.clear()
	var target := _dummy(72)
	var other := _dummy(96)
	target.combat = target.combat.duplicate()
	target.combat.defense = 100
	target.combat.magicDefense = 120
	other.combat = target.combat
	for resistance: float in [70.0, 56.0]:
		seed(106)
		var expected := floori(field._damage_roll(200, resistance))
		seed(106)
		var impact: Dictionary = field.armor_break_hit(target, 200, field.party.orders.epoch)
		s.check(impact.get("base") == expected and is_equal_approx(target.get("armor_until", 0.0), field.clock + 5),
			"armor penetration before debuff, at impact defense " + str(resistance))
		_step(1.0)
		s.check(field._physical_defense(target) == 80 and field._physical_defense(other) == 100
			and target.combat.defense == 100, "defense reduction is per target and does not stack")
	seed(42)
	var magic := floori(field._damage_roll(200, 120))
	seed(42)
	s.check(field._direct_hit(target, 200, true).base == magic, "Armor Break does not reduce magic defense")
	_step(3.99)
	s.check(field._physical_defense(target) == 80, "defense still reduced 4.99 s after refresh")
	_step(0.02)
	s.check(field._physical_defense(target) == 100, "normal physical defense restored after five seconds")


func _incoming(enemy: Dictionary) -> void:
	field._source = enemy
	field._take_monster_hit(enemy.combat)
	field._source = {}


func _check_thrust(s: SceneTree) -> void:
	var id := "opportunistic_thrust"
	var skills = field.skills
	var p: Dictionary = s.game.player
	var skill: Dictionary = s.game.data.active[id]
	var aim := ORIGIN + Vector2(200, -12)
	s.check(skill.grade == "D" and skill.requiredWeapon == "sword" and skill.multiplier == 1.5
		and skill.castType == "stance" and skill.stanceSeconds == 5 and not skill.has("openingBonus")
		and not skill.has("openingSeconds") and not skill.has("statusEffect")
		and skill.additionalDamage == 0.02 and skill.additionalCost == 0.25 and s.game.texture(skill.icon) != null,
		"Opportunistic Thrust sheet and icon")
	p.activeSkills.append(id)
	p.quickSlots[0] = "skill:" + id
	p.items = [{"type":"axe", "slot":"left"}]
	p.sp = 100
	field.position_on_map = ORIGIN
	field.enemies.clear()
	field.effects.clear()
	field.cooldowns.clear()
	s.check(not skills.cast(id, aim) and p.sp == 100 and field.cooldowns.is_empty(), "thrust requires a sword")
	p.items[0].type = "sword"
	p.sp = 9
	s.check(not skills.cast(id, aim) and p.sp == 9 and field.cooldowns.is_empty(), "insufficient SP prevents a thrust")

	# Exercise the real slot and cooldown loop, including expiration without an attacker.
	p.sp = 100
	field.clock = 100.0
	field._use_slot(0, true)
	s.check(skills.guard != null and skills.thrust == null and skills.aiming.is_empty()
		and field.cooldowns.get(id) == 12 and p.sp == 90, "skill button immediately arms the paid stance")
	field._basic_attack()
	s.check(field.attack_duration == 0 and not skills.cast(RUSH, aim), "guard blocks normal attacks and other skills")
	for frame in 19:
		field._process(0.25)
	s.check(skills.guard != null and field.cooldowns[id] == 7.25, "cooldown runs during guard")
	field._process(0.25)
	s.check(skills.guard == null and skills.thrust == null and field.cooldowns[id] == 7 and not skills.cast(id, aim),
		"five-second timeout consumes the stance but preserves the remaining cooldown")

	p.hp = 300
	var old_luck: int = p.attributes.luk
	for kit in [["sword", "kite_shield", 128.0, 48.0], ["claymore", "", 153.6, 57.6], ["warhammer", "sword", 128.0, 48.0]]:
		var label := str(kit)
		var slot := "right" if kit[1] == "sword" else "left"
		var level := 4 if slot == "right" else 0
		p.items = [{"type":kit[0], "slot":"left"}]
		if kit[1] != "":
			p.items.append({"type":kit[1], "slot":"right"})
		p.activeProgress[id] = {"level":level, "xp":0}
		p.skills.sword = {"level":0, "xp":0}
		p.attributes.luk = 55 if slot == "right" else 5
		p.sp = 100
		field.position_on_map = ORIGIN
		field.enemies.clear()
		field.effects.clear()
		field.action_fx.reset()
		field.cooldowns.clear()
		var inside := _dummy(20 + kit[2] - 0.1)
		var outside := _dummy(20 + kit[2] + 0.1)
		var flank := _dummy(90)
		flank.at.y -= kit[3] - 0.1
		var missed := _dummy(90)
		missed.at.y += kit[3] + 0.1
		var entering := _dummy(250)
		var leaving := _dummy(56)
		var rear := _dummy(-60)
		var power: float = s.game.attack_power(s.game.stats(), slot) * (1.5 + level * 0.02)
		s.check(skills.cast(id, ORIGIN + Vector2.LEFT * 90) and skills.guard != null, "guard begins: " + label)
		_step(0.5)
		_incoming(leaving)
		_incoming(rear)
		s.check(skills.guard == null and skills.thrust != null and field.attack_slot == slot
			and skills.thrust.direction.is_equal_approx(Vector2.RIGHT), "first real hit determines direction: " + label)
		s.check(p.sp == (90 if level == 0 else 89) and field.cooldowns.get(id) == 12
			and p.activeProgress[id].xp == 1 and not skills.cast(RUSH, aim), "one paid counter: " + label)
		_step(0.17)
		s.check(field.effects.is_empty() and p.skills.sword.xp == 0, "no early thrust contact: " + label)
		entering.at = leaving.at
		leaving.at = ORIGIN + Vector2.RIGHT * 250
		# Reproduce the ordinary direct hit roll for the first target, including the caster's critical chance.
		var luck: Dictionary = s.game.luck_stats()
		var expected := 0
		var critical := false
		var roll := 106
		for attempt in 100:
			roll += 1
			seed(roll)
			var base: float = field._damage_roll(power, inside.combat.defense)
			critical = randf() * 100.0 < luck.criticalChance
			expected = maxi(1, floori(base * (luck.criticalRate if critical else 100.0) / 100.0))
			if critical == (slot == "right"):
				break
		seed(roll)
		_step(1.0 if slot == "right" else 0.01)
		s.check(HEALTH - inside.hp == expected and not field.effects.is_empty() and field.effects[0].critical == critical
			and not inside.has("status"), "normal 150% damage, level growth and natural critical roll: " + label)
		s.check(flank.hp < HEALTH and entering.hp < HEALTH and outside.hp == HEALTH and missed.hp == HEALTH
			and leaving.hp == HEALTH and rear.hp == HEALTH and field.action_fx.sparks.size() == 3,
			"one hit per current occupant of the rectangle: " + label)
		_step(0.6)
		s.check(skills.thrust == null and field.effects.size() == 3 and p.skills.sword.xp == 1
			and not skills.cast(id, aim), "no repeat damage, extra practice or cooldown bypass: " + label)
	p.attributes.luk = old_luck

	field.enemies.clear()
	field.effects.clear()
	field.cooldowns.clear()
	p.items = [{"type":"sword", "slot":"left"}]
	var later := _dummy(50)
	var first := _dummy(80)
	var axis := Vector2(-0.8, -0.6)
	first.at = ORIGIN + axis * 35
	var neighbor := _dummy(120)
	neighbor.at = ORIGIN + axis * 120
	field._use_slot(0)
	var before: int = p.hp
	skills.dodge_until = field.clock + 0.1
	_incoming(later)
	s.check(p.hp == before and skills.guard != null, "dodged attacks do not trigger a counter")
	for status in ["출혈", "중독"]:
		field._tick_periodic_damage({"next":field.clock, "until":field.clock, "damage":1}, {}, status)
	s.check(p.hp == before - 2 and skills.guard != null and skills.thrust == null,
		"poison and bleeding do not trigger a counter")
	_step(4.84)
	# Use the real strike path, including source attribution, for a hit just before expiry.
	first.strike = field.MonsterAttack.new(first, ORIGIN, ORIGIN, field.clock)
	field.clock += 0.11
	field._tick_enemy(first, 0.11)
	s.check(skills.thrust != null and skills.thrust.direction.is_equal_approx(axis), "hit near stance end still counters")
	_step(0.9)
	s.check(first.hp < HEALTH and neighbor.hp < HEALTH and later.hp == HEALTH,
		"counter completes past timeout in attacker direction")

	field.enemies.clear()
	field.cooldowns.clear()
	field.effects.clear()
	var wall := AStarGrid2D.new()
	wall.region = Rect2i(0, 0, 38, 29)
	wall.update()
	wall.set_point_solid(Vector2i(10, 9))
	field.navigation = wall
	var behind_wall := _dummy(128)
	var airborne := _dummy(32, "slime_king")
	airborne.king.begin(airborne.at, airborne.at, field.clock - 0.5, false)
	var source := _dummy(30)
	s.check(skills.cast(id, aim), "begin counter with cover")
	_incoming(source)
	_step(0.7)
	field.navigation = null
	s.check(airborne.hp == HEALTH and behind_wall.hp == HEALTH and source.hp < HEALTH, "no thrust through a wall or into the air")
	field.cooldowns.clear()
	field.effects.clear()
	s.check(skills.cast(id, aim), "begin interruptible thrust")
	_incoming(source)
	_step(0.1)
	field.stun_party_member({}, field.clock + 0.2)
	_step(0.8)
	s.check(skills.thrust == null and field.effects.is_empty(), "stun interrupts thrust before contact")


func _check_piercing_thrust(s: SceneTree) -> void:
	var id := "piercing_thrust"
	var skills = field.skills
	var p: Dictionary = s.game.player
	var skill: Dictionary = s.game.data.active[id]
	var pivot := ORIGIN + Vector2(0, -12)
	s.check(skill.school == "창" and skill.grade == "F" and skill.requiredWeapon == "spear"
		and skill.castType == "meleeArea" and skill.width == 256 and skill.height == 64
		and skill.multiplier == 1.2 and skill.additionalDamage == 0.02 and skill.additionalCost == 0.5
		and s.game.texture(skill.icon) != null, "Piercing Thrust sheet and icon")
	field.position_on_map = ORIGIN
	field.cooldowns.clear()
	p.activeSkills.append(id)
	p.quickSlots[0] = "skill:" + id
	p.sp = 100
	p.items = [{"type":"bardiche", "slot":"left"}]
	s.check(not skills.cast(id, pivot) and p.sp == 100, "polearms cannot cast Piercing Thrust")
	p.items[0].type = "spear"
	field._use_slot(0, true)
	s.check(skills.aiming == id and skills.guard == null, "spear slot aims without entering a counter stance")
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_RIGHT
	field._gui_input(click)
	s.check(skills.aiming.is_empty() and p.sp == 100 and field.cooldowns.is_empty(), "cancel spear aim for free")

	for level in [0, 3]:
		var ray := Vector2.RIGHT if level == 0 else Vector2(-0.8, 0.6)
		var point := pivot + ray * 100
		p.items[0].type = "spear" if level == 0 else "partisan"
		p.activeProgress[id] = {"level":level, "xp":0}
		p.skills.spear = {"level":0, "xp":0}
		p.sp = 100
		field.enemies.clear()
		field.effects.clear()
		field.action_fx.reset()
		field.cooldowns.clear()
		var victims: Array[Dictionary] = []
		for offset: Vector2 in [Vector2(20.1, 0), Vector2(327.1, 38.3), Vector2(19.9, 0),
				Vector2(327.3, 0), Vector2(100, -38.5), Vector2(120, 0)]:
			var enemy := _dummy(0)
			enemy.at = ORIGIN + ray * offset.x + ray.orthogonal() * offset.y
			victims.append(enemy)
		var airborne := _dummy(55, "slime_king")
		airborne.king.begin(airborne.at, airborne.at, field.clock - 0.5, false)
		var power: float = s.game.attack_power(s.game.stats(), "left") * (1.2 + level * 0.02)
		field._use_slot(0)
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = field.world_view.transform * point
		field._gui_input(click)
		s.check(skills.thrust != null and skills.thrust.shape.is_equal_approx(skills.melee_shape(point))
			and skills.thrust.dimensions.is_equal_approx(Vector2(307.2, 76.8))
			and is_equal_approx(skills.thrust.damage, power) and p.sp == (90 if level == 0 else 89)
			and field.cooldowns.get(id) == 6 and p.activeProgress[id].xp == 1, "fixed length spear aim, power and cost")
		_step(0.237)
		s.check(field.effects.is_empty(), "no spear damage during windup")
		victims[5].at = ORIGIN - ray * 100
		_step(0.001)
		s.check(victims[0].hp < HEALTH and victims[1].hp < HEALTH and airborne.hp == HEALTH and field.effects.size() == 2
			and field.action_fx.sparks.size() == 2, "only occupants of the spear rectangle at contact are struck")
		_step(0.6)
		s.check(skills.thrust == null and field.effects.size() == 2 and p.skills.spear.xp == 1
			and not skills.cast(id, point), "one practice per spear strike and no cooldown bypass")

	field.cooldowns.clear()
	field.effects.clear()
	s.check(skills.cast(id, pivot + Vector2.RIGHT * 80), "begin interruptible spear strike")
	_dummy(64)
	_step(0.1)
	field.stun_party_member({}, field.clock + 0.2)
	_step(0.8)
	s.check(skills.thrust == null and field.effects.is_empty(), "stun interrupts Piercing Thrust")


func _check_charge(s: SceneTree) -> void:
	var id := "charge"
	var skills = field.skills
	var p: Dictionary = s.game.player
	var skill: Dictionary = s.game.data.active[id]
	var point := ORIGIN + Vector2.RIGHT * 100
	s.check(skill.school == "창" and skill.requiredWeapon == "spear" and skill.castType == "meleeArea"
		and skill.multiplier == 1.35 and skill.additionalDamage == 0.02 and skill.additionalCost == 0.5
		and s.game.texture(skill.icon) != null, "Charge skill, progression and icon")
	field.position_on_map = ORIGIN
	field.enemies.clear()
	field.effects.clear()
	field.cooldowns.clear()
	p.activeSkills.append(id)
	p.quickSlots[0] = "skill:" + id
	p.activeProgress[id] = {"level":0, "xp":0}
	p.items = [{"type":"bardiche", "slot":"left"}]
	p.sp = 100
	s.check(not skills.cast(id, point) and p.sp == 100, "polearms cannot charge")
	p.items[0].type = "spear"
	p.sp = 21
	s.check(not skills.cast(id, point) and p.sp == 21 and field.cooldowns.is_empty(), "insufficient SP prevents Charge")
	p.sp = 100
	field._use_slot(0, true)
	s.check(skills.aiming == id and skills.charge == null, "Charge slot aims before committing")
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_RIGHT
	field._gui_input(click)
	s.check(skills.aiming.is_empty() and p.sp == 100 and field.cooldowns.is_empty(), "cancel Charge aim for free")

	# A near click sets direction only. The spear point crosses the targets
	# before the player's feet, even when one frame covers the entire sweep.
	for level: int in [0, 3]:
		var ray := Vector2.RIGHT if level == 0 else Vector2(-0.8, 0.6)
		p.items[0].type = "spear" if level == 0 else "partisan"
		p.activeProgress[id] = {"level":level, "xp":0}
		p.skills.spear = {"level":0, "xp":0}
		p.sp = 100
		field.position_on_map = ORIGIN
		field.enemies.clear()
		field.effects.clear()
		field.cooldowns.clear()
		var victims: Array[Dictionary] = []
		for offset: Vector2 in [Vector2(124, 0), Vector2(216, 38.3), Vector2(330, 0),
				Vector2(230, -38.5), Vector2(-10, 0), Vector2(385, 0)]:
			var enemy := _dummy(0)
			enemy.at = ORIGIN + ray * offset.x + ray.orthogonal() * offset.y
			victims.append(enemy)
		var power: float = s.game.attack_power(s.game.stats(), "left") * (1.35 + level * 0.02)
		field._use_slot(0)
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = field.world_view.transform * (ORIGIN + ray * 100)
		field._gui_input(click)
		s.check(skills.charge != null and is_equal_approx(skills.charge.damage, power)
			and p.sp == (78 if level == 0 else 77) and p.activeProgress[id].xp == 1 and field.cooldowns.get(id) == 9
			and skills.dodge_until <= field.clock and not skills.cast(RUSH, point), "one paid Charge without dodge or skill overlap")
		if level == 0:
			_step(0.22)
			s.check(field.position_on_map == ORIGIN and field.effects.is_empty(), "extend the spear before advancing")
			_step(0.13)
			s.check(field.position_on_map.x > ORIGIN.x and field.position_on_map.x < victims[0].at.x
				and victims[0].hp < HEALTH and victims[1].hp == HEALTH and field.effects.size() == 1,
				"first Charge contact follows the tip rather than the caster or the whole rectangle")
			victims[4].at = ORIGIN + ray * 40
		_step(1.0)
		s.check(field.position_on_map.is_equal_approx(ORIGIN + ray * 384) and skills.charge == null
			and field.effects.size() == 3 and p.skills.spear.xp == 1 and not skills.cast(id, point),
			"six-tile Charge pierces the line with one practice and no cooldown bypass")
		for i in victims.size():
			s.check((victims[i].hp < HEALTH) == (i < 3), "Charge hits only targets on the traversed path %d" % i)

	field.position_on_map = ORIGIN
	field.enemies.clear()
	field.effects.clear()
	field.cooldowns.clear()
	p.sp = 100
	# A rushing enemy can move from just ahead of the spear to just behind
	# its previous tip in one frame. Test width at the instant of crossing.
	p.items[0].type = "spear"
	field.floor_data.trees.append({"x":ORIGIN.x + 28, "y":ORIGIN.y, "style":0})
	s.check(not skills.cast(id, point) and p.sp == 100 and field.cooldowns.is_empty(),
		"a tree immediately ahead blocks Charge without spending SP or cooldown")
	field.floor_data.trees.pop_back()
	var approaching := _dummy(161)
	var late := _dummy(161)
	late.at.y += 50
	s.check(skills.cast(id, point), "begin head-on Charge")
	_step(0.35)
	s.check(approaching.hp == HEALTH and late.hp == HEALTH, "no early hit before the tip reaches the target")
	approaching.at.x -= 3
	late.at = approaching.at
	_step(1.0 / 60.0)
	s.check(approaching.hp < HEALTH and late.hp == HEALTH, "moving Charge target crosses the tip inside the strip only")
	_step(1.0)
	s.check(field.effects.size() == 1, "moving Charge contact cannot repeat")
	field.position_on_map = ORIGIN
	field.enemies.clear()
	field.effects.clear()
	field.cooldowns.clear()
	p.sp = 100
	var protected := _dummy(240)
	var wall := AStarGrid2D.new()
	wall.region = Rect2i(0, 0, 38, 29)
	wall.update()
	wall.set_point_solid(Vector2i(12, 9))
	field.navigation = wall
	s.check(skills.cast(id, point), "Charge can approach a distant wall")
	_step(1.0)
	s.check(field.position_on_map.x > ORIGIN.x and field.position_on_map.x < 12 * field.TILE
		and field._passable(field.position_on_map) and protected.hp == HEALTH, "Charge cannot cross or stab through a wall")
	field.navigation = null
	field.position_on_map = ORIGIN
	field.cooldowns.clear()
	s.check(skills.cast(id, point), "begin Charge before changing weapons")
	_step(0.2)
	p.items[0].type = "bardiche"
	field.refresh_slots()
	_step(0.5)
	s.check(skills.charge == null and field.position_on_map == ORIGIN and protected.hp == HEALTH,
		"removing a spear during windup cannot resume Charge with a polearm")
	field.cooldowns.clear()
	p.items[0].type = "spear"
	p.sp = 100
	s.check(skills.cast(id, point), "begin interruptible Charge")
	_step(0.35)
	var stop: Vector2 = field.position_on_map
	field.stun_party_member({}, field.clock + 0.2)
	_step(1.0)
	s.check(skills.charge == null and field.position_on_map == stop and protected.hp == HEALTH,
		"stun cancels residual Charge travel and damage")


func run(s: SceneTree) -> void:
	var game: Node = s.game
	var original: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.player = original.duplicate(true)
	var p: Dictionary = game.player
	p.items.clear()
	p.quickSlots.fill(null)
	p.activeSkills.clear()
	p.activeProgress = {}
	p.skillCooldowns = {}
	p.gold = 6000
	p.cityReputation[str(p.city)] = 0
	s.check(game.data.items.book_double_attack.inventoryId == "SkillBook_DoubleAttack"
		and game.data.items.book_double_attack.learnSkill == DOUBLE and game.data.active[DOUBLE].id == DOUBLE,
		"Double Attack uses the sheet ID and one canonical local skill")
	for id: String in [DOUBLE, RUSH]:
		var skill: Dictionary = game.data.active[id]
		var book := "book_" + id
		s.check(skill.category == "일반" and skill.grade == "F" and skill.castType == "area"
			and skill.radius == 48 and skill.cooldown == 4 and skill.resource == "sp"
			and skill.cost == (8 if id == DOUBLE else 20) and skill.multiplier == (1.0 if id == DOUBLE else 1.1)
			and skill.additionalDamage == 0.01 and skill.additionalCost == 0.25 and game.texture(skill.icon) != null,
			"active sheet and icon for " + id)
		s.check(game.data.items[book].name == "스킬북 : " + skill.name and game.buy("bookstore", book)
			and game.use_item(p.items.back()) and id in p.activeSkills and ("skill:" + id) in p.quickSlots,
			"F bookstore acquisition and quick slot for " + id)
	s.check(p.gold == 0 and "dash" not in p.activeSkills, "both books cost 3000 and do not unlock Space dash")
	field = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions.filter(func(r): return r.id == "grassland")[0]
	field.size = Vector2(1920, 1080)
	s.root.add_child(field)
	field.set_process(false)
	field.position_on_map = ORIGIN
	field.enemies.clear()
	var skills = field.skills
	var far := ORIGIN + Vector2.RIGHT * 400
	p.sp = 100
	p.spRecovering = false
	for type: String in ["", "bow", "staff", "kite_shield"]:
		p.items = [] if type.is_empty() else [{"type":type, "slot":"right" if type == "kite_shield" else "left"}]
		s.check(not skills.cast(DOUBLE, far) and not skills.cast(RUSH, far), "requires a melee weapon: " + type)
	p.items = [{"type":"sword", "slot":"left"}]
	s.check(not skills.dash_left and field.cooldowns.is_empty() and p.sp == 100, "weapon rejection costs nothing")
	p.sp = 19
	s.check(not skills.cast(RUSH, far) and p.sp == 19 and field.cooldowns.is_empty(), "insufficient SP cannot start a rush")
	p.sp = 100
	field._use_slot(1, true)
	s.check(skills.aiming == RUSH, "numbered skill starts aimed Dash Attack")
	var cancel := InputEventMouseButton.new()
	cancel.button_index = MOUSE_BUTTON_RIGHT
	cancel.pressed = true
	field._gui_input(cancel)
	s.check(skills.aiming.is_empty() and p.sp == 100 and field.cooldowns.is_empty(), "cancel before moving, spending or starting cooldown")
	# A weapon swap changes only this user's reach, never the shared definition.
	var reach := {"sword":128, "axe":128, "mace":128, "claymore":192, "partisan":192, "bardiche":192}
	for type: String in reach:
		field.enemies.clear()
		field.cooldowns.clear()
		field.effects.clear()
		field.action_fx.reset()
		p.items[0].type = type
		p.sp = 100
		var target := _dummy(reach[type])
		var near := _dummy(20)
		s.check(skills.cast_distance(game.data.active[DOUBLE]) == reach[type] and skills.cast_distance(game.data.active[RUSH]) == 192,
			"one/two-handed reach for " + type)
		s.check(skills.cast(DOUBLE, far), "Double Attack accepted for " + type)
		_step(0.65)
		s.check(field.effects.size() == 2 and target.hp < HEALTH and near.hp == HEALTH and p.sp == 92,
			"both impacts survive a long frame and do not hit the gap: " + type)
		var thrust: bool = game.data.items[type].kind == "spear"
		var sparks: Array = field.action_fx.sparks
		s.check(sparks.size() == 2 and sparks.all(func(spark):
			return spark.thrust == thrust and spark.at.distance_to(target.at) <= 48),
			"both weapon impacts confined to the designated circle: " + type)
		field.enemies.clear()
		field.effects.clear()
		field.action_fx.reset()
		var distant := _dummy(192)
		s.check(skills.cast(RUSH, far), "Dash Attack accepted for " + type)
		_step(0.65)
		s.check(field.effects.size() == 1 and distant.hp < HEALTH and p.sp == 72
			and sparks.size() == 1 and sparks[0].thrust == thrust, "one arrival impact: " + type)
		field.position_on_map = ORIGIN
	# Check pre-roll power per hand so damage variance and critical hits cannot affect the test.
	p.items = [{"type":"sword", "slot":"left"}, {"type":"warhammer", "slot":"right"}]
	field.enemies.clear()
	field.cooldowns.clear()
	field.effects.clear()
	p.sp = 100
	var first := _dummy(128)
	s.check(skills.cast(DOUBLE, far) and not skills.cast(RUSH, far), "dual combo cannot be interrupted by a simultaneous rush")
	_step(0.15)
	var hands: Array = skills.melee.hands
	s.check(hands.size() == 2 and hands[0].power == game.attack_power(game.stats(), "left")
		and hands[1].power == game.attack_power(game.stats(), "right") and hands[1].power > hands[0].power,
		"each hand gets its own total attack power")
	var strike: int = HEALTH - first.hp
	s.check(field.attack_slot == "left" and strike > 0 and field.effects.size() == 1, "first hand hits once")
	_step(0.15)
	s.check(field.attack_slot == "right" and field.swing and not field.swing.reverse_cut
		and HEALTH - first.hp > strike, "stronger offhand swings in the normal direction")
	_step(0.4)
	s.check(field.effects.size() == 2 and p.sp == 92 and not first.has("status"), "no extra basic attack, weapon proc or SP expense")
	# Intercept an enemy before the cursor. Set the farther one first so this also tests ordering.
	field.enemies.clear()
	field.cooldowns.clear()
	field.effects.clear()
	p.sp = 100
	var beyond := _dummy(192)
	var blocking := _dummy(110)
	s.check(skills.cast(RUSH, far) and p.sp == 80 and field.cooldowns.get(RUSH) == 4 and skills.dodge_until <= field.clock,
		"Dash Attack charges once without granting dodge frames")
	s.check(skills.melee.hands.size() == 1 and is_equal_approx(skills.melee.hands[0].power, game.attack_power(game.stats(), "left") * 1.1),
		"dual rush uses main-hand power once")
	for frame in 18:
		_step(1.0 / 60)
		if skills.dash_left <= 0:
			break
		s.check(blocking.hp == HEALTH, "rush has no early damage")
	var stop: Vector2 = field.position_on_map
	s.check(stop.x > ORIGIN.x and stop.x < blocking.at.x and blocking.hp < HEALTH and beyond.hp == HEALTH
		and field.effects.size() == 1, "first obstruction takes main-hand damage on the arrival frame")
	_step(0.65)
	s.check(field.position_on_map == stop and field.effects.size() == 1 and not skills.cast(RUSH, far) and p.sp == 80,
		"no second strike, travel or repeat during cooldown")
	field.position_on_map = ORIGIN
	field.cooldowns.clear()
	field.effects.clear()
	field.floor_data.trees.append({"x":ORIGIN.x + 48, "y":ORIGIN.y, "style":0})
	skills.cast(RUSH, far)
	_step(0.65)
	field.floor_data.trees.pop_back()
	s.check(field.position_on_map.x < ORIGIN.x + 48 and field.effects.is_empty(), "no rush or damage through a tree")
	field.enemies.clear()
	field.position_on_map = ORIGIN
	field.cooldowns.clear()
	p.sp = 100
	s.check(skills.cast(RUSH, far), "clear path allows the full dash")
	_step(0.1)
	s.check(field.position_on_map.is_equal_approx(ORIGIN + Vector2.RIGHT * 96), "midway through a full dash")
	_step(0.1)
	s.check(field.position_on_map.is_equal_approx(ORIGIN + Vector2.RIGHT * 192) and skills.melee.hits == 1
		and field.swing.extension(field._weapon_phase()) >= 0.99, "attack already extended at maximum travel")
	_step(0.4)
	field.position_on_map = ORIGIN
	_dummy(128)
	s.check(skills.cast(DOUBLE, far), "can attack again after the dash")
	_step(0.15)
	field.stun_party_member({}, field.clock + 0.2)
	_step(0.5)
	s.check(field.effects.size() == 1 and skills.melee == null and field.attack_duration == 0,
		"stun cancels the second hit with no delayed damage")
	_check_areas(s)
	_check_heavy_swing(s)
	_check_knockback_swing(s)
	_check_leaping_strike(s)
	_check_armor_break(s)
	_check_thrust(s)
	_check_piercing_thrust(s)
	_check_charge(s)
	field.free()
	game.player = original
	game.log_entries.assign(journal)
