extends "res://scripts/companion_art.gd"

signal paid

const Profiles := preload("res://scripts/companion_profiles.gd")
const COIN := preload("res://resource/UI/silver_coin.png")
const TONES := [Color("#bd7d20"), Color("#37709a"), Color("#528042"), Color("#875794")]
const CAPTIONS := {"sell":"판매", "keep":"인수", "guild":"길드 납품"}
const COUNT := 5

var trips: Array
var trip_index := 0
var page := 0
var bags := false
var drafts := {}
var trip: Dictionary
var choices: Dictionary
var quote: Dictionary
var completed := false
var menu: Control


func setup(adventure: Control) -> void:
	ui = adventure
	name = "SettlementPanel"
	texture_filter = TEXTURE_FILTER_NEAREST
	custom_minimum_size = Vector2(1284, 821)
	trips = Game.loot.pending()
	if trips.is_empty():
		get_window().hide.call_deferred()
		return
	_show_trip(0)


# The UI only edits a draft. No inventory or wallet is touched until confirmation.
func _show_trip(index: int) -> void:
	trip_index = index
	trip = trips[index]
	choices = drafts.get_or_add(index, {})
	page = 0
	_render()


func _clear() -> void:
	menu = null
	for child in get_children():
		remove_child(child)
		child.queue_free()


func _render() -> void:
	_clear()
	quote = Game.loot.quote(trip, choices)
	if not quote.has("rows"):
		Toast.post(quote.error)
		get_window().hide.call_deferred()
		return
	var top := _panel(self, 0, 0, 1284, 69, PAPER, DARK)
	_heading(top, trip.region, 15)
	_line(top, 353, 15, 2, 39)
	var count := 0
	for row: Dictionary in quote.rows:
		count += row.quantity
	_text(top, 375, 0, 331, 69, "공동 전리품   %d종 · %d개" % [quote.rows.size(), count], 23, BRASS)
	if trips.size() > 1:
		_pager(top, 779, 12, trip_index, trips.size(), _show_trip, "탐험 ")
	else:
		_text(top, 695, 0, 353, 69, "개인 소지품은 정산에서 제외됩니다.", 19, SUB, RIGHT)
	_button(top, 1066, 9, 201, 51, "처리 목록 보기" if bags else "가방별 보기", _toggle_bags, "normal", 22).name = "BagView"
	if bags:
		_bag_view()
	else:
		_items()
		_shares()
		_footer()


func _toggle_bags() -> void:
	bags = not bags
	_render()


func _show_page(index: int) -> void:
	page = index
	_render()


func _pager(parent: Control, x: int, y: int, here: int, total: int, change: Callable, prefix := "") -> void:
	_button(parent, x, y, 47, 44, "<", change.bind(here - 1), "ivory").disabled = here == 0
	_text(parent, x + 48, y, 140, 44, prefix + "%d / %d" % [here + 1, total], 21, SUB, CENTER)
	_button(parent, x + 189, y, 47, 44, ">", change.bind(here + 1), "ivory").disabled = here == total - 1


func _cash(amount: int, signed := false) -> String:
	var sign_text := "-" if amount < 0 else ("+" if signed else "")
	return sign_text + ui._guild_number(absi(amount))


func _coin(parent: Control, x: int, y: int, width := 28) -> void:
	ui._texture_rect(parent, COIN, Vector2(width, width)).position = Vector2(x, y)


func _icon(parent: Control, type: String, x: int, y: int, side: int) -> void:
	var tile := _panel(parent, x, y, side, side, Color("#f2dbac"), TRIM)
	_item(tile, 2, 2, side - 4, type)


func _avatar(parent: Control, index: int, x: int, y: int, w: int, h: int, zoom := 2) -> void:
	var npc := {} if index == 0 else Game.social.person(trip.members[index].id)
	var profile := {"me":index == 0, "npc":npc, "known":not npc.is_empty()}
	Profiles.avatar(parent, profile, x, y, w, h, zoom)


func _role(index: int) -> String:
	return "파티장" if index == 0 else "%s등급" % trip.members[index].rank


