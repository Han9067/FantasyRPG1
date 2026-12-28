extends RefCounted

class KnightPortrait extends Control:
	var knight := preload("res://scripts/field_humanoid.gd").new(Game.raid.BOSS)

	func _process(delta: float) -> void:
		knight.advance(Vector2.ZERO, Vector2.ZERO, Rect2(), false, delta)
		queue_redraw()

	func _draw() -> void:
		var feet := Vector2(54, 86)
		knight.draw_ground_shadow(self, feet)
		knight.draw_rest(self, feet, Color.WHITE)

const GREEN := Color("#24643e")
const BLUE := Color("#295d85")
const RED := Color("#a62f22")
const GOLD := Color("#9b5a1c")
var ui: Control


func _init(owner: Control) -> void:
	ui = owner


func test_button() -> void:
	if Game.raid.state.is_empty():
		Game.raid.start()
	ui._service_popup("raid_test")


func show_notice() -> void:
	if ui.path != "city" or ui.fading or Game.raid.notice().is_empty() or ui._top_modal():
		return
	ui._service_popup("raid_alert")


func _action(parent: Control, caption: String, callback: Callable, primary := false) -> Button:
	var button: Button = ui._button(parent, caption, callback, primary)
	button.custom_minimum_size = Vector2(142, 54)
	button.add_theme_font_size_override("font_size", 25)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return button


func _line(parent: Control, text: String, px := 23, ink := Color("#63503a")) -> Label:
	var label: Label = ui._label(parent, text, px, ink)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _status() -> Array:
	var raid := Game.raid
	match raid.state.status:
		"standby": return ["출발 대기", BLUE]
		"expired": return ["기한 만료", RED]
	if raid.count() >= raid.MINIMUM:
		return ["출발 준비 완료" if raid.state.joined else "모집 완료", GREEN]
	return ["참여 중", BLUE] if raid.state.joined else ["모집 중", GOLD]


func _paper(body: VBoxContainer) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style: StyleBoxFlat = ui._style(ui.IVORY, Color("#ad7843"), 18, 2)
	style.corner_detail = 1
	style.anti_aliasing = false
	panel.add_theme_stylebox_override("panel", style)
	body.add_child(panel)
	var column: VBoxContainer = ui._column(panel)
	column.add_theme_constant_override("separation", 12)
	return column


func _summary(body: VBoxContainer) -> void:
	var raid := Game.raid
	var panel := _paper(body)
	var head: HBoxContainer = ui._row(panel)
	head.add_theme_constant_override("separation", 18)
	var frame := Control.new()
	frame.custom_minimum_size = Vector2(134, 138)
	head.add_child(frame)
	var portrait := KnightPortrait.new()
	portrait.scale = Vector2(1.5, 1.5)
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	frame.add_child(portrait)
	var title: VBoxContainer = ui._column(head)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var status := _status()
	ui._label(title, "레이드  ·  %s 길드" % raid.city_name(), 22, GOLD)
	ui._label(title, raid.TITLE, 32, ui.DARK_BROWN)
	ui._spacer(head)
	var badge := _line(head, status[0], 25, status[1])
	badge.custom_minimum_size.x = 170
	ui._separator(panel)
	var progress: HBoxContainer = ui._row(panel)
	_line(progress, "참여 %d명  /  최소 %d명" % [raid.count(), raid.MINIMUM], 25, ui.INK)
	ui._spacer(progress)
	if raid.active():
		_line(progress, "남은 기한  %d일" % raid.remaining(), 25, RED if raid.remaining() <= 10 else ui.INK)
	else:
		_line(progress, "기한 정지" if raid.state.status == "standby" else "모집 종료", 25, status[1])
	var meter := ProgressBar.new()
	meter.show_percentage = false
	meter.custom_minimum_size.y = 19
	meter.max_value = raid.MINIMUM
	meter.value = mini(raid.count(), raid.MINIMUM)
	meter.add_theme_stylebox_override("background", ui._style(Color("#dec7a5"), Color("#a77745"), 0))
	var fill := Color("#538456") if raid.count() >= raid.MINIMUM else Color("#d39a3d")
	meter.add_theme_stylebox_override("fill", ui._style(fill, fill, 0))
	panel.add_child(meter)


func board(body: VBoxContainer, popup: PopupPanel) -> void:
	var raid := Game.raid
	body.add_theme_constant_override("separation", 16)
	body.custom_minimum_size.x = 680
	_summary(body)
	var info := _paper(body)
	if raid.state.status == "expired":
		_line(info, "출발 기한이 지나 토벌이 종료되었습니다.", 25, RED)
		_line(info, "레이드 테스트에서 초기화할 수 있습니다.")
	elif raid.state.status == "standby":
		_line(info, "푸른 봉인실에서 전장 배치를 시험할 수 있습니다.", 25, GREEN)
		_line(info, "귀환하면 명단은 유지되고 소모품과 체력은 복구됩니다.", 22)
	else:
		_line(info, "모험가들과 함께 죽음의 기사를 처치하세요.", 25, ui.INK)
		_line(info, "참여 등급 제한 없음  ·  신청 후 취소 불가", 22)
		ui._separator(info)
		_line(info, "예상 보상   50,000실링   ·   공헌도 500   ·   평판 300", 22, GOLD)
		_line(info, "테스트 중에는 보상과 불이익이 적용되지 않습니다.", 20)
	var actions: HBoxContainer = ui._row(body)
	_action(actions, "참여 모험가 목록", ui._service_popup.bind("raid_roster", popup))
	if raid.can_enter():
		_action(actions, "전장 입장", ui.enter_raid, true)
		return
	var caption := "참여 신청"
	if raid.state.joined:
		caption = "참여 중"
	elif raid.active():
		var allies := raid.Muster.allies().size()
		if allies > 0:
			caption += "  (%d명)" % (1 + allies)
	if not raid.active():
		caption = _status()[0]
	var apply := _action(actions, caption, func():
		if popup.visible and Game.raid.join():
			ui._refresh_service(popup)
			Toast.post("죽음의 기사 토벌에 참여했습니다.")
	, raid.active() and not raid.state.joined)
	apply.disabled = not raid.active() or raid.state.joined


