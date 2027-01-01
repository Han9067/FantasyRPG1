extends Control

const AdventurerPreview := preload("res://scripts/adventurer_preview.gd")
const GuildStore := preload("res://scripts/guild_store.gd")
const QuestBoard := preload("res://scripts/quest_board.gd")
const RaidApplication := preload("res://scripts/raid_application.gd")
const RaidResult := preload("res://scripts/raid_result.gd")
const RaidRoster := preload("res://scripts/raid_roster.gd")
const RaidUI := preload("res://scripts/raid_ui.gd")
const CompanionPanel := preload("res://scripts/companion_panel.gd")
const TownSquare := preload("res://scripts/town_square.gd")
const Journal := preload("res://scripts/journal.gd")
const ActivityLog := preload("res://scripts/activity_log.gd")
const CharacterInfo := preload("res://scripts/character_info.gd")
const CreatorPresets := preload("res://scripts/creator_presets.gd")
const WeaponSheet := preload("res://scripts/weapon_sheet.gd")
const KingdomMap := preload("res://scripts/kingdom_map.gd")
const Expedition := preload("res://scripts/expedition.gd")
const TransferDialog := preload("res://scripts/transfer_dialog.gd")
const Supplies := preload("res://scripts/party_supplies_ui.gd")
const BagGrid := preload("res://scripts/bag_grid.gd")
const FONT: Font = preload("res://assets/fonts/game_font.tres")
const NOTICE_ICON := preload("res://resource/UI/place_notice.png")
const CREAM := Color("#f6ebce")
const INK := Color("#3b2b1d")
const MUTED := Color("#63503a")
const OCHRE := Color("#69421e")
const GOLD := Color("#e8bd73")
const OUTER := Color("#101d18")
const DARK_BROWN := Color("#4b3022")
const STAT_VALUE := Color("#c59a64")
const IVORY := Color("#fff3d8")
const POPUP_TITLE_SIZE := 28
const WORLD_HEADER_HEIGHT := 50
const CITY_PANEL_SIZE := Vector2(290, 829)
const PLACE_ICON_SPACE := 80
const PLACE_ICON_SCALE := 1.5
const CITY_SERVICES := {"guild": "길드", "square": "광장", "inn": "여관", "explore": "탐험"}
const PLACE_ICONS := {
	"guild": preload("res://resource/UI/Places/Guild.png"),
	"square": preload("res://resource/UI/Places/Square.png"),
	"inn": preload("res://resource/UI/Places/Inn.png"),
	"smith": preload("res://resource/UI/Places/Smith.png"),
	"tailor": preload("res://resource/UI/Places/Tailor.png"),
	"merchant": preload("res://resource/UI/Places/Apothecary.png"),
	"bookstore": preload("res://resource/UI/Places/Bookstore.png"),
	"market": preload("res://resource/UI/Places/Market.png"),
	"explore": preload("res://resource/UI/Places/Explore.png"),
}
const POPUP_TITLE_HEIGHT := 50
const POPUP_FRAME := 4
const POPUP_PADDING := 10
const STANDARD_LAYOUT := {
	"frame": POPUP_FRAME, "padding": POPUP_PADDING, "title_height": POPUP_TITLE_HEIGHT,
	"title_font": POPUP_TITLE_SIZE, "inset": 6, "close_size": 38, "close_font": 20,
}
const LARGE_LAYOUT := {
	"frame": 6, "padding": 15, "title_height": 75, "title_font": 42,
	"inset": 9, "close_size": 57, "close_font": 30,
}
const DIALOG_LAYOUT := {
	"frame": 5, "padding": 11, "title_height": 56, "title_font": 32,
	"inset": 6, "close_size": 43, "close_font": 23,
}
const LARGE_INSETS: int = 2 * (LARGE_LAYOUT.frame + LARGE_LAYOUT.padding)
const EXPLORATION_COLUMNS := 5
const EXPLORATION_CARD_HEIGHT := 307
const EXPLORATION_GAP := 14
# Reserve both rows even when the city has fewer than six destinations.
# Keep the original card area when the frame and title change.
const EXPLORATION_WIDTH := 1232
const EXPLORATION_SIZE := Vector2i(EXPLORATION_WIDTH + LARGE_INSETS,
	LARGE_LAYOUT.title_height + LARGE_INSETS + 2 * EXPLORATION_CARD_HEIGHT + EXPLORATION_GAP)
const CHOICE_ARROW_WIDTH := 36
const APPEARANCE_GAP := 80
const EQUIPMENT_GAP := 206
const STARTING_WEAPONS := ["TrainingSword", "HandAxe", "WoodenClub", "ShortSpear", "TrainingStaff", "Shortbow"]
const STARTING_SLOT_SIZE := 70
const STAT_SIZE := Vector2(52, 40)
const PERSONAL_SECTIONS := ["character", "inventory", "journal", "companions"]
const FIXED_POPUP_SIZES := {
	"inn": Vector2i(376 + LARGE_INSETS, 255 + LARGE_INSETS + LARGE_LAYOUT.title_height),
	"character": CharacterInfo.WINDOW_SIZE,
	"inventory": Vector2i(1227, 834),
	"journal": Vector2i(1140, 800),
	"companions": CompanionPanel.WINDOW_SIZE,
	"settlement": CompanionPanel.WINDOW_SIZE,
	"square": TownSquare.WINDOW_SIZE,
	"raid_roster": RaidRoster.WINDOW_SIZE,
	"raid_result": RaidRoster.WINDOW_SIZE,
	"raid_apply": RaidApplication.WINDOW_SIZE,
	"explore": EXPLORATION_SIZE,
	"outfit": Vector2i(702, 444),
	# Multiples of 6 keep the centered window on whole pixels at QHD (4/3).
	"guild_registration": Vector2i(630, 306),
	"guild": Vector2i(576, 642),
	"guild_board": QuestBoard.WINDOW_SIZE,
	"rescue": Vector2i(614, 311),
	"unarmed": Vector2i(670, 334),
}
const MODAL_SCRIM := Color(0, 0, 0, 0.25) # 75% transparent.
const FIELD := Color("#21342a")

# Rows and columns of the 24 px button atlas.
enum ButtonTone { BROWN, GOLDEN, MUTED_GRAY, IVORY_FACE, AMBER, ROSE, SAGE }
enum ButtonFace { RAISED, HOVER, DOWN }

var raid_ui := RaidUI.new(self)
var sheet := WeaponSheet.new()
var screen: Control
var selected_city := 1
var identity: Dictionary = {}
var path := "menu"
var service := "overview"
var merchant := "smith"
var stock_page := 0
var selected_recipe := ""
var personal_popup: PopupPanel
var personal_notices: Dictionary[String, TextureRect] = {}
var registration_font: FontVariation
var world_map: KingdomMap
var world_date: Label
var world_gold: Label
var world_action: ProgressBar
var world_food: ProgressBar
var world_food_hud: Control
var world_guild_notice: TextureRect
var activity_log: ActivityLog
var activity_position := {}
var journal_tab := 0
var field: Control
var fading := false


func _ready() -> void:
	get_window().window_input.connect(_on_scrim_click)
	Game.personal_notice_changed.connect(_refresh_personal_notice)
	add_child(sheet)
	sheet.updated.connect(_sync_catalog)
	_sync_catalog()
	theme = _theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	show_menu()


func _process(delta: float) -> void:
	# Expeditions run their own clock, which pauses while a modal is open.
	if path == "city":
		Game.tick_consumables(delta)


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
	value.default_font_size = 20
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
		value.set_font_size("font_size", kind, 22)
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


func _hide_screen_popups() -> void:
	for child in screen.get_children():
		if child is PopupPanel and child.visible:
			child.hide()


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
	_hide_screen_popups()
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
	raid_ui.show_notice.call_deferred()


func _clear(next: String) -> void:
	if is_instance_valid(activity_log):
		activity_position = activity_log.reading_position()
		activity_log = null
	if next not in ["city", "field"]:
		activity_position = {}
	personal_popup = null
	personal_notices.clear()
	world_map = null
	world_date = null
	world_gold = null
	world_guild_notice = null
	path = next
	if is_instance_valid(screen):
		remove_child(screen)
		screen.queue_free()
	screen = Control.new()
	add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fill := ColorRect.new()
	fill.color = Color("#bb9a72") if next == "creator" else OUTER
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


func _label(parent: Node, value: String, font_size := 20, color := INK, wrap := false) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _title_panel(parent: Control, text: String) -> void:
	var panel := PanelContainer.new()
	var skin := _skin("title_plate", 4, 3)
	skin.content_margin_left = 9
	skin.content_margin_right = 9
	panel.add_theme_stylebox_override("panel", skin)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	parent.add_child(panel)
	_label(panel, text, POPUP_TITLE_SIZE, Color.WHITE)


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


func _creator_stat_button(parent: Control, icon: Texture2D, caption: String, action: Callable) -> Button:
	var button := _stat_button(parent, "", ButtonTone.IVORY_FACE, action)
	button.icon = icon
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width", 32)
	button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	button.accessibility_name = caption
	var overlay := Panel.new()
	var tint := _style(Color(1, 0.83, 0.12, 0.5), Color.TRANSPARENT, 0, 0)
	tint.set_corner_radius_all(3)
	overlay.add_theme_stylebox_override("panel", tint)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.offset_left = 2
	overlay.offset_top = 2
	overlay.offset_right = -2
	overlay.offset_bottom = -2
	overlay.hide()
	button.button_down.connect(overlay.show)
	button.button_up.connect(overlay.hide)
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
	_label(titles, subtitle, 20, GOLD)
	_label(titles, name, 32, CREAM)
	_spacer(bar)
	return bar


func show_menu() -> void:
	_clear("menu")
	var title := _label(screen, Game.TITLE, 80, CREAM)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	title.position.y -= 100
	var choices := _row(screen)
	choices.add_theme_constant_override("separation", 18)
	var quit_action := get_tree().quit if OS.has_feature("windows") else Callable()
	var actions := {"새게임": new_character, "불러오기": show_load, "종료하기": quit_action}
	for caption: String in actions:
		var action: Callable = actions[caption]
		var button := _button(choices, caption, action, action.is_valid())
		button.custom_minimum_size = Vector2(180, 100)
		button.add_theme_font_size_override("font_size", 34)
		button.disabled = not action.is_valid()
	choices.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	choices.offset_top = title.offset_bottom + 24
	choices.offset_bottom = choices.offset_top + 100
	var version := _label(screen, ProjectSettings.get_setting("application/config/version"), 20, CREAM)
	version.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	version.position.y -= 12


func new_character() -> void:
	var attributes := {}
	for attr: Array in Game.data.attributes:
		attributes[attr[0]] = Game.INITIAL_ATTRIBUTE
	identity = {"difficulty": Game.NORMAL, "name": "", "age": 20, "gender": 0, "skin": 1, "eye": 1, "hair": 1, "color": 0, "armor": "Shirt", "weapon": {}, "attributes": attributes}
	sheet.refresh()
	selected_city = 1
	show_creator()


