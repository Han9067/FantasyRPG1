extends RefCounted

# Created only for trained adventurers. Paid cooldowns survive gear swaps,
# while the live shield, warnings, and poses belong to this expedition only.
const Shield := preload("res://scripts/field_shield.gd")
const Forecast := preload("res://scripts/npc_shield_forecast.gd")
const Bash := preload("res://scripts/npc_shield_bash.gd")
const Orders := preload("res://scripts/party_orders.gd")
const BLOCK := Shield.BLOCK
const STANCE := Shield.STANCE
const BASH := Shield.BASH
const REVIEW := 0.20
var bash := Bash.new()
var forecast := Forecast.new()
var casts := {BLOCK:0, STANCE:0, BASH:0}
var ready := {}
var equipped := false
var defense := ""
var started := -INF
var expires := -INF
var review_at := -INF
var reserve := 0
var _blocked := 0
var _hit_at := -INF
var _hit_stance := false
var _last_hits: Array[float] = []
var _bash_review := -INF


static func level(actor: Dictionary, id: String) -> int:
	for skill in actor.get("skills", []):
		if skill.get("id") == id:
			return int(skill.get("level", 0))
	return 0


static func setup(actor: Dictionary) -> void:
	var guard: bool = actor.combatBehavior == "melee_defense"
	if not actor.has("shield_ai"):
		if not guard or (level(actor, BLOCK) <= 0 and level(actor, STANCE) <= 0 and level(actor, BASH) <= 0):
			return
		actor.shield_ai = new()
	var ai = actor.shield_ai
	ai.reset()
	ai.equipped = guard
	if guard:
		ai._blocked = Shield.block_percent(Game.data.items[actor.equipment.right].defense)


func reset() -> void:
	bash.cancel()
	defense = ""
	reserve = 0
	review_at = -INF
	_hit_at = -INF
	_last_hits.clear()


func _available(actor: Dictionary, id: String, now: float) -> bool:
	return now >= ready.get(id, -INF) and level(actor, id) > 0


func _cast(actor: Dictionary, id: String, now: float) -> void:
	var skill: Dictionary = Game.data.active[id]
	actor.sp -= skill.cost
	actor.spRecovering = actor.sp <= 0
	actor.last_combat = now
	actor.last_attack = now
	ready[id] = now + skill.cooldown
	casts[id] += 1
	if id != BASH:
		defense = id
		started = now
		expires = now + skill.effectDuration / 1000.0


func _expire(now: float) -> void:
	if now + 0.000001 >= expires:
		defense = ""


# Called only from the physical direct-hit path. Poison and bleeding ticks
# go straight to _hurt_companion. They cannot trigger or consume a guard.
func reduce_hit(now: float, damage: int) -> int:
	if not equipped or damage <= 0:
		return damage
	_expire(now)
	_last_hits.append(now)
	if _last_hits.size() > 3:
		_last_hits.pop_front()
	if defense.is_empty():
		return damage
	_hit_at = now
	_hit_stance = defense == STANCE
	if not _hit_stance:
		defense = ""
		review_at = now
	return Shield.mitigated(damage, _stance_percent() if _hit_stance else _blocked)


static func _stance_percent() -> int:
	return roundi(Game.data.active[STANCE].damageReduction * 100.0)


