extends "res://scripts/roster_panel.gd"

const Relations := preload("res://scripts/square_relations.gd")
const Journal := preload("res://scripts/journal.gd")
const CENTER := HORIZONTAL_ALIGNMENT_CENTER
const RIGHT := HORIZONTAL_ALIGNMENT_RIGHT
const DARK := Color("#4b3022")
const PAPER := Color("#fff3d8")
const LIGHT := Color("#fff8e8")
const GOLD := Color("#ffe39b")
const GREEN := Color("#22583c")
const BLUE := Color("#294d70")
const RUST := Color("#973f2a")
const SYMBOLS := {
	"crown": [".............","......#......",".....#o#.....","#.....#.....#","#o#..#o#..#o#","#oo##owo##oo#",".#ooowooooo#.",".#ooooooooo#.",".###########.",".#wwwwwwwww#.",".###########."],
	"paw": ["....##.##....","...###.###...","...###.###...","##..#...#..##","###.......###","###..###..###",".#.#######.#.","..#########..",".###########.",".###########.","..###...###.."],
	"person": ["....#####....","...#######...","...#######...","...#######...","....#####....",".....###.....",".............","..###...###..",".#####.#####.","#####.#.#####","#############"],
	"lock": ["...#####...","..##...##..",".##.....##.",".##.....##.",".##.....##.","###########","###########","####...####","####...####","#####.#####","#####.#####","###########","###########"],
	"check": ["...........",".........##","........###",".......###.","##....###..","###..###...",".######....","..####.....","...##......"],
	"heart": Relations.HEART
}
const METER_COLORS := [
	[Color("#9b3728"), Color("#fd9977"), Color("#d75d46"), Color("#922f28")],
	[Color("#44632d"), Color("#b5df71"), Color("#71a548"), Color("#345d25")],
	[Color("#354d88"), Color("#97d3ff"), Color("#548ed4"), Color("#234f82")]
]


func _button(parent: Control, x: int, y: int, w: int, h: int, caption: String,
		action: Callable, tone := "normal", points := 23) -> Button:
	var button: Button = ui._button(parent, caption, action, tone == "gold")
	button.add_theme_font_size_override("font_size", points)
	button.position = Vector2(x, y)
	button.size = Vector2(w, h)
	button.focus_mode = FOCUS_NONE
	if tone in ["ivory", "danger"]:
		for state in ["normal", "hover", "pressed"]:
			var face: int = ["normal", "hover", "pressed"].find(state)
			button.add_theme_stylebox_override(state, ui._button_skin(ui.ButtonTone.IVORY_FACE, face, 8))
			button.add_theme_color_override("font_color" if face == 0 else "font_" + state + "_color", RUST if tone == "danger" else DARK)
	return button


# Use a transparent hit area on top of the whole illustrated card.
func _target(parent: Control, rect: Rect2, action: Callable, caption: String) -> Button:
	var button := Button.new()
	button.flat = true
	button.focus_mode = FOCUS_NONE
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.accessibility_name = caption
	var edge: StyleBoxFlat = ui._style(Color.TRANSPARENT, BRASS, 0, 3)
	button.add_theme_stylebox_override("hover", edge)
	button.add_theme_stylebox_override("pressed", edge)
	button.pressed.connect(action, CONNECT_DEFERRED)
	parent.add_child(button)
	button.position = rect.position
	button.size = rect.size
	return button


func _card(parent: Control, x: int, y: int, w: int, h: int, chosen: bool) -> Panel:
	var card := _panel(parent, x, y, w, h, LIGHT, TRIM)
	if chosen:
		card.add_theme_stylebox_override("panel", ui._style(GOLD, BRASS, 0, 4))
	return card


func _mark(parent: Control, x: int, y: int, symbol: String, color := GREEN) -> void:
	var icon := Control.new()
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	_place(parent, icon, x, y, 30, 26)
	var dots: Array = SYMBOLS[symbol]
	var palette: Dictionary = Relations.HEART_COLORS if symbol == "heart" else {"#":color, "o":Color("#eaae38"), "w":Color("#fff49a")}
	icon.draw.connect(func():
		for j in dots.size():
			for k in dots[j].length():
				var pixel: String = dots[j][k]
				if pixel != ".":
					icon.draw_rect(Rect2(k * 2, j * 2, 2, 2), palette[pixel])
	)