func show_creator(preset_message := "") -> void:
	_clear("creator")
	var shell := _frame()
	var centered := _scroll(shell)
	centered.size_flags_vertical = Control.SIZE_EXPAND_FILL
	centered.alignment = BoxContainer.ALIGNMENT_CENTER
	var layout := _column(centered)
	layout.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var presets := _row(layout)
	var body := _row(layout)
	_creator_difficulty(layout)
	var footer := _row(layout)
	var create_area := _row(footer)
	var profile := _panel(body)
	profile.custom_minimum_size.x = 320
	profile.add_theme_constant_override("separation", 6)
	var detail := _row(body)
	var stage := PanelContainer.new()
	stage.add_theme_stylebox_override("panel", _skin("portrait_frame", 12, 0))
	stage.custom_minimum_size.y = 338
	profile.add_child(stage)
	var preview := AdventurerPreview.new()
	preview.custom_minimum_size = Vector2(300, 200)
	preview.appearance = identity
	stage.add_child(preview)
	var naming := _row(profile)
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

	var age_row := _row(profile)
	var age := HSlider.new()
	age.tooltip_text = "나이"
	age.min_value = 14
	age.max_value = 40
	age.step = 1
	age.value = identity.age
	age.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	age.custom_minimum_size.y = 32
	age_row.add_child(age)
	var years := _label(age_row, "%d세" % int(age.value), 20)
	age.value_changed.connect(func(value: float):
		identity.age = int(value)
		years.text = "%d세" % int(value)
	)

	var genders := _row(profile)
	var gender_group := ButtonGroup.new()
	for index in range(2):
		var gender := _button(genders, ["남", "여"][index], func():
			if identity.gender != index:
				identity.gender = index
				identity.hair = mini(identity.hair, AdventurerPreview.HAIR_STYLE_COUNTS[index])
				show_creator()
		)
		gender.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gender.toggle_mode = true
		gender.theme_type_variation = &"CreatorChoice"
		gender.button_group = gender_group
		gender.button_pressed = identity.gender == index
	# Keep both action rows centered on the portrait as the other panels resize.
	for actions: HBoxContainer in [presets, create_area]:
		actions.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		actions.custom_minimum_size.x = (profile.get_parent() as PanelContainer).get_combined_minimum_size().x
		actions.alignment = BoxContainer.ALIGNMENT_CENTER
	_preset_bar(presets, name_input, preset_message)
	var create := _button(create_area, "캐릭터 생성", show_world, true)
	create.custom_minimum_size = Vector2(200, 50)
	var hint := _label(footer, "", 21)
	var refresh := func():
		hint.text = _creation_problem()
		create.disabled = not hint.text.is_empty()
		create.mouse_default_cursor_shape = Control.CURSOR_ARROW if create.disabled else Control.CURSOR_POINTING_HAND
	name_input.text_changed.connect(func(value: String):
		identity.name = value
		refresh.call()
	)

	var appearance := _panel(detail)
	# Keep the existing hair IDs and put the bald option (ID 0) after the numbered styles.
	var hair_ids := range(1, AdventurerPreview.HAIR_STYLE_COUNTS[identity.gender] + 1)
	hair_ids.append(0)
	_appearance_arrows(appearance, preview, "피부", "skin", range(1, 8))
	_appearance_arrows(appearance, preview, "눈", "eye", range(1, 9))
	_appearance_arrows(appearance, preview, "머리", "hair", hair_ids)
	_appearance_arrows(appearance, preview, "머리 색상", "color", range(AdventurerPreview.COLORS.size()))
	_creator_attributes(detail, refresh)
	_starting_slots(_panel(detail), preview, refresh)


func _remaining_points() -> int:
	return Game.LEVEL_ONE_TOTAL - Game.attribute_total(identity.attributes)


func _creation_problem() -> String:
	var points := _remaining_points()
	if not CreatorPresets.has_name(identity.name):
		return "모험가 이름을 입력하고 남은 능력치 점수를 모두 배분해 주세요." if points != 0 else "모험가 이름을 입력해 주세요."
	if points != 0:
		return "남은 능력치 %d점을 모두 배분해 주세요." % points
	if identity.weapon.is_empty():
		return "시작 무기를 선택해 주세요."
	return ""


func _creator_difficulty(layout: VBoxContainer) -> void:
	var row := _row(_panel(layout, 12))
	row.add_theme_constant_override("separation", 14)
	_label(row, "난이도", 23, OCHRE).custom_minimum_size.x = 88
	var group := ButtonGroup.new()
	var description := Label.new()
	var update := func(mode: String):
		identity.difficulty = mode
		description.text = "전투에서 쓰러지면 가방 속 물품을 모두 잃습니다." if mode == Game.IRONMAN else "전투에서 쓰러져도 가방 속 물품을 모두 보관합니다."
	for mode: String in [Game.NORMAL, Game.IRONMAN, "hell"]:
		var caption: String = {Game.NORMAL: "일반", Game.IRONMAN: "철인", "hell": "지옥"}[mode]
		var choice := _button(row, caption, update.bind(mode) if mode != "hell" else Callable())
		choice.custom_minimum_size = Vector2(120, 46)
		choice.toggle_mode = true
		choice.theme_type_variation = &"CreatorChoice"
		choice.button_group = group
		choice.disabled = mode == "hell"
		if choice.disabled:
			choice.tooltip_text = "준비 중"
			choice.mouse_default_cursor_shape = Control.CURSOR_ARROW
		choice.button_pressed = identity.difficulty == mode
	row.add_child(description)
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	update.call(identity.difficulty)


func _starting_weapon(preferred: String) -> Dictionary:
	if preferred in STARTING_WEAPONS and sheet.weapons.has(preferred):
		return sheet.weapons[preferred]
	for id: String in STARTING_WEAPONS:
		if sheet.weapons.has(id):
			return sheet.weapons[id]
	return {}


func _starting_slots(panel: VBoxContainer, preview: AdventurerPreview, refresh: Callable) -> void:
	identity.armor = "Shirt"
	panel.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_theme_constant_override("separation", 9)
	var group := ButtonGroup.new()
	var slots := {}
	for id: String in STARTING_WEAPONS:
		var row := _row(panel)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 12)
		var button := _button(row, "", func():
			identity.weapon = sheet.weapons[id]
			preview.queue_redraw()
		)
		button.name = id
		button.theme_type_variation = &"CreatorChoice"
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size = Vector2.ONE * STARTING_SLOT_SIZE
		button.draw.connect(_draw_starting_icon.bind(button, id))
		var caption := _label(row, "", 20)
		caption.custom_minimum_size.x = 132
		caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		caption.clip_text = true
		caption.add_theme_color_override("font_outline_color", INK)
		button.toggled.connect(func(selected: bool):
			caption.add_theme_constant_override("outline_size", 1 if selected else 0)
		)
		slots[id] = {"button": button, "caption": caption}
	var populate := func():
		identity.weapon = _starting_weapon(str(identity.weapon.get("path", "")).get_file())
		refresh.call()
		for id: String in slots:
			var button: Button = slots[id].button
			var caption: Label = slots[id].caption
			button.disabled = not sheet.weapons.has(id)
			button.button_pressed = not button.disabled and sheet.weapons[id] == identity.weapon
			caption.text = sheet.weapons.get(id, {}).get("label", "사용 불가")
			button.tooltip_text = caption.text
			caption.tooltip_text = caption.text
			button.queue_redraw()
		preview.queue_redraw()
	populate.call()
	sheet.updated.connect(populate)
	panel.tree_exiting.connect(func(): sheet.updated.disconnect(populate), CONNECT_ONE_SHOT)


func _draw_starting_icon(button: Button, id: String) -> void:
	if not sheet.weapons.has(id):
		return
	var art := Game.texture(AdventurerPreview.ROOT + sheet.weapons[id].path + ".png")
	if art:
		# Center the visible pixels, including the longer staff and spear sprites.
		var bounds := AdventurerPreview.FieldWeapon.visible_rect(art)
		if not bounds.has_area():
			return
		var zoom := minf(2.25, (STARTING_SLOT_SIZE - 16) * sqrt(2.0) / (bounds.size.x + bounds.size.y))
		button.draw_set_transform(button.size / 2, PI / 4, Vector2.ONE * zoom)
		button.draw_texture(art, -bounds.get_center())
		button.draw_set_transform(Vector2.ZERO)


func _creator_attributes(detail: Control, refresh: Callable) -> void:
	var attributes := _panel(detail)
	attributes.add_theme_constant_override("separation", 12)
	var remaining := _label(attributes, "", 21, OCHRE)
	remaining.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var stats := _column(attributes)
	stats.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stats.add_theme_constant_override("separation", 16)
	var guide := preload("res://scripts/creator_stat_guide.gd").new()
	guide.name = "CreatorStatGuide"
	screen.add_child(guide)
	guide.identity = identity
	var numbers: Dictionary = {}
	var points_refresh := func():
		for key: String in numbers:
			numbers[key].text = str(identity.attributes[key])
		remaining.text = "남은 능력치 점수 %d" % _remaining_points()
		guide.refresh()
		refresh.call()
	for entry: Array in Game.data.attributes:
		var key: String = entry[0]
		var line := _row(stats)
		guide.add_row(key, line)
		line.add_theme_constant_override("separation", 20)
		var caption := _label(line, entry[1], 18)
		caption.custom_minimum_size.x = 46
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var controls := _row(line)
		controls.add_theme_constant_override("separation", 4)
		_creator_stat_button(controls, preload("res://resource/UI/stat_minus.png"), entry[1] + " 감소", func():
			if int(identity.attributes[key]) > Game.INITIAL_ATTRIBUTE:
				identity.attributes[key] -= 1
				points_refresh.call()
		)
		var box := PanelContainer.new()
		box.add_theme_stylebox_override("panel", _style(STAT_VALUE, DARK_BROWN, 3, 2))
		box.custom_minimum_size = STAT_SIZE
		controls.add_child(box)
		var number := _label(box, "", 26, Color.WHITE)
		number.add_theme_color_override("font_outline_color", DARK_BROWN)
		number.add_theme_constant_override("outline_size", 3)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		numbers[key] = number
		_creator_stat_button(controls, preload("res://resource/UI/stat_plus.png"), entry[1] + " 증가", func():
			if _remaining_points() > 0:
				identity.attributes[key] += 1
				points_refresh.call()
		)
	points_refresh.call()


func _preset_bar(bar: HBoxContainer, name_input: LineEdit, message: String) -> void:
	Toast.post(message)
	var save := _button(bar, "저장", func():
		var preset := CreatorPresets.capture(identity)
		if preset.is_empty():
			Toast.post("이름과 캐릭터 설정을 확인해 주세요.")
			name_input.grab_focus()
			return
		_preset_targets(preset)
	)
	save.custom_minimum_size = Vector2(65, 47)
	save.add_theme_font_size_override("font_size", 26)
	for slot in range(1, CreatorPresets.SLOT_COUNT + 1):
		var preset := CreatorPresets.read(slot)
		var button := _button(bar, str(slot), _load_preset.bind(slot))
		button.custom_minimum_size = Vector2(46, 47)
		button.add_theme_font_size_override("font_size", 26)
		button.disabled = preset.is_empty()
		button.tooltip_text = "빈 프리셋" if preset.is_empty() else "%s 불러오기" % preset.name


func _personal_shortcut(event: InputEvent) -> String:
	if path == "field" and is_instance_valid(field) and field.raid_spectating:
		return ""
	if not event is InputEventKey or not event.pressed or event.echo or fading:
		return ""
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed or path not in ["city", "field"]:
		return ""
	match event.physical_keycode:
		KEY_I: return "inventory"
		KEY_C: return "character"
		KEY_J: return "journal"
	return ""


func _top_modal() -> Window:
	for i in range(screen.get_child_count() - 1, -1, -1):
		var popup := screen.get_child(i) as PopupPanel
		if popup and popup.visible and not popup.is_queued_for_deletion():
			return popup.get_last_exclusive_window()
	return null


