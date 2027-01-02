extends RefCounted

# v318 field.js, spell-geometry.js and utility-skills.js use map pixels and milliseconds.
# Store elapsed time in seconds throughout the Godot simulation.
const MeleeSkill := preload("res://scripts/field_melee_skill.gd")
const ArmorBreak := preload("res://scripts/field_armor_break.gd")
const Thrust := preload("res://scripts/field_thrust.gd")
const Body := preload("res://scripts/field_body_enhancement.gd")
const Shield := preload("res://scripts/field_shield.gd")
const Sweep := preload("res://scripts/field_line_sweep.gd")
const AuraStrike := preload("res://scripts/field_aura_strike.gd")
const Wave := preload("res://scripts/field_slashing_wave.gd")
const Charge := preload("res://scripts/field_charge.gd")
const LeapingStrike := preload("res://scripts/field_leaping_strike.gd")
const HeavySwing := preload("res://scripts/field_heavy_swing.gd")
const KnockbackSwing := preload("res://scripts/field_knockback_swing.gd")
const TWO_HANDED_AREA_SCALE := 1.2
const ActionFx := preload("res://scripts/field_action_fx.gd")
const ChainLightning := preload("res://scripts/chain_lightning.gd")
const GroundFire := preload("res://scripts/field_ground_fire.gd")
const Holy := preload("res://scripts/field_holy_magic.gd")
const HolyAttack := preload("res://scripts/field_holy_attack_fx.gd")
const HammerFx := preload("res://scripts/field_holy_hammer_fx.gd")
const HolyBullet := preload("res://scripts/field_holy_bullet_fx.gd")
const HolyOrb := preload("res://scripts/field_holy_orb.gd")
const ALLY_TARGETS := ["heal", Holy.HEAL, Holy.REGEN, Holy.WARD, Holy.BLESSING]
const TamingFx := preload("res://scripts/field_taming_fx.gd")
const DODGE_SECONDS := 0.12
const LEVEL_XP := [10, 20, 40, 80, 100, 120, 140, 150, 200, 250, 300, 400, 500, 500, 500, 500, 600, 700, 800, 900]
const MAGIC_PRACTICE := {
	"일반 마법": "normal_magic", "화염 마법": "fire_magic", "얼음 마법": "ice_magic",
	"전기 마법": "electric_magic", "신성 마법": "holy_magic",
}
const Ailments := preload("res://scripts/field_ailments.gd")
const STATUS_SECONDS := Ailments.SECONDS

var field: Control
var aiming := ""
var held_slot := -1
var melee: MeleeSkill
var heavy_swing: HeavySwing
var thrust: Thrust
var guard: Thrust
var shield := Shield.new()
var enhancement: Body
var charge: Charge
var wave: Wave
var aura_flights: Array[AuraStrike] = []
var leap: LeapingStrike
# A landing mark can outlast the recovery without locking other actions.
var leap_mark: LeapingStrike
var pushed: Array[Dictionary] = []
var dash_left := 0.0
var dodge_until := 0.0
var dash_direction := Vector2.ZERO
var visuals: Array[Dictionary] = []
var scheduled: Array[Dictionary] = []
var ground_fire := GroundFire.new()
var taunt := preload("res://scripts/field_taunt.gd").new()
var healing := preload("res://scripts/field_heal_fx.gd").new()
var holy := Holy.new()
var missiles: Array[Dictionary] = []
var holy_cast: Dictionary = {}
var orb: HolyOrb


func _init(owner_field: Control) -> void:
	field = owner_field


func winding_strike() -> bool:
	return heavy_swing is AuraStrike and not heavy_swing.struck


func interrupt_motion() -> void:
	if not holy_cast.is_empty():
		holy_cast.clear()
		healing.reset()
	shield.interrupt_bash()
	if wave and not wave.launched:
		wave = null
	melee = null
	guard = null
	thrust = null
	heavy_swing = null
	if leap and not leap.landed:
		leap_mark = null
	leap = null
	charge = null
	dash_left = 0
	aiming = ""
	held_slot = -1


func clear_enhancement() -> void:
	if enhancement and Game.physical_buffs.get(Body.ID) == enhancement:
		Game.physical_buffs.erase(Body.ID)
	enhancement = null


func reset() -> void:
	clear_enhancement()
	shield.reset()
	aura_flights.clear()
	wave = null
	interrupt_motion()
	leap_mark = null
	for enemy in pushed:
		enemy.erase("knockback")
	pushed.clear()
	dodge_until = 0.0
	visuals.clear()
	scheduled.clear()
	missiles.clear()
	orb = null
	ground_fire.points.clear()
	healing.reset()
	holy.reset()
	taunt.reset()


func cursor() -> Vector2:
	return field.screen_to_world(field.get_local_mouse_position())


func direction(from: Vector2, to: Vector2) -> Vector2:
	return Vector2(field.facing, 0) if from.is_equal_approx(to) else from.direction_to(to)


func target_at(point: Vector2, reach: float) -> Dictionary:
	var selected := {}
	for enemy: Dictionary in field.enemies:
		if enemy.hp <= 0 or field.position_on_map.distance_to(enemy.at) > reach:
			continue
		if field._enemy_bounds(enemy).has_point(point) and field._clear_line(field.position_on_map, enemy.at):
			if selected.is_empty() or selected.at.y < enemy.at.y:
				selected = enemy
	return selected


# Resolve the same ally for the targeting ring, a confirmed click and a
# wheel cast. Return the live actor, never an NPC template or a saved pet.
func reachable(ally: Dictionary, reach: float) -> bool:
	if ally.is_empty() or ally.hp <= 0:
		return false
	if is_same(ally, Game.player):
		return true
	var origin: Vector2 = field.position_on_map
	return origin.distance_squared_to(ally.at) <= reach * reach and field._clear_line(origin, ally.at)


func heal_target_at(point: Vector2, reach: float) -> Dictionary:
	var origin: Vector2 = field.position_on_map
	var chosen := {}
	var front := -INF
	if field._player_body_bounds().grow(5).has_point(point):
		chosen = Game.player
		front = origin.y
	for group: Array in [field.party.actors, field.field_companions]:
		for ally: Dictionary in group:
			var feet: Vector2 = ally.at
			if ally.hp <= 0 or feet.y <= front or feet.distance_squared_to(origin) > reach * reach:
				continue
			var box: Rect2 = Rect2(feet - Vector2(24, 52), Vector2(48, 52)) if ally.has("max_hp") else field._enemy_bounds(ally)
			if box.grow(5).has_point(point) and field._clear_line(origin, feet):
				chosen = ally
				front = feet.y
	return chosen


func heal_limit(ally: Dictionary) -> int:
	if is_same(ally, Game.player):
		return int(Game.stats().hp)
	if ally.has("max_hp"):
		return int(ally.max_hp)
	return int(ally.combat.max)


static func is_support(skill: Dictionary) -> bool:
	return skill.has("healingRatio") or skill.has("absorptionRatio") or skill.get("id") == Holy.BLESSING


static func support_amount(skill: Dictionary, magic_attack: float, level: int, holy_level := 0) -> int:
	if skill.get("id") == Holy.BLESSING:
		return 0 # A percentage bonus grants no HP or absorption pool.
	var base: float
	if skill.has("absorptionRatio"):
		base = skill.baseAbsorption + skill.absorptionRatio * magic_attack
	else:
		base = skill.baseRecovery + skill.healingRatio * magic_attack
	var amount: float = base * (1.0 + skill.additionalDamage * level)
	if skill.school == "신성 마법":
		var bonus := int(Game.combat_passives.holy_magic.healingBonusPercent)
		amount *= 1.0 + clampi(holy_level, 0, Game.COMBAT_PASSIVE_CAP) * bonus / 100.0
	return floori(amount + 1e-8)


func restore_hp(ally: Dictionary, requested: int) -> int:
	if ally.hp <= 0:
		return 0
	var amount := mini(requested, heal_limit(ally) - int(ally.hp))
	if amount <= 0:
		return 0
	var self_cast := is_same(ally, Game.player)
	ally.hp += amount
	if field.raid_test:
		field.company.tactics.healing(field, "player", amount)
		if not self_cast:
			field.raid_score.heal("player", amount)
	if ally.has("roster_index"):
		field.Care.sync(field, ally)
	return amount


# Potion handoffs and ordinary Heal share the existing green cast animation.
func _heal(ally: Dictionary, amount: int, skill: Dictionary = {}, point := Vector2.ZERO, recipients: Array[Dictionary] = [],
		level := 0, holy_level := 0) -> void:
	var self_cast := is_same(ally, Game.player)
	if skill.get("id") in Holy.AREA:
		field._track_aim(point)
	elif not self_cast:
		field._track_aim(ally.at)
	field.attack_held = false
	field.attack_duration = 0.0
	field.pending_offhand = {}
	if skill.is_empty() or skill.id == "heal":
		healing.begin(field.clock, {} if self_cast else ally, restore_hp(ally, amount))
	elif skill.id == Holy.BLESSING:
		healing.gesture_only(field.clock)
		holy.bless(field, skill, ally, level, holy_level)
	else:
		healing.begin(field.clock, {}, 0, true, skill.id in [Holy.MASS, Holy.WARD])
		holy.begin(field, skill, ally, point, amount, recipients)


