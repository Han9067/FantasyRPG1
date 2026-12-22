extends RefCounted

# Ground art contains the trail, shadows and exposed roots. The pines are drawn
# independently, anchored on the last opaque row at the centre of the trunk.
const FRAME := Vector2(160, 144)
const SCALE := 2
const CELL := 12
const BUCKET := 144
const FOOT_RADIUS := 10.0
const PATH_CLEARANCE := 4.0

var movement := AStarGrid2D.new()
var trees: Array[Dictionary] = []
var buckets: Dictionary = {}
var canopy := BitMap.new()
var pines: Texture2D = load("res://assets/terrain/forest/pines.png")


func _init(layout: String, world_size: Vector2) -> void:
	canopy.create_from_image_alpha(pines.get_image())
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

	var layouts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/forest.json"))
	# World x, y, atlas frame, trunk radius including foot clearance, shaded.
	for row: Array in layouts[layout]:
		var at := Vector2(row[0], row[1])
		var frame := int(row[2])
		var radius := float(row[3])
		var src := Rect2(Vector2(frame % 8, floori(frame / 8.0)) * FRAME, FRAME)
		var dst := Rect2(at - Vector2(FRAME.x / 2, FRAME.y - 1) * SCALE, FRAME * SCALE)
		var tree := {"at": at, "kind": "tree", "radius": radius, "src": src, "dst": dst,
			"tint": Color.WHITE.darkened(0.09) if row[4] else Color.WHITE}
		trees.append(tree)
		var first := Vector2i((at - Vector2.ONE * radius) / BUCKET)
		var last := Vector2i((at + Vector2.ONE * radius) / BUCKET)
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				buckets.get_or_add(Vector2i(x, y), []).append(tree)
		var center := Vector2i(at / CELL)
		var reach := ceili((radius + PATH_CLEARANCE) / CELL)
		for y in range(center.y - reach, center.y + reach + 1):
			for x in range(center.x - reach, center.x + reach + 1):
				var tile := Vector2i(x, y)
				if movement.is_in_boundsv(tile) and movement.get_point_position(tile).distance_to(at) < radius + PATH_CLEARANCE:
					movement.set_point_solid(tile)


# Sweep the actual trunk circles, even for a dash crossing several path cells.
func clear_segment(from: Vector2, to: Vector2, sight := false) -> bool:
	var first := Vector2i(from.min(to) / BUCKET)
	var last := Vector2i(from.max(to) / BUCKET)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			for tree: Dictionary in buckets.get(Vector2i(x, y), []):
				var radius: float = tree.radius - (FOOT_RADIUS if sight else 0.0)
				var point := from if from == to else Geometry2D.get_closest_point_to_segment(tree.at, from, to)
				if point.distance_squared_to(tree.at) < radius * radius:
					return false
	return true


func draw_tree(canvas: Node2D, tree: Dictionary, actors: PackedVector2Array) -> void:
	var tint: Color = tree.tint
	for feet in actors:
		if feet.y >= tree.at.y or not tree.dst.has_point(feet):
			continue
		# Sample the sprite rather than fading a whole rectangular patch of woods.
		for height in [10, 32, 50]:
			var pixel := Vector2i(tree.src.position + (feet - Vector2(0, height) - tree.dst.position) / SCALE)
			if tree.src.has_point(pixel) and canopy.get_bitv(pixel):
				tint.a = 0.32
				break
		if tint.a < 1.0:
			break
	canvas.draw_texture_rect_region(pines, tree.dst, tree.src, tint)
