extends Control

signal item_selected(item: Dictionary)
signal item_moved(item: Dictionary)

enum Layout { BAG, EQUIPMENT, STOCK }
const ItemTooltip := preload("res://scripts/item_tooltip.gd")
const FONT := preload("res://assets/fonts/game_font.tres")
const PAPER := Color("#fff3d8")
const CELL_SIZE := 75
const STRIDE := CELL_SIZE + 3
const INK := Color("#463226")
static var sword_bounds: Dictionary[Texture2D, Rect2] = {}
var layout := Layout.BAG
var holder := "player"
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
	if not Rect2i(0, 0, _columns(), _columns()).has_point(cell) or local.x >= CELL_SIZE or local.y >= CELL_SIZE:
		return Vector2i(-1, -1)
	return cell


func _columns() -> int:
	return 3 if layout == Layout.EQUIPMENT else Game.BAG_SIDE


func _ready() -> void:
	custom_minimum_size = Vector2.ONE * ((_columns() - 1) * STRIDE + CELL_SIZE)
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
			var slot: String = Game.data.slots[index][0]
			return Game.item_at_slot(slot) if holder == "player" else Game.gear.equipped(holder, slot)
		Layout.STOCK:
			index += page * columns * columns
			if index >= stock.size():
				return {}
			var item := {"type": stock[index]}
			if merchant == "market":
				item.quantity = Game.market_count(item.type)
			return item
	return Game.bag_item_at(cell) if holder == "player" else Game.gear.at(holder, cell)


func _draw() -> void:
	var columns := _columns()
	var npc_bag := holder != "player" and layout == Layout.BAG
	var cells: Dictionary = Game.gear.cells(holder) if npc_bag else {}
	for index in range(columns * columns):
		var cell := Vector2i(index % columns, floori(float(index) / columns))
		var box := Rect2(Vector2(cell) * STRIDE, Vector2.ONE * CELL_SIZE)
		var item: Dictionary = cells.get(cell, {}) if npc_bag else _item_at(cell)
		var active := not item.is_empty() and (item == selected if layout == Layout.STOCK else is_same(item, selected))
		tile.modulate_color = Color("#e8bd73") if active else PAPER
		draw_style_box(tile, box)
		if not item.is_empty():
			_draw_item(box, item)
			if item.has("shared") or item.get("leaderGear", false):
				var shared := item.has("shared")
				draw_rect(box.grow(-2), Color("#936121") if shared else Color("#3e6a75"), false, 3)
				draw_rect(Rect2(box.position + Vector2(3, 3), Vector2(39, 21)), INK if shared else Color("#284850"))
				draw_string(FONT, box.position + Vector2(6, 19), "공동" if shared else "대여", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, PAPER)
		elif layout == Layout.EQUIPMENT:
			_text(box, Game.data.slots[index][1])


func _text(box: Rect2, caption: String) -> void:
	var font_size := 24 if layout == Layout.EQUIPMENT else 21
	while font_size > 12 and FONT.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > box.size.x - 6:
		font_size -= 1
	var baseline := roundf((box.size.y - FONT.get_height(font_size)) / 2 + FONT.get_ascent(font_size))
	draw_string(FONT, box.position + Vector2(0, baseline), caption, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, font_size, INK)


# The transparent corners of a 45-degree sword do not need space in the slot.
static func _sword_bounds(art: Texture2D) -> Rect2:
	if not sword_bounds.has(art):
		var image := art.get_image()
		var bounds := Rect2()
		for y in image.get_height():
			for x in image.get_width():
				if image.get_pixel(x, y).a > 0:
					var pixel := Vector2(x + 0.5, y + 0.5) - art.get_size() / 2
					bounds = bounds.expand(pixel.rotated(PI / 4))
		sword_bounds[art] = bounds.grow(sqrt(0.5))
	return sword_bounds[art]


