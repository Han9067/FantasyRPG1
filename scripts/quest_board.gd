extends GridContainer

signal quests_changed

# Room for the fixed filter bar, three full rows and a scrollbar for older saves.
const WINDOW_SIZE := Vector2i(1548, 864)
const CARD_SIZE := Vector2(360, 216)
const FILTERS := {"":"전체", "hunt":"처치", "loot":"납품", "letter":"전달", "camp":"토벌", "dungeon":"공략"}
const LIMIT_HINT := "진행 중인 의뢰를 완료하거나 포기하면 새 의뢰를 받을 수 있습니다."
const URGENT := Color("#9b3123")
const COIN := preload("res://resource/UI/silver_coin.png")
const HOURGLASS := preload("res://resource/UI/Quests/time.png")
const TYPES := {
	"loot": {"label": "물품 납품", "color": Color("#385f45"), "flag": preload("res://resource/UI/Quests/loot.png")},
	"supply": {"label": "긴급 조달", "color": URGENT, "flag": preload("res://resource/UI/Quests/loot.png"), "filter": "loot"},
	"letter": {"label": "편지 전달", "color": Color("#2b5068"), "flag": preload("res://resource/UI/Quests/letter.png")},
	"hunt": {"label": "몬스터 사냥", "color": Color("#8a382a"), "flag": preload("res://resource/UI/Quests/hunt.png")},
	"camp": {"label": "거점 토벌", "color": Color("#603c68"), "flag": preload("res://resource/UI/Quests/camp.png")},
	"boss": {"label": "필드 보스 토벌", "color": Color("#8a382a"), "flag": preload("res://resource/UI/Quests/hunt.png"), "filter": "camp"},
	"dungeon": {"label": "던전 공략", "color": Color("#603c68"), "flag": preload("res://resource/UI/Quests/camp.png")},
}

var ui: Control
var frame := StyleBoxFlat.new()
var full := false


func setup(adventure: Control, toolbar: HBoxContainer) -> void:
	ui = adventure
	columns = 4
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_theme_constant_override("h_separation", 10)
	add_theme_constant_override("v_separation", 10)
	frame.bg_color = Color("#fff4dc")
	frame.border_color = Color("#69452e")
	frame.set_border_width_all(2)
	frame.set_corner_radius_all(5)
	frame.corner_detail = 1
	frame.anti_aliasing = false
	var selected: String = get_window().get_meta("quest_filter", "")
	_toolbar(toolbar, selected)
	# Partition only the visible cards, preserving the order of the saved board.
	var reports: Array[Dictionary] = []
	var remaining: Array[Dictionary] = []
	for quest: Dictionary in Guild.board():
		if not selected.is_empty() and selected != TYPES[quest.type].get("filter", quest.type):
			continue
		if quest.has("deadline") and Guild.can_report(quest):
			reports.append(quest)
		else:
			remaining.append(quest)
	if reports.is_empty() and remaining.is_empty():
		ui._label(self, "표시할 의뢰가 없습니다.", 24, ui.MUTED)
	for quest: Dictionary in reports + remaining:
		_card(quest)


func _toolbar(row: HBoxContainer, selected: String) -> void:
	var count := Guild.active_count()
	var limit := Guild.active_limit()
	full = count >= limit
	var status: Label = ui._label(row, "진행 중인 의뢰 %d/%d" % [count, limit], 26, URGENT if full else ui.INK)
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status.mouse_filter = Control.MOUSE_FILTER_PASS
	status.tooltip_text = "보고 대기 중인 의뢰는 수락 한도에 포함되지 않습니다."
	if full:
		var hint: Label = ui._label(row, LIMIT_HINT, 20, URGENT)
		hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ui._spacer(row)
	for key: String in FILTERS:
		var button: Button = ui._button(row, FILTERS[key], _filter.bind(key))
		button.theme_type_variation = "CreatorChoice"
		button.toggle_mode = true
		button.set_pressed_no_signal(key == selected)
		button.custom_minimum_size = Vector2(100, 48)


func _filter(key: String) -> void:
	get_window().set_meta("quest_filter", key)
	quests_changed.emit()


func _text(card: Panel, text: String, px: int, color: Color, bounds: Rect2, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	while px > 13 and ui.FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > bounds.size.x:
		px -= 1
	var label: Label = ui._label(card, text, px, color)
	label.position = bounds.position
	label.size = bounds.size
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _icon(card: Panel, texture: Texture2D, pos: Vector2, factor := 1.0) -> void:
	var icon: TextureRect = ui._texture_rect(card, texture, texture.get_size() * factor)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.position = pos
	icon.size = icon.custom_minimum_size


func _box(card: Panel, bounds: Rect2, color: Color) -> void:
	var box := ColorRect.new()
	box.position = bounds.position
	box.size = bounds.size
	box.color = color
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)