func cast_distance(skill: Dictionary) -> float:
	if skill.id == "double_attack" and MeleeSkill.two_handed(equipped_slot("melee")):
		return 3.0 * field.TILE
	return skill.castDistance


# Scale the footprint only. Use the hand that actually casts the skill, including
# weapon-specific offhand casts, and keep the shared skill definitions unchanged.
func melee_area_scale(skill: Dictionary, slot := "") -> float:
	var required: String = skill.get("requiredWeapon", "")
	if required != "melee" and required not in MeleeSkill.KINDS:
		return 1.0
	if slot.is_empty():
		slot = equipped_slot(required)
	return TWO_HANDED_AREA_SCALE if MeleeSkill.two_handed(slot) else 1.0


# Preview and cast share the same two-handed rectangle, clipped to open ground.
func _charge_area(skill: Dictionary, ray: Vector2) -> Vector2:
	var size := Vector2(skill.width, skill.height) * melee_area_scale(skill)
	size.x = Sweep.path_length(field, field.position_on_map, ray, size.x, true)
	return size if size.x >= 8.0 else Vector2.ZERO


func melee_radius(skill: Dictionary, slot := "") -> float:
	return skill.radius * melee_area_scale(skill, slot)


func equipped_slot(kind: String) -> String:
	if kind == "shield":
		return "right" if Shield.equipped() else ""
	if kind == "melee":
		for hand: String in ["left", "right"]:
			if MeleeSkill.kind(hand) in MeleeSkill.KINDS:
				return hand
		return ""
	for slot: String in ["left", "right"]:
		var item: Dictionary = Game.data.items.get(Game.item_at_slot(slot).get("type", ""), {})
		if item.get("kind") == kind:
			return slot
	return ""


func counter_on_hit(attacker: Dictionary) -> void:
	if not guard or attacker.is_empty():
		return
	if guard.ready(field):
		thrust = guard
		thrust.release(field, Thrust.area(field.position_on_map, direction(field.position_on_map, attacker.at)))
	guard = null


func can_use(id: String) -> bool:
	shield.validate(field)
	if not holy_cast.is_empty() or (wave and not wave.launched):
		return false
	if shield.bashing() or shield.locked(id):
		return false
	if field.closed or melee != null or heavy_swing != null or guard != null or thrust != null or leap != null or charge != null or field.clock < field.player_stun_until or dash_left > 0 or not Game.player.activeSkills.has(id) or float(field.cooldowns.get(id, 0)) > 0:
		return false
	if id == "taming":
		var reason := Game.Pets.taming_block()
		if not reason.is_empty():
			Toast.post(reason)
			return false
	if Game.player.hp <= 0 or (id != "meditation" and field.exhausted()):
		Toast.post("휴식이 필요합니다.")
		return false
	var skill: Dictionary = Game.data.active[id]
	if skill.get("usesAura", false) and not Game.aura_unlocked():
		Toast.post("오러를 사용하려면 기본 기력이 %d 이상이어야 합니다." % Game.AURA_REQUIREMENT)
		return false
	var required: String = skill.get("requiredWeapon", "")
	if required != "" and equipped_slot(required).is_empty():
		Toast.post("방패를 장착하세요." if required == "shield" else "이 기술에 맞는 무기를 장착하세요.")
		return false
	return true


func select(id: String, from_button: bool) -> void:
	aiming = ""
	held_slot = -1
	if not can_use(id):
		return
	var skill: Dictionary = Game.data.active[id]
	var kind: String = skill.castType
	if kind in ["area", "target", "meleeArea", "cone"] or (from_button and kind == "projectile"):
		aiming = id
		holy.aim_started = field.clock
		field.attack_held = false
		field.attack_duration = 0
		field.pending_offhand = {}
		if id == HolyAttack.HAMMER:
			Toast.post("망치를 내려칠 방향을 클릭하세요.")
		elif id == Holy.BLESSING:
			Toast.post("자신이나 축복할 동료를 클릭하세요.")
		elif id == Holy.WARD:
			Toast.post("자신이나 보호할 동료를 클릭하세요.")
		else:
			Toast.post("자신이나 회복할 동료를 클릭하세요." if id in ALLY_TARGETS else "%s, 지점을 클릭하세요" % skill.name)
	else:
		cast(id, cursor())


