extends RefCounted

const Weapon := preload("res://scripts/field_weapon.gd")
const Preview := preload("res://scripts/adventurer_preview.gd")
const Positions := preload("res://scripts/party_positions.gd")
const Orders := preload("res://scripts/party_orders.gd")
const DRAW_TIME := 0.32
const MAX_RETREAT := 224.0
const REST := 1.5
const REVIEW := 0.2
const STEP := 80.0
const ANGLES := [0.0, -PI/4, PI/4, -PI/2, PI/2]

var bow: bool
var danger: float
var safe: float
var preferred: float
var aiming := false
var charge := 0.0
var aim := Vector2.RIGHT
var retreating := false
var reserved := Vector2.INF
var _review_at := 0.0
var _retreat_after := 0.0
var _remaining := 0.0
var _sprite: Dictionary
var _art: Texture2D


func _init(actor: Dictionary) -> void:
	bow = actor.combat.attacks[0].kind == "bow"
	danger = 144.0 if bow else 176.0
	safe = 224.0 if bow else 256.0
	preferred = 320.0 if bow else 352.0
	_sprite = actor.look.weapon
	_art = Game.texture(Preview.ROOT + _sprite.path + ".png")


func cancel() -> void:
	aiming = false
	charge = 0.0
	retreating = false
	reserved = Vector2.INF


func _finish_retreat(now: float) -> void:
	cancel()
	_retreat_after = now + REST


# Check the entire escape segment, not just its endpoint. Reserve only the next
# short leg so two shooters can leave a choke point in different directions.
func _cost(field: Control, actor: Dictionary, foe: Dictionary, point: Vector2) -> float:
	if point.distance_squared_to(field.position_on_map) > Orders.RANGED * Orders.RANGED or point.distance_to(field.position_on_map) < 44:
		return INF
	if field._clamp_position(point) != point or not field._passable(point) or not Positions.clear_path(field, actor.at, point):
		return INF
	var cost := 0.0
	for group: Array in [field.party.actors, field.field_companions]:
		for ally: Dictionary in group:
			if is_same(ally, actor) or ally.hp <= 0:
				continue
			var goal: Vector2 = ally.at
			if ally.has("station"):
				goal = Positions.destination(ally)
			elif ally.has("shooter") and ally.shooter.retreating:
				goal = ally.shooter.reserved
			if point.distance_to(goal) < 48 or point.distance_to(ally.at) < 40:
				return INF
	for other: Dictionary in field.enemies:
		if other.hp <= 0 or is_same(other, foe):
			continue
		var after := point.distance_to(other.at)
		if after < 200 and after < actor.at.distance_to(other.at):
			if after < 96 or (other.get("behavior") != field.Behavior.CHASE and not is_same(other, actor.focus)):
				return INF
			cost += 200 - after
	if not field._clear_line(point, actor.focus.at):
		cost += 96
	return cost


func _plan(field: Control, actor: Dictionary, foe: Dictionary) -> void:
	var away: Vector2 = foe.at.direction_to(actor.at)
	if away.is_zero_approx():
		away = Vector2.LEFT
	var best := INF
	reserved = Vector2.INF
	_review_at = field.clock + REVIEW
	var toward: Vector2 = actor.at.direction_to(field.position_on_map)
	var options: Array[Vector2] = []
	for angle: float in ANGLES:
		options.append(away.rotated(angle))
	for ally: Dictionary in field.party.actors:
		if ally.hp > 0 and ally.second.get("family") == "one_shield":
			options.append(actor.at.direction_to(ally.at))
	options.append(toward)
	for i in options.size():
		var dir := options[i]
		if dir.is_zero_approx() or dir.dot(away) < -0.01:
			continue
		var point: Vector2 = actor.at + dir * minf(STEP, _remaining)
		var cost := _cost(field, actor, foe, point) + ceilf(i / 2.0) * 24.0
		if cost < best:
			best = cost
			reserved = point
			if best == 0:
				break


