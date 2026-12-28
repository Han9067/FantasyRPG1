extends VBoxContainer

const Preview := preload("res://scripts/adventurer_preview.gd")
const FieldSkills := preload("res://scripts/field_skills.gd")
const WINDOW_SIZE := Vector2i(1250, 794)
const CAPTION_SIZE := 27
const VALUE_SIZE := 30
const BUTTON_HEIGHT := 59
const SKILL_COLUMNS := 4
const SKILL_CARD_SIZE := Vector2(213, 103)
const COMPACT_CARD_HEIGHT := 91
const SKILL_GRID_GAP := 10
const TABS := ["정보", "패시브 스킬", "액티브 스킬", "특성"]
const PASSIVE_FILTERS := ["전체", "전투", "생활", "마법"]
const ACTIVE_FILTERS := ["전체", "일반", "무기", "마법"]

var card_frame := StyleBoxFlat.new()
var xp_track := StyleBoxFlat.new()
var xp_fill := StyleBoxFlat.new()
var ui: Control
var tabs: HBoxContainer
var page: VBoxContainer
var current_tab := 0
var filters := ["전체", "전체"]


func setup(adventure: Control) -> void:
	ui = adventure
	card_frame.bg_color = Color("#fff4dc")
	card_frame.border_color = Color("#69452e")
	card_frame.set_border_width_all(2)
	card_frame.set_corner_radius_all(5)
	card_frame.corner_detail = 1
	card_frame.anti_aliasing = false
	xp_track.bg_color = Color("#decaab")
	xp_fill.bg_color = Color("#497554")
	tabs = ui._row(self)
	for index in TABS.size():
		var tab: Button = ui._button(tabs, TABS[index], show_tab.bind(index))
		tab.theme_type_variation = "CreatorChoice"
		tab.custom_minimum_size.y = BUTTON_HEIGHT
		tab.toggle_mode = true
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.gui_input.connect(_tab_key.bind(index))
	show_tab(0)


func _tab_key(event: InputEvent, index: int) -> void:
	if event is InputEventKey and event.pressed and event.keycode in [KEY_LEFT, KEY_RIGHT]:
		var next := wrapi(index + (1 if event.keycode == KEY_RIGHT else -1), 0, TABS.size())
		tabs.get_child(index).accept_event()
		show_tab(next)
		tabs.get_child(next).grab_focus()


func show_tab(index: int) -> void:
	current_tab = index
	for i in tabs.get_child_count():
		tabs.get_child(i).set_pressed_no_signal(i == index)
	if is_instance_valid(page):
		remove_child(page)
		page.queue_free()
	page = ui._column(self)
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Reserve the unfiltered skill grid so changing tabs or filters keeps the window steady.
	var skill_count := maxi(Game.data.skills.size(), Game.player.activeSkills.size())
	var rows := ceili(float(skill_count) / SKILL_COLUMNS)
	var height := COMPACT_CARD_HEIGHT if rows > 5 else int(SKILL_CARD_SIZE.y)
	page.custom_minimum_size.y = rows * height + maxi(0, rows - 1) * SKILL_GRID_GAP
	match index:
		0: _overview(page)
		1, 2: _skills(index == 2)
		3:
			var traits: Variant = Game.player.get("traits", [])
			var names := ", ".join(traits) if traits is Array else str(traits)
			ui._label(ui._panel(page, 24), "보유한 특성이 없습니다." if names in ["", "0"] else names, 32, ui.INK, true)


func _lined_row(parent: Control) -> HBoxContainer:
	var cell := VBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_theme_constant_override("separation", 3)
	parent.add_child(cell)
	var row: HBoxContainer = ui._row(cell)
	row.add_theme_constant_override("separation", 9)
	var rule := ColorRect.new()
	rule.color = Color("#b99e76")
	rule.custom_minimum_size.y = 2
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(rule)
	return row


func _metric(parent: Control, title: String, value: Variant, hint := "") -> void:
	var row := _lined_row(parent)
	ui._label(row, title, CAPTION_SIZE, ui.MUTED)
	var number: Label = ui._label(row, str(value).trim_suffix(".0"), VALUE_SIZE)
	number.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if not hint.is_empty():
		number.mouse_filter = Control.MOUSE_FILTER_STOP
		number.tooltip_text = hint


