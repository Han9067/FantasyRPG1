extends RefCounted

# Owned by one raid formation. Plans contain only geometry and timing, never
# participants or saved NPC data. The knight reuses the same technique object.
const Strike := preload("res://scripts/field_death_strike.gd")
const REACTION := 0.40
const MARGIN := 0.15
const SPACE := 36.0
const TURNS := [0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5, 6, -6, 7, -7, 8]
var _cast: Strike
var _started := -INF
var _plans := {}


class Escape:
	var center: Vector2
	var radius: float
	var warning: float
	var impact: float
	var circle: int
	var goal := Vector2.INF
	var via := Vector2.INF
	var cost := INF
	var retry := 0.0
	var leave_at := 0.0
	var arrived := false
	var last := Vector2.INF


func clear() -> void:
	if _cast:
		_cast = null
		_plans.clear()


func forget(actor: Dictionary) -> void:
	_plans.erase(actor.ordinal)


# The boss updates first. Do not react to a future bolt or keep avoiding
# one that has already landed. Lightning circles are disjoint.
static func hazard(strike: Strike, point: Vector2, now: float) -> int:
	if not strike.lightning:
		return 0 if strike.contains(point) else -1
	var storm := strike.lightning
	for i in range(strike.cuts, storm.visible_count(now - strike.started)):
		if storm.contains(point, i):
			return i
	return -1


func _warning(index: int) -> Escape:
	var plan := Escape.new()
	plan.circle = index
	plan.center = _cast.origin
	plan.warning = _cast.started
	if _cast.lightning:
		plan.center = _cast.lightning.centers[index]
		plan.radius = Strike.Lightning.REACH
		plan.impact = _started + _cast.lightning.impacts[index]
		plan.warning = plan.impact - Strike.Lightning.WARN
	elif _cast.leap:
		plan.radius = Strike.Leap.REACH
		plan.impact = _started + Strike.Leap.CONTACT
	elif _cast.flurry:
		plan.radius = Strike.Flurry.REACH
		plan.impact = _started + Strike.Flurry.CONTACT
	else:
		plan.radius = Strike.Visuals.REACH
		plan.impact = _started + Strike.Visuals.CONTACT
	return plan


# Score the length actually walked. A crowded exit is still preferable to
# standing in the attack if the wall leaves no other walkable route.
func _offer(field: Control, actor: Dictionary, plan: Escape, point: Vector2, via: Vector2) -> void:
	var from: Vector2 = actor.at
	var length := from.distance_to(point)
	var start := from
	if via.is_finite():
		start = via
		length = from.distance_to(via) + via.distance_to(point)
	if length >= plan.cost or not field._open_segment(start, point):
		return
	if _cast.fx or _cast.flurry:
		var near := Geometry2D.get_closest_point_to_segment(plan.center, start, point)
		if near.distance_squared_to(plan.center) < minf(33.0 * 33.0, start.distance_squared_to(plan.center) - 0.1):
			return
	var cost := length
	if point.distance_squared_to(field.position_on_map) < SPACE * SPACE:
		cost += SPACE
	for ally: Dictionary in field.party.actors:
		if ally.hp <= 0 or ally.ordinal == actor.ordinal:
			continue
		var other: Escape = _plans.get(ally.ordinal)
		var slot: Vector2 = other.goal if other and other.goal.is_finite() else ally.at
		if point.distance_squared_to(slot) < SPACE * SPACE:
			cost += 44.0
	if cost < plan.cost:
		plan.goal = point
		plan.via = via
		plan.cost = cost


# Project onto the two edges of the open rear quarter. Leave enough room
# for the knight's feet, and step several pixels beyond the inclusive edge.
func _rear(field: Control, actor: Dictionary, plan: Escape, via: Vector2) -> void:
	var start: Vector2 = via if via.is_finite() else actor.at
	for side in [-1, 1]:
		var edge := _cast.direction.rotated(side * Strike.Visuals.HALF_ANGLE)
		var along := maxf(45.0, (start - plan.center).dot(edge))
		var point := plan.center + edge * along + edge.rotated(side * PI * 0.5) * 10.0
		_offer(field, actor, plan, point, via)
		if along < 120.0 and plan.cost > start.distance_to(point) + 24.0:
			_offer(field, actor, plan, point + edge * 38.0, via)


# Intersect a ray with the exit ring. Near scenery try a tighter margin
# before abandoning a direction. Each segment must clear the full footprint.
func _rays(field: Control, actor: Dictionary, plan: Escape, via: Vector2) -> void:
	var start: Vector2 = via if via.is_finite() else actor.at
	var offset := start - plan.center
	var axis := offset.normalized() if not offset.is_zero_approx() else _cast.direction
	var padding := 5.0 if _cast.lightning else 12.0
	var shortest := plan.radius + padding - offset.length() + start.distance_to(actor.at)
	if _cast.fx:
		_rear(field, actor, plan, via)
	for turn: int in TURNS:
		if plan.cost <= shortest + 0.01 or (via.is_finite() and absi(turn) > 4):
			break
		var heading := axis.rotated(turn * PI / 8.0)
		var dot := offset.dot(heading)
		for margin: float in [padding, 2.0]:
			var radius := plan.radius + margin
			var length := sqrt(maxf(0.0, radius * radius - offset.length_squared() + dot * dot)) - dot
			var point := start + heading * length
			var old := plan.cost
			_offer(field, actor, plan, point, via)
			if plan.cost < old or length - padding >= plan.cost:
				break


