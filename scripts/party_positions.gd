extends RefCounted

# Each fighter owns at most one claim. A claim contains no actor references.
# It travels with the target, and PartyOrders releases it with the focus.
const GAP := 60.0
const REVIEW := 0.25
const BLOCKED := 0.35
const SECTORS := 8
const ANGLE := TAU / SECTORS
const BODY_RADIUS := 32.0
const HUMANOID_RADIUS := 48.0


static func clear(actor: Dictionary) -> void:
	actor.erase("station")
	actor.erase("station_retry")
	if actor.has("melee"):
		actor.melee.cancel()
	elif actor.has("shooter"):
		actor.shooter.cancel()


static func _eligible(actor: Dictionary, now: float) -> bool:
	return actor.hp > 0 and actor.has("focus") and actor.focus.hp > 0 and now >= actor.get("stun_until", 0.0) \
		and (actor.has("melee") or (actor.has("companion") and not (actor.has("humanoid") and actor.humanoid.ranged)))


static func plan(field: Control) -> void:
	# Keep existing claims. The current victim gets first pick among newcomers,
	# then the rest of the melee NPCs, finally pets in their roster order.
	if field.party.orders.stationary():
		return
	var waiting: Array[Dictionary] = []
	for group: Array in [field.party.actors, field.field_companions]:
		for actor: Dictionary in group:
			if not _eligible(actor, field.clock):
				if actor.has("station"):
					clear(actor)
				continue
			if field.clock < actor.get("station_retry", 0.0):
				continue
			if actor.has("station") and field.clock < actor.station.review:
				continue
			if actor.has("melee") and field.threat.current(actor.focus) == actor.id:
				_reserve(field, actor)
			else:
				waiting.append(actor)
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


static func _score(field: Control, actor: Dictionary, index: int, point: Vector2) -> float:
	if field._clamp_position(point) != point or not field._passable(point) or not clear_path(field, point, actor.focus.at):
		return INF
	if point.distance_to(field.position_on_map) < _gap(actor):
		return INF
	var cost: float = actor.at.distance_to(point)
	for group: Array in [field.party.actors, field.field_companions]:
		for other: Dictionary in group:
			if is_same(other, actor) or other.hp <= 0 or not other.has("station"):
				continue
			if point.distance_to(destination(other)) < _gap(actor, other):
				return INF
			if not is_same(actor.focus, other.focus):
				continue
			var difference := absi(index - other.station.index)
			if difference == 0:
				return INF
			if difference == 1 or difference == SECTORS - 1:
				cost += 96.0
	return cost


static func destination(actor: Dictionary) -> Vector2:
	return actor.focus.at + actor.station.offset


static func _reserve(field: Control, actor: Dictionary) -> void:
	var old: Dictionary = actor.get("station", {})
	var skip := -1
	if not old.is_empty():
		if old.blocked >= BLOCKED:
			skip = old.index
		elif is_finite(_score(field, actor, old.index, destination(actor))):
			old.review = field.clock + REVIEW
			return
	var foe: Dictionary = actor.focus
	var bounds: Rect2 = field._enemy_bounds(foe, true)
	var best := INF
	var choice := -1
	var offset := Vector2.ZERO
	for index in SECTORS:
		if index == skip:
			continue
		var ray := Vector2.RIGHT.rotated(index * ANGLE)
		var radius := HUMANOID_RADIUS if actor.has("humanoid") else BODY_RADIUS
		if actor.has("melee"):
			radius = actor.melee.radius(bounds, foe.at, ray)
		var point: Vector2 = foe.at + ray * radius
		# All penalties are nonnegative. Skip line and neighbour checks if
		# the straight distance alone already loses to the current candidate.
		if actor.at.distance_squared_to(point) >= best * best:
			continue
		var cost := _score(field, actor, index, point)
		if cost >= best:
			continue
		if not field._open_segment(actor.at, point):
			cost += 128.0
		if cost < best:
			best = cost
			choice = index
			offset = point - foe.at
	actor.route.clear()
	actor.repath_at = 0.0
	# If the only legal slot was blocked, retry it with a fresh path.
	# Releasing it would force an extra idle review every time the route stalls.
	if choice < 0 and skip >= 0 and is_finite(_score(field, actor, skip, destination(actor))):
		old.blocked = 0.0
		old.review = field.clock + REVIEW
		return
	if choice < 0:
		actor.erase("station")
		actor.station_retry = field.clock + REVIEW
		return
	actor.station = {"index":choice, "offset":offset, "review":field.clock + REVIEW, "blocked":0.0}


# Walk via the normal field collision/pathfinder. Skirt the target when an
# adjacent side is free rather than walking straight through its body.
static func approach(field: Control, actor: Dictionary, speed: float, delta: float) -> void:
	if not actor.has("station"):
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