func _magic_resistance(parent: VBoxContainer, stats: Dictionary) -> void:
	var stack: VBoxContainer = ui._panel(parent, 4)
	stack.get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_theme_constant_override("separation", 0)
	ui._title_band(stack, "마법 저항", 44, 28, 4)
	var inset := MarginContainer.new()
	stack.add_child(inset)
	for side in ["left", "right", "top", "bottom"]:
		inset.add_theme_constant_override("margin_" + side, 11 if side in ["left", "right"] else 8)
	var rows: VBoxContainer = ui._column(inset)
	rows.add_theme_constant_override("separation", 7)
	for element: String in Game.MAGIC_ELEMENTS:
		var row := _lined_row(rows)
		ui._label(row, element, 26, ui.MUTED)
		var value := Game.resistance(stats, Game.MAGIC_ELEMENTS[element])
		var number: Label = ui._label(row, "%d%%" % floori(value), 28, ui.INK)
		number.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _overview(body: VBoxContainer) -> void:
	var p := Game.player
	var summary: VBoxContainer = ui._panel(body, 12)
	var hero: HBoxContainer = ui._row(summary)
	var portrait := Preview.new()
	portrait.use_equipped_appearance()
	portrait.fixed_zoom = 3
	portrait.custom_minimum_size = Vector2(168, 123)
	hero.add_child(portrait)
	var identity := GridContainer.new()
	identity.columns = 3
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.add_theme_constant_override("h_separation", 33)
	hero.add_child(identity)
	_metric(identity, "이름", p.name)
	_metric(identity, "나이", "%d세" % p.age)
	_metric(identity, "성별", "여성" if str(p.appearance.gender) in ["1", "female"] else "남성")
	_metric(identity, "호칭", p.get("title", "없음"))
	_metric(identity, "신분", p.get("status", "평민"))
	_metric(identity, "모험가 등급", str(p.adventurerRank) + "등급" if Guild.rank_index() >= 0 else "미가입")
	_metric(identity, "명성", p.get("fame", 0))
	_metric(identity, "소지금", "%d 실링" % p.gold)
	_metric(identity, "행동력", "%d / %d" % [p.actionPoints, Game.stats().actionPoints])

	var columns: HBoxContainer = ui._row(body)
	var detail: VBoxContainer = ui._panel(columns, 15)
	detail.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pairs := GridContainer.new()
	pairs.columns = 2
	pairs.add_theme_constant_override("h_separation", 27)
	pairs.add_theme_constant_override("v_separation", 10)
	detail.add_child(pairs)
	var stats := Game.stats()
	var highest := Game.group_discovery(ui.field if ui.path == "field" else null)
	var drop_hint := "출전 모험가 중 가장 높은 발견력을 적용합니다.\n파티 발견력 %d · 드랍 확률 증가율 %+.1f%%" % [highest, Game.discovery_bonus(highest)]
	_metric(pairs, "HP", "%d / %d" % [floori(p.hp), stats.hp])
	_metric(pairs, "치명타 피해", "%d%%" % floori(stats.criticalRate), "치명타가 발생했을 때의 총 피해 배율입니다. 최대 250%")
	_metric(pairs, "SP", "%d / %d" % [floori(p.sp), stats.sp], "탈진 해제, %d SP" % floori(stats.spExhaustionThreshold))
	_metric(pairs, "치명타 확률", "%d%%" % floori(stats.criticalChance), "직접 타격마다 판정합니다. 최대 30%")
	_metric(pairs, "MP", "%d / %d" % [floori(p.mp), stats.mp])
	_metric(pairs, "이동속도", "%d px/s" % floori(stats.walkSpeed))
	_metric(pairs, "공격력", Game.attack_text(stats))
	_metric(pairs, "발견력", floori(stats.discovery), drop_hint)
	_metric(pairs, "방어력", floori(stats.defense))
	_metric(pairs, "HP 재생", "%d/초" % stats.naturalRegen)
	_metric(pairs, "마법 공격력", floori(stats.magicAttack))
	_metric(pairs, "MP 재생", "%d / %d MP/초" % [stats.mpRegen, stats.mpRegen + stats.naturalRegen],
		"초당 MP 회복량 (전투 중 / 비전투)\n포만감이 있으면 마지막 전투 4초 후 자연 회복이 추가됩니다.")
	_metric(pairs, "마법 방어력", floori(stats.magicDefense))
	_metric(pairs, "SP 재생", "%d SP/초" % floori(stats.spRecoveryPerSecond))
	_metric(pairs, "장비 MP", stats.mpFlat, "착용 장비로 증가한 최대 MP입니다.")
	_metric(pairs, "달리기 소모", "%d SP/초" % stats.runSpCost,
		"장비 보정 %s%%, 포만감 보정 +%d%%\n기본 12 SP/초에 두 보정을 차례로 곱한 뒤 반올림합니다." % [str(stats.runSpPercent), Game.satiety_status().run])
	var center: VBoxContainer = ui._column(columns)
	center.add_theme_constant_override("separation", 12)
	var growth: VBoxContainer = ui._panel(center, 15)
	growth.custom_minimum_size.x = 205
	growth.get_parent().size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_metric(growth, "레벨", Game.level())
	_metric(growth, "현재 경험치", p.experience)
	_metric(growth, "다음 경험치", Game.level_cost())
	_magic_resistance(center, stats)
	var attributes: VBoxContainer = ui._panel(columns, 12)
	attributes.add_theme_constant_override("separation", 3)
	for entry: Array in Game.data.attributes:
		var key: String = entry[0]
		var row := _lined_row(attributes)
		var extra := floori(stats.accessoryBonuses.get(key, 0))
		var value := str(p.attributes[key])
		if extra != 0:
			value += " (%s%s)" % ["+" if extra > 0 else "", str(extra)]
		var title: Label = ui._label(row, entry[1], CAPTION_SIZE, ui.MUTED)
		title.custom_minimum_size.x = 69
		var number: Label = ui._label(row, value, VALUE_SIZE)
		number.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		number.custom_minimum_size.x = 36
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var plus: Button = ui._stat_button(row, "+", ui.ButtonTone.SAGE, _raise_attribute.bind(key))
		plus.custom_minimum_size = Vector2(48, 40)
		plus.add_theme_font_size_override("font_size", CAPTION_SIZE)
		plus.add_theme_stylebox_override("disabled", ui._button_skin(ui.ButtonTone.MUTED_GRAY, ui.ButtonFace.DOWN, 4))
		plus.disabled = int(p.experience) < Game.level_cost()
		plus.tooltip_text = entry[1] + " +1, Ctrl 클릭으로 최대 +10"


