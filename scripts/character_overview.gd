extends Control

# One disposable view for the selected adventurer. The parent owns all drafts.
signal adjust(key: String, direction: int)
signal reset_requested
signal confirm_requested

const Profiles := preload("res://scripts/companion_profiles.gd")
const GREEN := Color("#215738")
const RULE := Color("#b4986e")
const RIGHT := HORIZONTAL_ALIGNMENT_RIGHT
var ui: Control
var profile: Dictionary
var offer: Dictionary
var draft: Dictionary
var applied: Dictionary


func setup(adventure: Control, member: Dictionary, quote: Dictionary, pending: Dictionary, confirmed: Dictionary) -> void:
	ui = adventure
	profile = member
	offer = quote
	draft = pending
	applied = confirmed
	custom_minimum_size = Vector2(1348, 681)
	_identity()
	_statistics()
	_growth()
	_attributes()
	_footer()


func _panel(title: String, rect: Rect2) -> Panel:
	var panel := Panel.new()
	panel.name = title
	panel.add_theme_stylebox_override("panel", ui._skin("paper_frame", 10, 0))
	add_child(panel)
	panel.position = rect.position
	panel.size = rect.size
	return panel


func _text(parent: Control, rect: Rect2, value: String, pixels: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, hint := "") -> Label:
	var label: Label = ui._label(parent, value, pixels, color)
	label.position = rect.position
	label.clip_text = true
	label.size = rect.size
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var font := label.get_theme_font("font")
	while pixels > 19 and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > rect.size.x:
		pixels -= 1
	label.add_theme_font_size_override("font_size", pixels)
	if font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > rect.size.x:
		hint = value + ("\n" + hint if not hint.is_empty() else "")
	if not hint.is_empty():
		label.mouse_filter = Control.MOUSE_FILTER_STOP
		label.tooltip_text = hint
	return label


func _block(parent: Control, rect: Rect2, color: Color) -> void:
	var fill := ColorRect.new()
	fill.color = color
	fill.position = rect.position
	fill.size = rect.size
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(fill)


func _highlight(row: Control) -> void:
	_block(row, Rect2(-5, 1, row.size.x + 10, row.size.y - 6), Color("#fff1bf"))
	_block(row, Rect2(-5, 1, 4, row.size.y - 6), Color("#977134"))


func _change(parent: Control, rect: Rect2, before: String, after: String, hint := "") -> void:
	var width := (rect.size.x - 28) * 0.5
	var arrow := rect.position.x + width + 5
	var mid := rect.get_center().y
	_text(parent, Rect2(rect.position.x, rect.position.y, width, rect.size.y), before, 28, ui.MUTED, RIGHT, hint)
	_block(parent, Rect2(arrow, mid - 2, 14, 4), GREEN)
	for i in 4:
		_block(parent, Rect2(arrow + 6 + 3 * i, mid - 10 + 3 * i, 3, 20 - 6 * i), GREEN)
	_text(parent, Rect2(arrow + 22, rect.position.y, width, rect.size.y), after, 29, GREEN, HORIZONTAL_ALIGNMENT_LEFT, hint)


func _line(parent: Control, rect: Rect2) -> Control:
	var row := Control.new()
	parent.add_child(row)
	row.position = rect.position
	row.size = rect.size
	_block(row, Rect2(0, rect.size.y - 3, rect.size.x, 2), RULE)
	return row


func _metric(panel: Control, rect: Rect2, title: String, value: String, before := "", hint := "", accent := false) -> void:
	var row := _line(panel, rect)
	var compare := not before.is_empty() and before != value
	if compare:
		_highlight(row)
	var caption_width: float = ceilf(ui.FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x) + 10
	_text(row, Rect2(3, 0, caption_width, rect.size.y - 5), title, 26, ui.INK if compare else ui.MUTED)
	var slot := Rect2(caption_width + 4, 0, rect.size.x - caption_width - 7, rect.size.y - 5)
	if compare:
		_change(row, slot, before, value, hint)
	else:
		_text(row, slot, value, 29, GREEN if accent else ui.INK, RIGHT, hint)


