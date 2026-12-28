extends Control

const GRADES := {"G": "#969696", "F": "#ffffff", "E": "#b5e870", "D": "#559bff",
	"C": "#bc7bff", "B": "#ffa64d", "A": "#ffe45c", "S": "#ff6666"}
const OPTION_TEXT := {
	"attack": "공격력 {value}",
	"defense": "방어력 {value}",
	"magicAttack": "마법 공격력 {value}",
	"magicDefense": "마법 방어력 {value}",
	"criticalChance": "치명타 확률 {value}%",
	"criticalRate": "치명타 피해 {value}%",
	"attackSpeed": "공격속도 {value}%",
	"movementSpeed": "이동속도 {value}",
	"hpFlat": "추가 HP {value}",
	"mpFlat": "추가 MP {value}",
	"spFlat": "추가 SP {value}",
	"hpPercent": "최대 HP {value}%",
	"mpPercent": "최대 MP {value}%",
	"spPercent": "최대 SP {value}%",
	"hpRegen": "HP 재생 {value}%",
	"mpRegen": "MP 재생 {value}%",
	"spRegen": "SP 재생 {value} SP/초",
	"killHp": "처치 시 HP 회복 {value}",
	"killMp": "처치 시 MP 회복 {value}",
	"killSp": "처치 시 SP 회복 {value}",
	"hitHp": "공격 적중 시 HP 회복 {value}",
	"hitMp": "공격 적중 시 MP 회복 {value}",
	"hitSp": "공격 적중 시 SP 회복 {value}",
	"runCost": "달리기 SP 소모 감소 {value}%",
	"attackCost": "공격 SP 소모 감소 {value}%",
	"skillCost": "스킬 SP 소모 감소 {value}%",
	"magicCost": "마법 MP 소모 감소 {value}%",
	"discovery": "발견력 {value}",
	"experience": "경험치 획득량 {value}%",
	"vit": "체력 향상 {value}",
	"end": "지구력 향상 {value}",
	"str": "근력 향상 {value}",
	"agi": "민첩 향상 {value}",
	"for": "기력 향상 {value}",
	"int": "지성 향상 {value}",
	"cha": "매력 향상 {value}",
	"luk": "행운 향상 {value}",
}

const FONT := preload("res://assets/fonts/game_font.tres")
const COIN := preload("res://resource/UI/silver_coin.png")
const IVORY := Color("#fff8e7") # Shared with the field loot list.
const PAPER := Color("#fff3d8")
const INK := Color("#432b20")
const TRIM := Color("#ba8c52")
const WIDTH := 380
const HEADER := 96
const PAD := 27
const RIGHT := WIDTH - PAD
const RULE_WIDTH := 2
const ROW_HEIGHT := 32
const LINE_HEIGHT := 30
const FALLBACKS := {
	"health": "붉은 약액을 담은 작은 병.\n가벼운 상처를 치료한다.",
	"iron_ore": "검붉은 철이 섞인 광석.\n용광로에서 녹여 철을 얻는다.",
	"footman_sword": "보병이 한 손에 들고 방패와\n함께 쓰는 검.",
}

# Sheet entries can have a compact sign, whitespace after a sign or a unit suffix.
static var stat_pattern := RegEx.create_from_string(r"^(.+?)\s*([+-]?)\s*(\d+(?:\.\d+)?)(%| SP/초)?$")
var title: String
var kind: String
var grade: String
var unit_weight: String
var rows: Array[Array] = []
var durability: int
var maximum: int
var description: PackedStringArray
var price: String
var caption: String
var market_detail: String
var market_count: String


func _ready() -> void:
	top_level = true
	z_index = 100
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hide()


func describe(item: Dictionary, merchant: String, stock: bool) -> void:
	var info: Dictionary = Game.data.items[item.type]
	title = info.name
	kind = info.get("weaponClass", info.get("equipmentClass", info.get("itemClass", "기타")))
	grade = info.get("grade", "G")
	unit_weight = "%.1fkg" % float(info.weight) if info.has("weight") else ""
	_build_rows(info, item)
	maximum = int(info.get("maxDurability", 0)) if info.get("category") == "equipment" else 0
	durability = clampi(int(item.get("durability", maximum)), 0, maximum)
	var prose := str(info.get("description", "")).strip_edges()
	if prose in ["", "없음", "0"] or prose.replace(" ", "") == title.replace(" ", ""):
		prose = FALLBACKS.get(item.type, "")
	if Game.is_pending_skillbook(info):
		prose = Game.BOOK_PENDING_MESSAGE
	description = _wrap(prose)
	_quote(info, item, merchant, stock)
	var height := HEADER + 78 + description.size() * LINE_HEIGHT
	if not rows.is_empty():
		height += rows.size() * ROW_HEIGHT + 22
	if maximum > 0:
		height += 47
	if not market_detail.is_empty():
		height += LINE_HEIGHT
	size = Vector2(WIDTH, height)
	queue_redraw()
	show()


