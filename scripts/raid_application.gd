extends "res://scripts/companion_art.gd"

const Portrait := preload("res://scripts/raid_ui.gd").KnightPortrait
const Profiles := preload("res://scripts/companion_profiles.gd")
const WINDOW_SIZE := Vector2i(1126, 851)
const WIDTH := 1084
const FOCUS := Color("#f3f7df")
const LEADER := Color("#fff2ce")
const OCHRE := Color("#8c4d17")

var popup: PopupPanel
var candidates: Array[Dictionary] = []
var selected := []
var required := 0
var names := {}
var eligible := []
var contract: Dictionary
var initial_count: int


func setup(adventure: Control, window: PopupPanel) -> void:
	ui = adventure
	popup = window
	var title := "레이드 참여 현황" if Game.raid.party_locked() else "레이드 참여 신청"
	var body: VBoxContainer = ui._service_popup_body(popup, title, true)
	body.add_child(self)
	name = "RaidApplication"
	texture_filter = TEXTURE_FILTER_NEAREST
	custom_minimum_size = Vector2(WIDTH, 734)
	var raid := Game.raid
	contract = raid.state
	initial_count = raid.count()
	eligible = raid.Muster.allies()
	required = raid.companion_slots(eligible)
	if raid.party_locked():
		selected = contract.allies.duplicate()
	elif eligible.size() == required:
		selected = eligible.duplicate()
	candidates.append(Profiles.profile())
	for row: Dictionary in Game.social.member_rows():
		var hero := Profiles.profile(row)
		hero.id = raid.Muster.member_key(row)
		names[hero.id] = hero.name
		candidates.append(hero)
	_render()


func _paper(parent: Control, x: int, y: int, w: int, h: int, fill := PAPER, edge := TRIM, stroke := 2) -> Panel:
	var p := _panel(parent, x, y, w, h, fill, edge)
	var style := p.get_theme_stylebox("panel") as StyleBoxFlat
	style.anti_aliasing = false
	style.corner_detail = 1
	style.set_corner_radius_all(5)
	style.set_border_width_all(stroke)
	return p


func _summary() -> void:
	var raid := Game.raid
	var bar := _paper(self, 0, 0, WIDTH, 143)
	var knight := Portrait.new()
	knight.scale = Vector2.ONE * 1.38
	knight.position = Vector2(0, 3)
	bar.add_child(knight)
	_text(bar, 152, 16, 330, 36, "%s 모험가 길드" % raid.city_name(), 22, OCHRE)
	_text(bar, 151, 52, 330, 48, raid.TITLE, 33, DARK)
	_text(bar, 153, 99, 320, 32, "남은 기한  %d일" % raid.remaining(), 20, SUB)
	_line(bar, 486, 20, 2, 103)
	_text(bar, 517, 16, 220, 40, "참여 인원", 24, DARK)
	_text(bar, 733, 13, 319, 43, "%d / %d명" % [initial_count, raid.capacity()], 30, DARK, RIGHT)
	var incoming := 0 if contract.joined else selected.size() + 1
	for i in raid.capacity():
		var fill := Color("#f3e4c4")
		if i < initial_count:
			fill = GREEN if contract.joined and i >= contract.npcs.size() else Color("#aa7339")
		elif i < initial_count + incoming:
			fill = Color("#518355")
		var x := floori(540.0 * i / raid.capacity())
		var width := floori(540.0 * (i + 1) / raid.capacity()) - x - 5
		var slot := _paper(bar, 517 + x, 66, width, 20, fill, Color("#aa8252"), 1)
		slot.get_theme_stylebox("panel").set_corner_radius_all(0)
	var remaining := "남은 자리  %d명" % raid.vacancies()
	if contract.joined and raid.vacancies() == 0:
		remaining = "출발 대기" if raid.can_enter() else "모집 마감"
	var label := "내 일행  %d명" % (selected.size() + 1) if contract.joined else "이번 신청  +%d명" % incoming
	_text(bar, 517, 94, 245, 36, remaining, 22, OCHRE)
	_text(bar, 733, 94, 319, 36, label, 22, GREEN, RIGHT)


