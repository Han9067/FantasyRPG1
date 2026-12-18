extends Node2D

# Positioned relative to the first numbered slot so the ten skills stay centered.
signal menu_requested(section: String)
signal dash_requested

const FONT := preload("res://assets/fonts/game_font.tres")
const GOLD := Color("#ffd26b")
const IVORY := Color("#fff2d4")
const EDGE := Color("#251815")
const BROWN := Color("#533322")
const TRIM := Color("#bc8d59")
const KEYS := {"hp":"Q", "mp":"E", "dash":"SPACE"}
const BASE := {"hp":"health", "mp":"magic"}
const FULL := {"hp":"체력이 최대치입니다.", "mp":"마나가 최대치입니다."}
const MENU := {"character":"캐릭터", "inventory":"인벤토리", "journal":"일지", "companions":"동료"}
const MENU_GAP := 112 # 12px in the preview, plus 100px.
const FLASH_TIME := 0.2
const SLOT := Vector2(56, 76)

var buttons: Dictionary[String, TextureButton] = {}
var stock := {}
var selected := {}
var flashes := {}
var muted := {}
var remaining := 0.0
var low_sp := false
var blocked := false
var skill_slots: Array[Button]
var wheel_index := 0
var skill_flash := 0.0
var skill_success := false


func setup(slots: Array[Button], row_width: int) -> void:
	skill_slots = slots
	var dash_x := row_width + 12
	for key: String in KEYS:
		var x: int = {"hp": -130, "mp": -68, "dash": dash_x}[key]
		var button := _button(key, Vector2(x, -16), SLOT)
		button.draw.connect(_draw_slot.bind(key))
		if key == "dash":
			button.pressed.connect(dash_requested.emit)
			button.tooltip_text = "질주, 이동 중 Space"
		else:
			button.pressed.connect(use_potion.bind(key))
			button.gui_input.connect(_potion_input.bind(key))
	var menu_x := dash_x + 56 + MENU_GAP
	for section: String in MENU:
		var button := _button(section, Vector2(menu_x, 0), Vector2(102, 44))
		button.draw.connect(_draw_menu.bind(section))
		button.pressed.connect(menu_requested.emit.bind(section))
		menu_x += 106


func _button(key: String, at: Vector2, extent: Vector2) -> TextureButton:
	var button := TextureButton.new()
	button.position = at
	button.size = extent
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	buttons[key] = button
	add_child(button)
	return button


