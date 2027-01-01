extends RefCounted

# Only the field owns actor references. A monster retains keys, never the
# companion dictionary that can point back to it through focus/strike.
const Orders := preload("res://scripts/party_orders.gd")
const PLAYER := "player"
const REVIEW := 0.25
const HOLD := 1.5
const MARGIN := 20.0
const CONFIRM := 0.5
const AUTO_GRACE := 2.0
const BOSS_MEMORY := 6.0
const BOSS_HOLD := 2.5
const BOSS_CONFIRM := 0.75
const BOSS_GRACE := 5.0
const PET_WEIGHT := 0.7
const GUARD_RANGE := 160.0

var units := {PLAYER:{}}
var next_guard := 0.0


class Pursuit:
	var key := "player"
	var since := 0.0
	var review := 0.0
	var challenger := ""
	var leading_since := 0.0
	var hits: Array[Dictionary] = []


func enter(field: Control) -> void:
	units = {PLAYER:{}}
	for group: Array in [field.party.actors, field.field_companions]:
		for actor: Dictionary in group:
			register(actor)
	next_guard = 0.0


func register(actor: Dictionary) -> void:
	units[Orders._key(actor)] = actor


static func ordinary(field: Control, enemy: Dictionary) -> bool:
	return not field.testing and not enemy.get("boss", false) and not field.TEST_BOSSES.has(enemy.kind) and not enemy.has("egg")


static func boss(field: Control, enemy: Dictionary) -> bool:
	if field.raid_test:
		return enemy.kind == "death_knight"
	return enemy.kind != "death_knight" and field.TEST_BOSSES.has(enemy.kind)


static func can_provoke(field: Control, enemy: Dictionary) -> bool:
	# Manual and automatic casts spend resources only if at least one target accepts.
	return not boss(field, enemy) or field.clock >= enemy.get("guard_after", -INF)


static func clear(enemy: Dictionary) -> void:
	for key in ["pursuit", "taunt_until", "guard_after", "swing_key", "cast_key", "cast_at"]:
		enemy.erase(key)


func alive(key: String) -> bool:
	return Game.player.hp > 0 if key == PLAYER else units.has(key) and units[key].hp > 0


static func _track(enemy: Dictionary, now: float) -> Pursuit:
	if not enemy.has("pursuit"):
		var state := Pursuit.new()
		state.since = now
		enemy.pursuit = state
	return enemy.pursuit


static func current(enemy: Dictionary) -> String:
	return enemy.pursuit.key if enemy.has("pursuit") else PLAYER


func record(field: Control, enemy: Dictionary, source: Dictionary, amount: int) -> void:
	if units.size() == 1 or enemy.hp <= 0:
		return
	var is_boss := boss(field, enemy)
	if not is_boss and not ordinary(field, enemy):
		return
	var key := Orders._key(source)
	if not alive(key):
		return
	var state := _track(enemy, field.clock)
	# Long-distance hits may precede detection and regular evaluations.
	var memory := BOSS_MEMORY if is_boss else 4.0
	while not state.hits.is_empty() and field.clock - state.hits.front().time >= memory:
		state.hits.pop_front()
	state.hits.append({"key":key, "time":field.clock, "amount":amount})
	if field.raid_test and enemy.behavior != field.Behavior.CHASE:
		field.company.tactics.acquire(field, enemy)


static func _switch(enemy: Dictionary, state: Pursuit, key: String, now: float) -> void:
	if key != state.key:
		enemy.route.clear()
		enemy.repath_at = 0.0
	state.key = key
	state.since = now
	state.challenger = ""


func lock(field: Control, enemy: Dictionary, key: String, duration: float) -> void:
	var now: float = field.clock
	var is_boss := boss(field, enemy)
	if not can_provoke(field, enemy):
		return
	if key != PLAYER and (not alive(key) or taunt_level(units[key]) <= 0 or not (is_boss or ordinary(field, enemy))):
		return
	if field.raid_test and is_boss:
		var previous := current(enemy)
		var rescued: bool = enemy.behavior == field.Behavior.CHASE and key != previous and alive(previous) \
				and field.company.tactics.rescue_minimum(field, enemy, previous) > 0
		field.raid_score.taunt(key, rescued)
	enemy.taunt_until = now + duration
	if is_boss or ordinary(field, enemy):
		var state := _track(enemy, now)
		_switch(enemy, state, key, now)
		enemy.guard_after = enemy.taunt_until + (BOSS_GRACE if is_boss else AUTO_GRACE)
		state.review = enemy.taunt_until
	field._engage(enemy)


