extends "res://scripts/square_dialog.gd"

const Gifts := preload("res://scripts/npc_gifts.gd")
const Bag := preload("res://scripts/bag_grid.gd")
const PAGE := 8
# Each hint points at a named favourite. Generated travellers take turns mentioning theirs.
const HINTS := {
	"luke": ["오늘은 좀 오래 걸었네요.", "이럴 땐 따뜻한 꿀물이 생각나더라고요."],
	"theoreon": ["모닥불을 피우면 다들 제 곁으로 모여요.", "제가 소고기 하나는 잘 굽거든요."],
	"ellian": ["저기, 사과밭을 지나오셨나요?", "가을에 딴 사과는 향부터 다르더라고요."],
	"silverstella": ["숲에선 활시위를 놓을 때도 있어요.", "블루베리가 익었을 때죠."],
	"lia": ["체리 두 알이 나란히 달려 있으면", "꼭 한 알씩 나눠 먹고 싶어져요."],
	"gallon": ["사냥을 마치면 뭘 먹느냐고?", "훈제 돼지고기 한 점이면 충분해."],
	"serafina": ["요즘 요리하는 재미에 푹 빠졌어요!", "사프란 한 꼬집이면 밥이 금빛이 돼요."],
	"russ": ["먼 길을 앞두고 있을수록", "구운 닭고기로 든든히 먹어 둡니다."],
	"dohyun": ["아침은 간단히 먹는 편이에요.", "따뜻한 밥에 계란 후라이 하나면 돼요."],
	"elena": ["먼지 나는 길을 걷고 나면", "시원한 배 한 조각이 참 반가워요."],
	"hobun": ["모닥불을 벌써 껐다고요?", "감자 몇 알 묻어 두려 했는데!"],
	"madeline": ["치즈는 조금씩 잘라서 챙겨요.", "길에서 포도와 곁들이면 참 좋답니다."],
	"renwood": ["고향엔 가을마다 축제가 열려요.", "광장에서 사과주를 나눠 마시곤 했죠."],
}

var recipient: Dictionary
var preferences: Array
var counts: Dictionary
var paper: Panel
var shelf: Control
var page_number: Label
var page := 0
var prev: Button
var next: Button
var title: Label
var remaining: Label
var reaction: Label
var progress: Label
var confirm: Button
var selected := ""


func open(npc: Dictionary) -> void:
	var reason := Gifts.blocked(npc)
	if not reason.is_empty():
		Toast.post(reason)
		return
	recipient = npc
	preferences = Gifts.taste(npc)
	counts = Gifts.choices()
	paper = _paper("npc_gift", "선물하기", 625)
	var popup := paper.get_window() as PopupPanel
	# The window owns the dialog while its buttons are connected.
	popup.set_meta("gift_dialog", self)
	var favourite: String = preferences[int(Game.player.elapsedDays) % 2]
	if HINTS.has(npc.id):
		_header(paper, npc, HINTS[npc.id][0], HINTS[npc.id][1])
	else:
		var hint := _with_particle(Game.data.items[favourite].name, "이", "가")
		_header(paper, npc, "다음 모험을 준비하고 있어요.", "오늘따라 %s 생각나네요." % hint)
	var score := Game.social.score(npc.id)
	var bar: Panel = square._panel(paper, 20, 194, 702, 56, ui.DARK_BROWN, ui.DARK_BROWN)
	square._text(bar, 12, 0, 150, 55, "내 가방", 24, ui.IVORY)
	square._text(bar, 349, 0, 337, 55, "오늘 줄 수 있는 선물   1 / 1", 21, Color("#ffdf98"), RIGHT)
	if counts.size() > PAGE:
		prev = ui._button(bar, "<", Callable())
		next = ui._button(bar, ">", Callable())
		page_number = square._text(bar, 203, 0, 87, 55, "", 22, ui.IVORY, CENTER)
		prev.pressed.connect(func(): _show_page(page - 1))
		next.pressed.connect(func(): _show_page(page + 1))
		for b: Button in [prev, next]:
			b.position = Vector2(150 if b == prev else 293, 4)
			b.size = Vector2(48, 48)
			b.add_theme_font_size_override("font_size", 23)
	shelf = Control.new()
	square._place(paper, shelf, 20, 263, 702, 80)
	title = square._text(paper, 22, 350, 439, 50, "", 27, ui.INK)
	remaining = square._text(paper, 465, 350, 253, 50, "", 22, square.SUB, RIGHT)
	var label: Panel = square._panel(paper, 20, 408, 702, 54, ui.DARK_BROWN, ui.DARK_BROWN)
	square._text(label, 0, 0, 702, 54, "선물한 물품은 돌려받을 수 없습니다.", 22, ui.IVORY, CENTER)
	square.relations.heart(paper, 72, 488)
	square.relations.badge(paper, 117, 480, 141, 40, Game.social.label(score), 21)
	reaction = square._text(paper, 270, 476, 179, 50, "", 23, GREEN, CENTER)
	progress = square._text(paper, 456, 476, 238, 50, "", 22, square.SUB, CENTER)
	_button(paper, 164, 540, "취소", popup.hide, false)
	confirm = ui._button(paper, "선물하기", Callable(), true)
	confirm.position = Vector2(376, 540)
	confirm.size = Vector2(202, 57)
	confirm.add_theme_font_size_override("font_size", 26)
	confirm.pressed.connect(_give)
	_show_page(0)
	ui._fit_service(popup)


