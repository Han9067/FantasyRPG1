extends "res://scripts/roster_panel.gd"

const Profiles := preload("res://scripts/companion_profiles.gd")
const GREEN := Color("#226044")
const RED := Color("#a23e22")
const EDGE := Color("#a66a21")
const CENTER := HORIZONTAL_ALIGNMENT_CENTER
const RIGHT := HORIZONTAL_ALIGNMENT_RIGHT

var inventory: PopupPanel
var popup: PopupPanel
var sender: String
var sender_name: String
var source: Dictionary
var available: int
var targets: Array[Dictionary] = []
var chosen := -1
var paper: Panel
var remaining: Label
var direction: Label
var slider: HSlider
var amount: Label
var maximum: Label
var minus: Button
var plus: Button
var max_button: Button
var status: Label
var weight: Label
var confirm: Button


func open(adventure: Control, parent: PopupPanel, holder: String, item: Dictionary) -> void:
	ui = adventure
	inventory = parent
	sender = holder
	source = item
	available = int(item.get("quantity", 1))
	for member: Dictionary in ui._inventory_members():
		if member.id == sender:
			sender_name = member.name
		else:
			targets.append({"member":member, "limit":Game.gear.transfer_limit(member.id, item)})
	if targets.is_empty() or sender_name.is_empty():
		queue_free()
		return
	popup = ui._skill_popup(parent, "transfer_item")
	var body: VBoxContainer = ui._service_popup_body(popup, "전달하기", true)
	var h := 550 if available == 1 else 714
	custom_minimum_size = Vector2(806, h)
	texture_filter = TEXTURE_FILTER_NEAREST
	body.add_child(self)
	paper = _panel(self, 0, 0, 806, h, ui.IVORY, ui.DARK_BROWN)
	_header()
	for i in targets.size():
		_card(i)
	if available > 1:
		_controls()
	else:
		status = _text(paper, 16, 405, 774, 53, "", 22, SUB, CENTER)
	_button("취소", 168, h - 79, 222, 57, 26, popup.hide)
	confirm = _button("전달하기", 406, h - 79, 232, 57, 26, _commit, true)
	confirm.name = "ConfirmTransfer"
	confirm.disabled = true
	if targets.size() == 1 and targets[0].limit.maximum > 0:
		_select(0)
	ui._fit_service(popup)


func _header() -> void:
	var tile := _panel(paper, 24, 20, 82, 82, Color("#f3dfb6"), LINE)
	var icon := Control.new()
	_place(tile, icon, 1, 1, 80, 80)
	icon.draw.connect(func(): BagGrid.draw_icon(icon, Rect2(Vector2.ZERO, icon.size), source.type, true))
	var title: String = Game.data.items[source.type].name
	_text(paper, 127, 18, 356, 46, title, 31 if title.length() <= 11 else 24, ui.INK)
	_text(paper, 127, 64, 391, 34, "%s의 가방    ·    보유 %d개" % [sender_name, available], 22, SUB)
	_text(paper, 485, 22, 282, 39, "전달 후 남는 수량", 21, SUB, RIGHT)
	remaining = _text(paper, 503, 60, 264, 40, "%d개" % available, 27, ui.INK, RIGHT)
	_line(paper, 25, 123, 756, 2)
	_text(paper, 27, 137, 231, 45, "받을 사람", 26, ui.DARK_BROWN)
	direction = _text(paper, 269, 139, 509, 43, "동료 한 명을 선택하세요.", 23, SUB, RIGHT)


func _card(i: int) -> void:
	var row := targets[i]
	var member: Dictionary = row.member
	var limit: Dictionary = row.limit
	var card := Button.new()
	card.name = "TransferTo_" + member.id
	card.accessibility_name = member.name
	card.disabled = limit.maximum < 1
	card.toggle_mode = true
	card.mouse_default_cursor_shape = CURSOR_ARROW if card.disabled else CURSOR_POINTING_HAND
	card.add_theme_stylebox_override("normal", ui._style(Color("#fffaf0"), LINE, 0, 2))
	card.add_theme_stylebox_override("hover", ui._style(Color("#fff2d4"), EDGE, 0, 3))
	card.add_theme_stylebox_override("disabled", ui._style(Color("#e9dfcf"), TRIM, 0, 2))
	for state in ["pressed", "hover_pressed"]:
		card.add_theme_stylebox_override(state, ui._style(Color("#ffe8b4"), EDGE, 0, 4))
	_place(paper, card, 25 + 255 * i + (3 - targets.size()) * 127, 191, 245, 212)
	Profiles.avatar(card, {"me":member.id == "player", "known":true, "npc":member.get("npc", {})}, 58, 7, 129, 100, 3)
	_text(card, 5, 101, 235, 42, member.name, 26, ui.INK, CENTER)
	_line(card, 26, 145, 193, 2)
	var caption := "보유 %d개" % limit.owned
	if card.disabled:
		caption = "가방에 빈칸 없음" if limit.reason == "가방 공간 제한" else "소지 무게 부족"
		card.modulate = Color(0.85, 0.83, 0.8)
	row.count = _text(card, 5, 152, 235, 48, caption, 22, RED if card.disabled else SUB, CENTER)
	row.card = card
	card.draw.connect(_draw_tick.bind(card))
	card.pressed.connect(_select.bind(i))