func _heading(parent: Control, text: String, y := 12) -> void:
	var diamond := Control.new()
	_place(parent, diamond, 19, y + 12, 15, 15)
	diamond.draw.connect(func():
		for j in range(-7, 8):
			var radius := 7 - absi(j)
			diamond.draw_rect(Rect2(7 - radius, 7 + j, radius * 2 + 1, 1), BRASS)
	)
	_text(parent, 46, y, 290, 38, text, 26, DARK)


func _tag(parent: Control, x: int, y: int, w: int, text: String, green := false) -> void:
	var badge := _panel(parent, x, y, w, 38, Color("#e5f0d2") if green else Color("#e1edf6"),
		Color("#578651") if green else Color("#567fa1"))
	_text(badge, 0, -1, w, 38, text, 20, GREEN if green else BLUE, CENTER)


func _item(parent: Control, x: int, y: int, w: int, key: String) -> void:
	if Game.data.items.has(key):
		var icon := _text(parent, x, y, w, w, "", 20, SUB)
		icon.set_meta("item", key)
		icon.draw.connect(_draw_item.bind(icon))


# The ten small segments are drawn in one canvas item per bar.
func _gauge(parent: Control, x: int, y: int, w: int, h: int, index: int, value: int, cap: int) -> void:
	var bar := Control.new()
	_place(parent, bar, x, y, w, h)
	var colors: Array = METER_COLORS[index]
	var filled := roundi((w - 4) * clampf(float(value) / maxi(1, cap), 0, 1))
	bar.draw.connect(func():
		bar.draw_rect(Rect2(0, 0, w, h), Color("#6b4427"))
		bar.draw_rect(Rect2(2, 2, w - 4, h - 4), Color("#e0cda7"))
		bar.draw_rect(Rect2(2, 2, filled, h - 4), colors[0])
		bar.draw_rect(Rect2(2, 2, filled, h - 7), colors[2])
		bar.draw_rect(Rect2(2, 2, filled, 3), colors[1])
		for j in range(1, 10):
			bar.draw_rect(Rect2(2 + roundi((w - 4) * j * 0.1), 2, 1, h - 4), Color("#40281452"))
	)


func _resource(parent: Control, y: int, caption: String, value: int, cap: int) -> void:
	var box := _panel(parent, 20, y, 420, 66, Color("#f5e6c7"), TRIM)
	_mark(box, 14, 20, "heart")
	_text(box, 55, 0, 85, 66, caption, 22, SUB)
	_gauge(box, 129, 22, 146, 22, 0, value, cap)
	_text(box, 279, 0, 137, 66, "%d / %d" % [value, cap], 21, ui.INK, CENTER)


func _pet_art(parent: Control, record: Dictionary, x: int, y: int, w: int, h: int, zoom: float) -> void:
	var kind: String = record.get("kind", "")
	if kind not in Journal.PORTRAITS:
		var path: String = Game.data.monster_art.get(kind, "")
		var art: Texture2D = Game.texture(path) if path else null
		if art:
			ui._texture_rect(parent, art, Vector2(w, h)).position = Vector2(x, y)
		else:
			_text(parent, x, y, w, h, "?", 34, SUB, CENTER)
		return
	var portrait := Journal.Portrait.new(kind, record.get("weapon", ""))
	if kind == "slime":
		zoom *= 1.5
	elif kind == "boar" or kind.ends_with("spider"):
		zoom = minf(1.5, zoom)
	elif portrait.humanoid:
		zoom = minf(zoom, minf(w, h) / 105.0)
	parent.add_child(portrait)
	portrait.position = Vector2(x, y)
	portrait.size = Vector2(w, h) / zoom
	portrait.scale = Vector2.ONE * zoom
	portrait.set_process(false)