func _backstep(field: Control, actor: Dictionary, delta: float) -> bool:
	if field.clock < _retreat_after:
		return false
	var foe: Dictionary = actor.focus
	var gap: float = actor.at.distance_to(foe.at)
	# A second engaged enemy may have closed in on the shooter's flank.
	for entry: Dictionary in field.party.orders.threats:
		var nearby: Dictionary = entry.enemy
		var distance: float = actor.at.distance_to(nearby.at)
		if distance < gap and distance < safe and nearby.hp > 0 and field._clear_line(actor.at, nearby.at):
			foe = nearby
			gap = distance
	if not retreating:
		if gap > danger or not field._clear_line(actor.at, foe.at):
			return false
		_remaining = MAX_RETREAT
		_review_at = 0.0
		retreating = true
	if gap >= safe or _remaining < 0.5:
		_finish_retreat(field.clock)
		return false
	if field.clock >= _review_at or actor.at.distance_to(reserved) < 1.0:
		_plan(field, actor, foe)
	if not reserved.is_finite():
		_finish_retreat(field.clock)
		return false
	var before: Vector2 = actor.at
	var step := minf(_remaining, actor.combat.walkSpeed * delta)
	actor.at = field._move(before, (reserved - before).limit_length(step))
	_remaining -= before.distance_to(actor.at)
	if delta > 0 and before.is_equal_approx(actor.at):
		_finish_retreat(field.clock)
		return false
	return true


func _magic_level(actor: Dictionary) -> int:
	for skill in actor.skills:
		if skill is Dictionary and skill.get("id") == "magic_arrow":
			return maxi(0, int(skill.get("level", 0)))
	return 0


func _room_to_hold(field: Control, actor: Dictionary, point: Vector2) -> bool:
	if point.distance_squared_to(field.position_on_map) < 44 * 44:
		return false
	for ally: Dictionary in field.party.actors:
		if not is_same(actor, ally) and ally.hp > 0 and point.distance_squared_to(ally.at) < 38 * 38:
			return false
	return true


func advance(field: Control, actor: Dictionary, delta: float) -> void:
	var enemy: Dictionary = actor.focus
	var now: float = field.clock
	if not field.party.orders.can_hit(enemy, now):
		cancel()
		return
	var fixed: bool = actor.get("raid_hold", false) or field.party.orders.stationary()
	if not fixed and _backstep(field, actor, delta):
		charge = 0.0
		aiming = false
		return
	var from: Vector2 = actor.at + Vector2.UP * 20
	var target: Vector2 = field._enemy_bounds(enemy).get_center()
	var gap: float = actor.at.distance_to(enemy.at)
	if gap > (600.0 if fixed else preferred) or not field._clear_line(actor.at, enemy.at) or not field._clear_line(from, target):
		cancel()
		if not fixed:
			var step: float = actor.combat.walkSpeed * delta
			if gap > preferred:
				step = minf(step, gap - preferred)
			field._pursue_point(actor, enemy.at, step)
		return
	if not fixed:
		var before: Vector2 = actor.at
		field.party.formation.yield_space(field, actor)
		if not before.is_equal_approx(actor.at):
			# A single spacing correction can be 6 px plus a 3 px side step.
			# Recheck both lines from the new position before preserving the draw.
			from = actor.at + Vector2.UP * 20
			if before.distance_squared_to(actor.at) > 7 * 7:
				cancel()
				return
			if actor.at.distance_to(enemy.at) > preferred or not field._clear_line(actor.at, enemy.at) or not field._clear_line(from, target):
				# At a corner, stepping out to shoot and immediately yielding back
				# behind cover would loop forever. Keep the verified firing point
				# only when there is still enough space for both bodies.
				if not _room_to_hold(field, actor, before):
					cancel()
					return
				actor.at = before
				from = before + Vector2.UP * 20
	_fire(field, actor, delta, from, target)