# Exclusive embedded windows block gui_input on the scrim. Inspect the original
# window event before Godot forwards it, keeping the underlying scene blocked.
func _on_scrim_click(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	var top := _top_modal()
	if not top or not top.is_embedded() or not top.get_meta("dismiss_on_scrim", true):
		return
	var point: Vector2 = get_window().get_final_transform().affine_inverse() * event.position
	var window := top
	while window:
		var bounds := Rect2(window.get_position_with_decorations(), window.get_size_with_decorations())
		if bounds.has_point(point):
			return
		# A child can have a dim over its parent or share the screen dim (e.g. save).
		var owner_window := window.get_parent() as Window
		if window.has_meta("scrim"):
			var shade := window.get_meta("scrim") as ColorRect
			var origin := Vector2(owner_window.position) if owner_window else Vector2.ZERO
			if shade.is_visible_in_tree() and shade.get_global_rect().has_point(point - origin):
				top.emit_signal.call_deferred("close_requested")
				return
		window = owner_window


func _close_modal_on_escape(event: InputEvent, viewport: Viewport) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	var top := _top_modal()
	if top:
		viewport.set_input_as_handled()
		top.emit_signal.call_deferred("close_requested")


func _input(event: InputEvent) -> void:
	if path == "slots" and not fading and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		show_menu()
		return
	_close_modal_on_escape(event, get_viewport())


func _unhandled_key_input(event: InputEvent) -> void:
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
	popup.focus_exited.connect(_restore_modal_focus, CONNECT_DEFERRED)
	popup.window_input.connect(func(event: InputEvent):
		if event.is_action_pressed("ui_cancel"):
			_close_modal_on_escape(event, popup)
			return
		if popup.gui_get_focus_owner() is LineEdit:
			return
		var shortcut := _personal_shortcut(event)
		if shortcut.is_empty() or section.is_empty() or section.begins_with("raid_") or section in ["rescue", "unarmed", "quick_slots", "dash_help", "quest_abandon", "npc_party", "npc_invite", "npc_talk", "npc_gift", "npc_gift_result", "companion_confirm", "settlement", "carrier_bag", "equip_companion", "transfer_item"]:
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
		if path == "city":
			popup.popup_hide.connect(raid_ui.show_notice, CONNECT_DEFERRED)
	return popup


func _preset_targets(preset: Dictionary) -> void:
	var popup := _modal()
	var body := _column(popup)
	_title_panel(body, "프리셋 저장")
	_label(body, "저장할 번호를 선택하세요. 기존 프리셋은 덮어씁니다.", 20)
	var targets := _row(body)
	for slot in range(1, CreatorPresets.SLOT_COUNT + 1):
		var existing := CreatorPresets.read(slot)
		var button := _button(targets, "%d번" % slot, func():
			if CreatorPresets.write(slot, preset) != OK:
				Toast.post("저장하지 못했습니다. 저장 공간을 확인해 주세요.")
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
	if preset.armor != "Shirt" or preset.weapon not in STARTING_WEAPONS or not sheet.weapons.has(preset.weapon):
		message = "%d번 프리셋을 현재 시작 장비에 맞춰 불러왔습니다." % slot
	preset.weapon = _starting_weapon(preset.weapon)
	preset.difficulty = Game.IRONMAN if preset.get("difficulty") == Game.IRONMAN else Game.NORMAL
	identity = preset
	show_creator(message)


func _appearance_arrows(parent: Control, preview: Control, title: String, key: String, ids: Array) -> void:
	var value := _choice_arrows(parent, title, func(step: int, label: Label):
		var index := posmod(ids.find(identity[key]) + step, ids.size())
		identity[key] = ids[index]
		label.text = str(index + 1)
		preview.queue_redraw()
	, true)
	value.text = str(ids.find(identity[key]) + 1)


func _choice_arrows(parent: Control, title: String, change: Callable, show_title := false) -> Label:
	var cell := _column(parent)
	if show_title:
		cell.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cell.alignment = BoxContainer.ALIGNMENT_CENTER
		cell.add_theme_constant_override("separation", 6)
		var heading := MarginContainer.new()
		# Halfway between the center of the left arrow and the center of the number.
		heading.add_theme_constant_override("margin_right", (CHOICE_ARROW_WIDTH + APPEARANCE_GAP) / 2)
		cell.add_child(heading)
		var caption := _label(heading, title, 23)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.add_theme_color_override("font_outline_color", INK)
		caption.add_theme_constant_override("outline_size", 2)
	var row := _row(cell)
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	const GAP := 3
	row.add_theme_constant_override("separation", GAP)
	var value := _label(row, "")
	# Fixed arrow spacing keeps the panel width independent of live sheet labels.
	value.custom_minimum_size.x = (APPEARANCE_GAP if show_title else EQUIPMENT_GAP) - 2 * GAP
	if not show_title:
		value.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		value.clip_text = true
		value.mouse_filter = Control.MOUSE_FILTER_PASS
		value.mouse_entered.connect(func():
			var font := value.get_theme_font("font")
			var width := font.get_string_size(value.text, HORIZONTAL_ALIGNMENT_LEFT, -1, value.get_theme_font_size("font_size")).x
			value.tooltip_text = value.text if width > value.size.x else ""
		)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for step: int in [-1, 1]:
		var arrow := _button(row, "<" if step < 0 else ">", change.bind(step, value))
		arrow.custom_minimum_size = Vector2(CHOICE_ARROW_WIDTH, 36)
		arrow.tooltip_text = title + (" 이전" if step < 0 else " 다음")
		if step < 0:
			row.move_child(arrow, 0)
	return value


func show_world() -> void:
	var problem := _creation_problem()
	if not problem.is_empty():
		Toast.post(problem)
		return
	identity.name = identity.name.strip_edges()
	_clear("world")
	_world(false)


func show_city(section := "overview") -> void:
	service = section
	# Loads reset the activity log even when the new journey starts in this city.
	if path == "city" and activity_log and world_map.current == Game.player.city:
		# Replace the old popup stack, keeping the map, sidebar and log in place.
		_hide_screen_popups()
		_refresh_world_resources()
	else:
		_clear("city")
		_world(true)
	if section == "guild" and Game.raid.departure_due():
		_service_popup("raid_depart")
	elif section != "overview":
		_service_popup(section)
	raid_ui.show_notice.call_deferred()


func _world(in_game: bool) -> void:
	var shell := _frame()
	var body := _row(shell)
	body.alignment = BoxContainer.ALIGNMENT_END if in_game else BoxContainer.ALIGNMENT_CENTER
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := _panel(body, 4)
	left.add_theme_constant_override("separation", 0)
	if in_game:
		var header := _title_band(left, "", WORLD_HEADER_HEIGHT, POPUP_TITLE_SIZE)
		world_date = header.get_child(0)
		var controls := _row(header)
		controls.size_flags_horizontal = Control.SIZE_SHRINK_END
		controls.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		controls.add_theme_constant_override("separation", 6)
		var raid_test := _button(controls, "레이드 테스트", raid_ui.test_button)
		var test := _button(controls, "테스트", start_field.bind(Expedition.BOSS_TEST))
		var outfit := _button(controls, "외형 편집", _service_popup.bind("outfit"))
		var menu := _button(controls, "메뉴", _world_menu)
		# Keep the date centered even on double-digit months and days.
		raid_test.custom_minimum_size.x = 134
		outfit.custom_minimum_size.x = 106
		test.custom_minimum_size.x = 76
		menu.custom_minimum_size.x = 76
		for action: Button in [raid_test, test, outfit, menu]:
			action.add_theme_font_size_override("font_size", 20)
	var map := KingdomMap.new()
	map.custom_minimum_size = Vector2(580, 490)
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(map)
	map.selected = selected_city
	map.current = int(Game.player.city) if in_game else 0
	map.city_selected.connect(_city_select.bind(in_game))
	var sidebar := _column(body)
	body.resized.connect(_size_world_panels.bind(body, left.get_parent(), sidebar, in_game))
	if not in_game:
		var starting_city := _panel(sidebar, 17)
		starting_city.get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
		_starting_city_detail(starting_city)
		return
	world_map = map
	var top := _panel(sidebar, 17)
	var buttons := _row(top)
	for entry: Array in [["character", "캐릭터"], ["inventory", "인벤토리"], ["journal", "일지"], ["companions", "동료"]]:
		var button := _button(buttons, entry[1], _service_popup.bind(entry[0]))
		button.custom_minimum_size.y = 45
		button.add_to_group("personal_menu_buttons")
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if entry[0] != "inventory":
			personal_notices[entry[0]] = _place_notice(button)
	_world_resources(top)
	var city_row := _row(sidebar)
	var town := _panel(city_row, 14)
	town.get_parent().custom_minimum_size = CITY_PANEL_SIZE
	town.add_theme_constant_override("separation", 0)
	_city_services(town)
	_refresh_world_resources()
	var history := _panel(city_row, 14)
	history.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	history.add_theme_constant_override("separation", 0)
	_city_heading(history, "활동 기록")
	activity_log = ActivityLog.new()
	history.add_child(activity_log)
	activity_log.setup(PLACE_ICONS, activity_position)


func _size_world_panels(body: HBoxContainer, map_panel: PanelContainer, sidebar: Control, in_game: bool) -> void:
	var available := body.size.x - body.get_theme_constant("separation")
	var compact := get_viewport_rect().size.x <= 1050
	var sidebar_width := maxf(320 if compact else 340, ceilf(available / (2.7 if compact else 3.2)))
	var header_height := WORLD_HEADER_HEIGHT if in_game else 0
	var border := map_panel.get_theme_stylebox("panel").get_minimum_size()
	var terrain: Dictionary = Game.data.map.terrain
	var map_width := roundf((body.size.y - border.y - header_height) * terrain.columns / terrain.rows)
	map_panel.custom_minimum_size.x = minf(available - sidebar_width, map_width + border.x)
	if in_game:
		# Keep the map in place and give both sidebar rows the former right gutter.
		sidebar_width += ceilf((available - map_panel.custom_minimum_size.x - sidebar_width) / 2.0)
	sidebar.custom_minimum_size.x = sidebar_width


func _world_resources(parent: Control) -> void:
	var rows := GridContainer.new()
	rows.columns = 2
	rows.add_theme_constant_override("h_separation", 12)
	rows.add_theme_constant_override("v_separation", 9)
	parent.add_child(rows)
	world_action = _world_meter(rows, "행동력")
	world_action.add_theme_stylebox_override("fill", _skin("meter", 3, 0, Color("#d3a05b")))
	world_food = _world_meter(rows, "포만감")
	world_food.add_theme_stylebox_override("fill", _skin("meter", 3, 0))
	world_food_hud = preload("res://scripts/satiety_hud.gd").new()
	screen.add_child(world_food_hud)
	world_food_hud.setup(world_food, false, false)
	_label(rows, "소지금", 25)
	var balance := _row(rows)
	balance.add_theme_constant_override("separation", 6)
	world_gold = _label(balance, "%d" % Game.player.gold, 24)
	_texture_rect(balance, preload("res://resource/UI/silver_coin.png"), Vector2(28, 28))


func _world_meter(rows: GridContainer, caption: String) -> ProgressBar:
	_label(rows, caption, 25)
	var gauge := ProgressBar.new()
	gauge.show_percentage = false
	gauge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gauge.custom_minimum_size.y = 32
	rows.add_child(gauge)
	var number := _label(gauge, "", 24, Color.WHITE)
	number.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	number.add_theme_color_override("font_outline_color", DARK_BROWN)
	number.add_theme_constant_override("outline_size", 7)
	number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gauge


func _refresh_world_resources() -> void:
	world_date.text = Game.date_label()
	world_gold.text = "%d" % Game.player.gold
	world_action.max_value = Game.stats().actionPoints
	world_action.value = Game.player.actionPoints
	world_food.max_value = Game.MAX_SATIETY
	world_food.value = Game.player.satiety
	for gauge: ProgressBar in [world_action, world_food]:
		gauge.get_child(0).text = "%d/%d" % [gauge.value, gauge.max_value]
	world_food_hud.refresh()
	for section: String in personal_notices:
		_refresh_personal_notice(section)
	# Selling or discarding a delivery item can revoke readiness in the open city.
	world_guild_notice.visible = Guild.has_notice()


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
	_title_panel(body, "도시 이동")
	if days > 0:
		_label(body, "%s까지 %d일이 걸립니다." % [city_name, days])
		if Game.raid.misses_deadline(days):
			_label(body, "이동 중 레이드 기한이 만료됩니다.", 20, RaidUI.RED)
		var actions := _row(body)
		_button(actions, "이동하기", func():
			if popup.visible and Game.travel(id):
				popup.hide()
				selected_city = int(Game.player.city)
				Toast.post("%s에 도착했습니다." % city_name)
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
	var heading := _row(parent)
	_label(heading, "도시 이름", 20, MUTED)
	_label(heading, city.name, 36)
	_separator(parent)
	var description := PanelContainer.new()
	description.custom_minimum_size.y = 184
	description.custom_maximum_size.x = 324
	description.size_flags_horizontal = Control.SIZE_FILL | Control.SIZE_SHRINK_CENTER
	description.add_theme_stylebox_override("panel", _style(IVORY, DARK_BROWN, 12, 2))
	parent.add_child(description)
	var text := _scroll(description)
	_label(text, city.description, 21, INK, true)
	_spacer(parent, false)
	_label(parent, "%s의 첫 여정" % identity.name, 21, MUTED, true)
	_button(parent, "이 도시에서 시작", _transition.bind(_start_journey), true)
	var back := _button(parent, "이전으로 돌아가기", show_creator)
	back.theme_type_variation = &"CreatorChoice"
	back.add_theme_stylebox_override("pressed", _button_skin(ButtonTone.IVORY_FACE, ButtonFace.DOWN, 8))
	back.add_theme_stylebox_override("hover_pressed", back.get_theme_stylebox("pressed"))


func _start_journey() -> void:
	var problem := _creation_problem()
	if not problem.is_empty():
		show_creator(problem)
		return
	# A sheet request can finish while choosing a city.
	var id := str(identity.weapon.get("path", "")).get_file()
	if id not in STARTING_WEAPONS or not sheet.weapons.has(id):
		show_creator("시작 무기 목록이 바뀌었습니다. 무기를 다시 선택해 주세요.")
		return
	identity.weapon = sheet.weapons[id]
	journal_tab = 0
	Game.start(identity, selected_city)
	show_city()


func _city_heading(parent: VBoxContainer, text: String) -> void:
	var title := _label(parent, text, 30, DARK_BROWN)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.custom_minimum_size.y = 58
	var rule := ColorRect.new()
	rule.color = DARK_BROWN
	rule.custom_minimum_size.y = 4
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rule)
	var gap := Control.new()
	gap.custom_minimum_size.y = 10
	parent.add_child(gap)


func _city_services(parent: VBoxContainer) -> void:
	_city_heading(parent, Game.city(Game.player.city).name)
	var places := _column(parent)
	places.add_theme_constant_override("separation", 6)
	var row_style := StyleBoxFlat.new()
	row_style.bg_color = IVORY
	row_style.border_color = Color("#946039")
	row_style.border_width_bottom = 2
	row_style.content_margin_left = PLACE_ICON_SPACE
	for destination: String in PLACE_ICONS:
		var caption: String = CITY_SERVICES.get(destination, Game.data.merchants.get(destination, ""))
		var action := show_city.bind(destination) if CITY_SERVICES.has(destination) else _open_shop.bind(destination)
		var button := _button(places, caption, action)
		button.add_to_group("city_service_buttons")
		button.custom_minimum_size.y = 62
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 28)
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			button.add_theme_stylebox_override(state, row_style)
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		for state in ["font_color", "font_pressed_color", "font_hover_pressed_color"]:
			button.add_theme_color_override(state, INK)
		for state in ["font_hover_color", "font_focus_color"]:
			button.add_theme_color_override(state, Color("#983d14"))
		var art: Texture2D = PLACE_ICONS[destination]
		var icon_size := art.get_size() if destination == "guild" else art.get_size() * PLACE_ICON_SCALE
		var icon := _texture_rect(button, art, icon_size, TextureRect.STRETCH_SCALE)
		icon.name = "PlaceIcon"
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.size = icon.custom_minimum_size
		var slot := Vector2(PLACE_ICON_SPACE, button.custom_minimum_size.y - row_style.border_width_bottom)
		icon.position = ((slot - icon.size) / 2).floor()
		if destination == "guild":
			world_guild_notice = _place_notice(button, PLACE_ICON_SCALE, 18)


func _outfit_preview(body: VBoxContainer) -> void:
	# Try on gear without changing the player, equipment slots or saved presets.
	var look: Dictionary = Game.player.appearance.duplicate(true)
	var row := _row(body)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 18)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _skin("portrait_frame", 12, 0))
	row.add_child(frame)
	var preview := AdventurerPreview.new()
	preview.custom_minimum_size.x = 320
	preview.appearance = look
	var right := AdventurerPreview.offhand_sprite(Game.item_at_slot("right").get("type", ""))
	if right.get("family") == "one_shield":
		preview.offhand_weapon = right
	frame.add_child(preview)
	var choices := _column(row)
	choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choices.alignment = BoxContainer.ALIGNMENT_CENTER
	choices.add_theme_constant_override("separation", 6)
	_label(choices, "복장", 24).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var armor_text := _choice_arrows(choices, "복장", func(step: int, value: Label):
		var ids := sheet.armor.keys()
		if ids.is_empty():
			return
		look.armor = ids[posmod(ids.find(look.armor) + step, ids.size())]
		value.text = sheet.armor[look.armor]
		preview.queue_redraw()
	)
	_separator(choices)
	_label(choices, "무기1", 24).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var weapons := [""]
	var shields := [""]
	var weapon_text := _choice_arrows(choices, "무기1", func(step: int, value: Label):
		var current := str(look.weapon.get("path", "")).get_file()
		var id: String = weapons[posmod(weapons.find(current) + step, weapons.size())]
		look.weapon = sheet.weapons.get(id, {})
		value.text = look.weapon.get("label", "미착용")
		preview.queue_redraw()
	)
	_separator(choices)
	_label(choices, "무기2", 24).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var shield_text := _choice_arrows(choices, "무기2", func(step: int, value: Label):
		var current := str(preview.offhand_weapon.get("path", "")).get_file()
		var id: String = shields[posmod(shields.find(current) + step, shields.size())]
		preview.offhand_weapon = sheet.weapons.get(id, {})
		value.text = preview.offhand_weapon.get("label", "미착용")
		preview.queue_redraw()
	)
	var update_shield := func():
		var two_handed := int(look.weapon.get("equip_type", 0)) > 0
		shield_text.text = "양손 무기 사용 중" if two_handed else preview.offhand_weapon.get("label", "미착용")
		for child in shield_text.get_parent().get_children():
			if child is Button:
				child.disabled = two_handed
	for child in weapon_text.get_parent().get_children():
		if child is Button:
			child.pressed.connect(update_shield, CONNECT_DEFERRED)
	var populate := func():
		weapons.assign([""])
		shields.assign([""])
		for id: String in sheet.weapons:
			if sheet.weapons[id].family == "projectile":
				continue
			if sheet.weapons[id].family == "one_shield":
				shields.append(id)
			else:
				weapons.append(id)
		var secondary := str(preview.offhand_weapon.get("path", "")).get_file()
		preview.offhand_weapon = sheet.weapons.get(secondary, {})
		if not sheet.armor.has(look.armor):
			look.armor = "Shirt"
		armor_text.text = sheet.armor.get(look.armor, "셔츠")
		var id := str(look.weapon.get("path", "")).get_file()
		look.weapon = sheet.weapons.get(id, {})
		weapon_text.text = look.weapon.get("label", "미착용")
		update_shield.call()
		preview.queue_redraw()
	populate.call()
	sheet.updated.connect(populate)
	body.tree_exiting.connect(func(): sheet.updated.disconnect(populate), CONNECT_ONE_SHOT)
	var hint := _label(body, "미리보기 전용입니다. 실제 착용 장비는 바뀌지 않습니다.", 20, MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _refresh_personal_notice(section: String) -> void:
	if not personal_notices.has(section):
		return
	var dot := personal_notices[section]
	if section == "character":
		var ready := Game.growth.ready_members()
		dot.visible = not ready.is_empty()
		dot.get_parent().tooltip_text = "능력치 투자 가능\n" + ", ".join(ready.values()) if dot.visible else ""
	else:
		dot.visible = Game.has_personal_notice(section)


func _place_notice(button: Button, magnification := 1.0, gap := 6) -> TextureRect:
	var notice_size := NOTICE_ICON.get_size() * magnification
	var notice := _texture_rect(button, NOTICE_ICON, notice_size, TextureRect.STRETCH_SCALE)
	notice.name = "PlaceNotice"
	notice.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var font := button.get_theme_font("font")
	var text_width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_CENTER, -1, button.get_theme_font_size("font_size")).x
	notice.size = notice_size
	if button.alignment == HORIZONTAL_ALIGNMENT_LEFT:
		var skin := button.get_theme_stylebox("normal")
		notice.set_anchors_preset(Control.PRESET_CENTER_LEFT)
		notice.position.x = skin.get_margin(SIDE_LEFT) + ceilf(text_width) + gap
		notice.position.y = roundf((button.size.y - skin.get_margin(SIDE_BOTTOM) - notice.size.y) / 2.0)
	else:
		notice.set_anchors_preset(Control.PRESET_CENTER)
		notice.position = button.size / 2.0 + Vector2(ceilf(text_width / 2.0) + gap, -notice.size.y / 2.0)
	return notice