func _raise_attribute(key: String) -> void:
	var gained := false
	for i in (10 if Input.is_key_pressed(KEY_CTRL) else 1):
		if not Game.advance_attribute(key):
			break
		gained = true
	if gained:
		if ui.path == "city":
			var maximum := Game.stats()
			for meter in ["hp", "mp", "sp"]:
				Game.player[meter] = maximum[meter]
			Game.player.spRecovering = false
		show_tab(0)


func _category(id: String) -> String:
	if id.ends_with("_magic"):
		return "마법"
	return "생활" if id in ["reading", "cooking", "smithing", "tailoring", "alchemy"] else "전투"


func _filter(category: String) -> void:
	filters[current_tab - 1] = category
	show_tab(current_tab)


func _skills(active: bool) -> void:
	var layout: HBoxContainer = ui._row(page)
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sidebar: VBoxContainer = ui._column(layout)
	for category: String in (ACTIVE_FILTERS if active else PASSIVE_FILTERS):
		var button: Button = ui._button(sidebar, category, _filter.bind(category))
		button.theme_type_variation = "CreatorChoice"
		button.custom_minimum_size.y = BUTTON_HEIGHT
		button.toggle_mode = true
		button.button_pressed = category == filters[current_tab - 1]
	var cards := GridContainer.new()
	cards.columns = SKILL_COLUMNS
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	cards.add_theme_constant_override("h_separation", SKILL_GRID_GAP)
	cards.add_theme_constant_override("v_separation", SKILL_GRID_GAP)
	layout.add_child(cards)
	var compact: bool = active and Game.player.activeSkills.size() > 5 * SKILL_COLUMNS
	var progress: Dictionary = Game.player.get("activeProgress" if active else "skills", {})
	var definitions: Array = Game.data.active.values() if active else Game.data.skills
	for skill: Dictionary in definitions:
		var id: String = skill.id
		if active and id not in Game.player.activeSkills:
			continue
		var category: String = skill.category if active else _category(id)
		if filters[current_tab - 1] not in ["전체", category]:
			continue
		_skill_card(cards, skill, category, progress.get(id, {}), active, compact)
	if cards.get_child_count() == 0:
		ui._label(cards, "보유한 스킬이 없습니다.", VALUE_SIZE, ui.MUTED)


func _fit_skill_name(label: Label) -> void:
	var font := label.get_theme_font("font")
	var pixels := CAPTION_SIZE
	while pixels > 16 and font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > label.size.x:
		pixels -= 1
	if label.get_theme_font_size("font_size") != pixels:
		label.add_theme_font_size_override("font_size", pixels)