func cast(id: String, point: Vector2, portrait: Dictionary = {}) -> bool:
	if not can_use(id):
		return false
	var skill: Dictionary = Game.data.active[id]
	var origin: Vector2 = field.position_on_map
	var movement := Vector2.ZERO
	if id == "dash":
		movement = field._keyboard_movement().normalized()
		if movement == Vector2.ZERO:
			Toast.post("방향키 또는 WASD를 누른 채 질주하세요.")
			return false
	var selected := {}
	var recipients: Array[Dictionary] = []
	var provoked: Array[Dictionary] = []
	if id == "taunt":
		var immune := false
		for enemy: Dictionary in field.enemies:
			if enemy.hp <= 0 or enemy.has("egg") or enemy.has("companion"):
				continue
			if origin.distance_squared_to(enemy.at) > skill.radius * skill.radius or not field._clear_line(origin, enemy.at):
				continue
			if not field.threat.can_provoke(field, enemy):
				immune = true
				continue
			provoked.append(enemy)
		if provoked.is_empty():
			Toast.post("보스가 도발에 면역인 상태입니다." if immune else "주변에 도발할 적이 없습니다.")
			return false
	elif id in ALLY_TARGETS:
		selected = portrait if not portrait.is_empty() else heal_target_at(point, skill.castDistance)
		if not reachable(selected, skill.castDistance):
			Toast.post("사거리와 시야 안에 있는 자신이나 동료를 선택하세요.")
			return false
		var can_cleanse := id == Holy.HEAL and Holy.bleeding(field, selected)
		if id in ["heal", Holy.HEAL] and selected.hp >= heal_limit(selected) and not can_cleanse:
			Toast.post("이미 HP가 가득 찼습니다.")
			return false
	elif skill.castType == "target":
		selected = target_at(point, skill.castDistance)
		if selected.is_empty():
			Toast.post("사거리 안의 대상을 클릭하세요.")
			return false
		if id == "taming" and (selected.has("egg") or Game.data.monsters[selected.kind].get("taming", 1) != 0):
			Toast.post("길들일 수 없는 대상입니다.")
			return false
	if skill.castType == "area" and (skill.category == "무기" or skill.get("requiredWeapon") == "melee"):
		point = melee_center(point, cast_distance(skill))
	var travel := 0.0
	var wave_reach := 0.0
	if id == Wave.ID:
		movement = direction(origin, point)
		wave_reach = Wave.reach(field, movement, skill.castDistance)
		if wave_reach <= 0.0:
			Toast.post("참격파를 날릴 공간이 없습니다.")
			return false
	var paths: Array[AuraStrike.Lane] = []
	if id in [AuraStrike.AXE, AuraStrike.WAVE]:
		movement = direction(origin, point)
		paths = AuraStrike.lanes(field, skill, movement, melee_area_scale(skill))
		if paths.is_empty():
			Toast.post("스킬을 사용할 공간이 없습니다.")
			return false
	var charge_area := Vector2.ZERO
	if id == Charge.ID:
		movement = direction(origin, point)
		charge_area = _charge_area(skill, movement)
		if charge_area == Vector2.ZERO:
			Toast.post("돌진할 수 있는 방향을 선택하세요.")
			return false
	var leap_plan := {}
	if id == "leaping_strike":
		leap_plan = LeapingStrike.plan(field, point, equipped_slot("axe"))
		if not leap_plan.valid:
			Toast.post("도약할 수 있는 경로와 착지 지점을 선택하세요.")
			return false
	if id == "dash_attack":
		var plan := MeleeSkill.dash_plan(field, point, equipped_slot("melee"))
		if not plan.valid:
			Toast.post("질주할 수 있는 경로를 선택하세요.")
			return false
		point = plan.point
		travel = plan.travel
	if id == HolyAttack.BUSTER and not Holy.can_place(field, point):
		Toast.post("신성 폭발을 사용할 수 있는 지면을 선택하세요.")
		return false
	if id == "firestorm" and not Rect2(Vector2.ZERO, field.world_size).has_point(point):
		return false
	if id in Holy.AREA and not Holy.can_place(field, point):
		Toast.post("회복 마법을 사용할 수 있는 지면을 선택하세요.")
		return false
	if skill.castType == "area" and (origin.distance_to(point) > cast_distance(skill) + 0.001 or not field._clear_line(origin, point)):
		Toast.post("사거리와 시야 안의 지점을 선택하세요.")
		return false
	if id == Holy.MASS:
		recipients = Holy.injured_in_area(field, point, skill.radius)
		if recipients.is_empty():
			Toast.post("범위 안에 회복이 필요한 아군이 없습니다.")
			return false
	var learned: Dictionary = Game.player.get_or_add("activeProgress", {})
	var progress: Dictionary = learned.get_or_add(id, {"level": 0, "xp": 0})
	var level := int(progress.level)
	var cost := resource_cost(skill, level)
	if Game.player[skill.resource] < cost:
		Toast.post("%s에 필요한 %s가 부족합니다." % [skill.name, str(skill.resource).to_upper()])
		return false
	var stats := Game.stats()
	var damage := 0.0
	var recovery := 0
	var holy_level := 0
	var weapon_slot := ""
	var school: String = MAGIC_PRACTICE.get(skill.school, "")
	# Read both levels before this cast grants practice.
	var aura := 0
	if skill.get("usesAura", false):
		aura = clampi(Game.player.skills.get("aura", {}).get("level", 0), 0, Game.COMBAT_PASSIVE_CAP)
	if skill.get("requiredWeapon") == "melee":
		weapon_slot = equipped_slot("melee")
	elif skill.get("requiredWeapon") == "shield":
		if id == Shield.BASH:
			damage = maxf(1, Game.attack_power(stats, "left") * skill.multiplier)
	elif skill.category == "무기" or skill.has("auraDamage"):
		weapon_slot = equipped_slot(skill.requiredWeapon)
		var weapon_power := Game.attack_power(stats, weapon_slot)
		var multiplier: float = skill.multiplier + level * skill.additionalDamage
		if skill.has("auraDamage"):
			multiplier += aura * skill.auraDamage
		damage = maxf(1, weapon_power * multiplier)
	elif is_support(skill):
		holy_level = int(Game.player.skills.get("holy_magic", {}).get("level", 0))
		recovery = support_amount(skill, stats.magicAttack, level, holy_level)
	elif skill.category == "마법":
		damage = magic_power(skill, stats.magicAttack, level, Game.passive_percent(school))
	Game.player[skill.resource] -= cost
	if skill.resource == "sp" and Game.player.sp <= 0:
		Game.player.spRecovering = true
	field.cooldowns[id] = float(skill.cooldown)
	field.combat_activity.notice()
	if not is_support(skill) and id not in ["return", "meditation", "dash", "taming", Body.ID, Shield.BLOCK, Shield.STANCE]:
		field.party.orders.offensive_input(field.clock)
	Toast.post(skill.name)
	if school != "":
		Game.practice(school, 1)
	if skill.get("usesAura", false):
		Game.practice("aura", 1)
	progress.xp += 1
	var threshold := xp_needed(level)
	if progress.xp >= threshold:
		progress.xp -= threshold
		progress.level += 1
	match id:
		Body.ID:
			enhancement = Body.new(field, skill, level, aura)
			Game.physical_buffs[Body.ID] = enhancement
		Shield.BLOCK, Shield.STANCE:
			shield.defend(field, skill)
		Shield.BASH:
			shield.bash(field, direction(origin, point), damage)
		"return":
			if field.raid_test:
				field._return_to_city()
			else:
				field._finish()
		"meditation":
			var fraction := minf(1, (skill.baseRecovery + level * skill.additionalDamage) / 100.0)
			for meter in ["mp", "sp"]:
				Game.player[meter] = mini(stats[meter], Game.player[meter] + ceili(stats[meter] * fraction))
			effect(id, origin, skill.effectDuration / 1000.0)
		"dash":
			dash_left = skill.distance
			dash_direction = movement
			dodge_until = field.clock + DODGE_SECONDS
			field.action_fx.begin_dash(field.clock, origin, dash_direction, field.facing,
				field.AdventurerPreview.body_mask(Game.player.appearance, int(field.locomotion_time)))
			field.walk_target = Vector2(-1, -1)
			field.waypoints.clear()
			field.attack_held = false
			field.attack_duration = 0
			field.pending_offhand = {}
		"taunt":
			field.attack_held = false
			field.attack_duration = 0.0
			field.pending_offhand = {}
			taunt.started = field.clock
			for enemy: Dictionary in provoked:
				field.provoke(enemy, skill.effectDuration / 1000.0)
		"heal", Holy.HEAL, Holy.REGEN, Holy.SPRING, Holy.MASS, Holy.WARD, Holy.BLESSING:
			_heal(selected, recovery, skill, point, recipients, level, holy_level)
		"taming":
			tame(selected, level)
		"flamethrowing":
			var shape := melee_shape(point)
			var fx := effect(id, shape.origin, skill.effectDuration / 1000.0)
			fx.angle = shape.get_rotation()
			fx.origin = origin
			fx.damage = damage
			fx.front = 0.0
			fx.epoch = field.party.orders.epoch
			fx.struck = []
		"double_attack", "dash_attack":
			melee = MeleeSkill.new(field, skill, point, weapon_slot, stats, level, travel)
			if melee.dash:
				field.walk_target = Vector2(-1, -1)
				field.waypoints.clear()
				dash_left = travel
				dash_direction = origin.direction_to(point)
				if dash_left > 0:
					field.action_fx.begin_dash(field.clock, origin, dash_direction, field.facing,
						field.AdventurerPreview.body_mask(Game.player.appearance, int(field.locomotion_time)))
				else:
					melee.impact(field)
		AuraStrike.AXE, AuraStrike.WAVE:
			heavy_swing = AuraStrike.new(field, skill, weapon_slot, melee_area_scale(skill, weapon_slot), movement, damage, paths)
		Wave.ID:
			wave = Wave.new(field, weapon_slot, movement, wave_reach, skill.width * melee_area_scale(skill, weapon_slot), damage)
		Charge.ID:
			charge = Charge.new(field, weapon_slot, movement, charge_area.x, charge_area.y, damage)
		Thrust.PIERCING:
			thrust = Thrust.new(field, skill, weapon_slot, melee_area_scale(skill, weapon_slot), damage)
			thrust.release(field, melee_shape(point))
		Thrust.COUNTER:
			guard = Thrust.new(field, skill, weapon_slot, melee_area_scale(skill, weapon_slot), damage)
		"armor_break":
			var ray := direction(origin + HeavySwing.PIVOT, point)
			heavy_swing = ArmorBreak.new(skill, melee_area_scale(skill, weapon_slot), ray, damage, field.party.orders.epoch, point)
			field.play_weapon_skill(weapon_slot, skill.requiredWeapon, field._weapon_center() + ray * skill.radius, heavy_swing.duration)
			field.attack_duration = heavy_swing.duration
		"leaping_strike":
			leap = LeapingStrike.new(field, point, leap_plan, weapon_slot, melee_radius(skill, weapon_slot), damage)
			leap_mark = leap
		"heavy_swing", "knockback_swing":
			var ray := direction(origin + HeavySwing.PIVOT, point)
			var swing_type := KnockbackSwing if id == "knockback_swing" else HeavySwing
			heavy_swing = swing_type.new(skill, melee_area_scale(skill, weapon_slot), ray, damage, field.party.orders.epoch)
			field.play_weapon_skill(weapon_slot, skill.requiredWeapon, field._weapon_center() + ray * skill.width, heavy_swing.duration)
			field.attack_duration = heavy_swing.duration
		"chop", "smash":
			var duration: float = skill.get("effectDuration", 350) / 1000.0
			field.play_weapon_skill(weapon_slot, skill.requiredWeapon, point, duration)
			var targets := melee_targets(point, melee_radius(skill, weapon_slot))
			var practice := {"earned": false}
			var swing = field.swing
			var impact: float = duration * (swing.start + swing.end) / 2.0 if swing else 0.08
			scheduled.append({"id": id, "epoch":field.party.orders.epoch, "targets": targets, "damage": damage, "practice": practice, "due": field.clock + impact})
		HolyAttack.ARROW, HolyAttack.BUSTER, HolyAttack.HAMMER, HolyOrb.ID:
			var ray := direction(origin if id == HolyAttack.HAMMER else field._weapon_center(), point)
			if id == HolyAttack.HAMMER:
				field.aim_direction = ray
				if absf(ray.x) > 0.001:
					field.facing = 1 if ray.x > 0 else -1
			elif id != HolyOrb.ID:
				field._track_aim(point)
			field.attack_held = false
			field.attack_duration = 0.0
			field.pending_offhand = {}
			if id in [HolyOrb.ID, HolyAttack.HAMMER]:
				healing.begin(field.clock, {}, 0, true, true)
			else:
				healing.gesture_only(field.clock)
			var delay: float = skill.impactDelay if skill.has("impactDelay") else skill.castDuration
			holy_cast = {"id":id, "damage":damage, "point":point, "ray":ray,
				"epoch":field.party.orders.epoch, "start":field.clock, "due":field.clock + delay / 1000.0}
		"chain_lightning":
			var struck: Array[Dictionary] = []
			var enemy := selected
			while not enemy.is_empty() and struck.size() < int(skill.chainCount):
				var previous: Dictionary = {} if struck.is_empty() else struck.back()
				var link := ChainLightning.new(struck.size(), previous, enemy)
				effect(id, enemy.at, skill.effectDuration / 1000.0).link = link
				hit(enemy, skill, damage)
				struck.append(enemy)
				var next := {}
				var nearest := INF
				for other: Dictionary in field.enemies:
					if other.hp <= 0 or other in struck or selected.at.distance_to(other.at) > skill.chainRadius:
						continue
					var dist: float = enemy.at.distance_to(other.at)
					if dist < nearest and field._clear_line(enemy.at, other.at):
						nearest = dist
						next = other
				enemy = next
		_:
			match skill.castType:
				"meleeArea":
					var practice := {"earned": false}
					var shape := melee_shape(point)
					var scale_factor := melee_area_scale(skill, weapon_slot)
					var dimensions := Vector2(skill.width, skill.height) * scale_factor
					var fx := effect(id, shape.origin, skill.effectDuration / 1000.0)
					fx.angle = shape.get_rotation()
					fx.area_scale = scale_factor
					for enemy: Dictionary in field.enemies:
						if enemy.hp > 0 and overlaps(shape, dimensions, field._enemy_bounds(enemy)) and field._clear_line(origin, enemy.at):
							hit(enemy, skill, damage, practice)
				"projectile":
					if id == HolyBullet.ID:
						field._track_aim(point)
						healing.begin(field.clock, {}, 0, true, true)
					emit(skill, point, damage)
					for i in range(1, int(skill.get("burstCount", 1))):
						scheduled.append({"id": id, "epoch":field.party.orders.epoch, "damage": damage, "due": field.clock + i * skill.burstInterval})
				"area":
					var fx := effect(id, point, skill.get("effectDuration", 480) / 1000.0)
					fx.from = field._weapon_center()
					if id == "firestorm":
						ground_fire.ignite(field, point, skill.radius)
					if skill.has("impactDelay"):
						scheduled.append({"id": id, "epoch":field.party.orders.epoch, "point": point, "damage": damage, "due": field.clock + skill.impactDelay / 1000.0})
					else:
						area_hit(skill, point, damage)
	return true