func _bag_view() -> void:
	var p := _panel(self, 0, 83, 1284, 640, PAPER, DARK)
	_heading(p, "파티원별 보관 수량")
	_line(p, 287, 31, 703 if quote.rows.size() > COUNT else 973, 2)
	if quote.rows.size() > COUNT:
		_pager(p, 1025, 10, page, ceili(float(quote.rows.size()) / COUNT), _show_page)
	_text(p, 35, 75, 253, 62, "보관 중인 물품", 22, BRASS)
	_text(p, 1123, 76, 119, 50, "합계", 22, BRASS, CENTER)
	_line(p, 23, 139, 1238, 2)
	var cols: int = trip.members.size()
	var width := floori(776.0 / cols)
	var total := 0
	for i in cols:
		var x := 317 + width * i
		var portrait_x := x + floori((width - 186) * 0.5)
		_avatar(p, i, portrait_x, 51, 64, 86)
		_text(p, portrait_x + 66, 52, 122, 52, trip.members[i].name, 22, ui.INK)
		_text(p, portrait_x + 66, 92, 122, 36, _role(i), 19, BRASS if i == 0 else SUB)
		var stored: Dictionary = trip.bags.get(trip.members[i].id, {})
		var count := 0
		for quantity: int in stored.values():
			count += quantity
		total += count
		_text(p, x, 559, width, 74, "%d개" % count, 25, DARK, CENTER)
	for j in mini(COUNT, quote.rows.size() - page * COUNT):
		var row: Dictionary = quote.rows[page * COUNT + j]
		var y := 143 + j * 82
		if j % 2 == 0:
			_band(p, 20, y, 1244, 82, LIGHT)
		_icon(p, row.type, 30, y + 8, 66)
		_text(p, 113, y, 205, 82, Game.data.items[row.type].name, 21, ui.INK)
		for i in cols:
			var n: int = trip.bags.get(trip.members[i].id, {}).get(row.type, 0)
			_text(p, 317 + width * i, y, width, 82, "%d개" % n if n else "–", 24, ui.INK if n else TRIM, CENTER)
		_text(p, 1104, y, 154, 82, "%d개" % row.quantity, 24, BRASS, CENTER)
	_line(p, 23, 555, 1238, 2)
	_text(p, 41, 560, 260, 73, "전체 보관 수량", 24, BRASS)
	_text(p, 1104, 559, 154, 74, "%d개" % total, 25, BRASS, CENTER)
	_text(self, 19, 743, 940, 67, "어느 가방에 보관해도 출발할 때 정한 점유율은 유지됩니다.", 24, DARK)
	_button(self, 1024, 741, 260, 72, "목록으로", _toggle_bags, "gold", 26)


func _band(parent: Control, x: int, y: int, w: int, h: int, tint: Color) -> void:
	var rect := ColorRect.new()
	rect.color = tint
	rect.mouse_filter = MOUSE_FILTER_IGNORE
	_place(parent, rect, x, y, w, h)


func _items() -> void:
	var p := _panel(self, 0, 83, 725, 625, PAPER, DARK)
	_heading(p, "물품 처리")
	if quote.rows.size() > COUNT:
		_line(p, 177, 31, 58, 2)
		_pager(p, 250, 10, page, ceili(float(quote.rows.size()) / COUNT), _show_page)
		_line(p, 501, 31, 44, 2)
	else:
		_line(p, 177, 31, 368, 2)
	_button(p, 558, 11, 149, 42, "일괄 설정", _show_menu.bind(-1), "ivory", 20).name = "Batch"
	_text(p, 35, 59, 230, 39, "물품명", 20, SUB)
	_text(p, 276, 59, 83, 39, "수량", 20, SUB, CENTER)
	_text(p, 360, 59, 149, 39, "평가액", 20, SUB, RIGHT)
	_text(p, 529, 59, 173, 39, "처리 방법", 20, SUB, CENTER)
	_line(p, 18, 98, 688, 2)
	for j in mini(COUNT, quote.rows.size() - page * COUNT):
		_item_row(p, j, quote.rows[page * COUNT + j])
	_line(p, 18, 542, 688, 2)
	for i in 3:
		var x := 18 + i * 231
		if i:
			_line(p, x, 559, 2, 48)
		_text(p, x + 3, 546, 223, 32, ["상점 판매", "길드 납품", "파티장 인수"][i], 18, [SUB, BLUE, GREEN][i], CENTER)
		var amount: int = [quote.sold, quote.delivered, quote.kept][i]
		_text(p, x + 3, 576, 223, 42, _cash(amount) + " 실링", 23, [ui.INK, BLUE, GREEN][i], CENTER)