func _render() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_summary()
	if contract.joined:
		_overview()
		return
	var solo := Game.raid.vacancies() == 1
	var choosing := required > 0 and required < eligible.size()
	var heading := "본인만 신청합니다." if required == 0 else "일행 %d명이 함께 참여합니다." % (required + 1)
	var remaining := Game.raid.vacancies() - required - 1
	var hint := "신청하면 모집이 마감됩니다." if remaining == 0 else "나머지 %d명은 길드에서 모집합니다." % remaining
	if choosing:
		heading = "함께 출전할 동료를 %d명 선택하세요." % required
		hint = "선택한 동료   %d / %d명" % [selected.size(), required]
	elif solo:
		heading = "한 자리만 남아 본인만 신청할 수 있습니다."
		if candidates.size() > 1:
			hint = "동료 %d명은 파티에 남습니다." % (candidates.size() - 1)
	_mark(self, 12, 169, "crown", OCHRE)
	_text(self, 54, 153, 594, 54, heading, 25, DARK)
	_text(self, 618, 153, 453, 54, hint, 21, SUB, RIGHT)
	if solo and candidates.size() > 1:
		_member(candidates[0], 0, false)
		_home_party()
	else:
		var offset := (4 - candidates.size()) * 137
		for i in candidates.size():
			_member(candidates[i], offset + i * 274, choosing)
	var note := _paper(self, 0, 550, WIDTH, 98, PALE)
	_mark(note, 24, 16, "paw", RUST)
	_text(note, 61, 5, 1005, 44, "길들인 몬스터는 레이드에 참여할 수 없습니다.", 22, RUST)
	_mark(note, 26, 54, "lock", OCHRE)
	_text(note, 61, 45, 1005, 44, "신청 후에는 취소할 수 없으며, 레이드가 끝날 때까지 파티원을 변경할 수 없습니다.", 22, SUB)
	_button(self, 0, 668, 238, 66, "취소", popup.hide, "normal", 24)
	var summary := "신청 후   %d / %d명" % [initial_count + required + 1, Game.raid.capacity()]
	var complete := selected.size() == required
	if not complete:
		summary = "동료 %d명을 더 선택하세요." % (required - selected.size())
	elif choosing and required == 1:
		summary = "%s  +  %s    ·    %s" % [candidates[0].name, names[selected[0]], summary]
	_text(self, 242, 668, 505, 66, summary, 22 if summary.length() <= 26 else 18, GREEN if complete else SUB, CENTER)
	var label := "혼자 신청" if not required else "%d명 신청" % (1 + required)
	var submit := _button(self, 750, 668, 334, 66, label, _submit, "gold", 26)
	submit.name = "SubmitRaid"
	submit.disabled = not complete


func _overview() -> void:
	_mark(self, 12, 169, "crown", OCHRE)
	_text(self, 54, 153, 594, 54, "내 파티의 레이드 참여 현황", 25, DARK)
	_text(self, 618, 153, 453, 54, "참여 %d명  /  파티원 %d명" % [1 + selected.size(), candidates.size()], 21, SUB, RIGHT)
	var offset := (4 - candidates.size()) * 137
	for i in candidates.size():
		_member(candidates[i], offset + i * 274, false)
	var note := _paper(self, 0, 550, WIDTH, 98, PALE)
	_mark(note, 26, 17, "lock", OCHRE)
	_text(note, 61, 5, 1005, 44, "파티 편성이 잠겼습니다. 레이드에 불참하는 동료도 기존 파티에 남습니다.", 22, SUB)
	var hint := "길드에서 나머지 %d명을 모집합니다. 정원이 차면 출발 안내를 받습니다." % Game.raid.vacancies()
	if Game.raid.vacancies() == 0:
		hint = "특수 퀘스트에서 전장에 다시 입장할 수 있습니다." if Game.raid.can_enter() else "모집이 끝났습니다. 월드맵에서 안내를 확인하고 길드에서 출발하세요."
	_text(note, 61, 45, 1005, 44, hint, 22, GREEN)
	_button(self, 0, 668, 344, 66, "참여 모험가 목록", ui._service_popup.bind("raid_roster", popup))
	_button(self, 370, 668, 344, 66, "동료 확인", ui._service_popup.bind("companions", popup)).name = "ReviewParty"
	_button(self, 740, 668, 344, 66, "확인", popup.hide, "gold", 25)


