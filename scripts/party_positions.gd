extends RefCounted

# Each fighter owns at most one claim. A claim contains no actor references.
# It travels with the target, and PartyOrders releases it with the focus.
const Tactics := preload("res://scripts/melee_tactics.gd")
const Pets := preload("res://scripts/pet_approach.gd")
const GAP := 60.0
const REVIEW := Pets.REVIEW
const BLOCKED := 0.35
const SECTORS := 8
const ANGLE := TAU / SECTORS


static func clear(actor: Dictionary) -> void:
	actor.erase("station")
	actor.erase("station_retry")
	actor.erase("staging")
	actor.erase("waiting_since")
	actor.erase("split_until")
	actor.erase("yielded")
	if actor.has("melee"):
		actor.melee.cancel()
	elif actor.has("shooter"):
		actor.shooter.cancel()


static func _eligible(actor: Dictionary, now: float) -> bool:
	return actor.hp > 0 and not actor.has("evading") and actor.has("focus") and actor.focus.hp > 0 and now >= actor.get("stun_until", 0.0) \
		and (actor.has("melee") or (actor.has("companion") and not (actor.has("humanoid") and actor.humanoid.ranged)))


static func plan(field: Control) -> void:
	# Existing valid claims survive. NPC ties retain their original order.
	if field.party.orders.stationary():
		return
	var waiting: Array[Dictionary] = []
	for group: Array in [field.party.actors, field.field_companions]:
		for actor: Dictionary in group:
			if not _eligible(actor, field.clock):
				if actor.has("station") or actor.has("station_retry"):
					clear(actor)
				continue
			if field.clock < actor.get("station_retry", 0.0):
				continue
			if actor.has("station"):
				if field.clock < actor.station.review:
					continue
				if actor.has("companion") and Pets.stalled(actor, field.clock):
					actor.yielded = actor.station.index
					actor.erase("station")
					Pets.stage(field, actor)
					continue
			var priority := 0.0
			if actor.has("companion"):
				var speed := Game.field_walk_speed(actor.combat.attributes.agi)
				var wait: float = field.clock - actor.get("waiting_since", field.clock)
				priority = maxf(0.01, actor.at.distance_to(actor.focus.at) / speed - wait * 0.35)
			if field.threat.current(actor.focus) == field.party.orders._key(actor):
				priority = -1.0
			actor.claim_priority = priority
			# Only insert actors due for review, never sort the live roster.
			var i := waiting.size()
			while i > 0 and waiting[i-1].claim_priority > priority:
				i -= 1
			waiting.insert(i, actor)
	for actor in waiting:
		_reserve(field, actor)


static func _gap(a: Dictionary, b: Dictionary = {}) -> float:
	if a.has("melee") and (b.is_empty() or b.has("melee")):
		return GAP
	var size := _size(a) + _size(b)
	return clampf(size, 30.0, GAP)


static func _size(actor: Dictionary) -> float:
	if not actor.has("contact_half_size"):
		return 24.0
	return maxf(actor.contact_half_size.x, actor.contact_half_size.y)


static func clear_path(field: Control, from: Vector2, to: Vector2) -> bool:
	# Traversal and line of sight can use different obstacle layers.
	return field._open_segment(from, to) and field._clear_line(from, to)


static func _score(field: Control, actor: Dictionary, index: int, point: Vector2, foe: Dictionary) -> float:
	if field._clamp_position(point) != point or not field._passable(point) or not clear_path(field, point, foe.at):
		return INF
	if point.distance_to(field.position_on_map) < (Pets.HERO_GAP if actor.has("companion") else _gap(actor)):
		return INF
	var cost: float = actor.at.distance_to(point)
	for group: Array in [field.party.actors, field.field_companions]:
		for other: Dictionary in group:
			if is_same(other, actor) or other.hp <= 0 or not other.has("station"):
				continue
			if actor.has("companion") and other.has("companion"):
				if Pets.overlaps(actor, point, other, destination(other)):
					return INF
			elif point.distance_to(destination(other)) < _gap(actor, other):
				return INF
			if not is_same(foe, other.focus):
				continue
			var difference := absi(index - other.station.index)
			if difference == 0:
				return INF
			if difference == 1 or difference == SECTORS - 1:
				# The hard gap above still applies to all fighters. Dual wielders
				# can share a flank without a second, unbounded spacing penalty.
				if actor.get("tactic") != Tactics.Role.DUAL:
					cost += 10.0 if actor.has("companion") else 96.0
	return cost


static func destination(actor: Dictionary) -> Vector2:
	return actor.focus.at + actor.station.offset


