extends Control

signal city_selected(id: int)

const CITY_FONT_SIZE := 18
const MARKER_SCALE := 1.5
const CURRENT_GOLD := Color("#ffbd00")
const HOVER_YELLOW := Color("#fff3a6")

var selected := 0
var current := 0
var _hovered := 0
var _font: Font = preload("res://assets/fonts/game_font.tres")
var _tiles: Array[Texture2D] = []

@onready var _ground := SubViewport.new()
@onready var _terrain_layer := Node2D.new()


func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for id in range(14):
		_tiles.append(_tile(id))
	# Only markers and names change while the pointer moves between cities.
	_ground.disable_3d = true
	_ground.gui_disable_input = true
	_ground.transparent_bg = true
	_ground.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_ground)
	_terrain_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_terrain_layer.draw.connect(_draw_ground)
	_ground.add_child(_terrain_layer)
	resized.connect(_resize_ground)
	_resize_ground()
	mouse_exited.connect(_set_hovered.bind(0))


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


func _marker_radius(id: int) -> float:
	return (11.0 if id == selected else 8.5) * MARKER_SCALE


func _marker_fill(id: int) -> Color:
	if id == current or (current == 0 and id == selected):
		return CURRENT_GOLD
	return HOVER_YELLOW if id == _hovered else Color.WHITE


func _set_hovered(id: int) -> void:
	if _hovered != id:
		_hovered = id
		queue_redraw()


func _city_label(city: Dictionary, at: Vector2, area: Rect2) -> Rect2:
	var width := _font.get_string_size(city.name, HORIZONTAL_ALIGNMENT_LEFT, -1, CITY_FONT_SIZE).x
	var x := clampf(at.x - width / 2, area.position.x + 5, area.end.x - width - 5)
	var radius := 13.0 * MARKER_SCALE if city.id == current else _marker_radius(city.id)
	return Rect2(x - 4, at.y + radius + 3, width + 8, _font.get_height(CITY_FONT_SIZE) + 4)


# Neighbours must share a rounded boundary, even at half-pixel map centers.
func _grid_edges(origin: float, step: float, count: int) -> PackedInt32Array:
	var edges := PackedInt32Array()
	for i in range(count + 1):
		edges.append(roundi(origin + i * step))
	return edges


func _resize_ground() -> void:
	if size.x < 2 or size.y < 2:
		return
	_ground.size = Vector2i(size.ceil())
	_ground.render_target_update_mode = SubViewport.UPDATE_ONCE
	_terrain_layer.queue_redraw()
	queue_redraw()


func _draw_ground() -> void:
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
			_terrain_layer.draw_texture_rect(_tiles[id], tile, false)
	for segment: Dictionary in Game.data.roads:
		var first := area.position + (Vector2(segment.a.x, segment.a.y) + Vector2.ONE / 2) * edge
		var last := area.position + (Vector2(segment.b.x, segment.b.y) + Vector2.ONE / 2) * edge
		_terrain_layer.draw_line(first, last, Color("#59442c"), maxf(2.0, edge / 7))


func _draw() -> void:
	if _tiles.is_empty() or size.x < 2 or size.y < 2:
		return
	draw_texture(_ground.get_texture(), Vector2.ZERO)
	var area := board()
	for city: Dictionary in Game.data.map.cities:
		var id := int(city.id)
		var at := _center(city, area)
		var accent := Color("#f5cc77") if id == selected or id == current else Color("#d1c8a1")
		draw_circle(at, _marker_radius(id), Color("#20291d"), true, -1, true)
		draw_circle(at, 6.0 * MARKER_SCALE, _marker_fill(id), true, -1, true)
		if id == current:
			draw_arc(at, 13.0 * MARKER_SCALE, 0, TAU, 48, Color("#ffe9a1"), 2 * MARKER_SCALE, true)
		var label := _city_label(city, at, area)
		draw_rect(label, Color("#1c241de8"))
		draw_string(_font, label.position + Vector2(4, 2 + _font.get_ascent(CITY_FONT_SIZE)), city.name, HORIZONTAL_ALIGNMENT_LEFT, -1, CITY_FONT_SIZE, accent)
	draw_rect(area, Color("#79744f"), false, 2)


func _city_at(point: Vector2, for_click: bool) -> int:
	var area := board()
	var closest := 0
	var distance := 27.0
	for city: Dictionary in Game.data.map.cities:
		var at := _center(city, area)
		if point.distance_to(at) <= _marker_radius(city.id) or _city_label(city, at, area).has_point(point):
			return int(city.id)
		# Keep the existing click tolerance without lighting up nearby terrain.
		if not for_click:
			continue
		var delta := point.distance_to(at + Vector2(0, 5))
		if delta < distance:
			distance = delta
			closest = int(city.id)
	return closest


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_set_hovered(_city_at(event.position, false))
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var closest := _city_at(event.position, true)
		if closest == 0:
			return
		accept_event()
		city_selected.emit(closest)
