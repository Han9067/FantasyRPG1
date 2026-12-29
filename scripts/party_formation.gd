extends RefCounted

# Arc length along actual player steps, never the weapon/cursor facing.
const Orders := preload("res://scripts/party_orders.gd")
const SAMPLE := 8.0
const STOP := 12.0
const BODY_GAP := 54.0
const FILE_GAP := 76.0
const PET_GAP := 96.0
const PAUSE := 0.45
const DIAMOND := [Vector2(80, -64), Vector2(80, 64), Vector2(146, 0)]

var column := 0.0
var _line: Array[Dictionary] = []
var _points := PackedVector2Array()
var _lengths := PackedFloat64Array()
var _start_direction := Vector2.RIGHT
var _head := Vector2.ZERO
var _distance := 0.0
var _next_probe := 0.0
var _hold_until := -1.0
var _tail := 0.0
var _dirty := false
var _gather := false
var _idle := 0.0
var _compact := false
var _paused := false
var _planned_at := 0.0
var _flanks := false


func place(field: Control, actors: Array[Dictionary], right: bool) -> void:
	_head = field.position_on_map
	_start_direction = Vector2.LEFT if right else Vector2.RIGHT
	_points = PackedVector2Array([_head])
	_lengths = PackedFloat64Array([0.0])
	_distance = 0.0
	_next_probe = 0.0
	_idle = 0.0
	_paused = false
	_hold_until = -1.0
	_flanks = false
	column = 0.0
	_order(actors, field.field_companions)
	var occupied := PackedVector2Array([_head])
	for enemy: Dictionary in field.enemies:
		if enemy.hp > 0:
			occupied.append(enemy.at)
	for item in _line:
		var actor: Dictionary = item.actor
		var home: Vector2 = _head - _start_direction * item.wide.x + _start_direction.rotated(PI / 2) * item.wide.y
		# Near entrances there may be less room behind the player than a full
		# diamond needs. Keep the last row to the sides of the doorway.
		var at := _vacancy(field, _head, _inside(field, home), occupied, true)
		occupied.append(at)
		actor.at = at
		actor.home = at
		actor.goal = at
		actor.route = PackedVector2Array()
		actor.route_goal = at
		actor.repath_at = 0.0
		if actor.has("look"):
			actor.facing = 1 if right else -1
			actor.walking = false
		elif actor.has("animal"):
			actor.animal.facing = -1 if right else 1
		_progress(actor)


func _order(actors: Array[Dictionary], pets: Array[Dictionary]) -> void:
	_line.clear()
	_tail = 0
	var offsets := {"player":Vector2.ZERO}
	for hero in actors:
		if hero.hp > 0:
			var wide: Vector2 = DIAMOND[_line.size()]
			_line.append({"actor":hero, "wide":wide, "file":_tail + FILE_GAP})
			offsets[hero.id] = wide
			_tail += FILE_GAP
	var count := _line.size()
	if count == 1:
		_line[0].wide = Vector2(82, 0)
		offsets[_line[0].actor.id] = _line[0].wide
	# Share both front flanks across owners before assigning second pets.
	# Preserve the ordinary walking column and roster order.
	var ordinal := {}
	var flank_order: Array[Dictionary] = []
	for pet in pets:
		if pet.hp <= 0:
			continue
		var owner: String = pet.get("owner_id", "player")
		var index: int = ordinal.get(owner, 0)
		ordinal[owner] = index + 1
		var offset: Vector2 = offsets.get(owner, Vector2.ZERO)
		var side := -1 if index % 2 == 0 else 1
		var row := floori(index / 2.0)
		var wide := Vector2((176 if count >= 2 else (144 if count else 88)) + row * PET_GAP, side * (92 if count >= 2 else 53))
		if owner != "player":
			wide = offset + Vector2(100 + row * PET_GAP, side * 46)
		elif count == 0 and pets.size() == 1:
			wide.y = 0
		_tail += PET_GAP
		# Alternate sides across owners. Cancel the lateral shift in a bottleneck.
		var item := {"actor":pet, "wide":wide, "file":_tail, "flank":wide, "ordinal":index}
		_line.append(item)
		if (count != 0 or pets.size() != 1) and not (pet.has("humanoid") and pet.humanoid.ranged):
			var pos := flank_order.size()
			while pos > 0 and flank_order[pos - 1].ordinal > index:
				pos -= 1
			flank_order.insert(pos, item)
	for number in flank_order.size():
		var lane := floori(number * 0.5)
		flank_order[number].flank = Vector2(lane * 60, (-1 if number % 2 == 0 else 1) * (66 if number < 2 else 98))
	# A long file used to order its last members beyond the recall radius.
	# Reserve space for the last walking step and the arrival tolerance.
	_compact = _tail > Orders.RECALL
	if _compact:
		var spacing := clampf(floorf((Orders.RECALL - STOP - SAMPLE) / _line.size()), BODY_GAP, FILE_GAP)
		_tail = 0
		for item in _line:
			_tail += spacing
			item.file = _tail
	_dirty = true


