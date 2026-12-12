extends Control

signal city_selected(id: int)

const CITY_FONT_SIZE := 18

var selected := 0
var current := 0
var _font: Font = preload("res://assets/fonts/PFStardust3-Bold.ttf")
var _tiles: Array[Texture2D] = []


func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for id in range(14):
		_tiles.append(_tile(id))
	resized.connect(queue_redraw)


func _tile(id: int) -> Texture2D:
	if id < 2:
		return Game.texture("assets/rotk-%s.png" % ("grass" if id == 0 else "forest"))
	var image: Texture2D
	var grid := Vector2(3, 3)
	var index := id - 2
	if id >= 12:
		image = Game.texture("assets/volcanic-ground-bridge.png")
		grid = Vector2(2, 1)
		index = id - 12
	elif id in [3, 4, 10, 11]:
		image = Game.texture("assets/mountain-triples.png")
		grid = Vector2(2, 2)
		index = [3, 4, 10, 11].find(id)
	else:
		image = Game.texture("assets/terrain-rotk-style.png")
	var edge := image.get_size() / grid
	var sprite := AtlasTexture.new()
	sprite.atlas = image
	sprite.region = Rect2(Vector2(index % int(grid.x), floori(index / grid.x)) * edge, edge)
	sprite.filter_clip = true
	return sprite


func board() -> Rect2:
	var terrain: Dictionary = Game.data.map.terrain
	var grid := Vector2(terrain.columns, terrain.rows)
	var edge := minf(size.x / grid.x, size.y / grid.y)
	var dimensions := grid * edge
	return Rect2((size - dimensions) / 2.0, dimensions)


func _center(city: Dictionary, area: Rect2) -> Vector2:
	return area.position + area.size * Vector2(city.x, city.y) / 100.0


func _city_label(city: Dictionary, at: Vector2, area: Rect2) -> Rect2:
	var width := _font.get_string_size(city.name, HORIZONTAL_ALIGNMENT_LEFT, -1, CITY_FONT_SIZE).x
	var x := clampf(at.x - width / 2, area.position.x + 5, area.end.x - width - 5)
	return Rect2(x - 4, at.y + 10, width + 8, _font.get_height(CITY_FONT_SIZE) + 4)


# Neighbours must share a rounded boundary, even at half-pixel map centers.
func _grid_edges(origin: float, step: float, count: int) -> PackedInt32Array:
	var edges := PackedInt32Array()
	for i in range(count + 1):
		edges.append(roundi(origin + i * step))
	return edges


func _draw() -> void:
	if _tiles.is_empty():
		return
	var area := board()
	var terrain: Dictionary = Game.data.map.terrain
	var columns := int(terrain.columns)
	var edge := area.size.x / columns
	var xs := _grid_edges(area.position.x, edge, columns)
	var ys := _grid_edges(area.position.y, edge, int(terrain.rows))
	for i in range(terrain.tiles.size()):
		var id := int(terrain.tiles[i])
		if id >= 0:
			var x := i % columns
			var y := floori(float(i) / columns)
			var tile := Rect2(xs[x], ys[y], xs[x + 1] - xs[x], ys[y + 1] - ys[y])
			draw_texture_rect(_tiles[id], tile, false)
	for segment: Dictionary in Game.data.roads:
		var first := area.position + (Vector2(segment.a.x, segment.a.y) + Vector2.ONE / 2) * edge
		var last := area.position + (Vector2(segment.b.x, segment.b.y) + Vector2.ONE / 2) * edge
		draw_line(first, last, Color("#59442c"), maxf(2.0, edge / 7))
	for city: Dictionary in Game.data.map.cities:
		var id := int(city.id)
		var at := _center(city, area)
		var accent := Color("#f5cc77") if id == selected or id == current else Color("#d1c8a1")
		draw_circle(at, 11.0 if id == selected else 8.5, Color("#20291d"), true, -1, true)
		draw_circle(at, 6.0, accent, true, -1, true)
		if id == current:
			draw_arc(at, 13.0, 0, TAU, 32, Color("#ffe9a1"), 2, true)
		var label := _city_label(city, at, area)
		draw_rect(label, Color("#1c241de8"))
		draw_string(_font, label.position + Vector2(4, 2 + _font.get_ascent(CITY_FONT_SIZE)), city.name, HORIZONTAL_ALIGNMENT_LEFT, -1, CITY_FONT_SIZE, accent)
	draw_rect(area, Color("#79744f"), false, 2)


func _gui_input(event: InputEvent) -> void:
	if event is not InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT or not event.pressed:
		return
	var area := board()
	var closest := 0
	var distance := 27.0
	for city: Dictionary in Game.data.map.cities:
		var at := _center(city, area)
		if _city_label(city, at, area).has_point(event.position):
			closest = int(city.id)
			break
		var delta: float = event.position.distance_to(at + Vector2(0, 5))
		if delta < distance:
			distance = delta
			closest = int(city.id)
	if closest != 0:
		accept_event()
		city_selected.emit(closest)