func _build_rows(info: Dictionary, item: Dictionary) -> void:
	rows.clear()
	var cost := ""
	for part in str(info.get("effect", "")).replace("\n", ",").split(",", false):
		var pair := _stat(part)
		if pair.is_empty():
			continue
		match pair[0].replace(" ", ""):
			"SP소모":
				cost = pair[1]
			"MP", "최대MP":
				rows.append(["최대 MP", pair[1]])
			"MP재생":
				rows.append(["MP 재생", pair[1] + "/초"])
			"달리기SP소모":
				var reduction: bool = pair[1].begins_with("-")
				rows.append(["달리기 SP 소모 감소" if reduction else "달리기 SP 소모 증가", pair[1].trim_prefix("-")])
			_:
				rows.append(pair)
	var seconds := float(info.get("attackInterval", 0))
	if seconds > 0:
		rows.append(["공격 간격", "%s초" % str(seconds)])
	if not cost.is_empty():
		rows.append(["SP 소모", cost])
	for option: Dictionary in item.get("options", []):
		if OPTION_TEXT.has(option.get("id", "")) and option.has("value"):
			rows.append(_stat(OPTION_TEXT[option.id].format(option)))
	for part in str(info.get("requirement", "")).replace("\n", ",").split(",", false):
		var pair := _stat(part)
		if not pair.is_empty():
			rows.append(["필요 " + pair[0], pair[1]])


func _stat(raw: String) -> Array:
	var entry := raw.strip_edges()
	if entry in ["", "0", "없음"]:
		return []
	var parsed := stat_pattern.search(entry)
	if not parsed:
		return [entry, ""] # Non-numeric effects such as learning a skill.
	var amount := parsed.get_string(3).to_float()
	if parsed.get_string(2) == "-":
		amount = -amount
	return [parsed.get_string(1).strip_edges(), str(floori(amount)) + parsed.get_string(4)]


func _quote(info: Dictionary, item: Dictionary, merchant: String, stock: bool) -> void:
	var quantity := int(item.get("quantity", 1))
	var amount := int(info.get("price", 0)) * quantity
	caption = ""
	market_detail = ""
	market_count = ""
	if not merchant.is_empty():
		caption = "구매가" if stock else "판매가"
	if merchant == "market" and Game.is_trade_good(item.type):
		amount = Game.market_unit_price(item.type, stock)
		market_detail = "(기본 가격 : %s)" % _number(int(info.price))
		market_count = "%s %d개" % ["재고" if stock else "보유", quantity]
	else:
		if not stock and not merchant.is_empty():
			amount = Game.sale_price(merchant, item)
		if quantity > 1:
			caption = ("%s %d개 합계" % [caption, quantity]).strip_edges()
	price = _number(amount)


func _number(value: int) -> String:
	var digits := str(value)
	for pos in range(digits.length() - 3, 0, -3):
		digits = digits.insert(pos, ",")
	return digits


func place(pointer: Vector2) -> void:
	var bounds := get_viewport_rect().size
	var at := pointer + Vector2(14, 14)
	if at.x + size.x > bounds.x - 8:
		at.x = pointer.x - size.x - 14
	if at.y + size.y > bounds.y - 8:
		at.y = pointer.y - size.y - 14
	global_position = at.clamp(Vector2(8, 8), (bounds - size - Vector2(8, 8)).max(Vector2(8, 8))).round()


func _width(value: String, px: int) -> int:
	return ceili(FONT.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)


func _wrap(prose: String) -> PackedStringArray:
	var lines := PackedStringArray()
	for paragraph in prose.split("\n", false):
		var line := ""
		for word in paragraph.split(" ", false):
			var candidate := word if line.is_empty() else line + " " + word
			if _width(candidate, 21) <= RIGHT - PAD:
				line = candidate
				continue
			if not line.is_empty():
				lines.append(line)
			line = word
			# Keep an unbroken word from drawing through the frame.
			while _width(line, 21) > RIGHT - PAD:
				var cut := 1
				while _width(line.left(cut + 1), 21) <= RIGHT - PAD:
					cut += 1
				lines.append(line.left(cut))
				line = line.substr(cut)
		if not line.is_empty():
			lines.append(line.strip_edges())
	return lines


func _label(value: String, x: int, y: int, px: int, color := INK, align := HORIZONTAL_ALIGNMENT_LEFT, limit := RIGHT - PAD) -> void:
	while px > 14 and _width(value, px) > limit:
		px -= 1
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= _width(value, px)
	elif align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= roundi(_width(value, px) * 0.5)
	var baseline := roundf(y + FONT.get_ascent(px) - FONT.get_height(px) / 2)
	draw_string(FONT, Vector2(x, baseline), value, HORIZONTAL_ALIGNMENT_LEFT, limit, px, color)