func _item_row(p: Panel, j: int, row: Dictionary) -> void:
	var y := 103 + j * 87
	var action: String = row.action
	var tint := GREEN if action == "keep" else (BLUE if action == "guild" else DARK)
	if action != "sell" or j % 2 == 0:
		_band(p, 15, y, 695, 86, {"sell":LIGHT, "keep":Color("#e6f0db"), "guild":Color("#e6eef3")}[action])
	_icon(p, row.type, 24, y + 8, 70)
	var title: String = Game.data.items[row.type].name
	_text(p, 102, y + 4, 187, 42, title, 23 if title.length() <= 8 else 18, ui.INK)
	var hint: String = row.merchant
	if row.delivery > 0:
		hint = "길드 납품 가능"
	if action == "guild":
		hint = "공동 %d개 납품" % row.delivery
		if row.personal > 0:
			hint += " · 개인 %d개" % row.personal
		elif row.quantity > row.delivery:
			hint = "%d개 납품 · %d개 판매" % [row.delivery, row.quantity - row.delivery]
	_text(p, 102, y + 42, 206, 36, hint, 17, BLUE if row.delivery > 0 else SUB)
	_text(p, 277, y, 82, 86, "%d개" % row.quantity, 21, ui.INK, CENTER)
	_text(p, 359, y, 111, 86, _cash(row.value), 25 if row.value < 1000000 else 18, ui.INK, RIGHT)
	_coin(p, 478, y + 29)
	var choice := _button(p, 531, y + 15, 168, 56, "", _show_menu.bind(j), "ivory")
	choice.name = "Action_" + row.type
	choice.accessibility_name = "%s %s" % [title, CAPTIONS[action]]
	_text(choice, 7, 0, 120, 55, CAPTIONS[action], 22, tint, CENTER)
	_text(choice, 124, 0, 37, 55, "▼", 17, BRASS, CENTER)


func _show_menu(index: int) -> void:
	if completed or menu:
		return
	menu = Control.new()
	_place(self, menu, 0, 0, 1284, 821)
	var shield := _target(menu, Rect2(Vector2.ZERO, size), _hide_menu, "목록 닫기")
	shield.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	shield.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	shield.mouse_default_cursor_shape = CURSOR_ARROW
	var batch := index < 0
	var row: Dictionary = {} if batch else quote.rows[page * COUNT + index]
	var options := {"sell":"모두 판매", "keep":"모두 인수"} if batch else {"sell":"판매", "keep":"파티장 인수"}
	if not batch and row.delivery > 0:
		options.guild = "길드 납품" if row.personal == 0 else "납품 (개인 %d개 포함)" % row.personal
	var h := 6 + options.size() * 53
	var y := 137 if batch else 201 + 87 * index
	if index >= 3:
		y -= h
	else:
		y += 0 if batch else 56
	var list := _panel(menu, 461, y, 238, h, LIGHT, DARK)
	var pos := 3
	for action: String in options:
		if pos > 3:
			_line(list, 8, pos, 222, 1)
		var color := GREEN if action == "keep" else (BLUE if action == "guild" else DARK)
		_text(list, 3, pos, 232, 53, options[action], 21, color, CENTER)
		_target(list, Rect2(3, pos, 232, 53), _choose.bind(row, action), options[action]).name = "Choose_" + action
		pos += 53


func _hide_menu() -> void:
	if menu:
		menu.queue_free()
		menu = null


func _choose(row: Dictionary, action: String) -> void:
	if completed:
		return
	if row.is_empty():
		for item: Dictionary in quote.rows:
			choices[item.type] = action
	else:
		choices[row.type] = action
	_render()


