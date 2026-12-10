extends Control

const AdventurerPreview := preload("res://scripts/adventurer_preview.gd")
const CharacterInfo := preload("res://scripts/character_info.gd")
const CreatorPresets := preload("res://scripts/creator_presets.gd")
const WeaponSheet := preload("res://scripts/weapon_sheet.gd")
const KingdomMap := preload("res://scripts/kingdom_map.gd")
const Expedition := preload("res://scripts/expedition.gd")
const BagGrid := preload("res://scripts/bag_grid.gd")
const FONT: Font = preload("res://assets/fonts/PFStardust3-Bold.ttf")
const CREAM := Color("#f6ebce")
const INK := Color("#3b2b1d")
const MUTED := Color("#63503a")
const OCHRE := Color("#69421e")
const GOLD := Color("#e8bd73")
const OUTER := Color("#101d18")
const DARK_BROWN := Color("#4b3022")
const STAT_VALUE := Color("#c59a64")
const IVORY := Color("#fff3d8")
const STAT_SIZE := Vector2(52, 40)
const PERSONAL_SECTIONS := ["character", "inventory", "journal", "companions"]
const MODAL_SCRIM := Color(0, 0, 0, 0.25) # 75% transparent.
const FIELD := Color("#21342a")

# Rows and columns of the 24 px button atlas.
enum ButtonTone { BROWN, GOLDEN, MUTED_GRAY, IVORY_FACE, AMBER, ROSE, SAGE }
enum ButtonFace { RAISED, HOVER, DOWN }

var sheet := WeaponSheet.new()
var walking := false
var screen: Control
var selected_city := 1
var identity: Dictionary = {}
var path := "menu"
var service := "overview"
var merchant := "smith"
var stock_page := 0
var selected_item: Dictionary = {}
var selected_stock := ""
var selected_recipe := ""
var note := ""
var world_menu_popup: PopupPanel
var personal_popup: PopupPanel
var field: Control
var fading := false


func _ready() -> void:
	add_child(sheet)
	sheet.updated.connect(_sync_catalog)
	_sync_catalog()
	theme = _theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	show_menu()


func _sync_catalog() -> void:
	Game.sync_equipment(sheet.weapons, sheet.armor, sheet.helmets)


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


func _skin(asset: String, slice: int, padding: int, tint := Color.WHITE) -> StyleBoxTexture:
	var skin := StyleBoxTexture.new()
	skin.texture = load("res://resource/UI/" + asset + ".png")
	skin.modulate_color = tint
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		skin.set_texture_margin(side, slice)
		skin.set_content_margin(side, padding)
	return skin


func _button_skin(tone: ButtonTone, face: ButtonFace, padding: int) -> StyleBoxTexture:
	var skin := _skin("button_faces", 11, padding)
	skin.region_rect = Rect2(int(face) * 24, int(tone) * 24, 24, 24)
	return skin


func _theme() -> Theme:
	var value := Theme.new()
	value.default_font = FONT
	value.default_font_size = 18
	value.set_color("font_color", "Label", INK)
	var paper := _skin("paper_frame", 10, 14)
	value.set_stylebox("panel", "PanelContainer", paper)
	var popup := _skin("popup_frame", 11, 14)
	value.set_stylebox("panel", "AcceptDialog", _skin("popup_frame", 11, 20))
	value.set_stylebox("panel", "PopupMenu", popup)
	value.set_stylebox("panel", "PopupPanel", popup)
	value.set_stylebox("panel", "TooltipPanel", popup)
	value.set_color("font_color", "AcceptDialog", INK)
	value.set_color("font_color", "TooltipLabel", INK)
	value.set_color("font_color", "PopupMenu", INK)
	value.set_color("font_hover_color", "PopupMenu", CREAM)
	value.set_stylebox("hover", "PopupMenu", _skin("title_plate", 4, 6))
	var normal := _button_skin(ButtonTone.BROWN, ButtonFace.RAISED, 8)
	var hover := _button_skin(ButtonTone.BROWN, ButtonFace.HOVER, 8)
	var pressed := _button_skin(ButtonTone.BROWN, ButtonFace.DOWN, 8)
	for kind: String in ["Button", "OptionButton", "CheckButton"]:
		value.set_color("font_color", kind, CREAM)
		value.set_color("font_hover_color", kind, Color.WHITE)
		value.set_color("font_pressed_color", kind, Color.WHITE)
		value.set_color("font_hover_pressed_color", kind, Color.WHITE)
		value.set_color("font_disabled_color", kind, Color("#151810"))
		value.set_stylebox("normal", kind, normal)
		value.set_stylebox("hover", kind, hover)
		value.set_stylebox("pressed", kind, pressed)
		value.set_stylebox("hover_pressed", kind, pressed)
		value.set_stylebox("disabled", kind, _button_skin(ButtonTone.MUTED_GRAY, ButtonFace.DOWN, 8))
		value.set_stylebox("focus", kind, _style(Color.TRANSPARENT, GOLD, 0, 2))
	value.set_type_variation("CreatorChoice", "Button")
	value.set_stylebox("normal", "CreatorChoice", _button_skin(ButtonTone.IVORY_FACE, ButtonFace.RAISED, 8))
	value.set_stylebox("hover", "CreatorChoice", _button_skin(ButtonTone.IVORY_FACE, ButtonFace.HOVER, 8))
	var selected := _button_skin(ButtonTone.AMBER, ButtonFace.DOWN, 8)
	value.set_stylebox("pressed", "CreatorChoice", selected)
	value.set_stylebox("hover_pressed", "CreatorChoice", selected)
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		value.set_color(color_name, "CreatorChoice", INK)
	value.set_stylebox("normal", "LineEdit", _skin("inset", 5, 9, FIELD))
	value.set_color("font_color", "LineEdit", CREAM)
	value.set_color("font_placeholder_color", "LineEdit", Color("#c1bcab"))
	value.set_stylebox("background", "ProgressBar", _skin("meter", 3, 0, FIELD))
	value.set_stylebox("fill", "ProgressBar", _skin("meter", 3, 0, Color("#90b583")))
	value.set_stylebox("slider", "HSlider", _skin("meter", 3, 3, MUTED))
	value.set_stylebox("grabber_area", "HSlider", _skin("meter", 3, 3, Color("#90b583")))
	value.set_stylebox("grabber_area_highlight", "HSlider", _skin("meter", 3, 3, Color("#90b583")))
	var knob := preload("res://resource/UI/slider_knob.png")
	value.set_icon("grabber", "HSlider", knob)
	value.set_icon("grabber_highlight", "HSlider", knob)
	value.set_constant("separation", "VBoxContainer", 9)
	value.set_constant("separation", "HBoxContainer", 9)
	value.set_constant("h_separation", "GridContainer", 8)
	value.set_constant("v_separation", "GridContainer", 8)
	return value


