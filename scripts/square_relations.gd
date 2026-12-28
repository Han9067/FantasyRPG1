extends Control

const AdventurerPreview := preload("res://scripts/adventurer_preview.gd")
const PAGE_SIZE := 3
const CENTER := HORIZONTAL_ALIGNMENT_CENTER
# Text, paper and border for each relationship stage.
const STAGES := {
	"낯선 사이": ["#5a5041", "#ebe2cf", "#b6a182"],
	"지인": ["#755034", "#f4e0bc", "#c99f67"],
	"친근함": ["#633b75", "#eee1ef", "#ad8db5"],
	"친구": ["#294d70", "#dce8ef", "#8099a4"],
	"신뢰": ["#22583c", "#dce9c6", "#749259"],
	"깊은 신뢰": ["#704011", "#ffe6a3", "#af7c30"],
}
const HEART := [
	"..####...####..", ".#oooo#.#oooo#.", "#oowwoO#ooOooo#", "#owwOOOOOOOOOo#",
	"#owOOOOOOOOOOO#", "#oOOOOOOOOOOOg#", ".#OOOOOOOOOOg#.", "..#OOOOOOOOg#..",
	"...#OOOOOOg#...", "....#OOOgg#....", ".....#Ogg#.....", "......#g#......",
	".......#.......",
]
const HEART_COLORS := {"#": Color("#612d21"), "O": Color("#d15548"), "o": Color("#f18167"),
	"g": Color("#a53935"), "w": Color("#ffe4b5")}

var square: Control
var page := 0
var contacts: Array = []
var cards: Array[Panel] = []
var prev: Button
var next: Button
var score_text: Label
var page_text: Label
var count: Label
var _npc_id := ""
var _score := 0
var _stage: Panel
var _empty: Label
var _rule: ColorRect


func setup(parent_square: Control) -> void:
	square = parent_square
	var ui: Control = square.ui
	heart(self, 28, 24)
	square._text(self, 70, 14, 163, 46, "나와의 호감도", 23, ui.DARK_BROWN)
	score_text = square._text(self, 525, 15, 126, 44, "", 25, Color("#973f2a"), CENTER)
	_stage = badge(self, 664, 16, 102, 42, "낯선 사이", 23)
	square._text(self, 43, 79, 116, 40, "인물 관계", 24, ui.DARK_BROWN)
	count = square._text(self, 165, 79, 70, 40, "", 24, square.BRASS)
	_rule = ColorRect.new()
	_rule.color = square.LINE
	_rule.mouse_filter = MOUSE_FILTER_IGNORE
	square._place(self, _rule, 232, 98, 339, 2)
	prev = _arrow(590, -1)
	next = _arrow(719, 1)
	page_text = square._text(self, 639, 78, 79, 42, "", 22, ui.INK, CENTER)
	_empty = square._text(self, 22, 131, 746, 130, "표시할 인물 관계가 없습니다.", 23, square.SUB, CENTER)
	for i in PAGE_SIZE:
		var card: Panel = square._panel(self, 22 + i * 252, 131, 241, 130, Color("#fff8e8"), square.TRIM)
		card.mouse_filter = MOUSE_FILTER_IGNORE
		var portrait := AdventurerPreview.new()
		portrait.name = "Portrait"
		portrait.fixed_zoom = 3
		square._place(card, portrait, 5, 4, 108, 122)
		portrait.visibility_changed.connect(func(): portrait.set_process(portrait.is_visible_in_tree()))
		portrait.set_process(false)
		square._text(card, 108, 6, 126, 35, "", 26, ui.INK, CENTER).name = "Name"
		square._text(card, 108, 41, 126, 32, "", 20, square.SUB, CENTER).name = "City"
		badge(card, 121, 81, 102, 36, "낯선 사이", 20).name = "Stage"
		cards.append(card)


func show_person(id: String) -> void:
	if id != _npc_id:
		page = 0
		_npc_id = id
	_score = Game.social.score(id)
	score_text.text = "%d / 100" % _score
	_set_badge(_stage, Game.social.label(_score), 23)
	contacts = Game.social.contacts(id)
	count.text = "%d명" % contacts.size()
	_empty.visible = contacts.is_empty()
	_rule.size.x = 339 if contacts.size() > PAGE_SIZE else 534
	_change_page(0)
	queue_redraw()