func _open_shop(shop: String) -> void:
	if not Game.data.merchants.has(shop):
		return
	merchant = shop
	stock_page = 0
	show_city("shops")


func _title_band(parent: Control, title: String, height: int, font_size: int, inset := 6) -> PanelContainer:
	var band := PanelContainer.new()
	band.custom_minimum_size.y = height
	band.add_theme_stylebox_override("panel", _skin("title_plate", 4, inset))
	parent.add_child(band)
	var heading := _label(band, title, font_size, Color.WHITE)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return band


func _service_popup_body(popup: PopupPanel, title: String, large_header := false) -> VBoxContainer:
	var root_box := _column(popup)
	root_box.name = "Contents"
	popup.theme = theme.duplicate()
	var section: String = popup.get_meta("section")
	var layout := LARGE_LAYOUT if large_header else STANDARD_LAYOUT
	if section in PERSONAL_SECTIONS or section in ["shops", "guild_store"]:
		layout = LARGE_LAYOUT
		popup.theme.set_constant("separation", "VBoxContainer", 14)
		popup.theme.set_constant("separation", "HBoxContainer", 14)
		popup.theme.set_constant("h_separation", "GridContainer", 12)
		popup.theme.set_constant("v_separation", "GridContainer", 12)
		popup.theme.set_font_size("font_size", "Button", 33)
	elif section in ["inn", "explore", "square", "guild", "guild_registration", "guild_board"]:
		layout = LARGE_LAYOUT
	elif section in ["rescue", "unarmed", "raid_alert", "raid_depart"]:
		layout = DIALOG_LAYOUT
		popup.theme.set_constant("separation", "VBoxContainer", 11)
		popup.theme.set_constant("separation", "HBoxContainer", 11)
		popup.theme.set_font_size("font_size", "Button", 25)
	popup.theme.set_stylebox("panel", "PopupPanel", _skin("popup_frame", 11, layout.frame))
	root_box.add_theme_constant_override("separation", 0)
	var band := _title_band(root_box, title, layout.title_height, layout.title_font, layout.inset)
	if section not in ["inn", "unarmed", "dash_help"]:
		var close := _button(band, "X", popup.hide)
		close.tooltip_text = "닫기"
		close.custom_minimum_size = Vector2(layout.close_size, layout.close_size)
		close.add_theme_font_size_override("font_size", layout.close_font)
		close.size_flags_horizontal = Control.SIZE_SHRINK_END
		close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		close.theme_type_variation = "CreatorChoice"
		close.add_theme_stylebox_override("pressed", _button_skin(ButtonTone.IVORY_FACE, ButtonFace.DOWN, 8))

	var margin := MarginContainer.new()
	var padding: int = layout.padding
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8 if section == "inventory" and side == "bottom" else padding)
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_box.add_child(margin)
	return _column(margin)


func _service_popup(section: String, owner_popup: PopupPanel = null) -> void:
	if section == "guild" and Guild.rank_index() < 0:
		section = "guild_registration"
	var personal := section in PERSONAL_SECTIONS
	if personal and is_instance_valid(personal_popup) and personal_popup.visible:
		if personal_popup.get_meta("section") == section:
			personal_popup.hide()
		else:
			personal_popup.set_meta("section", section)
			personal_popup.remove_meta("inventory_owner")
			_refresh_service(personal_popup)
		return
	var popup := _modal(section, owner_popup)
	if personal:
		personal_popup = popup
		_modal_scrim(owner_popup if owner_popup else screen, popup)
	elif path == "city":
		_modal_scrim(owner_popup if owner_popup else screen, popup, Color(0, 0, 0, 0.75))
	if path == "field" and not owner_popup:
		field.process_mode = Node.PROCESS_MODE_DISABLED
		popup.popup_hide.connect(func():
			field.refresh_slots()
			field.process_mode = Node.PROCESS_MODE_INHERIT
		)
	if not owner_popup and path == "city" and (personal or section.begins_with("raid_") or section in ["guild", "guild_registration"]):
		var city_screen := screen
		popup.popup_hide.connect(func():
			if is_instance_valid(city_screen) and screen == city_screen and not fading:
				_refresh_world_resources()
		, CONNECT_DEFERRED)
	if owner_popup:
		popup.popup_hide.connect(_refresh_service.bind(owner_popup), CONNECT_DEFERRED)
	popup.popup_hide.connect(popup.queue_free)
	_fill_service(popup, section)
	_fit_service(popup)


func _modal_scrim(parent: Node, popup: PopupPanel, color := MODAL_SCRIM) -> ColorRect:
	var shade := ColorRect.new()
	shade.color = color
	parent.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	popup.set_meta("scrim", shade)
	popup.popup_hide.connect(shade.queue_free)
	return shade


func _fit_service(popup: PopupPanel) -> void:
	var section: String = popup.get_meta("section")
	if popup.visible and popup.get_meta("fitted_section", "") == section:
		return
	popup.set_meta("fitted_section", section)
	var fixed_size: Vector2i = FIXED_POPUP_SIZES.get(section, Vector2i.ZERO)
	if section == "companions" and Game.raid.party_locked():
		fixed_size.y += CompanionPanel.LOCK_HEIGHT
	if fixed_size != Vector2i.ZERO:
		popup.wrap_controls = false
		popup.min_size = fixed_size
		popup.popup_centered(popup.min_size)
	else:
		popup.min_size = Vector2i.ZERO
		popup.wrap_controls = true
		popup.popup_centered(Vector2i.ONE)
		popup.wrap_controls = false