static func _reserve(field: Control, actor: Dictionary) -> void:
	var old: Dictionary = actor.get("station", {})
	# Do not occupy a close slot from the rear of a large group.
	var far: bool = old.is_empty() and actor.has("companion") and field.field_companions.size() >= 3 \
		and actor.at.distance_squared_to(actor.focus.at) > 168 * 168 and field._open_segment(actor.at, actor.focus.at)
	var skip: int = actor.get("yielded", -1)
	actor.erase("yielded")
	if not old.is_empty():
		if old.blocked >= BLOCKED:
			skip = old.index
		elif is_finite(_score(field, actor, old.index, destination(actor), actor.focus)):
			old.review = field.clock + REVIEW
			return
	var claim := {} if far else find(field, actor, actor.focus, skip)
	if claim.is_empty() and not old.is_empty() and skip >= 0 and is_finite(_score(field, actor, skip, destination(actor), actor.focus)):
		old.blocked = 0.0
		old.review = field.clock + REVIEW
		actor.route.clear()
		actor.repath_at = 0.0
		return
	if claim.is_empty():
		actor.erase("station")
		if not actor.has("companion"):
			actor.station_retry = field.clock + REVIEW
			return
		if field.clock - actor.get("waiting_since", field.clock) >= 0.5 and not Pets.attacking(actor):
			claim = field.party.orders.split_claim(field, actor)
		if claim.is_empty():
			Pets.stage(field, actor)
			return
	actor.erase("station_retry")
	actor.erase("staging")
	actor.erase("waiting_since")
	actor.station = claim
	if not actor.has("companion") or actor.get("route_goal", Vector2.INF).distance_to(destination(actor)) > 24:
		actor.route.clear()
		actor.repath_at = 0.0


# Probe an alternate foe without clearing the current order or path.
static func find(field: Control, actor: Dictionary, foe: Dictionary, skip := -1) -> Dictionary:
	var bounds: Rect2 = field._enemy_bounds(foe, true) if actor.has("melee") else Rect2()
	var role: int = actor.get("tactic", Tactics.Role.NONE)
	var forward := Tactics.front(field, actor, foe) if role != Tactics.Role.NONE else Vector2.ZERO
	var box := Rect2(bounds.position - foe.at, bounds.size)
	var best := INF
	var choice := -1
	var offset := Vector2.ZERO
	for index in SECTORS:
		if index == skip:
			continue
		var ray := Vector2.RIGHT.rotated(index * ANGLE)
		var radius: float = actor.melee.radius(bounds, foe.at, ray) if actor.has("melee") else Pets.radius(actor, foe, ray)
		var point: Vector2 = foe.at + ray * radius
		# All penalties are nonnegative. Skip line and neighbour checks if
		# the straight distance alone already loses to the current candidate.
		if actor.at.distance_squared_to(point) >= best * best:
			continue
		var cost := _score(field, actor, index, point, foe)
		if cost >= best:
			continue
		if role == Tactics.Role.DUAL and not actor.melee.fits(actor, point - foe.at, box):
			continue
		if role == Tactics.Role.POLEARM:
			cost += actor.melee.tip_penalty(actor, point - foe.at, box)
		cost += Tactics.penalty(actor, forward, ray)
		if cost >= best:
			continue
		if not field._open_segment(actor.at, point):
			cost += 128.0
		if cost < best:
			best = cost
			choice = index
			offset = point - foe.at
	if choice < 0:
		return {}
	return {"index":choice, "offset":offset, "review":field.clock + REVIEW, "blocked":0.0}


# Walk via the normal field collision/pathfinder. Skirt the target when an
# adjacent side is free rather than walking straight through its body.
static func approach(field: Control, actor: Dictionary, speed: float, delta: float) -> void:
	if actor.has("companion") and Pets.wait_at_edge(actor, field.clock, speed * delta):
		return
	if not actor.has("station"):
		if actor.has("companion"):
			Pets.approach(field, actor, speed * delta)
		return
	var goal := destination(actor)
	var center: Vector2 = actor.focus.at
	var before: Vector2 = actor.at
	var here := before - center
	var near := minf(42.0, actor.station.offset.length() * 0.85)
	if here.length() > near and Geometry2D.get_closest_point_to_segment(center, before, goal).distance_to(center) < near:
		var side := signf(here.cross(actor.station.offset))
		var bend := center + here.normalized().rotated((1.0 if side == 0 else side) * ANGLE) * (near + 14.0)
		if field._open_segment(before, bend):
			goal = bend
	field._pursue_point(actor, goal, speed * delta)
	if before.distance_to(actor.at) < speed * delta * 0.1 and before.distance_to(goal) > 4.0:
		actor.station.blocked += delta
		if actor.station.blocked >= BLOCKED:
			actor.station.review = 0.0
	else:
		actor.station.blocked = 0.0
