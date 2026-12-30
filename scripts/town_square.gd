extends "res://scripts/roster_panel.gd"

const AdventurerPreview := preload("res://scripts/adventurer_preview.gd")
const SquareDialog := preload("res://scripts/square_dialog.gd")
const SquareGift := preload("res://scripts/square_gift.gd")
const SquareRelations := preload("res://scripts/square_relations.gd")
const WINDOW_SIZE := Vector2i(1258, 861)
const LIST_WIDTH := 409
const ROW_HEIGHT := 90
const ROW_GAP := 7
const CONTENT_HEIGHT := 672 # Seven 90 px rows with six 7 px gaps.
const STRIDE := ROW_HEIGHT + ROW_GAP
const CARD_COUNT := 8 # Seven full rows, or six full rows with two clipped edges.
const SLOTS := {"left": "무기 1", "right": "무기 2", "head": "투구", "body": "갑옷", "hands": "장갑", "feet": "신발"}
const PARTY_INK := Color("#27583e")

enum Affiliation { ALL, SOLO, PARTY, LEADER, RECRUITABLE }

var residents: Array[Dictionary] = []
var search: LineEdit
var place: Label
var count: Label
var scroll := ScrollContainer.new()
var roster := Control.new()
var rank_filter: OptionButton
var style_filter: OptionButton
var role_filter: OptionButton
var party_filter: OptionButton
var party_index: Dictionary
var matches: Array[Dictionary] = []
var active_portraits: Array[AdventurerPreview] = []
var details: Panel
var face := AdventurerPreview.new()
var heading: Label
var title_label: Label
var level_label: Label
var style_value: Label
var pref_value: Label
var party_role: Label
var party_button: Button
var party_count: Label
var talk_button: Button
var gift_button: Button
var invite_button: Button
enum DetailTab { STATS, SKILLS, RELATIONS }
var skills_tab: Button
var skill_list: ScrollContainer
var skill_grid: GridContainer
var no_skills: Label
var pet_summary: Label
var stats_tab: Button
var relations_tab: Button
var stats_box: Control
var relations: SquareRelations
var selected_npc: Dictionary
var profile_values: Array[Label] = []
var stat_values: Dictionary[String, Label] = {}
var gear_names: Dictionary[String, Label] = {}
var gear_icons: Dictionary[String, Label] = {}
var empty: Panel
var empty_message: Label
var empty_hint: Label
var selected_id := ""
var visible_range := Vector2i(-1, -1)


func setup(adventure: Control) -> void:
	_build_roster(adventure)
	residents = Game.npc_roster(Game.player.city)
	party_index = Game.npc_party_index(residents)
	_filter("")


