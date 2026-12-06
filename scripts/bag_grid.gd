extends Control

signal item_selected(item: Dictionary)
signal item_moved(item: Dictionary)

const CELL := 28
var selected: Dictionary = {}
var font: Font = preload("res://assets/fonts/PFStardust3-Bold.ttf")


func _ready() -> void:
	custom_minimum_size = Vector2.ONE * CELL * 10
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _draw() -> void:
	for y in range(10):
		for x in range(10):
			var tile := Rect2(Vector2(x, y) * CELL, Vector2.ONE * CELL - Vector2.ONE)
			draw_rect(tile, Color("#101d18"))
			draw_rect(tile, Color("#334438"), false)
	for item: Dictionary in Game.player.items:
		if item.has("slot"):
			continue
		var definition: Dictionary = Game.data.items[item.type]
		var rectangle := Rect2(Vector2(item.x, item.y) * CELL, Vector2(definition.w, definition.h) * CELL - Vector2.ONE)
		var active := is_same(item, selected)
		draw_rect(rectangle, Color("#4a462d") if active else Color("#2d4537"))
		draw_rect(rectangle, Color("#e8bd73") if active else Color("#66806c"), false, 1)
		var art := Game.texture(definition.get("image", ""))
		if art:
			var dimensions := art.get_size()
			dimensions *= minf((rectangle.size.x - 6) / dimensions.x, (rectangle.size.y - 6) / dimensions.y)
			draw_texture_rect(art, Rect2(rectangle.get_center() - dimensions / 2, dimensions), false)
		else:
			draw_string(font, rectangle.position + Vector2(5, 18), str(definition.name).left(1), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#e8bd73"))
		if int(item.get("quantity", 1)) > 1:
			draw_string(font, rectangle.end - Vector2(CELL - 3, 4), str(int(item.quantity)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12)


func _item_at(at: Vector2) -> Dictionary:
	var cell := Vector2i((at / CELL).floor())
	for item: Dictionary in Game.player.items:
		if not item.has("slot") and Game._rect(item).has_point(cell):
			return item
	return {}


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		item_selected.emit(_item_at(event.position))


func _get_drag_data(at: Vector2) -> Variant:
	var item := _item_at(at)
	if item.is_empty():
		return null
	var preview := Label.new()
	preview.text = Game.data.items[item.type].name
	set_drag_preview(preview)
	return {"item": item, "offset": Vector2i((at / CELL).floor()) - Vector2i(int(item.x), int(item.y))}


func _can_drop_data(at: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("item") and Game.can_place(data.item, Vector2i((at / CELL).floor()) - data.offset)


func _drop_data(at: Vector2, data: Variant) -> void:
	if Game.move_item(data.item, Vector2i((at / CELL).floor()) - data.offset):
		item_moved.emit(data.item)
