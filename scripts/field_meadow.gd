extends RefCounted

# The map file stores tile rows, patch centres, trail heights and independent
# props in native pixels. Composite the ground once, never during camera pans.
const ATLAS := preload("res://assets/terrain/meadow/Tiles.png")
const PROPS := {
	"Bush": preload("res://assets/terrain/meadow/Bush.png"),
	"BerryBush": preload("res://assets/terrain/meadow/BerryBush.png"),
	"Mushrooms": preload("res://assets/terrain/meadow/Mushrooms.png"),
}
const TILE := 32
const SCALE := 2
const OCCLUDED_ALPHA := 0.32

var foliage_masks: Dictionary = {}

var ground: ImageTexture
var tiles := PackedByteArray()
var bushes: Array[Dictionary] = []
var mushrooms: Array[Dictionary] = []


static func layouts_for(region_id: String) -> Array:
	var layouts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/meadows.json"))
	return layouts.get(region_id, [])


func _init(layout: Dictionary, world_size: Vector2, arena: bool) -> void:
	var surface := Image.create(int(world_size.x / SCALE), int(world_size.y / SCALE), false, Image.FORMAT_RGBA8)
	var atlas := ATLAS.get_image()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(layout.seed)
	# Shift a repeating tile's details without wrapping in pixels from neighbours.
	for y in layout.rows.size():
		var row: String = layout.rows[y]
		for x in row.length():
			var id := row.unicode_at(x) - 48
			tiles.append(id)
			var limit := 10 if id < 2 else (3 if id == 9 else 5)
			var offset := Vector2i(rng.randi_range(-limit, limit), rng.randi_range(-limit, limit))
			var cell := Rect2i(Vector2i(x, y) * TILE, Vector2i.ONE * TILE)
			for u in (1 if offset.x == 0 else 2):
				for v in (1 if offset.y == 0 else 2):
					var corner := cell.position + offset - Vector2i(u, v) * offset.sign() * TILE
					var part := cell.intersection(Rect2i(corner, cell.size))
					if part.has_area():
						var source := part.position - corner + Vector2i(id * TILE, 0)
						surface.blit_rect(atlas, Rect2i(source, part.size), part.position)

	for patch: Array in layout.patches:
		_patch(surface, atlas, int(patch[0]), Vector2i(patch[1], patch[2]), int(patch[3]))
	for row: Array in layout.props:
		var kind: String = row[0]
		var anchor := Vector2i(row[1], row[2])
		var art: Texture2D = PROPS[kind]
		var size := art.get_size() * SCALE
		var at := Vector2(anchor * SCALE)
		var dst := Rect2(at - Vector2(size.x / 2, size.y * 0.77).round(), size)
		var prop := {"kind": kind, "at": at, "dst": dst, "flip": row[3]}
		if kind == "Mushrooms":
			mushrooms.append(prop)
		else:
			if not foliage_masks.has(kind):
				var mask := BitMap.new()
				mask.create_from_image_alpha(art.get_image(), 0.5)
				foliage_masks[kind] = mask
			bushes.append(prop)
		_patch(surface, atlas, 11, anchor, 1)
	_trail(surface, atlas, layout.trail, int(layout.width), arena)
	ground = ImageTexture.create_from_image(surface)


func _patch(surface: Image, atlas: Image, id: int, at: Vector2i, count: int) -> void:
	var src := Rect2i(id * TILE, 0, TILE, TILE)
	var spacing := 22 if id <= 11 else 17
	for i in count:
		var center := at + Vector2i(spacing * i - (count - 1) * spacing / 2, (at.x + 7 * i) % 13 - 6)
		surface.blend_rect(atlas, src, center - Vector2i(16, 16))


func _trail(surface: Image, atlas: Image, heights: Array, width: int, arena: bool) -> void:
	# Follow adjacent heights with continuous dirt and feathered grass edges.
	var dirt := atlas.get_region(Rect2i(14 * TILE, 0, TILE, TILE))
	var edge := atlas.get_region(Rect2i(15 * TILE, 0, TILE, 8))
	var bottom := edge.duplicate() as Image
	bottom.flip_y()
	var length := surface.get_width()
	if arena:
		length /= 3
	for x in length:
		var i := x / TILE
		var t := float(x % TILE) / TILE
		var y := roundi(lerpf(heights[i], heights[i + 1], t))
		var half := width + roundi(1.8 * sin(x * 0.057) + sin(x * 0.27))
		if arena:
			half = roundi(half * smoothstep(0, 90, length - x))
			if half <= 0:
				break
		var top := y - half + roundi(sin(x * 0.41))
		var end := y + half + roundi(sin(x * 0.63))
		var col := x % TILE
		surface.blend_rect(edge, Rect2i(col, 0, 1, 8), Vector2i(x, top - 8))
		surface.blend_rect(bottom, Rect2i(col, 0, 1, 8), Vector2i(x, end))
		var pos := top
		while pos < end:
			var span := mini(TILE - pos % TILE, end - pos)
			surface.blit_rect(dirt, Rect2i(col, pos % TILE, 1, span), Vector2i(x, pos))
			pos += span


func draw_mushrooms(canvas: Node2D, visible_area: Rect2) -> void:
	for prop in mushrooms:
		if visible_area.intersects(prop.dst):
			draw_prop(canvas, prop)


# Bodies are added in paint order, so only those behind this bush can fade it.
func bush_opacity(bush: Dictionary, bodies: Array[Rect2]) -> float:
	var dst: Rect2 = bush.dst
	var mask: BitMap = foliage_masks[bush.kind]
	for body in bodies:
		var overlap := dst.intersection(body)
		if not overlap.has_area():
			continue
		# Ignore empty sprite padding and the ground shadow.
		var start := ((overlap.position - dst.position) / SCALE).floor()
		var end := ((overlap.end - dst.position) / SCALE).ceil()
		for y in range(int(start.y), int(end.y)):
			for x in range(int(start.x), int(end.x)):
				if mask.get_bit(mask.get_size().x - 1 - x if bush.flip else x, y):
					return OCCLUDED_ALPHA
	return 1.0


func draw_prop(canvas: Node2D, prop: Dictionary, opacity := 1.0) -> void:
	var dst: Rect2 = prop.dst
	if prop.flip:
		dst.size.x *= -1
	canvas.draw_texture_rect(PROPS[prop.kind], dst, false, Color(1, 1, 1, opacity))


func sort_with_bushes(order: Array[Dictionary], visible_area: Rect2) -> void:
	for bush in bushes:
		if visible_area.intersects(bush.dst):
			order.append(bush)
	# Compare the planted base with ground contact, independent of animation.
	# At equal depth the actor stays in front, even when the sort is unstable.
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.at.y == b.at.y:
			return a.kind in PROPS and b.kind not in PROPS
		return a.at.y < b.at.y
	)