func effect(id: String, at: Vector2, duration: float) -> Dictionary:
	var fx := {"id": id, "at": at, "start": field.clock, "duration": duration}
	visuals.append(fx)
	return fx


func melee_center(point: Vector2, reach: float) -> Vector2:
	var origin: Vector2 = field.position_on_map
	return (origin + (point - origin).limit_length(reach)).clamp(Vector2.ZERO, field.world_size)


func melee_targets(point: Vector2, radius: float) -> Array[Dictionary]:
	var targets: Array[Dictionary] = []
	for enemy: Dictionary in field.enemies:
		if enemy.hp <= 0:
			continue
		var box: Rect2 = field._enemy_bounds(enemy)
		var closest := point.clamp(box.position, box.end)
		if point.distance_to(closest) <= radius and field._clear_line(point, enemy.at):
			targets.append(enemy)
	return targets


func melee_shape(point: Vector2) -> Transform2D:
	return Thrust.area(field.position_on_map, direction(field.position_on_map + Thrust.PIVOT, point))


# The telegraph and each swept slice share the same taper in aim-local space.
func breath_outline(skill: Dictionary, start := 0.0, end := 1.0) -> PackedVector2Array:
	var near_half := lerpf(skill.startHeight, skill.height, start) * 0.5
	var far_half := lerpf(skill.startHeight, skill.height, end) * 0.5
	return PackedVector2Array([
		Vector2(start * skill.width, -near_half), Vector2(end * skill.width, -far_half),
		Vector2(end * skill.width, far_half), Vector2(start * skill.width, near_half)
	])


func advance_breath(fx: Dictionary) -> void:
	var skill: Dictionary = Game.data.active[fx.id]
	var front := clampf((field.clock - fx.start) * 1000.0 / skill.travelDuration, 0, 1)
	if front <= fx.front:
		return
	var slice := Transform2D(fx.angle, fx.at) * breath_outline(skill, fx.front, front)
	fx.front = front
	var bounds := Rect2(slice[0], Vector2.ZERO)
	for vertex in slice:
		bounds = bounds.expand(vertex)
	for enemy: Dictionary in field.enemies:
		if enemy.hp <= 0 or enemy in fx.struck:
			continue
		var box: Rect2 = field._enemy_bounds(enemy)
		if not bounds.intersects(box):
			continue
		var body := PackedVector2Array([box.position, Vector2(box.end.x, box.position.y),
			box.end, Vector2(box.position.x, box.end.y)])
		if not Geometry2D.intersect_polygons(slice, body).is_empty() and field._clear_line(fx.origin, enemy.at):
			fx.struck.append(enemy)
			hit(enemy, skill, fx.damage, {}, fx.epoch)


# The X axis runs from the near edge to the far edge. Test all four separating axes.
func overlaps(shape: Transform2D, dimensions: Vector2, box: Rect2) -> bool:
	var half := dimensions / 2
	var gap := box.get_center() - (shape.origin + shape.x * half.x)
	for axis: Vector2 in [shape.x, shape.y, Vector2.RIGHT, Vector2.DOWN]:
		var extent := half.x * absf(shape.x.dot(axis)) + half.y * absf(shape.y.dot(axis)) + box.size.dot(axis.abs()) / 2
		if absf(gap.dot(axis)) > extent:
			return false
	return true


func advance_dash(delta: float) -> void:
	var remaining := minf(dash_left, ActionFx.DASH_SPEED * delta)
	while remaining > 0.0:
		var step := minf(4, remaining)
		var next: Vector2 = field.position_on_map + dash_direction * step
		if not next.is_equal_approx(field._clamp_position(next)) or not field._can_step(field.position_on_map, next):
			dash_left = 0
			if melee:
				field.attack_duration = 0.0
				melee = null
			dodge_until = 0.0
			return
		field.position_on_map = next
		field.action_fx.dash_distance += step
		dash_left = maxf(0, dash_left - step)
		remaining -= step
	if melee and melee.dash and dash_left == 0.0 and melee.hits == 0:
		melee.impact(field)


func area_hit(skill: Dictionary, point: Vector2, damage: float, launched := -1) -> void:
	for enemy: Dictionary in field.enemies:
		if enemy.hp > 0 and point.distance_to(enemy.at) <= skill.radius and field._clear_line(point, enemy.at):
			hit(enemy, skill, damage, {}, launched)


func emit(skill: Dictionary, point: Vector2, damage: float, launched := -1, caster: Dictionary = {}) -> void:
	var origin: Vector2 = field._weapon_center() if caster.is_empty() else caster.at + Vector2.UP * 20
	var count := int(skill.get("pellets", 1))
	var aim := direction(origin, point)
	# Keep the ring ahead of the caster without moving the collision origin.
	var launch := origin
	if skill.id in ["magic_arrow", "fireball", "iceball"] and field._clear_line(origin, origin + aim * 32):
		launch += aim * 32
	if skill.has("castSheet"):
		var flash := effect(skill.id, launch, skill.castDuration / 1000.0)
		flash.sheet = skill.castSheet
		flash.frames = skill.get("castFrames", skill.get("effectFrames", 8))
		flash.angle = aim.angle() if count > 1 or skill.id == "magic_arrow" else 0.0
	for i in count:
		var offset := (float(i) / (count - 1) - 0.5) * float(skill.spread) if count > 1 else 0.0
		missiles.append({"epoch":field.party.orders.epoch if launched < 0 else launched, "id": skill.id, "at": origin, "ray": aim.rotated(offset), "launch": launch,
			"damage": damage, "remaining": float(skill.range), "age": 0.0, "struck": []})
		if not caster.is_empty():
			missiles.back().caster = caster
			missiles.back().launch_stats = caster.combat


func _strike_hammer(skill: Dictionary, cast: Dictionary) -> void:
	# The cone follows the caster until impact. Its afterglow stays at that point.
	var origin: Vector2 = field.position_on_map
	var fx := effect(skill.id, origin, HammerFx.DURATION)
	fx.start = cast.start
	fx.ray = cast.ray
	var radius: float = skill.radius
	var half_cos := cos(HeavySwing.aperture(skill))
	for enemy: Dictionary in field.enemies:
		if enemy.hp <= 0 or enemy.has("companion") or field._airborne(enemy):
			continue
		if cast.epoch < enemy.get("party_protected_epoch", 0):
			continue
		var offset: Vector2 = enemy.at - origin
		# Include the two boundary rays despite rounding at map coordinates.
		if offset.length_squared() > (radius + 0.001) ** 2 or offset.dot(cast.ray) + 0.001 < half_cos * offset.length():
			continue
		if field._clear_line(origin, enemy.at):
			hit(enemy, skill, cast.damage, {}, cast.epoch)