func _shares() -> void:
	var p := _panel(self, 739, 83, 545, 625, PAPER, DARK)
	_heading(p, "정산 기준액", 13)
	_text(p, 229, 4, 242, 56, _cash(quote.total), 34, DARK, RIGHT)
	_coin(p, 481, 14, 38)
	_text(p, 28, 89, 183, 40, "파티원", 19, SUB)
	_text(p, 219, 89, 87, 40, "점유율", 19, SUB, CENTER)
	_text(p, 305, 89, 100, 40, "배정액", 19, SUB, RIGHT)
	_text(p, 409, 89, 114, 40, "분배 실링", 19, SUB, RIGHT)
	_line(p, 20, 130, 505, 2)
	var x := 21
	for i: int in trip.members.size():
		var member: Dictionary = trip.members[i]
		var end := 524 if i == trip.members.size() - 1 else x + roundi(503 * member.rate / 100.0)
		_band(p, x, 64, end - x, 17, TONES[i])
		_band(p, x, 64, end - x, 3, TONES[i].lightened(0.24))
		x = end + 2
		var y := 135 + i * 91
		if i == 0:
			_band(p, 15, y, 515, 90, Color("#ffebb4"))
		else:
			_line(p, 20, y - 1, 505, 1)
		_band(p, 19, y + 14, 6, 62, TONES[i])
		_avatar(p, i, 32, y + 1, 75, 88)
		_text(p, 109, y + 5, 121, 42, member.name, 21, ui.INK)
		_text(p, 109, y + 44, 109, 34, _role(i), 18, BRASS if i == 0 else SUB)
		_text(p, 219, y, 87, 90, "%d%%" % member.rate, 22, TONES[i].darkened(0.22), CENTER)
		var portion: int = quote.shares[i]
		_text(p, 299, y, 106, 90, _cash(portion), 22 if portion < 1000000 else 17, ui.INK, RIGHT)
		var credit: int = portion - (quote.kept if i == 0 else 0)
		_text(p, 409, y, 114, 90, _cash(credit), 23 if absi(credit) < 1000000 else 17, GREEN if credit >= 0 else RUST, RIGHT)
	_line(p, 20, 500, 505, 2)
	_text(p, 24, 506, 264, 54, "동료 %d명에게 지급" % (trip.members.size() - 1), 22, SUB)
	_text(p, 295, 506, 227, 54, _cash(quote.owed) + " 실링", 25, DARK, RIGHT)
	var problem: bool = not quote.error.is_empty()
	var message := "획득한 물품을 모두 판매합니다."
	if quote.delivered > 0:
		message = "공동 전리품의 납품 가치는 함께 나눕니다."
	if quote.kept > 0:
		message = "파티장 몫에 인수품 가치 %s실링이 포함됩니다." % _cash(quote.kept)
	var note := _panel(p, 18, 565, 508, 44, Color("#ffe4cd") if problem else PALE, TRIM)
	_text(note, 4, -1, 500, 44, quote.error if problem else message, 19, RUST if problem else SUB, CENTER)


func _footer() -> void:
	var p := _panel(self, 0, 720, 1284, 101, PAPER, DARK)
	_text(p, 21, 6, 154, 53, "파티장 소지금", 23, DARK)
	_text(p, 174, 4, 152, 54, _cash(quote.balances[0]), 23, SUB, RIGHT)
	_text(p, 328, 5, 48, 53, ">", 22, BRASS, CENTER)
	var balance: int = quote.balances[0] + quote.gain
	if balance < 0:
		_text(p, 379, 4, 417, 56, _cash(-balance) + " 실링 부족", 27, RUST)
	else:
		_text(p, 377, 4, 161, 54, _cash(balance), 26, GREEN, RIGHT)
		_coin(p, 549, 16, 31)
		_text(p, 592, 4, 208, 55, "(%s 실링)" % _cash(quote.gain, true), 21, GREEN if quote.gain >= 0 else RUST)
	var sub := "정산을 확정하면 각자의 가방에서 판매할 물품이 사라집니다."
	if quote.kept > 0:
		sub = "인수한 물품은 파티장의 개인 가방으로 이동합니다."
	if quote.bonus > 0:
		sub = "납품 추가 보상 %s실링은 파티장이 별도로 받습니다." % _cash(quote.bonus)
	var personal := 0
	for row: Dictionary in quote.rows:
		if row.action == "guild":
			personal += row.personal
	if personal:
		sub = "개인 물품 %d개 사용 · 파티장이 물품값과 추가 보상 %s실링을 받습니다." % [personal, _cash(quote.bonus)]
	if not quote.error.is_empty():
		sub = "물품 처리 방법을 바꾸거나 정산을 보류하세요."
	_text(p, 21, 53, 784, 39, sub, 20, SUB)
	_button(p, 809, 18, 188, 64, "정산 보류", get_window().hide, "ivory", 24)
	var confirm := _button(p, 1010, 18, 254, 64, "정산 확정", _confirm, "gold", 26)
	confirm.name = "Confirm"
	confirm.disabled = not quote.error.is_empty()