func _transition(change_scene: Callable) -> void:
	if fading:
		return
	fading = true
	var curtain := ColorRect.new()
	curtain.color = Color.BLACK
	curtain.modulate.a = 0.0
	curtain.z_index = 100
	curtain.focus_mode = Control.FOCUS_ALL
	add_child(curtain)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for child in screen.get_children():
		if child is PopupPanel:
			child.hide()
	curtain.grab_focus()
	screen.process_mode = Node.PROCESS_MODE_DISABLED
	var fade := create_tween().set_trans(Tween.TRANS_SINE)
	fade.tween_property(curtain, "modulate:a", 1.0, 0.23)
	await fade.finished
	change_scene.call()
	screen.process_mode = Node.PROCESS_MODE_DISABLED
	move_child(curtain, -1)
	fade = create_tween().set_trans(Tween.TRANS_SINE)
	fade.tween_property(curtain, "modulate:a", 0.0, 0.27)
	await fade.finished
	screen.process_mode = Node.PROCESS_MODE_INHERIT
	curtain.queue_free()
	fading = false


func _clear(next: String) -> void:
	personal_popup = null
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
	panel.add_theme_stylebox_override("panel", _skin("paper_frame", 10, inset))
	parent.add_child(panel)
	return _column(panel)


func _label(parent: Node, value: String, font_size := 17, color := INK, wrap := false) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _title_panel(parent: Control, text: String, font_size: int) -> void:
	var panel := PanelContainer.new()
	var skin := _skin("title_plate", 4, 3)
	skin.content_margin_left = 9
	skin.content_margin_right = 9
	panel.add_theme_stylebox_override("panel", skin)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	parent.add_child(panel)
	_label(panel, text, font_size, Color.WHITE)


func _button(parent: Node, value: String, action: Callable, primary := false) -> Button:
	var button := Button.new()
	button.text = value
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if action.is_valid():
		button.pressed.connect(action, CONNECT_DEFERRED if parent.get_window() is PopupPanel else 0)
	if primary:
		button.add_theme_stylebox_override("normal", _button_skin(ButtonTone.GOLDEN, ButtonFace.RAISED, 10))
		button.add_theme_stylebox_override("hover", _button_skin(ButtonTone.GOLDEN, ButtonFace.HOVER, 10))
		button.add_theme_stylebox_override("pressed", _button_skin(ButtonTone.GOLDEN, ButtonFace.DOWN, 10))
		button.add_theme_color_override("font_pressed_color", INK)
		button.add_theme_color_override("font_color", OUTER)
		button.add_theme_color_override("font_hover_color", OUTER)
	parent.add_child(button)
	return button


func _stat_button(parent: Control, symbol: String, tone: ButtonTone, action: Callable) -> Button:
	var button := _button(parent, symbol, action)
	button.custom_minimum_size = STAT_SIZE
	button.add_theme_stylebox_override("normal", _button_skin(tone, ButtonFace.RAISED, 4))
	button.add_theme_stylebox_override("hover", _button_skin(tone, ButtonFace.HOVER, 4))
	button.add_theme_stylebox_override("pressed", _button_skin(tone, ButtonFace.DOWN, 4))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, INK)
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
	_label(titles, subtitle, 16, GOLD)
	if path == "creator":
		_title_panel(titles, name, 32)
	else:
		_label(titles, name, 32, CREAM)
	_spacer(bar)
	return bar


func show_menu() -> void:
	_clear("menu")
	var title := _label(screen, Game.TITLE, 64, CREAM)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	title.position.y -= 100
	var choices := _row(screen)
	choices.add_theme_constant_override("separation", 18)
	for caption: String in ["새게임", "불러오기", "종료하기"]:
		var active := caption == "새게임"
		var button := _button(choices, caption, new_character if active else Callable(), active)
		button.custom_minimum_size = Vector2(180, 100)
		button.add_theme_font_size_override("font_size", 28)
		button.disabled = not active
	choices.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	choices.offset_top = title.offset_bottom + 24
	choices.offset_bottom = choices.offset_top + 100
	var version := _label(screen, ProjectSettings.get_setting("application/config/version"), 16, CREAM)
	version.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	version.position.y -= 12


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


