extends RefCounted

# One death knight per chamber. Store only keys, numbers and timed events,
# never actors (an actor's focus already references the knight).
const Tactics := preload("res://scripts/melee_tactics.gd")
const PLAYER := "player"
const MARGIN := 15.0
const BLOCKED := 2.0
const GUARD_REVIEW := 0.2
var _scan := 0.0
var _guard := 0.0
var _follow := ""
var _anchor := Vector2.ZERO
var _stalled := INF
var _heals: Array[Dictionary] = []


func acquire(field: Control, boss: Dictionary) -> void:
	if field.clock < 3.0 or boss.hp <= 0 or boss.behavior == field.Behavior.CHASE:
		return
	var tracker = field.threat
	var key := ""
	if boss.has("pursuit"):
		for hit: Dictionary in boss.pursuit.hits:
			if tracker.alive(hit.key):
				key = hit.key
				break
	if key.is_empty():
		if field.clock < _scan:
			return
		_scan = field.clock + 0.1
		var best: float = field.BOSS_DETECTION_DISTANCE ** 2
		for id: String in tracker.units:
			if not tracker.alive(id):
				continue
			var at: Vector2 = field.position_on_map if id == PLAYER else tracker.units[id].at
			var d: float = at.distance_squared_to(boss.at)
			if d <= best and field._clear_line(boss.at, at):
				best = d
				key = id
	if not key.is_empty():
		var state = tracker._track(boss, field.clock)
		tracker._switch(boss, state, key, field.clock)
		field._engage(boss)


func healing(field: Control, key: String, restored: int) -> void:
	if restored > 0 and field.company.engaged and field.threat.alive(key):
		_heals.append({"key":key, "amount":restored, "time":field.clock})


# Called on the normal threat review, not every movement frame. Walking
# around a brazier and chasing a retreating archer both count as progress.
func _blocked(field: Control, boss: Dictionary, key: String) -> bool:
	var now: float = field.clock
	if key != _follow or boss.at.distance_squared_to(_anchor) >= 64.0:
		_follow = key
		_anchor = boss.at
		_stalled = INF
	if boss.has("swing_key") or boss.has("cast_key") or boss.get("status", {}).get("type") == "기절" \
			or field._open_segment(boss.at, field.target_feet(boss)):
		_stalled = INF
		return false
	_stalled = minf(now, _stalled)
	return now - _stalled >= BLOCKED


func choose(field: Control, boss: Dictionary, state, valid: bool, released: bool,
		damage: Dictionary, recent: Dictionary, peak: int) -> void:
	var tracker = field.threat
	var now: float = field.clock
	var healing_by_key := {}
	var most_healed := 1
	for i in range(_heals.size() - 1, -1, -1):
		var event := _heals[i]
		if now - event.time >= tracker.BOSS_MEMORY or not tracker.alive(event.key):
			_heals.remove_at(i)
			continue
		healing_by_key[event.key] = healing_by_key.get(event.key, 0) + event.amount
		most_healed = maxi(most_healed, healing_by_key[event.key])
	var stuck := valid and _blocked(field, boss, state.key)
	var best := -INF
	var retained := -INF
	var choice := ""
	var fallback := ""
	var nearest := INF
	for key: String in tracker.units:
		if not tracker.alive(key) or (stuck and key == state.key):
			continue
		var current: bool = key == state.key
		if valid and not stuck and not current and not damage.has(key) and not healing_by_key.has(key):
			continue
		var at: Vector2 = field.position_on_map if key == PLAYER else tracker.units[key].at
		var distance: float = boss.at.distance_to(at)
		# If the victim falls and nobody is visible, keep pathing to the
		# nearest survivor instead of defaulting to a distant player.
		if not valid and distance < nearest:
			fallback = key
			nearest = distance
		var score := 55.0 * float(damage.get(key, 0)) / peak
		score += maxf(0.0, 25.0 - distance / 16.0)
		score += 10.0 * float(healing_by_key.get(key, 0)) / most_healed
		if recent.has(key):
			score += 15.0
		if current:
			score += 10.0
			retained = score
		if score <= best:
			continue
		if not current and (distance > tracker.Orders.DIRECT or not field._clear_line(boss.at, at)):
			continue
		best = score
		choice = key
	if choice.is_empty():
		choice = fallback
	if choice.is_empty() or choice == state.key:
		state.challenger = ""
	elif not valid or released or stuck:
		tracker._switch(boss, state, choice, now)
	else:
		tracker.consider(boss, state, choice, now, best - retained, MARGIN, true)


# The regular attack rolls up to 110%. Do not sample the game's random
# stream when estimating a guard's survival.
static func incoming(attack: float, defense: float) -> int:
	return maxi(1, floori(1.1 * attack * attack / maxf(1.0, attack + defense)))


