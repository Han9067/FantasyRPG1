extends Control

const AdventurerPreview := preload("res://scripts/adventurer_preview.gd")
const WeaponSheet := preload("res://scripts/weapon_sheet.gd")
const KingdomMap := preload("res://scripts/kingdom_map.gd")
const Expedition := preload("res://scripts/expedition.gd")
const FONT: Font = preload("res://assets/fonts/maplestory-bold.ttf")
const CREAM := Color("#f6ebce")
const MUTED := Color("#aeb6a5")
const GOLD := Color("#e8bd73")
const BORDER := Color("#455247")
const OUTER := Color("#101d18")
const PANEL := Color("#192820")
const FIELD := Color("#21342a")

var sheet := WeaponSheet.new()
var web_paste_callback: JavaScriptObject
var walking := false
var screen: Control
var selected_city := 1
var identity: Dictionary = {}
var path := "menu"
var service := "overview"
var merchant := "smith"
var selected_item: Dictionary = {}
var selected_stock := ""
var selected_recipe := ""
var note := ""
var field: Control


func _ready() -> void:
	add_child(sheet)
	theme = _theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	show_menu()


func _style(fill: Color, edge: Color, margin := 12, border := 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(border)
	style.set_corner_radius_all(7)
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = margin
	style.content_margin_bottom = margin
	return style


func _theme() -> Theme:
	var value := Theme.new()
	value.default_font = FONT
	value.default_font_size = 17
	value.set_color("font_color", "Label", CREAM)
	for kind: String in ["Button", "OptionButton", "CheckButton", "LineEdit", "SpinBox"]:
		value.set_color("font_color", kind, CREAM)
		value.set_color("font_hover_color", kind, Color.WHITE)
		value.set_color("font_pressed_color", kind, GOLD)
		value.set_color("font_disabled_color", kind, Color("#78847a"))
		value.set_stylebox("normal", kind, _style(FIELD, BORDER, 9))
		value.set_stylebox("hover", kind, _style(Color("#30473a"), Color("#83917a"), 9))
		value.set_stylebox("pressed", kind, _style(Color("#3e402a"), GOLD, 9))
		value.set_stylebox("disabled", kind, _style(OUTER, BORDER, 9))
		value.set_stylebox("focus", kind, _style(Color.TRANSPARENT, GOLD, 0, 2))
	value.set_stylebox("panel", "PanelContainer", _style(PANEL, BORDER, 14))
	value.set_stylebox("panel", "PopupMenu", _style(OUTER, BORDER, 6))
	value.set_color("font_color", "PopupMenu", CREAM)
	value.set_stylebox("hover", "PopupMenu", _style(FIELD, GOLD, 6))
	value.set_stylebox("background", "ProgressBar", _style(OUTER, BORDER, 0))
	value.set_stylebox("fill", "ProgressBar", _style(Color("#679173"), Color.TRANSPARENT, 0))
	value.set_constant("separation", "VBoxContainer", 9)
	value.set_constant("separation", "HBoxContainer", 9)
	value.set_constant("h_separation", "GridContainer", 8)
	value.set_constant("v_separation", "GridContainer", 8)
	return value


func _clear(next: String) -> void:
	path = next
	if is_instance_valid(screen):
		remove_child(screen)
		screen.queue_free()
	screen = Control.new()
	add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fill := ColorRect.new()
	fill.color = OUTER
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(fill)
	fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _frame(horizontal := 28, vertical := 22) -> VBoxContainer:
	var margin := MarginContainer.new()
	screen.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, horizontal)
	for side: String in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, vertical)
	return _column(margin)


func _column(parent: Node) -> VBoxContainer:
	var box := VBoxContainer.new()
	parent.add_child(box)
	return box


func _row(parent: Node) -> HBoxContainer:
	var box := HBoxContainer.new()
	parent.add_child(box)
	return box


func _panel(parent: Node, inset := 16) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(PANEL, BORDER, inset))
	parent.add_child(panel)
	return _column(panel)


func _label(parent: Node, value: String, font_size := 17, color := CREAM, wrap := false) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _button(parent: Node, value: String, action: Callable, primary := false) -> Button:
	var button := Button.new()
	button.text = value
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(action)
	if primary:
		button.add_theme_stylebox_override("normal", _style(Color("#d2aa67"), Color("#f3cf8b"), 10))
		button.add_theme_stylebox_override("hover", _style(Color("#eed096"), GOLD, 10))
		button.add_theme_color_override("font_color", OUTER)
		button.add_theme_color_override("font_hover_color", OUTER)
	parent.add_child(button)
	return button