func _show_page(index: int) -> void:
	for child in shelf.get_children():
		shelf.remove_child(child)
		child.queue_free()
	if page_number:
		var pages := ceili(float(counts.size()) / PAGE)
		page_number.text = "%d / %d" % [index + 1, pages]
		page = index
		prev.disabled = index == 0
		next.disabled = index + 1 == pages
	for key: String in counts.keys().slice(index * PAGE, index * PAGE + PAGE):
		var tile := Button.new()
		tile.name = "Gift_" + key
		tile.tooltip_text = Game.data.items[key].name
		tile.accessibility_name = tile.tooltip_text
		tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tile.toggle_mode = true
		tile.add_theme_stylebox_override("normal", ui._style(Color("#fffaf0"), ui.DARK_BROWN, 0, 2))
		for state in ["hover", "pressed", "hover_pressed"]:
			tile.add_theme_stylebox_override(state, ui._style(Color("#ffdf98"), square.BRASS, 0, 4))
		square._place(shelf, tile, shelf.get_child_count() * 89, 0, 79, 79)
		var icon := Control.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		square._place(tile, icon, 0, 0, 79, 79)
		icon.draw.connect(_draw_icon.bind(icon, key))
		var qty: Label = square._text(tile, 2, 41, 71, 34, str(counts[key]), 22, Color.WHITE, RIGHT)
		qty.add_theme_color_override("font_outline_color", ui.DARK_BROWN)
		qty.add_theme_constant_override("outline_size", 6)
		if Gifts.rating(key, preferences) == 3:
			square.relations.heart(tile, 0, -6)
		tile.pressed.connect(_select.bind(key))
	if counts.is_empty():
		square._text(shelf, 0, 0, 702, 79, "선물할 수 있는 물품이 없습니다.", 24, square.SUB, CENTER)
	_select("")


static func _draw_icon(icon: Control, key: String) -> void:
	Bag.draw_icon(icon, Rect2(Vector2.ZERO, icon.size), key, true)


func _select(key: String) -> void:
	selected = key
	confirm.disabled = key.is_empty()
	for tile in shelf.get_children():
		if tile is Button:
			tile.set_pressed_no_signal(tile.name == "Gift_" + key)
	if key.is_empty():
		title.text = "음식이나 식재료를 준비해 보세요." if counts.is_empty() else "선물할 물품을 선택하세요."
		remaining.text = ""
		reaction.text = ""
		progress.text = "호감도 %d / 100" % Game.social.score(recipient.id)
		return
	title.text = "%s   1개" % Game.data.items[key].name
	remaining.text = "선물 후 %d개 남음" % (counts[key] - 1)
	var value := Gifts.rating(key, preferences)
	var score := Game.social.score(recipient.id)
	reaction.text = Gifts.TASTES[value]
	reaction.add_theme_color_override("font_color", GREEN if value > 0 else Color("#9c211a"))
	progress.text = "호감도 %d → %d" % [score, mini(score + value, Gifts.LIMIT)] if value else "호감도 변화 없음"


func _give() -> void:
	var popup := paper.get_window() as PopupPanel
	if not popup.visible or selected.is_empty() or confirm.disabled:
		return
	confirm.disabled = true
	var result := Gifts.give(recipient.id, selected)
	popup.hide()
	if not result.ok:
		Toast.post(result.reason)
		return
	var receipt := _paper("npc_gift_result", "%s의 반응" % recipient.name, 392)
	var item: String = Game.data.items[selected].name
	var lines := ["마음은 고맙지만 제 취향은 아니에요.", "고마워요. 잘 받을게요.",
		"제가 즐겨 찾는 종류예요. 고마워요!", "제가 정말 좋아하는 거예요. 고마워요!"]
	if recipient.id == "luke" and selected == "honey":
		_header(receipt, recipient, "우와, 꿀이네요! 정말 고마워요.", "오늘 밤엔 꿀물을 타서 마셔야겠어요.")
	else:
		_header(receipt, recipient, "%s 선물로 주시는군요." % _with_particle(item, "을", "를"), lines[result.rating])
	var row: Panel = square._panel(receipt, 20, 194, 702, 83, Color("#f4e5bf"), square.TRIM)
	var icon := Control.new()
	square._place(row, icon, 4, 6, 70, 70)
	icon.draw.connect(_draw_icon.bind(icon, selected))
	square._text(row, 77, 0, 170, 83, "%s  1개" % item, 21, ui.INK)
	square._line(row, 250, 14, 2, 55)
	square.relations.heart(row, 269, 29)
	square._text(row, 308, 0, 222, 83, "호감도  %d → %d  (+%d)" % [result.before, result.score, result.gain], 22, GREEN)
	square.relations.badge(row, 548, 21, 137, 41, Game.social.label(result.score), 21)
	var result_popup := receipt.get_window() as PopupPanel
	_button(receipt, 274, 305, "확인", result_popup.hide)
	ui._fit_service(result_popup)
