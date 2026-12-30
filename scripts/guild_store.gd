extends "res://scripts/companion_art.gd"

# An offer belongs to one raid, even when the adjoining slot sells the same gear.
const CLOCK := preload("res://resource/UI/Quests/time.png")
const COIN := preload("res://resource/UI/silver_coin.png")
const PAGE_SIZE := 2 * Game.BAG_SIDE
const UNAVAILABLE := "판매가 종료된 물품입니다."

var popup: PopupPanel
var holder: String
var stock: Array


static func purchase(id: String, buyer: String) -> String:
	if Guild.rank_index() < 0 or (buyer != "player" and not Game.social.joined(buyer)):
		return "거래할 모험가를 확인하세요."
	var offer := {}
	for entry: Dictionary in Game.raid.stock():
		if entry.id == id:
			offer = entry
			break
	if offer.is_empty():
		return UNAVAILABLE
	var player := buyer == "player"
	var person := Game.player if player else Game.social.person(buyer)
	if person.is_empty():
		return "거래할 모험가를 확인하세요."
	if Game.loot.wallet(buyer) < offer.price:
		return "%s의 소지금이 부족합니다." % person.name
	var bag := Game.loot.inventory(buyer)
	var stats := Game.stats() if player else Game.npc_stats(person)
	if bag.weight + Game._unit_tenths(offer.type) > roundi(stats.capacityKg * 10):
		return "%s의 소지 가능한 무게를 초과했습니다." % person.name
	# Stage a fresh, full-durability item before consuming the listing. Include
	# reserved expedition cells and never move or sell the party's common loot.
	var items: Array = person.items if player else Game.gear.items(buyer)
	var item := Game._new_item(offer.type)
	if bag.slots >= Game.BAG_SIDE * Game.BAG_SIDE or not Game.gear._pack(items.duplicate(), item, player):
		return "%s의 가방에 빈 공간이 부족합니다." % person.name
	if not Game.raid.remove_listing(id):
		return UNAVAILABLE
	items.append(item)
	var purse: Dictionary = person if player else Game.player.npcBags[buyer]
	purse.gold -= offer.price
	var title := "%s · %s 구매" % [person.name, Game.data.items[offer.type].name]
	Game.record("%s, %d 실링" % [title, offer.price])
	Game.add_activity("guild", title, "%s 길드" % Game.city(offer.city).name, -offer.price)
	return ""


func setup(adventure: Control, window: PopupPanel) -> void:
	ui = adventure
	popup = window
	var members: Array[Dictionary] = ui._inventory_members()
	holder = popup.get_meta("inventory_owner", "player")
	if not members.any(func(m): return m.id == holder):
		holder = "player"
	popup.set_meta("inventory_owner", holder)
	var row: HBoxContainer = ui._row(ui._service_popup_body(popup, "길드 거래"))
	var goods: VBoxContainer = ui._panel(row, 24)
	var title: PanelContainer = ui._title_band(goods, "판매 물품", 58, 27)
	custom_minimum_size = Vector2(621, 692)
	goods.add_child(self)
	var bag: VBoxContainer = ui._panel(row, 24)
	ui.Supplies.shop_header(ui, bag, members, holder)
	# Only the guild sells here. Keep the inventory's tooltips and layout but
	# leave item actions disconnected, so a right-side click cannot resell gear.
	var grid := BagGrid.new()
	grid.holder = holder
	grid.item_moved.connect(func(_item): grid.queue_redraw())
	bag.add_child(grid)
	ui._inventory_footer(bag, 57, holder)
	stock = Game.raid.stock()
	if stock.is_empty():
		popup.hide.call_deferred()
		return
	var selected := maxi(0, stock.find_custom(func(entry): return entry.id == popup.get_meta("listing", "")))
	popup.set_meta("listing", stock[selected].id)
	_catalog(title, selected)
	_detail(stock[selected])


func _select(id: String) -> void:
	if is_inside_tree() and popup.visible and popup.get_meta("listing") != id:
		popup.set_meta("listing", id)
		ui._refresh_service(popup)


func _buy(id: String) -> void:
	if not is_inside_tree() or not popup.visible or popup.get_meta("listing") != id or popup.get_meta("inventory_owner") != holder:
		return
	var reason := purchase(id, holder)
	if not reason.is_empty():
		Toast.post(reason)
	if Game.raid.stock().is_empty():
		popup.hide()
	elif reason.is_empty() or reason == UNAVAILABLE:
		ui._refresh_service(popup)