func _skill_card(grid: GridContainer, skill: Dictionary, category: String, progress: Dictionary, active: bool, compact: bool) -> void:
	var level := int(progress.get("level", 0))
	var xp := int(progress.get("xp", 0))
	var goal := FieldSkills.xp_needed(level) if active else Game.passive_xp_needed(skill.id, level)
	var card := Button.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = SKILL_CARD_SIZE
	if compact:
		card.custom_minimum_size.y = COMPACT_CARD_HEIGHT
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		card.add_theme_stylebox_override(state, card_frame)

	var tip: String = skill.description
	if active:
		tip = "소모 %s %d, 쿨타임 %s초\n%s" % [str(skill.resource).to_upper(), FieldSkills.resource_cost(skill, level), str(skill.cooldown), tip]
		if skill.id == "heal":
			tip += "\n현재 최대 회복량 %d HP" % FieldSkills.heal_amount(skill, Game.stats().magicAttack, level)
		if skill.id == "dash":
			tip = "전용 단축키, 이동 중 Space\n" + tip
			card.pressed.connect(func(): Toast.post("질주는 이동 중 Space로 사용합니다."))
		else:
			card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			card.pressed.connect(_pick_slot.bind(str(skill.id)))
	elif Game.combat_passives.has(skill.id):
		var unit := "%p" if category == "마법" else "%"
		tip = "%s +%d%s (레벨당 %d%s)\n%s" % [skill.levelEffect, Game.passive_percent(skill.id),
			unit, skill.bonusPercent, unit, skill.experienceMethod]
	else:
		var effect: String = skill.levelEffect
		var numbers := RegEx.create_from_string("[0-9]+(?:\\.[0-9]+)?")
		var matches := numbers.search_all(effect)
		matches.reverse()
		for number in matches:
			effect = effect.left(number.get_start()) + str(float(number.get_string()) * level).trim_suffix(".0") + effect.substr(number.get_end())
		tip = "현재 효과, %s\n%s" % [effect, tip]
	card.tooltip_text = tip
	grid.add_child(card)
	var content: VBoxContainer = ui._column(card)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 14
	content.offset_right = -14
	content.offset_top = 5 if compact else 11
	content.offset_bottom = -content.offset_top
	content.add_theme_constant_override("separation", 5)
	var head: HBoxContainer = ui._row(content)
	head.add_theme_constant_override("separation", 9)
	head.custom_minimum_size.y = 32
	if active:
		ui._texture_rect(head, Game.texture(skill.icon), Vector2(32, 32))
	var name_label: Label = ui._label(head, skill.name, CAPTION_SIZE)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Let the level reserve its width before fitting long names into the remaining space.
	name_label.clip_text = true
	name_label.resized.connect(_fit_skill_name.bind(name_label))
	var rank: Label = ui._label(head, "Lv. %d" % level, 22, Color("#88491d"))
	rank.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var line: HBoxContainer = ui._row(content)
	line.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var kind: Label = ui._label(line, category, 22, ui.MUTED)
	kind.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kind.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var value: Label = ui._label(line, "최대" if goal == 0 else "%d / %d" % [xp, goal], 22, ui.MUTED)
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = maxi(1, goal)
	bar.value = 1 if goal == 0 else xp
	bar.custom_minimum_size.y = 9
	bar.add_theme_stylebox_override("background", xp_track)
	bar.add_theme_stylebox_override("fill", xp_fill)
	content.add_child(bar)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Control in content.find_children("*", "Control", true, false):
		child.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _pick_slot(id: String) -> void:
	if id == "dash" or id not in Game.player.activeSkills or not Game.data.active.has(id):
		return
	var popup: PopupPanel = ui._skill_popup(get_window(), "quick_slots")
	var body: VBoxContainer = ui._service_popup_body(popup, "퀵슬롯 설정", true)
	body.add_theme_constant_override("separation", 16)
	var prompt: HBoxContainer = ui._row(body)
	prompt.alignment = BoxContainer.ALIGNMENT_CENTER
	var selected: Dictionary = Game.data.active[id]
	ui._texture_rect(prompt, Game.texture(selected.icon), Vector2(40, 40))
	var label: Label = ui._label(prompt, "%s 스킬을 등록할 슬롯을 선택하세요." % selected.name, 26)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var slots := GridContainer.new()
	slots.columns = 5
	slots.add_theme_constant_override("h_separation", 10)
	slots.add_theme_constant_override("v_separation", 10)
	body.add_child(slots)
	for index in 10:
		var bound := str(Game.player.quickSlots[index]).trim_prefix("skill:")
		var skill: Dictionary = Game.data.active.get(bound, {})
		var button: Button = ui._button(slots, "%d\n%s" % [(index + 1) % 10, skill.get("name", "비어 있음")], func():
			Game.player.quickSlots[index] = "skill:" + id
			popup.hide()
		, bound == id)
		button.custom_minimum_size = Vector2(164, 92)
		button.add_theme_font_size_override("font_size", 22)
		if not skill.is_empty():
			button.tooltip_text = skill.description
	ui._fit_service(popup)
