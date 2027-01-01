extends CanvasGroup

const FONT := preload("res://assets/fonts/game_font.tres")
const WIDTH := 132
const HEIGHT := 34
const GAP := 5
const BAR_WIDTH := WIDTH - 12
const INK := Color("#241410")
const BUFF := Color("#27693e")
const DEBUFF := Color("#9d3030")

var cards: Array[Dictionary] = []
var layer := Node2D.new()


func setup(log_panel: Control) -> void:
	# Composite the cards once, independently of the log's own opacity.
	self_modulate.a = 0.75
	add_child(layer)
	layer.draw.connect(_draw_cards)
	log_panel.item_rect_changed.connect(_align.bind(log_panel))
	_align(log_panel)
	hide()


func _align(log_panel: Control) -> void:
	position = log_panel.position - Vector2(0, 8)


func _timed(rows: Array[Dictionary], title: String, remaining: float, duration: float, buff := false) -> void:
	if remaining > 0.0 and duration > 0.0:
		var pixels := clampi(ceili(BAR_WIDTH * remaining / duration), 1, BAR_WIDTH)
		rows.append({"title": title, "bar": pixels, "buff": buff})


func refresh(field: Control, tired: bool) -> void:
	# Read the combat clock so cards pause, refresh and expire with the effects.
	var rows: Array[Dictionary] = []
	var command: int = field.company.command if field.company else field.party.orders.command
	if command != field.party.orders.Command.AUTO:
		rows.append({"title":field.party.orders.TITLES[command] + " 중", "bar":0, "buff":false, "command":true})
	var condition := Game.satiety_status()
	if condition != Game.FED:
		rows.append({"title": condition.name, "bar": 0, "buff": false})
	if tired:
		rows.append({"title": "탈진", "bar": 0, "buff": false})
	if not field.player_bleed.is_empty():
		_timed(rows, "출혈", field.player_bleed.until - field.clock, field.FieldSkills.STATUS_SECONDS["출혈"])
	if not field.player_poison.is_empty():
		_timed(rows, "중독", field.player_poison.until - field.clock, field.FieldSkills.STATUS_SECONDS["중독"])
	_timed(rows, "기절", field.player_stun_until - field.clock, field.player_stun_duration)
	_timed(rows, "회피", field.skills.dodge_until - field.clock, field.FieldSkills.DODGE_SECONDS, true)
	if field.skills.holy.ward_remaining(field, Game.player) > 0:
		var ward: Dictionary = field.skills.holy.ward
		_timed(rows, "신성한 방호", ward.until - field.clock, ward.until - ward.start, true)
	var regen: Dictionary = field.skills.holy.effects.get("regeneration", {})
	if not regen.is_empty() and is_same(regen.ally, Game.player):
		_timed(rows, "재생", regen.start + regen.duration - field.clock, regen.duration, true)
	var blessing = field.skills.holy.blessing
	if blessing and is_same(field.skills.holy.blessed, Game.player):
		_timed(rows, "신성한 축복", blessing.remaining(), blessing.duration, true)
	var enhancement = field.skills.enhancement
	if enhancement:
		_timed(rows, Game.data.active[enhancement.ID].name, enhancement.remaining(), enhancement.duration, true)
	var shield = field.skills.shield
	if not shield.defense.is_empty():
		_timed(rows, Game.data.active[shield.defense].name, shield.expires - field.clock, shield.expires - shield.started, true)
	if field.skills.guard:
		var guard = field.skills.guard
		_timed(rows, "반격 자세", guard.expires - field.clock, guard.expires - guard.started, true)
	if rows == cards:
		return
	cards = rows
	visible = not cards.is_empty()
	layer.queue_redraw()


func _slab(box: Rect2, corner: int, color: Color) -> void:
	layer.draw_rect(box.grow_individual(-corner, 0, -corner, 0), color)
	layer.draw_rect(box.grow_individual(0, -corner, 0, -corner), color)


func _draw_cards() -> void:
	for index in cards.size():
		var card := cards[index]
		var y := -HEIGHT - (HEIGHT + GAP) * index
		var bg := Color("#305e99") if card.has("command") else (BUFF if card.buff else DEBUFF)
		var box := Rect2(0, y, WIDTH, HEIGHT)
		_slab(box, 3, INK)
		_slab(box.grow(-2), 2, Color("#d5ab6e"))
		_slab(box.grow(-3), 1, bg)
		layer.draw_rect(Rect2(5, y + 3, WIDTH - 10, 1), bg.lightened(0.34))
		layer.draw_rect(Rect2(5, y + HEIGHT - 4, WIDTH - 10, 1), bg.darkened(0.3))
		var baseline := y + (15 if card.bar else 16) + roundi((FONT.get_ascent(20) - FONT.get_descent(20)) / 2)
		var origin := Vector2(0, baseline)
		layer.draw_string_outline(FONT, origin, card.title, HORIZONTAL_ALIGNMENT_CENTER, WIDTH, 20, 3, Color("#221612"))
		layer.draw_string(FONT, origin, card.title, HORIZONTAL_ALIGNMENT_CENTER, WIDTH, 20, Color("#fff8e4"))
		if card.bar:
			layer.draw_rect(Rect2(6, y + HEIGHT - 7, BAR_WIDTH, 3), INK)
			layer.draw_rect(Rect2(6, y + HEIGHT - 7, card.bar, 2), Color("#ffe69f"))