static func draw_icon(canvas: CanvasItem, box: Rect2, type: String, large: bool) -> bool:
	var def: Dictionary = Game.data.items[type]
	var art := Game.texture(def.get("image", ""))
	if not art and type == "jade_staff":
		art = Game.texture("resource/Sprites/NPC/JadeStaff.png")
	if art and def.has("armorIconRegion"):
		var region: Rect2 = def.armorIconRegion
		var size_on_slot := region.size * (3 if large else 2)
		canvas.draw_texture_rect_region(art, Rect2((box.get_center() - size_on_slot / 2).round(), size_on_slot), region)
	elif art:
		var dimensions := art.get_size()
		var diagonal: bool = def.get("melee", false) or Game.weapon_sprites.get(type, {}).get("family") == "two_bow"
		var enlarged: bool = diagonal or def.get("equipmentClass") == "투구"
		var zoom := 1.5 if large else 1.0
		if large and def.get("shield", false):
			zoom = 2.0
		elif enlarged:
			zoom *= 1.5
		else:
			zoom = minf(zoom, (box.size.x - (12 if large else 8)) / maxf(dimensions.x, dimensions.y))
		var center := box.get_center()
		if Game.weapon_sprites.get(type, {}).get("family") == "two_sword":
			var bounds := _sword_bounds(art)
			var limit := box.size.x - (10 if large else 6)
			var extent := maxf(bounds.size.x, bounds.size.y)
			if extent * zoom > limit:
				zoom = limit / extent
				center -= bounds.get_center() * zoom
		canvas.draw_set_transform(center, PI / 4 if diagonal else 0.0, Vector2.ONE * zoom)
		canvas.draw_texture(art, -dimensions / 2)
		canvas.draw_set_transform(Vector2.ZERO)
	return art != null


func _draw_item(box: Rect2, item: Dictionary) -> void:
	var def: Dictionary = Game.data.items[item.type]
	if not draw_icon(self, box, item.type, true):
		if def.has("heal"):
			draw_set_transform(box.get_center().round(), 0, Vector2.ONE * 1.5)
			var liquid: Color = {"hp": Color("#bd5148"), "mp": Color("#598ac1"), "sp": Color("#689563")}.get(def.heal, Color("#e2b45a"))
			draw_rect(Rect2(Vector2(-5,-15), Vector2(10,10)), INK)
			draw_rect(Rect2(Vector2(-11,-6), Vector2(22,19)), INK)
			draw_rect(Rect2(Vector2(-8,-4), Vector2(16,14)), liquid)
			draw_rect(Rect2(Vector2(-3,-15), Vector2(6,4)), Color("#bd9167"))
			draw_rect(Rect2(Vector2(-6,-3), Vector2(3,6)), PAPER)
			draw_set_transform(Vector2.ZERO)
		else:
			var caption := str(def.name)
			if caption.length() <= 4:
				_text(box, caption)
			else:
				var offset := Vector2(0, 12)
				var top := Rect2(box.position - offset, box.size)
				_text(top, caption.left(4).strip_edges())
				var rest := caption.substr(4).strip_edges()
				_text(Rect2(box.position + offset, box.size), rest if rest.length() <= 4 else rest.left(3) + "…")
	if int(item.get("quantity", 1)) > 1 or (merchant == "market" and item.has("quantity")):
		var count := str(int(item.quantity))
		var font_size := 24
		var baseline := box.position + Vector2(3, box.size.y - 9)
		var width := box.size.x - 9
		while font_size > 10 and FONT.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
			font_size -= 1
		draw_string_outline(FONT, baseline, count, HORIZONTAL_ALIGNMENT_RIGHT, width, font_size, 8, Color("#26190f"))
		draw_string(FONT, baseline, count, HORIZONTAL_ALIGNMENT_RIGHT, width, font_size, Color.WHITE)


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
			var item := _item_at(cell)
			if item.has("shared"):
				Toast.post("공동 전리품은 귀환 후 동료 탭에서 정산하세요.")
				return
			item_selected.emit(item)


func _get_drag_data(at: Vector2) -> Variant:
	var item := _item_at(_cell_at(at))
	if layout != Layout.BAG or item.is_empty() or item.has("shared"):
		return null
	_clear_hover()
	var preview := Label.new()
	preview.text = Game.data.items[item.type].name
	set_drag_preview(preview)
	return {"bag_item": item, "holder": holder}


func _can_drop_data(at: Vector2, payload: Variant) -> bool:
	if layout != Layout.BAG or not payload is Dictionary or not payload.has("bag_item") or payload.get("holder", "player") != holder:
		return false
	var cell := _cell_at(at)
	return Game.can_move(payload.bag_item, cell) if holder == "player" else Game.gear.can_move(holder, payload.bag_item, cell)


func _drop_data(at: Vector2, payload: Variant) -> void:
	if not _can_drop_data(at, payload):
		return
	var cell := _cell_at(at)
	var moved := Game.move_item(payload.bag_item, cell) if holder == "player" else Game.gear.move(holder, payload.bag_item, cell)
	if moved:
		item_moved.emit(_item_at(cell))