func _potion_input(event: InputEvent, key: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		buttons[key].accept_event()
		menu_requested.emit(key + "_potion")


func settings(key: String) -> Dictionary:
	var options: Dictionary = Game.player.get_or_add("potionSlots", {})
	return options.get_or_add(key, {"auto":true, "type":""})


func refresh_potions() -> void:
	stock = {"hp":{}, "mp":{}}
	for item: Dictionary in Game.player.items:
		if item.has("slot"):
			continue
		var definition: Dictionary = Game.data.items[item.type]
		var key: String = definition.get("heal", "")
		if definition.get("itemClass") == "물약" and stock.has(key):
			stock[key][item.type] = int(stock[key].get(item.type, 0)) + int(item.get("quantity", 1))
	for key: String in BASE:
		var pref := settings(key)
		var choices := available(key)
		# Manual selection lasts until depleted. With auto off, keep the empty slot pinned.
		if pref.auto and not stock[key].has(pref.type):
			pref.type = ""
		var id: String = pref.type
		if id.is_empty():
			id = choices.front() if not choices.is_empty() else BASE[key]
			if not pref.auto and not choices.is_empty():
				pref.type = id
		selected[key] = id
		buttons[key].tooltip_text = "%s, %d개\n우클릭으로 물약 선택 및 자동 교체 설정" % [Game.data.items[id].name, stock[key].get(id, 0)]
		buttons[key].queue_redraw()


func available(key: String) -> Array:
	var types: Array = stock[key].keys()
	types.sort_custom(func(a, b): return Game.data.items[a].amount < Game.data.items[b].amount)
	return types


func set_auto(key: String, enabled: bool) -> void:
	var pref := settings(key)
	pref.auto = enabled
	pref.type = "" if enabled else selected[key]
	refresh_potions()


func choose(key: String, id: String) -> void:
	if stock[key].has(id):
		settings(key).type = id
		refresh_potions()


func use_potion(key: String) -> void:
	if Game.player.hp <= 0:
		return
	refresh_potions()
	var id: String = selected[key]
	if not stock[key].has(id):
		Toast.post("%s이 없습니다." % Game.data.items[id].name)
		return
	if Game.player[key] >= Game.stats()[key]:
		Toast.post(FULL[key])
		return
	for item: Dictionary in Game.player.items:
		if item.type == id and not item.has("slot") and Game.use_item(item):
			flashes[key] = FLASH_TIME
			refresh_potions()
			Toast.post("%s을 마셨습니다." % Game.data.items[id].name)
			return


func update_dash(seconds: float, insufficient: bool, stunned: bool) -> void:
	var dash := buttons["dash"]
	dash.visible = Game.player.activeSkills.has("dash")
	if remaining > 0 and seconds <= 0 and not insufficient and not stunned:
		flashes.dash = FLASH_TIME
	if seconds != remaining or insufficient != low_sp or stunned != blocked:
		remaining = seconds
		low_sp = insufficient
		blocked = stunned
		dash.queue_redraw()


func scroll_skills(step: int) -> void:
	wheel_index = posmod(wheel_index + step, skill_slots.size())
	skill_flash = 0.0
	queue_redraw()


func flash_skill(success: bool) -> void:
	skill_success = success
	skill_flash = FLASH_TIME if success else 0.45
	queue_redraw()


func _draw() -> void:
	if skill_slots.is_empty():
		return
	# Draw over the cooldown shade without intercepting any slot clicks.
	var slot := skill_slots[wheel_index]
	var tint := GOLD
	if skill_flash > 0:
		tint = Color.WHITE if skill_success else Color("#ff997e")
	draw_set_transform(slot.position)
	var rect := Rect2(Vector2.ZERO, slot.size)
	draw_rect(rect, Color(tint, 0.25 if skill_flash > 0 else 0.1))
	draw_rect(rect.grow(1), EDGE, false, 3)
	draw_rect(rect, tint, false, 4)
	for x in [-2, slot.size.x - 6]:
		for y in [-2, slot.size.y - 6]:
			draw_rect(Rect2(x, y, 8, 8), IVORY)
	draw_rect(Rect2(2, 2, 15, 17), tint)
	draw_string(FONT, Vector2(1, 16), str((wheel_index + 1) % 10), HORIZONTAL_ALIGNMENT_CENTER, 17, 15, EDGE)
	for i in 4:
		var width := 22 - i * 6
		draw_rect(Rect2((slot.size.x - width) / 2, -5 + i * 2, width, 2), tint)


func _process(delta: float) -> void:
	if skill_flash > 0:
		skill_flash = maxf(0, skill_flash - delta)
		if skill_flash == 0:
			queue_redraw()
	if flashes.is_empty():
		return
	for key: String in flashes.keys():
		flashes[key] -= delta
		if flashes[key] <= 0:
			flashes.erase(key)
		buttons[key].queue_redraw()


func _gray(texture: Texture2D) -> Texture2D:
	if not muted.has(texture):
		var image := texture.get_image()
		image.convert(Image.FORMAT_RGBA8)
		for y in image.get_height():
			for x in image.get_width():
				var c := image.get_pixel(x, y)
				var v := c.get_luminance()
				image.set_pixel(x, y, Color(v, v, v, c.a))
		muted[texture] = ImageTexture.create_from_image(image)
	return muted[texture]


func _plate(b: Control, width: int, height: int, fill: Color, trim: Color) -> void:
	b.draw_rect(Rect2(3, 0, width-6, height), EDGE)
	b.draw_rect(Rect2(0, 3, width, height-6), EDGE)
	b.draw_rect(Rect2(3, 2, width-6, height-4), trim)
	b.draw_rect(Rect2(2, 3, width-4, height-6), trim)
	b.draw_rect(Rect2(4, 4, width-8, height-8), fill)


func _text(b: Control, value: String, x: int, y: int, width: int, pixels: int, ink: Color, outline := 0) -> void:
	if outline:
		b.draw_string_outline(FONT, Vector2(x,y), value, HORIZONTAL_ALIGNMENT_CENTER, width, pixels, outline, EDGE)
	b.draw_string(FONT, Vector2(x,y), value, HORIZONTAL_ALIGNMENT_CENTER, width, pixels, ink)


func _draw_menu(section: String) -> void:
	var b := buttons[section]
	var hover := b.is_hovered()
	var down := b.is_pressed()
	var bg := GOLD if down else (Color("#fff1bd") if hover else BROWN)
	_plate(b, 102, 44, bg, GOLD if hover else TRIM)
	b.draw_rect(Rect2(5, 4, 92, 2), Color("#ffffff36"))
	_text(b, MENU[section], 0, 29 + int(down), 102, 19, EDGE if hover or down else IVORY)


func _draw_slot(key: String) -> void:
	var b := buttons[key]
	var dash := key == "dash"
	var flash := float(flashes.get(key, 0)) / FLASH_TIME
	var ready := dash and remaining <= 0 and not low_sp and not blocked
	var active := b.is_pressed() or flash > 0
	_plate(b, 56, 56, Color("#fff0d1"), GOLD if active or ready or b.is_hovered() else TRIM)
	var amount: int = 0 if dash else stock[key].get(selected[key], 0)
	var art := Game.texture(Game.data.active.dash.icon if dash else Game.data.items[selected[key]].image)
	if (not dash and amount == 0) or (dash and (low_sp or blocked)):
		art = _gray(art)
	var side := 40 if dash else 48
	b.draw_texture_rect(art, Rect2(28 - side / 2, 27 - side / 2, side, side), false)
	if not dash:
		var count := str(amount)
		var pixels := 16 if count.length() <= 4 else 12
		var right := 51 - ceili(FONT.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x)
		_text(b, count, right, 49, -1, pixels, Color.WHITE if amount else Color("#ff7474"), 4)
	elif remaining > 0:
		var ratio := clampf(remaining / float(Game.data.active.dash.cooldown), 0, 1)
		b.draw_rect(Rect2(4, 4, 48, ceilf(48 * ratio)), Color("#150f1cc0"))
		_text(b, "%.1f" % (ceilf(remaining * 10) / 10), 0, 36, 56, 23, Color.WHITE, 5)
	elif low_sp:
		_text(b, "SP", 0, 36, 56, 21, Color("#ff7474"), 4)
	if flash > 0:
		b.draw_rect(Rect2(4, 4, 48, 48), Color(GOLD, flash * 0.5))
		b.draw_rect(Rect2(1, 1, 54, 54), Color(IVORY, flash), false, 3)
	b.draw_rect(Rect2(2, 56, 52, 20), EDGE)
	b.draw_rect(Rect2(4, 56, 48, 18), GOLD if active else BROWN)
	_text(b, KEYS[key], 0, 70, 56, 14, EDGE if active else IVORY)
