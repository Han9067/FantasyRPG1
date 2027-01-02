extends HBoxContainer

const Overview := preload("res://scripts/character_overview.gd")
const Profiles := preload("res://scripts/companion_profiles.gd")
const FieldSkills := preload("res://scripts/field_skills.gd")
const WINDOW_SIZE := Vector2i(1584, 866)
const CAPTION_SIZE := 27
const VALUE_SIZE := 30
const BUTTON_HEIGHT := 59
const SKILL_COLUMNS := 4
const COMPACT_ROWS := 6
const MAX_SKILL_COLUMNS := 6
const SKILL_GRID_HEIGHT := 648
const SKILL_CARD_SIZE := Vector2(213, 103)
const COMPACT_CARD_HEIGHT := 91
const SKILL_GRID_GAP := 10
const TABS := ["정보", "패시브 스킬", "액티브 스킬", "특성"]
const PASSIVE_FILTERS := ["전체", "전투", "생활", "마법"]
const ACTIVE_FILTERS := ["전체", "일반", "무기", "마법", "오러"]

var card_frame := StyleBoxFlat.new()
var xp_track := StyleBoxFlat.new()
var xp_fill := StyleBoxFlat.new()
var ui: Control
var members: Panel
var growth_dots: Dictionary[String, TextureRect] = {}
var body: VBoxContainer
var tabs: HBoxContainer
var selected_id := "player"
var profile := {}

# These choices live only in this popup. Switching tabs or people never spends XP.
var drafts := {}
var proposal := {}
var confirmed := {}
var page: VBoxContainer
var current_tab := 0
var filters := ["전체", "전체"]


func setup(adventure: Control) -> void:
	name = "CharacterInfo"
	ui = adventure
	custom_minimum_size = Vector2(1542, 749)
	members = Panel.new()
	members.name = "CharacterMembers"
	members.custom_minimum_size.x = 180
	members.add_theme_stylebox_override("panel", ui._skin("paper_frame", 10, 0))
	add_child(members)
	body = ui._column(self)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 13)
	card_frame.bg_color = Color("#fff4dc")
	card_frame.border_color = Color("#69452e")
	card_frame.set_border_width_all(2)
	card_frame.set_corner_radius_all(5)
	card_frame.corner_detail = 1
	card_frame.anti_aliasing = false
	xp_track.bg_color = Color("#decaab")
	xp_fill.bg_color = Color("#497554")
	tabs = ui._row(body)
	for index in TABS.size():
		var tab: Button = ui._button(tabs, TABS[index], show_tab.bind(index))
		tab.theme_type_variation = "CreatorChoice"
		tab.custom_minimum_size.y = 55
		tab.toggle_mode = true
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.gui_input.connect(_tab_key.bind(index))
	Game.personal_notice_changed.connect(_refresh_growth_notices)
	_select("player")


func _select(id: String) -> void:
	var roster: Array[Dictionary] = ui._inventory_members()
	if not roster.any(func(row): return row.id == id):
		id = "player"
	selected_id = id
	confirmed.clear()
	growth_dots.clear()
	for child in members.get_children():
		members.remove_child(child)
		child.queue_free()
	var band: PanelContainer = ui._title_band(members, "파티원", 43, 27, 4)
	band.position = Vector2(5, 5)
	band.size = Vector2(170, 43)
	for i in roster.size():
		var row := roster[i]
		var card: Button = ui._inventory_card(members, row, id == row.id, _select.bind(row.id))
		card.name = "CharacterMember_" + row.id
		card.size = card.custom_minimum_size
		card.position = Vector2(12, 59 + i * 174)
		var dot: TextureRect = ui._texture_rect(card, ui.NOTICE_ICON, ui.NOTICE_ICON.get_size())
		dot.name = "GrowthNotice"
		dot.position = Vector2(card.size.x - dot.size.x - 9, 9)
		growth_dots[row.id] = dot
	_refresh_growth_notices("character")
	filters = ["전체", "전체"]
	show_tab(current_tab)


func _refresh_growth_notices(section: String) -> void:
	if section != "character" or not is_inside_tree():
		return
	var ready := Game.growth.ready_members()
	for id: String in growth_dots:
		var dot := growth_dots[id]
		dot.visible = ready.has(id)
		var card := dot.get_parent() as Button
		card.tooltip_text = card.accessibility_name + (" · 능력치 투자 가능" if dot.visible else "")


