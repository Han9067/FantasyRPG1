extends Control

signal take_requested(type: String)

const Items := preload("res://scripts/bag_grid.gd")
const Tooltip := preload("res://scripts/item_tooltip.gd")
const BAG := preload("res://resource/UI/loot_bag.png")
const FONT := preload("res://assets/fonts/game_font.tres")
const RADIUS := 85.0
const LAND := 0.35
const ROW := 50
const FOOT := 43
const PAD := 6
const EDGE := Color("#492e20")
const LINE := Color("#c09967")
var pouch: Dictionary = {}
var hovered := -1


func _ready() -> void:
	hide()
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(func(): _hover(-1))


static func drop(at: Vector2, types: Array[String], clock: float) -> Dictionary:
	var counts := {}
	for type in types:
		counts[type] = counts.get(type, 0) + 1
	return {"at":at, "born":clock, "items":counts}


static func draw_bag(canvas: Node2D, bag: Dictionary, clock: float) -> void:
	var age: float = clock - bag.born
	var at: Vector2 = bag.at.round()
	var t := clampf(age / LAND, 0, 1)
	var bounce := clampf((age - LAND) / 0.15, 0, 1)
	var lift := (1.0 - t) * (10 + 88 * t) + 16 * bounce * (1 - bounce)
	if age > 0.5:
		lift += 1 - cos((age - 0.5) * 4)
	var width := 11 - roundf(lift * 0.18)
	canvas.draw_rect(Rect2(at - Vector2(width, 2), Vector2(2 * width, 5)), Color("#23321e6b"))
	var center := at - Vector2(0, 11 + roundf(lift))
	canvas.draw_texture_rect(BAG, Rect2(center - Vector2(19, 19), Vector2(38, 38)), false)
	if age < 0.5:
		return
	var glint := fmod(age - 0.5, 2.4)
	if glint < 0.32:
		var r := roundf(4 * sin(PI * glint / 0.32))
		var point := center + Vector2(9, -10)
		canvas.draw_rect(Rect2(point - Vector2(r, 0), Vector2(2*r+1, 1)), Color("#fff9ad"))
		canvas.draw_rect(Rect2(point - Vector2(0, r), Vector2(1, 2*r+1)), Color("#fff9ad"))


