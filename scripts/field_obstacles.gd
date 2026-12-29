extends RefCounted

# One pathfinding grid and spatial index for solid field props and tree trunks.
const CELL := 12
const BUCKET := 144
const EMPTY: Array = []
const FOOT_RADIUS := 10.0
const PATH_CLEARANCE := 4.0

var movement := AStarGrid2D.new()
var buckets: Dictionary = {}


func _init(world_size: Vector2) -> void:
	movement.region = Rect2i(Vector2i.ZERO, Vector2i(world_size / CELL))
	movement.cell_size = Vector2.ONE * CELL
	movement.offset = movement.cell_size / 2
	movement.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	movement.update()
	# No route should rely on a waypoint beyond the field's 24 px movement limit.
	var size := movement.region.size
	for inset in 2:
		for x in size.x:
			movement.set_point_solid(Vector2i(x, inset))
			movement.set_point_solid(Vector2i(x, size.y - 1 - inset))
		for y in size.y:
			movement.set_point_solid(Vector2i(inset, y))
			movement.set_point_solid(Vector2i(size.x - 1 - inset, y))


func add_obstacle(at: Vector2, radius: float) -> void:
	var obstacle := {"at": at, "radius": radius}
	var first := Vector2i((at - Vector2.ONE * radius) / BUCKET)
	var last := Vector2i((at + Vector2.ONE * radius) / BUCKET)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			buckets.get_or_add(Vector2i(x, y), []).append(obstacle)
	var center := Vector2i(at / CELL)
	var reach := ceili((radius + PATH_CLEARANCE) / CELL)
	for y in range(center.y - reach, center.y + reach + 1):
		for x in range(center.x - reach, center.x + reach + 1):
			var tile := Vector2i(x, y)
			if movement.is_in_boundsv(tile) and movement.get_point_position(tile).distance_to(at) < radius + PATH_CLEARANCE:
				movement.set_point_solid(tile)


# Test the entire segment so fast movement cannot skip an obstacle.
func clear_segment(from: Vector2, to: Vector2, sight := false) -> bool:
	var first := Vector2i(from.min(to) / BUCKET)
	var last := Vector2i(from.max(to) / BUCKET)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			for obstacle: Dictionary in buckets.get(Vector2i(x, y), EMPTY):
				var radius: float = obstacle.radius - (FOOT_RADIUS if sight else 0.0)
				var point := from if from == to else Geometry2D.get_closest_point_to_segment(obstacle.at, from, to)
				if point.distance_squared_to(obstacle.at) < radius * radius:
					return false
	return true