func show_creator(preset_message := "") -> void:
	_clear("creator")
	var shell := _frame()
	var nav := _nav(shell, "모험가 만들기", Game.TITLE)
	_button(nav, "저장된 게임 불러오기", show_load)
	_button(nav, "메인 메뉴", show_menu)
	var body := _row(shell)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var profile := _panel(body)
	profile.custom_minimum_size.x = 320
	profile.add_theme_constant_override("separation", 6)
	var profile_panel := profile.get_parent() as PanelContainer
	profile_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	profile_panel.custom_minimum_size.y = 586
	var detail := _scroll(body)
	_title_panel(profile, "모험가 외형", 23)
	var stage := PanelContainer.new()
	stage.add_theme_stylebox_override("panel", _skin("portrait_frame", 12, 0))
	stage.custom_minimum_size.y = 338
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
		button.theme_type_variation = &"CreatorChoice"
		button.button_group = motions
		button.button_pressed = moving == walking
	_separator(profile)
	var naming := _row(profile)
	_title_panel(naming, "이름", 16)
	var name_input := LineEdit.new()
	name_input.add_theme_stylebox_override("normal", _skin("inset", 5, 9, IVORY))
	name_input.add_theme_color_override("font_color", Color.BLACK)
	name_input.add_theme_color_override("caret_color", Color.BLACK)
	name_input.add_theme_color_override("font_placeholder_color", MUTED)
	name_input.text = identity.name
	name_input.placeholder_text = "모험가 이름"
	name_input.max_length = 12
	name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	naming.add_child(name_input)
	name_input.text_changed.connect(func(value: String): identity.name = value)

	var age_row := _row(profile)
	_title_panel(age_row, "나이", 16)
	var age := HSlider.new()
	age.min_value = 14
	age.max_value = 40
	age.step = 1
	age.value = identity.age
	age.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	age.custom_minimum_size.y = 32
	age_row.add_child(age)
	var years := _label(age_row, "%d세" % int(age.value), 16)
	age.value_changed.connect(func(value: float):
		identity.age = int(value)
		years.text = "%d세" % int(value)
	)

	var genders := _row(profile)
	_title_panel(genders, "성별", 16)
	var gender_group := ButtonGroup.new()
	for index in range(2):
		var gender := _button(genders, ["남", "여"][index], func():
			if identity.gender != index:
				identity.gender = index
				identity.hair = mini(identity.hair, 7 if index == 0 else 8)
				show_creator()
		)
		gender.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gender.toggle_mode = true
		gender.theme_type_variation = &"CreatorChoice"
		gender.button_group = gender_group
		gender.button_pressed = identity.gender == index
	var appearance := _panel(detail)
	_preset_bar(appearance, name_input, preset_message)
	var selectors := _row(appearance)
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
	_title_panel(equipment, "착용 장비", 22)
	var equipment_row := _row(equipment)
	var armor_text := _choice_arrows(equipment_row, "의상", func(step: int, value: Label):
		var ids := sheet.armor.keys()
		if ids.is_empty():
			return
		var id: String = ids[posmod(ids.find(identity.armor) + step, ids.size())]
		identity.armor = id
		value.text = sheet.armor[id]
		preview.queue_redraw()
	)
	var weapon_text := _choice_arrows(equipment_row, "무기", func(step: int, value: Label):
		var ids := sheet.weapons.keys()
		if ids.is_empty():
			return
		var current := str(identity.weapon.get("path", "")).get_file()
		var id: String = ids[posmod(ids.find(current) + step, ids.size())]
		identity.weapon = sheet.weapons[id]
		value.text = identity.weapon.label
		preview.queue_redraw()
	)
	var populate := func():
		if not sheet.armor.is_empty() and not sheet.armor.has(identity.armor):
			identity.armor = sheet.armor.keys()[0]
		armor_text.text = sheet.armor.get(identity.armor, "—")
		var id := str(identity.weapon.get("path", "")).get_file()
		if not sheet.weapons.has(id) and not sheet.weapons.is_empty():
			id = "TrainingSword" if sheet.weapons.has("TrainingSword") else sheet.weapons.keys()[0]
		identity.weapon = sheet.weapons.get(id, {})
		weapon_text.text = identity.weapon.get("label", "—")
		preview.queue_redraw()
	populate.call()
	sheet.updated.connect(populate)
	equipment_row.tree_exiting.connect(func(): sheet.updated.disconnect(populate), CONNECT_ONE_SHOT)
	var attributes := _panel(detail)
	var heading := _row(attributes)
	_title_panel(heading, "능력치", 22)
	_spacer(heading)
	var remaining := _label(heading, "", 17, OCHRE)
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
		_title_panel(cell, entry[1], 15)
		var controls := _row(cell)
		controls.add_theme_constant_override("separation", 4)
		var decrease := _stat_button(controls, "-", ButtonTone.ROSE, func():
			if int(identity.attributes[key]) > 5:
				identity.attributes[key] -= 1
				points_refresh.call()
		)
		decrease.tooltip_text = entry[1] + " 감소"
		var box := PanelContainer.new()
		box.add_theme_stylebox_override("panel", _skin("inset", 5, 3, STAT_VALUE))
		box.custom_minimum_size = STAT_SIZE
		controls.add_child(box)
		var number := _label(box, "", 22, Color.WHITE)
		number.add_theme_color_override("font_outline_color", DARK_BROWN)
		number.add_theme_constant_override("outline_size", 3)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		numbers[key] = number
		var increase := _stat_button(controls, "+", ButtonTone.SAGE, func():
			var used := 0
			for value in identity.attributes.values():
				used += int(value) - 5
			if used < 10:
				identity.attributes[key] += 1
				points_refresh.call()
		)
		increase.tooltip_text = entry[1] + " 증가"
	points_refresh.call()
	var create := _button(detail, "캐릭터 생성", show_world, true)
	create.custom_minimum_size = Vector2(200, 50)
	create.size_flags_horizontal = Control.SIZE_SHRINK_CENTER


