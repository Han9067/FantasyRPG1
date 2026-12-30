extends "res://scripts/companion_art.gd"

signal confirmed

const Profiles := preload("res://scripts/companion_profiles.gd")
const COIN := preload("res://resource/UI/silver_coin.png")
const OUTCOMES := {"victory":"토벌 성공", "defeat":"토벌 실패", "retreat":"철수"}
const HUES := [Color("#bd5332"), Color("#427aab"), Color("#43855a")]
const DARKS := [Color("#933d24"), Color("#29557c"), Color("#256440")]
const LITES := [Color("#ee9360"), Color("#87b6d6"), Color("#97c678")]
const MEDALS := [Color("#f3be48"), Color("#c8d1d8"), Color("#d5955f")]
const RIMS := [Color("#855120"), Color("#565b69"), Color("#8b4b21")]
const ROW_HEIGHT := 46
const ICONS := [
	["............###","...........#ww#","..........#wwu#",".........#wwu#.","........#wwu#..",".......#wwu#...","...#..#wwu#....","..#o##wwu#.....","...#oowu#......","....#oo#.......","...#g#oo#......","..#g#.#o#......",".#g#...#.......","#oo#...........","###............"],
	["......###......","...###owo###...","###oowwwwwoo###","#wouuuwuuuuuow#","#ouuuuwwuuuuuo#","#ouuuuwwuuuuuo#","#ouuuuwwuuuuuo#","#ouuuuwwuuuuuo#","#ouuuuwwuuuuuo#",".#ouuuwwuuuuo#.",".#ouuuwwuuuuo#.","..#ouuwwuuuo#..","...##owwwo##...",".....##o##.....",".......#......."],
	["...###...###...","..#uwu#.#uuu#..",".#uwwwu#uuuuu#.","#uuuwuuuuuuggu#","#uuuuuuuuuuggu#","#uuuuuuuuugggu#",".#uuuuuuugggu#.","..#uuuuugggu#..","...#uuugggu#...","....#uuugu#....",".....#uuu#.....","......#u#......",".......#......."]
]

var rows: Array
var portraits := {}
var selection: Panel
var selected_index := -1
var detail_face: Profiles.Preview
var missing_face: Label
var detail_meter: Control
var values := {}
var descriptions: Array[Label] = []
var points: Array[Label] = []


# The finished battle owns the amounts and ranks. Opening this panel or
# changing the selected adventurer never touches the wallets or guild stock.
func setup(result: Dictionary) -> void:
	name = "RaidResult"
	custom_minimum_size = Vector2(1216, 744)
	texture_filter = TEXTURE_FILTER_NEAREST
	rows = result.rows
	var initial := 0
	for i in rows.size():
		var id: String = rows[i].id
		var me := id == "player"
		var npc := {} if me else Game.social.person(id)
		var gear: Dictionary = npc.get("equipment", {})
		if me:
			initial = i
			for slot in ["left", "right"]:
				gear[slot] = Game.item_at_slot(slot).get("type", "")
		var weapon := Game.CombatStyle.loadout(gear, Game.data.items)
		portraits[id] = {"me":me, "npc":npc, "known":not npc.is_empty(),
			"weapon":Game.CombatStyle.WEAPONS.get(weapon, "맨손" if me or not npc.is_empty() else "-")}
	_header(result)
	_ranking(initial)
	_footer(result)
	_build_detail()
	_select(initial)


func _time(seconds: int) -> String:
	return "%02d:%02d" % [floori(seconds / 60.0), seconds % 60]


func _header(result: Dictionary) -> void:
	var top := _panel(self, 0, 0, 1216, 64, PALE, TRIM)
	ui._texture_rect(top, ui.PLACE_ICONS.guild, Vector2(32, 32)).position = Vector2(21, 16)
	_text(top, 70, 0, 182, 64, "죽음의 기사", 30, DARK)
	_tag(top, 247, 13, 114, OUTCOMES[result.outcome], result.outcome == "victory")
	_line(top, 496, 15, 2, 34)
	_text(top, 541, 0, 132, 64, "전투 시간", 22, SUB)
	_text(top, 664, 0, 129, 64, _time(result.seconds), 27, DARK)
	_line(top, 803, 16, 2, 32)
	_text(top, 849, 0, 82, 64, "참여", 22, SUB)
	_text(top, 914, 0, 80, 64, "%d명" % rows.size(), 26, DARK)
	_line(top, 1009, 16, 2, 32)
	var alive := rows.filter(func(row): return not row.down).size()
	_text(top, 1050, 0, 78, 64, "생존", 22, SUB)
	_text(top, 1117, 0, 85, 64, "%d명" % alive, 26, GREEN if alive else RUST)


