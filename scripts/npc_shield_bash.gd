extends RefCounted

const Shield := preload("res://scripts/field_shield.gd")
const Fx := Shield.Fx
const Fan := Shield.Fan
const ALLY_RANGE := 96.0

var started := -INF
var direction := Vector2.RIGHT
var _epoch := 0
var _stats: Dictionary = {}
var _struck := false


func active() -> bool:
	return started != -INF


func cancel() -> void:
	started = -INF
	_stats = {}


# Do not scatter enemies out of a committed area attack. Ignore a cursor
# preview: the player has not paid for or committed to the attack yet.
static func _reserved(field, enemy: Dictionary, end: Vector2) -> bool:
	var skills = field.skills
	var at: Vector2 = enemy.at
	for spell in skills.scheduled:
		if spell.has("point"):
			var radius: float = Game.data.active[spell.id].radius
			if spell.point.distance_to(at) <= radius and spell.point.distance_to(end) > radius:
				return true
	for area in [skills.melee, skills.leap]:
		if area and area.center.distance_to(at) <= area.radius and area.center.distance_to(end) > area.radius:
			return true
	var swing = skills.heavy_swing
	if swing and not swing.struck:
		if swing.definition.has("radius"):
			return swing.center_point.distance_to(at) <= swing.reach and swing.center_point.distance_to(end) > swing.reach
		return swing.contact_point(field.position_on_map + Fan.PIVOT, field._enemy_bounds(enemy)).is_finite()
	if skills.thrust and not skills.thrust.struck:
		var stab = skills.thrust
		var local: Vector2 = stab.shape.affine_inverse() * (at + stab.PIVOT)
		return local.x >= 0 and local.x <= stab.dimensions.x and absf(local.y) <= stab.dimensions.y * 0.5
	if skills.charge:
		var charge = skills.charge
		var delta: Vector2 = at - charge.start
		var along := delta.dot(charge.ray)
		return along >= charge.traveled and along <= charge.distance and absf(delta.cross(charge.ray)) <= charge.width * 0.5
	return false


# Two allies choosing actions on the same tick must not spend both bashes
# on the same group. Only a committed, unfinished strike reserves a target.
static func _claimed(field, actor: Dictionary, box: Rect2, reach: float, half: float) -> bool:
	var player = field.skills.shield
	if player.bashing() and field.clock - player.bash_started < Fx.BASH_CONTACT \
			and Fan.fan_contact(field.position_on_map, box, player.direction, reach, half).is_finite():
		return true
	for peer in field.party.actors:
		if is_same(peer, actor) or peer.hp <= 0 or not peer.has("shield_ai"):
			continue
		var bash = peer.shield_ai.bash
		if bash.active() and not bash._struck and Fan.fan_contact(peer.at, box, bash.direction, reach, half).is_finite():
			return true
	return false


# A negative score vetoes any fan touching the enemy. Protect the party even
# if the primary target was safe but another creature would be pushed into it.
static func _priority(field, actor: Dictionary, enemy: Dictionary, away: Vector2) -> int:
	var end: Vector2 = enemy.at + away * Game.data.active.shield_bash.knockbackDistance
	if _reserved(field, enemy, end):
		return -1
	var threat := 1
	var melee: bool = not enemy.has("humanoid") or not enemy.humanoid.ranged
	for key: String in field.threat.units:
		if key == actor.id or not field.threat.alive(key):
			continue
		var hero: bool = key == field.Threat.PLAYER
		var ally: Dictionary = Game.player if hero else field.threat.units[key]
		var at: Vector2 = field.position_on_map if hero else ally.at
		var before: float = enemy.at.distance_squared_to(at)
		var after: float = end.distance_squared_to(at)
		# Check the whole segment, including a push that would pass through a friend.
		var closest := Geometry2D.get_closest_point_to_segment(at, enemy.at, end).distance_squared_to(at)
		if closest <= ALLY_RANGE * ALLY_RANGE and closest + 0.01 < before:
			return -1
		if not melee or before > ALLY_RANGE * ALLY_RANGE or after <= before:
			continue
		var maximum: float = Game.stats().hp if hero else ally.get("max_hp", ally.get("combat", {}).get("max", 1))
		if ally.hp <= maximum * 0.30:
			threat = 5
		elif threat < 4:
			var ranged: bool = ally.get("ranged", false)
			if hero:
				var main: Dictionary = Game.item_at_slot("left")
				ranged = Game.data.items.get(main.get("type", ""), {}).get("kind") in ["bow", "staff"]
			if ranged:
				threat = 4
	return threat