func _catalog(title: PanelContainer, selected: int) -> void:
	var start := selected - selected % PAGE_SIZE
	if stock.size() > PAGE_SIZE:
		var heading := title.get_child(0) as Label
		heading.text = "판매 물품   %d / %d" % [1 + floori(float(start) / PAGE_SIZE), ceili(float(stock.size()) / PAGE_SIZE)]
		for step in [-1, 1]:
			var target: int = start + step * PAGE_SIZE
			if target < 0:
				target = stock.size() - 1 - (stock.size() - 1) % PAGE_SIZE
			elif target >= stock.size():
				target = 0
			var arrow: Button = ui._button(title, "<" if step == -1 else ">", _select.bind(stock[target].id))
			arrow.custom_minimum_size = Vector2(52, 46)
			arrow.size_flags_horizontal = SIZE_SHRINK_BEGIN if step == -1 else SIZE_SHRINK_END
	for i in PAGE_SIZE:
		var x := (i % Game.BAG_SIDE) * BagGrid.STRIDE
		var y := 0 if i < Game.BAG_SIDE else BagGrid.STRIDE
		var index := start + i
		var cell := Panel.new()
		cell.add_theme_stylebox_override("panel", ui._skin("inset", 5, 0, ui.GOLD if index == selected else PAPER))
		_place(self, cell, x, y, BagGrid.CELL_SIZE, BagGrid.CELL_SIZE)
		if index < stock.size():
			var offer: Dictionary = stock[index]
			cell.texture_filter = TEXTURE_FILTER_NEAREST
			cell.draw.connect(_draw_gear.bind(cell, offer.type))
			var button := _target(cell, Rect2(Vector2.ZERO, cell.size), _select.bind(offer.id), Game.data.items[offer.type].name)
			button.name = "Offer%d" % i
			if index == selected:
				button.flat = false
				button.add_theme_stylebox_override("normal", ui._style(Color.TRANSPARENT, Color("#a66212"), 0, 3))


func _draw_gear(canvas: Control, type: String) -> void:
	BagGrid.draw_icon(canvas, Rect2(Vector2.ZERO, canvas.size), type, true)


func _detail(offer: Dictionary) -> void:
	# Use the inventory parser for both weapon and armor effects, requirements
	# and durability. The guild's original quote stays fixed for all 60 days.
	var info := BagGrid.ItemTooltip.new()
	add_child(info)
	info.describe({"type":offer.type}, "guild", true)
	info.hide()
	var card := Panel.new()
	card.add_theme_stylebox_override("panel", ui._skin("inset", 5, 0, PAPER))
	_place(self, card, 0, 167, 621, 454)
	var art := _panel(card, 24, 22, 106, 106, Color("#f9eacf"), TRIM)
	art.texture_filter = TEXTURE_FILTER_NEAREST
	var icon := Control.new()
	_place(art, icon, 15, 15, 76, 76)
	icon.pivot_offset = Vector2(38, 38)
	icon.scale = Vector2(1.35, 1.35)
	icon.draw.connect(_draw_gear.bind(icon, offer.type))
	_text(card, 154, 27, 448, 46, info.title, 32, DARK)
	var grade := _panel(card, 155, 84, 35, 32, Color("#ffbd61"), Color("#955623"))
	_text(grade, 0, -1, 35, 32, info.grade, 22, DARK, CENTER)
	_text(card, 206, 78, 122, 44, info.kind, 23, SUB)
	_line(card, 316, 90, 2, 21)
	_text(card, 337, 78, 117, 44, info.unit_weight, 23, SUB)
	_line(card, 445, 90, 2, 21)
	_text(card, 465, 78, 135, 44, "재고 1개", 23, SUB)
	_line(card, 25, 147, 571, 2)
	var columns := [[], []]
	for line: Array in info.rows:
		columns[int(line[0].begins_with("필요"))].append(line)
	for j in 2:
		var count: int = columns[j].size()
		for k in count:
			var pair: Array = columns[j][k]
			var x := 31 + j * 308
			var y := 135 + int(150 * (k + 0.5) / count)
			_text(card, x, y, 157, 48, pair[0], 24, SUB)
			_text(card, x + 149, y, 101, 48, pair[1], 26, DARK, RIGHT)
	_line(card, 309, 176, 2, 114)
	_line(card, 25, 316, 571, 2)
	_text(card, 31, 322, 103, 54, "내구도", 24, SUB)
	_meter(card)
	_text(card, 412, 323, 177, 54, "%d / %d" % [info.durability, info.maximum], 25, DARK, RIGHT)
	var days: int = offer.expires - Game.player.elapsedDays
	var color := Color("#ae330f") if days <= 5 else (Color("#a8570f") if days <= 15 else DARK)
	var foot := _panel(card, 22, 384, 577, 49, Color("#fbe0c7") if days <= 5 else Color("#f5dfba"), Color("#d79b68") if days <= 5 else Color("#cba577"))
	ui._texture_rect(foot, CLOCK, Vector2(28, 32)).position = Vector2(13, 9)
	_text(foot, 58, 0, 265, 49, "남은 판매 기간", 23, DARK)
	_text(foot, 366, 0, 191, 49, "%d일" % days, 26, color, RIGHT)
	_text(self, 4, 634, 103, 58, "구매가", 28, DARK)
	_text(self, 102, 634, 132, 58, info._number(offer.price), 31, DARK, RIGHT)
	ui._texture_rect(self, COIN, Vector2(42, 42)).position = Vector2(245, 643)
	_button(self, 434, 635, 187, 57, "구매하기", _buy.bind(offer.id), "gold", 26).name = "GuildBuy"


func _meter(card: Panel) -> void:
	var bar := Control.new()
	_place(card, bar, 147, 344, 252, 13)
	bar.draw.connect(func():
		bar.draw_rect(Rect2(0, 0, 252, 13), Color("#986d45"))
		bar.draw_rect(Rect2(2, 2, 248, 9), Color("#deb16c"))
		bar.draw_rect(Rect2(2, 3, 248, 2), Color("#f4dc9e"))
	)