func _preset_bar(parent: Control, name_input: LineEdit, message: String) -> void:
	var bar := _row(parent)
	_title_panel(bar, "외형", 22)
	var status := _label(bar, message, 15, OCHRE)
	_spacer(bar)
	_button(bar, "저장", func():
		var preset := CreatorPresets.capture(identity)
		if preset.is_empty():
			status.text = "이름과 캐릭터 설정을 확인해 주세요."
			name_input.grab_focus()
			return
		_preset_targets(preset)
	)
	for slot in range(1, CreatorPresets.SLOT_COUNT + 1):
		var preset := CreatorPresets.read(slot)
		var button := _button(bar, str(slot), _load_preset.bind(slot))
		button.custom_minimum_size.x = 38
		button.disabled = preset.is_empty()
		button.tooltip_text = "빈 프리셋" if preset.is_empty() else "%s 불러오기" % preset.name


func _personal_shortcut(event: InputEvent) -> String:
	if not event is InputEventKey or not event.pressed or event.echo or fading:
		return ""
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed or path not in ["city", "field"]:
		return ""
	match event.physical_keycode:
		KEY_I: return "inventory"
		KEY_C: return "character"
	return ""


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and is_instance_valid(world_menu_popup) and world_menu_popup.visible:
		var top := world_menu_popup.get_last_exclusive_window()
		get_viewport().set_input_as_handled()
		top.close_requested.emit()
		return
	if is_instance_valid(personal_popup) and personal_popup.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		personal_popup.hide()
		return
	var section := _personal_shortcut(event)
	if not section.is_empty():
		get_viewport().set_input_as_handled()
		_service_popup(section)


func _modal(section := "", owner_popup: PopupPanel = null) -> PopupPanel:
	var popup := PopupPanel.new()
	popup.theme = theme
	popup.transparent_bg = true
	popup.popup_window = false
	popup.transient = true
	popup.exclusive = true
	popup.set_meta("section", section)
	popup.close_requested.connect(popup.hide)
	popup.window_input.connect(func(event: InputEvent):
		if event.is_action_pressed("ui_cancel"):
			popup.set_input_as_handled()
			popup.hide.call_deferred()
			return
		var shortcut := _personal_shortcut(event)
		if shortcut.is_empty() or section.is_empty():
			return
		popup.set_input_as_handled()
		if shortcut == popup.get_meta("section"):
			popup.hide.call_deferred()
		else:
			_service_popup.call_deferred(shortcut, popup)
	)
	if owner_popup:
		owner_popup.add_child(popup)
	else:
		screen.add_child(popup)
	return popup


func _preset_targets(preset: Dictionary) -> void:
	var popup := _modal()
	var body := _column(popup)
	_title_panel(body, "프리셋 저장", 22)
	var hint := _label(body, "저장할 번호를 선택하세요. 기존 프리셋은 덮어씁니다.", 16)
	var targets := _row(body)
	for slot in range(1, CreatorPresets.SLOT_COUNT + 1):
		var existing := CreatorPresets.read(slot)
		var button := _button(targets, "%d번" % slot, func():
			if CreatorPresets.write(slot, preset) != OK:
				hint.text = "저장하지 못했습니다. 저장 공간을 확인해 주세요."
				return
			popup.hide()
			show_creator.call_deferred("%d번에 %s 프리셋을 저장했습니다." % [slot, preset.name])
		)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.tooltip_text = "빈 프리셋" if existing.is_empty() else "%s 덮어쓰기" % existing.name
	_button(body, "취소", popup.hide)
	popup.popup_hide.connect(popup.queue_free)
	popup.popup_centered()


func _load_preset(slot: int) -> void:
	var preset := CreatorPresets.read(slot)
	if preset.is_empty():
		show_creator("저장된 프리셋을 읽을 수 없습니다.")
		return
	var message := "%d번 %s 프리셋을 불러왔습니다." % [slot, preset.name]
	if not sheet.weapons.has(preset.weapon) or not sheet.armor.has(preset.armor):
		message = "%d번 불러옴 · 목록에서 빠진 장비는 기본값으로 표시합니다." % slot
	preset.weapon = sheet.weapons.get(preset.weapon, {})
	identity = preset
	show_creator(message)


func _appearance_arrows(parent: Control, preview: Control, title: String, key: String, labels: Array, first: int) -> void:
	var value := _choice_arrows(parent, title, func(step: int, label: Label):
		var index := posmod(int(identity[key]) - first + step, labels.size())
		identity[key] = index + first
		label.text = labels[index]
		preview.queue_redraw()
	)
	value.text = labels[int(identity[key]) - first]


func _choice_arrows(parent: Control, title: String, change: Callable) -> Label:
	var cell := _column(parent)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_panel(cell, title, 15)
	var row := _row(cell)
	row.add_theme_constant_override("separation", 4)
	var value := _label(row, "")
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for step: int in [-1, 1]:
		var arrow := _button(row, "<" if step < 0 else ">", change.bind(step, value))
		arrow.custom_minimum_size = Vector2(36, 36)
		arrow.tooltip_text = title + (" 이전" if step < 0 else " 다음")
		if step < 0:
			row.move_child(arrow, 0)
	return value


func show_world() -> void:
	_clear("world")
	_world(false)


func show_city(section := "overview") -> void:
	service = section
	_clear("city")
	_world(true)
	if section != "overview":
		_service_popup(section)