func _rect(x: int, y: int, w: int, h: int, color: Color) -> void:
	draw_rect(Rect2(x, y, w, h), color)


func _panel(x: int, y: int, w: int, h: int, color: Color, cut: int) -> void:
	_rect(x + cut, y, w - cut * 2, h, color)
	_rect(x, y + cut, w, h - cut * 2, color)
	if cut > 3:
		_rect(x + 3, y + 3, w - 6, h - 6, color)


func _corner(x: int, y: int, dx: int, dy: int) -> void:
	_rect(x + mini(0, dx * 11), y, 13, 2, TRIM)
	_rect(x, y + mini(0, dy * 11), 2, 13, TRIM)
	_rect(x + dx * 5 - 1, y + dy * 5 - 1, 4, 4, TRIM)


func _separator(y: int) -> void:
	_rect(24, y, 156, RULE_WIDTH, TRIM)
	_rect(200, y, 156, RULE_WIDTH, TRIM)
	_rect(175, y - 1, 4, 4, TRIM)
	_rect(201, y - 1, 4, 4, TRIM)
	_rect(188, y - 1, 4, 4, TRIM)
	_rect(186, y, 8, 2, TRIM)
	_rect(189, y - 3, 2, 8, TRIM)


func _draw_frame(h: int) -> void:
	_panel(5, 7, WIDTH, h, Color("#110b0866"), 8)
	_panel(0, 0, WIDTH, h, Color("#3e2618"), 7)
	_panel(3, 3, WIDTH - 6, h - 6, TRIM, 5)
	_panel(5, 5, WIDTH - 10, h - 10, PAPER, 3)
	_panel(5, 5, WIDTH - 10, 88, Color("#4b3022"), 3)
	_rect(5, 85, WIDTH - 10, 9, Color("#4b3022"))
	_rect(5, 93, WIDTH - 10, RULE_WIDTH, TRIM)
	_corner(11, 11, 1, 1)
	_corner(WIDTH - 13, 11, -1, 1)
	_corner(11, h - 13, 1, -1)
	_corner(WIDTH - 13, h - 13, -1, -1)
	_label(title, 190, 32, 30, Color("#fff8e9"), HORIZONTAL_ALIGNMENT_CENTER)
	var detail := kind if unit_weight.is_empty() else "%s  |  %s" % [kind, unit_weight]
	var group_x := roundi(190.0 - (_width(detail, 21) + 39) * 0.5)
	_panel(group_x, 58, 28, 26, Color("#f4cf85"), 3)
	_label(grade, group_x + 14, 71, 20, INK, HORIZONTAL_ALIGNMENT_CENTER)
	_label(detail, group_x + 39, 71, 21, Color("#f6deaf"))


func _draw() -> void:
	var h := int(size.y)
	_draw_frame(h)
	var y := HEADER
	if not rows.is_empty():
		y += 12
		for row in rows:
			var space := RIGHT - PAD - (_width(row[1], 22) + 12 if row[1] else 0)
			_label(row[0], PAD, y + 16, 22, INK, HORIZONTAL_ALIGNMENT_LEFT, space)
			_label(row[1], RIGHT, y + 16, 22, INK, HORIZONTAL_ALIGNMENT_RIGHT)
			y += ROW_HEIGHT
		y += 10
	if maximum > 0:
		_label("내구도", PAD, y + 15, 22)
		_rect(109, y + 9, 108, 12, Color("#956f45"))
		_rect(111, y + 11, 104, 8, Color("#dbc295"))
		_rect(111, y + 11, roundi(104.0 * durability / maximum), 8, Color("#85602c"))
		_label("%d / %d" % [durability, maximum], RIGHT, y + 15, 22, INK, HORIZONTAL_ALIGNMENT_RIGHT, 128)
		y += 47
	if (maximum > 0 or not rows.is_empty()) and not description.is_empty():
		_separator(y)
	y += 15
	for line in description:
		_label(line, PAD, y + 15, 21, Color("#744d2d"))
		y += LINE_HEIGHT
	if not market_detail.is_empty():
		_label(market_count, PAD, h - 65, 20)
		_label(market_detail, RIGHT, h - 65, 20, Color("#744d2d"), HORIZONTAL_ALIGNMENT_RIGHT, RIGHT - PAD - _width(market_count, 20) - 8)
	if not caption.is_empty():
		_label(caption, PAD, h - 33, 20)
	var price_x := RIGHT - _width(price, 24)
	draw_texture_rect(COIN, Rect2(price_x - 38, h - 47, 28, 28), false)
	_label(price, RIGHT, h - 33, 24, INK, HORIZONTAL_ALIGNMENT_RIGHT)
