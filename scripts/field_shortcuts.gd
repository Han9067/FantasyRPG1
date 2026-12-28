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
const FULL := {"hp":"체력이 최대치입니다.", "mp":"마나가 최대치입니다."}
const MENU := {"character":"캐릭터", "inventory":"인벤토리", "journal":"일지", "companions":"동료"}
const MENU_GAP := 112 # 12px in the preview, plus 100px.
const FLASH_TIME := 0.2
const SLOT := Vector2(56, 76)

var buttons: Dictionary[String, TextureButton] = {}
var amounts := {}
var flashes := {}
var consumable_tenths := {}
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
	for key: String in Game.CONSUMABLE_KEYS + ["dash"]:
		var x: int = dash_x if key == "dash" else -260 + 62 * Game.CONSUMABLE_KEYS.find(key)
		var button := _button(key, Vector2(x, -16), SLOT)
		button.draw.connect(_draw_slot.bind(key))
		if key == "dash":
			button.pressed.connect(dash_requested.emit)
			button.tooltip_text = "질주, 이동 중 Space"
		else:
			button.pressed.connect(use_consumable.bind(key))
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


func refresh_consumables() -> void:
	for key: String in Game.CONSUMABLE_KEYS:
		var id: String = Game.player.potionSlots.get(key, "")
		var count := 0 if id.is_empty() else Game.quantity(id)
		amounts[key] = count
		var button := buttons[key]
		button.disabled = count == 0
		button.mouse_default_cursor_shape = Control.CURSOR_ARROW if button.disabled else Control.CURSOR_POINTING_HAND
		button.tooltip_text = "" if id.is_empty() else "%s, %d개" % [Game.data.items[id].name, count]
		if Game.is_potion(id) and Game.data.items[id].get("heal") == "hp":
			button.tooltip_text += "\nShift + %s  동료에게 주기" % key.to_upper()
		if button.disabled:
			flashes.erase(key)
		button.queue_redraw()


func use_consumable(key: String) -> void:
	var id: String = Game.player.potionSlots.get(key, "")
	if id.is_empty() or buttons[key].disabled or Game.player.hp <= 0 or Game.consumable_remaining(id) > 0:
		return
	var definition: Dictionary = Game.data.items[id]
	var potion := Game.is_potion(id)
	if potion:
		var resource: String = definition.heal
		if Game.player[resource] >= Game.stats()[resource]:
			Toast.post(FULL[resource])
			return
	for item: Dictionary in Game.player.items:
		if item.type != id or item.has("slot"):
			continue
		if Game.use_item(item):
			flashes[key] = FLASH_TIME
			refresh_consumables()
			Toast.post("%s 사용" % definition.name)
		elif not potion:
			Toast.post("행동력과 포만감이 가득 찼습니다.")
		return


func _dash_cover(seconds: float) -> int:
	return ceili(48 * clampf(seconds / float(Game.data.active.dash.cooldown), 0, 1))


func update_dash(seconds: float, insufficient: bool, stunned: bool) -> void:
	var dash := buttons["dash"]
	dash.visible = Game.player.activeSkills.has("dash")
	if seconds == remaining and insufficient == low_sp and stunned == blocked:
		return
	if remaining > 0 and seconds <= 0 and not insufficient and not stunned:
		flashes.dash = FLASH_TIME
	if insufficient != low_sp or stunned != blocked or ceili(seconds * 10) != ceili(remaining * 10) \
			or _dash_cover(seconds) != _dash_cover(remaining):
		dash.queue_redraw()
	remaining = seconds
	low_sp = insufficient
	blocked = stunned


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
	for key: String in Game.CONSUMABLE_KEYS:
		var id: String = Game.player.potionSlots.get(key, "")
		var tenths := 0 if id.is_empty() else ceili(Game.consumable_remaining(id) * 10)
		if tenths != consumable_tenths.get(key, 0):
			consumable_tenths[key] = tenths
			buttons[key].queue_redraw()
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
	_plate(b, 56, 56, Color("#fff0d1"), GOLD if active or ready or (not b.disabled and b.is_hovered()) else TRIM)
	var id: String = Game.player.potionSlots.get(key, "")
	var amount: int = amounts.get(key, 0)
	if dash or not id.is_empty():
		var art := Game.texture(Game.data.active.dash.icon if dash else Game.data.items[id].image)
		if (dash and (low_sp or blocked)) or (not dash and amount == 0):
			art = _gray(art)
		var side := 40 if dash else 48
		b.draw_texture_rect(art, Rect2(28 - side / 2, 27 - side / 2, side, side), false)
	if not dash and not id.is_empty():
		var seconds := Game.consumable_remaining(id)
		if seconds > 0 and amount > 0:
			var duration := Game.POTION_COOLDOWN if Game.is_potion(id) else Game.FOOD_COOLDOWN
			b.draw_rect(Rect2(4, 4, 48, ceilf(48 * seconds / duration)), Color("#150f1cc0"))
			_text(b, "%.1f" % (ceilf(seconds * 10) / 10), 0, 29, 56, 21, Color.WHITE, 4)
		var count := str(amount)
		var pixels := 16 if count.length() <= 4 else 12
		var right := 51 - ceili(FONT.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x)
		_text(b, count, right, 49, -1, pixels, Color.WHITE if amount > 0 else Color("#ffaba0"), 4)
	elif dash and remaining > 0:
		b.draw_rect(Rect2(4, 4, 48, _dash_cover(remaining)), Color("#150f1cc0"))
		_text(b, "%.1f" % (ceilf(remaining * 10) / 10), 0, 36, 56, 23, Color.WHITE, 5)
	elif dash and low_sp:
		_text(b, "SP", 0, 36, 56, 21, Color("#ff7474"), 4)
	if flash > 0:
		b.draw_rect(Rect2(4, 4, 48, 48), Color(GOLD, flash * 0.5))
		b.draw_rect(Rect2(1, 1, 54, 54), Color(IVORY, flash), false, 3)
	b.draw_rect(Rect2(2, 56, 52, 20), EDGE)
	b.draw_rect(Rect2(4, 56, 48, 18), GOLD if active else BROWN)
	_text(b, "SPACE" if dash else key, 0, 70, 56, 14 if dash else 16, EDGE if active else IVORY)
