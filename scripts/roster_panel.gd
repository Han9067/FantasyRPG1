extends Control

const BagGrid := preload("res://scripts/bag_grid.gd")
const SUB := Color("#755034")
const BRASS := Color("#8e551b")
const LINE := Color("#cfa978")
const PALE := Color("#fae8c4")
const TRIM := Color("#bd955f")

var ui: Control


func _place(parent: Control, node: Control, x: int, y: int, w: int, h: int) -> void:
	parent.add_child(node)
	node.position = Vector2(x, y)
	node.size = Vector2(w, h)


func _panel(parent: Control, x: int, y: int, w: int, h: int, fill: Color, border: Color) -> Panel:
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", ui._style(fill, border, 0, 2))
	_place(parent, panel, x, y, w, h)
	return panel


func _text(parent: Control, x: int, y: int, w: int, h: int, text: String, points: int,
		color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_place(parent, label, x, y, w, h)
	return label


func _line(parent: Control, x: int, y: int, w: int, h: int) -> void:
	var line := ColorRect.new()
	line.color = LINE
	line.mouse_filter = MOUSE_FILTER_IGNORE
	_place(parent, line, x, y, w, h)


func _draw_item(icon: Label) -> void:
	var key: String = icon.get_meta("item", "")
	if key.is_empty():
		return
	var art := Game.texture(Game.data.items[key].get("image", ""))
	# Serafina's staff is an NPC-only sprite without an inventory entry.
	if not art and key == "jade_staff":
		var staff := Game.texture("resource/Sprites/NPC/JadeStaff.png")
		var size_px := (staff.get_size() * 54.0 / staff.get_height()).round()
		icon.draw_texture_rect(staff, Rect2((icon.size - size_px) / 2, size_px), false)
		return
	BagGrid.draw_icon(icon, Rect2(Vector2.ZERO, icon.size), key, art != null and art.get_height() <= 36)