func choose(field, actor: Dictionary) -> Vector2:
	var candidates := []
	var origin: Vector2 = actor.at
	var skill: Dictionary = Game.data.active.shield_bash
	var half := Fan.aperture(skill)
	var pressure := 0
	for entry in field.party.orders.threats:
		var enemy: Dictionary = entry.enemy
		if not Shield.Push.can_push(field, enemy) or enemy.has("knockback") or enemy.has("companion") \
				or not field.party.orders.can_hit(enemy, field.clock) or field._airborne(enemy):
			continue
		var bounds: Rect2 = field._enemy_bounds(enemy)
		var ray := origin.direction_to(enemy.at)
		if ray.is_zero_approx():
			ray = Vector2(-actor.facing, 0)
		if not Fan.fan_contact(origin, bounds, ray, skill.radius, half).is_finite() or not field._clear_line(origin, enemy.at):
			continue
		var priority := _priority(field, actor, enemy, ray)
		if enemy.get("status", {}).get("type") == "기절" or _claimed(field, actor, bounds, skill.radius, half):
			priority = -1
		if priority > 0 and field.Threat.current(enemy) == actor.id:
			pressure += 1
		candidates.append({"ray":ray, "box":bounds, "priority":priority})
	var self_defense: bool = pressure >= 3 or actor.hp <= actor.max_hp * 0.35
	var best := Vector2.ZERO
	var score := 0
	# Try the target in the middle and close to either edge. This also
	# catches a pair that can fit together only when aiming between them.
	for target in candidates:
		if target.priority < 0:
			continue
		for offset in [0.0, -half, half]:
			var ray: Vector2 = target.ray.rotated(offset)
			var priority := 0
			var count := 0
			for other in candidates:
				if Fan.fan_contact(origin, other.box, ray, skill.radius, half).is_finite():
					if other.priority < 0:
						count = 0
						break
					priority = maxi(priority, other.priority)
					count += 1
			if count == 0 or (priority == 1 and count < 2 and not self_defense):
				continue
			var value := priority * 100 + count
			if value > score:
				best = ray
				score = value
	return best


func start(field, actor: Dictionary, ray: Vector2) -> void:
	started = field.clock
	direction = ray
	_epoch = field.party.orders.epoch
	_stats = actor.combat
	_struck = false
	actor.melee.aim = ray
	if absf(ray.x) > 0.001:
		actor.facing = -1 if ray.x > 0 else 1
	actor.melee.facing = -actor.facing


func advance(field, actor: Dictionary) -> void:
	if not active():
		return
	var age: float = field.clock - started
	if not _struck and age + 0.000001 >= Fx.BASH_CONTACT:
		_struck = true
		_strike(field, actor, maxf(0.0, age - Fx.BASH_CONTACT))
	if age + 0.000001 >= Fx.BASH_DURATION:
		cancel()


func _strike(field, actor: Dictionary, delay: float) -> void:
	var skill: Dictionary = Game.data.active.shield_bash
	var power := maxf(1, Game.attack_power(_stats, "left") * skill.multiplier)
	var half := Fan.aperture(skill)
	var origin: Vector2 = actor.at
	for entry in field.party.orders.threats:
		var enemy: Dictionary = entry.enemy
		if enemy.has("companion") or not field.party.orders.can_hit(enemy, field.clock, _epoch) or field._airborne(enemy):
			continue
		var contact := Fan.fan_contact(origin, field._enemy_bounds(enemy), direction, skill.radius, half)
		if not contact.is_finite() or not field._clear_line(origin, enemy.at):
			continue
		var impact: Dictionary = field._direct_hit(enemy, power, false, 1.0, true, "normal", _stats, _epoch, actor)
		var away := origin.direction_to(enemy.at)
		if Shield.Push.can_push(field, enemy) and _priority(field, actor, enemy, direction if away.is_zero_approx() else away) >= 0:
			Shield.apply_bash(field, enemy, impact, delay, origin, direction, actor.id)


func step_offset(now: float) -> Vector2:
	return Fx.step_offset(1, now - started, direction)


func draw(field, actor: Dictionary) -> void:
	var elapsed: float = field.clock - started
	actor.melee.draw(field.world_view, actor, elapsed)
	Fx.draw_bash(field.world_view, actor.at, direction, -actor.facing, elapsed, field.action_fx)