func _meter(parent: Control, x: int, y: int, w: int, h: int, row: Dictionary = {}, limit := 0) -> Control:
	var meter := Control.new()
	_place(parent, meter, x, y, w, h)
	meter.draw.connect(func():
		meter.draw_rect(Rect2(0, 0, w, h), TRIM)
		meter.draw_rect(Rect2(1, 1, w - 2, h - 2), Color("#e8d3ac"))
		var edge := 1
		var summed := 0
		# The large meter follows selection, the small meters belong to fixed rows.
		var source: Dictionary = rows[selected_index] if row.is_empty() else row
		var maximum: int = source.total if row.is_empty() else limit
		var parts := [source.attack, source.defense, source.protection]
		for i in parts.size():
			summed += parts[i]
			var end := 1 + roundi((w - 2) * float(summed) / maxi(1, maximum))
			if end > edge:
				meter.draw_rect(Rect2(edge, 1, end - edge, h - 2), DARKS[i])
				meter.draw_rect(Rect2(edge, 1, end - edge, h - 4), HUES[i])
				meter.draw_rect(Rect2(edge, 1, end - edge, 2), LITES[i])
				edge = end
	)
	return meter


func _ranking(initial: int) -> void:
	var board := _panel(self, 0, 78, 735, 598, PAPER, ui.DARK_BROWN)
	var head := ColorRect.new()
	head.color = Color("#805338")
	_place(board, head, 2, 2, 731, 41)
	for column in [[0,66,"순위"],[74,188,"모험가"],[255,106,"무기"],[359,256,"레이드 공헌도"],[608,112,"상태"]]:
		_text(board, column[0], 1, column[1], 40, column[2], 21, LIGHT, CENTER)
	# Twelve rows fit exactly. Old saves can have a larger roster.
	var scroll := ScrollContainer.new()
	_place(board, scroll, 2, 43, 731, 553)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := Control.new()
	list.custom_minimum_size = Vector2(700, rows.size() * ROW_HEIGHT)
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(list)
	selection = _panel(list, 0, 0, 731, ROW_HEIGHT, GOLD, BRASS)
	selection.set_anchors_and_offsets_preset(PRESET_TOP_WIDE, PRESET_MODE_KEEP_HEIGHT)
	for i in rows.size():
		var row: Dictionary = rows[i]
		var y := ROW_HEIGHT * i
		var portrait: Dictionary = portraits[row.id]
		var medal: bool = row.rank <= 3 and row.total > 0
		if i > 0:
			_line(list, 9, y, 693, 1)
		if medal:
			_panel(list, 15, y + 7, 32, 32, MEDALS[row.rank - 1], RIMS[row.rank - 1])
		_text(list, 3, y, 56, 45, str(row.rank), 22, DARK if medal else SUB, CENTER)
		Profiles.avatar(list, portrait, 62, y, 45, 45, 1)
		_text(list, 115, y, 88 if portrait.me else 137, 45, row.name, 22, GREEN if portrait.me else DARK)
		if portrait.me:
			var badge := _panel(list, 205, y + 9, 37, 27, Color("#e5f0d2"), Color("#60865a"))
			_text(badge, 0, -1, 37, 27, "나", 18, GREEN, CENTER)
		_text(list, 250, y, 111, 45, portrait.weapon, 20, SUB, CENTER)
		_meter(list, 376, y + 15, 179, 15, row, rows[0].total)
		_text(list, 555, y, 55, 45, str(row.total), 23, DARK, RIGHT)
		_text(list, 614, y, 96, 45, "전투 불능" if row.down else "생존", 19, RUST if row.down else GREEN, CENTER)
		var hit := _target(list, Rect2(0, y, 731, ROW_HEIGHT), _select.bind(i), row.name)
		if row.name.length() > (4 if portrait.me else 6):
			hit.tooltip_text = row.name
		hit.name = "RaidRow%d" % i
		hit.anchor_right = 1.0
		hit.offset_right = 0
	if initial >= 12:
		scroll.set_deferred("scroll_vertical", (initial - 11) * ROW_HEIGHT)


func _icon(parent: Control, y: int, index: int) -> void:
	var icon := Control.new()
	_place(parent, icon, 24, y, 32, 32)
	var palette := {"#":DARKS[index], "o":Color("#e6af41"), "g":DARKS[index], "w":Color("#fff6cd"), "u":HUES[index]}
	icon.draw.connect(func():
		for j in ICONS[index].size():
			var line: String = ICONS[index][j]
			for x in line.length():
				if palette.has(line[x]):
					icon.draw_rect(Rect2(x * 2, j * 2, 2, 2), palette[line[x]])
	)


