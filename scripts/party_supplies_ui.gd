extends RefCounted

const Profiles := preload("res://scripts/companion_profiles.gd")
const COIN := preload("res://resource/UI/silver_coin.png")
const AMBER := Color("#ffdf98")
const EDGE := Color("#a66a21")


static func _text(ui: Control, parent: Control, words: String, area: Rect2, px: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label: Label = ui._label(parent, words, px, color)
	label.position = area.position
	label.size = area.size
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = align
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


static func _card(ui: Control, parent: Control, size: Vector2, selected: bool) -> Button:
	var b: Button = ui._button(parent, "", Callable())
	b.custom_minimum_size = size
	b.add_theme_stylebox_override("normal", ui._style(AMBER if selected else ui.IVORY, EDGE if selected else ui.DARK_BROWN, 0, 3 if selected else 2))
	b.add_theme_stylebox_override("hover", ui._style(Color("#ffedbd"), EDGE, 0, 3))
	b.add_theme_stylebox_override("pressed", ui._style(ui.GOLD, EDGE, 0, 3))
	return b


static func inventory(ui: Control, gear: Control, id: String) -> void:
	var gap := Control.new()
	gear.add_child(gap)
	gap.custom_minimum_size.y = 4
	ui._title_band(gear, "물약 자동 사용", 46, 24)
	var counts := Game.Potions.counts(id)
	for key: String in ["hp", "mp"]:
		var hp := key == "hp"
		var title := "체력 물약" if hp else "마나 물약"
		var card := _card(ui, gear, Vector2(231, 101), false)
		card.name = "AutoPotion_" + key
		card.toggle_mode = true
		card.button_pressed = Game.Potions.enabled(id, key)
		card.add_theme_stylebox_override("pressed", ui._style(ui.IVORY, ui.DARK_BROWN, 0, 2))
		card.tooltip_text = "전투 중 %s 자동 사용 설정" % title
		card.accessibility_name = card.tooltip_text
		var check := Panel.new()
		check.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(check)
		check.position = Vector2(14, 14)
		check.size = Vector2(30, 30)
		check.add_theme_stylebox_override("panel", ui._style(ui.DARK_BROWN, ui.DARK_BROWN, 0, 2))
		check.draw.connect(func():
			if card.button_pressed:
				check.draw_polyline(PackedVector2Array([Vector2(6,14),Vector2(13,21),Vector2(24,8)]), AMBER, 4)
		)
		card.toggled.connect(func(active: bool):
			Game.Potions.configure(id, key, active)
			check.queue_redraw()
		)
		_text(ui, card, title, Rect2(55, 7, 126, 44), 24, ui.INK)
		var art := Game.texture(Game.data.items["health" if hp else "magic"].image)
		ui._texture_rect(card, art, Vector2(48, 48)).position = Vector2(174, 3)
		var rule := "%s %d%% 이하" % [key.to_upper(), Game.Potions.TRIGGER[key]]
		_text(ui, card, rule, Rect2(13, 54, 122, 34), 19, Color("#962b20") if hp else Color("#214c81"))
		var total: int = counts[key]
		_text(ui, card, "%d개" % total, Rect2(134, 54, 84, 34), 20 if total < 100000 else 16,
				ui.INK if total else Color("#b32620"), HORIZONTAL_ALIGNMENT_RIGHT)


static func _portrait(ui: Control, card: Button, member: Dictionary, height: int) -> void:
	var data := {"me":member.id == "player", "known":true, "npc":member.get("npc", {})}
	Profiles.avatar(card, data, 5, 0, 64, height, 2)
	_text(ui, card, member.name, Rect2(72, 0, 169, height), 24, ui.INK)
	card.accessibility_name = member.name
	card.tooltip_text = member.name


static func shop_header(ui: Control, parent: Control, members: Array[Dictionary], holder: String) -> void:
	var row: HBoxContainer = ui._row(parent)
	row.add_theme_constant_override("separation", 0)
	ui._title_band(row, "거래 인물", 58, 26).custom_minimum_size.x = 190
	var current := _card(ui, row, Vector2(431, 58), true)
	current.name = "TradeMember"
	for member in members:
		if member.id == holder:
			_portrait(ui, current, member, 58)
	current.draw.connect(func():
		for i in 5:
			current.draw_rect(Rect2(392 + i * 2, 24 + i * 2, 18 - i * 4, 2), ui.DARK_BROWN)
	)
	current.pressed.connect(_show_list.bind(ui, current, members, holder))


static func _show_list(ui: Control, button: Button, members: Array[Dictionary], holder: String) -> void:
	var shop := button.get_window() as PopupPanel
	if shop.has_node("TradeMembers") or shop.has_node("ItemActions"):
		return
	var menu: PopupPanel = ui._modal("", shop)
	menu.name = "TradeMembers"
	menu.popup_window = true
	menu.popup_hide.connect(menu.queue_free)
	var column: VBoxContainer = ui._column(menu)
	column.add_theme_constant_override("separation", 5)
	for member in members:
		var id: String = member.id
		var chosen := id == holder
		var card := _card(ui, column, Vector2(405, 72), chosen)
		card.name = "TradeMember_" + id
		_portrait(ui, card, member, 72)
		var amount := str(Game.loot.wallet(id))
		_text(ui, card, amount, Rect2(228, 0, 97, 72), 23 if amount.length() <= 7 else 16, ui.INK, HORIZONTAL_ALIGNMENT_RIGHT)
		ui._texture_rect(card, COIN, Vector2(28, 28)).position = Vector2(331, 22)
		if chosen:
			card.draw.connect(func():
				card.draw_polyline(PackedVector2Array([Vector2(370,35),Vector2(377,42),Vector2(390,28)]), ui.DARK_BROWN, 4)
			)
		card.pressed.connect(func():
			menu.hide()
			if id != holder and shop.visible and not shop.has_node("ItemActions"):
				shop.set_meta("inventory_owner", id)
				ui._refresh_service(shop)
		)
	menu.reset_size()
	var at := shop.position + Vector2i(button.get_global_rect().end)
	menu.popup(Rect2i(at + Vector2i(-menu.size.x, 3), menu.size))