func _identity() -> void:
	var panel := _panel("Identity", Rect2(0, 0, 1348, 146))
	Profiles.avatar(panel, profile, 3, 4, 168, 135, 3)
	var actor: Dictionary = Game.player if profile.me else profile.npc
	var sex: String = ("여" if str(actor.appearance.gender) in ["1", "female"] else "남") if profile.me else actor.gender
	var rank: String = profile.adventurerRank + "등급" if not profile.me or Guild.rank_index() >= 0 else "미가입"
	var cells := [
		["이름", profile.name], ["나이", "%d세" % profile.age], ["성별", sex + "성"],
		["호칭", actor.get("title", "없음")] if profile.me else ["성격", profile.personality],
		["신분", actor.get("status", "평민")], ["모험가 등급", rank],
		["명성", ui._guild_number(actor.get("fame", 0))], ["소지금", ui._guild_number(Game.loot.wallet(profile.id)) + " 실링"]
	]
	var old: Dictionary = profile.combat
	var stats: Dictionary = offer.combat
	if profile.me:
		if stats.actionPoints != old.actionPoints:
			cells.append(["최대 행동력", str(stats.actionPoints), str(old.actionPoints)])
		else:
			cells.append(["행동력", "%d / %d" % [actor.actionPoints, stats.actionPoints]])
	else:
		cells.append(["소지 한도", "%.1fkg" % stats.capacityKg, "%.1fkg" % old.capacityKg])
	for i in cells.size():
		var value: Array = cells[i]
		_metric(panel, Rect2(161 + 289 * (i % 3), 6 + 44 * floori(i / 3.0), 267, 44),
				value[0], str(value[1]), value[2] if value.size() > 2 else "")
	var band := Panel.new()
	band.name = "CombatProfile"
	panel.add_child(band)
	band.position = Vector2(1021, 13)
	band.size = Vector2(310, 120)
	band.add_theme_stylebox_override("panel", ui._style(Color("#f8e6bd"), Color("#b08950"), 0, 2))
	_block(band, Rect2(16, 59, 278, 2), Color("#cfac6d"))
	_text(band, Rect2(14, 1, 146, 57), "전투 성향", 22, ui.MUTED)
	_text(band, Rect2(161, 1, 135, 57), Game.CombatStyle.style_name(actor), 25, GREEN, RIGHT)
	_text(band, Rect2(14, 60, 146, 57), "선호하는 무기", 22, ui.MUTED)
	_text(band, Rect2(161, 60, 135, 57), Game.CombatStyle.weapon_name(actor), 25, GREEN, RIGHT)


func _values(stats: Dictionary) -> Array:
	return [
		str(stats.hp), "%d%%" % stats.criticalRate, str(stats.sp), "%d%%" % stats.criticalChance,
		str(stats.mp), "%d px/s" % stats.walkSpeed, Game.attack_text(stats), str(floori(stats.discovery)),
		str(floori(stats.defense)), "%d/초" % stats.naturalRegen, str(floori(stats.magicAttack)),
		"%d / %d MP/초" % [stats.mpRegen, stats.mpRegen + stats.naturalRegen],
		str(floori(stats.magicDefense)), "%d SP/초" % stats.spRecoveryPerSecond,
		str(stats.mpFlat), "%d SP/초" % stats.runSpCost
	]