# Build once per result popup. Selecting another row updates only the text,
# portrait and chart. No controls are detached or queued for later deletion.
func _build_detail() -> void:
	var detail := _panel(self, 750, 78, 466, 598, PAPER, ui.DARK_BROWN)
	var pic := _panel(detail, 19, 19, 141, 141, PALE, TRIM)
	detail_face = Profiles.Preview.new()
	detail_face.fixed_zoom = 3
	_place(pic, detail_face, 0, 0, 141, 141)
	detail_face.set_process(false)
	missing_face = _text(pic, 0, 0, 141, 141, "?", 32, Color("#755034"), CENTER)
	values.name = _text(detail, 181, 19, 176, 46, "", 28, DARK)
	values.rank = _text(detail, 358, 19, 85, 46, "", 26, BRASS, RIGHT)
	values.weapon = _text(detail, 182, 65, 115, 36, "", 21, SUB)
	values.time = _text(detail, 290, 65, 153, 36, "", 20, SUB, RIGHT)
	_line(detail, 182, 107, 260, 2)
	_text(detail, 181, 115, 165, 48, "레이드 공헌도", 22, DARK)
	values.total = _text(detail, 337, 114, 106, 48, "", 30, GREEN, RIGHT)
	detail_meter = _meter(detail, 20, 178, 426, 19)
	var titles := ["공격", "방어", "보호"]
	for i in titles.size():
		var y := 204 + i * 64
		_icon(detail, y + 17, i)
		_text(detail, 71, y, 76, 64, titles[i], 24, DARKS[i])
		descriptions.append(_text(detail, 136, y, 232, 64, "", 20, SUB))
		points.append(_text(detail, 358, y, 84, 64, "", 24, DARKS[i], RIGHT))
		if i < 2:
			_line(detail, 22, y + 63, 422, 1)
	var cash := _panel(detail, 19, 408, 428, 170, Color("#f9e9c9"), TRIM)
	values.base = _amount(cash, 8, "기본 보상")
	values.extra = _amount(cash, 56, "전리품 정산금")
	_line(cash, 18, 105, 392, 2)
	values.paid = _amount(cash, 113, "총 수령액", true)


func _amount(parent: Control, y: int, title: String, total := false) -> Label:
	_text(parent, 20, y, 191, 46, title, 25 if total else 22, DARK if total else SUB)
	ui._texture_rect(parent, COIN, Vector2(26, 26)).position = Vector2(380, y + 10)
	return _text(parent, 208, y, 157, 46, "", 28 if total else 23, GREEN if total else DARK, RIGHT)


func _select(index: int) -> void:
	if selected_index == index:
		return
	selected_index = index
	selection.position.y = index * ROW_HEIGHT
	var row: Dictionary = rows[index]
	var portrait: Dictionary = portraits[row.id]
	detail_face.visible = portrait.me or portrait.known
	missing_face.visible = not detail_face.visible
	if portrait.me:
		detail_face.use_equipped_appearance()
		detail_face.queue_redraw()
	elif portrait.known:
		detail_face.use_npc(portrait.npc)
	values.name.text = row.name
	values.rank.text = "%d위" % row.rank
	values.weapon.text = portrait.weapon
	values.time.text = "참여 " + _time(row.seconds)
	values.total.text = "%d점" % row.total
	detail_meter.queue_redraw()
	descriptions[0].text = "보스에게 준 피해 %d" % row.damage
	descriptions[1].text = "일반 공격 표적 %d회" % row.guards
	descriptions[2].text = "도발로 아군 보호 %d회" % row.rescues
	points[0].text = "%d점" % row.attack
	points[1].text = "%d점" % row.defense
	points[2].text = "%d점" % row.protection
	values.base.text = ui._guild_number(row.base)
	values.extra.text = ui._guild_number(row.extra)
	values.paid.text = ui._guild_number(row.base + row.extra)


func _footer(result: Dictionary) -> void:
	var bar := _panel(self, 0, 688, 978, 56, PALE, TRIM)
	if result.outcome == "victory":
		_item(bar, 5, 1, 54, result.type)
		_text(bar, 63, 0, 230, 56, Game.data.items[result.type].name, 22, DARK)
		_line(bar, 294, 12, 2, 32)
		_text(bar, 305, 0, 210, 56, "판매가 %s" % ui._guild_number(result.price), 21, SUB, CENTER)
		_line(bar, 522, 12, 2, 32)
		_text(bar, 535, 0, 190, 56, "정산 총액 %s" % ui._guild_number(result.pool), 21, GREEN, CENTER)
		_line(bar, 735, 12, 2, 32)
		_text(bar, 747, 0, 218, 56, "길드에서 %d일간 판매" % Game.raid.Settlement.SALE_DAYS, 21, DARK, CENTER)
	else:
		_text(bar, 10, 0, 958, 56, "토벌에 성공해야 기본 보상과 전리품 정산금을 받습니다.", 23, SUB, CENTER)
	_button(self, 996, 688, 220, 56, "확인", confirmed.emit, "gold", 26).name = "RaidConfirm"