func _world(in_game: bool) -> void:
	var shell := _frame()
	var nav := _nav(shell, "실바렌 왕국", Game.TITLE)
	if in_game:
		_label(nav, Game.date_label(), 16, CREAM)
		_button(nav, "메뉴", _world_menu)
	else:
		_button(nav, "캐릭터 편집", show_creator)
	var body := _row(shell)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := _panel(body, 12)
	(left.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var map_header := _row(left)
	_label(map_header, "왕국 지도", 19, OCHRE)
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
	option.item_selected.connect(func(index: int):
		var destination := option.get_item_id(index)
		if in_game:
			option.select(option.get_item_index(int(Game.player.city)))
		_city_select(destination, in_game)
	)
	var sidebar := _column(body)
	if not in_game:
		sidebar.custom_minimum_size.x = 460
		var starting_city := _panel(sidebar, 17)
		starting_city.get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
		_starting_city_detail(starting_city)
		return
	var compact := get_viewport_rect().size.x <= 1050
	left.get_parent().size_flags_stretch_ratio = 1.7 if compact else 2.2
	sidebar.custom_minimum_size.x = 320 if compact else 340
	sidebar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top := _panel(sidebar, 17)
	var buttons := _row(top)
	for entry: Array in [["character", "캐릭터"], ["inventory", "인벤토리"], ["journal", "일지"], ["companions", "동료"]]:
		var button := _button(buttons, entry[1], _service_popup.bind(entry[0]))
		button.add_to_group("personal_menu_buttons")
		button.set_meta("section", entry[0])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_action_gauge(top)
	var town := _panel(sidebar, 17)
	town.get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	if service == "overview" and not note.is_empty():
		_label(town, note, 15, OCHRE, true)
		note = ""
	_city_services(town)


func _action_gauge(parent: Control) -> void:
	var row := _row(parent)
	_label(row, "행동력", 17)
	var gauge := ProgressBar.new()
	gauge.show_percentage = false
	gauge.max_value = Game.stats().actionPoints
	gauge.value = Game.player.actionPoints
	gauge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gauge.custom_minimum_size.y = 26
	row.add_child(gauge)
	var number := _label(gauge, "%d/%d" % [gauge.value, gauge.max_value], 16, Color.WHITE)
	number.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	number.add_theme_color_override("font_outline_color", DARK_BROWN)
	number.add_theme_constant_override("outline_size", 4)
	number.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _city_select(id: int, in_game: bool) -> void:
	if not in_game:
		selected_city = id
		show_world()
		return
	if id == int(Game.player.city) or fading:
		return
	var days := Game.travel_days(id)
	var city_name := str(Game.city(id).name)
	var popup := _modal()
	_modal_scrim(screen, popup)
	var body := _panel(popup)
	_title_panel(body, "도시 이동", 22)
	if days > 0:
		_label(body, "%s까지 %d일이 걸립니다." % [city_name, days])
		var actions := _row(body)
		_button(actions, "이동하기", func():
			if popup.visible and Game.travel(id):
				popup.hide()
				selected_city = int(Game.player.city)
				note = "%s에 도착했습니다." % city_name
				show_city()
		, true)
		_button(actions, "그만두기", popup.hide)
	else:
		_label(body, "%s까지 연결된 도로가 없어 이동할 수 없습니다." % city_name)
		_button(body, "확인", popup.hide)
	popup.popup_hide.connect(popup.queue_free)
	popup.popup_centered()


func _starting_city_detail(parent: Node) -> void:
	var city := Game.city(selected_city)
	_label(parent, city.englishName.to_upper(), 14, OCHRE)
	_label(parent, city.name, 38)
	_label(parent, city.description, 19, MUTED, true)
	_spacer(parent, false)
	var traveler: String = identity.name.strip_edges()
	_label(parent, "%s의 첫 여정" % ("모험가" if traveler.is_empty() else traveler), 17, MUTED)
	_button(parent, "이 도시에서 시작", _transition.bind(_start_journey), true)


func _start_journey() -> void:
	Game.start(identity, selected_city)
	show_city()


func _city_services(parent: Node) -> void:
	_label(parent, Game.city(Game.player.city).name, 29)
	var grid := GridContainer.new()
	grid.columns = 3
	parent.add_child(grid)
	for destination: String in ["guild", "inn", "smith", "tailor", "merchant", "bookstore", "market", "explore"]:
		var caption: String = Game.data.merchants.get(destination, "탐험")
		var action := show_city.bind(destination) if destination in ["guild", "inn", "explore"] else _open_shop.bind(destination)
		var button := _button(grid, caption, action)
		button.custom_minimum_size.y = 57
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _open_shop(shop: String) -> void:
	merchant = shop
	selected_item = {}
	selected_stock = ""
	stock_page = 0
	show_city("shops")


func _journal(parent: Node) -> void:
	var body := _scroll(parent)
	for entry: String in Game.log_entries:
		_label(body, entry, 16, INK, true)


func _companions(parent: Control) -> void:
	var body := _scroll(parent)
	_title_panel(body, "파티", 18)
	var party: Dictionary = Game.player.get("party", {}) if Game.player.get("party") is Dictionary else {}
	var members: Array = party.get("members", [])
	if members.is_empty():
		_label(body, "함께하는 파티원이 없습니다.", 16, MUTED)
	for member in members:
		_label(body, str(member.get("name", "") if member is Dictionary else member))
	_title_panel(body, "몬스터", 18)
	var monsters: Array = Game.player.get("companions", [])
	if monsters.is_empty():
		_label(body, "길들인 몬스터가 없습니다.", 16, MUTED)
	for monster: Dictionary in monsters:
		var row := _row(body)
		var kind: String = monster.get("kind", "")
		var art := Game.texture(Game.data.monster_art.get(kind, ""))
		if art:
			_texture_rect(row, art, Vector2(56, 56))
		_label(row, str(monster.get("name", Game.data.monsters.get(kind, {}).get("name", kind))))


func _adventurer_popup_body(popup: PopupPanel, root_box: VBoxContainer, title: String) -> VBoxContainer:
	var inventory: bool = popup.get_meta("section") == "inventory"
	var band := PanelContainer.new()
	band.custom_minimum_size.y = 60 if inventory else 80
	band.add_theme_stylebox_override("panel", _skin("title_plate", 4, 8 if inventory else 12))
	root_box.add_child(band)
	var heading := _label(band, title, 24 if inventory else 26, Color.WHITE)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var close := _button(band, "X", popup.hide)
	close.tooltip_text = "닫기"
	close.custom_minimum_size = Vector2(40, 40) if inventory else Vector2(44, 44)
	if inventory:
		close.add_theme_font_size_override("font_size", 16)
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.theme_type_variation = "CreatorChoice"
	close.add_theme_stylebox_override("pressed", _button_skin(ButtonTone.IVORY_FACE, ButtonFace.DOWN, 8))

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 5 if inventory and side == "bottom" else 10)
	root_box.add_child(margin)
	return _column(margin)