func _choose(field: Control, actor: Dictionary, plan: Escape) -> void:
	var from: Vector2 = actor.at
	plan.last = from
	plan.cost = INF
	plan.goal = Vector2.INF
	plan.via = Vector2.INF
	_rays(field, actor, plan, Vector2.INF)
	var axis := plan.center.direction_to(from)
	# Only try a short bend around a brazier if the straight exits are
	# obstructed or would miss the hit. No grid searches on warning frames.
	var speed: float = actor.combat.walkSpeed
	if not _cast.lightning and plan.cost > maxf(0.0, plan.impact - field.clock) * speed:
		for side: int in [-1, 1]:
			for angle: float in [0.25, 0.5]:
				var via := from + axis.rotated(side * angle * PI) * 52.0
				if field._open_segment(from, via) and _cast.contains(via):
					_rays(field, actor, plan, via)
	plan.retry = field.clock + 0.20


# Share the actual escape route (including a detour) with the shield decision.
func escape_seconds(actor: Dictionary, strike: Strike) -> float:
	var plan: Escape = _plans.get(actor.ordinal)
	if not plan or _cast != strike or _started != strike.started or not plan.goal.is_finite():
		return INF
	return _remaining(actor, plan) / maxf(1.0, actor.combat.walkSpeed)


func _remaining(actor: Dictionary, plan: Escape) -> float:
	if plan.via.is_finite():
		return actor.at.distance_to(plan.via) + plan.via.distance_to(plan.goal)
	return actor.at.distance_to(plan.goal)


# Return true when walking takes over. A fighter who has already spent SP
# still gets the damaging part of that swing, but need not wait out recovery.
func retreat(field: Control, actor: Dictionary, strike: Strike, delta: float) -> bool:
	if not strike.active() or strike.released:
		return false
	if _cast != strike or _started != strike.started:
		_plans.clear()
		_cast = strike
		_started = strike.started
	var index := hazard(strike, actor.at, field.clock)
	var plan: Escape = _plans.get(actor.ordinal)
	if index < 0:
		if not plan:
			return false
		if strike.lightning and plan.circle < strike.cuts:
			forget(actor)
			return false
		# Finish the small safety margin once. Never alternate between
		# the escape point and the original combat station.
		if not plan.arrived and plan.goal.is_finite() and not plan.via.is_finite() \
				and actor.at.distance_to(plan.goal) <= 16.0 and field._open_segment(actor.at, plan.goal):
			_walk(field, actor, plan, delta)
			return true
		plan.arrived = true
		return false
	if not plan or plan.circle != index or plan.arrived:
		plan = _warning(index)
		_plans[actor.ordinal] = plan
		_choose(field, actor, plan)
	elif not plan.goal.is_finite():
		if field.clock >= plan.retry:
			_choose(field, actor, plan)
	elif actor.at != plan.last:
		# The arena is static. Only a push or a change in normal
		# combat movement can invalidate an already checked segment.
		plan.last = actor.at
		if not field._open_segment(actor.at, plan.via if plan.via.is_finite() else plan.goal):
			_choose(field, actor, plan)
	var seconds := _remaining(actor, plan) / maxf(1.0, actor.combat.walkSpeed)
	plan.leave_at = plan.impact - seconds - MARGIN
	var reaction := clampf(plan.leave_at, plan.warning + 0.12, plan.warning + REACTION)
	if field.clock + 0.000001 < reaction:
		return false
	if not actor.ranged and actor.melee.active:
		if not actor.melee.contact_finished():
			return false
		actor.melee.cancel()
	actor.route.clear()
	actor.repath_at = 0.0
	if plan.goal.is_finite():
		_walk(field, actor, plan, delta)
	else:
		actor.goal = actor.at
	return true


func _walk(field: Control, actor: Dictionary, plan: Escape, delta: float) -> void:
	var destination := plan.via if plan.via.is_finite() else plan.goal
	actor.goal = destination
	var step: Vector2 = (destination - actor.at).limit_length(actor.combat.walkSpeed * delta)
	actor.at = field._move(actor.at, step)
	plan.last = actor.at
	if actor.at.distance_squared_to(destination) < 0.01:
		plan.arrived = not plan.via.is_finite()
		plan.via = Vector2.INF


# Between seeing a warning and starting to move, don't start an attack
# whose recovery would consume the time still needed to reach safety.
func waiting(actor: Dictionary, now: float, duration: float) -> bool:
	var plan: Escape = _plans.get(actor.ordinal)
	return plan != null and not plan.arrived and now + duration > plan.leave_at


func hold_position(actor: Dictionary, now: float) -> bool:
	var plan: Escape = _plans.get(actor.ordinal)
	if not plan:
		return false
	if not plan.arrived:
		return true
	# Safe melee stations are still usable, including the rear quarter.
	return not actor.has("station") or hazard(_cast, actor.focus.at + actor.station.offset, now) >= 0