func _refresh_service(popup: PopupPanel) -> void:
	if not is_instance_valid(popup) or not popup.visible or popup.is_queued_for_deletion():
		return
	# Trades and quest rewards refresh the popup while the world remains open.
	if is_instance_valid(world_gold):
		_refresh_world_resources()
	var old := popup.get_node("Contents") as Control
	var content_rect := old.get_rect()
	popup.remove_child(old)
	old.queue_free()
	_fill_service(popup, popup.get_meta("section"))
	if popup.get_meta("fitted_section", "") == popup.get_meta("section"):
		var content: Control = popup.get_node("Contents")
		content.position = content_rect.position
		content.size = content_rect.size
	_fit_service(popup)


func _fill_service(popup: PopupPanel, section: String) -> void:
	match section:
		"guild_store":
			GuildStore.new().setup(self, popup)
			return
		"raid_apply":
			RaidApplication.new().setup(self, popup)
			return
		"raid_roster":
			RaidRoster.new().setup(self, popup)
			return
		"raid_retreat":
			raid_ui.retreat(popup)
			return
		"raid_test":
			raid_ui.controls(_service_popup_body(popup, "레이드 테스트", true), popup)
			return
		"raid_board":
			raid_ui.board(_service_popup_body(popup, "특수 퀘스트", true), popup)
			return
		"raid_alert", "raid_depart":
			raid_ui.dialog(popup, section)
			return
	if section in ["journal", "companions"]:
		Game.mark_read(section)
	var titles := {"outfit": "외형 편집", "inventory": "인벤토리", "character": "캐릭터 정보", "journal": "일지", "companions": "동료", "guild_registration": "길드 가입", "guild_board": "길드 퀘스트", "inn_rest": "휴식", "craft": "제작"}
	var title: String = CITY_SERVICES.get(section, titles.get(section, Game.data.merchants[merchant]))
	var stack := _service_popup_body(popup, title)
	match section:
		"character":
			var info := CharacterInfo.new()
			stack.add_child(info)
			info.setup(self)
		"square":
			var square := TownSquare.new()
			stack.add_child(square)
			square.setup(self)
		"journal":
			var journal := Journal.new()
			stack.add_child(journal)
			journal.setup(self)
		"inventory": _inventory(stack)
		"outfit": _outfit_preview(stack)
		"inn":
			stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
			stack.alignment = BoxContainer.ALIGNMENT_CENTER
			var actions := _column(stack)
			actions.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			actions.custom_minimum_size.x = 256
			actions.add_theme_constant_override("separation", 14)
			_button(actions, "휴식", _service_popup.bind("inn_rest", popup))
			_button(actions, "거래", func():
				merchant = "inn"
				stock_page = 0
				_service_popup("shops", popup)
			)
			_button(actions, "나가기", popup.hide)
			for button: Button in actions.get_children():
				button.custom_minimum_size.y = 54
				button.add_theme_font_size_override("font_size", 25)
		"inn_rest":
			stack.custom_minimum_size.x = 356
			_inn_rest(stack)
		"guild_registration": _guild_registration(stack, popup)
		"guild": _guild(stack)
		"guild_board": _guild_board(stack, popup)
		"explore": _explore(stack)
		"shops": _shop(stack)
		"companions":
			var panel := CompanionPanel.new()
			stack.add_child(panel)
			panel.setup(self)
		"craft":
			stack.custom_minimum_size = Vector2(540, 450)
			_craft(stack)


func _bag(parent: Control, layout: BagGrid.Layout, shop := "", holder := "player") -> BagGrid:
	var grid := BagGrid.new()
	grid.layout = layout
	grid.holder = holder
	grid.merchant = shop
	parent.add_child(grid)
	grid.item_selected.connect(_item_menu.bind(grid), CONNECT_DEFERRED)
	grid.item_moved.connect(func(_item): grid.queue_redraw())
	return grid


func _inventory_members() -> Array[Dictionary]:
	var result: Array[Dictionary] = [{"id":"player", "name":Game.player.name}]
	for row: Dictionary in Game.social.member_rows():
		if not row.npc.is_empty():
			result.append(row)
	return result