# Leave room for fur, weapons and shadows when a row reaches a map edge.
func _inside(field: Control, point: Vector2) -> Vector2:
	return point.clamp(Vector2(54, 68), field.world_size - Vector2(54, 36))


func _open(field: Control, start: Vector2, point: Vector2) -> bool:
	return point == field._clamp_position(point) and field._open_segment(start, point)


func _free(point: Vector2, taken: PackedVector2Array, gap := BODY_GAP) -> bool:
	for other in taken:
		if point.distance_squared_to(other) < gap * gap:
			return false
	return true


func _vacancy(field: Control, from: Vector2, target: Vector2, taken: PackedVector2Array, spawn := false) -> Vector2:
	if _free(target, taken) and _open(field, from, target):
		return target
	# Try the nearby footpath before reserving another row. Never search across
	# a wall. More rings are allowed on arrival for large collections of pets.
	if not spawn and _free(from, taken) and field._passable(from):
		return from
	var rings := maxi(6, ceili(sqrt(taken.size()) * 2.0)) if spawn else 3
	for radius in range(1, rings + 1):
		var steps := 8 * radius
		for i in steps:
			var p := target + Vector2.RIGHT.rotated(i * TAU / steps) * (BODY_GAP + 2) * radius
			if p == _inside(field, p) and _free(p, taken) and _open(field, from, p):
				return p
	# An extremely small walkable region may not fit the preferred spacing.
	return from


func _sample(behind: float) -> Vector2:
	if behind <= 0:
		return _head
	var d := _distance - behind
	if d <= _lengths[0]:
		return _points[0] + _start_direction * (d - _lengths[0])
	var n := _lengths.bsearch(d)
	var end := _head if n == _points.size() else _points[n]
	var length := _distance if n == _points.size() else _lengths[n]
	return _points[n - 1].lerp(end, (d - _lengths[n - 1]) / (length - _lengths[n - 1]))


func _record(at: Vector2) -> void:
	_distance += at.distance_to(_head)
	_head = at
	if _distance - _lengths[-1] >= SAMPLE:
		_points.append(at)
		_lengths.append(_distance)
		# Discard in batches, keeping enough path for recovery and the tail.
		if _lengths.size() > 32 and _distance - _lengths[16] > _tail + 512:
			_points = _points.slice(16)
			_lengths = _lengths.slice(16)


func _bottleneck(field: Control, direction: Vector2) -> bool:
	var side := direction.rotated(PI / 2)
	for ahead in [0.0, 96.0]:
		var p: Vector2 = _head + direction * ahead
		if ahead > 0 and not _open(field, _head, p):
			continue
		if not _open(field, p, p + side * 134.0) and not _open(field, p, p - side * 134.0):
			return true
	return false


# Reuse the trail for a stationary queue. Fold into two lanes only
# where both shoulders are walkable, including the space between them.
func _park(field: Control) -> bool:
	var taken := PackedVector2Array([_head])
	for row in _line.size():
		var back := (row + 1) * minf(60.0, _tail / _line.size())
		var center := _sample(back)
		if not field._passable(center) or _inside(field, center) != center:
			continue
		var across := _sample(back + 22).direction_to(_sample(back - 22)).orthogonal() * 32.0
		var left := center + across
		var right := center - across
		if (not across.is_zero_approx() and _free(left, taken) and _free(right, taken)
				and left == field._clamp_position(left) and _open(field, left, right)):
			taken.append(left)
			taken.append(right)
		elif _free(center, taken, BODY_GAP - 1):
			taken.append(center)
		if taken.size() > _line.size():
			for i in _line.size():
				_line[i].actor.goal = taken[i + 1]
			return true
	return false


