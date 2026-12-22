extends "res://scripts/field_obstacles.gd"

# Ground art contains the trail, shadows and exposed roots. The pines are drawn
# independently, anchored on the last opaque row at the centre of the trunk.
const FRAME := Vector2(160, 144)
const SCALE := 2

var trees: Array[Dictionary] = []
var canopy := BitMap.new()
var pines: Texture2D = load("res://assets/terrain/forest/pines.png")


func _init(layout: String, world_size: Vector2) -> void:
	super(world_size)
	canopy.create_from_image_alpha(pines.get_image())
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
		add_obstacle(at, radius)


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
