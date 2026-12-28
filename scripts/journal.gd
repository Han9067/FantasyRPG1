extends VBoxContainer

const Board := preload("res://scripts/quest_board.gd")
const TABS := ["퀘스트", "평판", "몬스터 도감", "통계"]
const PORTRAITS := ["slime", "slime_king", "goblin", "hobgoblin", "wolf", "gray_wolf", "boar", "redmane_boar", "giant_spider", "armored_spider", "blade_spider", "queen_spider", "bandit", "bandit_leader", "red_hood_bandit", "red_hood_bandit_leader", "skeleton", "skeleton_elite", "skeleton_knight", "death_knight", "orc"]
const PAPER := Color("#e3cca6")
const URGENT := Color("#9b3123")
const REPORT := Color("#225942")
var ui: Control
var tabs: HBoxContainer
var content: VBoxContainer
var track_buttons := {}


func setup(adventure: Control) -> void:
	ui = adventure
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs = ui._row(self)
	for index in TABS.size():
		var tab: Button = ui._button(tabs, TABS[index], show_tab.bind(index))
		tab.theme_type_variation = "CreatorChoice"
		tab.custom_minimum_size.y = 59
		tab.toggle_mode = true
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content = ui._scroll(self)
	show_tab(ui.journal_tab)


func show_tab(index: int) -> void:
	ui.journal_tab = index
	track_buttons.clear()
	for i in tabs.get_child_count():
		tabs.get_child(i).set_pressed_no_signal(i == index)
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	content.get_parent().scroll_vertical = 0
	var quests := Guild.active()
	var state := Guild.ledger()
	match index:
		0: _quests(quests)
		1: _reputation()
		2: _bestiary(state.get("kills", {}))
		3: _statistics(state)


