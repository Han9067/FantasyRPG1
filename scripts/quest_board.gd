extends GridContainer

signal quests_changed

const WINDOW_SIZE := Vector2i(1524, 786)
const CARD_SIZE := Vector2(360, 216)
const COIN := preload("res://resource/UI/silver_coin.png")
const HOURGLASS := preload("res://resource/UI/Quests/time.png")
const TYPES := {
	"loot": {"label": "물품 납품", "color": Color("#385f45"), "flag": preload("res://resource/UI/Quests/loot.png")},
	"letter": {"label": "편지 전달", "color": Color("#2b5068"), "flag": preload("res://resource/UI/Quests/letter.png")},
	"hunt": {"label": "몬스터 사냥", "color": Color("#8a382a"), "flag": preload("res://resource/UI/Quests/hunt.png")},
	"camp": {"label": "거점 토벌", "color": Color("#603c68"), "flag": preload("res://resource/UI/Quests/camp.png")},
}

var ui: Control
var frame := StyleBoxFlat.new()


func setup(adventure: Control) -> void:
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
	var quests := Guild.board()
	if quests.is_empty():
		ui._label(self, "이번 달에 받을 수 있는 의뢰가 없습니다.", 24, ui.MUTED)
	for quest: Dictionary in quests:
		_card(quest)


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


func _footer(card: Panel, q: Dictionary) -> void:
	var accepted := q.has("deadline")
	var ready := accepted and Guild.can_report(q)
	_icon(card, HOURGLASS, Vector2(17, 167), 1.5)
	_text(card, Guild.deadline_label(q), 19, ui.MUTED, Rect2(47, 160, 130, 39))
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


func _act(q: Dictionary, accepted: bool) -> void:
	if accepted and Guild.complete(q):
		Toast.post("%s 완료, %d 실링" % [Guild.title(q), q.gold])
	elif not accepted and Guild.accept(q):
		Toast.post("%s 의뢰를 수락했습니다." % Guild.title(q))
	quests_changed.emit()