func _targets(field: Control) -> void:
	_planned_at = _distance
	_dirty = false
	if _paused and _park(field):
		return
	var taken := PackedVector2Array([_head])
	for item in _line:
		var actor: Dictionary = item.actor
		# The end of a long file can be almost 1,000 px away. During a
		# rally or fight it must not be ordered to return beyond recall range.
		# Keep the leading ranks in file and fit the rear into nearby vacancies.
		var blend := column
		if _paused or (_gather and item.file > Orders.RANGED - FILE_GAP):
			blend = 0.0
		var wide: Vector2 = item.wide
		if _flanks and item.has("flank") and not actor.get("retreating", false):
			wide = item.flank
		var back := lerpf(wide.x, item.file, blend)
		var center := _sample(back)
		# At a narrow entrance, keep the back row in its spawn lane
		# until the leader has left enough trail for its slot.
		if _compact and blend > 0 and not _gather and back > _distance + 64 and actor.has("home"):
			actor.goal = actor.home
			taken.append(actor.goal)
			continue
		var anchor: Vector2 = _inside(field, center)
		if not field._passable(anchor):
			anchor = _head
		var at := anchor
		var open := true
		if blend < 1.0 and wide.y != 0:
			var normal := _sample(back + 22).direction_to(_sample(back - 22)).rotated(PI / 2)
			var offset: Vector2 = normal * wide.y * (1.0 - blend)
			at = _inside(field, anchor + offset)
			open = _open(field, anchor, at)
			if not open:
				at = _inside(field, anchor + offset * 0.5)
		# Adjacent samples on a bend have a shorter chord than their
		# trail distance. Do not send every other actor to a side wall.
		var gap := 38.0 if _compact and blend == 1.0 else BODY_GAP
		actor.goal = at if open and _free(at, taken, gap) else _vacancy(field, anchor, at, taken)
		taken.append(actor.goal)


func advance(field: Control, actors: Array[Dictionary], delta: float) -> void:
	# Taming and defeats can change the order mid-floor. Rebuild only when needed.
	var i := 0
	var changed := false
	for group: Array in [actors, field.field_companions]:
		for actor: Dictionary in group:
			if actor.hp <= 0:
				continue
			if i >= _line.size() or not is_same(actor, _line[i].actor):
				changed = true
				break
			i += 1
	if changed or i != _line.size():
		_order(actors, field.field_companions)
	var at: Vector2 = field.position_on_map
	var moved := not at.is_equal_approx(_head)
	if moved:
		_record(at)
	if _line.size() > 1 and field.navigation and _distance >= _next_probe:
		_next_probe = _distance + 16.0
		if _bottleneck(field, _sample(36).direction_to(at)):
			_hold_until = _distance + _tail
	var was := column
	column = move_toward(column, 1.0 if _distance <= _hold_until else 0.0, delta / 1.8)
	_idle = 0.0 if moved else _idle + delta
	# Distance alone never releases the tail if the leader stops at a door.
	var paused: bool = (_compact and column > 0.0 and _idle >= PAUSE
			and field.party.orders.command == Orders.Command.AUTO and field.party.orders.threats.is_empty())
	var gather: bool = paused or (_tail > Orders.RANGED - FILE_GAP and (field.party.orders.rally or not field.party.orders.threats.is_empty()))
	var flanks: bool = not field.field_companions.is_empty() and field.party.orders.prepare_flanks() and column < 0.15
	# Record every step, but followers need a new destination only once
	# per trail sample. Refresh immediately on a stop, a command or a turn
	# into combat so a stale walking target cannot override a recall.
	var refresh := moved or was != column or _distance != _planned_at
	if paused and _paused:
		refresh = false
	elif _compact and moved and not gather and not flanks:
		refresh = _distance - _planned_at >= SAMPLE
	if refresh or _dirty or gather != _gather or flanks != _flanks or paused != _paused:
		_paused = paused
		_flanks = flanks
		_gather = gather
		_targets(field)


static func speed_factor(distance: float) -> float:
	if distance > 300: return 1.6
	if distance > 160: return 1.4
	if distance > 80: return 1.2
	return 1.0


func _progress(actor: Dictionary) -> void:
	actor.progress_at = actor.at
	actor.blocked_time = 0.0