func _read_profile() -> Dictionary:
	if selected_id == "player":
		return Profiles.profile()
	for row in Game.social.member_rows():
		if row.id == selected_id and not row.npc.is_empty():
			var live: Dictionary = ui.field.party.member(row.id) if ui.path == "field" else {}
			return Profiles.profile(row, live)
	return {}


func _tab_key(event: InputEvent, index: int) -> void:
	if event is InputEventKey and event.pressed and event.keycode in [KEY_LEFT, KEY_RIGHT]:
		var next := wrapi(index + (1 if event.keycode == KEY_RIGHT else -1), 0, TABS.size())
		tabs.get_child(index).accept_event()
		show_tab(next)
		tabs.get_child(next).grab_focus()


func show_tab(index: int) -> void:
	profile = _read_profile()
	if profile.is_empty():
		_select("player")
		return
	current_tab = index
	for i in tabs.get_child_count():
		tabs.get_child(i).set_pressed_no_signal(i == index)
	if is_instance_valid(page):
		body.remove_child(page)
		page.queue_free()
	page = ui._column(body)
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	match index:
		0: _overview()
		1, 2: _skills(index == 2)
		3:
			var traits: Variant = (Game.player if profile.me else profile.npc).get("traits", [])
			var names := ", ".join(traits) if traits is Array else str(traits)
			ui._label(ui._panel(page, 24), "보유한 특성이 없습니다." if names in ["", "0"] else names, 32, ui.INK, true)


func _overview() -> void:
	var pending: Dictionary = drafts.get(selected_id, {})
	proposal = Game.growth.quote(selected_id, pending)
	if proposal.is_empty():
		drafts.erase(selected_id)
		proposal = Game.growth.quote(selected_id, {})
		if proposal.is_empty():
			ui._label(page, "현재 이 인물의 정보를 확인할 수 없습니다.", 28)
			return
		pending = {}
	var panel := Overview.new()
	page.add_child(panel)
	panel.adjust.connect(_adjust)
	panel.reset_requested.connect(_reset)
	panel.confirm_requested.connect(_confirm)
	panel.setup(ui, profile, proposal, pending, confirmed)


func _adjust(key: String, direction: int) -> void:
	var pending: Dictionary = drafts.get_or_add(selected_id, {})
	var count := int(pending.get(key, 0))
	var limit := int(proposal.available) if direction > 0 else count
	var steps := mini(10 if Input.is_key_pressed(KEY_CTRL) else 1, limit)
	if steps < 1:
		return
	count += direction * steps
	if count == 0:
		pending.erase(key)
	else:
		pending[key] = count
	confirmed.clear()
	show_tab(0)


func _reset() -> void:
	drafts.erase(selected_id)
	confirmed.clear()
	show_tab(0)


func _confirm() -> void:
	if not is_visible_in_tree() or current_tab != 0:
		return
	var pending: Dictionary = drafts.get(selected_id, {})
	if pending.is_empty():
		return
	if not Game.growth.apply(selected_id, pending, profile.level, proposal.spent):
		_reset()
		Toast.post("파티원과 경험치를 다시 확인해 주세요.")
		return
	confirmed = pending
	drafts.erase(selected_id)
	if ui.path == "field":
		ui.field.party.refresh_growth(ui.field, selected_id)
	elif profile.me and ui.path == "city":
		var maximum := Game.stats()
		for meter in ["hp", "mp", "sp"]:
			Game.player[meter] = maximum[meter]
		Game.player.spRecovering = false
		ui._refresh_world_resources()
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
	var progress: Dictionary
	if profile.me:
		progress = Game.player.get("activeProgress" if active else "skills", {})
	elif active:
		progress = {}
		for learned: Dictionary in profile.npc.get("skills", []):
			progress[learned.id] = learned
	else:
		progress = profile.combat.get("passives", {})
	var definitions: Array = Game.data.active.values() if active else Game.data.skills
	var shown: Array[Dictionary] = []
	for skill: Dictionary in definitions:
		var id: String = skill.id
		if not profile.me and not progress.has(id):
			continue
		if active and profile.me and id not in Game.player.activeSkills:
			continue
		var category: String = skill.category if active else _category(id)
		if filters[current_tab - 1] not in ["전체", category]:
			continue
		shown.append(skill)
	if shown.is_empty():
		ui._label(cards, "보유한 스킬이 없습니다.", VALUE_SIZE, ui.MUTED)
		return
	# Preserve name width and the ten-pixel gaps as more skills are learned.
	var card_height := SKILL_CARD_SIZE.y
	if active and shown.size() > 5 * SKILL_COLUMNS:
		cards.columns = clampi(ceili(float(shown.size()) / COMPACT_ROWS), SKILL_COLUMNS, MAX_SKILL_COLUMNS)
		var rows := ceili(float(shown.size()) / cards.columns)
		var available := SKILL_GRID_HEIGHT - (rows - 1) * SKILL_GRID_GAP
		card_height = minf(COMPACT_CARD_HEIGHT, floorf(float(available) / rows))
	for skill: Dictionary in shown:
		var category: String = skill.category if active else _category(skill.id)
		_skill_card(cards, skill, category, progress.get(skill.id, {}), active, card_height)


