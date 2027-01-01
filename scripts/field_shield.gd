extends RefCounted

# Field-only state. Learned skills, shortcuts and cooldowns use the regular save path.
const Fx := preload("res://scripts/field_shield_fx.gd")
const Fan := preload("res://scripts/field_heavy_swing.gd")
const Push := preload("res://scripts/field_knockback_swing.gd")
const BLOCK := "shield_block"
const STANCE := "defensive_stance"
const BASH := "shield_bash"

var defense := ""
var started := 0.0
var expires := 0.0
var _reduction := 0
var _equipped: Dictionary = {}
var _hit_at := -INF
var _hit_point := Vector2.ZERO
var _hit_stance := false

var bash_started := -INF
var direction := Vector2.RIGHT
var _power := 0.0
var _epoch := 0
var _struck := false


static func equipped() -> bool:
	var entry := Game.item_at_slot("right")
	return Game.data.items.get(entry.get("type", ""), {}).get("shield", false)


static func block_percent(base_defense: int) -> int:
	var skill: Dictionary = Game.data.active[BLOCK]
	return roundi(100 * minf(skill.maxReduction, skill.baseReduction + base_defense * skill.reductionPerDefense))


func bashing() -> bool:
	return bash_started != -INF


func locked(id: String) -> bool:
	return not defense.is_empty() and id != defense and id in [BLOCK, STANCE]


func interrupt_bash() -> void:
	bash_started = -INF


func reset() -> void:
	interrupt_bash()
	defense = ""
	_equipped = {}
	_hit_at = -INF


func validate(field) -> void:
	if defense.is_empty() and not bashing():
		return
	# Equipment actions remove the slot from the old inventory entry. Even a
	# replacement of the same type must not inherit its predecessor's guard.
	if field.closed or field.raid_spectating or Game.player.hp <= 0 \
			or _equipped.get("slot") != "right" or not is_same(_equipped, Game.item_at_slot("right")):
		reset()
	elif field.clock + 0.000001 >= expires:
		defense = ""


func defend(field, skill: Dictionary) -> void:
	_equipped = Game.item_at_slot("right")
	defense = skill.id
	started = field.clock
	expires = started + skill.effectDuration / 1000.0
	if defense == BLOCK:
		_reduction = block_percent(Game.data.items[_equipped.type].defense)
	else:
		_reduction = roundi(skill.damageReduction * 100)


# Called only for direct physical hits after the dodge check and armor roll.
func reduce_hit(field, taken: int) -> int:
	validate(field)
	if defense.is_empty() or taken <= 0:
		return taken
	_hit_at = field.clock
	_hit_stance = defense == STANCE
	var side: float = field.facing
	if not field._source.is_empty() and field._source.has("at"):
		side = signf(field._source.at.x - field.position_on_map.x)
	_hit_point = field.position_on_map + Vector2(19 * side, -36)
	if defense == BLOCK:
		defense = ""
	return mitigated(taken, _reduction)


static func mitigated(taken: int, reduction: int) -> int:
	# Integer percentages avoid rounding a result such as 50 * 0.34 down to 16.
	return maxi(1, floori(taken * (100 - reduction) / 100.0))


func bash(field, ray: Vector2, power: float) -> void:
	_equipped = Game.item_at_slot("right")
	bash_started = field.clock
	direction = ray
	_power = power
	_epoch = field.party.orders.epoch
	_struck = false
	field.attack_held = false
	field.attack_duration = 0.0
	field.pending_offhand = {}
	field.attack_direction = ray
	if absf(ray.x) > 0.001:
		field.facing = 1 if ray.x > 0 else -1


func advance(field) -> void:
	validate(field)
	if not bashing():
		return
	var elapsed: float = field.clock - bash_started
	if not _struck and elapsed + 0.000001 >= Fx.BASH_CONTACT:
		_struck = true
		_strike(field, maxf(0, elapsed - Fx.BASH_CONTACT))
	if elapsed + 0.000001 >= Fx.BASH_DURATION:
		interrupt_bash()


func _strike(field, delay: float) -> void:
	var skill: Dictionary = Game.data.active[BASH]
	var half := Fan.aperture(skill)
	var origin: Vector2 = field.position_on_map
	for enemy: Dictionary in field.enemies:
		if enemy.hp <= 0 or enemy.has("companion") or field._airborne(enemy):
			continue
		var contact := Fan.fan_contact(origin, field._enemy_bounds(enemy), direction, skill.radius, half)
		if not contact.is_finite() or not field._clear_line(origin, enemy.at):
			continue
		var impact: Dictionary = field._direct_hit(enemy, _power, false, 1.0, false, "normal", {}, _epoch)
		apply_bash(field, enemy, impact, delay, origin, direction, "player")


# Players and companions share control immunity, wall sweep, and one stun roll
# per living target. Always knock away from the actual bearer, not the player.
static func apply_bash(field, enemy: Dictionary, impact: Dictionary, delay: float,
		origin: Vector2, ray: Vector2, source_id: String) -> void:
	if impact.is_empty() or enemy.hp <= 0 or not Push.can_push(field, enemy):
		return
	var skill: Dictionary = Game.data.active[BASH]
	var out := origin.direction_to(enemy.at)
	Push.push(field, enemy, skill.knockbackDistance, delay, ray if out.is_zero_approx() else out)
	if randf() < skill.statusChance:
		field.skills.apply_status(enemy, skill.statusEffect, impact.base, skill.statusSeconds, source_id)
		if field.skills.has_status(enemy, skill.statusEffect):
			enemy.status[skill.statusEffect].shield_bash = true


func draw(field, step: Vector2) -> void:
	var age: float = field.clock - _hit_at
	if not defense.is_empty():
		Fx.draw_crest(field.world_view, field.position_on_map + step, defense == STANCE,
			field.clock - started, expires - field.clock, age)
	if age < 0.19:
		Fx.draw_guard_hit(field.world_view, _hit_point, _hit_stance, age)
	if bashing():
		Fx.draw_bash(field.world_view, field.position_on_map, direction, field.facing, field.clock - bash_started, field.action_fx)