# Normal parties and raid formations share wind-up, payment and projectile rules.
func _fire(field: Control, actor: Dictionary, delta: float, from: Vector2, target: Vector2) -> void:
	var now: float = field.clock
	aiming = true
	aim = from.direction_to(target)
	if absf(aim.x) > 0.01:
		actor.facing = -1 if aim.x > 0 else 1
	var attack: Dictionary = actor.combat.attacks[0]
	var skill: Dictionary = Game.data.active.magic_arrow
	var level := 0 if bow else _magic_level(actor)
	var cost: int = attack.spCost if bow else field.skills.resource_cost(skill, level)
	if level > 0 and delta > 0 and now + DRAW_TIME + 0.000001 >= actor.next_attack:
		Game.Potions.try_drink(field, actor, "mp", cost)
	var ready: bool = level > 0 and actor.mp >= cost
	if bow:
		ready = actor.equipment.get("right") == "arrow" and not actor.spRecovering and actor.sp >= cost
	if not ready:
		charge = 0.0
		return
	# The draw is part of the interval. A cancelled draw never spends resources.
	if delta <= 0 or now + DRAW_TIME + 0.000001 < actor.next_attack:
		return
	charge = minf(DRAW_TIME, charge + delta)
	if charge < DRAW_TIME or now + 0.000001 < actor.next_attack:
		return
	charge = 0.0
	if bow:
		var origin := from + aim * Weapon.BOW_ORBIT_RADIUS
		if not field._clear_line(from, origin) or field.party.begin_attack(actor, now).is_empty():
			return
		field.shots.append({"at":origin, "origin":origin, "launch":from, "direction":aim, "left":600.0,
			"companion":true, "owner":actor, "npc_attack":attack,
			"launch_stats":actor.combat, "epoch":field.party.orders.epoch})
	else:
		actor.mp -= cost
		actor.last_combat = now
		actor.last_attack = now
		actor.next_attack = now + maxf(attack.interval, skill.cooldown)
		var school: String = field.skills.MAGIC_PRACTICE.get(skill.school, "")
		var passive := Game.passive_percent(school, actor.combat.passives)
		var power: float = field.skills.magic_power(skill, actor.combat.magicAttack, level, passive)
		field.skills.emit(skill, target, power, field.party.orders.epoch, actor)


func draw(view: Node2D, actor: Dictionary, now: float) -> void:
	var pull := charge / DRAW_TIME
	var recoil := clampf(1.0 - (now - actor.last_attack) / 0.15, 0, 1)
	var body := Transform2D(0, Vector2(actor.facing, 1) * Weapon.SCALE, 0, actor.at.round())
	view.draw_set_transform_matrix(body.translated_local(-Preview.FEET))
	Preview.draw_body(view, actor.look, int(actor.motion), actor.walking, Color.WHITE, Vector2(roundf(1.5 * pull - recoil), 0))
	view.draw_set_transform(Vector2.ZERO)
	if not _art:
		return
	var center: Vector2 = actor.at.round() + Vector2.UP * 20
	var pose: Transform2D
	if bow:
		pose = Weapon.pose(center + aim * (pull - recoil) * 3, aim, -actor.facing, -1, false, true)
	else:
		var side: int = -actor.facing
		var angle := (0.18 + 0.68 * pull + recoil * 0.35) * side + atan2(aim.y * side, absf(aim.x))
		pose = Transform2D(angle, Vector2(side, 1) * Weapon.SCALE, 0, center + Vector2(side * 18, -7 * pull))
	view.draw_set_transform_matrix(pose)
	var rect := Weapon.held_rect(_art, _sprite)
	rect.position += Preview.weapon_art_offset(_sprite)
	view.draw_texture_rect(_art, rect, false)
	var palm := Preview.field_palm(_art, _sprite)
	Preview.draw_hand(view, actor.look.skin, _sprite, palm)
	var draw_back := Vector2.RIGHT * roundf(pull * 3) if bow else Vector2.ZERO
	Preview.draw_hand(view, actor.look.skin, _sprite, palm + Preview.support_offset(_sprite) + draw_back)
	view.draw_set_transform(Vector2.ZERO)
