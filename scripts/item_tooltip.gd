extends PanelContainer

const GRADES := {"G": "#969696", "F": "#ffffff", "E": "#b5e870", "D": "#559bff",
	"C": "#bc7bff", "B": "#ffa64d", "A": "#ffe45c", "S": "#ff6666"}
const OPTION_TEXT := {
	"attack": "공격력 +{value}",
	"defense": "방어력 +{value}",
	"magicAttack": "마법 공격력 +{value}",
	"magicDefense": "마법 방어력 +{value}",
	"criticalChance": "치명타 확률 +{value}%",
	"criticalRate": "치명타 피해 +{value}%",
	"attackSpeed": "공격속도 +{value}%",
	"movementSpeed": "이동속도 +{value}",
	"hpFlat": "추가 HP +{value}",
	"mpFlat": "추가 MP +{value}",
	"spFlat": "추가 SP +{value}",
	"hpPercent": "최대 HP +{value}%",
	"mpPercent": "최대 MP +{value}%",
	"spPercent": "최대 SP +{value}%",
	"hpRegen": "HP 재생 +{value}%",
	"mpRegen": "MP 재생 +{value}%",
	"spRegen": "SP 재생 +{value} SP/초",
	"killHp": "처치 시 HP 회복 +{value}",
	"killMp": "처치 시 MP 회복 +{value}",
	"killSp": "처치 시 SP 회복 +{value}",
	"hitHp": "공격 적중 시 HP 회복 +{value}",
	"hitMp": "공격 적중 시 MP 회복 +{value}",
	"hitSp": "공격 적중 시 SP 회복 +{value}",
	"runCost": "달리기 SP 소모 감소 +{value}%",
	"attackCost": "공격 SP 소모 감소 +{value}%",
	"skillCost": "스킬 SP 소모 감소 +{value}%",
	"magicCost": "마법 MP 소모 감소 +{value}%",
	"discovery": "발견력 +{value}",
	"experience": "경험치 획득량 +{value}%",
	"vit": "체력 향상 +{value}",
	"end": "지구력 향상 +{value}",
	"str": "근력 향상 +{value}",
	"agi": "민첩 향상 +{value}",
	"for": "기력 향상 +{value}",
	"int": "지성 향상 +{value}",
	"cha": "매력 향상 +{value}",
	"luk": "행운 향상 +{value}",
}
# One logical pixel can disappear between samples when a 1920-wide view is downscaled.
const RULE_WIDTH := 2
const EDGE := Color("#49321d")
const IVORY := Color("#fff8e7")
const PARCHMENT := Color("#e3cca6")

var large := false
var rows := VBoxContainer.new()


func _ready() -> void:
	top_level = true
	z_index = 100
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	var border := StyleBoxFlat.new()
	border.bg_color = EDGE
	border.set_content_margin_all(2)
	add_theme_stylebox_override("panel", border)
	rows.add_theme_constant_override("separation", RULE_WIDTH)
	add_child(rows)
	resized.connect(func():
		if visible:
			place(get_global_mouse_position())
	)
	hide()


func describe(item: Dictionary, merchant: String, stock: bool) -> void:
	for row in rows.get_children():
		rows.remove_child(row)
		row.queue_free()
	var info: Dictionary = Game.data.items[item.type]
	_row("이름", info.name)
	_row("종류", info.get("weaponClass", info.get("equipmentClass", info.get("itemClass", "기타"))))
	_row("등급", info.get("grade", "G"))
	var effects := PackedStringArray()
	if info.get("effect", "") not in ["", "없음"]:
		effects.append(info.effect)
	for option: Dictionary in item.get("options", []):
		if OPTION_TEXT.has(option.get("id", "")) and option.has("value"):
			effects.append(OPTION_TEXT[option.id].format(option))
	if info.has("attackInterval"):
		effects.append("공격 간격 %s초" % str(info.attackInterval))
	_row("능력치", ", ".join(effects) if not effects.is_empty() else "없음")
	_row("제작 가치", str(int(info.get("craftValue", 0))))
	var maximum := int(info.get("maxDurability", 0))
	if info.get("category") == "equipment" and maximum > 0:
		_row("내구도", "%d / %d" % [item.get("durability", maximum), maximum])
	var quantity := int(item.get("quantity", 1))
	var price := int(info.get("price", 0)) * quantity
	var caption := "가격"
	var trade_good := merchant == "market" and Game.is_trade_good(item.type)
	if trade_good:
		_row("재고" if stock else "보유", "%d개" % quantity)
		caption = "구매가" if stock else "판매가"
		price = Game.market_unit_price(item.type, stock)
	elif stock:
		caption = "구매가"
	elif not merchant.is_empty():
		caption = "판매가"
		price = Game.sale_price(merchant, item)
	var quote := "%d 실링" % price
	if trade_good:
		quote += " (기본 가격 : %d)" % int(info.price)
	_row(caption, quote, trade_good)
	if str(info.get("requirement", "")) not in ["", "0", "없음"]:
		_row("착용 조건", str(info.requirement))
	reset_size()
	show()


func place(pointer: Vector2) -> void:
	var bounds := get_viewport_rect().size
	var at := pointer + Vector2(14, 14)
	if at.x + size.x > bounds.x - 8:
		at.x = pointer.x - size.x - 14
	if at.y + size.y > bounds.y - 8:
		at.y = pointer.y - size.y - 14
	global_position = at.clamp(Vector2(8, 8), (bounds - size - Vector2(8, 8)).max(Vector2(8, 8))).round()


func _row(title: String, value: String, single_line := false) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", RULE_WIDTH)
	rows.add_child(row)
	_cell(row, title, 144 if large else 96, PARCHMENT)
	var cell := _cell(row, value, 361 if large else 255, IVORY)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if single_line:
		cell.autowrap_mode = TextServer.AUTOWRAP_OFF


func _cell(row: HBoxContainer, text: String, width: int, paper: Color) -> Label:
	var label := Label.new()
	var style := StyleBoxFlat.new()
	style.bg_color = paper
	style.set_content_margin_all(9 if large else 6)
	label.add_theme_stylebox_override("normal", style)
	label.add_theme_color_override("font_color", EDGE)
	label.add_theme_font_size_override("font_size", 27 if large else 18)
	label.custom_minimum_size.x = width
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = text
	row.add_child(label)
	return label
