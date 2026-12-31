extends "res://scripts/item_tooltip.gd"

const W := 320
const CENTER := HORIZONTAL_ALIGNMENT_CENTER
const GAIN := Color("#296447")
const GOLD := Color("#ffcf6e")
const MID := Color("#785035")
const EFFECTS := {
	"vit": ["1점마다 최대 HP 4 증가", "체력 10마다 최대 행동력 1 증가",
		[["최대 HP", "hp"], ["최대 행동력", "actionPoints"]]],
	"end": ["최대 SP와 회복 속도 증가", "지구력 5마다 초당 SP 회복량 1 증가",
		[["최대 SP", "sp"], ["초당 SP 회복", "spRecoveryPerSecond"]]],
	"str": ["물리 공격력과 소지 한도 증가", "근력 6부터 1점마다 1.0kg 증가",
		[["물리 공격력", "attack"], ["소지 한도", "capacityKg"]]],
	"agi": ["민첩 10마다 이동속도 증가", "민첩 4마다 치명타 피해 1%p 증가",
		[["물리 공격력", "attack"], ["치명타 피해", "criticalRate"], ["이동속도", "walkSpeed"]]],
	"for": ["1점마다 최대 MP 4 증가", "기본 기력 %d에서 오러 해금" % Game.AURA_REQUIREMENT, [["최대 MP", "mp"]]],
	"int": ["마법 공격력 증가", "지성 5 이후 4점마다 1 증가",
		[["마법 공격력", "magicAttack"]]],
	"cha": ["길들이기 성공률과 보유 한도 증가", "매력 12 · 24 · 36에서 한 마리씩 증가",
		[["성공률 보정", "cha"], ["보유 한도", "petLimit"]]],
	"luk": ["치명타 확률과 발견력 증가", "발견력 2마다 기본 드랍률의 1% 추가",
		[["치명타 확률", "criticalChance"], ["발견력", "discovery"]]],
}

var identity: Dictionary
var lines := {}
var active := ""
var values: Array[Array] = []
var offset_y := 0


func add_row(key: String, line: Control) -> void:
	lines[key] = line
	line.draw.connect(func():
		if active == key:
			line.draw_rect(Rect2(Vector2(-6, -4), line.size + Vector2(12, 8)), Color("#98612b"))
			line.draw_rect(Rect2(Vector2(-4, -2), line.size + Vector2(8, 4)), Color("#ffe6a0"))
	)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		hover(event.position)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		hover(Vector2(-1, -1))


func hover(point: Vector2) -> void:
	var next := ""
	for key: String in lines:
		if lines[key].get_global_rect().has_point(point):
			next = key
			break
	if next == active:
		return
	if not active.is_empty():
		lines[active].queue_redraw()
	active = next
	if active.is_empty():
		hide()
	else:
		lines[active].queue_redraw()
		refresh()


func refresh() -> void:
	if active.is_empty():
		return
	var line: Control = lines[active]
	title = line.get_child(0).text
	var attrs: Dictionary = identity.attributes
	var after := attrs.duplicate()
	after[active] += 1
	var current := Game.creator_stats(attrs, identity.weapon)
	var invested := Game.creator_stats(after, identity.weapon)
	values.clear()
	for pair: Array in EFFECTS[active][2]:
		values.append([pair[0], _value(pair[1], attrs, current), _value(pair[1], after, invested)])
	var height := 151 + values.size() * 35 + (0 if EFFECTS[active][1] == "" else 36)
	size = Vector2(W, height)
	var box := line.get_global_rect()
	var bounds: Rect2 = line.get_parent().get_parent().get_global_rect()
	var y := clampf(box.get_center().y - height / 2.0, bounds.position.y, bounds.end.y - height)
	global_position = Vector2(box.position.x - W - 18, y).round()
	offset_y = roundi(box.get_center().y - global_position.y)
	show()
	queue_redraw()


func _value(metric: String, attrs: Dictionary, result: Dictionary) -> String:
	match metric:
		"capacityKg": return "%.1fkg" % result.capacityKg
		"criticalRate", "criticalChance": return "%d%%" % floori(result[metric])
		"walkSpeed": return "%d px/s" % floori(result.walkSpeed)
		"cha": return "%d%%p" % attrs.cha
		"petLimit": return "%d마리" % Game.Pets.capacity(attrs.cha)
	return str(floori(result[metric]))


func _arrow(x: int, y: int) -> void:
	_rect(x - 7, y - 1, 12, 3, TRIM)
	for i in 4:
		_rect(x + 4 - i * 2, y - 1 - i * 2, 3, 3, TRIM)
		_rect(x + 4 - i * 2, y - 1 + i * 2, 3, 3, TRIM)


func _draw() -> void:
	if active.is_empty():
		return
	var h := roundi(size.y)
	var value: int = identity.attributes[active]
	var effect: Array = EFFECTS[active]
	_panel(4, 6, W, h, Color("#1a0e0a64"), 8)
	_panel(0, 0, W, h, Color("#392316"), 7)
	_panel(3, 3, W - 6, h - 6, TRIM, 5)
	_panel(5, 5, W - 10, h - 10, IVORY, 3)
	_panel(5, 5, W - 10, 48, Color("#4b3022"), 3)
	_rect(5, 49, W - 10, 5, Color("#4b3022"))
	_rect(5, 54, W - 10, 2, TRIM)
	_corner(11, 11, 1, 1)
	_corner(W - 13, 11, -1, 1)
	_corner(11, h - 13, 1, -1)
	_corner(W - 13, h - 13, -1, -1)
	_label(title, 99, 29, 26, IVORY, CENTER)
	_label(str(value), 166, 29, 26, IVORY, CENTER)
	_arrow(198, 29)
	_label(str(value + 1), 231, 29, 26, GOLD, CENTER)
	_rect(5, 56, W - 10, 42, Color("#faeac8"))
	_label(effect[0], 160, 77, 19, INK, CENTER, 286)
	_rect(5, 98, W - 10, 1, Color("#dfc597"))
	_label("현재", 164, 116, 16, MID, CENTER)
	_label("1점 투자 후", 260, 116, 16, GAIN, CENTER)
	_rect(20, 130, W - 40, 2, Color("#e9d4b0"))
	for i in values.size():
		var y := 151 + i * 35
		_label(values[i][0], 21, y, 20, INK, HORIZONTAL_ALIGNMENT_LEFT, 103)
		_label(values[i][1], 164, y, 21, INK, CENTER, 74)
		_arrow(212, y)
		var tint := INK if values[i][1] == values[i][2] else GAIN
		_label(values[i][2], 260, y, 21, tint, CENTER, 76)
	if effect[1] != "":
		_rect(20, h - 44, W - 40, 2, Color("#e9d4b0"))
		_label(effect[1], 160, h - 25, 16, MID, CENTER, 288)
	for k in 5:
		_rect(W - 1 + k * 2, offset_y - 12 + k * 2, 2, 24 - k * 4, INK)
		_rect(W - 5 + k * 2, offset_y - 9 + k * 2, 2, 18 - k * 4, TRIM)
		_rect(W - 7 + k * 2, offset_y - 8 + k * 2, 2, 16 - k * 4, IVORY)