func controls(body: VBoxContainer, popup: PopupPanel) -> void:
	var raid := Game.raid
	body.add_theme_constant_override("separation", 14)
	body.custom_minimum_size.x = 680
	_summary(body)
	var hint := "%s 길드의 특수 퀘스트에서 참여를 신청하세요." % raid.city_name()
	if raid.state.status == "standby":
		hint = "같은 명단으로 푸른 봉인실에 다시 입장할 수 있습니다." if raid.local() else "%s에서 전장에 입장할 수 있습니다." % raid.city_name()
	elif not raid.active():
		hint = "다시 시험하려면 레이드를 초기화하세요."
	elif raid.state.joined:
		hint = "%s 길드에서 출발할 수 있습니다." % raid.city_name() if raid.ready() else "최소 인원이 모이면 출발 준비를 알려드립니다."
	_line(body, hint, 23, ui.INK)
	var row: HBoxContainer = ui._row(body)
	var full := not raid.active() or raid.count() >= raid.MINIMUM
	_action(row, "한 팀 추가", _test_action.bind(popup, "one")).disabled = full
	_action(row, "최소 인원 충족", _test_action.bind(popup, "fill")).disabled = full
	_action(row, "참여 모험가 목록", ui._service_popup.bind("raid_roster", popup))
	row = ui._row(body)
	for n: int in [10, 1, 0]:
		var label := "%d일 남기기" % n if n else "기한 만료"
		_action(row, label, _test_action.bind(popup, "shorten", n)).disabled = raid.remaining() <= n
	_line(body, "레이드 기한만 변경됩니다. 월드맵의 날짜는 그대로 유지됩니다.", 20)
	ui._separator(body)
	row = ui._row(body)
	_action(row, "레이드 초기화", _test_action.bind(popup, "reset"))
	if raid.can_enter():
		_action(row, "전장 입장", ui.enter_raid, true)
	_action(row, "확인", popup.hide, not raid.can_enter())


func _test_action(popup: PopupPanel, action: String, days := 0) -> void:
	if not popup.visible:
		return
	match action:
		"one", "fill":
			while Game.raid.count() < Game.raid.MINIMUM:
				if not Game.raid.recruit():
					Toast.post("현재 추가할 수 있는 모험가가 없습니다.")
					break
				if action == "one":
					break
		"shorten":
			Game.raid.shorten(days)
		"reset":
			Game.raid.reset()
			popup.hide()
			Toast.post("레이드 테스트를 초기화했습니다.")
			return
	ui._refresh_service(popup)


func dialog(popup: PopupPanel, section: String) -> void:
	var raid := Game.raid
	var kind: String = raid.notice() if section == "raid_alert" else section
	var title := "레이드 출발"
	var message := ""
	var extra := ""
	match kind:
		"ready":
			title = "레이드 출발 준비 완료"
			message = "죽음의 기사 토벌에 필요한 모험가가 모였습니다.\n%s 길드로 와 주세요." % raid.city_name()
		"warning", "last":
			title = "레이드 기한 임박"
			message = "죽음의 기사 토벌 기한이 얼마 남지 않았습니다.\n%s 길드에서 출발 준비를 확인하세요." % raid.city_name()
		"expired":
			title = "레이드 실패"
			message = "%s 길드의 토벌 기한이 지났습니다.\n테스트 중에는 불이익이 적용되지 않습니다." % raid.city_name()
			extra = raid.PENALTY_PREVIEW
		"raid_depart":
			message = "푸른 봉인실로 출발하시겠습니까?\n전장 시험 중에는 보상과 불이익이 없습니다."
			extra = "참여 %d명   ·   남은 기한 %d일   ·   귀환 시 체력과 소모품 복구" % [raid.count(), raid.remaining()]
	if section == "raid_alert":
		popup.popup_hide.connect(raid.acknowledge.bind(kind))
	popup.set_meta("dismiss_on_scrim", false)
	var body: VBoxContainer = ui._service_popup_body(popup, title)
	body.custom_minimum_size.x = 650
	body.add_theme_constant_override("separation", 15)
	var panel := _paper(body)
	_line(panel, message, 26, ui.INK).add_theme_constant_override("line_spacing", 10)
	ui._separator(panel)
	if extra.is_empty():
		extra = "참여 %d명   ·   남은 기한 %d일" % [raid.count(), raid.remaining()]
	_line(panel, extra, 22, RED if kind in ["warning", "last", "expired"] else GOLD)
	var actions: HBoxContainer = ui._row(body)
	actions.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if section == "raid_depart":
		_action(actions, "예", func():
			if popup.visible and Game.raid.depart():
				ui.enter_raid()
		, true)
		_action(actions, "아니오", func():
			if popup.visible:
				popup.hide()
				ui._service_popup("guild")
		)
	else:
		_action(actions, "확인", popup.hide, true)