# The direction or ground point is locked on confirmation. Only the windup is
# interruptible. Already launched arrows and detonated flashes finish independently.
func _release_holy() -> void:
	var cast := holy_cast
	holy_cast = {}
	if Game.player.hp <= 0 or field.clock < field.player_stun_until or field.closed:
		return
	var skill: Dictionary = Game.data.active[cast.id]
	if cast.id == HolyOrb.ID:
		orb = HolyOrb.new(cast)
		return
	if cast.id == HolyAttack.HAMMER:
		_strike_hammer(skill, cast)
		return
	if cast.id == HolyAttack.BUSTER:
		effect(cast.id, cast.point, (skill.effectDuration - skill.impactDelay) / 1000.0)
		area_hit(skill, cast.point, cast.damage, cast.epoch)
		return
	var origin: Vector2 = field._weapon_center()
	emit(skill, origin + cast.ray * skill.range, cast.damage, cast.epoch)
	# Sweep the length of the drawn arrow too, including close enemies and
	# walls. This distance counts toward the total ten-tile range.
	var shot: Dictionary = missiles.back()
	var first_step: float = HolyAttack.TIP / skill.speed + (field.clock - cast.due)
	if advance_missile(shot, first_step):
		missiles.pop_back()


func advance(delta: float) -> void:
	if enhancement and enhancement.remaining() <= -Body.Fx.FADE_DURATION:
		clear_enhancement()
	shield.advance(field)
	if wave and wave.advance(field):
		wave = null
	if guard and not guard.ready(field):
		guard = null
	if thrust:
		thrust.advance(field)
		if field.attack_duration <= 0.0:
			thrust = null
	if charge and field.attack_duration <= 0.0:
		charge = null
	if leap:
		leap.impact(field)
		if field.attack_duration <= 0.0:
			leap = null
	if leap_mark and field.clock - leap_mark.started >= LeapingStrike.FADE_END:
		leap_mark = null
	if heavy_swing:
		var winding := winding_strike()
		heavy_swing.advance(field)
		if winding and heavy_swing.struck:
			aura_flights.append(heavy_swing)
		if field.attack_duration <= 0.0:
			heavy_swing = null
	for i in range(aura_flights.size() - 1, -1, -1):
		if aura_flights[i].advance_flight(field):
			aura_flights.remove_at(i)
	for i in range(pushed.size() - 1, -1, -1):
		var enemy := pushed[i]
		if enemy.hp <= 0 or enemy.has("companion") or not enemy.has("knockback") or enemy.knockback.advance(field, enemy):
			enemy.erase("knockback")
			pushed.remove_at(i)
	if melee:
		melee.advance(field)
		if field.clock - melee.started >= MeleeSkill.DURATION:
			melee = null
	healing.advance(field.clock)
	holy.advance(field)
	taunt.advance(field.clock)
	for i in range(missiles.size() - 1, -1, -1):
		if advance_missile(missiles[i], delta):
			missiles.remove_at(i)
	if not holy_cast.is_empty() and field.clock >= holy_cast.due:
		_release_holy()
	if orb and orb.advance(field):
		orb = null
	# Preserve chronological order when a slow frame crosses multiple due times.
	for event: Dictionary in scheduled.duplicate():
		if event.due > field.clock:
			continue
		scheduled.erase(event)
		var skill: Dictionary = Game.data.active[event.id]
		if event.has("targets"):
			for target: Dictionary in event.targets:
				if target.hp > 0 and target in field.enemies:
					hit(target, skill, event.damage, event.practice, event.epoch)
		elif event.has("point"):
			area_hit(skill, event.point, event.damage, event.epoch)
		else:
			emit(skill, cursor(), event.damage, event.epoch)
	for i in range(visuals.size() - 1, -1, -1):
		if visuals[i].id == HolyAttack.HAMMER and not visuals[i].has("spark"):
			# The world transform is reset each frame by Expedition._update_camera.
			var elapsed: float = field.clock - visuals[i].start - HammerFx.IMPACT
			if elapsed >= 0 and elapsed < 0.155:
				var kick := Vector2(-1.3 * sin(elapsed * 126 + 2), 3.1 * cos(elapsed * 145))
				field.world_view.position += (kick * pow(1.0 - elapsed / 0.155, 2)).round()
		if visuals[i].id == "taming":
			var fx := visuals[i]
			if fx.target.hp <= 0:
				visuals.remove_at(i)
				continue
			if fx.has("message") and field.clock >= fx.target.tame_reveal_at:
				Toast.post(fx.message)
				fx.erase("message")
		if visuals[i].id == "flamethrowing" and visuals[i].front < 1.0:
			advance_breath(visuals[i])
		if field.clock - visuals[i].start >= visuals[i].duration:
			visuals.remove_at(i)
	ground_fire.advance(field)
	if held_slot >= 0:
		var id: String = field._slot_skill(held_slot)
		if Game.data.active.get(id, {}).get("castType") == "projectile" and field.cooldowns.get(id, 0) <= 0:
			cast(id, cursor())


func advance_missile(shot: Dictionary, delta: float) -> bool:
	if shot.id == HolyOrb.ID:
		return HolyOrb.advance_bolt(field, shot, delta)
	var skill: Dictionary = Game.data.active[shot.id]
	var distance := minf(shot.remaining, skill.speed * delta)
	var previous: Vector2 = shot.at
	shot.at += shot.ray * distance
	shot.remaining -= distance
	shot.age += delta
	var width := float(skill.get("projectileWidth", 8))
	var height := float(skill.get("projectileHeight", 8))
	var sweep := Transform2D(shot.ray.angle(), previous - shot.ray * width / 2)
	var nearest := {}
	var nearest_distance := INF
	var npc_shot := shot.has("caster")
	var targets: Array = field.party.orders.threats if npc_shot else field.enemies
	var path := Rect2(previous, Vector2.ZERO).expand(shot.at).grow(192)
	for candidate: Dictionary in targets:
		var enemy: Dictionary = candidate.enemy if npc_shot else candidate
		if enemy.hp <= 0 or enemy in shot.struck or (npc_shot and not path.has_point(enemy.at) and not enemy.has("king")):
			continue
		var bounds: Rect2 = field._enemy_bounds(enemy)
		if not overlaps(sweep, Vector2(distance + width, height), bounds):
			continue
		var impact_at: Vector2 = field.company.visible_center(field, bounds) if npc_shot and field.company else bounds.get_center()
		if not field._clear_line(previous, impact_at):
			continue
		if npc_shot and not field.party.orders.can_hit(enemy, field.clock, shot.epoch):
			continue
		if skill.get("piercing", false):
			hit(enemy, skill, shot.damage, {}, shot.epoch)
			shot.struck.append(enemy)
		else:
			var along := (bounds.get_center() - previous).dot(shot.ray)
			if along < nearest_distance:
				nearest_distance = along
				nearest = enemy
	if not nearest.is_empty():
		if skill.has("impactSheet"):
			# Anchor the ring at contact even if the simulation crossed the target in one tick.
			var contact: Vector2 = previous + shot.ray * clampf(nearest_distance - width / 2, 0.0, distance)
			if skill.id == "magic_arrow":
				finish_arrow(shot, contact)
			var impact := effect(skill.id, contact, skill.impactDuration / 1000.0)
			impact.sheet = skill.impactSheet
			if skill.id == "magic_arrow":
				impact.angle = shot.ray.angle()
		if npc_shot:
			# A companion's magic arrow uses the caster's crit and threat, never player XP.
			if shot.caster.hp > 0:
				field._direct_hit(nearest, shot.damage, true, 1.0, true, "normal", shot.launch_stats, shot.epoch, shot.caster)
		else:
			var before: float = nearest.hp
			hit(nearest, skill, shot.damage, {}, shot.epoch)
			if shot.id == HolyAttack.ARROW and nearest.hp < before:
				var flash := effect(shot.id, field._enemy_bounds(nearest).get_center(), HolyAttack.HIT_TIME)
				flash.ray = shot.ray
		return true
	var blocked: bool = not field._clear_line(previous, shot.at)
	if skill.id == "magic_arrow" and (blocked or shot.remaining <= 0):
		finish_arrow(shot, previous if blocked else shot.at)
	return shot.remaining <= 0 or blocked


func finish_arrow(shot: Dictionary, contact: Vector2) -> void:
	# Leave only a fading ribbon and glints, never a second damaging missile.
	var tail := effect(shot.id, contact, 0.30)
	tail.launch = shot.launch
	tail.ray = shot.ray