static func endurance(actor: Dictionary, attack: float) -> int:
	var defense: float = actor.combat.defense
	if actor.get("guard_attack") != attack or actor.get("guard_defense") != defense:
		actor.guard_attack = attack
		actor.guard_defense = defense
		actor.guard_hit = incoming(attack, defense)
	return floori(maxf(0, actor.hp - 1) / actor.guard_hit)


# A focused shield user can take three more blows during a potion cooldown.
# Start the timer early only if the current health cannot absorb those blows.
static func at_risk(field: Control, boss: Dictionary, actor: Dictionary) -> bool:
	return actor.tactic == Tactics.Role.GUARD and actor.hp * 5 <= actor.max_hp * 4 \
			and field.threat.current(boss) == actor.id and endurance(actor, boss.combat.damage) < 3


# A successful manual taunt and an automatic handoff use the same
# definition of danger. Zero means no rescue is necessary.
static func rescue_minimum(field: Control, boss: Dictionary, key: String, hero_stats: Dictionary = {}) -> int:
	var tracker = field.threat
	var hero := key == PLAYER
	var victim: Dictionary = Game.player if hero else tracker.units[key]
	var stats: Dictionary = hero_stats if hero else victim.combat
	if stats.is_empty():
		stats = Game.stats()
	var fraction: float = float(victim.hp) / maxf(1, stats.hp)
	# Judge a guard by the equipped shield, including before their first cast.
	# A fresh blow may already be aimed at them; leave time for the next
	# guard to finish a swing. Never preempt a healthy low-level volunteer.
	var tank: bool = not hero and victim.get("tactic") == Tactics.Role.GUARD
	var threshold := 0.4 if hero else (0.35 if tank else 0.3)
	var attack: float = boss.combat.damage
	var exposed := tank and fraction <= 0.6 and endurance(victim, attack) < 2
	var ranged: bool = victim.get("ranged", false)
	if hero:
		var weapon: String = Game.item_at_slot("left").get("type", "")
		ranged = Game.data.items.get(weapon, {}).get("kind", "") in ["bow", "staff"]
	var skill: Dictionary = Game.data.active.taunt
	var radius2: float = skill.radius * skill.radius
	if not exposed and fraction > threshold and not (ranged and boss.at.distance_squared_to(field.target_feet(boss)) <= radius2):
		return 0
	return 2 if victim.hp <= incoming(attack, stats.defense) else 3


func protect(field: Control, boss: Dictionary, hero_stats: Dictionary = {}) -> void:
	var now: float = field.clock
	if now < _guard or boss.hp <= 0 or boss.has("taunt_until") or now < boss.get("guard_after", 0.0):
		return
	_guard = now + GUARD_REVIEW
	var tracker = field.threat
	if boss.behavior != field.Behavior.CHASE or boss.has("cast_key") or tracker._committed(boss):
		return
	var key: String = tracker.current(boss)
	if not tracker.alive(key):
		return
	var minimum := rescue_minimum(field, boss, key, hero_stats)
	if minimum == 0:
		return
	var attack: float = boss.combat.damage
	var skill: Dictionary = Game.data.active.taunt
	var radius2: float = skill.radius * skill.radius
	var finishing := {}
	var reserve_hits := 0
	var chosen := {}
	var cost := 0
	var best_hits := 0
	var best_hp := 0.0
	var nearest := INF
	for actor: Dictionary in field.party.actors:
		if actor.id == key or actor.hp < 0.6 * actor.max_hp or not tracker._eligible(actor, now):
			continue
		var level: int = tracker.taunt_level(actor)
		if level < 1 or not actor.has("melee"):
			continue
		var sp: int = field.skills.resource_cost(skill, level)
		var d: float = actor.at.distance_squared_to(boss.at)
		if actor.sp < sp or d > radius2:
			continue
		var hits := endurance(actor, attack)
		if hits < minimum or hits < best_hits:
			continue
		var hp: float = float(actor.hp) / actor.max_hp
		if hits == best_hits:
			if hp < best_hp or (hp == best_hp and d > nearest):
				continue
			if hp == best_hp and d == nearest and actor.get("taunt_started", -INF) >= chosen.get("taunt_started", -INF):
				continue
		if not field._clear_line(actor.at, boss.at):
			continue
		if actor.melee.active:
			# Retain at most one fallback until the next regular review. No
			# charge, cancellation or promise to cast; recheck all conditions.
			if hits > reserve_hits and actor.melee.active.duration - actor.melee.elapsed <= GUARD_REVIEW:
				finishing = actor
				reserve_hits = hits
			continue
		chosen = actor
		cost = sp
		best_hits = hits
		best_hp = hp
		nearest = d
	if not chosen.is_empty():
		tracker.cast_guard(field, chosen, cost, [boss])
	elif not finishing.is_empty():
		finishing.cover_until = _guard