func _rejoin(field: Control, actor: Dictionary) -> bool:
	# Rescue is strictly off camera and out of combat, including attacks that
	# have not done damage yet. Do not jump a follower through a visible wall.
	if field.clock - actor.get("last_combat", -INF) < 4 or field.clock - field.last_combat < 4 or field.clock - field.last_attack < 2:
		return false
	var visible := Rect2(field.camera, field.size / field.CAMERA_ZOOM).grow(96)
	if visible.has_point(actor.at) or actor.has("strike") or actor.get("stun_until", 0.0) > field.clock:
		return false
	var reserved := PackedVector2Array([_head])
	for other in _line:
		if not is_same(actor, other.actor):
			reserved.append(other.actor.at)
	var dest := _vacancy(field, _head, _inside(field, _sample(90)), reserved, true)
	if dest == _head:
		return false
	for enemy: Dictionary in field.enemies:
		if enemy.hp > 0 and (enemy.at.distance_to(actor.at) < 360 or enemy.at.distance_to(dest) < 360 or enemy.behavior == field.Behavior.CHASE):
			return false
	actor.at = dest
	actor.route.clear()
	_progress(actor)
	return true


func _recover_path(field: Control, actor: Dictionary, delta: float) -> Vector2:
	if not actor.has("progress_at") or actor.at.distance_squared_to(actor.progress_at) > 64.0:
		_progress(actor)
	var elapsed: float = actor.blocked_time
	actor.blocked_time += delta
	if elapsed < 1 and actor.blocked_time >= 1:
		actor.route.clear()
		actor.repath_at = 0.0
	if actor.blocked_time >= 5 and field.clock >= actor.get("rescue_check", 0.0):
		actor.rescue_check = field.clock + 0.5
		if _rejoin(field, actor):
			return actor.at
	if actor.blocked_time >= 3:
		for i in range(_points.size() - 1, -1, -1):
			var point := _points[i]
			if actor.at.distance_to(point) > STOP and _open(field, actor.at, point):
				return point
		return _head
	return actor.goal


static func return_factor(distance: float) -> float:
	if distance >= 512: return 1.6
	if distance > 384: return 1.45
	if distance > 256: return 1.3
	if distance > 160: return 1.15
	return 1.0


func follow(field: Control, actor: Dictionary, walk_speed: float, delta: float, fighting := false) -> void:
	var distance: float = actor.at.distance_to(actor.goal)
	var returning: bool = actor.get("order") in [Orders.State.WITHDRAW, Orders.State.REGROUP]
	# When a long file runs out of corridor, let the tail rest beside the
	# queue. The very next player step gives everyone a fresh destination.
	if _idle >= 0.6 and distance <= 160 and (distance <= STOP or actor.get("blocked_time", 0.0) >= 0.6):
		var clear: bool = actor.at.distance_squared_to(_head) >= 46 * 46
		for item in _line:
			if is_same(item.actor, actor):
				break
			if actor.at.distance_squared_to(item.actor.at) < 42 * 42:
				clear = false
				break
		if clear and (distance <= STOP or _open(field, actor.at, actor.goal)):
			if distance > STOP:
				actor.goal = actor.at
			_progress(actor)
			return
	if distance > STOP:
		var destination := _recover_path(field, actor, delta)
		# Catch-up is free formation movement. It must never boost combat movement.
		var speed := walk_speed if fighting else walk_speed * (1.5 if field.running else 1.0) * speed_factor(distance)
		if returning:
			speed = walk_speed * (1.5 if field.running else 1.0) * return_factor(actor.at.distance_to(_head))
		elif not fighting and _compact and column > 0.5 and not _gather and distance > 24:
			speed = maxf(speed, walk_speed * (1.5 if field.running else 1.0) * 1.2)
		field._pursue_point(actor, destination, speed * delta)
	else:
		_progress(actor)
	yield_space(field, actor)


func yield_space(field: Control, actor: Dictionary) -> void:
	# Yield to the player first, then those ahead. Use the same collision
	# checks as walking and never displace the player.
	_yield_to(field, actor, _head, BODY_GAP)
	for item in _line:
		if is_same(item.actor, actor):
			break
		var gap := 60.0 if actor.has("animal") else 46.0
		if _compact and column > 0.9 and (not _gather or _paused):
			gap = minf(gap, BODY_GAP)
		_yield_to(field, actor, item.actor.at, gap)


func _yield_to(field: Control, actor: Dictionary, other: Vector2, gap: float) -> void:
	var away: Vector2 = actor.at - other
	if away.length_squared() >= gap * gap:
		return
	var push := away.normalized() if not away.is_zero_approx() else Vector2.DOWN
	var step := push * minf(6.0, gap - away.length())
	var course: Vector2 = actor.goal - actor.at
	if course.dot(push) < 0:
		var side := push.orthogonal()
		step += side * (3.0 if side.dot(course) >= 0 else -3.0)
	actor.at = field._move(actor.at, step)