func refresh(bags: Array[Dictionary], feet: Vector2, clock: float, transform_to_screen: Transform2D, bounds: Vector2) -> void:
	var nearest := {}
	var distance := RADIUS * RADIUS
	for bag in bags:
		var d := feet.distance_squared_to(bag.at)
		if clock - bag.born >= LAND and d < distance:
			nearest = bag
			distance = d
	if nearest.is_empty():
		if visible:
			hide()
			pouch = {}
		return
	if not is_same(pouch, nearest) or size.y != nearest.items.size() * ROW + FOOT + 2 * PAD:
		pouch = nearest
		var width := 326.0
		for type: String in pouch.items:
			width = maxf(width, FONT.get_string_size(Game.data.items[type].name, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x + 148)
		size = Vector2(ceilf(width), pouch.items.size() * ROW + FOOT + 2 * PAD)
		show()
		queue_redraw()
	var anchor: Vector2 = transform_to_screen * pouch.at
	var hero := transform_to_screen * feet
	var y := minf(anchor.y, hero.y) - size.y - 76
	if y < 66:
		y = maxf(anchor.y, hero.y) + 32
	position = Vector2(clampf(anchor.x - size.x / 2, 8, bounds.x - size.x - 8), y).round()
	_hover(_row_at(get_local_mouse_position()))


func _row_at(point: Vector2) -> int:
	if not Rect2(Vector2.ONE * PAD, size - Vector2.ONE * 2 * PAD).has_point(point):
		return -1
	return mini(floori((point.y - PAD) / ROW), pouch.items.size())


func _hover(index: int) -> void:
	if hovered != index:
		hovered = index
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if index >= 0 else CURSOR_ARROW
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventMouseMotion:
		accept_event()
		_hover(_row_at(event.position))
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and hovered >= 0:
			take_requested.emit("" if hovered == pouch.items.size() else pouch.items.keys()[hovered])


func _draw() -> void:
	if pouch.is_empty():
		return
	draw_rect(Rect2(Vector2.ZERO, size), EDGE)
	draw_rect(Rect2(Vector2(4, 4), size - Vector2(8, 8)), Tooltip.IVORY)
	var i := 0
	for type: String in pouch.items:
		var y := PAD + ROW * i
		if hovered == i:
			draw_rect(Rect2(PAD, y, size.x - PAD*2, ROW), Color("#ffdfa0"))
		var item: Dictionary = Game.data.items[type]
		Items.draw_icon(self, Rect2(PAD+4, y, ROW, ROW), type, false)
		var color := Color(Tooltip.GRADES.get(item.get("grade", "G"), "#ffffff"))
		var baseline := Vector2(68, y + 33)
		draw_string_outline(FONT, baseline, item.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 23, 4, EDGE)
		draw_string(FONT, baseline, item.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 23, color)
		draw_string(FONT, Vector2(size.x-76, baseline.y), "×%d" % pouch.items[type], HORIZONTAL_ALIGNMENT_RIGHT, 54, 22, EDGE)
		draw_line(Vector2(PAD+4, y+ROW), Vector2(size.x-PAD-4, y+ROW), LINE, 2)
		i += 1
	var bottom := PAD + i * ROW
	draw_rect(Rect2(PAD, bottom+1, size.x-PAD*2, FOOT-1), Color("#ffcf70") if hovered == i else Color("#eed7ac"))
	draw_string(FONT, Vector2(PAD, bottom+30), "[Ctrl] 모두 줍기", HORIZONTAL_ALIGNMENT_CENTER, size.x-PAD*2, 22, EDGE)


# Show one short, non-interactive receipt for the entire pickup. The next
# nearby pouch must remain clickable, even when a previous pickup only partly fit.
class Receipt extends Control:
	var rows: Array[Dictionary]
	var title: String
	var remaining := 0.0

	func _ready() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		set_process(false)
		hide()

	func present(items: Array[Dictionary], random: bool, panel: Control) -> void:
		rows = items
		title = "공동 전리품  ·  " + ("랜덤 획득" if random else "지정 획득")
		size = Vector2(456, ROW * rows.size() + 52)
		var bounds: Vector2 = get_parent().size
		position = Vector2((bounds.x - size.x) / 2, maxf(76, bounds.y * 0.38 - size.y)).round()
		if panel.visible and get_rect().intersects(panel.get_rect()):
			var right := panel.position.x + panel.size.x + 8
			position.x = right if right + size.x <= bounds.x else maxf(0, panel.position.x - size.x - 8)
		remaining = 2.2
		show()
		queue_redraw()
		set_process(true)

	func _process(delta: float) -> void:
		remaining -= delta
		if remaining <= 0:
			hide()
			set_process(false)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), EDGE)
		draw_rect(Rect2(3, 3, size.x - 6, size.y - 6), Tooltip.IVORY)
		draw_string(FONT, Vector2(0, 30), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 21, Color("#8e551b"))
		draw_line(Vector2(16, 42), Vector2(size.x - 16, 42), LINE, 2)
		for i in rows.size():
			var entry := rows[i]
			var y := 46 + i * ROW
			Items.draw_icon(self, Rect2(12, y, ROW, ROW), entry.type, false)
			_caption(entry.label, 67, y + 33, 201, EDGE)
			draw_string(FONT, Vector2(271, y + 33), ">", HORIZONTAL_ALIGNMENT_LEFT, 22, 22, Color("#8e551b"))
			_caption(entry.carrier + " 가방", 298, y + 33, 144, Color("#22583c"))

	func _caption(value: String, x: int, y: int, width: int, color: Color) -> void:
		var px := 22
		while px > 14 and FONT.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
			px -= 1
		draw_string(FONT, Vector2(x, y), value, HORIZONTAL_ALIGNMENT_CENTER, width, px, color)