func _texture_rect(parent: Node, art: Texture2D, minimum: Vector2, stretch := TextureRect.STRETCH_KEEP_ASPECT_CENTERED) -> TextureRect:
	var image := TextureRect.new()
	image.texture = art
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = stretch
	image.custom_minimum_size = minimum
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(image)
	return image


func _spacer(parent: Node, horizontal := true) -> void:
	var space := Control.new()
	if horizontal:
		space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(space)


func _separator(parent: Node) -> void:
	parent.add_child(HSeparator.new())


func _scroll(parent: Node) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var body := _column(scroll)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return body


func _nav(parent: Node, name: String, subtitle: String) -> HBoxContainer:
	var bar := _row(parent)
	var titles := _column(bar)
	_label(titles, subtitle, 13, GOLD)
	_label(titles, name, 31)
	_spacer(bar)
	return bar


func show_menu() -> void:
	_clear("menu")
	var art := _texture_rect(screen, Game.texture("assets/menu-bright.png"), Vector2.ZERO, TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color("#121c19a0")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layout := _frame(72, 46)
	_label(layout, "실바렌 왕국", 20, GOLD)
	_spacer(layout, false)
	var line := _row(layout)
	var content := _panel(line, 30)
	content.custom_minimum_size.x = 470
	_label(content, Game.TITLE, 36)
	_label(content, "모험가의 외형과 장비를 정해 보세요.", 18, MUTED)
	_separator(content)
	_button(content, "모험가 만들기", new_character, true)
	_spacer(line)
	_spacer(layout, false)


func new_character() -> void:
	var attributes := {}
	for attr: Array in Game.data.attributes:
		attributes[attr[0]] = 5
	identity = {"name": "", "age": 20, "gender": 0, "skin": 1, "eye": 1, "hair": 1, "color": 0, "armor": "Shirt", "weapon": {}, "attributes": attributes}
	walking = false
	sheet.refresh()
	selected_city = 1
	selected_item = {}
	show_creator()


func show_creator() -> void:
	_clear("creator")
	var shell := _frame()
	var nav := _nav(shell, "모험가 만들기", Game.TITLE)
	_button(nav, "메인 메뉴", show_menu)
	var body := _row(shell)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var profile := _panel(body)
	profile.custom_minimum_size.x = 320
	var detail := _scroll(body)
	_label(profile, "모험가", 23, GOLD)
	var stage := PanelContainer.new()
	stage.add_theme_stylebox_override("panel", _style(OUTER, BORDER, 0))
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	profile.add_child(stage)
	var preview := AdventurerPreview.new()
	preview.custom_minimum_size = Vector2(300, 200)
	preview.appearance = identity
	stage.add_child(preview)
	preview.set_walking(walking)
	var motion := _row(profile)
	var motions := ButtonGroup.new()
	for title: String in ["대기", "걷기"]:
		var moving := title == "걷기"
		var button := _button(motion, title, func():
			walking = moving
			preview.set_walking(moving)
		)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.button_group = motions
		button.button_pressed = moving == walking
	_separator(profile)
	_label(profile, "이름", 15, MUTED)
	var name_input := LineEdit.new()
	name_input.text = identity.name
	name_input.placeholder_text = "모험가 이름"
	name_input.max_length = 12
	var naming := _row(profile)
	name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	naming.add_child(name_input)
	if OS.has_feature("web"):
		_button(naming, "한글 입력", func():
			var window := JavaScriptBridge.get_interface("window")
			var entered: Variant = window.prompt("모험가 이름을 입력하세요", name_input.text)
			if entered is String:
				var value: String = entered.strip_edges().left(12)
				name_input.text = value
				name_input.text_changed.emit(value)
		)
	var basics := _row(profile)
	_label(basics, "나이", 16, MUTED)
	var age := SpinBox.new()
	age.min_value = 14
	age.max_value = 40
	age.value = identity.age
	basics.add_child(age)
	age.value_changed.connect(func(value: float): identity.age = int(value))
	_spacer(basics)
	var gender := OptionButton.new()
	gender.add_item("남성")
	gender.add_item("여성")
	gender.select(identity.gender)
	basics.add_child(gender)
	gender.item_selected.connect(func(index: int):
		identity.gender = index
		identity.hair = mini(identity.hair, 7 if index == 0 else 8)
		show_creator()
	)
	name_input.text_changed.connect(func(value: String): identity.name = value)
	var appearance := _panel(detail)
	_label(appearance, "얼굴과 머리", 22, GOLD)
	var selectors := GridContainer.new()
	selectors.columns = 2
	appearance.add_child(selectors)
	var root_path := AdventurerPreview.ROOT
	var faces: Array[String] = []
	var eyes: Array[String] = []
	var hair: Array[String] = ["머리카락 없음"]
	for i in range(1, 8):
		faces.append("얼굴 %d" % i)
	for i in range(1, 9):
		eyes.append("눈 %d" % i)
	for i in range(1, 8 if identity.gender == 0 else 9):
		hair.append("머리 %d" % i)
	_appearance_arrows(selectors, preview, "얼굴", "skin", faces, 1)
	_appearance_arrows(selectors, preview, "눈", "eye", eyes, 1)
	_appearance_arrows(selectors, preview, "머리 모양", "hair", hair, 0)
	_appearance_arrows(selectors, preview, "머리 색", "color", AdventurerPreview.COLOR_NAMES, 0)
	var equipment := _panel(detail)
	_label(equipment, "착용 장비", 22, GOLD)
	var equip_grid := GridContainer.new()
	equip_grid.columns = 2
	equipment.add_child(equip_grid)
	var armor := _option(equip_grid, "의상 · 방어구")
	armor.item_selected.connect(func(index: int): identity.armor = armor.get_item_metadata(index))
	var weapons := _option(equip_grid, "무기")
	var status := _label(equipment, "", 14, MUTED, true)
	var populate := func():
		armor.clear()
		for id: String in sheet.armor:
			armor.add_icon_item(Game.texture(root_path + "Armor/%s/1.png" % id), sheet.armor[id])
			var index := armor.item_count - 1
			armor.set_item_metadata(index, id)
			if id == identity.armor:
				armor.select(index)
		if armor.selected >= 0:
			identity.armor = armor.get_item_metadata(armor.selected)
		weapons.clear()
		weapons.add_item("맨손")
		var selected := 0
		for id: String in sheet.weapons:
			var item: Dictionary = sheet.weapons[id]
			weapons.add_icon_item(Game.texture(root_path + item.path + ".png"), item.label)
			var index := weapons.item_count - 1
			weapons.set_item_metadata(index, id)
			if identity.weapon.get("path") == item.path:
				selected = index
		weapons.select(selected)
		identity.weapon = {} if selected == 0 else sheet.weapons[weapons.get_item_metadata(selected)]
		status.text = sheet.message
	populate.call()
	sheet.updated.connect(populate)
	weapons.tree_exiting.connect(func(): sheet.updated.disconnect(populate), CONNECT_ONE_SHOT)
	weapons.item_selected.connect(func(index: int):
		identity.weapon = {} if index == 0 else sheet.weapons[weapons.get_item_metadata(index)]
	)
	var sheet_tools := _row(equipment)
	_button(sheet_tools, "시트 새로고침", sheet.refresh)
	_button(sheet_tools, "시트 붙여넣기", _paste_sheet)
	var attributes := _panel(detail)
	var heading := _row(attributes)
	_label(heading, "능력치", 22)
	_spacer(heading)
	var remaining := _label(heading, "", 17, GOLD)
	var stats_row := GridContainer.new()
	stats_row.columns = 4
	attributes.add_child(stats_row)
	var numbers: Dictionary = {}
	var points_refresh := func():
		var points := 10
		for key: String in identity.attributes:
			points -= int(identity.attributes[key]) - 5
			if numbers.has(key):
				numbers[key].text = str(identity.attributes[key])
		remaining.text = "남은 능력치 점수  %d / 10" % points
	for entry: Array in Game.data.attributes:
		var key: String = entry[0]
		var cell := _column(stats_row)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_label(cell, entry[1], 15, MUTED)
		var controls := _row(cell)
		_button(controls, "-", func():
			if int(identity.attributes[key]) > 5:
				identity.attributes[key] -= 1
				points_refresh.call()
		)
		numbers[key] = _label(controls, "", 18)
		_button(controls, "+", func():
			var used := 0
			for value in identity.attributes.values():
				used += int(value) - 5
			if used < 10:
				identity.attributes[key] += 1
				points_refresh.call()
		)
	points_refresh.call()


func _appearance_arrows(parent: Control, preview: Control, title: String, key: String, labels: Array, first: int) -> void:
	var cell := _column(parent)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(cell, title, 15, MUTED)
	var row := _row(cell)
	var value := _label(row, labels[int(identity[key]) - first])
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for step: int in [-1, 1]:
		var arrow := _button(row, "◀" if step < 0 else "▶", func():
			var index := posmod(int(identity[key]) - first + step, labels.size())
			identity[key] = index + first
			value.text = labels[index]
			preview.queue_redraw()
		)
		arrow.tooltip_text = title + (" 이전" if step < 0 else " 다음")
		if step < 0:
			row.move_child(arrow, 0)


func _option(parent: Control, title: String) -> OptionButton:
	var cell := _column(parent)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(cell, title, 15, MUTED)
	var option := OptionButton.new()
	cell.add_child(option)
	return option


func _receive_web_sheet(args: Array) -> void:
	if path == "creator" and args.size() == 1 and args[0] is String:
		sheet.read_table(args[0])


func _paste_sheet() -> void:
	if OS.has_feature("web"):
		if web_paste_callback == null:
			web_paste_callback = JavaScriptBridge.create_callback(_receive_web_sheet)
			JavaScriptBridge.eval(FileAccess.get_file_as_string("res://web/weapon_paste.js"), true)
		var window := JavaScriptBridge.get_interface("window")
		window.openSylvarenWeaponSheet(web_paste_callback)
		return
	var dialog := AcceptDialog.new()
	dialog.title = "무기 시트 붙여넣기"
	dialog.ok_button_text = "적용"
	dialog.add_cancel_button("취소")
	screen.add_child(dialog)
	var box := _column(dialog)
	_label(box, "무기 탭에서 ID 제목 행과 무기 행을 함께 복사하세요.", 16)
	var input := TextEdit.new()
	input.custom_minimum_size = Vector2(480, 200)
	box.add_child(input)
	dialog.confirmed.connect(func(): sheet.read_table(input.text))
	dialog.visibility_changed.connect(func():
		if not dialog.visible: dialog.queue_free()
	)
	dialog.popup_centered()
	input.grab_focus()


func show_world() -> void:
	_clear("world")
	_world(false)


func show_city(section := "overview") -> void:
	service = section
	_clear("city")
	_world(true)


func _world(in_game: bool) -> void:
	var shell := _frame()
	var nav := _nav(shell, "실바렌 왕국", Game.TITLE)
	if in_game:
		_label(nav, Game.date_label(), 16, MUTED)
		_button(nav, "저장", show_save)
		_button(nav, "메인 메뉴", confirm_menu)
	else:
		_button(nav, "캐릭터 편집", show_creator)
	var body := _row(shell)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := _panel(body, 12)
	(left.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var map_header := _row(left)
	_label(map_header, "왕국 지도", 19, GOLD)
	_spacer(map_header)
	_label(map_header, "14개 도시", 14, MUTED)
	var map := KingdomMap.new()
	map.custom_minimum_size = Vector2(580, 490)
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(map)
	map.selected = selected_city
	map.current = int(Game.player.city) if in_game else 0
	map.city_selected.connect(_city_select.bind(in_game))
	var chooser := _row(left)
	_label(chooser, "도시", 15, MUTED)
	var option := OptionButton.new()
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chooser.add_child(option)
	for city: Dictionary in Game.data.map.cities:
		option.add_item(city.name, int(city.id))
		if int(city.id) == selected_city:
			option.select(option.item_count - 1)
	option.item_selected.connect(func(index: int): _city_select(option.get_item_id(index), in_game))
	var right := _panel(body, 17)
	right.custom_minimum_size.x = 426
	if not note.is_empty():
		_label(right, note, 15, GOLD, true)
		note = ""
	if not in_game or selected_city != int(Game.player.city):
		_city_detail(right, in_game)
		return
	_profile(right)
	_separator(right)
	var buttons := _row(right)
	for entry: Array in [["overview", "도시"], ["character", "캐릭터"], ["inventory", "인벤토리"], ["journal", "일지"]]:
		var button := _button(buttons, entry[1], show_city.bind(entry[0]), service == entry[0])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	match service:
		"overview": _city_services(right)
		"character": _character(right)
		"inventory": _inventory(right)
		"journal": _journal(right)
		"inn": _inn(right)
		"guild": _guild(right)
		"shops": _shop(right)
		"explore": _explore(right)
		"craft": _craft(right)
		"square": _square(right)


func _city_select(id: int, in_game: bool) -> void:
	selected_city = id
	if in_game:
		show_city()
	else:
		show_world()


func _city_detail(parent: Node, in_game: bool) -> void:
	var city := Game.city(selected_city)
	_label(parent, city.englishName.to_upper(), 14, GOLD)
	_label(parent, city.name, 38)
	_label(parent, city.description, 19, MUTED, true)
	_spacer(parent, false)
	if in_game:
		var days := Game.travel_days(selected_city)
		if days > 0:
			_label(parent, "도로로 이동 · %d일 소요" % days, 16, GOLD)
		else:
			_label(parent, "연결된 도로가 없습니다.", 16, MUTED)
		_button(parent, "현재 도시로 돌아가기", _city_select.bind(int(Game.player.city), true))
		var travel := _button(parent, "이 도시로 이동", func():
			if Game.travel(selected_city):
				show_city()
		, true)
		travel.disabled = days == 0
	else:
		_label(parent, "%s의 첫 여정" % identity.name.strip_edges(), 17, MUTED)
		_button(parent, "이 도시에서 시작", func():
			identity.name = identity.name.strip_edges()
			Game.start(identity, selected_city)
			show_city()
		, true)


func _profile(parent: Node) -> void:
	var profile := _row(parent)
	_texture_rect(profile, Game.portrait(Game.player.look), Vector2(54, 64))
	var data_box := _column(profile)
	data_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(data_box, "%s  ·  %d세" % [Game.player.name, Game.player.age], 21)
	_label(data_box, "%s  /  %s등급" % [Game.city(Game.player.city).name, Game.player.adventurerRank], 15, GOLD)
	_label(profile, "%d 실링" % Game.player.gold, 17, GOLD)
	var stats := Game.stats()
	var vitals := _row(parent)
	for key: String in ["hp", "sp", "mp"]:
		_label(vitals, "%s %d / %d" % [key.to_upper(), Game.player[key], stats[key]], 14, MUTED)
	_spacer(vitals)
	_label(vitals, "행동력 %d / %d" % [Game.player.actionPoints, stats.actionPoints], 14, GOLD)


func _city_services(parent: Node) -> void:
	_label(parent, Game.city(Game.player.city).name, 29)
	_label(parent, Game.city(Game.player.city).description, 16, MUTED, true)
	var grid := GridContainer.new()
	grid.columns = 2
	parent.add_child(grid)
	for destination: Array in [
		["explore", "탐험"], ["guild", "길드"], ["inn", "여관"], ["shops", "상점"],
		["craft", "제작"], ["square", "광장"],
	]:
		var button := _button(grid, destination[1], show_city.bind(destination[0]), destination[0] == "explore")
		button.custom_minimum_size.y = 57
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _character(parent: Node) -> void:
	var body := _scroll(parent)
	var stats := Game.stats()
	_label(body, "Lv. %d  ·  경험치 %d / %d" % [Game.level(), Game.player.experience, Game.level_cost()], 21, GOLD)
	_label(body, "공격력 %d   방어력 %d   마법 공격력 %d" % [stats.attack, stats.defense, stats.magicAttack], 15, MUTED)
	var grid := GridContainer.new()
	grid.columns = 2
	body.add_child(grid)
	for entry: Array in Game.data.attributes:
		var key: String = entry[0]
		var row := _row(grid)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_label(row, "%s  %d" % [entry[1], Game.player.attributes[key]], 17)
		_spacer(row)
		var plus := _button(row, "+", func():
			if Game.advance_attribute(key):
				show_city("character")
		)
		plus.disabled = int(Game.player.experience) <= Game.level_cost()
	_separator(body)
	_label(body, "보유 기술", 19, GOLD)
	var quick := GridContainer.new()
	quick.columns = 2
	body.add_child(quick)
	for index in range(10):
		var slot := OptionButton.new()
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.add_item("%d · 비어 있음" % ((index + 1) % 10))
		slot.set_item_metadata(0, null)
		var current: Variant = Game.player.quickSlots[index]
		for key: String in Game.player.activeSkills:
			if Game.data.active.has(key):
				var skill: Dictionary = Game.data.active[key]
				slot.add_item("%d · %s" % [(index + 1) % 10, skill.name])
				slot.set_item_metadata(slot.item_count - 1, "skill:" + key)
				if current == "skill:" + key:
					slot.select(slot.item_count - 1)
		quick.add_child(slot)
		slot.item_selected.connect(func(choice: int): Game.player.quickSlots[index] = slot.get_item_metadata(choice))


func _journal(parent: Node) -> void:
	var body := _scroll(parent)
	_label(body, "여정 일지", 22, GOLD)
	for entry: String in Game.log_entries:
		_label(body, entry, 16, CREAM, true)


func _inventory(parent: Node) -> void:
	var body := _scroll(parent)
	var bag := preload("res://scripts/bag_grid.gd").new()
	bag.selected = selected_item
	bag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(bag)
	var select := func(item: Dictionary):
		selected_item = item
		show_city("inventory")
	bag.item_selected.connect(select)
	bag.item_moved.connect(select)
	var equipment := GridContainer.new()
	equipment.columns = 3
	body.add_child(equipment)
	for entry: Array in Game.data.slots:
		var item := Game.item_at_slot(entry[0])
		var value: String = entry[1] if item.is_empty() else str(Game.data.items[item.type].name)
		var button := _button(equipment, value, select.bind(item))
		button.add_theme_font_size_override("font_size", 13)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.disabled = item.is_empty()
	if selected_item.is_empty():
		return
	_item_detail(body, selected_item.type, selected_item)
	var action := _row(body)
	if selected_item.has("slot"):
		_button(action, "장착 해제", _inventory_action.bind("unequip"))
	elif Game.data.items[selected_item.type].get("category") in ["equipment", "ammo"]:
		_button(action, "장착", _inventory_action.bind("equip"), true)
	elif Game.data.items[selected_item.type].has("heal") or Game.data.items[selected_item.type].has("learnSkill"):
		_button(action, "사용", _inventory_action.bind("use"), true)
	if selected_item.has("slot"):
		return
	_button(action, "판매 상점", show_city.bind("shops"))


func _inventory_action(action: String) -> void:
	var ok := false
	match action:
		"equip": ok = Game.equip(selected_item)
		"unequip": ok = Game.unequip(selected_item)
		"use": ok = Game.use_item(selected_item)
	note = "가방 공간, 장착 조건 또는 회복 수치를 확인하세요." if not ok else "인벤토리를 갱신했습니다."
	if action == "use" and ok:
		selected_item = {}
	show_city("inventory")


func _item_detail(parent: Node, type: String, instance := {}) -> void:
	var item: Dictionary = Game.data.items[type]
	var row := _row(parent)
	var image := Game.texture(item.get("image", ""))
	if image:
		_texture_rect(row, image, Vector2(44, 50))
	var column := _column(row)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(column, "%s  ·  %s등급" % [item.name, item.get("grade", "G")], 17, GOLD, true)
	if item.has("effect"):
		_label(column, item.effect, 15, MUTED, true)
	if int(item.get("maxDurability", 0)) > 0:
		_label(column, "내구도 %d / %d" % [instance.get("durability", item.maxDurability), item.maxDurability], 14, MUTED)
	_label(column, "기준가 %d 실링" % item.get("price", 0), 14, MUTED)


func _inn(parent: Node) -> void:
	_label(parent, "여관", 24, GOLD)
	_label(parent, "1일 40실링 · 행동력 20 회복", 17, MUTED)
	var missing := int(Game.stats().actionPoints) - int(Game.player.actionPoints)
	var max_days := mini(ceili(missing / 20.0), floori(float(Game.player.gold) / 40))
	if max_days < 1:
		_label(parent, "이미 행동력이 가득 찼습니다." if missing == 0 else "숙박비가 부족합니다.", 16, MUTED)
	else:
		var days := SpinBox.new()
		days.min_value = 1
		days.max_value = max_days
		parent.add_child(days)
		_button(parent, "휴식", func():
			Game.rest(int(days.value))
			show_city("inn")
		, true)
	_button(parent, "여관에서 거래", func():
		merchant = "inn"
		selected_stock = ""
		show_city("shops")
	)


func _guild(parent: Node) -> void:
	var row := _row(parent)
	_texture_rect(row, Game.texture("assets/npcs/guild-receptionist.png"), Vector2(70, 78))
	var column := _column(row)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(column, "모험가 길드", 24, GOLD)
	_label(column, "의뢰 게시판", 16, MUTED)
	var quest: Dictionary = Game.player.quest
	if quest.is_empty():
		var target := ""
		for region: Dictionary in Game.data.regions:
			if int(region.city) == int(Game.player.city):
				target = _monster_id(region.monsters[0])
				break
		if target.is_empty():
			_label(parent, "이 도시에 게시된 토벌 의뢰가 없습니다.", 16, MUTED, true)
			return
		_label(parent, "%s %d마리 토벌 · 보상 100 실링" % [Game.data.monsters[target].name, Game.QUEST_TARGET], 17, CREAM, true)
		_button(parent, "의뢰 수락", func():
			Game.player.quest = {"target": target, "kills": 0, "city": Game.player.city}
			Game.record("길드의 토벌 의뢰를 수락했습니다.")
			show_city("guild")
		, true)
	else:
		_label(parent, "%s 토벌  %d / %d" % [Game.data.monsters[quest.target].name, quest.kills, Game.QUEST_TARGET], 18)
		_label(parent, "보고처 · %s" % Game.city(quest.city).name, 15, MUTED)
		var claim := _button(parent, "완료 보고", func():
			Game.player.gold += 100
			var id := str(int(Game.player.city))
			Game.player.cityReputation[id] = mini(99999, int(Game.player.cityReputation.get(id, 0)) + 25)
			Game.player.quest = {}
			Game.record("토벌 의뢰 완료 · 100 실링")
			show_city("guild")
		, true)
		claim.disabled = int(quest.kills) < Game.QUEST_TARGET or int(quest.city) != int(Game.player.city)


func _monster_id(name: String) -> String:
	for key: String in Game.data.monsters:
		if Game.data.monsters[key].name == name:
			return key
	return ""


func _shop(parent: Node) -> void:
	var body := _scroll(parent)
	var choice := OptionButton.new()
	for key: String in Game.data.merchants:
		choice.add_item(Game.data.merchants[key])
		choice.set_item_metadata(choice.item_count - 1, key)
		if key == merchant:
			choice.select(choice.item_count - 1)
	body.add_child(choice)
	choice.item_selected.connect(func(index: int):
		merchant = choice.get_item_metadata(index)
		selected_stock = ""
		show_city("shops")
	)
	var stock := Game.stock(merchant)
	if not stock.is_empty():
		var catalog := OptionButton.new()
		catalog.add_item("구입할 물품 선택")
		for type: String in stock:
			var item: Dictionary = Game.data.items[type]
			catalog.add_item("%s · %d 실링" % [item.name, item.price])
			if type == selected_stock:
				catalog.select(catalog.item_count - 1)
		body.add_child(catalog)
		catalog.item_selected.connect(func(index: int):
			selected_stock = stock[index - 1] if index > 0 else ""
			show_city("shops")
		)
		if stock.has(selected_stock):
			_item_detail(body, selected_stock)
			var buy := _button(body, "구입", func():
				if not Game.buy(merchant, selected_stock):
					note = "가방에 빈 공간이 있는지 확인하세요."
				show_city("shops")
			, true)
			buy.disabled = int(Game.player.gold) < int(Game.data.items[selected_stock].price)
	else:
		_label(body, "구입할 수 있는 물품이 없습니다.", 15, MUTED)
	_separator(body)
	_label(body, "내 가방에서 판매", 18, GOLD)
	for item: Dictionary in Game.player.items:
		if not item.has("slot"):
			_button(body, "%s 판매" % Game.data.items[item.type].name, func():
				if Game.sell(merchant, item):
					selected_item = {}
				show_city("shops")
			)


func _craft(parent: Node) -> void:
	var body := _scroll(parent)
	_label(body, "제작", 23, GOLD)
	var choice := OptionButton.new()
	choice.add_item("제작법 선택")
	var recipes: Array[Dictionary] = []
	for recipe: Dictionary in Game.data.recipes:
		if not Game.data.items.has(recipe.type):
			continue
		recipes.append(recipe)
		choice.add_item("%s · %s" % [Game.data.items[recipe.type].name, recipe.place])
		if recipe.id == selected_recipe:
			choice.select(choice.item_count - 1)
	body.add_child(choice)
	choice.item_selected.connect(func(index: int):
		selected_recipe = recipes[index - 1].id if index > 0 else ""
		show_city("craft")
	)
	if choice.selected < 1:
		return
	var recipe: Dictionary = recipes[choice.selected - 1]
	var skill: Dictionary = Game.player.skills.get(recipe.skill, {"level": 0})
	var qualified := int(skill.level) + 1 >= int(recipe.requiredLevel)
	var material_ids: Dictionary = {}
	_label(body, "%s  Lv. %d / %d" % [recipe.skillName, int(skill.level) + 1, recipe.requiredLevel], 16, GOLD)
	for material: Dictionary in recipe.materials:
		var found := ""
		for type: String in Game.data.items:
			if Game.data.items[type].name == material.name:
				found = type
				break
		var owned := Game.quantity(found)
		qualified = qualified and owned >= int(material.count)
		material_ids[found] = int(material.count)
		_label(body, "%s  %d / %d" % [material.name, owned, material.count], 16)
	var craft := _button(body, "제작하기", func():
		var before: Array = Game.player.items.duplicate(true)
		for type: String in material_ids:
			for unit in range(material_ids[type]):
				Game.consume_type(type)
		if Game.add_item(recipe.type):
			Game.practice(recipe.skill, 10)
			Game.record("%s 제작" % Game.data.items[recipe.type].name)
		else:
			Game.player.items = before
			note = "가방에 빈 공간이 부족합니다."
		selected_item = {}
		show_city("craft")
	, true)
	craft.disabled = not qualified


func _square(parent: Node) -> void:
	var body := _scroll(parent)
	_label(body, "광장", 23, GOLD)
	var found := false
	for npc: Dictionary in Game.data.npcs:
		if int(npc.city) != int(Game.player.city):
			continue
		found = true
		_label(body, "%s  ·  %s" % [npc.name, npc.status], 18)
		_label(body, "%d세 / %s / 모험가 %s등급" % [npc.age, npc.personality, npc.adventurerRank], 14, MUTED)
	if not found:
		_label(body, "광장에 알려진 인물이 없습니다.", 16, MUTED)


func _explore(parent: Node) -> void:
	var body := _scroll(parent)
	_label(body, "탐험 지역", 23, GOLD)
	var found := false
	for region: Dictionary in Game.data.regions:
		if int(region.city) != int(Game.player.city):
			continue
		found = true
		var card := _panel(body, 10)
		_label(card, "%s  ·  %s  %s" % [region.name, region.type, "난이도 %d" % int(region.stars)], 17, GOLD)
		_label(card, " / ".join(region.monsters), 14, MUTED, true)
		_button(card, "입장", start_field.bind(region), true)
	if not found:
		_label(body, "이 도시에서 출발하는 탐험 지역이 없습니다.", 16, MUTED, true)


func start_field(region: Dictionary) -> void:
	if int(Game.player.actionPoints) <= 0:
		note = "행동력이 부족합니다. 여관에서 휴식하세요."
		show_city("explore")
		return
	_clear("field")
	field = Expedition.new()
	field.region = region
	field.returned.connect(func():
		selected_city = int(Game.player.city)
		selected_item = {}
		show_city()
	)
	screen.add_child(field)
	field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func show_save() -> void:
	_show_slots(true)


func show_load() -> void:
	_show_slots(false)


func _show_slots(saving: bool) -> void:
	_clear("slots")
	var shell := _frame(110, 60)
	var nav := _nav(shell, "여정 저장" if saving else "이어하기", Game.TITLE)
	_button(nav, "뒤로", show_city if saving else show_menu)
	var file := Game.slots()
	for slot in range(1, 4):
		var card := _panel(shell, 17)
		var value: Dictionary = file.get_value("slot_%d" % slot, "player", {})
		_label(card, "슬롯 %d" % slot, 22, GOLD)
		_label(card, "빈 슬롯" if value.is_empty() else "%s · %s" % [value.name, Game.city(value.city).name], 17, MUTED)
		var action := _button(card, "저장" if saving else "불러오기", func():
			if saving:
				if value.is_empty():
					_save(slot)
				else:
					_confirm("슬롯 %d의 기존 여정을 덮어쓸까요?" % slot, _save.bind(slot))
			elif Game.load_slot(slot):
				selected_city = int(Game.player.city)
				selected_item = {}
				show_city()
		, true)
		action.disabled = not saving and value.is_empty()


func _save(slot: int) -> void:
	note = "슬롯 %d에 여정을 저장했습니다." % slot if Game.save_slot(slot) == OK else "저장하지 못했습니다."
	selected_city = int(Game.player.city)
	show_city()


func _confirm(message: String, action: Callable) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = Game.TITLE
	dialog.dialog_text = message
	dialog.ok_button_text = "확인"
	dialog.cancel_button_text = "취소"
	screen.add_child(dialog)
	dialog.confirmed.connect(action)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(390, 130))


func confirm_menu() -> void:
	_confirm("저장하지 않은 여정은 사라집니다. 메인 메뉴로 돌아갈까요?", show_menu)
