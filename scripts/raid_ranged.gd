extends "res://scripts/party_ranged.gd"

# A raid volunteer can be on the far side of the arena from the player.
# Keep the ordinary weapon timing, but plan moves relative to the knight.
const DeathStrike := preload("res://scripts/field_death_strike.gd")
const FLIGHT := 320.0
const RECOVER := 0.45
const SETTLE := 0.085
const SPACING := 64.0
const LAUNCH := Vector2.UP * 20
const LANES := [0, 15, -15, 30, -30, 45, -45, 65, -65, 90, -90, 120, -120, 150, -150, 180]
var targeted_danger: float
var _settle_until := 0.0
var _side := 1.0
var _heading := Vector2.ZERO
var _last_origin := Vector2.INF
var _last_feet: Vector2
var _last_aim: Vector2
var _visible := false


func _init(actor: Dictionary) -> void:
	super(actor)
	targeted_danger = 184.0 if bow else 208.0
	safe = 240.0 if bow else 272.0
	_side = 1.0 if bow else -1.0


func cancel() -> void:
	super()
	_review_at = 0.0


func _clear_shot(field: Control, point: Vector2, enemy: Dictionary) -> bool:
	# Each shooter belongs to one static arena. Check both rays again on
	# any movement, including a leap that only changes the visual target.
	var feet: Vector2 = enemy.at
	var aim: Vector2 = field.company.aim_point
	if point != _last_origin or feet != _last_feet or aim != _last_aim:
		_last_origin = point
		_last_feet = feet
		_last_aim = aim
		_visible = field._clear_line(point, feet) and field._clear_line(point + LAUNCH, aim)
	return _visible


func _free(field: Control, actor: Dictionary, point: Vector2) -> bool:
	if point.distance_squared_to(field.position_on_map) < 44 * 44:
		return false
	for ally: Dictionary in field.party.actors:
		if is_same(ally, actor) or ally.hp <= 0:
			continue
		if point.distance_squared_to(ally.at) < 44 * 44:
			return false
		if ally.ranged and ally.has("focus") and point.distance_squared_to(ally.shooter.reserved) < SPACING * SPACING:
			return false
	return true


# Nearby shooters split to opposite sides of their shared line of retreat.
# Pick a side from actual positions so the result also works facing west.
func _split(field: Control, actor: Dictionary, away: Vector2) -> bool:
	var nearest := 112.0 * 112.0
	var other := {}
	for ally: Dictionary in field.party.actors:
		if is_same(actor, ally) or not ally.ranged or ally.hp <= 0:
			continue
		var d: float = actor.at.distance_squared_to(ally.at)
		if d < nearest:
			other = ally
			nearest = d
	if other.is_empty():
		return false
	var cross := away.cross(actor.at - other.at)
	_side = signf(cross) if absf(cross) > 1 else (1.0 if actor.ordinal > other.ordinal else -1.0)
	return true


func _escape(field: Control, actor: Dictionary, enemy: Dictionary, gap: float) -> void:
	var away: Vector2 = enemy.at.direction_to(actor.at)
	if away.is_zero_approx():
		away = Vector2.RIGHT
	var split := _split(field, actor, away)
	var length := minf(STEP, _remaining)
	var fallback := Vector2.INF
	_review_at = field.clock + REVIEW
	# Prefer a clear firing line, but allow an escape behind cover. Each
	# short segment must be passable and must increase the gap to the boss.
	# A rotating sightline should not make someone zigzag along a flat wall.
	# Keep the last tangent while directly backing up is still blocked.
	var diagonal := away.rotated(PI * 0.25 * _side)
	var lateral := away.rotated(PI * 0.5 * _side)
	var directions: Array = [diagonal, away] if split else [away, _heading, diagonal]
	directions.append(away.rotated(-PI * 0.25 * _side))
	directions.append(lateral)
	directions.append(-lateral)
	for direction: Vector2 in directions:
		if direction.is_zero_approx() or direction.dot(away) < -0.01:
			continue
		var point: Vector2 = actor.at + direction * length
		if point.distance_to(enemy.at) <= gap + 0.1 or not field._open_segment(actor.at, point) or not _free(field, actor, point):
			continue
		if _clear_shot(field, point, enemy):
			_heading = direction
			reserved = point
			return
		if not fallback.is_finite():
			fallback = point
	reserved = fallback
	if reserved.is_finite():
		_heading = actor.at.direction_to(reserved)


