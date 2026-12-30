extends RefCounted

# Claims are local to one battle. Only the offset follows a moving target.
const DeathStrike := preload("res://scripts/field_death_strike.gd")
const Positions := preload("res://scripts/party_positions.gd")
const Tactics := Positions.Tactics
const Evasion := preload("res://scripts/raid_evasion.gd")
const INNER := 53.0
const OUTER := 84.0
const REVIEW := 0.25
const SLOTS := 16
var evasion := Evasion.new()
var offsets := PackedVector2Array()
var available := PackedByteArray()
var reserved := PackedByteArray()
var player_time := PackedFloat32Array()
var player_blocks := PackedByteArray()
var _bounds: Rect2
var _previous := Vector2.INF
var _anchor := Vector2.INF
var _next_check := 0.0
var _exits := {}
var _queue: Array[Dictionary] = []
var _vacancies := 0


func _init() -> void:
	for i in SLOTS:
		var angle := (i % 8 + (0.5 if i >= 8 else 0.0)) * TAU / 8.0
		offsets.append(Vector2.from_angle(angle) * (OUTER if i >= 8 else INNER))
	available.resize(SLOTS)
	reserved.resize(SLOTS)
	player_time.resize(SLOTS)
	player_blocks.resize(SLOTS)


func _inspect(field: Control, boss: Dictionary, delta: float) -> void:
	var center: Vector2 = boss.at
	var player: Vector2 = field.position_on_map
	var slow := player.distance_squared_to(_previous) < (40.0 * delta) ** 2
	_previous = player
	var review: bool = field.clock >= _next_check or center.distance_squared_to(_anchor) >= 144
	# The arena is static. A stationary knight can turn, changing the reach
	# test below, but the walkability of its 16 offsets cannot change.
	var moved := review and center != _anchor
	if review:
		_bounds = field._enemy_bounds(boss, true)
		_bounds.position -= center
		_anchor = center
		_next_check = field.clock + REVIEW
	for i in SLOTS:
		var point := center + offsets[i]
		if moved:
			# A raid movement segment includes both endpoints, with a wider
			# margin than sight around the very same obstacles.
			available[i] = int(field._open_segment(center, point))
		var distance := player.distance_squared_to(point)
		player_time[i] = player_time[i] + delta if slow and distance < 1600 else 0.0
		if player_time[i] >= 0.25:
			player_blocks[i] = 1
		elif distance >= 44 * 44:
			player_blocks[i] = 0
		reserved[i] = player_blocks[i]
		if _exits.has(i):
			var leaving: Dictionary = _exits[i]
			if leaving.hp <= 0 or leaving.at.distance_squared_to(point) >= 32 * 32:
				_exits.erase(i)
			else:
				reserved[i] = 1


# A handover is local. Do not cancel a paid swing or let the incoming
# fighter stand on top of the outgoing one.
func _release(actor: Dictionary, now: float) -> void:
	if actor.has("station"):
		var i: int = actor.station.index
		if actor.hp > 0:
			_exits[i] = actor
			reserved[i] = 1
		actor.erase("station")
		actor.review_at = now + 0.18
		actor.erase("waiting_since")
		actor.route.clear()
		actor.repath_at = 0.0


func _fit(actor: Dictionary, i: int) -> bool:
	# The weapon bounds test still decides every hit. Short polearms can
	# occupy the inner row, never a position beyond the shorter hand.
	if i >= 8 and not actor.long_reach:
		return false
	return actor.melee.fits(actor, offsets[i], _bounds)


func _claim(field: Control, actor: Dictionary, boss: Dictionary, outer_only := false) -> void:
	var center: Vector2 = boss.at
	var forward := Tactics.front(field, actor, boss)
	var best := -1
	var score := INF
	for i in range(8 if outer_only else 0, SLOTS):
		if not available[i] or reserved[i] or not _fit(actor, i):
			continue
		var cost: float = actor.at.distance_to(center + offsets[i])
		if actor.long_reach and i < 8:
			cost += 200
		if cost >= score:
			continue
		cost += Tactics.penalty(actor, forward, offsets[i].normalized())
		if actor.tactic == Tactics.Role.POLEARM:
			cost += actor.melee.tip_penalty(actor, offsets[i], _bounds)
		if cost < score and not field._open_segment(actor.at, center + offsets[i]):
			cost += 128.0
		if cost < score:
			score = cost
			best = i
	if best < 0:
		return
	if outer_only:
		_exits[actor.station.index] = actor
	reserved[best] = 1
	actor.station = {"index":best, "offset":offsets[best], "blocked":0.0}
	actor.erase("waiting_since")
	actor.erase("retry_at")
	actor.erase("bench")
	actor.route.clear()
	actor.repath_at = 0.0