func _service_popup(section: String, owner_popup: PopupPanel = null) -> void:
	var personal := section in PERSONAL_SECTIONS
	if personal and is_instance_valid(personal_popup) and personal_popup.visible:
		if personal_popup.get_meta("section") == section:
			personal_popup.hide()
		else:
			personal_popup.set_meta("section", section)
			_refresh_service(personal_popup)
		return
	var popup := _modal(section, owner_popup)
	if personal:
		personal_popup = popup
		var city_menu_available := path == "city" and not owner_popup
		popup.exclusive = not city_menu_available
		var shade := _modal_scrim(screen, popup)
		if city_menu_available:
			shade.gui_input.connect(func(event: InputEvent):
				if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
					for button: Button in get_tree().get_nodes_in_group("personal_menu_buttons"):
						if button.get_global_rect().has_point(shade.get_global_mouse_position()):
							_service_popup.call_deferred(button.get_meta("section"))
							return
					popup.grab_focus.call_deferred()
			)
		if owner_popup:
			_modal_scrim(owner_popup, popup)
	if path == "field" and not owner_popup:
		field.process_mode = Node.PROCESS_MODE_DISABLED
		popup.popup_hide.connect(func():
			field.refresh_slots()
			field.process_mode = Node.PROCESS_MODE_INHERIT
		)
	if not owner_popup and path == "city" and personal:
		var city_screen := screen
		popup.popup_hide.connect(func():
			if is_instance_valid(city_screen) and screen == city_screen and not fading:
				show_city()
		, CONNECT_DEFERRED)
	if owner_popup:
		popup.popup_hide.connect(_refresh_service.bind(owner_popup), CONNECT_DEFERRED)
	popup.popup_hide.connect(popup.queue_free)
	_fill_service(popup, section)
	_fit_service(popup)


func _modal_scrim(parent: Node, popup: PopupPanel) -> ColorRect:
	var shade := ColorRect.new()
	shade.color = MODAL_SCRIM
	parent.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	popup.popup_hide.connect(shade.queue_free)
	return shade


func _fit_service(popup: PopupPanel) -> void:
	if popup.get_meta("section") == "inventory":
		var content: Control = popup.get_node("Contents")
		var minimum := Vector2i(content.get_combined_minimum_size())
		popup.wrap_controls = false
		popup.min_size = minimum + Vector2i(28, 16)
		popup.popup_centered(popup.min_size)
	else:
		popup.min_size = Vector2i.ZERO
		popup.wrap_controls = true
		popup.popup_centered(Vector2i.ONE)


func _refresh_service(popup: PopupPanel) -> void:
	if not is_instance_valid(popup) or not popup.visible or popup.is_queued_for_deletion():
		return
	var old := popup.get_node("Contents")
	popup.remove_child(old)
	old.queue_free()
	_fill_service(popup, popup.get_meta("section"))
	_fit_service(popup)


func _fill_service(popup: PopupPanel, section: String) -> void:
	var root_box := _column(popup)
	root_box.name = "Contents"
	var stack := root_box
	var titles := {"inventory": "인벤토리", "character": "캐릭터 정보", "journal": "일지", "companions": "동료", "guild": "길드", "inn": "여관", "explore": "탐험", "craft": "제작"}
	var title: String = titles.get(section, Game.data.merchants[merchant])
	if section in PERSONAL_SECTIONS:
		popup.theme = theme.duplicate()
		popup.theme.set_stylebox("panel", "PopupPanel", _skin("popup_frame", 11, 4))
		root_box.add_theme_constant_override("separation", 0)
		stack = _adventurer_popup_body(popup, root_box, title)
	else:
		var header := _row(stack)
		_title_panel(header, title, 24)
		_spacer(header)
		_button(header, "닫기", popup.hide)
	match section:
		"character":
			var info := CharacterInfo.new()
			stack.add_child(info)
			info.setup(self)
		"inventory": _inventory(stack)
		"shops": _shop(stack)
		_:
			stack.custom_minimum_size = Vector2(540, 450)
			match section:
				"journal": _journal(stack)
				"companions": _companions(stack)
				"guild": _guild(stack)
				"inn": _inn(stack)
				"explore": _explore(stack)
				"craft": _craft(stack)
	if not note.is_empty():
		_label(stack, note, 15, INK)
		note = ""


func _bag(parent: Control, layout: BagGrid.Layout, selection: Dictionary, handler: Callable) -> BagGrid:
	var grid := BagGrid.new()
	grid.layout = layout
	grid.selected = selection
	parent.add_child(grid)
	grid.item_selected.connect(handler, CONNECT_DEFERRED)
	grid.item_moved.connect(handler, CONNECT_DEFERRED)
	return grid