func hit(enemy: Dictionary, skill: Dictionary, damage: float, practice: Dictionary = {}, launched := -1, spark := Vector2.INF) -> void:
	var element := Game.magic_element(skill.get("school", ""))
	var impact: Dictionary = field._direct_hit(enemy, damage, skill.category == "마법", 1.0, false, element, {}, launched)
	if impact.is_empty():
		return
	if not practice.is_empty() and not practice.earned:
		Game.practice(skill.requiredWeapon, 1)
		practice.earned = true
	if spark.is_finite():
		field.action_fx.melee_hit(spark, field.attack_direction, field.clock, false)
	if skill.get("id") in ["electric_shock", "chain_lightning", "lightning_bolt"]:
		var popup: Dictionary = field.effects.back()
		# Damage labels rise 62px from their origin. Keep them above the monster and its weapon.
		popup.at.y = minf(popup.at.y - 10, field._enemy_overhead_anchor(enemy).y + 30)
		if skill.id == "lightning_bolt":
			popup.at.x += 44
	if skill.get("id") in [HolyAttack.BUSTER, HolyAttack.HAMMER]:
		effect(skill.id, field._enemy_bounds(enemy).get_center(), HolyAttack.HIT_TIME).spark = true
	if skill.get("id") == HolyBullet.ID:
		effect(HolyBullet.ID, field._enemy_bounds(enemy).get_center(), HolyBullet.IMPACT_TIME)
	if skill.get("id") == HolyOrb.ID:
		effect(HolyOrb.ID, field._enemy_bounds(enemy).get_center(), HolyOrb.FADE)
	if skill.get("id") == "iceball":
		# Clear the shatter animation.
		var number: Dictionary = field.effects.back()
		number.at.y -= 60
	if enemy.hp <= 0:
		return
	if skill.get("id") == "knockback_swing":
		KnockbackSwing.push(field, enemy, skill.knockbackDistance, field.attack_elapsed - heavy_swing.contact)
	var charged: bool = element == "electric" and has_status(enemy, "감전")
	var status: String = "기절" if charged else str(skill.get("statusEffect", ""))
	if not STATUS_SECONDS.has(status) or (not charged and randf() >= float(skill.get("statusChance", 0))):
		return
	if charged:
		enemy.status.erase("감전")
	# Burning uses the non-critical portion of the hit.
	apply_status(enemy, status, impact.base)


func has_status(enemy: Dictionary, status: String) -> bool:
	return Ailments.active(enemy, status, field.clock)


func apply_status(enemy: Dictionary, status: String, dealt: int, duration := 0.0, source_id := "player") -> void:
	Ailments.apply(field, enemy, status, dealt, duration, source_id)


static func tick_interval(status: String) -> float:
	return Ailments.interval(status)


func tick_status(enemy: Dictionary) -> void:
	Ailments.advance(field, enemy)


func tame(enemy: Dictionary, level: int) -> void:
	if not Game.Pets.taming_block().is_empty():
		return
	field.party.orders.protect(field, enemy)
	var monster: Dictionary = Game.data.monsters[enemy.kind]
	var ratio: float = 100.0 * float(enemy.hp) / enemy.combat.max
	var bonus := 20 if ratio <= 10 else (10 if ratio <= 25 else (0 if ratio <= 50 else (-10 if ratio <= 75 else -20)))
	var chance := clampf(36 + level * 6 + Game.player.attributes.cha + bonus, 0, 100)
	# Resolve exactly once at cast time. The reveal follows the live enemy or its replacement ally.
	var direction_x := signf(enemy.at.x - field.position_on_map.x)
	var start: Vector2 = field.position_on_map + Vector2(16 * direction_x, -23)
	var fx := effect("taming", start, TamingFx.DURATION)
	if randf() * 100 >= chance:
		enemy.tame_reaction_until = field.clock + 0.15
		enemy.tame_reveal_at = field.clock + TamingFx.REVEAL
		fx.target = enemy
		fx.message = "%s 길들이기에 실패했습니다." % monster.name
		return
	# Transfer the remaining fraction to the species HP pool, then apply the capture floor.
	var hp := floori(float(enemy.hp) * monster.max / enemy.combat.max)
	var record := {"kind": enemy.kind, "name": monster.name, "hp": mini(hp, monster.max), "level": monster.level, "experience": 0}
	if not enemy.weapon.is_empty():
		record.weapon = enemy.weapon
	record.hp = maxi(record.hp, ceili(monster.max * 0.5))
	Game.Pets.capture(record)
	Game.mark_unread("companions")
	field.enemies.erase(enemy)
	var key: Variant = Game.player.companions.size() - 1 if field.testing else field.party.slot("player", record)
	fx.target = field.add_field_companion(record, enemy.at, key)
	fx.target.safe_until = field.clock + 3.0
	fx.target.tame_reveal_at = field.clock + TamingFx.REVEAL
	fx.message = "%s 길들이기에 성공했습니다." % monster.name


# Horizontal sprite strips share the native scale of the caster.
func draw_sheet(path: String, frame: int, at: Vector2, angle := 0.0, anchor := Vector2(0.5, 0.5), frames := 8, pixel_scale := 1.0) -> void:
	var art := Game.texture(path)
	if not art:
		return
	var cell := Vector2(float(art.get_width()) / frames, art.get_height())
	var source := Rect2(Vector2(cell.x * frame, 0), cell)
	var dest := Rect2(-cell * anchor * pixel_scale, cell * pixel_scale)
	field.world_view.draw_set_transform(at, angle, Vector2.ONE * field.OBJECT_SCALE)
	field.world_view.draw_texture_rect_region(art, dest, source)
	field.world_view.draw_set_transform(Vector2.ZERO)


# Both layers share the same ground contact and timeline, behind and in front of actors.
func draw_great_flame(fx: Dictionary, path: String) -> void:
	var count := int(Game.data.active.firestorm.frames)
	draw_sheet(path, effect_frame(fx, count), fx.at.round(), 0, Vector2(0.5, 0.8), count, 2.0)


# The cast point is pixel (40, 56) in both 80 x 88 frost cloud layers.
func draw_frost_cloud(fx: Dictionary, path: String) -> void:
	var count := int(Game.data.active.frost_cloud.frames)
	draw_sheet(path, effect_frame(fx, count), fx.at.round(), 0, Vector2(0.5, 56.0 / 88.0), count)


func draw_electric_shock(fx: Dictionary, path: String) -> void:
	var count := int(Game.data.active.electric_shock.frames)
	draw_sheet(path, effect_frame(fx, count), fx.at.round(), 0, Vector2(0.5, 62.0 / 112.0), count)


# The first seven frames contain only airborne sparks and the descending leader.
# Start the strike and its ground layer on the same tick as the scheduled hit.
func lightning_frame(fx: Dictionary) -> int:
	var skill: Dictionary = Game.data.active.lightning_bolt
	var frame := effect_frame(fx, skill.frames)
	if field.clock < fx.start + skill.impactDelay / 1000.0:
		return mini(frame, int(skill.impactFrame) - 1)
	return maxi(frame, skill.impactFrame)