func _grid(columns: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	content.add_child(grid)
	return grid


func _card(parent: Control, title: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", ui._style(ui.IVORY, ui.DARK_BROWN, 10, 2))
	parent.add_child(panel)
	var body: VBoxContainer = ui._column(panel)
	body.add_theme_constant_override("separation", 6)
	var heading: Label = ui._label(body, title, 33, ui.INK, true)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return body


func _row(parent: Control, key: String, value: Variant, width := 135, wrap := false) -> Label:
	var line: HBoxContainer = ui._row(parent)
	line.add_theme_constant_override("separation", 0)
	var caption: Label = ui._label(line, key, 27)
	caption.custom_minimum_size.x = width
	var detail: Label = ui._label(line, str(value).trim_suffix(".0"), 27, ui.INK, wrap)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for cell: Label in [caption, detail]:
		var style: StyleBoxFlat = ui._style(PAPER if cell == caption else ui.IVORY, ui.OCHRE, 7)
		style.set_corner_radius_all(0)
		style.content_margin_top = 5
		style.content_margin_bottom = 5
		if cell == detail:
			style.border_width_left = 0
		cell.add_theme_stylebox_override("normal", style)
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cell.size_flags_vertical = Control.SIZE_FILL
	return detail


func _due(q: Dictionary) -> float:
	# Only timed contracts still at risk of expiration need the player's attention.
	return INF if q.deadline < 0 or Guild.is_pending(q) else float(q.deadline)


func _quests(active: Dictionary) -> void:
	if active.is_empty():
		var empty: Label = ui._label(content, "진행 중인 퀘스트가 없습니다.", 32, ui.MUTED)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.custom_minimum_size.y = 120
		return
	var quests := active.values()
	quests.sort_custom(func(a, b): return _due(a) < _due(b))
	var grid := _grid(3)
	for q: Dictionary in quests:
		var title: String = Guild.title(q)
		var description := title
		match q.type:
			"letter": title = "편지 전달"
			"hunt":
				title = "몬스터 처치"
				description = "%s\n%d마리 처치" % [Game.data.monsters[q.kind].name, q.count]
			"loot":
				title = Board.TYPES.loot.label
				description = "%s\n%d개 납품" % [Game.data.items[q.item].name, q.count]
			"supply":
				title = Board.TYPES.supply.label
				description = "%s %d개 납품\n(현지 구매분 제외)" % [Game.data.items[q.item].name, q.count]
			"camp":
				description = "도적 요새의 도적과 도적 두목 전원 처치" if q.fort else title.trim_suffix(" 토벌") + "의 도적 전원 처치"
			"boss":
				title = Board.TYPES.boss.label
				var names := PackedStringArray()
				for kind: String in q.bosses:
					names.append(Game.data.monsters[kind].name)
				description = ", ".join(names) + ("\n중 1마리 처치" if names.size() > 1 else "\n1마리 처치")
			"dungeon":
				title = Board.TYPES.dungeon.label
				description = "최하층 정리 후 무사 귀환\n길들이기도 인정"
		var body := _card(grid, title)
		var difficulty := "★".repeat(int(q.stars))
		if q.has("rank"):
			difficulty = "%s등급  %s" % [q.rank, difficulty]
		var stars: Label = ui._label(body, difficulty, 33, ui.OCHRE)
		stars.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var summary: Label = ui._label(body, description, 30, ui.INK, true)
		summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		summary.custom_minimum_size.y = 66
		summary.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if q.type in ["hunt", "boss", "dungeon"] and q.has("region_name"):
			_row(body, "지역", q.region_name, 96, true)
		if q.type == "supply":
			_row(body, "공급지", Game.city(q.source).name + " 시장", 96, true)
		var reward := "%d 실링\n공헌도 %d\n평판 %d, 명성 %d" % [q.gold, q.points, q.points, q.points]
		if q.xp > 0:
			reward += "\n경험치 %d" % q.xp
		_row(body, "보상", reward, 96, true)
		var deadline := _row(body, "기한", Guild.deadline_label(q), 96)
		if deadline.text == "오늘 마감":
			deadline.add_theme_color_override("font_color", URGENT)
			deadline.get_theme_stylebox("normal").bg_color = Color("#ffdfcb")
		_row(body, "진행", Board.progress_text(q), 96)
		var location := _row(body, "보고", Game.city(q.origin).name + " 길드", 96, true)
		location.add_theme_color_override("font_color", REPORT)
		location.get_theme_stylebox("normal").bg_color = Color("#deebd1")
		_quest_actions(body, q)
	_update_tracking()


func _quest_actions(body: VBoxContainer, q: Dictionary) -> void:
	ui._spacer(body, false)
	var row: HBoxContainer = ui._row(body)
	var track: Button = ui._button(row, "추적", _toggle_track.bind(q))
	track.theme_type_variation = "CreatorChoice"
	track.toggle_mode = true
	track_buttons[q.id] = track
	var abandon: Button = ui._button(row, "포기", _confirm_abandon.bind(q))
	if ui.path == "field":
		abandon.disabled = true
		abandon.tooltip_text = "도시로 돌아간 뒤 의뢰를 포기할 수 있습니다."
		abandon.mouse_default_cursor_shape = Control.CURSOR_ARROW
	for button: Button in [track, abandon]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 24)
		button.custom_minimum_size.y = 46


func _update_tracking() -> void:
	var current: String = Guild.tracked().get("id", "")
	for id: String in track_buttons:
		var button: Button = track_buttons[id]
		button.text = "추적 해제" if id == current else "추적"
		button.set_pressed_no_signal(id == current)


func _toggle_track(q: Dictionary) -> void:
	Guild.toggle_track(q)
	_update_tracking()


func _confirm_abandon(q: Dictionary) -> void:
	if ui.path == "field":
		return
	var popup: PopupPanel = ui._skill_popup(get_window(), "quest_abandon")
	var body: VBoxContainer = ui._service_popup_body(popup, "의뢰 포기", true)
	body.add_theme_constant_override("separation", 18)
	var title: Label = ui._label(body, Guild.title(q), 28)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var warning := "포기하면 의뢰 진행 상황이 사라지고 보상을 받을 수 없습니다."
	if Guild.can_report(q):
		warning = "이미 목표를 달성했습니다. 포기하면 보상을 받을 수 없습니다."
	warning += "\n이번 달에는 이 의뢰를 다시 받을 수 없습니다."
	var notice: Label = ui._label(body, warning, 23, URGENT)
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row: HBoxContainer = ui._row(body)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var cancel: Button = ui._button(row, "취소", popup.hide)
	var confirm: Button = ui._button(row, "포기", func():
		popup.hide()
		if ui.path != "field" and Guild.abandon(q):
			Toast.post("%s 의뢰를 포기했습니다." % Guild.title(q))
			show_tab(0)
			ui._refresh_world_resources()
	)
	for button: Button in [cancel, confirm]:
		button.add_theme_font_size_override("font_size", 26)
		button.custom_minimum_size = Vector2(180, 52)
	ui._fit_service(popup)
	cancel.grab_focus()


func _reputation() -> void:
	var grid := _grid(5)
	for city: Dictionary in Game.data.map.cities:
		var rep := Game.city_reputation(int(city.id))
		var card := _card(grid, city.name)
		_row(card, "평판", rep.value, 76)
		_row(card, "단계", "%d단계" % rep.stage, 76)


func _statistics(state: Dictionary) -> void:
	var count := 0
	for amount in state.get("kills", {}).values():
		count += int(amount)
	_row(content, "몬스터 처치", "%d마리" % count, 240)
	_row(content, "완료 퀘스트", state.completed, 240)
	_row(content, "실패 퀘스트", state.failed, 240)
	_row(content, "누적 공헌도", state.contribution, 240)
	_row(content, "경과 일수", "%d일" % Game.player.elapsedDays, 240)


func _bestiary(kills: Dictionary) -> void:
	var grid := _grid(5)
	var monsters: Dictionary = Game.data.monsters
	var kinds := monsters.keys()
	kinds.sort_custom(func(a, b): return monsters[a].sheetOrder < monsters[b].sheetOrder)
	for kind: String in kinds:
		var unlocked: bool = kills.get(kind, 0) > 0
		var card: Button = ui._button(grid, monsters[kind].name, _monster_detail.bind(kind))
		card.disabled = not unlocked
		card.tooltip_text = monsters[kind].name if unlocked else "처치 후 해금"
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if unlocked else Control.CURSOR_ARROW
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size.y = 96
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.add_theme_font_size_override("font_size", 30)
		card.add_theme_color_override("font_color", ui.INK)
		card.add_theme_color_override("font_hover_color", ui.INK)
		card.add_theme_color_override("font_disabled_color", Color("#343331"))
		card.add_theme_stylebox_override("normal", ui._style(ui.IVORY, ui.DARK_BROWN, 8, 2))
		card.add_theme_stylebox_override("hover", ui._style(ui.GOLD, ui.DARK_BROWN, 8, 2))
		card.add_theme_stylebox_override("disabled", ui._style(Color("#b6b2aa"), Color("#68635d"), 8, 2))
		if kind in PORTRAITS:
			card.custom_minimum_size.y = 168
			card.text = ""
			var column: VBoxContainer = ui._column(card)
			column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			column.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
			column.add_theme_constant_override("separation", 0)
			var portrait := Portrait.new(kind)
			portrait.size_flags_vertical = Control.SIZE_EXPAND_FILL
			if not unlocked:
				portrait.modulate = Color(0.45, 0.45, 0.45)
			column.add_child(portrait)
			var label: Label = ui._label(column, monsters[kind].name, 30)
			label.custom_minimum_size.y = 48
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _combat_range(variants: Array[Dictionary], key: String) -> String:
	var low := int(variants[0][key])
	var high := low
	for stats in variants:
		low = mini(low, stats[key])
		high = maxi(high, stats[key])
	return str(low) if low == high else "%d~%d" % [low, high]


func _monster_detail(kind: String) -> void:
	if Guild.ledger().get("kills", {}).get(kind, 0) <= 0:
		return
	var monster: Dictionary = Game.data.monsters[kind]
	var a: Dictionary = monster.attributes
	var popup: PopupPanel = ui._modal("", get_window())
	ui._modal_scrim(get_window(), popup)
	var body: VBoxContainer = ui._service_popup_body(popup, "몬스터 정보", true)
	body.add_theme_constant_override("separation", 6)
	var header: HBoxContainer = ui._row(body)
	if kind in PORTRAITS:
		var portrait := Portrait.new(kind)
		portrait.custom_minimum_size = Vector2(140, 106)
		header.add_child(portrait)
	var identity: VBoxContainer = ui._column(header)
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.alignment = BoxContainer.ALIGNMENT_CENTER
	_row(identity, "이름", monster.name)
	_row(identity, "타입", monster.monsterType)
	var level: VBoxContainer = ui._column(header)
	level.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level.alignment = BoxContainer.ALIGNMENT_CENTER
	_row(level, "레벨", monster.level)
	_row(level, "테이밍", "가능" if monster.tameable else "불가능")

	var columns: HBoxContainer = ui._row(body)
	var details := _card(columns, "상세 정보")
	var pairs: HBoxContainer = ui._row(details)
	var combat: VBoxContainer = ui._column(pairs)
	var secondary: VBoxContainer = ui._column(pairs)
	for column: VBoxContainer in [combat, secondary]:
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 6)
	_row(combat, "HP", monster.max)
	_row(combat, "SP", a.end * 4)
	_row(combat, "MP", a.for * 4)
	var variants: Array[Dictionary] = []
	for weapon: String in Game.monster_weapons(kind):
		variants.append(Game.monster_stats(kind, weapon))
	if variants.is_empty():
		variants.append(Game.monster_stats(kind, ""))
	_row(combat, "공격력", _combat_range(variants, "damage"))
	_row(combat, "방어력", _combat_range(variants, "defense"))
	_row(combat, "마법 공격력", _combat_range(variants, "magicAttack"))
	_row(combat, "마법 방어력", _combat_range(variants, "magicDefense"))
	_row(secondary, "치명타 피해", "%d%%" % floori(a.agi / 4.0))
	_row(secondary, "치명타 확률", "%d%%" % floori(a.luk / 4.0))
	_row(secondary, "이동속도", "%d px/s" % floori(Game.field_walk_speed(a.agi)))
	_row(secondary, "발견력", a.luk * 2)
	_row(secondary, "HP 재생", "%d%%" % mini(20, 2 + floori(a.vit / 10.0)))
	_row(secondary, "MP 재생", "%d%%" % mini(20, 2 + floori(a.for / 10.0)))
	_row(secondary, "SP 재생", "%d%%" % mini(80, 40 + floori(a.end / 10.0) * 2))
	var resistance := PackedStringArray()
	for label: String in Game.MAGIC_ELEMENTS:
		var value := Game.resistance(monster, Game.MAGIC_ELEMENTS[label])
		resistance.append("%s %d%%" % [label, floori(value)])
	_row(details, "마법 저항", ", ".join(resistance))
	var attributes := _card(columns, "능력치")
	attributes.get_parent().size_flags_stretch_ratio = 0.5
	for stat: Array in Game.data.attributes:
		_row(attributes, stat[1], a[stat[0]])
	if not monster.trait.is_empty():
		_row(body, "특성", monster.trait, 150, true)
	var drops := PackedStringArray()
	for rule: Dictionary in Game.data.drops.get(kind, []):
		var item_name: String = "착용한 무기" if rule.type == Game.EQUIPPED_DROP else Game.data.items[rule.type].name
		if not drops.has(item_name):
			drops.append(item_name)
	_row(body, "드랍 아이템", ", ".join(drops) if not drops.is_empty() else "없음", 150, true)
	popup.popup_hide.connect(popup.queue_free)
	popup.wrap_controls = false
	popup.min_size = Vector2i(1078, 760)
	popup.popup_centered(popup.min_size)