func plan(field: Control, boss: Dictionary, delta: float) -> void:
	_inspect(field, boss, delta)
	_queue.clear()
	for actor: Dictionary in field.party.actors:
		if actor.ranged:
			continue
		if actor.hp <= 0 or not actor.has("focus") or actor.raid_hold:
			_release(actor, field.clock)
			continue
		var cost: int = actor.combat.attacks[actor.hand].spCost
		if actor.sp <= 0 or actor.spRecovering or actor.sp < cost:
			actor.renew = true
		elif actor.sp >= minf(actor.combat.sp, maxf(actor.combat.spExhaustionThreshold, cost * 2)):
			actor.renew = false
		var tired: bool = actor.renew or field.clock < actor.get("stun_until", 0.0)
		if actor.has("station"):
			var i: int = actor.station.index
			if actor.melee.active or (not tired and available[i] and not player_blocks[i] and actor.station.blocked < Positions.BLOCKED):
				reserved[i] = 1
				continue
			_release(actor, field.clock)
		if tired:
			actor.erase("waiting_since")
		elif field.clock >= actor.review_at:
			actor.get_or_add("waiting_since", field.clock)
			actor.get_or_add("retry_at", 0.0)
			_queue.append(actor)
	# Review vacancies together in FIFO order. A stagger must not allow a
	# newcomer to skip a compatible fighter who has already waited.
	if _queue.is_empty():
		_vacancies = 0
		return
	var vacant := 0
	for i in SLOTS:
		if available[i] and not reserved[i]:
			vacant |= 1 << i
	# New openings are considered immediately. Retry unchanged, incompatible
	# openings at staggered intervals instead of sorting on every render frame.
	if vacant == _vacancies and not _queue.any(func(actor): return field.clock >= actor.retry_at):
		return
	_vacancies = vacant
	_queue.sort_custom(func(a, b): return a.waiting_since < b.waiting_since or (a.waiting_since == b.waiting_since and a.ordinal < b.ordinal))
	for actor in _queue:
		if field.clock >= actor.retry_at:
			actor.retry_at = field.clock + 0.2 + (actor.ordinal % 5) * 0.025
		_claim(field, actor, boss)
	# A spear that filled a gap at the wall can make room for a short
	# weapon once the outer row opens. Move only one, after its swing.
	if _queue.any(func(a): return not a.long_reach and not a.has("station")):
		for actor: Dictionary in field.party.actors:
			if actor.has("station") and actor.long_reach and actor.station.index < 8 and not actor.melee.active:
				_claim(field, actor, boss, true)
				if actor.station.index >= 8:
					break


func _standby(field: Control, actor: Dictionary, center: Vector2) -> Vector2:
	if actor.has("bench") and field._passable(center + actor.bench):
		return center + actor.bench
	var side := -1 if actor.at.x < center.x else 1
	for i in 32:
		var col := (i / 2) % 4
		var row := i / 8
		var offset := Vector2(side * (1 if i % 2 == 0 else -1) * (136 + col * 48), 8 + row * 48)
		if not field._passable(center + offset):
			continue
		var free := true
		for other: Dictionary in field.party.actors:
			if not is_same(other, actor) and other.hp > 0 and other.get("bench") == offset:
				free = false
				break
		if free:
			actor.bench = offset
			return center + offset
	return actor.at


func _retreat(field: Control, actor: Dictionary, strike: DeathStrike, delta: float) -> bool:
	return evasion.retreat(field, actor, strike, delta)


func advance(field: Control, actor: Dictionary, delta: float) -> void:
	if actor.raid_hold:
		actor.melee.advance(field, actor, delta)
		return
	var strike = actor.focus.get("technique")
	if strike is DeathStrike and strike.active() and not strike.released:
		if _retreat(field, actor, strike, delta):
			return
		if not actor.melee.active and evasion.hold_position(actor, field.clock):
			actor.goal = actor.at
			if actor.has("station") and not evasion.waiting(actor, field.clock, actor.melee.hands[actor.hand].duration):
				actor.melee.advance(field, actor, delta)
			return
	if actor.melee.active:
		actor.melee.advance(field, actor, delta)
		return
	if not actor.has("station"):
		actor.goal = _standby(field, actor, actor.focus.at)
		field._pursue_point(actor, actor.goal, actor.combat.walkSpeed * delta)
		return
	actor.goal = Positions.destination(actor)
	if actor.at.distance_squared_to(actor.goal) > 4:
		Positions.approach(field, actor, actor.combat.walkSpeed, delta)
	if actor.at.distance_squared_to(actor.goal) <= 64:
		actor.melee.advance(field, actor, delta)
