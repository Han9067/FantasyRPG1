extends Control

const Board := preload("res://scripts/quest_board.gd")
const FONT := preload("res://assets/fonts/game_font.tres")
const GOLD := Color("#ffda82")
const READY := Color("#a1efad")
const WIDTH := 370
const HEIGHT := 100

var quest: Dictionary = {}
var amount := 0
var day := -1
var inventory_check := 0.0


func _ready() -> void:
	name = "TrackedQuest"
	mouse_filter = MOUSE_FILTER_IGNORE
	# The field pauses behind the journal and inventory. Keep this readout live.
	process_mode = PROCESS_MODE_ALWAYS
	set_anchors_preset(PRESET_TOP_RIGHT)
	offset_left = -WIDTH - 16
	offset_right = -16
	get_parent().resized.connect(_align)
	_align()


func _align() -> void:
	# Clear the centered return button on narrow viewports.
	offset_top = 14 if get_parent().size.x >= 1000 else 78
	offset_bottom = offset_top + HEIGHT


func _process(delta: float) -> void:
	inventory_check -= delta
	refresh(false)


func refresh(force_inventory := true) -> void:
	var current := Guild.tracked()
	if current.is_empty():
		if visible:
			hide()
			quest = {}
		return
	var changed: bool = not is_same(current, quest) or day != Game.player.elapsedDays
	var progress := int(current.progress)
	if current.type in ["loot", "supply"]:
		# Pickups and closing a popup update immediately. Limit bag scans while
		# watching for quantity changes such as discarding a stack in a popup.
		if not changed and not force_inventory and inventory_check > 0:
			return
		inventory_check = 0.2
		progress = Guild.delivery_count(current)
	if not changed and amount == progress:
		return
	quest = current
	day = Game.player.elapsedDays
	amount = progress
	show()
	queue_redraw()


func _text(value: String, x: int, y: int, width: int, px: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	while px > 14 and FONT.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	var baseline := y + roundi((FONT.get_ascent(px) - FONT.get_descent(px)) / 2.0)
	draw_string(FONT, Vector2(x, baseline), value, align, width, px, color)


func _draw() -> void:
	if quest.is_empty():
		return
	var pending := Guild.is_pending(quest)
	var origin: String = Game.city(quest.origin).name + " 길드"
	var heading := origin
	var target := ""
	var total := int(quest.get("count", 1))
	var progress := "%d / %d마리" % [amount, total]
	match quest.type:
		"hunt":
			if not pending:
				heading = quest.get("region_name", origin)
			target = Game.data.monsters[quest.kind].name + " 처치"
		"loot", "supply":
			heading = origin + (" 긴급 조달" if quest.type == "supply" else " 납품")
			target = Game.data.items[quest.item].name
			progress = "%d / %d개" % [amount, total]
		"boss":
			heading = origin if pending else quest.region_name
			target = "필드 보스 토벌"
		"dungeon":
			heading = origin if pending else quest.region_name
			target = Guild.title(quest) if pending else "최하층 정리 후 무사 귀환"
			progress = Guild.progress(quest)
		"camp":
			target = Guild.title(quest)
		"letter":
			heading = origin if pending else "편지 전달"
			target = Game.city(quest.target).name + " 길드"
			progress = Guild.progress(quest)
	var tint := READY if amount >= total else GOLD
	var deadline := Guild.deadline_label(quest)
	var time_color := READY if pending else (Color("#ff9c89") if quest.deadline == day else GOLD)

	# Match the combat log's cut corners and bronze edging. Text stays opaque.
	var paper := Color("#211614cb")
	var edge := Color("#c79b61")
	draw_rect(Rect2(4, 0, WIDTH - 8, HEIGHT), paper)
	for x in [0, WIDTH - 4]:
		draw_rect(Rect2(x, 4, 4, HEIGHT - 8), paper)
	for x in [3, WIDTH - 5]:
		draw_rect(Rect2(x, 7, 2, HEIGHT - 14), edge)
	for y in [3, HEIGHT - 5]:
		draw_rect(Rect2(7, y, WIDTH - 14, 2), edge)
		for x in [5, WIDTH - 9]:
			draw_rect(Rect2(x, 5 if y == 3 else HEIGHT - 9, 4, 4), Color("#f4d492"))
	draw_rect(Rect2(5, 7, WIDTH - 10, 34), Color("#69432697"))
	draw_rect(Rect2(5, 41, WIDTH - 10, 2), Color("#b78a53"))
	draw_texture(Board.TYPES[quest.type].flag, Vector2(15, 4))
	_text(heading, 52, 23, 193, 21, Color("#ffdf9e"))
	if not pending and quest.deadline >= 0:
		var time_width := roundi(FONT.get_string_size(deadline, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x)
		draw_texture(Board.HOURGLASS, Vector2(WIDTH - 38 - time_width, 15))
	_text(deadline, WIDTH - 120, 23, 102, 19, time_color, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(target, 17, 62, 221, 22, Color("#fff3da"))
	_text(progress, WIDTH - 125, 62, 108, 21, tint, HORIZONTAL_ALIGNMENT_RIGHT)
	var track := Rect2(17, 80, WIDTH - 34, 6)
	draw_rect(track, Color("#735139"))
	track.size.x = roundf(track.size.x * clampf(float(amount) / total, 0, 1))
	draw_rect(track, tint)