func _defend(actor: Dictionary, now: float) -> void:
	var f := forecast
	if f.first <= 0 or not defense.is_empty():
		return
	var lethal: bool = f.first >= actor.hp
	var focused: bool = f.attackers >= 3 or (f.attackers >= 2 and actor.hp * 2 <= actor.max_hp)
	var sustained := _last_hits.size() == 3 and now - _last_hits[0] <= 2.0
	var burst: bool = f.special or lethal or f.first >= actor.max_hp * 0.15 or actor.hp <= actor.max_hp * 0.35
	var repeated := focused or sustained or f.count >= 4
	var can_block := _available(actor, BLOCK, now)
	var can_hold := _available(actor, STANCE, now)
	var block_cost: int = Game.data.active[BLOCK].cost
	var hold_cost: int = Game.data.active[STANCE].cost
	# Only the FIRST hit consumes the block. Avoid trading a lethal first
	# hit for a larger expected reduction across later, weaker attacks.
	var prefer_hold := not lethal and repeated and (not can_block or f.total * _stance_percent() >= f.first * _blocked * 1.1)
	if prefer_hold and can_hold:
		reserve = hold_cost
	elif can_block and (burst or repeated):
		reserve = block_cost
	elif can_hold and (lethal or burst and actor.hp * 2 <= actor.max_hp):
		reserve = hold_cost
	if reserve == 0 or f.next > Forecast.LEAD:
		return
	if prefer_hold and can_hold and actor.sp >= hold_cost:
		_cast(actor, STANCE, now)
	elif can_block and actor.sp >= block_cost:
		_cast(actor, BLOCK, now)
	elif can_hold and actor.sp >= hold_cost:
		_cast(actor, STANCE, now)
	if not defense.is_empty():
		reserve = 0


func _try_bash(field, actor: Dictionary, now: float) -> void:
	if actor.melee.active or now < _bash_review or now < actor.next_attack or now - actor.get("taunt_started", -INF) < 0.47:
		return
	if not _available(actor, BASH, now) or actor.spRecovering:
		return
	_bash_review = now + REVIEW
	var keep := reserve
	if actor.hp > forecast.first:
		if defense.is_empty() and _available(actor, BLOCK, now):
			keep = maxi(keep, Game.data.active[BLOCK].cost)
		var taunt: int = field.threat.taunt_level(actor)
		if taunt > 0 and now >= actor.get("taunt_ready", 0.0):
			keep += field.skills.resource_cost(Game.data.active.taunt, taunt)
	if actor.sp < keep + Game.data.active[BASH].cost:
		return
	var ray := bash.choose(field, actor)
	if not ray.is_zero_approx():
		_cast(actor, BASH, now)
		bash.start(field, actor, ray)


# The defence buffs never interrupt navigation, a swing or a potion.
# Only an actual shield bash takes over the body for the duration of the pose.
func advance(field, actor: Dictionary, delta: float) -> bool:
	var now: float = field.clock
	_expire(now)
	if not equipped or delta <= 0 or actor.hp <= 0:
		return false
	if actor.order != Orders.State.ENGAGE or now < actor.get("stun_until", 0.0):
		bash.cancel()
		reserve = 0
		return false
	if bash.active():
		bash.advance(field, actor)
		return true
	if now >= review_at:
		review_at = now + REVIEW
		reserve = 0
		if not actor.spRecovering and defense.is_empty():
			forecast.read(field, actor)
			_defend(actor, now)
	if not field.company and actor.has("focus"):
		_try_bash(field, actor, now)
	return bash.active()


func draw(field, actor: Dictionary) -> void:
	var now: float = field.clock
	var age := now - _hit_at
	var at: Vector2 = actor.at
	if bash.active():
		at += bash.step_offset(now)
	if not defense.is_empty():
		Shield.Fx.draw_crest(field.world_view, at, defense == STANCE, now - started, expires - now, age)
	if age < 0.19:
		Shield.Fx.draw_guard_hit(field.world_view, at + Vector2(-actor.facing * 19, -36), _hit_stance, age)


# Don't lure a pack onto a guard who can barely afford the taunt.
# The short hold affects only the next basic swing. A single rescue
# never waits for a defensive cooldown or the taunt's own animation.
func can_cover(actor: Dictionary, now: float, cost: int, targets: int) -> bool:
	if targets < 3 or not defense.is_empty() or not _available(actor, STANCE, now):
		return true
	if actor.sp >= cost + Game.data.active[STANCE].cost:
		return true
	actor.cover_until = now + REVIEW
	return false