class Portrait extends Control:
	const Field := preload("res://scripts/expedition.gd")
	var humanoid: Field.FieldHumanoid
	var frames: Array[Texture2D]
	var ground_shadow: Texture2D
	var time := 0.0
	var fps := Field.SLIME_FPS

	func _init(kind: String, equipped := "") -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		match kind:
			"goblin", "hobgoblin": humanoid = Field.FieldHumanoid.new(kind, equipped if not equipped.is_empty() else "mace")
			"skeleton", "skeleton_elite", "skeleton_knight", "death_knight", "orc": humanoid = Field.FieldHumanoid.new(kind, equipped)
			"bandit", "bandit_leader", "red_hood_bandit", "red_hood_bandit_leader":
				humanoid = Field.FieldHumanoid.new(kind, "bandit_axe" if kind == "red_hood_bandit" else "bandit_sword")
			"slime": frames = Field.SLIME_FRAMES
			"slime_king": frames = Field.SLIME_KING_FRAMES
			"wolf", "gray_wolf", "boar", "redmane_boar", "giant_spider", "armored_spider", "blade_spider", "queen_spider":
				frames = Field.FieldAnimal.frames_for(kind)
				ground_shadow = Field.FieldAnimal.shadow_for(kind)
				fps = Field.FieldAnimal.IDLE_FPS

	func _process(delta: float) -> void:
		if humanoid:
			humanoid.advance(Vector2.ZERO, Vector2.ZERO, Rect2(), false, delta)
		else:
			time = fmod(time + delta * fps, frames.size())
		queue_redraw()

	func _draw() -> void:
		var center := (size / 2).round()
		if humanoid:
			if humanoid.ground_shadow:
				var feet := center + Vector2(0, 29)
				humanoid.draw_ground_shadow(self, feet)
				humanoid.draw_rest(self, feet, Color.WHITE, true)
			elif humanoid.look.is_empty():
				humanoid.draw(self, center + Vector2(0, 22), Color.WHITE)
			else:
				var feet := center + Vector2(0, 25)
				Field.AdventurerPreview.draw_ground_shadow(self, feet + Vector2.DOWN * Field.OBJECT_SCALE, Field.OBJECT_SCALE)
				humanoid.draw_rest(self, feet, Color.WHITE, true)
		else:
			var image := frames[int(time)]
			var dimensions := image.get_size() * Field.OBJECT_SCALE
			if dimensions.x > size.x or dimensions.y > size.y:
				dimensions = (dimensions * minf(size.x / dimensions.x, size.y / dimensions.y)).floor()
			var frame_rect := Rect2(center - dimensions / 2, dimensions)
			if ground_shadow:
				draw_texture_rect(ground_shadow, frame_rect, false)
			draw_texture_rect(image, frame_rect, false)
