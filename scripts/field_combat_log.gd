extends Control

enum Event { ATTACK, HIT, KILL, POTION }
const FONT := preload("res://assets/fonts/game_font.tres")
const LIMIT := 100
const PAGE := 6
const ROW_HEIGHT := 32
const INK := Color("#fff3da")
const COLORS := [Color("#8cdafb"), Color("#ff9987"), Color("#ffda78"), Color("#95efaa")]
const ICONS := [
	["        aa", "       aba", "      aba ", "     aba  ", "    aba   ",
	 " b aba    ", "  bba     ", "  abb     ", " ba  b    ", "b         "],
	[" aaaaaaaa ", "abbbbbbbba", "abbaaabbba", "abbaaabbba", "abbaaabbba",
	 " abbbbbba ", " abaabaab ", "  abbbba  ", "   abba   ", "    aa    "],
	["    aa    ", "    aa    ", "   abba   ", "  abbbba  ", "aabbbbbbaa",
	 "aabbbbbbaa", "  abbbba  ", "   abba   ", "    aa    ", "    aa    "],
	["   aaaa   ", "    bb    ", "   a  a   ", "  a    a  ", " a      a ",
	 " aaaaaaaa ", " aaaaaaaa ", " baaaaaab ", "  bbbbbb  ", "          "],
]

var rows: Array[Dictionary] = []
var bar := VScrollBar.new()


func _ready() -> void:
	name = "CombatLog"
	modulate.a = 0.75 # 25% transparency for the whole panel, including its scrollbar.
	set_anchors_preset(PRESET_BOTTOM_LEFT)
	size = Vector2(420, 262)
	offset_left = 16
	offset_right = 436
	offset_top = -278
	offset_bottom = -16
	mouse_filter = MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false
	bar.mouse_force_pass_scroll_events = false
	bar.focus_mode = FOCUS_NONE
	bar.step = 1
	bar.max_value = PAGE
	bar.page = PAGE
	bar.hide()
	var track := StyleBoxFlat.new()
	track.bg_color = Color("#160e0cc7")
	track.set_content_margin_all(4)
	bar.add_theme_stylebox_override("scroll", track)
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		var grip := StyleBoxFlat.new()
		grip.bg_color = Color("#b68c5d") if state == "grabber" else Color("#d6ab70")
		grip.border_width_top = 3
		grip.border_color = Color("#f4d492")
		grip.content_margin_top = 10
		grip.content_margin_bottom = 10
		bar.add_theme_stylebox_override(state, grip)
	add_child(bar)
	bar.position = Vector2(400, 57)
	bar.size = Vector2(8, 188)
	bar.value_changed.connect(func(_value): queue_redraw())


func attack(target: String, amount: int, companion := false, critical := false, pet_name := "") -> void:
	if not pet_name.is_empty():
		_append(Event.ATTACK, "%s · %s에게 " % [pet_name, target], str(amount), " 피해")
	elif companion:
		_append(Event.ATTACK, "동료 공격, %s에게 " % target, str(amount), " 피해")
	else:
		_append(Event.ATTACK, target + "에게 ", str(amount), " 피해 (치명타)" if critical else " 피해")


func drink(who: String, potion: String, key: String, gain: int, empty: bool) -> void:
	_append(Event.POTION, "%s · %s 사용, %s " % [who, potion, key.to_upper()], str(gain), " 회복")
	if empty:
		_append(Event.POTION, who + " · ", "체력 물약" if key == "hp" else "마나 물약", " 소진")


func hit(source: String, amount: int) -> void:
	_append(Event.HIT, source + "에게 ", str(amount), " 피해를 받았습니다.")


func absorb(source: String, amount: int, excess: int) -> void:
	var suffix := " 흡수" if excess == 0 else " 흡수 · %d 피해" % excess
	_append(Event.HIT, source + " · 보호막 ", str(amount), suffix)


func fallen(caption: String, pet: bool) -> void:
	_append(Event.HIT, caption + " · ", "사망" if pet else "전투 불능", "")


func affliction(status: String, source := "") -> void:
	var suffix := " 상태가 되었습니다."
	if not source.is_empty():
		suffix += " (%s)" % source
	_append(Event.HIT, "", status, suffix)


func inflict(target: String, status: String) -> void:
	_append(Event.ATTACK, target + "에게 ", status, " 부여")


func kill(target: String, xp: int) -> void:
	if xp > 0:
		_append(Event.KILL, target + " 처치, 경험치 ", str(xp), " 획득")
	else:
		_append(Event.KILL, target + " 처치", "", "")


func _append(kind: Event, prefix: String, number: String, suffix: String) -> void:
	var follow := bar.value >= bar.max_value - bar.page
	var first := int(bar.value)
	if rows.size() == LIMIT:
		rows.pop_front()
		first = maxi(0, first - 1)
	# One event always occupies one line, including longer boss names.
	var px := 21
	if _width(prefix + number + suffix, px) > 338:
		if kind == Event.HIT and suffix == " 피해를 받았습니다.":
			suffix = " 피해 받음"
		elif kind == Event.ATTACK:
			prefix = prefix.trim_suffix("에게 ") + " "
	while px > 14 and _width(prefix + number + suffix, px) > 338:
		px -= 1
	rows.append({"kind": kind, "parts": [prefix, number, suffix], "px": px})
	bar.max_value = maxi(PAGE, rows.size())
	bar.visible = rows.size() > PAGE
	bar.value = bar.max_value - PAGE if follow else first
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		accept_event()
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			bar.value += -1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1


func _width(text: String, px: int) -> float:
	return roundf(FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)


func _draw() -> void:
	var paper := Color("#211614e0")
	var line := Color("#c79b61")
	draw_rect(Rect2(4, 0, 412, 262), paper)
	for x in [0, 416]:
		draw_rect(Rect2(x, 4, 4, 254), paper)
	for x in [3, 415]:
		draw_rect(Rect2(x, 7, 2, 248), line)
	for y in [3, 257]:
		draw_rect(Rect2(7, y, 406, 2), line)
		for x in [5, 411]:
			draw_rect(Rect2(x, 5 if y == 3 else 253, 4, 4), Color("#f4d492"))
	draw_rect(Rect2(5, 7, 410, 36), Color("#69432697"))
	draw_rect(Rect2(5, 43, 410, 2), Color("#b78a53"))
	draw_string(FONT, Vector2(19, 33), "전투 기록", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("#ffdf9e"))
	var count := mini(PAGE, rows.size())
	for i in count:
		var row := rows[int(bar.value) + i]
		var y := 56 + (PAGE - count + i) * ROW_HEIGHT
		var color: Color = COLORS[row.kind]
		for j in 10:
			var pixels: String = ICONS[row.kind][j]
			for k in 10:
				if pixels[k] != " ":
					draw_rect(Rect2(20 + 2*k, y + 4 + 2*j, 2, 2), color if pixels[k] == "a" else color.darkened(0.38))
		var x := 53.0
		for part in 3:
			var text: String = row.parts[part]
			var ink := color if part == 1 or row.kind == Event.KILL else INK
			draw_string(FONT, Vector2(x, y + 21), text, HORIZONTAL_ALIGNMENT_LEFT, -1, row.px, ink)
			x += _width(text, row.px)