func _draw_tick(card: Button) -> void:
	if not card.button_pressed:
		return
	card.draw_rect(Rect2(202, 12, 30, 30), GREEN)
	card.draw_polyline(PackedVector2Array([Vector2(207, 27), Vector2(214, 34), Vector2(227, 20)]), Color.WHITE, 3)


func _button(caption: String, x: int, y: int, w: int, h: int, px: int, action: Callable, primary := false) -> Button:
	var b: Button = ui._button(paper, caption, Callable(), primary)
	b.position = Vector2(x, y)
	b.size = Vector2(w, h)
	b.add_theme_font_size_override("font_size", px)
	b.pressed.connect(action)
	return b


func _controls() -> void:
	_text(paper, 32, 421, 175, 53, "전달 수량", 25, ui.INK)
	slider = HSlider.new()
	slider.name = "TransferQuantity"
	slider.min_value = 1
	slider.max_value = available
	slider.step = 1
	slider.value = 1
	slider.editable = false
	_place(paper, slider, 70, 494, 652, 46)
	minus = _button("−", 333, 423, 65, 53, 31, func(): slider.value -= 1)
	_panel(paper, 405, 423, 153, 53, Color("#fffbee"), LINE)
	amount = _text(paper, 405, 423, 153, 53, "1", 29, ui.INK, CENTER)
	plus = _button("+", 566, 423, 65, 53, 29, func(): slider.value += 1)
	max_button = _button("최대", 642, 423, 135, 53, 23, func(): slider.value = slider.max_value)
	for b: Button in [minus, plus, max_button]:
		b.disabled = true
	_text(paper, 22, 494, 41, 46, "1", 23, SUB, CENTER)
	maximum = _text(paper, 726, 494, 74, 46, str(available), 22, SUB, CENTER)
	var info := _panel(paper, 26, 555, 754, 57, Color("#f2dfbb"), LINE)
	status = _text(info, 0, 0, 754, 57, "받을 사람을 선택하면 전달 가능한 수량을 확인할 수 있습니다.", 21, SUB, CENTER)
	weight = _text(info, 270, 0, 460, 57, "", 25, GREEN, RIGHT)
	slider.value_changed.connect(_update_quantity)


func _select(index: int) -> void:
	if targets[index].card.disabled:
		return
	chosen = index
	var row := targets[chosen]
	direction.text = "%s   →   %s" % [sender_name, row.member.name]
	direction.add_theme_color_override("font_color", GREEN)
	for entry in targets:
		entry.card.set_pressed_no_signal(entry.card == row.card)
	confirm.disabled = false
	if slider:
		slider.max_value = row.limit.maximum
		slider.editable = slider.max_value > 1
		maximum.text = str(row.limit.maximum)
	_update_quantity(slider.value if slider else 1.0)


func _update_quantity(value: float) -> void:
	var n := int(value)
	var row := targets[chosen]
	remaining.text = "%d개   →   %d개" % [available, available - n]
	for entry in targets:
		if entry.card.disabled:
			continue
		var selected: bool = entry.card == row.card
		entry.count.text = "보유 %d개" % entry.limit.owned
		if selected:
			entry.count.text += "   →   %d개" % [entry.limit.owned + n]
		entry.count.add_theme_color_override("font_color", GREEN if selected else SUB)
	if not slider:
		status.text = "%s에게 %s 1개를 전달할까요?" % [row.member.name, Game.data.items[source.type].name]
		return
	amount.text = str(n)
	minus.disabled = n <= 1
	plus.disabled = n >= slider.max_value
	max_button.disabled = plus.disabled
	var limit: Dictionary = row.limit
	status.position.x = 19
	status.size.x = 279
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	status.text = "%s의 소지 무게" % row.member.name if limit.reason.is_empty() else "%s   ·   최대 %d개" % [limit.reason, limit.maximum]
	status.add_theme_color_override("font_color", SUB if limit.reason.is_empty() else RED)
	weight.text = "%.1f   →   %.1f / %.1f kg" % [limit.weight / 10.0, (limit.weight + limit.unit * n) / 10.0, limit.capacity / 10.0]


func _commit() -> void:
	if chosen < 0 or confirm.disabled or not popup.visible:
		return
	confirm.disabled = true
	var count := int(slider.value) if slider else 1
	if ui.path == "city" and inventory.get_meta("section") == "inventory" and inventory.get_meta("inventory_owner") == sender \
			and int(source.get("quantity", 1)) == available:
		if not Game.gear.transfer(sender, targets[chosen].member.id, source, count):
			Toast.post("파티원과 가방의 수량, 무게를 다시 확인하세요.")
	popup.hide()
	ui._refresh_service(inventory)