func draw_ground() -> void:
	for strike in aura_flights:
		strike.draw_ground(field.world_view, field.clock)
	if aiming in [AuraStrike.AXE, AuraStrike.WAVE]:
		var skill: Dictionary = Game.data.active[aiming]
		var ray := direction(field.position_on_map, cursor())
		AuraStrike.draw_guides(field, skill, ray, melee_area_scale(skill))
	elif aiming == Wave.ID:
		var skill: Dictionary = Game.data.active[aiming]
		var ray := direction(field.position_on_map, cursor())
		Wave.Fx.draw_range(field.world_view, field.position_on_map, ray, Wave.reach(field, ray, skill.castDistance), skill.width * melee_area_scale(skill))
	elif aiming == Shield.BASH:
		var origin: Vector2 = field.position_on_map
		HeavySwing.draw_aim(field.world_view, origin, direction(origin, cursor()), Game.data.active[aiming], 1.0)
	elif aiming == HolyAttack.HAMMER:
		var origin: Vector2 = field.position_on_map
		HeavySwing.draw_aim(field.world_view, origin, direction(origin, cursor()), Game.data.active[aiming],
			1.0, Color("#4caf5040"), Color("#72d572cc"))
	elif aiming == Charge.ID:
		var skill: Dictionary = Game.data.active[aiming]
		var origin: Vector2 = field.position_on_map
		var ray := direction(origin, cursor())
		var area := _charge_area(skill, ray)
		Charge.draw_range(field.world_view, origin, ray, area.x, area.y, field.clock)
	elif aiming == Thrust.PIERCING:
		var skill: Dictionary = Game.data.active[aiming]
		Thrust.draw_range(field.world_view, melee_shape(cursor()), Vector2(skill.width, skill.height) * melee_area_scale(skill))
	if charge:
		charge.draw_ground(field.world_view, field.clock)
	if thrust:
		thrust.draw_ground(field.world_view, field.attack_elapsed)
	if leap_mark:
		leap_mark.fx.draw_ground(field.world_view, field.clock - leap_mark.started)
	ground_fire.draw(field.world_view, field.clock, true)
	holy.draw_ground(field)
	if holy_cast.get("id") == HolyAttack.BUSTER:
		HolyAttack.buster_ground(field.world_view, holy_cast.point, field.clock - holy_cast.due)
	elif holy_cast.get("id") == HolyAttack.HAMMER:
		HammerFx.draw_ground(field.world_view, field.position_on_map, holy_cast.ray, field.clock - holy_cast.start)
	for fx: Dictionary in visuals:
		if fx.id == HolyAttack.BUSTER and not fx.has("spark"):
			HolyAttack.buster_ground(field.world_view, fx.at, field.clock - fx.start)
		elif fx.id == HolyAttack.HAMMER and not fx.has("spark"):
			HammerFx.draw_ground(field.world_view, fx.at, fx.ray, field.clock - fx.start)
	for shot: Dictionary in missiles:
		if shot.id == HolyAttack.ARROW:
			HolyAttack.arrow_ground(field.world_view, shot.at, shot.ray)
	if aiming in Holy.AREA:
		var skill: Dictionary = Game.data.active[aiming]
		var at := cursor()
		if field.position_on_map.distance_to(at) <= skill.castDistance and Holy.can_place(field, at) and field._clear_line(field.position_on_map, at):
			Holy.Fx.draw_aim(field.world_view, aiming, at, field.clock - holy.aim_started, skill.radius)
	elif aiming in ALLY_TARGETS or aiming.begins_with("give:"):
		var reach: float = Game.data.active[aiming].castDistance if aiming in ALLY_TARGETS else field.Care.GIVE_RANGE
		var ally: Dictionary = field.party_hud.actor_at(field.get_local_mouse_position()) if field.party_hud else {}
		if ally.is_empty():
			ally = heal_target_at(cursor(), reach)
		var valid := reachable(ally, reach)
		if valid and aiming in [Holy.HEAL, Holy.REGEN, Holy.WARD, Holy.BLESSING]:
			Holy.Fx.draw_aim(field.world_view, aiming, Holy.feet(field, ally), field.clock - holy.aim_started)
		elif valid and (aiming == "heal" or not is_same(ally, Game.player)):
			var feet := Holy.feet(field, ally)
			var view: Node2D = field.world_view
			view.draw_set_transform(feet.round(), 0.0, Vector2(1.0, 0.4))
			view.draw_arc(Vector2.ZERO, 43, 0.0, TAU, 48, Color("#8affaa"), 3)
			view.draw_set_transform(Vector2.ZERO)
	for fx: Dictionary in visuals:
		if fx.id == "firestorm":
			draw_great_flame(fx, Game.data.active.firestorm.groundSheet)
		elif fx.id == "lightning_bolt":
			var bolt: Dictionary = Game.data.active.lightning_bolt
			var index := lightning_frame(fx) - int(bolt.impactFrame)
			if index >= 0:
				draw_sheet(bolt.groundSheet, index, fx.at.round(), 0, Vector2(0.5, 0.5), bolt.frames - bolt.impactFrame)
		elif fx.id == "electric_shock":
			draw_electric_shock(fx, Game.data.active.electric_shock.groundSheet)
		elif fx.id == "frost_cloud":
			draw_frost_cloud(fx, Game.data.active.frost_cloud.groundSheet)
		elif fx.id == "meditation":
			var skill: Dictionary = Game.data.active[fx.id]
			draw_sheet(skill.groundSheet, effect_frame(fx, skill.frames), field.position_on_map.round(), 0, Vector2(0.5, 0.5), skill.frames)


func effect_frame(fx: Dictionary, count: int) -> int:
	return clampi(floori((field.clock - fx.start) / fx.duration * count), 0, count - 1)


# The flight texture contains a 60-pixel ribbon and the tip, in native art pixels.
# Crop the back at launch, then crop the tip away when the missile expires.
func draw_magic_arrow(shot: Dictionary, fade := -1.0) -> void:
	var skill: Dictionary = Game.data.active.magic_arrow
	var art := Game.texture(skill.sheet)
	var scale: float = field.OBJECT_SCALE
	var ray: Vector2 = shot.ray
	var travel: float = (shot.at - shot.launch).dot(ray) / scale
	if travel < 0:
		return
	var flight := fade < 0
	var opacity := 1.0 if flight else 1.0 - smoothstep(0.0, 0.095, fade)
	if opacity > 0:
		var length := mini(60, roundi(travel * opacity))
		var width := length + (12 if flight else 0)
		if width > 0:
			var src := Rect2(60 - length, 0, width, art.get_height()) if flight else Rect2(0, 0, 46, art.get_height())
			var dest := Rect2(-length, -art.get_height() * 0.5, width, art.get_height())
			field.world_view.draw_set_transform(shot.at.round(), ray.angle(), Vector2.ONE * scale)
			field.world_view.draw_texture_rect_region(art, dest, src, Color(1, 1, 1, opacity))
			field.world_view.draw_set_transform(Vector2.ZERO)

	# Sample fixed positions along the path. Their age depends on distance, not frame rate.
	var elapsed := maxf(fade, 0.0)
	var speed: float = skill.speed / scale
	var first := maxi(0, floori((travel - 17 - speed * 0.29) / 8))
	var last := floori((travel - 17) / 8)
	for i in range(first, last + 1):
		var offset := 10 + 8 * i
		var lifetime := 0.13 + 0.04 * ((i * 3) % 5)
		var t := (elapsed + (travel - offset - 7) / speed) / lifetime
		if t >= 1:
			continue
		var drift := (1.0 + (3 + i % 6) * t * (2.0 - t)) * (1 if i % 2 == 0 else -1)
		var pos: Vector2 = shot.launch + (ray * (offset + t * 4) + ray.orthogonal() * drift).round() * scale
		var color := Color("#b2f0ff", 0.95 * (1.0 - t * t))
		if i % 4 == 0 and t < 0.62:
			field.world_view.draw_rect(Rect2(pos + Vector2.UP * scale, Vector2(1, 3) * scale), color)
			field.world_view.draw_rect(Rect2(pos - Vector2.RIGHT * scale, Vector2(3, 1) * scale), color)
		else:
			field.world_view.draw_rect(Rect2(pos, Vector2.ONE * scale), color)


func draw_iceball(shot: Dictionary, skill: Dictionary) -> void:
	var ray: Vector2 = shot.ray
	var at: Vector2 = shot.at.round()
	var distance: float = shot.age * skill.speed
	# Keep the facets upright and position the trailing flecks along the flight path.
	for j in 8:
		var age := fmod(distance + j * 19.0, 74.0)
		if age + 10 > distance or age > 65:
			continue
		var side := ray.orthogonal() * (1 if j % 2 == 0 else -1)
		var offset := -ray * (12 + age) + side * (5 + (j % 4) * 2 + age * 0.09)
		var pos := (at + offset).round()
		var size := 2 if age > 48 else 4
		field.world_view.draw_rect(Rect2(pos, Vector2(size, size)), Color("#d9ffff") if j % 3 else Color("#72d4ff"))
		if age < 39 and j % 3 == 1:
			field.world_view.draw_rect(Rect2(pos + Vector2(1, -2), Vector2(2, 8)), Color.WHITE)
			field.world_view.draw_rect(Rect2(pos + Vector2(-2, 1), Vector2(8, 2)), Color.WHITE)
	var frame := floori(shot.age * skill.animationFps) % int(skill.frames)
	draw_sheet(skill.sheet, frame, at, 0, Vector2(0.5, 0.5), skill.frames)


# Each 32x20 flight frame has its core at (22, 10). Reveal the short flame
# as it moves away so the tail never extends behind the caster.
func draw_fireball(shot: Dictionary, skill: Dictionary) -> void:
	var art := Game.texture(skill.sheet)
	if not art:
		return
	var frame := floori(shot.age * skill.animationFps) % int(skill.frames)
	var travel := roundi(shot.age * skill.speed / field.OBJECT_SCALE)
	var tail := clampi(travel - 4, 6, 22)
	var src := Rect2(frame * 32 + 22 - tail, 0, tail + 10, 20)
	var dest := Rect2(-tail, -10, tail + 10, 20)
	field.world_view.draw_set_transform(shot.at.round(), shot.ray.angle(), Vector2.ONE * field.OBJECT_SCALE)
	field.world_view.draw_texture_rect_region(art, dest, src)
	field.world_view.draw_set_transform(Vector2.ZERO)