func _card(q: Dictionary) -> void:
	var card := Panel.new()
	card.custom_minimum_size = CARD_SIZE
	card.add_theme_stylebox_override("panel", frame)
	add_child(card)
	var kind: Dictionary = TYPES[q.type]
	_icon(card, kind.flag, Vector2(16, 2), 2)
	var category: String = q.get("region_name", kind.label) if q.type == "hunt" else kind.label
	var difficulty := "★".repeat(int(q.stars))
	if q.has("rank"):
		difficulty = "%s %s" % [q.rank, difficulty]
	_text(card, category, 18, kind.color, Rect2(86, 10, 150, 24))
	_text(card, difficulty, 24, Color("#b17412"), Rect2(242, 9, 100, 26), HORIZONTAL_ALIGNMENT_RIGHT)
	_text(card, Guild.title(q), 24, ui.INK, Rect2(86, 36, 258, 33))
	_rewards(card, q)
	_footer(card, q)


func _rewards(card: Panel, q: Dictionary) -> void:
	_box(card, Rect2(15, 85, 330, 65), Color("#f1dfbd"))
	var rewards := [["실링", q.gold], ["공헌도", q.points]]
	if q.xp > 0:
		rewards.append(["경험치", q.xp])
	var width := 330.0 / rewards.size()
	for i in rewards.size():
		var x := 15 + i * width
		if i > 0:
			_box(card, Rect2(x, 94, 1, 47), Color("#c5a47a"))
		_text(card, rewards[i][0], 17, ui.MUTED, Rect2(x, 90, width, 21), HORIZONTAL_ALIGNMENT_CENTER)
		var amount := str(int(rewards[i][1]))
		if i == 0:
			var text_width: float = ui.FONT.get_string_size(amount, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x
			_icon(card, COIN, Vector2(roundf(x + (width - text_width) / 2) - 16, 113))
			x += 15
		_text(card, amount, 23, ui.INK, Rect2(x, 113, width, 28), HORIZONTAL_ALIGNMENT_CENTER)


static func progress_text(q: Dictionary) -> String:
	var progress := Guild.progress(q)
	match q.type:
		"loot", "supply": return progress + "개"
		"hunt", "camp", "boss": return progress + "마리"
	return progress


func _detail(q: Dictionary) -> String:
	if q.has("deadline"):
		return "" if q.type == "letter" else progress_text(q)
	match q.type:
		"letter": return "편도 %d일" % Guild.letter_days(q)
		"supply": return "현지 구매분 제외"
		"boss": return "보스 1마리 처치"
		"dungeon": return "최하층 정리 후 귀환"
	return ""


func _footer(card: Panel, q: Dictionary) -> void:
	var accepted := q.has("deadline")
	var ready := accepted and Guild.can_report(q)
	_icon(card, HOURGLASS, Vector2(17, 167), 1.5)
	var detail := _detail(q)
	var bounds := Rect2(47, 160, 130, 39) if detail.is_empty() else Rect2(47, 156, 130, 23)
	var deadline := Guild.deadline_label(q)
	_text(card, deadline, 19, URGENT if deadline == "오늘 마감" else ui.MUTED, bounds)
	if not detail.is_empty():
		_text(card, detail, 18, ui.INK, Rect2(47, 180, 130, 23))
	var caption := "완료 보고" if ready else ("진행 중" if accepted else "수락")
	var action: Button = ui._button(card, caption, _act.bind(q, accepted), ready)
	action.add_theme_font_size_override("font_size", 22)
	action.position = Vector2(190, 158)
	action.size = Vector2(155, 44)
	if ready:
		action.add_theme_color_override("font_color", ui.INK)
	elif accepted:
		action.disabled = true
		action.add_theme_stylebox_override("disabled", ui._style(Color("#e0ead5"), Color("#4c6d48"), 0, 2))
		action.add_theme_color_override("font_disabled_color", Color("#345532"))
	elif full:
		action.disabled = true
		action.tooltip_text = LIMIT_HINT
		action.mouse_default_cursor_shape = Control.CURSOR_ARROW


func _act(q: Dictionary, accepted: bool) -> void:
	if accepted and Guild.complete(q):
		Toast.post("%s 완료, %d 실링" % [Guild.title(q), q.gold])
	elif not accepted and Guild.accept(q):
		Toast.post("%s 의뢰를 수락했습니다." % Guild.title(q))
	quests_changed.emit()