func _member(hero: Dictionary, x: int, choosing: bool) -> void:
	var chosen: bool = hero.id in selected
	var fill := LEADER if hero.me else (FOCUS if chosen else LIGHT)
	var border := OCHRE if hero.me else (GREEN if chosen else TRIM)
	var card := _paper(self, x, 212, 262, 324, fill, border, 3 if hero.me or chosen else 2)
	_mark(card, 18, 17, "crown" if hero.me else "person", border if hero.me or chosen else SUB)
	_text(card, 54, 7, 201, 44, hero.name, 25, DARK)
	_line(card, 16, 54, 230, 2)
	Profiles.avatar(card, hero, 11, 58, 240, 163, 4)
	var kind: String = Game.data.items.get(hero.equipment.get("left", ""), {}).get("kind", "")
	var role: String = Game.AdventurerRoster.ROLES.get(kind, "모험가")
	_text(card, 8, 220, 246, 36, "Lv.%d   %s" % [hero.level, role] if hero.known else role, 20, SUB, CENTER)
	if contract.joined:
		var joined: bool = hero.me or chosen
		var ink := GREEN if joined else SUB
		var tag := _paper(card, 15, 264, 232, 46, FOCUS if joined else PALE, ink)
		_text(tag, 0, 0, 232, 46, "레이드 참여" if joined else "레이드 불참", 21, ink, CENTER)
	elif hero.me or chosen:
		var flag := _paper(card, 15, 264, 232, 46, border, border)
		var status := "본인 고정" if hero.me else ("선택됨" if choosing else "함께 신청")
		_mark(flag, 50 if status.length() > 3 else 62, 11, "lock" if hero.me else "check", LIGHT)
		_text(flag, 38, 0, 194, 46, status, 21, LIGHT, CENTER)
	elif hero.id not in eligible:
		_text(card, 10, 264, 242, 46, "참여 불가", 21, RUST, CENTER)
	else:
		_button(card, 15, 264, 232, 46, "선택", Callable(), "ivory", 22).mouse_filter = MOUSE_FILTER_IGNORE
	if choosing and hero.id in eligible:
		var hit := _target(card, Rect2(Vector2.ZERO, card.size), _pick.bind(hero.id), hero.name + (" 선택 해제" if chosen else " 선택"))
		hit.name = "Pick_" + hero.id


func _home_party() -> void:
	var panel := _paper(self, 274, 212, 810, 324, PALE)
	_text(panel, 24, 7, 762, 44, "이번 레이드에 동행하지 않는 파티원", 23, SUB)
	_line(panel, 20, 54, 770, 2)
	var width := floori(786.0 / (candidates.size() - 1))
	for i in range(1, candidates.size()):
		var x := 12 + width * (i - 1)
		if i > 1:
			_line(panel, x, 84, 2, 203)
		Profiles.avatar(panel, candidates[i], x, 66, width, 165, 4)
		_text(panel, x, 235, width, 46, candidates[i].name, 24, SUB, CENTER)


func _pick(id: String) -> void:
	if id in selected:
		selected.erase(id)
	else:
		if required == 1:
			selected.clear()
		if selected.size() >= required:
			Toast.post("선택한 동료를 먼저 해제하세요.")
			return
		selected.append(id)
	_render()


func _submit() -> void:
	if not popup.visible:
		return
	var raid := Game.raid
	if is_same(contract, raid.state) and raid.count() == initial_count and raid.join(selected):
		ui._refresh_service(popup)
		return
	Toast.post("참여 인원과 동료 상태를 다시 확인하세요.")
	popup.hide()