func draw() -> void:
	holy.draw_front(field)
	for strike in aura_flights:
		strike.draw(field.world_view, field.clock)
	if wave:
		wave.draw(field.world_view, field.clock)
	if leap_mark:
		leap_mark.fx.draw_front(field.world_view, field.clock - leap_mark.started)
	ground_fire.draw(field.world_view, field.clock, false)
	if holy_cast.get("id") == HolyOrb.ID or orb:
		var age: float = field.clock - (orb.started if orb else holy_cast.start)
		HolyOrb.Fx.draw_orb(field.world_view, HolyOrb.center(field.position_on_map, age), age)
	if holy_cast.get("id") == HolyAttack.HAMMER:
		HammerFx.draw_front(field.world_view, field.position_on_map, holy_cast.ray, field.clock - holy_cast.start)
	elif not holy_cast.is_empty() and holy_cast.id != HolyOrb.ID:
		HolyAttack.draw_windup(field, holy_cast)
	for shot: Dictionary in missiles:
		if shot.id == HolyOrb.ID:
			HolyOrb.Fx.draw_flight(field.world_view, shot.at, shot.ray, shot.distance)
			continue
		if shot.id == HolyAttack.ARROW:
			HolyAttack.draw_arrow(field.world_view, shot)
			continue
		if shot.id == HolyBullet.ID:
			HolyBullet.draw_flight(field.world_view, shot.at, shot.ray, shot.age, Game.data.active[shot.id].speed)
			continue
		if shot.id == "magic_arrow":
			draw_magic_arrow(shot)
			continue
		var skill: Dictionary = Game.data.active[shot.id]
		var frames := int(skill.get("frames", 8))
		if shot.id == "iceball":
			draw_iceball(shot, skill)
		elif shot.id == "fireball":
			draw_fireball(shot, skill)
		elif frames == 1:
			# Keep the shared round projectile aligned with the pixel grid at every angle.
			draw_sheet(skill.sheet, 0, shot.at.round(), 0.0, Vector2(0.5, 0.5), 1)
		else:
			var frame := floori(shot.age * skill.get("animationFps", 24)) % frames
			draw_sheet(skill.sheet, frame, shot.at, shot.ray.angle(), Vector2(0.5, 0.5), frames)
	for fx: Dictionary in visuals:
		draw_effect(fx)
	if thrust and thrust.motion is Thrust.SpearPose:
		Thrust.SpearPose.draw_flash(field.world_view, thrust.shape, thrust.dimensions, field.attack_elapsed)
	if aiming.begins_with("give:"):
		field.world_view.draw_arc(field.position_on_map, field.Care.GIVE_RANGE, 0, TAU, 64, Color("#a7fcbeaa"), 2)
	elif aiming not in ["", Thrust.PIERCING, Charge.ID, Wave.ID, AuraStrike.AXE, AuraStrike.WAVE, Shield.BASH, HolyAttack.HAMMER]:
		draw_aim(Game.data.active[aiming])


func draw_effect(fx: Dictionary) -> void:
	if fx.id == HolyAttack.HAMMER and not fx.has("spark"):
		HammerFx.draw_front(field.world_view, fx.at, fx.ray, field.clock - fx.start)
		return
	if fx.id == HolyOrb.ID:
		HolyOrb.Fx.draw_impact(field.world_view, fx.at, field.clock - fx.start)
		return
	if fx.id in [HolyAttack.ARROW, HolyAttack.BUSTER, HolyAttack.HAMMER]:
		HolyAttack.draw_effect(field.world_view, fx, field.clock - fx.start)
		return
	if fx.id == HolyBullet.ID:
		HolyBullet.draw_impact(field.world_view, fx.at, field.clock - fx.start)
		return
	if fx.id == "armor_break":
		ArmorBreak.draw_impact(field.world_view, fx, field.clock - fx.start)
		return
	if fx.id == "taming":
		TamingFx.draw(field, fx)
		return
	var skill: Dictionary = Game.data.active[fx.id]
	if fx.has("sheet"):
		var count := int(fx.get("frames", skill.get("effectFrames", 8)))
		draw_sheet(fx.sheet, effect_frame(fx, count), fx.at.round(), fx.get("angle", 0.0), Vector2(0.5, 0.5), count)
		return
	if fx.id == "firestorm":
		draw_great_flame(fx, skill.sheet)
		return
	if fx.id == "frost_cloud":
		draw_frost_cloud(fx, skill.sheet)
		return
	if fx.id == "electric_shock":
		draw_electric_shock(fx, skill.sheet)
		return
	if fx.id == "magic_arrow":
		draw_magic_arrow(fx, field.clock - fx.start)
		return
	var age: float = field.clock - fx.start
	var frames := int(skill.get("frames", 8))
	var frame := effect_frame(fx, frames)
	var at: Vector2 = fx.at
	var angle: float = fx.get("angle", 0)
	var anchor := Vector2(0.5, 0.5)
	match fx.id:
		"meditation":
			at = field.position_on_map.round() + Vector2.UP * 9 * field.OBJECT_SCALE
		"wide_slash", "flamethrowing":
			anchor.x = 40.0 / skill.width if fx.id == "wide_slash" else 0.0
		"chain_lightning":
			fx.link.draw(field, age / fx.duration, frame)
			return
		"lightning_bolt":
			frame = lightning_frame(fx)
			at = at.round()
			anchor.y = 200.0 / 232.0
		"magic_cannon":
			var flight_time: float = skill.impactDelay / 1000.0
			if age < flight_time:
				var t := age / flight_time
				var point: Vector2 = fx.from.lerp(at, t) + Vector2.UP * 400 * t * (1 - t)
				var tangent: Vector2 = at - fx.from + Vector2.UP * 400 * (1 - 2 * t)
				draw_sheet(skill.flightSheet, floori(age * 24) % 8, point, tangent.angle())
				return
			frame = clampi(floori(8 * (age - flight_time) / (fx.duration - flight_time)), 0, 7)
	draw_sheet(skill.sheet, frame, at, angle, anchor, frames, fx.get("area_scale", 1.0))


func draw_aim(skill: Dictionary) -> void:
	var point := cursor()
	if skill.castType == "area" and (skill.category == "무기" or skill.get("requiredWeapon") == "melee"):
		var center := melee_center(point, cast_distance(skill))
		var valid: bool = field._clear_line(field.position_on_map, center)
		if skill.id == "dash_attack":
			var plan := MeleeSkill.dash_plan(field, center, equipped_slot("melee"))
			center = plan.point
			valid = plan.valid
		elif skill.id == "leaping_strike":
			valid = LeapingStrike.plan(field, center, equipped_slot("axe")).valid
		var edge := Color("#fff5c3") if valid else Color("#ff6753")
		var radius := melee_radius(skill)
		field.world_view.draw_circle(center, radius, Color("#ffd43e35") if valid else Color("#ff473535"))
		field.world_view.draw_arc(center, radius, 0, TAU, 64, edge, 2)
		for axis in [Vector2.RIGHT, Vector2.DOWN]:
			field.world_view.draw_line(center - axis * 7, center + axis * 7, edge, 2)
		return
	if skill.id in ["heavy_swing", "knockback_swing"]:
		var origin: Vector2 = field.position_on_map + HeavySwing.PIVOT
		HeavySwing.draw_aim(field.world_view, origin, direction(origin, point), skill, melee_area_scale(skill))
		return
	if skill.castType == "meleeArea":
		var shape := melee_shape(point)
		field.world_view.draw_set_transform(shape.origin, shape.get_rotation())
		if skill.id == "flamethrowing":
			var outline := breath_outline(skill)
			field.world_view.draw_colored_polygon(outline, Color("#d943434d"))
			outline.append(outline[0])
			field.world_view.draw_polyline(outline, Color("#ff5a52cc"), 2)
		else:
			var dimensions := Vector2(skill.width, skill.height) * melee_area_scale(skill)
			var rect := Rect2(Vector2(0, -dimensions.y / 2.0), dimensions)
			field.world_view.draw_rect(rect, Color("#d943434d"))
			field.world_view.draw_rect(rect, Color("#ff5a52cc"), false, 2)
		field.world_view.draw_set_transform(Vector2.ZERO)
		return
	var reach := float(skill.get("castDistance", skill.get("range", skill.get("distance", 0))))
	field.world_view.draw_arc(field.position_on_map, reach, 0, TAU, 80, Color("#ffffff75"), 2)
	if is_support(skill):
		return
	if skill.id == HolyAttack.BUSTER and not Holy.can_place(field, point):
		return
	if skill.castType == "area" and point.distance_to(field.position_on_map) <= reach and field._clear_line(field.position_on_map, point):
		field.world_view.draw_circle(point, skill.radius, Color("#4caf5040"))
		field.world_view.draw_arc(point, skill.radius, 0, TAU, 48, Color("#72d572cc"), 2)
	elif skill.castType == "target" and skill.id != "heal":
		var target := target_at(point, reach)
		if not target.is_empty():
			var bounds: Rect2 = field._enemy_bounds(target)
			field.world_view.draw_rect(bounds, Color("#ff7560"), false, 2)


static func magic_power(skill: Dictionary, magic_attack: float, level: int, passive_percent := 0) -> float:
	# Preserve fractional power through projectiles and area effects until _damage().
	return magic_attack * skill.multiplier * (1.0 + level / (40.0 + level) + passive_percent / 100.0)


# Keep the source description identical to the sheet, but fit long tooltips
# inside both the character popup and the field viewport.
static func tooltip_description(skill: Dictionary) -> String:
	var text: String = skill.description
	return text.replace(". ", ".\n") if text.length() > 60 else text


static func resource_cost(skill: Dictionary, level: int) -> int:
	# Keep MP affordable after a level-up. Return still gets cheaper.
	if skill.category == "마법" and skill.id != "return":
		return int(skill.cost)
	return maxi(0, skill.cost + floori(level * float(skill.get("additionalCost", 0))))


static func xp_needed(level: int) -> int:
	return int(LEVEL_XP[level]) if level < LEVEL_XP.size() else level * 100