func _retreat(field: Control, actor: Dictionary, enemy: Dictionary, gap: float, delta: float) -> bool:
	var marked: bool = field.Threat.current(enemy) == actor.id
	var threat := targeted_danger if marked else danger
	var clear_at := preferred if marked else safe
	var skill = enemy.get("technique")
	if skill is DeathStrike and skill.active() and not skill.released:
		var evasion = field.company.front.evasion
		if evasion.retreat(field, actor, skill, delta) or evasion.waiting(actor, field.clock, DRAW_TIME - charge):
			cancel()
			_settle_until = field.clock + SETTLE
			return true
		if evasion.hold_position(actor, field.clock):
			if retreating:
				cancel()
			return false
		# Ignore the airborne knight's shadow while the landing point is locked.
		if skill.leap:
			if retreating:
				cancel()
			return false
	if not retreating:
		if field.clock < _retreat_after or gap > threat:
			return false
		cancel()
		actor.route.clear()
		actor.repath_at = 0.0
		_remaining = FLIGHT
		_heading = Vector2.ZERO
		retreating = true
	if gap >= clear_at or _remaining < 0.5:
		cancel()
		_retreat_after = field.clock + RECOVER
		return false
	if field.clock >= _review_at or actor.at.distance_squared_to(reserved) < 1:
		_escape(field, actor, enemy, gap)
	if not reserved.is_finite():
		cancel()
		_retreat_after = field.clock + RECOVER
		return false
	actor.goal = reserved
	var before: Vector2 = actor.at
	var step := minf(_remaining, actor.combat.walkSpeed * delta)
	actor.at = field._move(before, (reserved - before).limit_length(step))
	_remaining -= before.distance_to(actor.at)
	_settle_until = field.clock + SETTLE
	return true


# Sample a small fan on the firing ring. A reachable point with a direct
# approach wins over a shorter detour. Only the chosen path may request A*.
func _lane(field: Control, actor: Dictionary, enemy: Dictionary, gap: float) -> Vector2:
	var away: Vector2 = enemy.at.direction_to(actor.at)
	if away.is_zero_approx():
		away = Vector2.RIGHT
	var radius := clampf(gap, safe, preferred - 16.0)
	var detour := Vector2.INF
	for angle: int in LANES:
		var point: Vector2 = enemy.at + away.rotated(deg_to_rad(angle) * _side) * radius
		if not field._passable(point) or not _clear_shot(field, point, enemy) or not _free(field, actor, point):
			continue
		if field._open_segment(actor.at, point):
			return point
		if not detour.is_finite():
			detour = point
	return detour


func _approach(field: Control, actor: Dictionary, enemy: Dictionary, gap: float, delta: float) -> void:
	aiming = false
	charge = 0.0
	if field.clock >= _review_at and field.clock >= actor.review_at:
		_review_at = field.clock + REVIEW
		if not reserved.is_finite() or reserved.distance_to(enemy.at) > preferred or reserved.distance_to(enemy.at) < safe \
				or not _clear_shot(field, reserved, enemy) or not _free(field, actor, reserved):
			reserved = _lane(field, actor, enemy, gap)
	if not reserved.is_finite():
		actor.goal = actor.at
		return
	actor.goal = reserved
	var before: Vector2 = actor.at
	field._pursue_point(actor, reserved, actor.combat.walkSpeed * delta)
	if not actor.at.is_equal_approx(before):
		_settle_until = field.clock + SETTLE


func advance(field: Control, actor: Dictionary, delta: float) -> void:
	var enemy: Dictionary = actor.focus
	if not field.party.orders.can_hit(enemy, field.clock):
		cancel()
		return
	var gap: float = actor.at.distance_to(enemy.at)
	if not actor.raid_hold and _retreat(field, actor, enemy, gap, delta):
		return
	if gap > (600.0 if actor.raid_hold else preferred) or not _clear_shot(field, actor.at, enemy):
		if actor.raid_hold:
			cancel()
		else:
			_approach(field, actor, enemy, gap, delta)
		return
	actor.goal = actor.at
	actor.route.clear()
	actor.repath_at = 0.0
	reserved = Vector2.INF
	if field.clock >= _settle_until:
		_fire(field, actor, delta, actor.at + LAUNCH, field.company.aim_point)
