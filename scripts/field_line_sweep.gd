extends RefCounted

# One advancing line per cast. A charge needs room for the character, whereas
# a projectile can cross walk-blocking terrain if there is an open line of sight.
const EPS := 0.0001

var _front := -1.0
var _tracked: Array[Dictionary] = []
var _offsets: Array[Vector2] = []
var hit: Array[Dictionary] = []


# Test the entire ray, not only the endpoint. Never slide sideways at a corner.
static func path_length(field, origin: Vector2, direction: Vector2, maximum: float, walking := false) -> float:
	if direction.is_zero_approx() or maximum <= 0.0:
		return 0.0
	var low := 0.0
	var high := maximum
	var length := high
	for i in 13:
		var point := origin + direction * length
		var open: bool
		if walking:
			open = field._clamp_position(point) == point and field._open_segment(origin, point) and field._passable(point)
		else:
			open = Rect2(Vector2.ZERO, field.world_size).has_point(point) and field._clear_line(origin, point)
		if open:
			if i == 0:
				return length
			low = length
		else:
			high = length
		length = (low + high) * 0.5
	return low


func advance(field, start: Vector2, ray: Vector2, front: float, width: float, walking := false) -> Array[Dictionary]:
	var contacts: Array[Dictionary] = []
	if front <= _front:
		return contacts
	# Enemy movement happens after the player tick. Compare their positions
	# relative to the tip on both frames, so a charging enemy cannot skip it.
	var next_offsets: Array[Vector2] = []
	for i in field.enemies.size():
		var enemy: Dictionary = field.enemies[i]
		var offset: Vector2 = enemy.at - start
		next_offsets.append(offset)
		if enemy.hp <= 0 or field._airborne(enemy) or enemy in hit:
			continue
		var along := offset.dot(ray)
		if along < -EPS or along > front + EPS:
			continue
		# A summon can disappear or be added mid-run. A new enemy has no
		# history and must be in the newly swept strip to count.
		var index: int = i if i < _tracked.size() and is_same(_tracked[i], enemy) else _tracked.find(enemy)
		var previous := _offsets[index] if index >= 0 else offset
		var gap := previous.dot(ray) - _front
		if gap <= EPS:
			continue
		var crossing := previous.lerp(offset, gap / (gap + maxf(0.0, front - along)))
		if absf(crossing.cross(ray)) > width * 0.5 + EPS:
			continue
		if (not walking or field._open_segment(start, enemy.at)) and field._clear_line(start, enemy.at):
			contacts.append(enemy)
	_tracked.assign(field.enemies)
	_offsets = next_offsets
	_front = front
	# A single long frame may include multiple contacts in reverse spawn order.
	if contacts.size() > 1:
		contacts.sort_custom(func(a: Dictionary, b: Dictionary): return ray.dot(a.at) < ray.dot(b.at))
	return contacts