func _inventory_card(parent: Control, member: Dictionary, selected: bool, action: Callable) -> Button:
	var card := _button(parent, "", action)
	card.custom_minimum_size = Vector2(156, 156)
	card.clip_contents = true
	card.accessibility_name = member.name
	var edge := Color("#a66a21") if selected else DARK_BROWN
	var face := Color("#ffdf98") if selected else IVORY
	card.add_theme_stylebox_override("normal", _style(face, edge, 0, 4 if selected else 3))
	card.add_theme_stylebox_override("hover", _style(Color("#ffe6b6"), edge, 0, 4))
	card.add_theme_stylebox_override("pressed", _style(GOLD, edge, 0, 4))
	var portrait := AdventurerPreview.new()
	if member.id == "player":
		portrait.use_equipped_appearance()
	else:
		portrait.use_npc(member.npc)
	portrait.fixed_zoom = 2.25
	portrait.position = Vector2(4, 4)
	portrait.size = Vector2(148, 110)
	card.add_child(portrait)
	var nameplate := _label(card, member.name, 24, INK)
	nameplate.position = Vector2(5, 111)
	nameplate.size = Vector2(146, 40)
	nameplate.clip_text = true
	nameplate.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nameplate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nameplate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nameplate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if selected:
		nameplate.add_theme_stylebox_override("normal", _style(DARK_BROWN, DARK_BROWN, 0, 0))
		nameplate.add_theme_color_override("font_color", IVORY)
	if FONT.get_string_size(member.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x > 146:
		nameplate.add_theme_font_size_override("font_size", 19)
		card.tooltip_text = member.name
	return card


func _select_inventory(popup: PopupPanel, id: String) -> void:
	if not is_instance_valid(popup) or not popup.visible or popup.get_meta("section") != "inventory":
		return
	if id == popup.get_meta("inventory_owner", "player") or popup.has_node("ItemActions"):
		return
	popup.set_meta("inventory_owner", id)
	_refresh_service(popup)


func _inventory(parent: Control) -> void:
	var popup := parent.get_window() as PopupPanel
	var members := _inventory_members()
	var holder: String = popup.get_meta("inventory_owner", "player")
	if not members.any(func(m): return m.id == holder):
		holder = "player"
	popup.set_meta("inventory_owner", holder)
	var row := _row(parent)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var party := _panel(row, 12)
	party.name = "InventoryMembers"
	for member in members:
		var card := _inventory_card(party, member, holder == member.id, _select_inventory.bind(popup, member.id))
		card.name = "InventoryMember_" + member.id
	var gear := _panel(row, 24)
	_bag(gear, BagGrid.Layout.EQUIPMENT, "", holder).name = "InventoryGear"
	var bag := _panel(row, 24)
	_bag(bag, BagGrid.Layout.BAG, "", holder).name = "InventoryBag"
	for column in [party, gear, bag]:
		var panel: PanelContainer = column.get_parent()
		panel.get_theme_stylebox("panel").content_margin_bottom *= 0.5
	_inventory_footer(bag, 0, holder)


func _inventory_footer(bag: Control, height := 0, holder := "player") -> void:
	var footer := _row(bag)
	footer.custom_minimum_size.y = height
	var weight: float = Game.carried_weight_kg() if holder == "player" else Game.loot.inventory(holder).weight / 10.0
	var capacity: float = Game.stats().capacityKg if holder == "player" else Game.npc_stats(Game.social.person(holder)).capacityKg
	var tint := INK
	if weight >= capacity:
		tint = Color("#a01e18")
	elif weight * 10 >= capacity * 8:
		tint = Color("#99460e")
	_label(footer, "무게 : %.1f/%.1fkg" % [weight, capacity], 30, tint)
	_spacer(footer)
	_label(footer, "소지금 : %d" % Game.loot.wallet(holder), 30)
	_texture_rect(footer, preload("res://resource/UI/silver_coin.png"), Vector2(42, 42)).size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _item_menu(item: Dictionary, grid: BagGrid) -> void:
	if item.is_empty() or not is_instance_valid(grid) or not grid.is_visible_in_tree():
		return
	var owner_popup := grid.get_window() as PopupPanel
	if owner_popup.get_node_or_null("ItemActions") or owner_popup.get_meta("inventory_owner", "player") != grid.holder:
		return
	var transferable: bool = path == "city" and owner_popup.get_meta("section") == "inventory" \
			and grid.merchant.is_empty() and grid.layout == BagGrid.Layout.BAG \
			and Game.gear.can_transfer(grid.holder, item) and _inventory_members().size() > 1
	if not transferable and grid.merchant.is_empty() and grid.holder != "player" and not item.has("slot") and Game.data.items[item.type].category not in ["equipment", "ammo"]:
		return
	grid._clear_hover()
	if grid.merchant == "market" and Game.is_trade_good(item.type):
		_market_order(item, grid, owner_popup)
		return
	grid.selected = item
	grid.queue_redraw()
	var menu := _modal("", owner_popup)
	menu.name = "ItemActions"
	var column := _column(menu)
	column.custom_minimum_size.x = 225
	column.add_theme_constant_override("separation", 14)
	var actions: Dictionary = {}
	var definition: Dictionary = Game.data.items[item.type]
	if not grid.merchant.is_empty():
		var buying := grid.layout == BagGrid.Layout.STOCK
		var price := int(definition.price) if buying else Game.sale_price(grid.merchant, item)
		actions["buy" if buying else "sell"] = "%s %d" % ["구매" if buying else "판매", price]
	elif item.has("slot"):
		actions.unequip = "착용 해제"
	else:
		if definition.get("category") in ["equipment", "ammo"]:
			actions.equip = "착용하기"
			if grid.holder == "player" and _inventory_members().size() > 1:
				actions.lend = "동료 착용"
		elif grid.holder == "player" and definition.get("category") == "consumable":
			actions.use = "사용하기"
			if Game.is_quick_consumable(item.type):
				actions.quick = "퀵슬롯"
		if transferable:
			actions.transfer = "전달하기"
		if grid.holder == "player":
			actions.discard = "버리기"
	for action: String in actions:
		var button := _button(column, actions[action], _choose_item_action.bind(menu, owner_popup, action, item, grid.merchant, grid.holder))
		if action in ["buy", "sell"]:
			button.icon = preload("res://resource/UI/silver_coin.png")
			button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			button.add_theme_constant_override("icon_max_width", 36)
	_button(column, "그만두기", menu.hide)
	for button: Button in column.get_children():
		button.custom_minimum_size.y = 59
		button.add_theme_font_size_override("font_size", 33)
		button.add_theme_color_override("font_focus_color", CREAM)
	if not grid.merchant.is_empty() and owner_popup.get_meta("party_trade", false):
		var buyer: String = Game.player.name if grid.holder == "player" else Game.social.person(grid.holder).name
		var balance: int = Game.loot.wallet(grid.holder)
		var change := -int(definition.price) if actions.has("buy") else Game.sale_price(grid.merchant, item)
		var summary := _label(column, "%s   %d → %d" % [buyer, balance, balance + change], 22, INK if balance + change >= 0 else Color("#9c211a"))
		summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.move_child(summary, 0)
	if actions.has("buy") and Game.is_pending_skillbook(definition):
		var warning := _label(column, Game.BOOK_PENDING_MESSAGE, 20, Color("#92351e"))
		warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.move_child(warning, 1)
	menu.popup_hide.connect(func():
		if is_instance_valid(grid):
			grid.selected = {}
			grid.queue_redraw()
		menu.queue_free()
	)
	var at := Vector2i(grid.get_global_mouse_position()) + owner_popup.position + Vector2i(4, 4)
	menu.reset_size()
	var bounds := Rect2i(owner_popup.position, owner_popup.size)
	at = at.clamp(bounds.position, (bounds.end - menu.size).max(bounds.position))
	menu.popup(Rect2i(at, menu.size))
	column.find_children("*", "Button", false, false)[0].grab_focus()


func _market_order(item: Dictionary, grid: BagGrid, popup: PopupPanel) -> void:
	var buying := grid.layout == BagGrid.Layout.STOCK
	var totals := Game.market_totals(item, buying)
	if totals.is_empty():
		if buying and Game.player.gold < Game.market_unit_price(item.type, true):
			Toast.post("소지금이 부족합니다.")
		else:
			Toast.post(Game.bag_failure(item.type) if buying else "판매할 수 없습니다.")
		return
	grid.selected = item
	grid.queue_redraw()
	var menu := _modal("", popup)
	menu.name = "ItemActions"
	if buying:
		# The city is already dimmed. Cover the market too and ignore clicks on either layer.
		menu.set_meta("dismiss_on_scrim", false)
		var shade := _modal_scrim(popup, menu, Color(0, 0, 0, 0.75))
		shade.top_level = true
	var column := _column(menu)
	column.custom_minimum_size.x = 549
	column.add_theme_constant_override("separation", 15)
	var verb := "구매" if buying else "판매"
	var title := _label(column, "%s %s" % [Game.data.items[item.type].name, verb], 39)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_separator(column)
	var info := _row(column)
	_label(info, "%s %d개" % ["시장 재고" if buying else "보유 수량", item.quantity], 30)
	_spacer(info)
	_label(info, "첫 단가 %d 실링" % totals[0], 30)
	var line := _row(column)
	var slider := HSlider.new()
	slider.min_value = 1
	slider.max_value = totals.size()
	slider.step = 1
	slider.value = 1
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size.y = 42
	var grip := preload("res://resource/UI/slider_knob.png").get_image()
	grip.resize(24, 24, Image.INTERPOLATE_NEAREST)
	var knob := ImageTexture.create_from_image(grip)
	slider.add_theme_icon_override("grabber", knob)
	slider.add_theme_icon_override("grabber_highlight", knob)
	slider.add_theme_stylebox_override("slider", _skin("meter", 3, 5, MUTED))
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_button(line, "-", func(): slider.value -= 1)
	line.add_child(slider)
	_button(line, "+", func(): slider.value += 1)
	_button(line, "최대", func(): slider.value = slider.max_value)
	var summary := _label(column, "", 33)
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var balance := _label(column, "", 29, MUTED)
	balance.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var update := func(value: float):
		var count := int(value)
		var total := totals[count - 1]
		summary.text = "%d개  /  합계 %d 실링" % [count, total]
		balance.text = "거래 후 소지금 %d 실링" % (Game.player.gold + (-total if buying else total))
	slider.value_changed.connect(update)
	update.call(1)
	var actions := _row(column)
	var confirm := _button(actions, verb, func():
		if not menu.visible or not popup.visible:
			return
		var count := int(slider.value)
		var total := Game.trade_market(item, buying, count)
		menu.hide()
		if total > 0:
			Toast.post("%s %d개 %s, %d 실링" % [Game.data.items[item.type].name, count, verb, total])
		elif buying and count > Game.weight_capacity(item.type):
			Toast.post(Game.WEIGHT_LIMIT_MESSAGE)
		else:
			Toast.post("거래할 수 없습니다. 수량과 소지금을 확인하세요.")
		_refresh_service(popup)
	, true)
	confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(actions, "그만두기", menu.hide).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for row in [line, actions]:
		row.add_theme_constant_override("separation", 14)
		for control in row.get_children():
			if control is Button:
				control.custom_minimum_size = Vector2(58, 58)
				control.add_theme_font_size_override("font_size", 33)
	menu.popup_hide.connect(func():
		if is_instance_valid(grid):
			grid.selected = {}
			grid.queue_redraw()
		menu.queue_free()
	)
	menu.popup_centered()
	slider.grab_focus()


func _choose_item_action(menu: PopupPanel, popup: PopupPanel, action: String, item: Dictionary, shop: String, holder := "player") -> void:
	if not is_instance_valid(menu) or not menu.visible:
		return
	menu.hide()
	if not is_instance_valid(popup) or not popup.visible or popup.get_meta("inventory_owner", "player") != holder:
		return
	if action in ["buy", "sell"] and (popup.get_meta("section") != "shops" or shop != merchant):
		return
	if action == "transfer":
		if path == "city" and popup.get_meta("section") == "inventory" and shop.is_empty() and Game.gear.can_transfer(holder, item):
			TransferDialog.new().open(self, popup, holder, item)
	elif holder != "player" and action in ["buy", "sell"]:
		var buying := action == "buy"
		var price := int(Game.data.items[item.type].price) if buying else Game.sale_price(shop, item)
		if Game.gear.trade(holder, shop, item, buying):
			Toast.post("%s · %s %s, %d 실링" % [Game.social.person(holder).name, Game.data.items[item.type].name, "구매" if buying else "판매", price])
		else:
			Toast.post(Game.gear.failure)
		_refresh_service(popup)
	elif holder != "player":
		_manage_gear(popup, holder, item, action)
	elif action == "lend":
		_companion_picker(popup, item)
	elif action == "quick":
		_consumable_picker(popup, item.type)
	elif action == "discard":
		var prompt := "%s %d개를 버릴까요?" % [Game.data.items[item.type].name, item.get("quantity", 1)]
		_confirm(popup, prompt, _apply_item_action.bind(popup, action, item, shop))
	else:
		_apply_item_action(popup, action, item, shop)


func _companion_picker(owner_popup: PopupPanel, item: Dictionary) -> void:
	var popup := _skill_popup(owner_popup, "equip_companion")
	var body := _service_popup_body(popup, "동료 착용", true)
	body.add_theme_constant_override("separation", 16)
	var item_name: String = Game.data.items[item.type].name
	if item.type == "arrow":
		item_name += " 1개"
	_label(body, "%s  ·  착용할 동료를 선택하세요." % item_name, 26).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var targets := _row(body)
	targets.alignment = BoxContainer.ALIGNMENT_CENTER
	targets.add_theme_constant_override("separation", 12)
	for member in _inventory_members().slice(1):
		var card := _inventory_card(targets, member, false, _lend_gear.bind(popup, owner_popup, member.id, item))
		card.name = "EquipOn_" + member.id
	_label(body, "교체하거나 해제하면 파티장 가방으로 돌아옵니다.", 22, MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var cancel := _button(body, "취소", popup.hide)
	cancel.custom_minimum_size = Vector2(186, 56)
	cancel.add_theme_font_size_override("font_size", 26)
	cancel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_fit_service(popup)


func _lend_gear(picker: PopupPanel, popup: PopupPanel, id: String, item: Dictionary) -> void:
	if not is_instance_valid(picker) or not picker.visible:
		return
	picker.hide()
	_manage_gear(popup, id, item, "lend")


func _manage_gear(popup: PopupPanel, id: String, item: Dictionary, action: String) -> void:
	if not is_instance_valid(popup) or not popup.visible or popup.get_meta("section") != "inventory":
		return
	var ok := false
	match action:
		"lend": ok = Game.gear.wear_from_player(id, item)
		"equip": ok = Game.gear.equip(id, item)
		"unequip": ok = Game.gear.unequip(id, item)
		_: return
	if not ok:
		Toast.post(Game.gear.failure)
		return
	if path == "field" and not field.testing:
		field.party.refresh_equipment(field, id)
	popup.set_meta("inventory_owner", id)
	var verb := "착용 해제" if action == "unequip" else "착용"
	var npc := Game.social.person(id)
	var notice := "%s · %s %s" % [npc.name, Game.data.items[item.type].name, verb]
	var main: Dictionary = Game.data.items.get(npc.equipment.get("left", ""), {})
	if main.get("kind") == "bow" and npc.equipment.get("right") != "arrow":
		notice += " · 화살을 착용해야 공격할 수 있습니다."
	elif main.get("kind") == "staff" and not npc.get("skills", []).any(func(skill):
		return skill.get("id") == "magic_arrow" and int(skill.get("level", 0)) > 0):
		notice += " · 마법 화살을 배워야 공격할 수 있습니다."
	Toast.post(notice)
	_refresh_service(popup)


func _apply_item_action(popup: PopupPanel, action: String, item: Dictionary, shop: String) -> void:
	if not is_instance_valid(popup) or not popup.visible:
		return
	var definition: Dictionary = Game.data.items[item.type]
	var item_name := str(definition.name)
	var message := ""
	match action:
		"buy":
			if int(Game.player.gold) < int(definition.price):
				message = "소지금이 부족합니다."
			elif Game.buy(shop, item.type):
				message = "%s 구매, %d 실링" % [item_name, definition.price]
			else:
				message = Game.bag_failure(item.type)
		"sell":
			var price := Game.sale_price(shop, item)
			if Game.sell(shop, item):
				message = "%s 판매, %d 실링" % [item_name, price]
		"equip":
			if Game.equip(item):
				message = "%s 착용" % item_name
			else:
				message = "착용 조건 또는 다른 장비를 넣을 가방 공간을 확인하세요."
		"unequip":
			message = "%s 착용 해제" % item_name if Game.unequip(item) else "가방에 빈 공간이 부족합니다."
		"use":
			if definition.get("useEffect") == "return":
				if path == "field" and field.raid_test:
					popup.hide()
					field._return_to_city.call_deferred()
					return
				if path == "field" and Game.discard(item, false):
					popup.hide()
					field._finish()
					Toast.post("귀환의 두루마리로 도시에 돌아왔습니다.")
					return
				message = "탐험 지역에서 사용할 수 있습니다."
			elif Game.consumable_remaining(item.type) > 0:
				message = "%s 재사용까지 %.1f초 남았습니다." % ["물약" if Game.is_potion(item.type) else "음식", ceilf(Game.consumable_remaining(item.type) * 10) / 10]
			elif Game.use_item(item):
				if definition.get("learnSkill") == "dash":
					_refresh_service(popup)
					_dash_help(popup)
					return
				message = "%s 사용" % item_name
			elif Game.is_pending_skillbook(definition):
				message = Game.BOOK_PENDING_MESSAGE
			elif definition.has("learnSkill"):
				message = "이미 배운 기술입니다."
			elif definition.has("heal") or definition.has("satiety"):
				message = "회복할 수치가 이미 가득 찼습니다."
			else:
				message = "지금은 사용할 수 없습니다."
		"discard":
			if Game.discard(item, true):
				message = "%s 버림" % item_name
	if path == "field" and action in ["equip", "unequip"]:
		field.skills.shield.validate(field)
	Toast.post(message)
	_refresh_service(popup)


func _skill_popup(owner_popup: PopupPanel, section: String) -> PopupPanel:
	var popup := _modal(section, owner_popup)
	var dim := Color(0, 0, 0, 0.75)
	# Embedded windows draw above the scene. Cover the owner and its background separately.
	var backdrop := owner_popup.get_meta("scrim") as ColorRect
	var original := backdrop.color
	backdrop.color = dim
	_modal_scrim(owner_popup, popup, dim).top_level = true
	popup.popup_hide.connect(func(): backdrop.color = original)
	popup.popup_hide.connect(popup.queue_free)
	return popup


func _dash_help(owner_popup: PopupPanel) -> void:
	var popup := _skill_popup(owner_popup, "dash_help")
	var body := _service_popup_body(popup, "질주 습득", true)
	body.add_theme_constant_override("separation", 16)
	var frame := _panel(body, 6)
	var image := _texture_rect(frame, preload("res://resource/UI/dash_help.png"), Vector2(720, 224))
	image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var keys := _row(body)
	keys.alignment = BoxContainer.ALIGNMENT_CENTER
	keys.add_theme_constant_override("separation", 16)
	for caption: String in ["WASD 또는 방향키", "+", "Space"]:
		var key := _label(keys, caption, 28, INK)
		key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if caption != "+":
			key.add_theme_stylebox_override("normal", _button_skin(ButtonTone.IVORY_FACE, ButtonFace.RAISED, 10))
			key.custom_minimum_size = Vector2(166 if caption == "Space" else 270, 56)
	_label(body, "이동 키를 누른 채 Space를 누르면 이동 방향으로 질주합니다.", 24).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var confirm := _button(body, "확인", popup.hide, true)
	confirm.custom_minimum_size = Vector2(202, 60)
	confirm.add_theme_font_size_override("font_size", 28)
	confirm.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_fit_service(popup)
	confirm.grab_focus()


func _consumable_picker(owner_popup: PopupPanel, type: String) -> void:
	var popup := _skill_popup(owner_popup, "quick_slots")
	var body := _service_popup_body(popup, "퀵슬롯 설정", true)
	body.add_theme_constant_override("separation", 18)
	var prompt := _row(body)
	prompt.alignment = BoxContainer.ALIGNMENT_CENTER
	var consumable: Dictionary = Game.data.items[type]
	_texture_rect(prompt, Game.texture(consumable.image), Vector2(48, 48))
	var label := _label(prompt, "%s  ·  등록할 슬롯을 선택하세요." % consumable.name, 26)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var slots := _row(body)
	slots.alignment = BoxContainer.ALIGNMENT_CENTER
	slots.add_theme_constant_override("separation", 16)
	for key: String in Game.CONSUMABLE_KEYS:
		var bound: String = Game.player.potionSlots.get(key, "")
		var current: Dictionary = Game.data.items.get(bound, {})
		var caption: String = "등록 해제" if bound == type else current.get("name", "비어 있음")
		var button := _button(slots, "%s\n%s" % [key, caption], func():
			if bound == type:
				Game.player.potionSlots.erase(key)
			else:
				Game.assign_consumable(key, type)
			popup.hide()
		)
		button.custom_minimum_size = Vector2(222, 96)
		button.add_theme_font_size_override("font_size", 21)
	var cancel := _button(body, "취소", popup.hide)
	cancel.custom_minimum_size = Vector2(180, 56)
	cancel.add_theme_font_size_override("font_size", 26)
	cancel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_fit_service(popup)


func _inn_rest(parent: VBoxContainer) -> void:
	parent.add_theme_constant_override("separation", 12)
	var rate := _label(parent, "하루 %d실링, 행동력 %d 회복" % [Game.INN_DAILY_COST, Game.INN_DAILY_RECOVERY], 20, MUTED)
	rate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var duration := _label(parent, "", 26)
	duration.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := _row(parent)
	_label(row, "1일", 18)
	var days := HSlider.new()
	days.min_value = 1
	days.max_value = Game.INN_MAX_DAYS
	days.step = 1
	days.value = 1
	days.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(days)
	_label(row, "%d일" % Game.INN_MAX_DAYS, 18)
	_separator(parent)
	var cost := _label(parent, "", 20)
	var recovery := _label(parent, "", 20)
	var warning := _label(parent, "", 20, RaidUI.RED)
	warning.visible = Game.raid.misses_deadline(Game.INN_MAX_DAYS)
	var confirm := _button(parent, "휴식", func():
		var count := int(days.value)
		if parent.get_window().visible and Game.rest(count):
			Toast.post("여관에서 %d일 쉬었습니다." % count)
			parent.get_window().hide()
	, true)
	var update := func(value: float):
		var count := int(value)
		var total := count * Game.INN_DAILY_COST
		var after := mini(Game.stats().actionPoints, int(Game.player.actionPoints) + count * Game.INN_DAILY_RECOVERY)
		duration.text = "%d일" % count
		cost.text = "숙박비 %d실링  /  소지금 %d실링" % [total, Game.player.gold]
		recovery.text = "행동력 %d → %d" % [Game.player.actionPoints, after]
		if warning.visible:
			var late := Game.raid.misses_deadline(count)
			warning.text = "휴식 중 레이드 기한이 만료됩니다." if late else "레이드 기한까지 %d일" % Game.raid.remaining()
			warning.add_theme_color_override("font_color", RaidUI.RED if late else MUTED)
		confirm.disabled = total > Game.player.gold
		confirm.text = "숙박비 부족" if confirm.disabled else "휴식"
	days.value_changed.connect(update)
	update.call(days.value)


func _dialog_message(body: VBoxContainer, message: String, font_size := 24) -> Label:
	var message_area := Control.new()
	message_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(message_area)
	var prompt := _label(message_area, message, font_size, INK, true)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return prompt


func _registration_font() -> FontVariation:
	if not registration_font:
		registration_font = FONT.duplicate()
		var pixels: FontFile = registration_font.base_font.duplicate()
		pixels.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		pixels.hinting = TextServer.HINTING_NONE
		pixels.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		registration_font.base_font = pixels
	return registration_font


func _guild_registration(body: VBoxContainer, popup: PopupPanel) -> void:
	var joined := Guild.rank_index() >= 0
	var message := "축하합니다! 지금부터 G등급 모험가입니다.\n길드에서 활약해 더 높은 등급에 도전하세요." if joined else "아직 모험가 길드에 가입하지 않았습니다.\n길드에 가입하시겠습니까?"
	body.add_theme_constant_override("separation", 11)
	var prompt := _dialog_message(body, message, 27)
	prompt.add_theme_constant_override("line_spacing", 8)
	var body_font: FontVariation = _registration_font().duplicate()
	body_font.spacing_glyph = 2
	prompt.add_theme_font_override("font", body_font)
	prompt.add_theme_color_override("font_color", Color("#251b13"))
	prompt.add_theme_stylebox_override("normal", _style(IVORY, IVORY, 0, 0))
	var choices := _row(body)
	choices.alignment = BoxContainer.ALIGNMENT_CENTER
	var primary: Button
	if joined:
		primary = _button(choices, "확인", popup.hide, true)
	else:
		primary = _button(choices, "예", func():
			if popup.visible and Guild.rank_index() < 0:
				Game.player.adventurerRank = "G"
				Game.add_activity("guild", "길드 가입", "G등급 모험가로 등록")
				_refresh_service(popup)
		, true)
		_button(choices, "아니오", popup.hide)
	for button: Button in choices.get_children():
		button.custom_minimum_size = Vector2(112, 54)
		button.add_theme_font_override("font", _registration_font())
		button.add_theme_font_size_override("font_size", 27)
	primary.add_theme_color_override("font_focus_color", OUTER)
	primary.add_theme_color_override("font_hover_pressed_color", INK)
	primary.grab_focus.call_deferred()


func _guild_number(amount: int) -> String:
	var digits := str(amount)
	for i in range(digits.length() - 3, 0, -3):
		digits = digits.insert(i, ",")
	return digits


func _guild_status(status: VBoxContainer, popup: PopupPanel) -> void:
	var progress := Guild.rank_progress()
	var limit := Guild.active_limit()
	var ready := Guild.can_promote()
	status.alignment = BoxContainer.ALIGNMENT_CENTER
	status.add_theme_constant_override("separation", 8)
	var rank := _row(status)
	_label(rank, "현재 등급", 26, MUTED).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label(rank, "%s등급" % Game.player.adventurerRank, 33, OCHRE)
	_spacer(rank)
	if progress.maximum:
		_label(rank, "완료 의뢰", 26, MUTED).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_label(rank, "%s건" % _guild_number(Guild.ledger().completed), 26).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	else:
		_label(rank, "다음 등급", 26, MUTED).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_label(rank, "%s등급" % Game.GRADES[progress.next], 33, OCHRE)
	var totals := _row(status)
	_label(totals, "누적 공헌도", 24, MUTED)
	_label(totals, _guild_number(progress.points), 24)
	_spacer(totals)
	_label(totals, "의뢰 한도", 24, MUTED)
	_label(totals, "%d건" % limit, 24)
	var line := _row(status)
	_label(line, "승급 진행도", 24, MUTED).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var gauge := ProgressBar.new()
	gauge.show_percentage = false
	gauge.max_value = 1 if progress.maximum else progress.required
	gauge.value = 1 if progress.maximum else progress.earned
	gauge.custom_minimum_size.y = 40
	gauge.add_theme_stylebox_override("background", _style(DARK_BROWN, INK, 0, 1))
	gauge.add_theme_stylebox_override("fill", _style(Color("#497554"), INK, 0, 1))
	gauge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(gauge)
	var caption := "최고 등급" if progress.maximum else "%s / %s" % [_guild_number(progress.earned), _guild_number(progress.required)]
	var value := _label(gauge, caption, 25, Color.WHITE)
	value.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if progress.maximum:
		_label(status, "모든 등급의 의뢰를 받을 수 있습니다.", 25).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		return
	var target: String = Game.GRADES[progress.next]
	var remaining := "%s등급 승급 가능" % target if ready else "%s등급까지 공헌도 %s 필요" % [target, _guild_number(progress.remaining)]
	_label(status, remaining, 25, Color("#335e3e") if ready else INK).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var unlocks: PackedStringArray = []
	var quests := Guild.rank_unlock(progress.next)
	if not quests.is_empty():
		unlocks.append(quests + " 의뢰 해금")
	var next_limit := Guild.active_limit(progress.next)
	if next_limit > limit:
		unlocks.append("수락 한도 %d건" % next_limit)
	if not unlocks.is_empty():
		_label(status, "승급 시 " + ", ".join(unlocks), 22, MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var promote := _button(status, "승급", func():
		if Guild.promote():
			Toast.post("%s등급 모험가로 승급했습니다." % Game.player.adventurerRank)
			_refresh_service(popup)
	)
	promote.custom_minimum_size = Vector2(170, 52)
	promote.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	promote.add_theme_font_size_override("font_size", 27)
	promote.disabled = not ready
	if ready:
		_place_notice(promote, PLACE_ICON_SCALE, 10)


func _guild(body: VBoxContainer) -> void:
	var popup := body.get_window() as PopupPanel
	if not popup.has_meta("checked_mail"):
		popup.set_meta("checked_mail", true)
		if Guild.deliver_letters() > 0:
			Game.record("목적지 길드에 편지를 전달했습니다.")
			Game.add_activity("guild", "편지 전달", "%s 길드" % Game.city(Game.player.city).name)
			Toast.post("편지를 전달했습니다. 의뢰를 받은 도시로 돌아가 보고하세요.")
	body.add_theme_constant_override("separation", 14)
	var panel := PanelContainer.new()
	var paper := _style(IVORY, OCHRE, 16, 2)
	paper.corner_detail = 1
	paper.anti_aliasing = false
	panel.add_theme_stylebox_override("panel", paper)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(panel)
	_guild_status(_column(panel), popup)
	var actions := _column(body)
	actions.add_theme_constant_override("separation", 14)
	var quests := _button(actions, "길드 퀘스트", _service_popup.bind("guild_board", popup))
	var special := _button(actions, "특수 퀘스트", _service_popup.bind("raid_board", popup))
	var store := _button(actions, "거래", _service_popup.bind("guild_store", popup))
	store.disabled = Game.raid.stock().is_empty()
	special.disabled = not Game.raid.local()
	if Game.raid.departure_due():
		_place_notice(special, PLACE_ICON_SCALE, 10)
	for button: Button in actions.get_children():
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 70
		button.add_theme_font_size_override("font_size", 33)
	if Guild.has_quest_notice():
		_place_notice(quests, PLACE_ICON_SCALE, 10)


func _guild_board(stack: Control, popup: PopupPanel) -> void:
	var toolbar := _row(stack)
	var board := QuestBoard.new()
	_scroll(stack).add_child(board)
	board.quests_changed.connect(_refresh_service.bind(popup))
	board.setup(self, toolbar)


func _shop(parent: Control) -> void:
	var row := _row(parent)
	var stock_box := _panel(row, 24)
	var stock := Game.stock(merchant)
	var pages := maxi(1, ceili(stock.size() / float(Game.BAG_SIDE * Game.BAG_SIDE)))
	stock_page = clampi(stock_page, 0, pages - 1)
	var popup := parent.get_window() as PopupPanel
	var members := _inventory_members()
	var party_trade: bool = merchant in Game.gear.SHOPS and members.size() > 1
	var holder: String = popup.get_meta("inventory_owner", "player")
	if not party_trade or not members.any(func(m): return m.id == holder):
		holder = "player"
	popup.set_meta("inventory_owner", holder)
	popup.set_meta("party_trade", party_trade)
	if party_trade:
		_title_band(stock_box, "판매 물품", 58, 27)
	var catalog := _bag(stock_box, BagGrid.Layout.STOCK, merchant, holder)
	catalog.stock = stock
	catalog.page = stock_page
	if pages > 1 or merchant == "market":
		var controls := _row(stock_box)
		controls.alignment = BoxContainer.ALIGNMENT_CENTER
		controls.custom_minimum_size.y = 57
		if merchant == "market":
			_button(controls, "최근 소문", Callable()).custom_minimum_size.x = 210
		if pages > 1:
			for step: int in [-1, 1]:
				_button(controls, "<" if step < 0 else ">", func():
					stock_page = posmod(stock_page + step, pages)
					_refresh_service(parent.get_window())
				)
	var bag := _panel(row, 24)
	if party_trade:
		Supplies.shop_header(self, bag, members, holder)
	_bag(bag, BagGrid.Layout.BAG, merchant, holder)
	_inventory_footer(bag, 57, holder)


func _craft(parent: Node) -> void:
	var body := _scroll(parent)
	var choice := OptionButton.new()
	choice.add_item("제작법 선택")
	var recipes: Array[Dictionary] = []
	for recipe: Dictionary in Game.data.recipes:
		if not Game.data.items.has(recipe.type):
			continue
		recipes.append(recipe)
		choice.add_item("%s, %s" % [Game.data.items[recipe.type].name, recipe.place])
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
	_label(body, "%s  Lv. %d / %d" % [recipe.skillName, int(skill.level) + 1, recipe.requiredLevel], 20, OCHRE)
	for material: Dictionary in recipe.materials:
		var found := ""
		for type: String in Game.data.items:
			if Game.data.items[type].name == material.name:
				found = type
				break
		var owned := Game.quantity(found)
		qualified = qualified and owned >= int(material.count)
		material_ids[found] = int(material.count)
		_label(body, "%s  %d / %d" % [material.name, owned, material.count], 20)
	var craft := _button(body, "제작하기", func():
		var reason := Game.craft_item(recipe.type, material_ids)
		if reason.is_empty():
			Game.practice(recipe.skill, 10)
			Game.record("%s 제작" % Game.data.items[recipe.type].name)
			Game.add_activity(merchant, "제작 완료", Game.data.items[recipe.type].name)
			Toast.post("%s 제작" % Game.data.items[recipe.type].name)
		else:
			Toast.post(reason)
		show_city("craft")
	, true)
	craft.disabled = not qualified


func _explore(parent: Control) -> void:
	var regions: Array = (Game.data.regions + Guild.expeditions()).filter(
		func(r: Dictionary): return int(r.city) == int(Game.player.city))
	var order := {"필드": 0, "던전": 1, "특수": 2}
	regions.sort_custom(func(a: Dictionary, b: Dictionary):
		var first: int = order.get(a.type, 3)
		var second: int = order.get(b.type, 3)
		return a.stars < b.stars if first == second else first < second)

	if regions.is_empty():
		var empty := _label(parent, "이 도시에는 등록된 탐험지역이 없습니다.", 22, MUTED)
		empty.size_flags_vertical = Control.SIZE_EXPAND_FILL
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		return
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = EXPLORATION_COLUMNS
	grid.add_theme_constant_override("h_separation", EXPLORATION_GAP)
	grid.add_theme_constant_override("v_separation", EXPLORATION_GAP)
	scroll.add_child(grid)
	var width: int = EXPLORATION_WIDTH
	if regions.size() > 2 * EXPLORATION_COLUMNS:
		width -= ceili(scroll.get_v_scroll_bar().get_combined_minimum_size().x)
	var card_width := floori(float(width - (EXPLORATION_COLUMNS - 1) * EXPLORATION_GAP) / EXPLORATION_COLUMNS)
	for region: Dictionary in regions:
		_exploration_card(grid, region, card_width)


func _exploration_card(grid: GridContainer, region: Dictionary, width: int) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(width, EXPLORATION_CARD_HEIGHT)
	panel.add_theme_stylebox_override("panel", _style(IVORY, DARK_BROWN, 13, 2))
	grid.add_child(panel)
	var card := _column(panel)
	card.add_theme_constant_override("separation", 6)
	var ink := Color("#b52926") if region.type == "특수" else INK
	var title_size := 27
	while title_size > 17 and FONT.get_string_size(region.name, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x > width - 26:
		title_size -= 1
	var heading := _label(card, region.name, title_size, ink)
	heading.custom_minimum_size.y = 28
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label(card, "유형 : " + region.type, 19, ink).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var stars := clampi(int(region.stars), 1, Game.GRADES.length())
	_label(card, "★".repeat(stars), 25, OCHRE).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label(card, "추천 등급 : %s등급" % Game.GRADES[stars - 1], 19).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var monsters := _panel(card, 8)
	monsters.add_theme_constant_override("separation", 4)
	_label(monsters, "등장 몬스터", 19).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_separator(monsters)
	_label(monsters, ", ".join(region.monsters), 19, INK, true)
	_spacer(card, false)
	_button(card, "이동", start_field.bind(region), true).custom_minimum_size.y = 42


func start_field(region: Dictionary) -> void:
	if int(Game.player.actionPoints) <= 0:
		Toast.post("행동력이 부족합니다. 여관에서 휴식하세요.")
		if region.id != Expedition.BOSS_TEST.id and not _top_modal():
			show_city("explore")
		return
	if Game.unarmed():
		_warn_unarmed(region)
		return
	_transition(_enter_field.bind(region))


func _warn_unarmed(region: Dictionary) -> void:
	var owner_popup := _top_modal() as PopupPanel
	if owner_popup and owner_popup.get_meta("section") == "unarmed":
		return
	var popup := _modal("unarmed", owner_popup)
	_modal_scrim(owner_popup if owner_popup else screen, popup, Color(0, 0, 0, 0.75))
	var body := _service_popup_body(popup, "무기 미착용")
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	_label(body, "현재 공격 가능한 무기를 착용하지 않았습니다.", 25).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label(body, "맨손으로는 몬스터와의 전투가 매우 위험합니다.", 25, Color("#942e22")).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var prompt := _label(body, "그래도 탐험을 진행하시겠습니까?", 27)
	prompt.custom_minimum_size.y = 70
	prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var buttons := _row(body)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	var proceed := _button(buttons, "탐험하기", func():
		if popup.visible and not fading:
			popup.hide()
			_transition(_enter_field.bind(region))
	, true)
	var cancel := _button(buttons, "돌아가기", popup.hide)
	cancel.theme_type_variation = "CreatorChoice"
	for button: Button in [proceed, cancel]:
		button.custom_minimum_size = Vector2(226, 60)
		button.add_theme_font_size_override("font_size", 25)
	popup.popup_hide.connect(popup.queue_free)
	_fit_service(popup)
	cancel.grab_focus()


func enter_raid() -> void:
	if path == "city" and Game.raid.can_enter():
		Toast.hide()
		_transition(_enter_field.bind(Expedition.RAID_TEST))


func _enter_field(region: Dictionary) -> void:
	_clear("field")
	if region.id not in [Expedition.BOSS_TEST.id, Expedition.RAID_TEST.id]:
		var name_text: String = region.name
		var final_consonant := (name_text.unicode_at(name_text.length() - 1) - 0xac00) % 28
		var suffix := "로 이동" if final_consonant in [0, 8] else "으로 이동"
		Game.add_activity("explore", "던전 진입" if region.type == "던전" else "탐험 출발", name_text + suffix)
	field = Expedition.new()
	field.region = region
	field.returned.connect(_field_returned)
	screen.add_child(field)
	field.shortcuts.menu_requested.connect(_service_popup)
	# The field uses a fixed-width TextureButton with a hand-drawn caption.
	for section: String in ["character", "companions"]:
		var button: TextureButton = field.shortcuts.buttons[section]
		var notice := _texture_rect(button, NOTICE_ICON, NOTICE_ICON.get_size())
		notice.size = NOTICE_ICON.get_size()
		notice.position = Vector2(button.size.x - notice.size.x - 5, (button.size.y - notice.size.y) / 2)
		personal_notices[section] = notice
		_refresh_personal_notice(section)
	field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _field_returned(rescue_message: String) -> void:
	var greeting: String = field.pet_greeting if field else ""
	var report: Dictionary = field.raid_report
	await _transition(_resume_world.bind(report))
	if not report.is_empty():
		if report.has("pool"):
			_show_raid_result(report)
		else:
			Toast.post("레이드 참여 명단을 확인할 수 없어 정산을 보류했습니다.")
		return
	if rescue_message.is_empty():
		if not greeting.is_empty():
			Toast.post(greeting + " · 반가워하며 곁으로 달려옵니다.")
		return
	var popup := _modal("rescue")
	_modal_scrim(screen, popup)
	var body := _service_popup_body(popup, "탐험 실패")
	_dialog_message(body, rescue_message)
	var confirm := _button(body, "확인", popup.hide)
	confirm.custom_minimum_size = Vector2(101, 45)
	confirm.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	popup.popup_hide.connect(popup.queue_free)
	_fit_service(popup)
	confirm.grab_focus()


func _show_raid_result(report: Dictionary) -> void:
	var popup := _modal("raid_result")
	_modal_scrim(screen, popup, Color(0, 0, 0, 0.75))
	var body := _service_popup_body(popup, "레이드 결과", true)
	var result := RaidResult.new()
	body.add_child(result)
	result.ui = self
	result.setup(report)
	result.confirmed.connect(popup.hide)
	popup.popup_hide.connect(popup.queue_free)
	_fit_service(popup)


func _resume_world(report: Dictionary = {}) -> void:
	if not report.is_empty():
		# Removing the arena restores the original player and log synchronously.
		# Settle before constructing the city sidebar and its activity feed.
		screen.remove_child(field)
		field.queue_free()
		Game.raid.Settlement.settle(Game.raid, report)
	selected_city = int(Game.player.city)
	show_city()


func _world_menu() -> void:
	var popup := _modal()
	var shade := _modal_scrim(screen, popup)
	shade.color = Color(0, 0, 0, 0.75)
	var body := _panel(popup)
	_title_panel(body, "메뉴")
	var save := _button(body, "저장하기", _show_save.bind(popup))
	_button(body, "불러오기", _show_save.bind(popup, true))
	_button(body, "설정", Callable()).disabled = true
	_button(body, "메인 화면으로", _confirm.bind(popup, "저장하지 않은 여정은 사라집니다. 메인 화면으로 돌아갈까요?", show_menu))
	var exit_game := _button(body, "게임 종료", _confirm.bind(popup, "저장하지 않은 여정은 사라집니다. 게임을 종료할까요?", get_tree().quit))
	exit_game.disabled = not OS.has_feature("windows")
	popup.popup_hide.connect(popup.queue_free)
	popup.popup_centered(Vector2i(240, 1))
	save.grab_focus()


func _restore_modal_focus() -> void:
	var top := _top_modal()
	if top and top.is_embedded() and not top.has_focus():
		var focused := Window.get_focused_window()
		if not focused or not top.is_ancestor_of(focused):
			top.grab_focus()


func _show_save(menu: PopupPanel, loading := false) -> void:
	var popup := _modal("", menu)
	var body := _panel(popup)
	var header := _row(body)
	_title_panel(header, "불러오기" if loading else "저장하기")
	_spacer(header)
	_button(header, "닫기", popup.hide)
	_slot_cards(body, popup, loading)
	popup.popup_hide.connect(popup.queue_free)
	popup.min_size.x = 500
	popup.popup_centered(Vector2i(popup.min_size.x, menu.size.y))


func show_load() -> void:
	_clear("slots")
	sheet.refresh()
	var shell := _frame(110, 60)
	var nav := _nav(shell, "이어하기", Game.TITLE)
	_button(nav, "뒤로", show_menu)
	_slot_cards(shell)


func _slot_summary(info: Dictionary) -> String:
	if info.get("read_only", false):
		return "더 최신 버전의 저장본"
	if info.state == "damaged":
		return "손상된 저장본"
	if info.player.is_empty():
		return "빈 슬롯"
	var value: Dictionary = info.player
	var text := "%s, %s" % [value.name, Game.city(int(value.city)).name]
	if info.state == "backup":
		text += " (백업 복구본)"
	elif info.state == "legacy":
		text += " (이전 저장본 복구)" if info.get("recovered", false) else " (이전 저장본)"
	return text


func _slot_cards(parent: Control, popup: PopupPanel = null, loading := true) -> void:
	for slot in range(1, 4):
		var info := Game.slot_info(slot, true)
		var card := _panel(parent, 12 if popup else 17)
		var details: Control = _row(card) if popup else card
		_label(details, "슬롯 %d" % slot, 26, OCHRE)
		var summary := _label(details, _slot_summary(info), 21, MUTED)
		if popup:
			# Keep the 500 px dialog width even for a 12-character name plus recovery notice.
			summary.custom_maximum_size.x = 224
			summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			summary.tooltip_text = summary.text
		var action := _load_journey.bind(slot) if loading else _save.bind(slot)
		if loading and popup:
			action = _confirm.bind(popup, "저장하지 않은 진행 상황은 사라집니다.\n슬롯 %d의 여정을 불러올까요?" % slot, action)
		elif not loading and info.state != "empty":
			var message := "슬롯 %d의 기존 여정을 덮어쓸까요?" % slot
			if info.state == "damaged":
				message = "슬롯 %d의 저장본이 손상되었습니다.\n이 슬롯에 새로 저장할까요?" % slot
			action = _confirm.bind(popup, message, action)
		var button := _button(details, "불러오기" if loading else "저장", action, true)
		button.disabled = info.get("read_only", false) or (loading and info.player.is_empty())


func _load_journey(slot: int) -> void:
	if fading:
		return
	if not Game.load_slot(slot):
		Toast.post("이 슬롯의 저장 데이터를 읽을 수 없습니다.")
		return
	# A different journey has its own log and journal. Do not retain the old scroll offset.
	activity_log = null
	activity_position = {}
	journal_tab = 0
	_transition(_resume_world)


func _save(slot: int) -> void:
	if Game.save_slot(slot) != OK:
		Toast.post("저장하지 못했습니다. 다른 슬롯이나 저장 공간을 확인해 주세요.")
		return
	Toast.post("슬롯 %d에 여정을 저장했습니다." % slot)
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
