extends "res://scripts/field_obstacles.gd"

# Blue seal chamber (B3), in world pixels. One background pixel spans 2 px.
const SIZE := Vector2(2304, 1280)
const BOSS := Vector2(1152, 404)
const SOUTH := 1196.0
const DAIS := Rect2(868, 164, 568, 92)


func _init() -> void:
	super(SIZE)
	var margin := FOOT_RADIUS + PATH_CLEARANCE
	var stair_clearance := DAIS.grow(margin)
	for y in movement.region.size.y:
		for x in movement.region.size.x:
			var cell := Vector2i(x, y)
			var p := movement.get_point_position(cell)
			if not _inside(p, margin) or stair_clearance.has_point(p):
				movement.set_point_solid(cell)
	# Only solid bases block movement. Flames, the floor seal and rubble do not.
	for side in [-1, 1]:
		for base in [Vector2(302, 254), Vector2(860, 420), Vector2(1004, 620), Vector2(860, 870)]:
			add_obstacle(Vector2(BOSS.x + side * base.x, base.y - 8), 26.0 + FOOT_RADIUS)
		add_obstacle(Vector2(BOSS.x + side * 262, SOUTH - 10), 18.0 + FOOT_RADIUS)


# Convex outline of the two bevels on each corner. The south passage is
# painted beyond this footprint, so even a long dash stops at its mouth.
static func _inside(at: Vector2, margin: float) -> bool:
	var dx := absf(at.x - BOSS.x) + margin
	if dx > 1058.0:
		return false
	var top := 164.0 + maxf(dx - 530, 0) * 0.36 + maxf(dx - 844, 0) * 0.56
	var bottom := SOUTH - maxf(dx - 520, 0) * 0.38 - maxf(dx - 832, 0) * 0.62
	return at.y >= top + margin and at.y < bottom - margin


func clear_segment(from: Vector2, to: Vector2, sight := false) -> bool:
	var margin := 0.0 if sight else FOOT_RADIUS
	if not _inside(from, margin) or not _inside(to, margin):
		return false
	# The stair and both statues form one ledge against the north wall.
	# Clip to its lower edge before checking the horizontal span of the path.
	var edge := DAIS.end.y + margin
	if minf(from.y, to.y) < edge:
		var upper := from if from.y <= to.y else to
		var lower := to if from.y <= to.y else from
		if lower.y > edge:
			lower = upper.lerp(lower, (edge - upper.y) / (lower.y - upper.y))
		if maxf(upper.x, lower.x) >= DAIS.position.x - margin and minf(upper.x, lower.x) < DAIS.end.x + margin:
			return false
	return super.clear_segment(from, to, sight)


# Index zero is the player. Keep the front row centred and use three rows
# for larger parties so the wings stay clear of the torches and combat log.
static func formation(count: int) -> PackedVector2Array:
	var slots := PackedVector2Array()
	var center_out := [0, -1, 1, -2, 2, -3, 3]
	if count == 16:
		for i in center_out:
			slots.append(Vector2(BOSS.x + 120 * i, 894 + 6 * i * i))
		for i in range(-4, 5):
			slots.append(Vector2(BOSS.x + 114 * i, 1004 + 4 * i * i))
		return slots
	var front := 5 if count < 20 else 7
	for i in center_out.slice(0, front):
		slots.append(Vector2(BOSS.x + 110 * i, 860 + 4 * absi(i)))
	var middle := ceili((count - front) * 0.5)
	for row in 2:
		var n := middle if row == 0 else count - front - middle
		for i in n:
			var offset := (i - (n - 1) * 0.5) * (116 if row == 0 else 120)
			slots.append(Vector2(BOSS.x + offset, 964 + row * 100))
	return slots