func _statistics() -> void:
	var panel := _panel("Combat", Rect2(0, 159, 696, 428))
	var stats: Dictionary = profile.combat
	var highest := Game.group_discovery(ui.field if ui.path == "field" else null)
	var hints := {
		1:"치명타가 발생했을 때의 총 피해 배율입니다. 최대 250%",
		2:"탈진 해제, %d SP" % floori(stats.spExhaustionThreshold),
		3:"직접 타격마다 판정합니다. 최대 30%",
		7:"출전 모험가 중 가장 높은 발견력을 적용합니다.\n파티 발견력 %d · 드랍 확률 증가율 %+.1f%%" % [highest, Game.discovery_bonus(highest)],
		11:"초당 MP 회복량 (전투 중 / 비전투)\n" + ("포만감이 있으면 마지막 전투 4초 후 자연 회복이 추가됩니다." if profile.me else "동료에게는 포만감 불이익이 없습니다."),
		14:"착용 장비로 증가한 최대 MP입니다.",
		15:"장비 보정 %s%%, 포만감 보정 +%d%%\n기본 12 SP/초에 두 보정을 차례로 곱한 뒤 반올림합니다." % [str(stats.runSpPercent), Game.satiety_status().run if profile.me else 0]
	}
	var titles := ["HP", "치명타 피해", "SP", "치명타 확률", "MP", "이동속도", "공격력", "발견력",
			"방어력", "HP 재생", "마법 공격력", "MP 재생", "마법 방어력", "SP 재생", "장비 MP", "달리기 소모"]
	var old := _values(stats)
	var values := _values(offer.combat)
	for i in values.size():
		var title: String = titles[i]
		var before: String = old[i] if old[i] != values[i] else ""
		if i in [0, 2, 4]:
			if before.is_empty():
				values[i] = "%d / %s" % [profile.current[i >> 1], values[i]]
			else:
				title = "최대 " + title
		var meter_grew := (i == 0 and applied.has("vit")) or (i == 2 and applied.has("end")) or (i == 4 and applied.has("for"))
		_metric(panel, Rect2(17 + (i % 2) * 345, 12 + (i >> 1) * 50, 317, 50),
				title, values[i], before, hints.get(i, ""), meter_grew)


func _growth() -> void:
	var panel := _panel("Experience", Rect2(709, 159, 286, 169))
	var preview := not draft.is_empty()
	_metric(panel, Rect2(15, 9, 256, 50), "레벨", str(offer.level), str(profile.level), "", not applied.is_empty())
	_metric(panel, Rect2(15, 59, 256, 50), "예상 잔여" if preview else "보유 경험치", ui._guild_number(offer.remaining), "", "", preview)
	_metric(panel, Rect2(15, 109, 256, 50), "다음 경험치", ui._guild_number(offer.next_cost))
	var resist := _panel("Resistance", Rect2(709, 340, 286, 247))
	var band: PanelContainer = ui._title_band(resist, "마법 저항", 43, 27, 4)
	band.position = Vector2(5, 5)
	band.size = Vector2(276, 43)
	var y := 53
	for element: String in Game.MAGIC_ELEMENTS:
		var value := Game.resistance(offer.combat, Game.MAGIC_ELEMENTS[element])
		_metric(resist, Rect2(15, y, 256, 46), element, "%d%%" % floori(value))
		y += 46


func _disabled(button: Button, inactive: bool) -> void:
	button.disabled = inactive
	button.mouse_default_cursor_shape = Control.CURSOR_ARROW if inactive else Control.CURSOR_POINTING_HAND
	button.add_theme_stylebox_override("disabled", ui._button_skin(ui.ButtonTone.MUTED_GRAY, ui.ButtonFace.DOWN, 4))
	button.add_theme_color_override("font_disabled_color", ui.INK)


func _point_button(row: Control, key: String, caption: String, increase: bool) -> void:
	var tone: int = ui.ButtonTone.SAGE if increase else ui.ButtonTone.ROSE
	var button: Button = ui._stat_button(row, "+" if increase else "-", tone, adjust.emit.bind(key, 1 if increase else -1))
	button.name = ("Add_" if increase else "Remove_") + key
	button.accessibility_name = caption + (" 증가" if increase else " 감소")
	button.position = Vector2(258 if increase else 200, 2)
	button.custom_minimum_size = Vector2(50, 40)
	button.add_theme_font_size_override("font_size", 27)
	button.size = button.custom_minimum_size
	_disabled(button, increase and offer.available == 0)
	button.tooltip_text = "%s %s1 선택, Ctrl 클릭으로 최대 10점" % [caption, "+" if increase else "-"]
	if key == "for":
		button.tooltip_text += "\n기본 기력 %d 이상에서 오러 스킬이 해금됩니다." % Game.AURA_REQUIREMENT
	elif key == "cha":
		if profile.me:
			button.tooltip_text += "\n길들이기 성공률과 대화 호감도에 반영됩니다."
			button.tooltip_text += "\n기본 매력 12 · 24 · 36에서 1 · 2 · 3마리까지 길들일 수 있습니다."
			button.tooltip_text += "\n현재 선택한 점수 반영 시 보유 한도 %d마리" % Game.Pets.capacity(offer.attributes.cha)
		else:
			button.tooltip_text += "\n동료의 매력은 아직 대화와 길들이기에 영향을 주지 않습니다."


