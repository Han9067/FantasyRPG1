extends Control

const FONT := preload("res://assets/fonts/game_font.tres")
const BREAD := preload("res://resource/Sprites/Inventory/Item/Bread.png")
const EDGE := Color("#241712")
const DARK := Color("#432817")
const GOLD := Color("#ffce6b")
const IVORY := Color("#fff3d8")
const WIDTH := 342

var meter: ProgressBar
var calendar := false
var above := false
var last_value := -1
var last_progress := -1
var last_day := -1
var popup := CanvasGroup.new()
var card := Node2D.new()


func setup(gauge: ProgressBar, show_calendar: bool, above_meter: bool) -> void:
	meter = gauge
	calendar = show_calendar
	above = above_meter
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 5
	# Composite the entire card once so overlapping borders and text share 70% opacity.
	add_child(popup)
	popup.add_child(card)
	popup.self_modulate.a = 0.7
	popup.hide()
	card.draw.connect(_draw_card)
	meter.mouse_filter = MOUSE_FILTER_STOP
	meter.mouse_entered.connect(_show_card)
	meter.mouse_exited.connect(popup.hide)
	refresh()


func refresh() -> void:
	if calendar and (last_progress != Game.player.explorationPoints or last_day != Game.player.elapsedDays):
		last_day = Game.player.elapsedDays
		last_progress = Game.player.explorationPoints
		queue_redraw()
	if last_value == Game.player.satiety:
		return
	last_value = Game.player.satiety
	var status := Game.satiety_status()
	var tint := Color("#609352") if status.run == 0 else Color("#d57730")
	if last_value == 0:
		tint = Color("#ac3830")
	var fill := meter.get_theme_stylebox("fill")
	if fill is StyleBoxFlat:
		fill.bg_color = tint
		fill.border_color = tint.lightened(0.3)
	elif fill is StyleBoxTexture:
		fill.modulate_color = Color("#90b583") if status.run == 0 else tint
	meter.get_child(0).add_theme_color_override("font_color", Color("#ff7972") if last_value == 0 else IVORY)
	if popup.visible:
		_show_card()


func _show_card() -> void:
	var bounds := meter.get_global_rect()
	var x := clampf(bounds.get_center().x - WIDTH / 2, 8, get_viewport_rect().size.x - WIDTH - 8)
	popup.global_position = Vector2(x, bounds.position.y - 94 if above else bounds.end.y + 8).round()
	popup.show()
	card.queue_redraw()


func _slab(canvas: CanvasItem, box: Rect2, color: Color, corner: int) -> void:
	canvas.draw_rect(box.grow_individual(-corner, 0, -corner, 0), color)
	canvas.draw_rect(box.grow_individual(0, -corner, 0, -corner), color)


func _frame(canvas: CanvasItem, box: Rect2, color: Color, rim: Color) -> void:
	_slab(canvas, box, EDGE, 5)
	_slab(canvas, box.grow(-2), rim, 3)
	_slab(canvas, box.grow(-4), color, 2)


func _text(canvas: CanvasItem, text: String, x: int, y: int, width: int, px: int,
		ink: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var origin := Vector2(x, roundf(y + (FONT.get_ascent(px) - FONT.get_descent(px)) / 2.0))
	canvas.draw_string(FONT, origin, text, align, width, px, ink)


func _draw() -> void:
	if not calendar:
		return
	_frame(self, Rect2(16, 14, 260, 48), Color("#41291b"), Color("#d4a566"))
	var sun := ["......1......", "..1...1...1..", "...1.....1...", ".....111.....",
			"....12221....", "...1222221...", "11.1222221.11", "...1222221...",
			"....12221....", ".....111.....", "...1.....1...", "..1...1...1..", "......1......"]
	for j in sun.size():
		for i in 13:
			if sun[j][i] != ".":
				draw_rect(Rect2(32 + i * 2, 22 + j * 2, 2, 2), GOLD if sun[j][i] == "1" else Color("#fff2b1"))
	_text(self, Game.date_label(), 56, 34, 192, 24, IVORY)
	var width := roundf(230.0 * last_progress / Game.ACTIONS_PER_DAY)
	draw_rect(Rect2(30, 50, 232, 6), Color("#21130d"))
	draw_rect(Rect2(31, 51, 230, 4), Color("#735139"))
	draw_rect(Rect2(31, 51, width, 4), GOLD)
	draw_rect(Rect2(31, 51, width, 1), Color("#ffefbd"))


func _draw_card() -> void:
	var status := Game.satiety_status()
	var rows := [["포만감", "%d / %d" % [last_value, Game.MAX_SATIETY]]]
	if not status.natural:
		rows.append(["초당 HP, MP 회복량", "0"])
	if status.run:
		rows.append(["달리기 SP 소모량", "+%d%%" % status.run])
		rows.append(["초당 SP 회복량", "-%d%%" % status.spLoss])
	var height := 111 + rows.size() * 37
	var y := -height if above else 0
	_frame(card, Rect2(0, y, WIDTH, height), IVORY, Color("#b68753"))
	_slab(card, Rect2(4, y + 4, 334, 45), Color("#5d3821"), 2)
	card.draw_texture_rect(BREAD, Rect2(12, y + 6, 40, 40), false)
	_text(card, status.name, 0, y + 25, WIDTH, 24, IVORY)
	for i in rows.size():
		var cy := y + 68 + i * 37
		_text(card, rows[i][0], 20, cy, 220, 20, DARK, HORIZONTAL_ALIGNMENT_LEFT)
		_text(card, rows[i][1], 202, cy, 120, 21, DARK if i == 0 else Color("#a1361e"), HORIZONTAL_ALIGNMENT_RIGHT)
		card.draw_rect(Rect2(18, cy + 18, 306, 1), Color("#d3b789"))
	var hint := "음식을 먹으면 포만감이 회복됩니다." if status.run else "현재 적용 중인 불이익이 없습니다."
	_text(card, hint, 0, y + height - 33, WIDTH, 17, Color("#6a4930"))