func _change_page(direction: int) -> void:
	var pages := maxi(1, ceili(float(contacts.size()) / PAGE_SIZE))
	page = clampi(page + direction, 0, pages - 1)
	prev.disabled = page == 0
	next.disabled = page == pages - 1
	for node: Control in [prev, next, page_text]:
		node.visible = pages > 1
	page_text.text = "%d / %d" % [page + 1, pages]
	for i in PAGE_SIZE:
		var card := cards[i]
		var index := page * PAGE_SIZE + i
		card.visible = index < contacts.size()
		if card.visible:
			var entry: Dictionary = contacts[index]
			var npc: Dictionary = entry.npc
			card.get_node("Portrait").use_npc(npc)
			_fit_text(card.get_node("Name"), npc.name, 23 if npc.name.length() > 4 else 26)
			_fit_text(card.get_node("City"), Game.city(npc.city).name, 20)
			_set_badge(card.get_node("Stage"), entry.label, 20)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and contacts.size() > PAGE_SIZE:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			accept_event()
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				if not prev.disabled:
					_change_page(-1)
			elif not next.disabled:
				_change_page(1)


func _arrow(x: int, direction: int) -> Button:
	var button: Button = square.ui._button(self, "", _change_page.bind(direction))
	button.focus_mode = FOCUS_NONE
	button.position = Vector2(x, 78)
	button.size = Vector2(48, 42)
	button.tooltip_text = "이전 페이지" if direction < 0 else "다음 페이지"
	button.draw.connect(func():
		var color := Color("#594638") if button.disabled else Color("#fff3d8")
		for j in 6:
			var xx := 22 + (j - 2) * direction * 2
			button.draw_rect(Rect2(xx, 10 + 2 * j, 5, 4), color)
			button.draw_rect(Rect2(xx, 28 - 2 * j, 5, 4), color)
	)
	return button


func _fit_text(label: Label, value: String, points: int) -> void:
	var font := label.get_theme_font("font")
	while points > 16 and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > label.size.x:
		points -= 1
	label.add_theme_font_size_override("font_size", points)
	label.text = value


func badge(parent: Control, x: int, y: int, w: int, h: int, stage: String, sz: int) -> Panel:
	var box := Panel.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	square._place(parent, box, x, y, w, h)
	square._text(box, 1, -1, w - 2, h, "", sz, square.SUB, CENTER).name = "Text"
	_set_badge(box, stage, sz)
	return box


func _set_badge(box: Panel, stage: String, sz: int) -> void:
	var colors: Array = STAGES.get(stage, STAGES["낯선 사이"])
	box.add_theme_stylebox_override("panel", square.ui._style(Color(colors[1]), Color(colors[2]), 0, 2))
	var label := box.get_node("Text") as Label
	label.add_theme_color_override("font_color", Color(colors[0]))
	_fit_text(label, stage, sz)


func heart(parent: Control, x: int, y: int) -> void:
	var icon := Control.new()
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	square._place(parent, icon, x, y, 30, 26)
	icon.draw.connect(func():
		for row in HEART.size():
			for col in HEART[row].length():
				var pixel: String = HEART[row][col]
				if pixel != ".":
					icon.draw_rect(Rect2(col * 2, row * 2, 2, 2), HEART_COLORS[pixel])
	)


func _draw() -> void:
	for j in range(-6, 7):
		var radius := 6 - absi(j)
		draw_rect(Rect2(28 - radius, 99 + j, 2 * radius + 1, 1), square.BRASS)
	draw_rect(Rect2(232, 27, 282, 22), Color("#623f2c"))
	draw_rect(Rect2(234, 29, 278, 18), Color("#d0ab7b"))
	draw_rect(Rect2(235, 31, 276, 15), Color("#ebd4a8"))
	var fill := roundi(276 * clampi(_score, 0, 100) / 100.0)
	draw_rect(Rect2(235, 30, fill, 16), Color("#a3392c"))
	draw_rect(Rect2(235, 31, fill, 12), Color("#d56350"))
	draw_rect(Rect2(235, 31, fill, 3), Color("#f99b77"))
	for i in range(1, 10):
		draw_rect(Rect2(235 + roundi(27.6 * i), 30, 2, 16), Color("#55251363"))