func _attributes() -> void:
	var panel := _panel("Attributes", Rect2(1008, 159, 340, 428))
	for i in Game.data.attributes.size():
		var entry: Array = Game.data.attributes[i]
		var key: String = entry[0]
		var row := _line(panel, Rect2(16, 12 + i * 50, 308, 50))
		var amount: int = draft.get(key, 0)
		var value := int(offer.attributes[key])
		var extra := floori(offer.combat.accessoryBonuses.get(key, 0))
		var suffix := " (%+d)" % extra if extra else ""
		if amount:
			_highlight(row)
			var hint := "장신구 보정 %s" % suffix if extra else ""
			_change(row, Rect2(76, 0, 120, 45), str(value - amount), str(value), hint)
			_point_button(row, key, entry[1], false)
		else:
			_text(row, Rect2(78, 0, 114, 45), str(value) + suffix, 28, GREEN if applied.has(key) else ui.INK, RIGHT)
		_text(row, Rect2(2, 0, 75, 45), entry[1], 26, ui.INK if amount else ui.MUTED)
		_point_button(row, key, entry[1], true)


func _footer() -> void:
	var panel := _panel("Confirm", Rect2(0, 600, 1348, 81))
	var plate: PanelContainer = ui._title_band(panel, "", 57, 29)
	plate.position = Vector2(12, 12)
	plate.size = Vector2(142, 57)
	_text(panel, Rect2(18, 12, 130, 57), profile.name, 29, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	var available := "%d회 투자 가능" % offer.available
	var deficit: String = ui._guild_number(offer.next_cost - offer.remaining) if not offer.available else ""
	if not draft.is_empty():
		var points := 0
		for amount: int in draft.values():
			points += amount
		_text(panel, Rect2(181, 4, 160, 72), "%d회 선택" % points, 28, GREEN)
		_text(panel, Rect2(362, 4, 294, 72), "보유 경험치  " + ui._guild_number(offer.experience), 27, ui.INK)
		_text(panel, Rect2(673, 4, 290, 72), "사용 경험치  " + ui._guild_number(offer.spent), 27, Color("#853e24"))
	elif not applied.is_empty():
		var gains := PackedStringArray()
		for entry: Array in Game.data.attributes:
			if applied.has(entry[0]):
				gains.append("%s %d" % [entry[1], applied[entry[0]]])
		_text(panel, Rect2(179, 4, 492, 72), "Lv.%d 달성    %s 증가" % [offer.level, ", ".join(gains)], 26, GREEN)
		_text(panel, Rect2(687, 4, 276, 72), available if offer.available else "다음 레벨까지  " + deficit, 25, ui.MUTED)
	else:
		_text(panel, Rect2(179, 4, 218, 72), available if offer.available else "경험치 부족", 28, GREEN if offer.available else ui.MUTED)
		_text(panel, Rect2(410, 4, 552, 72), "+ 버튼으로 투자 결과를 미리 볼 수 있습니다." if offer.available else "다음 레벨까지 경험치 %s 필요" % deficit, 24, ui.MUTED)
	for i in 2:
		var button: Button = ui._button(panel, "투자 확정" if i else "선택 초기화",
				confirm_requested.emit if i else reset_requested.emit, i == 1)
		button.name = "ConfirmInvestment" if i else "ResetSelection"
		button.position = Vector2(977 + i * 185, 11)
		button.custom_minimum_size = Vector2(172, 59)
		button.add_theme_font_size_override("font_size", 28)
		button.size = button.custom_minimum_size
		_disabled(button, draft.is_empty())
