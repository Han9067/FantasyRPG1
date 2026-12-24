extends "res://scripts/field_obstacles.gd"

# A mask texel covers 2 x 2 world pixels. The contour is shared with the
# artwork. Feet need a little clearance, route centres need a further margin.
const SCALE := 2
const SIGHT := 85
const WALK := 170
const ROUTE := 255

var mask: PackedByteArray
var size: Vector2i


func _init(layout: String, world_size: Vector2) -> void:
	super(world_size)
	var texture: Texture2D = load("res://assets/terrain/spider_cave/%s_mask.png" % layout)
	var image := texture.get_image()
	image.convert(Image.FORMAT_L8)
	size = image.get_size()
	assert(size * SCALE == Vector2i(world_size))
	mask = image.get_data()
	for y in movement.region.size.y:
		for x in movement.region.size.x:
			var cell := Vector2i(x, y)
			if not _allows(movement.get_point_position(cell), ROUTE):
				movement.set_point_solid(cell)


func _allows(point: Vector2, threshold: int) -> bool:
	var x := floori(point.x / SCALE)
	var y := floori(point.y / SCALE)
	return x >= 0 and y >= 0 and x < size.x and y < size.y and mask[y * size.x + x] >= threshold


func clear_segment(from: Vector2, to: Vector2, sight := false) -> bool:
	var threshold := SIGHT if sight else WALK
	if not _allows(from, threshold) or not _allows(to, threshold):
		return false
	# Check along the whole line, including lunges and fast projectiles.
	var steps := ceili(from.distance_to(to) / SCALE)
	for i in range(1, steps):
		if not _allows(from.lerp(to, float(i) / steps), threshold):
			return false
	return true