func _inventory(parent: Control) -> void:
	var row := _row(parent)
	var party := _panel(row, 8)
	var portrait := AdventurerPreview.new()
	portrait.use_equipped_appearance()
	portrait.fixed_zoom = 1.5
	portrait.custom_minimum_size = Vector2(96, 104)
	party.add_child(portrait)
	var nameplate := _label(party, Game.player.name, 14, INK, true)
	nameplate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var gear := _panel(row)
	_title_panel(gear, "착용 장비", 18)
	var select := func(item: Dictionary):
		selected_item = item
		_refresh_service(parent.get_window())
	_bag(gear, BagGrid.Layout.EQUIPMENT, selected_item, select)
	_separator(gear)
	_title_panel(gear, "능력치", 18)
	var stats := Game.stats()
	_label(gear, "HP  %d / %d" % [Game.player.hp, stats.hp])
	_label(gear, "공격력  %d" % stats.attack)
	_label(gear, "방어력  %d" % stats.defense)
	if not selected_item.is_empty():
		_item_detail(gear, selected_item.type, selected_item)
		if selected_item.has("slot"):
			_button(gear, "장착 해제", _inventory_action.bind("unequip", parent.get_window()))
		elif Game.data.items[selected_item.type].get("category") in ["equipment", "ammo"]:
			_button(gear, "장착", _inventory_action.bind("equip", parent.get_window()))
		elif Game.data.items[selected_item.type].has("heal") or Game.data.items[selected_item.type].has("learnSkill"):
			_button(gear, "사용", _inventory_action.bind("use", parent.get_window()))
	var bag := _panel(row)
	_title_panel(bag, "소지품", 18)
	_bag(bag, BagGrid.Layout.BAG, selected_item, select)
	for column in [party, gear, bag]:
		var panel: PanelContainer = column.get_parent()
		panel.get_theme_stylebox("panel").content_margin_bottom *= 0.5
	var footer := _row(bag)
	_label(footer, "무게 : 0/100kg", 16)
	_spacer(footer)
	_label(footer, "소지금 : %d" % Game.player.gold, 16)
	_texture_rect(footer, preload("res://resource/UI/silver_coin.png"), Vector2(28, 28))


func _inventory_action(action: String, popup: PopupPanel) -> void:
	var ok := false
	match action:
		"equip": ok = Game.equip(selected_item)
		"unequip": ok = Game.unequip(selected_item)
		"use": ok = Game.use_item(selected_item)
	note = "가방 공간, 장착 조건 또는 회복 수치를 확인하세요." if not ok else "인벤토리를 갱신했습니다."
	if action == "use" and ok:
		selected_item = {}
	_refresh_service(popup)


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
	_label(parent, "여관", 24, OCHRE)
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
	_button(parent, "여관에서 거래", _open_shop.bind("inn"))


func _guild(parent: Node) -> void:
	var row := _row(parent)
	_texture_rect(row, Game.texture("assets/npcs/guild-receptionist.png"), Vector2(70, 78))
	var column := _column(row)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(column, "모험가 길드", 24, OCHRE)
	_label(column, "의뢰 게시판", 16, MUTED)
	_button(parent, "길드에서 거래", _open_shop.bind("guild"))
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
		_label(parent, "%s %d마리 토벌 · 보상 100 실링" % [Game.data.monsters[target].name, Game.QUEST_TARGET], 17, INK, true)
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


func _shop(parent: Control) -> void:
	var row := _row(parent)
	var stock_box := _panel(row)
	var heading := _row(stock_box)
	heading.custom_minimum_size.y = 38
	_title_panel(heading, "상점 재고", 18)
	var choice := OptionButton.new()
	for key: String in Game.data.merchants:
		choice.add_item(Game.data.merchants[key])
		choice.set_item_metadata(choice.item_count - 1, key)
		if key == merchant:
			choice.select(choice.item_count - 1)
	heading.add_child(choice)
	_button(heading, "제작", show_city.bind("craft"))
	choice.item_selected.connect(func(index: int):
		merchant = choice.get_item_metadata(index)
		selected_stock = ""
		stock_page = 0
		show_city("shops")
	, CONNECT_DEFERRED)
	var stock := Game.stock(merchant)
	var pages := maxi(1, ceili(stock.size() / float(Game.BAG_SIDE * Game.BAG_SIDE)))
	stock_page = clampi(stock_page, 0, pages - 1)
	if pages > 1:
		for step: int in [-1, 1]:
			_button(heading, "<" if step < 0 else ">", func():
				stock_page = posmod(stock_page + step, pages)
				show_city("shops")
			)
	var catalog := _bag(stock_box, BagGrid.Layout.STOCK, {"type": selected_stock}, func(item: Dictionary):
		selected_stock = item.get("type", "")
		selected_item = {}
		show_city("shops")
	)
	catalog.stock = stock
	catalog.page = stock_page
	if stock.has(selected_stock):
		var item: Dictionary = Game.data.items[selected_stock]
		var buy := _button(stock_box, "%s · %d 실링 구입" % [item.name, item.price], func():
			if not Game.buy(merchant, selected_stock):
				note = "가방 공간 또는 소지금을 확인하세요."
			show_city("shops")
		)
		buy.disabled = int(Game.player.gold) < int(item.price)
	var bag := _panel(row)
	var bag_heading := _row(bag)
	bag_heading.custom_minimum_size.y = 38
	_title_panel(bag_heading, "소지품 · %d 실링" % Game.player.gold, 18)
	_bag(bag, BagGrid.Layout.BAG, selected_item, func(item: Dictionary):
		selected_stock = ""
		selected_item = item
		show_city("shops")
	)
	if not selected_item.is_empty() and not selected_item.has("slot"):
		_button(bag, "%s ×%d 판매" % [Game.data.items[selected_item.type].name, selected_item.get("quantity", 1)], func():
			Game.sell(merchant, selected_item)
			selected_item = {}
			show_city("shops")
		)