func review(field: Control, enemy: Dictionary) -> void:
	var now: float = field.clock
	# Most frames lie between reviews. Death and taunt deadlines still
	# require an immediate evaluation, even in the same frame.
	if enemy.has("pursuit") and not enemy.has("taunt_until") \
			and now + 0.000001 < enemy.pursuit.review and alive(enemy.pursuit.key):
		return
	var is_boss := boss(field, enemy)
	if not is_boss and (not ordinary(field, enemy) or (units.size() == 1 and current(enemy) == PLAYER)):
		if now >= enemy.get("taunt_until", INF):
			enemy.erase("taunt_until")
		return
	if enemy.behavior != field.Behavior.CHASE:
		return
	var state := _track(enemy, now)
	var valid := alive(state.key)
	var locked := enemy.has("taunt_until")
	if locked:
		if valid and now < enemy.taunt_until:
			return
		enemy.erase("taunt_until")
		if not is_boss:
			enemy.guard_after = now + AUTO_GRACE
		elif not valid:
			enemy.guard_after = now + BOSS_GRACE
		if not valid:
			enemy.notice_until = -1.0
	state.review = now + REVIEW
	# Distance alone (0..20) cannot beat retention (15) by the 20-point margin.
	if not field.raid_test and valid and state.hits.is_empty():
		state.challenger = ""
		return
	# Damage is per victim and expires even if the attacker stopped fighting.
	var damage := {}
	var recent := {}
	var peak := 1
	for i in range(state.hits.size() - 1, -1, -1):
		var hit := state.hits[i]
		if now - hit.time >= (BOSS_MEMORY if is_boss else 4.0) or not alive(hit.key):
			state.hits.remove_at(i)
			continue
		damage[hit.key] = damage.get(hit.key, 0) + hit.amount
		peak = maxi(peak, damage[hit.key])
		if now - hit.time < 2.0:
			recent[hit.key] = true
	if field.raid_test:
		field.company.tactics.choose(field, enemy, state, valid, locked, damage, recent, peak)
		return
	var best := -INF
	var retained := -INF
	var choice := PLAYER
	for key: String in units:
		if not alive(key):
			continue
		# A passing follower cannot become a new boss target. Retain an existing
		# target even after damage samples expire, including during a retreat.
		if is_boss and key != PLAYER and key != state.key and not damage.has(key):
			continue
		var at: Vector2 = field.position_on_map if key == PLAYER else units[key].at
		var distance: float = enemy.at.distance_to(at)
		var points := 60.0 * float(damage.get(key, 0)) / peak
		if is_boss and key != PLAYER and units[key].kind != "party_member":
			points *= PET_WEIGHT
		var score := points + maxf(0, 20 - distance / 20.0)
		if recent.has(key):
			score += 20
		if key == state.key:
			score += 15
			retained = score
		if score > best:
			if key != state.key and key != PLAYER and (distance > Orders.DIRECT or not field._clear_line(enemy.at, at)):
				continue
			best = score
			choice = key
	if not valid or (is_boss and locked):
		_switch(enemy, state, choice, now)
	else:
		consider(enemy, state, choice, now, best - retained, MARGIN, is_boss)


static func consider(enemy: Dictionary, state: Pursuit, choice: String, now: float,
		lead: float, margin: float, is_boss: bool) -> void:
	if lead < margin:
		state.challenger = ""
	else:
		if state.challenger != choice:
			state.challenger = choice
			state.leading_since = now
		var hold := BOSS_HOLD if is_boss else HOLD
		var confirm := BOSS_CONFIRM if is_boss else CONFIRM
		if now - state.since >= hold and now - state.leading_since >= confirm:
			_switch(enemy, state, choice, now)


# Skill ownership is checked at cast time, independently of the shield bonus
# granted to certain generated adventurers when their roster is created.
static func taunt_level(actor: Dictionary) -> int:
	for skill in actor.get("skills", []):
		if skill is Dictionary and skill.get("id") == "taunt":
			return maxi(0, int(skill.get("level", 0)))
	return 0


static func _eligible(actor: Dictionary, now: float) -> bool:
	if actor.hp <= 0 or actor.hp < 0.4 * actor.max_hp or actor.get("order") != Orders.State.ENGAGE:
		return false
	if now < actor.get("taunt_ready", 0.0) or now < actor.get("stun_until", 0.0) or actor.spRecovering:
		return false
	if actor.has("shield_ai") and actor.shield_ai.bash.active():
		return false
	var gear: Dictionary = actor.equipment
	var weapon: Dictionary = Game.data.items.get(gear.get("left", ""), {})
	var shield: Dictionary = Game.data.items.get(gear.get("right", ""), {})
	return weapon.get("hands") == 1 and weapon.has("kind") and shield.get("weaponClass") == "방패"