func _fit_skill_name(label: Label, max_size: int) -> void:
	var font := label.get_theme_font("font")
	var pixels := max_size
	while pixels > 16 and font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > label.size.x:
		pixels -= 1
	if label.get_theme_font_size("font_size") != pixels:
		label.add_theme_font_size_override("font_size", pixels)


func _skill_card(grid: GridContainer, skill: Dictionary, category: String, progress: Dictionary, active: bool, card_height: float) -> void:
	var level := int(progress.get("level", 0))
	var xp := int(progress.get("xp", 0))
	var goal := FieldSkills.xp_needed(level) if active else Game.passive_xp_needed(skill.id, level)
	var card := Button.new()
	var compact := card_height < SKILL_CARD_SIZE.y
	var dense := card_height < COMPACT_CARD_HEIGHT
	var narrow := grid.columns > SKILL_COLUMNS + 1
	# The ninth row leaves 63 pixels per card, including the progress bar.
	var short_card := card_height < 70
	var title_size := 20 if short_card else CAPTION_SIZE
	var detail_size := 16 if short_card else (18 if narrow else 22)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(184 if narrow else SKILL_CARD_SIZE.x, card_height)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		card.add_theme_stylebox_override(state, card_frame)

	var is_aura: bool = not active and skill.id == "aura"
	var locked: bool = is_aura and profile.me and not Game.aura_unlocked()
	var tip: String = FieldSkills.tooltip_description(skill) if active else skill.description
	if active:
		tip = "소모 %s %d, 쿨타임 %s초\n%s" % [str(skill.resource).to_upper(), FieldSkills.resource_cost(skill, level), str(skill.cooldown).trim_suffix(".0"), tip]
		if skill.id in [FieldSkills.HolyBullet.ID, FieldSkills.HolyAttack.ARROW]:
			tip += "\n발사 거리 %d타일 · 마법 공격력 %d%%" % [skill.range / float(ui.Expedition.TILE), roundi(skill.multiplier * 100)]
		elif skill.id == FieldSkills.HolyAttack.HAMMER:
			tip += "\n전방 %d타일 · 부채꼴 %d도 · 마법 공격력 %d%%" % [
				skill.radius / float(ui.Expedition.TILE), skill.angle, roundi(skill.multiplier * 100)]
		elif skill.id == FieldSkills.HolyOrb.ID:
			tip += "\n반경 %d타일 · 지속 %d초 · 발당 마법 공격력 %d%%" % [
				skill.radius / float(ui.Expedition.TILE), skill.effectDuration / 1000, roundi(skill.multiplier * 100)]
		elif skill.id == FieldSkills.HolyAttack.BUSTER:
			var tile := float(ui.Expedition.TILE)
			tip += "\n시전 거리 %d타일 · 반경 %.1f타일 · 마법 공격력 %d%%" % [skill.castDistance / tile, skill.radius / tile, roundi(skill.multiplier * 100)]
		elif FieldSkills.is_support(skill):
			var passives: Dictionary = Game.player.skills if profile.me else profile.combat.passives
			var holy_level := int(passives.get("holy_magic", {}).get("level", 0))
			var amount := FieldSkills.support_amount(skill, profile.combat.magicAttack, level, holy_level)
			if skill.school == "신성 마법":
				var tile := float(ui.Expedition.TILE)
				tip += "\n시전 거리 %s타일 · " % str(skill.castDistance / tile).trim_suffix(".0")
				tip += "반경 %s타일 내 아군" % str(skill.radius / tile).trim_suffix(".0") if skill.has("radius") else "자신 또는 아군 한 명"
			if skill.id == FieldSkills.Holy.BLESSING:
				var growth := Game.PhysicalBuff.level_bonus(skill, level, holy_level)
				tip += "\n현재 물리 공격력 +%.1f%% · 물리 방어력 +%.1f%% · %d초" % [
					(skill.attackBonus + growth) * 100, (skill.defenseBonus + growth) * 100, skill.effectDuration / 1000]
			elif skill.id == FieldSkills.Holy.WARD:
				tip += "\n현재 보호막 흡수량 %d" % amount
			else:
				tip += ("\n대상별 초당 회복량 %d HP" if skill.has("effectDuration") else "\n현재 최대 회복량 %d HP") % amount
		if not profile.me:
			tip += "\n동료의 스킬은 확인만 할 수 있습니다."
		elif skill.id == "dash":
			tip = "전용 단축키, 이동 중 Space\n" + tip
			card.pressed.connect(func(): Toast.post("질주는 이동 중 Space로 사용합니다."))
		else:
			card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			card.pressed.connect(_pick_slot.bind(str(skill.id)))
	elif is_aura:
		tip = "기본 기력 %d 이상에서 해금됩니다.\n%s\n%s" % [Game.AURA_REQUIREMENT, tip, skill.experienceMethod]
	elif Game.combat_passives.has(skill.id):
		var unit := "%p" if category == "마법" else "%"
		tip = "%s +%d%s (레벨당 %d%s)\n%s" % [skill.levelEffect, Game.passive_percent(skill.id, Game.player.skills if profile.me else profile.combat.passives),
			unit, skill.bonusPercent, unit, skill.experienceMethod]
		if skill.has("healingBonusPercent"):
			var bonus := int(skill.healingBonusPercent)
			tip = "신성한 축복 공방 증가율 +%.1f%%p\n" % (
				clampi(level, 0, Game.COMBAT_PASSIVE_CAP) * Game.data.active.divine_blessing.bonusPerLevel * 100) + tip
			tip = "신성 마법 회복량·보호막 흡수량 +%d%% (레벨당 %d%%)\n" % [clampi(level, 0, Game.COMBAT_PASSIVE_CAP) * bonus, bonus] + tip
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
	content.offset_top = 3 if short_card else (4 if dense else (5 if compact else 11))
	content.offset_bottom = -content.offset_top
	content.add_theme_constant_override("separation", 1 if short_card else (3 if dense else 5))
	var head: HBoxContainer = ui._row(content)
	head.add_theme_constant_override("separation", 4 if narrow else 9)
	head.custom_minimum_size.y = 24 if short_card else (28 if dense else 32)
	if active:
		ui._texture_rect(head, Game.texture(skill.icon), Vector2(24, 24) if narrow else Vector2(32, 32))
	var name_label: Label = ui._label(head, skill.name, title_size)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Let the level reserve its width before fitting long names into the remaining space.
	name_label.clip_text = true
	name_label.resized.connect(_fit_skill_name.bind(name_label, title_size))
	var rank: Label = ui._label(head, "잠김" if locked else ("Lv.%d" if narrow else "Lv. %d") % level, detail_size, Color("#88491d"))
	rank.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var line: HBoxContainer = ui._row(content)
	line.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var kind: Label = ui._label(line, category, detail_size, ui.MUTED)
	kind.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kind.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var status := "최대" if goal == 0 else "%d / %d" % [xp, goal]
	if locked:
		status = "기력 %d 필요" % Game.AURA_REQUIREMENT
	var value: Label = ui._label(line, status if profile.me else "보유", detail_size, ui.MUTED)
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = maxi(1, goal)
	bar.value = 0 if locked else (1 if goal == 0 else xp)
	bar.custom_minimum_size.y = 9
	bar.add_theme_stylebox_override("background", xp_track)
	bar.add_theme_stylebox_override("fill", xp_fill)
	content.add_child(bar)
	bar.visible = profile.me
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Control in content.find_children("*", "Control", true, false):
		child.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _pick_slot(id: String) -> void:
	if not profile.me or id == "dash" or id not in Game.player.activeSkills or not Game.data.active.has(id):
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
			button.tooltip_text = FieldSkills.tooltip_description(skill)
	ui._fit_service(popup)