# The raid participant list shares the same reusable cards and detail panel.
func _build_roster(adventure: Control) -> void:
	ui = adventure
	size_flags_vertical = SIZE_EXPAND_FILL
	texture_filter = TEXTURE_FILTER_NEAREST
	_header()
	_place(self, scroll, 0, 72, LIST_WIDTH, CONTENT_HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	roster.name = "Roster"
	roster.size_flags_horizontal = SIZE_EXPAND_FILL
	roster.mouse_filter = MOUSE_FILTER_PASS
	scroll.add_child(roster)
	for i in CARD_COUNT:
		_row(i)
	scroll.get_v_scroll_bar().value_changed.connect(_visible_portraits)
	details = _panel(self, 426, 72, 790, CONTENT_HEIGHT, ui.IVORY, ui.DARK_BROWN)
	details.name = "Details"
	stats_box = details
	_build_details()
	empty = _panel(self, 0, 72, 1216, CONTENT_HEIGHT, ui.IVORY, ui.DARK_BROWN)
	ui._texture_rect(empty, ui.PLACE_ICONS.square, Vector2(60, 60)).position = Vector2(578, 209)
	empty_message = _text(empty, 20, 294, 1176, 44, "", 28, ui.INK, HORIZONTAL_ALIGNMENT_CENTER)
	empty_hint = _text(empty, 20, 353, 1176, 40, "", 21, SUB, HORIZONTAL_ALIGNMENT_CENTER)


func _header() -> void:
	search = LineEdit.new()
	rank_filter = OptionButton.new()
	style_filter = OptionButton.new()
	role_filter = OptionButton.new()
	party_filter = OptionButton.new()
	search.name = "NameSearch"
	search.placeholder_text = "이름 · 파티명 검색"
	search.clear_button_enabled = true
	search.add_theme_font_size_override("font_size", 21)
	for key in ["font_color", "caret_color", "clear_button_color", "clear_button_color_pressed"]:
		search.add_theme_color_override(key, ui.INK)
	search.add_theme_color_override("font_placeholder_color", Color("#876846"))
	for state in ["normal", "focus"]:
		var skin: StyleBoxFlat = ui._style(ui.IVORY, SUB if state == "normal" else BRASS, 8, 2)
		skin.content_margin_left = 62
		search.add_theme_stylebox_override(state, skin)
	_place(self, search, 0, 1, 253, 56)
	search.text_changed.connect(_filter)
	var lens := Control.new()
	lens.mouse_filter = MOUSE_FILTER_IGNORE
	_place(search, lens, 18, 13, 30, 30)
	lens.draw.connect(func():
		lens.draw_circle(Vector2(12, 12), 10, SUB, false, 3)
		lens.draw_line(Vector2(19, 19), Vector2(29, 29), SUB, 5)
	)
	rank_filter.name = "RankFilter"
	rank_filter.add_item("전체 등급")
	for rank: String in Game.AdventurerRoster.RANKS:
		rank_filter.add_item(rank + "등급")
		rank_filter.set_item_metadata(rank_filter.item_count - 1, rank)
	style_filter.name = "StyleFilter"
	role_filter.name = "RoleFilter"
	_add_preferences(style_filter, "전투 성향", Game.CombatStyle.STYLES)
	_add_preferences(role_filter, "선호하는 무기", Game.CombatStyle.WEAPONS)
	party_filter.name = "PartyFilter"
	for caption in ["전체 소속", "단독 활동", "파티 소속", "파티장", "영입 가능"]:
		party_filter.add_item(caption)
	for menu: OptionButton in [rank_filter, style_filter, role_filter, party_filter]:
		menu.add_theme_font_size_override("font_size", 21)
		menu.get_popup().add_theme_font_size_override("font_size", 21)
		menu.fit_to_longest_item = false
		menu.alignment = HORIZONTAL_ALIGNMENT_CENTER
		menu.item_selected.connect(func(_index): _filter(search.text))
		menu.get_popup().add_theme_constant_override("v_separation", 12)
	_place(self, rank_filter, 261, 1, 125, 56)
	_place(self, style_filter, 394, 1, 145, 56)
	_place(self, role_filter, 547, 1, 171, 56)
	_place(self, party_filter, 726, 1, 140, 56)
	var reset := Button.new()
	reset.name = "ResetFilters"
	reset.text = "초기화"
	reset.pressed.connect(_reset_filters)
	_place(self, reset, 874, 1, 84, 56)
	ui._texture_rect(self, ui.PLACE_ICONS.square, Vector2(40, 40)).position = Vector2(968, 9)
	place = _text(self, 1012, 0, 128, 58, Game.city(Game.player.city).name, 24, ui.DARK_BROWN, HORIZONTAL_ALIGNMENT_CENTER)
	_line(self, 1147, 16, 2, 26)
	count = _text(self, 1155, 0, 61, 58, "", 24, BRASS, HORIZONTAL_ALIGNMENT_RIGHT)


func _add_preferences(menu: OptionButton, caption: String, choices: Dictionary) -> void:
	menu.add_item(caption)
	for key: String in choices:
		if key in ["support", "healer"]:
			continue # Reserved until support adventurers are introduced.
		menu.add_item(choices[key])
		menu.set_item_metadata(menu.item_count - 1, key)
	menu.add_item("미정")
	menu.set_item_metadata(menu.item_count - 1, "")


func _reset_filters() -> void:
	search.text = ""
	rank_filter.select(0)
	style_filter.select(0)
	role_filter.select(0)
	party_filter.select(0)
	_filter("")


func refresh_social() -> void:
	# A new companion can disappear from the filtered list or change its card in place.
	for card: Button in roster.get_children():
		card.set_meta("npc_id", "")
	_filter(search.text, true)


func _filter(query: String, preserve := false) -> void:
	var name_filter := query.strip_edges().to_lower()
	var rank: String = rank_filter.get_selected_metadata() if rank_filter.selected > 0 else ""
	# A null selection matches everyone, an empty key only those still unassigned.
	var style: Variant = style_filter.get_selected_metadata()
	var weapon: Variant = role_filter.get_selected_metadata()
	matches.clear()
	for npc in residents:
		if rank and rank != npc.adventurerRank:
			continue
		if style != null and style != npc.get("combatStyle", ""):
			continue
		if weapon != null and weapon != npc.get("preferredWeapon", ""):
			continue
		var party: Array = party_index.get(npc.id, [])
		match party_filter.selected:
			Affiliation.SOLO:
				if not party.is_empty() or Game.social.joined(npc.id):
					continue
			Affiliation.PARTY:
				if party.is_empty() and not Game.social.joined(npc.id):
					continue
			Affiliation.LEADER:
				if party.is_empty() or party[0].id != npc.id:
					continue
			Affiliation.RECRUITABLE:
				if not Game.social.offer(npc).ok:
					continue
		# A complete party name must not pick up a longer name with the same suffix.
		if name_filter.ends_with(" 파티"):
			if Game.npc_party_name(party) == name_filter:
				matches.append(npc)
			continue
		var english: String = npc.get("english", "").to_lower()
		if name_filter != "" and (name_filter == npc.name or name_filter == english):
			matches.push_front(npc)
		elif name_filter.is_empty() or npc.name.contains(name_filter) or english.contains(name_filter) \
				or Game.npc_party_name(party).contains(name_filter):
			matches.append(npc)

	_show_matches(preserve)
	if matches.is_empty():
		empty_message.text = "%s에 머무는 인물이 없습니다." % place.text if residents.is_empty() else "검색 결과가 없습니다."
		empty_hint.text = "" if residents.is_empty() else "검색어나 등급, 전투 성향, 선호하는 무기, 소속 조건을 변경해 주세요."


func _show_matches(preserve := false) -> void:
	count.text = "%d명" % matches.size()
	empty.visible = matches.is_empty()
	scroll.visible = not empty.visible
	details.visible = not empty.visible
	face.set_process(details.visible)
	roster.custom_minimum_size.y = maxi(0, matches.size() * STRIDE - ROW_GAP)
	scroll.scroll_vertical = mini(scroll.scroll_vertical, maxi(0, matches.size() * STRIDE - ROW_GAP - CONTENT_HEIGHT)) if preserve else 0
	visible_range = Vector2i(-1, -1)
	_visible_portraits(scroll.scroll_vertical)
	var index := matches.find(selected_npc) if preserve else 0
	selected_id = ""
	selected_npc = {}
	if not matches.is_empty():
		_select(matches[index if index >= 0 else visible_range.x])


func _portrait(preview: AdventurerPreview, npc: Dictionary) -> void:
	preview.use_npc(npc)


# Slots rotate with the viewport. Only a card entering view needs a new portrait.
func _visible_portraits(offset: float) -> void:
	var first := floori((offset + ROW_GAP) / STRIDE)
	var end := mini(ceili((offset + CONTENT_HEIGHT) / STRIDE), matches.size())
	if visible_range == Vector2i(first, end):
		return
	visible_range = Vector2i(first, end)
	active_portraits.clear()
	for i in range(first, first + CARD_COUNT):
		var card := roster.get_child(i % CARD_COUNT) as Button
		var portrait := card.get_node("Portrait") as AdventurerPreview
		card.visible = i < end
		portrait.set_process(card.visible)
		if not card.visible:
			continue
		active_portraits.append(portrait)
		var npc := matches[i]
		if card.get_meta("npc_id") != npc.id:
			if card.has_focus():
				card.release_focus()
			card.set_meta("npc_id", npc.id)
			_portrait(portrait, npc)
			card.get_node("Name").text = npc.name
			card.get_node("Weapon").text = "%s  ·  %s" % [
				Game.CombatStyle.style_name(npc), Game.CombatStyle.weapon_name(npc)]
			card.get_node("Level").text = "Lv.%d" % npc.level if npc.level else ""
			card.get_node("Rank").text = "%s등급" % npc.adventurerRank if npc.adventurerRank else ""
			_affiliation(npc, card.get_node("PartyRole"), card.get_node("PartyName"), card.get_node("PartyCount"))
		card.set_meta("index", i)
		card.position.y = i * STRIDE
		card.set_pressed_no_signal(npc.id == selected_id)


func _row(slot: int) -> void:
	var row := Button.new()
	row.name = "Card%d" % slot
	row.set_meta("npc_id", "")
	row.toggle_mode = true
	row.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	row.add_theme_stylebox_override("normal", ui._style(ui.IVORY, SUB, 0, 2))
	row.add_theme_stylebox_override("hover", ui._style(PALE, BRASS, 0, 2))
	var active: StyleBoxFlat = ui._style(Color("#ffde8d"), ui.DARK_BROWN, 0, 3)
	active.border_width_left = 7
	row.add_theme_stylebox_override("pressed", active)
	row.add_theme_stylebox_override("hover_pressed", active)
	roster.add_child(row)
	row.set_anchors_preset(PRESET_TOP_WIDE)
	row.offset_bottom = ROW_HEIGHT
	var portrait := AdventurerPreview.new()
	portrait.name = "Portrait"
	portrait.fixed_zoom = 2
	_place(row, portrait, 5, 2, 88, 86)
	_text(row, 101, 4, 168, 29, "", 26, ui.INK).name = "Name"
	_text(row, 101, 33, 212, 24, "", 20, PARTY_INK).name = "Weapon"
	_text(row, 101, 58, 86, 25, "", 19, SUB).name = "PartyRole"
	for spec in [["Level", 5, 84, 22, ui.DARK_BROWN], ["Rank", 32, 84, 20, BRASS], ["PartyCount", 58, 50, 19, SUB]]:
		var label := _text(row, 0, spec[1], spec[2], 26, "", spec[3], spec[4], HORIZONTAL_ALIGNMENT_RIGHT)
		label.name = spec[0]
		label.set_anchors_preset(PRESET_TOP_RIGHT)
		label.position.x = row.size.x - label.size.x - 20
	var link := Button.new()
	link.name = "PartyName"
	link.tooltip_text = "파티 구성 보기"
	link.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	link.focus_mode = FOCUS_NONE
	link.add_theme_font_size_override("font_size", 19)
	for state in ["normal", "hover", "pressed"]:
		var style: StyleBoxFlat = ui._style(Color.TRANSPARENT if state == "normal" else PALE, PARTY_INK, 0, 0)
		style.border_width_bottom = 2
		style.set_corner_radius_all(0)
		link.add_theme_stylebox_override(state, style)
		link.add_theme_color_override("font_color" if state == "normal" else "font_" + state + "_color", PARTY_INK)
	_place(row, link, 190, 57, 128, 26)
	link.pressed.connect(func(): _show_party(row.get_meta("npc_id")))
	row.pressed.connect(func(): _select(matches[row.get_meta("index")]))
	row.gui_input.connect(_navigate.bind(row))


func _affiliation(npc: Dictionary, role: Label, link: Button, members: Label) -> void:
	var party: Array = party_index.get(npc.id, [])
	var grouped := not party.is_empty()
	link.visible = grouped
	link.text = Game.npc_party_name(party)
	members.text = "%d명" % party.size() if grouped else ""
	if grouped:
		var leader: bool = party[0].id == npc.id
		role.text = "파티장" if leader else "파티원"
		role.add_theme_color_override("font_color", BRASS if leader else PARTY_INK)
	elif Game.social.joined(npc.id):
		role.text = "내 파티"
		role.add_theme_color_override("font_color", PARTY_INK)
	else:
		role.text = "단독 선호" if Game.NpcParties.prefers_solo(Game.social.pets(npc.id)) else "단독 활동"
		role.add_theme_color_override("font_color", SUB)


func _show_party(npc_id: String) -> void:
	var party: Array = party_index.get(npc_id, [])
	if party.is_empty():
		return
	# This read-only child leaves the square, its selection and scroll position intact.
	var popup: PopupPanel = ui._skill_popup(get_window(), "npc_party")
	var body: VBoxContainer = ui._service_popup_body(popup, Game.npc_party_name(party), true)
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	var row: HBoxContainer = ui._row(body)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	for i in party.size():
		_party_member(row, party[i], i == 0)
	ui._fit_service(popup)


func _party_member(row: HBoxContainer, npc: Dictionary, leader: bool) -> void:
	var card := Panel.new()
	card.custom_minimum_size = Vector2(216, 310)
	card.add_theme_stylebox_override("panel", ui._style(PALE if leader else ui.IVORY, BRASS if leader else TRIM, 0, 2))
	row.add_child(card)
	var center := HORIZONTAL_ALIGNMENT_CENTER
	var role := "파티장" if leader else "파티원"
	_text(card, 10, 7, 196, 33, role, 22, BRASS if leader else PARTY_INK, center)
	_line(card, 16, 45, 184, 2)
	var portrait := AdventurerPreview.new()
	portrait.fixed_zoom = 4
	_place(card, portrait, 10, 51, 196, 130)
	portrait.use_npc(npc)
	_text(card, 10, 184, 196, 36, npc.name, 30, ui.INK, center)
	_text(card, 10, 221, 196, 30, npc.title, 22, SUB, center)
	_line(card, 16, 258, 184, 2)
	_text(card, 8, 265, 100, 34, "%s등급" % npc.adventurerRank, 22, BRASS, center)
	_line(card, 107, 273, 2, 18)
	_text(card, 108, 265, 100, 34, "Lv.%d" % npc.level, 22, ui.DARK_BROWN, center)


func _navigate(event: InputEvent, row: Button) -> void:
	if not event.is_action_pressed("ui_down", true) and not event.is_action_pressed("ui_up", true):
		return
	row.accept_event()
	var delta := 1 if event.is_action_pressed("ui_down", true) else -1
	var idx := clampi(row.get_meta("index") + delta, 0, matches.size() - 1)
	scroll.scroll_vertical = clampi(scroll.scroll_vertical, idx * STRIDE + ROW_HEIGHT - CONTENT_HEIGHT, idx * STRIDE)
	roster.get_child(idx % CARD_COUNT).grab_focus()


func _profile_info(npc: Dictionary) -> Array:
	var offer: Dictionary = Game.social.offer(npc)
	talk_button.disabled = not Game.social.can_talk(npc)
	gift_button.tooltip_text = SquareGift.Gifts.blocked(npc)
	gift_button.disabled = not gift_button.tooltip_text.is_empty()
	invite_button.disabled = not offer.ok
	invite_button.tooltip_text = "" if offer.ok else offer.reason
	if relations.visible:
		relations.show_person(npc.id)
	elif skill_list.visible:
		_show_skills(npc)
	return [Game.city(npc.city).name, "모험가 %s등급" % npc.adventurerRank, npc.status,
		npc.personality, "%d세  ·  %s성" % [npc.age, npc.gender], str(int(npc.fame))]


func _select(npc: Dictionary) -> void:
	for row: Button in roster.get_children():
		row.set_pressed_no_signal(row.get_meta("npc_id") == npc.id)
	if selected_id == npc.id:
		return
	selected_id = npc.id
	selected_npc = npc
	_portrait(face, npc)
	heading.text = npc.name
	style_value.text = Game.CombatStyle.style_name(npc)
	pref_value.text = Game.CombatStyle.weapon_name(npc)
	title_label.text = npc.title
	var name_width := mini(216, ceili(heading.get_theme_font("font").get_string_size(npc.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x))
	heading.size.x = 348 if npc.title.is_empty() else name_width
	title_label.position.x = 267 + name_width
	title_label.size.x = 332 - name_width
	level_label.text = "Lv.%d" % npc.level if npc.level else ""
	_affiliation(npc, party_role, party_button, party_count)
	var profile := _profile_info(npc)
	for i in profile.size():
		profile_values[i].text = profile[i]
	for attr in stat_values:
		stat_values[attr].text = str(int(npc.attributes[attr])) if npc.attributes.has(attr) else "-"
	for slot in gear_icons:
		var key: String = npc.equipment.get(slot, "")
		var icon := gear_icons[slot]
		if icon.get_meta("item", "-") == key:
			continue
		icon.set_meta("item", key)
		icon.text = "" if key else "-"
		icon.queue_redraw()
		gear_names[slot].text = Game.data.items[key].name if key else "없음"
		gear_names[slot].add_theme_color_override("font_color", ui.INK if key else SUB)


# The detail view stays in place while names, portraits and equipment change.
func _build_details() -> void:
	_profile()
	stats_tab = _tab(22, "능력치 · 장비", DetailTab.STATS)
	skills_tab = _tab(274, "보유 스킬", DetailTab.SKILLS)
	relations_tab = _tab(526, "인물 관계", DetailTab.RELATIONS)
	stats_box = Control.new()
	stats_box.mouse_filter = MOUSE_FILTER_IGNORE
	_place(details, stats_box, 0, 0, 790, 573)
	_stats()
	_equipment()
	relations = SquareRelations.new()
	relations.hide()
	_place(details, relations, 0, 300, 790, 273)
	relations.setup(self)
	skill_list = ScrollContainer.new()
	_place(details, skill_list, 22, 310, 746, 250)
	skill_grid = GridContainer.new()
	skill_grid.columns = 2
	skill_grid.add_theme_constant_override("h_separation", 12)
	skill_grid.add_theme_constant_override("v_separation", 8)
	skill_list.add_child(skill_grid)
	no_skills = _text(details, 22, 310, 746, 250, "보유한 스킬이 없습니다.", 24, SUB, HORIZONTAL_ALIGNMENT_CENTER)
	pet_summary = _text(details, 22, 518, 746, 42, "", 22, PARTY_INK, HORIZONTAL_ALIGNMENT_CENTER)
	_show_tab(DetailTab.STATS)
	_line(details, 22, 573, 746, 2)
	talk_button = ui._button(details, "대화하기", func(): SquareDialog.new(self).talk(selected_npc))
	gift_button = ui._button(details, "선물하기", func(): SquareGift.new(self).open(selected_npc), true)
	invite_button = ui._button(details, "동료 제안", func(): SquareDialog.new(self).invite(selected_npc))
	var actions := [talk_button, gift_button, invite_button]
	for i in actions.size():
		var button: Button = actions[i]
		button.focus_mode = FOCUS_NONE
		button.add_theme_font_size_override("font_size", 26)
		button.position = Vector2(65 + i * 225, 592)
		button.size = Vector2(210, 58)


func _tab(x: int, caption: String, tab: DetailTab) -> Button:
	var button: Button = ui._button(details, caption, Callable())
	button.focus_mode = FOCUS_NONE
	button.toggle_mode = true
	button.add_theme_font_size_override("font_size", 24)
	for state in ["pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, ui._button_skin(ui.ButtonTone.GOLDEN, ui.ButtonFace.RAISED, 10))
		button.add_theme_color_override("font_" + state + "_color", ui.OUTER)
	button.position = Vector2(x, 244)
	button.size = Vector2(242, 50)
	button.pressed.connect(_show_tab.bind(tab))
	return button


func _show_tab(tab: DetailTab) -> void:
	stats_tab.set_pressed_no_signal(tab == DetailTab.STATS)
	skills_tab.set_pressed_no_signal(tab == DetailTab.SKILLS)
	relations_tab.set_pressed_no_signal(tab == DetailTab.RELATIONS)
	stats_box.visible = tab == DetailTab.STATS
	relations.visible = tab == DetailTab.RELATIONS
	skill_list.visible = tab == DetailTab.SKILLS
	no_skills.hide()
	pet_summary.hide()
	if relations.visible and not selected_id.is_empty():
		relations.show_person(selected_id)
	elif skill_list.visible:
		_show_skills(selected_npc)


func _show_skills(npc: Dictionary) -> void:
	var pets := Game.social.pets(npc.get("id", ""))
	pet_summary.visible = not pets.is_empty()
	skill_list.size.y = 200 if pet_summary.visible else 250
	if pet_summary.visible:
		var species := PackedStringArray()
		for pet: Dictionary in pets:
			species.append(Game.data.monsters.get(pet.get("kind", ""), {}).get("name", pet.get("name", "")))
		var label := "길들인 몬스터"
		if npc.get("trainer", false):
			label = "특수 조련사 · 동행" if npc.attributes.cha >= 36 else "조련사 · 동행"
		pet_summary.text = "%s  %d마리   ·   %s" % [label, pets.size(), ", ".join(species)]
	skill_list.scroll_vertical = 0
	var count := 0
	for entry in npc.get("skills", []):
		if not entry is Dictionary or not Game.data.active.has(entry.get("id", "")):
			continue
		var skill: Dictionary = Game.data.active[entry.id]
		if count == skill_grid.get_child_count():
			var tile := _panel(skill_grid, 0, 0, 356, 76, PALE, TRIM)
			tile.custom_minimum_size = Vector2(356, 76)
			var icon := TextureRect.new()
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_place(tile, icon, 11, 12, 52, 52)
			_text(tile, 75, 0, 185, 76, "", 23, ui.INK)
			_text(tile, 260, 0, 80, 76, "", 22, BRASS, HORIZONTAL_ALIGNMENT_RIGHT)
		var card := skill_grid.get_child(count)
		card.show()
		card.get_child(0).texture = Game.texture(skill.icon)
		card.get_child(1).text = skill.name
		card.get_child(2).text = "Lv.%d" % int(entry.level)
		count += 1
	no_skills.visible = count == 0
	for index in range(count, skill_grid.get_child_count()):
		skill_grid.get_child(index).hide()


func _profile() -> void:
	var box := _panel(details, 22, 20, 205, 208, PALE, TRIM)
	face.name = "Portrait"
	face.fixed_zoom = 5
	_place(box, face, 0, 2, 205, 204)
	heading = _text(details, 251, 6, 348, 46, "", 36, ui.INK)
	title_label = _text(details, 267, 10, 332, 42, "", 22, BRASS)
	level_label = _text(details, 615, 6, 150, 46, "", 28, ui.DARK_BROWN, HORIZONTAL_ALIGNMENT_RIGHT)
	var band := _panel(details, 251, 54, 515, 42, Color("#f8e6bd"), TRIM)
	_text(band, 12, 0, 96, 42, "전투 성향", 20, SUB)
	style_value = _text(band, 109, 0, 125, 42, "", 22, PARTY_INK)
	_line(band, 238, 9, 2, 24)
	_text(band, 254, 0, 132, 42, "선호하는 무기", 20, SUB)
	pref_value = _text(band, 395, 0, 115, 42, "", 22, PARTY_INK)
	var rows := [["체류 도시", "등급"], ["신분", "성격"], ["나이", "명성"]]
	for i in rows.size():
		var y := 97 + i * 30
		_text(details, 251, y, 101, 30, rows[i][0], 20, SUB)
		profile_values.append(_text(details, 365, y, 148, 30, "", 22, ui.INK))
		_text(details, 540, y, 80, 30, rows[i][1], 20, SUB)
		profile_values.append(_text(details, 623, y, 146, 30, "", 22, ui.INK))
	_text(details, 251, 186, 101, 42, "소속", 20, SUB)
	party_role = _text(details, 365, 186, 106, 42, "", 22, ui.INK)
	party_button = ui._button(details, "", func(): _show_party(selected_id), true)
	party_button.name = "PartyName"
	party_button.tooltip_text = "파티 구성 보기"
	party_button.position = Vector2(478, 185)
	party_button.size = Vector2(211, 44)
	party_count = _text(details, 696, 186, 70, 42, "", 22, BRASS, HORIZONTAL_ALIGNMENT_RIGHT)


func _section(y: int, title: String, line_start: int) -> void:
	var diamond := ColorRect.new()
	diamond.color = BRASS
	diamond.rotation = PI / 4
	_place(stats_box, diamond, 28, y + 10, 10, 10)
	_text(stats_box, 44, y, 167, 34, title, 24, ui.DARK_BROWN)
	_line(stats_box, line_start, y + 16, 766 - line_start, 2)


func _stats() -> void:
	_section(299 if stats_tab else 241, "기본 능력치", 189)
	for i: int in Game.data.attributes.size():
		var attr: Array = Game.data.attributes[i]
		var x := 27 + i % 4 * 192
		var y := 329 + int(i / 4) * 32 if stats_tab else 278 + int(i / 4) * 38
		_text(stats_box, x, y, 103, 36, attr[1], 22, SUB)
		stat_values[attr[0]] = _text(stats_box, x + 102, y, 55, 36, "", 24, ui.INK, HORIZONTAL_ALIGNMENT_RIGHT)
		if i % 4 != 3:
			_line(stats_box, x + 173, y + 8, 2, 20)


func _equipment(slots := SLOTS) -> void:
	_section(394 if stats_tab else 359, "착용 장비", 164)
	var i := 0
	for slot: String in slots:
		var x := 22 + i % 3 * 253
		var y := 428 + int(i / 3) * 71 if stats_tab else 406 + int(i / 3) * 80
		var box := _panel(stats_box, x, y, 66, 66, PALE, TRIM)
		var icon := _text(box, 1, 1, 64, 64, "", 24, SUB, HORIZONTAL_ALIGNMENT_CENTER)
		icon.draw.connect(_draw_item.bind(icon))
		gear_icons[slot] = icon
		_text(stats_box, x + 77, y + 1, 171, 28, slots[slot], 18, SUB)
		gear_names[slot] = _text(stats_box, x + 77, y + 28, 171, 35, "", 20, SUB)
		i += 1