static func _committed(foe: Dictionary) -> bool:
	# Do not spend an automatic rescue on an attack that already has a target.
	for part in ["king", "technique", "animal_skills"]:
		if foe.has(part) and foe[part].active():
			return true
	return false


func _needs_guard(key: String, foe: Dictionary, is_boss: bool, at: Vector2) -> bool:
	var hp: float = Game.player.hp if key == PLAYER else units[key].hp
	var maximum: float = Game.stats().hp if key == PLAYER else units[key].get("max_hp", units[key].combat.get("max", 1))
	if hp <= maximum * (0.4 if is_boss and key != PLAYER else 0.5):
		return true
	if is_boss and foe.at.distance_squared_to(at) > GUARD_RANGE * GUARD_RANGE:
		return false
	if foe.has("humanoid") and foe.humanoid.ranged:
		return false
	if key == PLAYER:
		return Game.data.items.get(Game.item_at_slot("left").get("type", ""), {}).get("kind") in ["bow", "staff"]
	return units[key].get("ranged", false)


func auto_taunt(field: Control) -> void:
	var orders: Orders = field.party.orders
	var now: float = field.clock
	if now < next_guard or orders.threats.is_empty() or orders.rally or is_finite(orders._withdraw_until):
		return
	next_guard = now + 0.2
	var skill: Dictionary = Game.data.active.taunt
	var chosen := {}
	var chosen_cost := 0
	var targets: Array[Dictionary] = []
	var health := -1.0
	var nearest := INF
	for actor: Dictionary in field.party.actors:
		var level := taunt_level(actor)
		if level <= 0 or not _eligible(actor, now):
			continue
		if actor.has("melee") and actor.melee.active:
			continue
		var cost: int = field.skills.resource_cost(skill, level)
		if actor.sp < cost:
			continue
		var eligible: Array[Dictionary] = []
		var attackers := 0
		var protect := false
		var distance := INF
		for entry in orders.threats:
			var foe: Dictionary = entry.enemy
			if foe.behavior != field.Behavior.CHASE or not Orders._valid(foe, now):
				continue
			var is_boss := boss(field, foe)
			if not is_boss and not ordinary(field, foe):
				continue
			if is_boss and (actor.hp < 0.5 * actor.max_hp or _committed(foe)):
				continue
			if now < foe.get("guard_after", 0.0) or foe.has("taunt_until"):
				continue
			var key := current(foe)
			if not alive(key) or actor.at.distance_squared_to(foe.at) > skill.radius * skill.radius or not field._clear_line(actor.at, foe.at):
				continue
			if not is_boss:
				eligible.append(foe)
			if key == actor.id:
				continue
			if not is_boss and key == PLAYER:
				attackers += 1
				if attackers >= 2:
					distance = minf(distance, actor.at.distance_squared_to(field.position_on_map))
					continue
			var at: Vector2 = field.position_on_map if key == PLAYER else units[key].at
			if _needs_guard(key, foe, is_boss, at):
				if is_boss:
					eligible.append(foe)
				protect = true
				distance = minf(distance, actor.at.distance_squared_to(at))
		if not protect and attackers < 2:
			continue
		if actor.has("shield_ai") and not actor.shield_ai.can_cover(actor, now, cost, eligible.size()):
			continue
		var ratio: float = float(actor.hp) / actor.max_hp
		if ratio > health or (ratio == health and distance < nearest):
			chosen = actor
			chosen_cost = cost
			targets = eligible
			health = ratio
			nearest = distance
	if chosen.is_empty():
		return
	cast_guard(field, chosen, chosen_cost, targets)


func cast_guard(field: Control, chosen: Dictionary, cost: int, targets: Array) -> void:
	var now: float = field.clock
	var skill: Dictionary = Game.data.active.taunt
	chosen.sp -= cost
	chosen.spRecovering = chosen.sp <= 0
	chosen.last_combat = now
	chosen.last_attack = now
	if chosen.has("shield_ai"):
		chosen.shield_ai.review_at = now
	chosen.taunt_started = now
	chosen.taunt_ready = now + skill.cooldown
	for foe in targets:
		lock(field, foe, chosen.id, skill.effectDuration / 1000.0)