func _craft(parent: Node) -> void:
	var body := _scroll(parent)
	_label(body, "제작", 23, OCHRE)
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
	, CONNECT_DEFERRED)
	if choice.selected < 1:
		return
	var recipe: Dictionary = recipes[choice.selected - 1]
	var skill: Dictionary = Game.player.skills.get(recipe.skill, {"level": 0})
	var qualified := int(skill.level) + 1 >= int(recipe.requiredLevel)
	var material_ids: Dictionary = {}
	_label(body, "%s  Lv. %d / %d" % [recipe.skillName, int(skill.level) + 1, recipe.requiredLevel], 16, OCHRE)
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
	_label(body, "광장", 23, OCHRE)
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
	_label(body, "탐험 지역", 23, OCHRE)
	var found := false
	for region: Dictionary in Game.data.regions:
		if int(region.city) != int(Game.player.city):
			continue
		found = true
		var card := _panel(body, 10)
		_label(card, "%s  ·  %s  %s" % [region.name, region.type, "난이도 %d" % int(region.stars)], 17, OCHRE)
		_label(card, " / ".join(region.monsters), 14, MUTED, true)
		_button(card, "입장", start_field.bind(region), true)
	if not found:
		_label(body, "이 도시에서 출발하는 탐험 지역이 없습니다.", 16, MUTED, true)


func start_field(region: Dictionary) -> void:
	if int(Game.player.actionPoints) <= 0:
		note = "행동력이 부족합니다. 여관에서 휴식하세요."
		show_city("explore")
		return
	_transition(_enter_field.bind(region))


func _enter_field(region: Dictionary) -> void:
	_clear("field")
	field = Expedition.new()
	field.region = region
	field.returned.connect(_field_returned)
	screen.add_child(field)
	field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _field_returned(rescue_message: String) -> void:
	await _transition(_resume_world)
	if rescue_message.is_empty():
		return
	var popup := _modal()
	_modal_scrim(screen, popup)
	var body := _panel(popup)
	_title_panel(body, "탐험 실패", 22)
	_label(body, rescue_message, 17)
	var confirm := _button(body, "확인", popup.hide)
	confirm.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	popup.popup_hide.connect(popup.queue_free)
	popup.popup_centered()
	confirm.grab_focus()


func _resume_world() -> void:
	selected_city = int(Game.player.city)
	selected_item = {}
	note = ""
	show_city()


func _world_menu() -> void:
	var popup := _modal()
	world_menu_popup = popup
	popup.focus_exited.connect(_restore_menu_focus, CONNECT_DEFERRED)
	var shade := _modal_scrim(screen, popup)
	shade.color = Color(0, 0, 0, 0.75)
	var body := _panel(popup)
	_title_panel(body, "메뉴", 22)
	var save := _button(body, "저장하기", _show_save.bind(popup))
	_button(body, "불러오기", Callable()).disabled = true
	_button(body, "설정", Callable()).disabled = true
	_button(body, "메인 화면으로", _confirm.bind(popup, "저장하지 않은 여정은 사라집니다. 메인 화면으로 돌아갈까요?", show_menu))
	_button(body, "게임 종료", Callable()).disabled = true
	popup.popup_hide.connect(popup.queue_free)
	popup.popup_centered(Vector2i(240, 1))
	save.grab_focus()


func _restore_menu_focus() -> void:
	# Clicking the scrim can unfocus an embedded window. A nested dialog gets first claim.
	if is_instance_valid(world_menu_popup) and world_menu_popup.visible and world_menu_popup.is_embedded():
		var top := world_menu_popup.get_last_exclusive_window()
		if not top.has_focus():
			top.grab_focus()


func _show_save(menu: PopupPanel) -> void:
	var popup := _modal("", menu)
	popup.focus_exited.connect(_restore_menu_focus, CONNECT_DEFERRED)
	var body := _panel(popup)
	var header := _row(body)
	_title_panel(header, "저장하기", 22)
	_spacer(header)
	_button(header, "닫기", popup.hide)
	_slot_cards(body, popup)
	popup.popup_hide.connect(popup.queue_free)
	popup.min_size.x = 600
	popup.popup_centered(Vector2i(600, menu.size.y))


func show_load() -> void:
	_clear("slots")
	var shell := _frame(110, 60)
	var nav := _nav(shell, "이어하기", Game.TITLE)
	_button(nav, "뒤로", show_creator)
	_slot_cards(shell)


func _slot_cards(parent: Control, save_popup: PopupPanel = null) -> void:
	var file := Game.slots()
	for slot in range(1, 4):
		var card := _panel(parent, 12 if save_popup else 17)
		var saved: Variant = file.get_value("slot_%d" % slot, "player", {})
		var value: Dictionary = saved if saved is Dictionary else {}
		var details: Control = _row(card) if save_popup else card
		_label(details, "슬롯 %d" % slot, 22, OCHRE)
		var summary := _label(details, "빈 슬롯" if value.is_empty() else "%s · %s" % [value.get("name", "모험가"), Game.city(int(value.get("city", 0))).get("name", "알 수 없는 도시")], 17, MUTED)
		if save_popup:
			summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			summary.tooltip_text = summary.text
			_button(details, "저장", func():
				if value.is_empty():
					_save(slot)
				else:
					_confirm(save_popup, "슬롯 %d의 기존 여정을 덮어쓸까요?" % slot, _save.bind(slot))
			, true)
		else:
			var load_button := _button(details, "불러오기", func():
				if Game.load_slot(slot):
					_transition(_resume_world)
				else:
					summary.text = "이 슬롯의 저장 데이터를 읽을 수 없습니다."
			, true)
			load_button.disabled = value.is_empty()


func _save(slot: int) -> void:
	note = "슬롯 %d에 여정을 저장했습니다." % slot if Game.save_slot(slot) == OK else "저장하지 못했습니다."
	selected_city = int(Game.player.city)
	show_city()


func _confirm(owner_popup: PopupPanel, message: String, action: Callable) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.theme = theme
	dialog.title = Game.TITLE
	dialog.dialog_text = message
	dialog.ok_button_text = "확인"
	dialog.cancel_button_text = "취소"
	dialog.transient = true
	dialog.exclusive = true
	owner_popup.add_child(dialog)
	dialog.confirmed.connect(action, CONNECT_DEFERRED)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(390, 130))
