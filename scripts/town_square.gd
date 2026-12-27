extends Control

const AdventurerPreview := preload("res://scripts/adventurer_preview.gd")
const BagGrid := preload("res://scripts/bag_grid.gd")
const WINDOW_SIZE := Vector2i(1258, 861)
const LIST_WIDTH := 409
const ROW_HEIGHT := 90
const ROW_GAP := 7
const CONTENT_HEIGHT := 672 # Seven 90 px rows with six 7 px gaps.
const SLOTS := {"left": "무기 1", "right": "무기 2", "head": "투구", "body": "갑옷", "hands": "장갑", "feet": "신발"}
const SUB := Color("#755034")
const BRASS := Color("#8e551b")
const LINE := Color("#cfa978")
const PALE := Color("#fae8c4")
const TRIM := Color("#bd955f")

var ui: Control
var local_only := false
var tabs: Array[Button] = []
var search := LineEdit.new()
var place: Label
var count: Label
var scroll := ScrollContainer.new()
var roster := VBoxContainer.new()
var matches: Array[Dictionary] = []
var active_portraits: Array[AdventurerPreview] = []
var details: Panel
var empty: Panel
var empty_message: Label
var empty_hint: Label
var selected: Button


func setup(adventure: Control) -> void:
	ui = adventure
	size_flags_vertical = SIZE_EXPAND_FILL
	texture_filter = TEXTURE_FILTER_NEAREST
	_header()
	_place(self, scroll, 0, 72, LIST_WIDTH, CONTENT_HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	roster.name = "Roster"
	roster.size_flags_horizontal = SIZE_EXPAND_FILL
	roster.add_theme_constant_override("separation", ROW_GAP)
	scroll.add_child(roster)
	scroll.get_v_scroll_bar().value_changed.connect(_visible_portraits)
	details = _panel(self, 426, 72, 790, CONTENT_HEIGHT, ui.IVORY, ui.DARK_BROWN)
	details.name = "Details"
	empty = _panel(self, 0, 72, 1216, CONTENT_HEIGHT, ui.IVORY, ui.DARK_BROWN)
	ui._texture_rect(empty, ui.PLACE_ICONS.square, Vector2(60, 60)).position = Vector2(578, 209)
	empty_message = _text(empty, 20, 294, 1176, 44, "", 28, ui.INK, HORIZONTAL_ALIGNMENT_CENTER)
	empty_hint = _text(empty, 20, 353, 1176, 40, "", 21, SUB, HORIZONTAL_ALIGNMENT_CENTER)
	_switch_tab(true)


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


func _header() -> void:
	for caption: String in ["현재 도시", "전체 인물"]:
		var tab: Button = ui._button(self, caption, _switch_tab.bind(tabs.is_empty()))
		tab.theme_type_variation = "CreatorChoice"
		tab.toggle_mode = true
		tab.add_theme_font_size_override("font_size", 28)
		tab.position.x = 210 * tabs.size()
		tab.size = Vector2(199, 58)
		tabs.append(tab)
	search.name = "NameSearch"
	search.placeholder_text = "이름으로 검색"
	search.clear_button_enabled = true
	search.add_theme_font_size_override("font_size", 23)
	for key in ["font_color", "caret_color", "clear_button_color", "clear_button_color_pressed"]:
		search.add_theme_color_override(key, ui.INK)
	search.add_theme_color_override("font_placeholder_color", Color("#876846"))
	for state in ["normal", "focus"]:
		var skin: StyleBoxFlat = ui._style(ui.IVORY, SUB if state == "normal" else BRASS, 8, 2)
		skin.content_margin_left = 62
		search.add_theme_stylebox_override(state, skin)
	_place(self, search, 426, 1, 361, 56)
	search.text_changed.connect(_filter)
	var lens := Control.new()
	lens.mouse_filter = MOUSE_FILTER_IGNORE
	_place(search, lens, 18, 13, 30, 30)
	lens.draw.connect(func():
		lens.draw_circle(Vector2(12, 12), 10, SUB, false, 3)
		lens.draw_line(Vector2(19, 19), Vector2(29, 29), SUB, 5)
	)
	ui._texture_rect(self, ui.PLACE_ICONS.square, Vector2(40, 40)).position = Vector2(941, 9)
	place = _text(self, 987, 0, 138, 58, "", 25, ui.DARK_BROWN, HORIZONTAL_ALIGNMENT_CENTER)
	_line(self, 1129, 16, 2, 26)
	count = _text(self, 1136, 0, 80, 58, "", 24, BRASS, HORIZONTAL_ALIGNMENT_RIGHT)


func _switch_tab(local: bool) -> void:
	tabs[0].set_pressed_no_signal(local)
	tabs[1].set_pressed_no_signal(not local)
	if local_only == local:
		return
	local_only = local
	place.text = Game.city(Game.player.city).name if local else "모든 도시"
	search.text = ""
	_filter("")


func _clear(parent: Control) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


func _filter(query: String) -> void:
	var name_filter := query.strip_edges().to_lower()
	matches.clear()
	active_portraits.clear()
	selected = null
	_clear(roster)
	_clear(details)
	scroll.scroll_vertical = 0
	for npc: Dictionary in Game.npc_roster():
		if local_only and int(npc.city) != int(Game.player.city):
			continue
		var english: String = npc.get("english", "").to_lower()
		if name_filter.is_empty():
			matches.append(npc)
		elif name_filter == npc.name or name_filter == english:
			matches.push_front(npc)
		elif npc.name.contains(name_filter) or english.contains(name_filter):
			matches.append(npc)
	for npc in matches:
		var row := _row(npc)
		if not selected:
			_select(row, npc)
	_visible_portraits(0)
	count.text = "%d명" % roster.get_child_count()
	scroll.visible = selected != null
	details.visible = selected != null
	empty.visible = selected == null
	if empty.visible:
		empty_message.text = "%s에 머무는 인물이 없습니다." % place.text if name_filter.is_empty() else "검색 결과가 없습니다."
		empty_hint.text = "전체 인물 탭에서 다른 도시의 인물을 찾아보세요." if local_only else "검색어를 확인하거나 다른 이름을 입력해 주세요."


# Only animate the rows inside the scroll window. Load new faces as they enter view.
func _visible_portraits(offset: float) -> void:
	for portrait in active_portraits:
		portrait.set_process(false)
	active_portraits.clear()
	var first := floori(offset / (ROW_HEIGHT + ROW_GAP))
	var end := ceili((offset + CONTENT_HEIGHT) / (ROW_HEIGHT + ROW_GAP))
	for i in range(first, mini(end, matches.size())):
		var row := roster.get_child(i) as Button
		var preview := row.get_node_or_null("Portrait") as AdventurerPreview
		if not preview:
			preview = _portrait(row, matches[i], 5, 2, 88, 86, 2)
		preview.set_process(true)
		active_portraits.append(preview)


func _portrait(parent: Control, npc: Dictionary, x: int, y: int, w: int, h: int, zoom: int) -> AdventurerPreview:
	var portrait := AdventurerPreview.new()
	portrait.name = "Portrait"
	portrait.fixed_zoom = zoom
	portrait.use_npc(npc)
	_place(parent, portrait, x, y, w, h)
	return portrait


func _row(npc: Dictionary) -> Button:
	var row := Button.new()
	row.name = npc.id
	row.toggle_mode = true
	row.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	row.custom_minimum_size.y = ROW_HEIGHT
	row.add_theme_stylebox_override("normal", ui._style(ui.IVORY, SUB, 0, 2))
	row.add_theme_stylebox_override("hover", ui._style(PALE, BRASS, 0, 2))
	var active: StyleBoxFlat = ui._style(Color("#ffde8d"), ui.DARK_BROWN, 0, 3)
	active.border_width_left = 7
	row.add_theme_stylebox_override("pressed", active)
	row.add_theme_stylebox_override("hover_pressed", active)
	roster.add_child(row)
	var subtitle: String = Game.city(npc.city).name
	if local_only:
		subtitle = Game.data.items[npc.equipment.left].name if npc.equipment.has("left") else "맨손"
	_text(row, 101, 8, 168, 38, npc.name, 27, ui.INK)
	_text(row, 101, 47, 192, 33, subtitle, 20, SUB)
	var level := _text(row, 0, 11, 108, 34, "Lv.%d" % npc.level, 22, ui.DARK_BROWN, HORIZONTAL_ALIGNMENT_RIGHT)
	var rank := _text(row, 0, 46, 82, 33, "%s등급" % npc.adventurerRank, 20, BRASS, HORIZONTAL_ALIGNMENT_RIGHT)
	for label: Label in [level, rank]:
		label.set_anchors_preset(PRESET_TOP_RIGHT)
		label.position.x = row.size.x - label.size.x - 20
	row.pressed.connect(_select.bind(row, npc))
	return row


func _select(row: Button, npc: Dictionary) -> void:
	row.set_pressed_no_signal(true)
	if selected == row:
		return
	if selected:
		selected.set_pressed_no_signal(false)
	selected = row
	_clear(details)
	_profile(npc)
	_stats(npc)
	_equipment(npc)
	_line(details, 22, 573, 746, 2)
	if int(npc.city) == int(Game.player.city):
		for caption: String in ["대화하기", "동료 제안"]:
			var button := Button.new()
			button.text = caption
			button.disabled = true
			button.focus_mode = FOCUS_NONE
			button.add_theme_font_size_override("font_size", 26)
			_place(details, button, 135 if caption == "대화하기" else 405, 592, 250, 58)
	else:
		var location := _panel(details, 22, 592, 746, 58, PALE, TRIM)
		_text(location, 0, 0, 746, 58, "%s 광장에서 만날 수 있습니다." % Game.city(npc.city).name, 23, SUB, HORIZONTAL_ALIGNMENT_CENTER)


func _profile(npc: Dictionary) -> void:
	var box := _panel(details, 22, 20, 205, 182, PALE, TRIM)
	_portrait(box, npc, 0, 2, 205, 178, 5)
	var heading := _text(details, 251, 21, 348, 48, npc.name, 36, ui.INK)
	if not npc.title.is_empty():
		var name_width := mini(216, ceili(heading.get_theme_font("font").get_string_size(npc.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x))
		heading.size.x = name_width
		_text(details, 267 + name_width, 27, 332 - name_width, 42, npc.title, 22, BRASS)
	_text(details, 615, 23, 150, 46, "Lv.%d" % npc.level, 28, ui.DARK_BROWN, HORIZONTAL_ALIGNMENT_RIGHT)
	_line(details, 251, 78, 515, 2)
	var rows := [
		["체류 도시", Game.city(npc.city).name, "등급", "모험가 %s등급" % npc.adventurerRank],
		["신분", npc.status, "성격", npc.personality],
		["나이", "%d세  ·  %s성" % [npc.age, npc.gender], "명성", str(int(npc.fame))],
	]
	for i in rows.size():
		var y := 90 + i * 39
		_text(details, 251, y, 101, 35, rows[i][0], 20, SUB)
		_text(details, 365, y, 148, 35, rows[i][1], 22, ui.INK)
		_text(details, 540, y, 80, 35, rows[i][2], 20, SUB)
		_text(details, 623, y, 146, 35, rows[i][3], 22, ui.INK)


func _section(y: int, title: String, line_start: int) -> void:
	var diamond := ColorRect.new()
	diamond.color = BRASS
	diamond.rotation = PI / 4
	_place(details, diamond, 28, y + 10, 10, 10)
	_text(details, 44, y, 167, 34, title, 24, ui.DARK_BROWN)
	_line(details, line_start, y + 16, 766 - line_start, 2)


func _stats(npc: Dictionary) -> void:
	_section(223, "기본 능력치", 189)
	for i: int in Game.data.attributes.size():
		var attr: Array = Game.data.attributes[i]
		var x := 27 + i % 4 * 192
		var y := 269 + int(i / 4) * 39
		_text(details, x, y, 103, 36, attr[1], 22, SUB)
		_text(details, x + 102, y, 55, 36, str(int(npc.attributes[attr[0]])), 24, ui.INK, HORIZONTAL_ALIGNMENT_RIGHT)
		if i % 4 != 3:
			_line(details, x + 173, y + 8, 2, 20)


func _equipment(npc: Dictionary) -> void:
	_section(359, "착용 장비", 164)
	var i := 0
	for slot: String in SLOTS:
		var x := 22 + i % 3 * 253
		var y := 406 + int(i / 3) * 80
		var key: String = npc.equipment.get(slot, "")
		var box := _panel(details, x, y, 66, 66, PALE, TRIM)
		if key.is_empty():
			_text(box, 0, 0, 66, 66, "-", 24, SUB, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			_item_icon(box, key)
		_text(details, x + 77, y + 1, 171, 28, SLOTS[slot], 18, SUB)
		_text(details, x + 77, y + 28, 171, 35, Game.data.items[key].name if key else "없음", 20, ui.INK if key else SUB)
		i += 1


func _item_icon(box: Panel, key: String) -> void:
	var art := Game.texture(Game.data.items[key].get("image", ""))
	# Serafina's staff is an NPC-only sprite without an inventory entry.
	if not art and key == "jade_staff":
		var staff := Game.texture("resource/Sprites/NPC/JadeStaff.png")
		var icon: TextureRect = ui._texture_rect(box, staff, Vector2(54, 54), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		icon.position = Vector2(6, 6)
		return
	var icon := Control.new()
	_place(box, icon, 1, 1, 64, 64)
	icon.draw.connect(func():
		BagGrid.draw_icon(icon, Rect2(Vector2.ZERO, icon.size), key, art != null and art.get_height() <= 36)
	)