func _confirm() -> void:
	if completed or not is_visible_in_tree():
		return
	var result: Dictionary = Game.loot.settle(trip, choices)
	if not result.error.is_empty():
		if result.has("rows"):
			Toast.post(result.error)
		_render()
		return
	completed = true
	quote = result
	_clear()
	_receipt()
	paid.emit()


func _receipt() -> void:
	var p := _panel(self, 0, 0, 1284, 821, PAPER, DARK)
	_heading(p, trip.region, 19)
	_line(p, 352, 39, 725, 2)
	_tag(p, 1096, 19, 164, "지급 완료", true)
	var hero := _panel(p, 24, 82, 1236, 140, Color("#ffedbc"), TRIM)
	_avatar(hero, 0, 16, -11, 133, 128, 4)
	_text(hero, 166, 13, 399, 47, "%s의 정산 결과" % trip.members[0].name, 25, BRASS)
	_text(hero, 165, 56, 402, 66, "%s 실링" % _cash(quote.gain, true), 39, GREEN if quote.gain >= 0 else RUST)
	_line(hero, 582, 23, 2, 94)
	var kept: Array = quote.rows.filter(func(row: Dictionary): return row.action == "keep")
	if kept.is_empty():
		var summary := "판매와 길드 납품을 마쳤습니다." if quote.delivered else "공동 전리품을 모두 판매했습니다."
		_text(hero, 602, 14, 611, 106, summary, 24, DARK, CENTER)
	else:
		var first: Dictionary = kept[0]
		_icon(hero, first.type, 626, 22, 96)
		_text(hero, 754, 20, 457, 46, "개인 가방으로 이동", 22, SUB)
		var items := "%s ×%d" % [Game.data.items[first.type].name, first.quantity]
		if kept.size() > 1:
			items += " 외 %d종" % (kept.size() - 1)
		_text(hero, 750, 65, 460, 56, items, 29 if items.length() < 16 else 21, DARK)
	_text(p, 53, 234, 210, 52, "받는 사람", 21, SUB)
	_text(p, 343, 234, 128, 52, "점유율", 21, SUB, CENTER)
	_text(p, 466, 234, 189, 52, "기존 소지금", 21, SUB, RIGHT)
	_text(p, 663, 234, 251, 52, "지급 실링", 21, SUB, RIGHT)
	_text(p, 960, 234, 245, 52, "정산 후 소지금", 21, SUB, RIGHT)
	_line(p, 24, 287, 1236, 2)
	for i: int in trip.members.size():
		var y := 293 + i * 95
		if i % 2 == 0:
			_band(p, 24, y, 1236, 94, LIGHT)
		_band(p, 28, y + 16, 7, 62, TONES[i])
		_avatar(p, i, 50, y + 1, 84, 90)
		_text(p, 150, y, 190, 94, trip.members[i].name, 25, DARK)
		_text(p, 347, y, 120, 94, "%d%%" % trip.members[i].rate, 24, TONES[i].darkened(0.22), CENTER)
		var amount: int = quote.gain if i == 0 else quote.shares[i]
		_text(p, 475, y, 180, 94, _cash(quote.balances[i]), 26, ui.INK, RIGHT)
		_text(p, 690, y, 224, 94, _cash(amount, true), 27, GREEN if amount >= 0 else RUST, RIGHT)
		_text(p, 971, y, 194, 94, _cash(quote.balances[i] + amount), 28, DARK, RIGHT)
		_coin(p, 1176, y + 31, 32)
	_line(p, 24, 676, 1236, 2)
	var desc := "정산 기준액 %s실링    ·    동료 지급액 %s실링" % [_cash(quote.total), _cash(quote.owed)]
	if quote.bonus:
		desc += "    ·    납품 개인 정산액 %s실링 포함" % _cash(quote.bonus)
	_text(p, 14, 681, 1256, 51, desc, 21, SUB, CENTER)
	_button(p, 489, 739, 306, 63, "확인", get_window().hide, "gold", 27).name = "Done"
