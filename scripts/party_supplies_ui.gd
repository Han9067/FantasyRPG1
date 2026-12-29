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
