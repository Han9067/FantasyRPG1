extends Control

signal item_selected(item: Dictionary)
signal item_moved(item: Dictionary)

enum Layout { BAG, EQUIPMENT, STOCK }
const ItemTooltip := preload("res://scripts/item_tooltip.gd")
const CELL := 50
const GAP := 2
const STRIDE := CELL + GAP
const FONT := preload("res://assets/fonts/PFStardust3-Bold.ttf")
const PAPER := Color("#fff3d8")
const INK := Color("#463226")
var layout := Layout.BAG
var selected: Dictionary = {}
var stock: Array[String] = []
var page := 0
var tile := StyleBoxTexture.new()

var merchant := ""
var card := ItemTooltip.new()
var hovered := Vector2i(-1, -1)


func _cell_at(at: Vector2) -> Vector2i:
	var cell := Vector2i((at / STRIDE).floor())
	var local := at - Vector2(cell * STRIDE)
	if not Rect2i(0, 0, _columns(), _columns()).has_point(cell) or local.x >= CELL or local.y >= CELL:
		return Vector2i(-1, -1)
	return cell


func _columns() -> int:
	return 3 if layout == Layout.EQUIPMENT else Game.BAG_SIDE


func _ready() -> void:
	custom_minimum_size = Vector2.ONE * ((_columns() - 1) * STRIDE + CELL)
	add_child(card)
	mouse_exited.connect(_clear_hover)
	get_window().focus_exited.connect(_clear_hover)
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tile.texture = preload("res://resource/UI/inset.png")
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		tile.set_texture_margin(side, 5)


func _item_at(cell: Vector2i) -> Dictionary:
	var columns := _columns()
	if not Rect2i(0, 0, columns, columns).has_point(cell):
		return {}
	var index := cell.y * columns + cell.x
	match layout:
		Layout.EQUIPMENT:
			return Game.item_at_slot(Game.data.slots[index][0])
		Layout.STOCK:
			index += page * columns * columns
			return {"type": stock[index]} if index < stock.size() else {}
	return Game.bag_item_at(cell)


func _draw() -> void:
	var columns := _columns()
	for index in range(columns * columns):
		var cell := Vector2i(index % columns, floori(float(index) / columns))
		var box := Rect2(Vector2(cell) * STRIDE, Vector2.ONE * CELL)
		var item := _item_at(cell)
		var active := not item.is_empty() and (item == selected if layout == Layout.STOCK else is_same(item, selected))
		tile.modulate_color = Color("#e8bd73") if active else PAPER
		draw_style_box(tile, box)
		if not item.is_empty():
			_draw_item(box, item)
		elif layout == Layout.EQUIPMENT:
			_text(box, Game.data.slots[index][1])


func _text(box: Rect2, caption: String) -> void:
	var font_size := 16 if layout == Layout.EQUIPMENT else 14
	var baseline := roundf((box.size.y - FONT.get_height(font_size)) / 2 + FONT.get_ascent(font_size))
	draw_string(FONT, box.position + Vector2(0, baseline), caption, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, font_size, INK)


func _draw_item(box: Rect2, item: Dictionary) -> void:
	var def: Dictionary = Game.data.items[item.type]
	var art := Game.texture(def.get("image", ""))
	if art and def.has("armorIconRegion"):
		var region: Rect2 = def.armorIconRegion
		var size_on_slot := region.size * 2
		draw_texture_rect_region(art, Rect2((box.get_center() - size_on_slot / 2).round(), size_on_slot), region)
	elif art:
		var dimensions := art.get_size()
		var diagonal: bool = def.get("melee", false) or Game.weapon_sprites.get(item.type, {}).get("family") == "two_bow"
		var enlarged: bool = diagonal or def.get("equipmentClass") == "투구"
		var zoom := 1.5 if enlarged else minf(1.0, (box.size.x - 8) / maxf(dimensions.x, dimensions.y))
		draw_set_transform(box.get_center(), PI / 4 if diagonal else 0.0, Vector2.ONE * zoom)
		draw_texture(art, -dimensions / 2)
		draw_set_transform(Vector2.ZERO)
	elif def.has("heal"):
		var center := box.get_center().round()
		var liquid: Color = {"hp": Color("#bd5148"), "mp": Color("#598ac1"), "sp": Color("#689563")}.get(def.heal, Color("#e2b45a"))
		draw_rect(Rect2(center + Vector2(-5,-15), Vector2(10,10)), INK)
		draw_rect(Rect2(center + Vector2(-11,-6), Vector2(22,19)), INK)
		draw_rect(Rect2(center + Vector2(-8,-4), Vector2(16,14)), liquid)
		draw_rect(Rect2(center + Vector2(-3,-15), Vector2(6,4)), Color("#bd9167"))
		draw_rect(Rect2(center + Vector2(-6,-3), Vector2(3,6)), PAPER)
	else:
		var caption := str(def.name)
		if caption.length() <= 4:
			_text(box, caption)
		else:
			var top := Rect2(box.position - Vector2(0, 8), box.size)
			_text(top, caption.left(4).strip_edges())
			var rest := caption.substr(4).strip_edges()
			_text(Rect2(box.position + Vector2(0, 8), box.size), rest if rest.length() <= 4 else rest.left(3) + "…")
	if int(item.get("quantity", 1)) > 1:
		var count := str(int(item.quantity))
		var baseline := box.position + Vector2(1, box.size.y - 5)
		draw_string_outline(FONT, baseline, count, HORIZONTAL_ALIGNMENT_RIGHT, box.size.x - 6, 16, 3, INK)
		draw_string(FONT, baseline, count, HORIZONTAL_ALIGNMENT_RIGHT, box.size.x - 6, 16, Color.WHITE)


func _clear_hover() -> void:
	hovered = Vector2i(-1, -1)
	card.hide()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not get_viewport().gui_is_dragging():
		var cell := _cell_at(event.position)
		if cell != hovered:
			_clear_hover()
			hovered = cell
			var item := _item_at(cell)
			if not item.is_empty():
				card.describe(item, merchant, layout == Layout.STOCK)
		if card.visible:
			card.place(get_global_mouse_position())
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		var cell := _cell_at(event.position)
		if cell.x >= 0:
			item_selected.emit(_item_at(cell))


func _get_drag_data(at: Vector2) -> Variant:
	var item := _item_at(_cell_at(at))
	if layout != Layout.BAG or item.is_empty():
		return null
	_clear_hover()
	var preview := Label.new()
	preview.text = Game.data.items[item.type].name
	set_drag_preview(preview)
	return {"bag_item": item}


func _can_drop_data(at: Vector2, payload: Variant) -> bool:
	return layout == Layout.BAG and payload is Dictionary and payload.has("bag_item") and Game.can_move(payload.bag_item, _cell_at(at))


func _drop_data(at: Vector2, payload: Variant) -> void:
	if Game.move_item(payload.bag_item, _cell_at(at)):
		item_moved.emit(Game.bag_item_at(_cell_at(at)))
