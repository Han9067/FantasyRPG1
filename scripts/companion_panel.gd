extends "res://scripts/pet_details.gd"

const Profiles := preload("res://scripts/companion_profiles.gd")
const SettlementPanel := preload("res://scripts/settlement_panel.gd")
const Dialog := preload("res://scripts/square_dialog.gd")
const LOCK_HEIGHT := 67
const WINDOW_SIZE := Vector2i(1326, 938)

# Only the player and hired adventurers have party slots. Pet indices are local
# to each owner, including when several animals have the same name and species.
var members: Array[Dictionary] = []
var selected := 0
var monster_tab := false
var pet_index := 0
var board: Control


func setup(adventure: Control) -> void:
	ui = adventure
	pet_changed.connect(_render)
	name = "CompanionPanel"
	texture_filter = TEXTURE_FILTER_NEAREST
	custom_minimum_size = Vector2(1284, 821 + (LOCK_HEIGHT if Game.raid.party_locked() else 0))
	_read_party()
	show_member(1 if members.size() > 1 else 0)


func _read_party() -> void:
	members.clear()
	var leader := Profiles.profile()
	leader.pets = Game.social.pets()
	members.append(leader)
	for row: Dictionary in Game.social.member_rows():
		var live := {}
		if ui.path == "field" and ui.field != null:
			live = ui.field.party.member(row.id)
		var person := Profiles.profile(row, live)
		person.record = row.entry
		person.pets = Game.social.pets(row.id) if person.known else []
		members.append(person)


func show_member(index: int) -> void:
	monster_tab = false
	selected = clampi(index, 0, members.size() - 1)
	_render()


func show_pet(owner_index: int, index := 0) -> void:
	monster_tab = true
	selected = clampi(owner_index, 0, members.size() - 1)
	if members[selected].pets.is_empty():
		for i in members.size():
			if not members[i].pets.is_empty():
				selected = i
				break
	pet_index = clampi(index, 0, maxi(0, members[selected].pets.size() - 1))
	_render()


func _render() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var offset := 0
	if Game.raid.party_locked():
		offset = LOCK_HEIGHT
		var bar := _panel(self, 0, 0, 1284, 55, PALE, TRIM)
		bar.name = "RaidPartyLock"
		_mark(bar, 20, 13, "lock", BRASS)
		_text(bar, 57, 0, 180, 55, "파티 편성 잠금", 23, BRASS)
		_line(bar, 245, 11, 2, 33)
		_text(bar, 269, 0, 752, 55, "%s이 끝날 때까지 영입과 헤어지기가 제한됩니다." % Game.raid.TITLE, 21, SUB)
		_text(bar, 1024, 0, 240, 55, "레이드 참여  %d명" % (1 + Game.raid.state.allies.size()), 22, GREEN, RIGHT)
	for i in 2:
		var pet := i == 1
		var chosen := monster_tab == pet
		var action := show_pet.bind(0, 0) if pet else show_member.bind(selected)
		var button := _button(self, i * 648, offset, 636, 55, "", action, "gold" if chosen else "normal")
		button.name = "MonsterTab" if pet else "PartyTab"
		var foreground := DARK if chosen else LIGHT
		var x := 261 if pet else 273
		_mark(button, x, 16, "paw" if pet else "person", foreground)
		var caption := _text(button, x + 38, 0, 146, 55, "몬스터" if pet else "파티", 27, foreground)
		button.accessibility_name = caption.text
		if pet and Growth.available():
			_pet_dot(button, 388, 18)
	board = Control.new()
	_place(self, board, 0, 68 + offset, 1284, 753)
	var details := _panel(board, 824, 0, 460, 753, PAPER, DARK)
	if monster_tab:
		_monsters()
		if members[selected].pets.is_empty():
			_heading(details, "몬스터 정보")
			_text(details, 0, 334, 460, 63, "선택할 몬스터가 없습니다.", 23, SUB, CENTER)
		else:
			_pet_info(details, members[selected].pets[pet_index])
	else:
		_party()
		_member_info(details, members[selected])


func _party() -> void:
	var grid := _panel(board, 0, 0, 810, 753, PAPER, DARK)
	_heading(grid, "파티 구성")
	_text(grid, 166, 12, 94, 38, "%d / %d" % [members.size(), Game.social.LIMIT], 24, BRASS, CENTER)
	_loot_controls(grid)
	for i in Game.social.LIMIT:
		var x := 16 + 396 * (i % 2)
		var y := 65 + 343 * int(i / 2)
		if i < members.size():
			_member_card(_card(grid, x, y, 382, 328, i == selected), i)
		else:
			var empty := _panel(grid, x, y, 382, 328, Color("#efdeba"), Color("#c6a476"))
			_line(empty, 167, 101, 48, 6)
			_line(empty, 188, 80, 6, 48)
			_text(empty, 0, 146, 382, 47, "빈자리", 28, SUB, CENTER)
			_text(empty, 0, 205, 382, 38, "레이드 참여 중에는 영입할 수 없습니다." if Game.raid.party_locked() else "광장에서 동료를 영입하세요.", 21, SUB, CENTER)


func _member_card(card: Panel, index: int) -> void:
	var hero := members[index]
	_mark(card, 18, 21, "crown" if hero.me else "person", Color("#6f411c") if hero.me else BLUE)
	_text(card, 55, 8, 206, 48, hero.name, 28, ui.INK)
	_text(card, 266, 8, 99, 48, "Lv.%d" % hero.level if hero.known else "", 23, SUB, RIGHT)
	if hero.me and hero.name.length() <= 4:
		var badge := _panel(card, 60 + 29 * hero.name.length(), 15, 88, 35, Color("#fae5b2"), TRIM)
		_text(badge, 0, -1, 88, 35, "파티장", 18, BRASS, CENTER)
	_line(card, 17, 62, 348, 2)
	if Game.raid.party_locked():
		var key_id: String = hero.id if not hero.id.is_empty() else "member:%d" % (index - 1)
		var enrolled: bool = hero.me or key_id in Game.raid.state.allies
		_tag(card, 17, 69, 142, "레이드 참여" if enrolled else "레이드 불참", enrolled)
		Profiles.avatar(card, hero, 7, 95 if hero.me else 107, 170, 88, 3)
	else:
		Profiles.avatar(card, hero, 7, 45 if hero.me else 66, 170, 133, 4)
	if hero.known:
		var person: Dictionary = Game.player if hero.me else hero.npc
		_text(card, 7, 195, 170, 26, Game.CombatStyle.style_name(person), 19, SUB, CENTER)
		_text(card, 7, 220, 170, 28, Game.CombatStyle.weapon_name(person), 21, GREEN, CENTER)
		for i in 3:
			var y := 74 + 61 * i
			_text(card, 188, y, 46, 31, ["HP", "SP", "MP"][i], 21, METER_COLORS[i][3])
			_text(card, 229, y, 133, 31, "%d / %d" % [hero.current[i], hero.maxima[i]], 20, ui.INK, RIGHT)
			_gauge(card, 188, y + 34, 174, 16, i, hero.current[i], hero.maxima[i])
	else:
		_text(card, 178, 141, 187, 40, "인물 정보 없음", 21, SUB, CENTER)
	_line(card, 17, 257, 348, 2)
	var key: String = hero.equipment.get("left", "")
	_item(card, 14, 264, 50, key)
	_text(card, 75, 263, 173, 54, Game.data.items.get(key, {}).get("name", "맨손" if hero.known else "—"), 21, ui.INK)
	_line(card, 250, 273, 2, 35)
	var count: int = hero.pets.size()
	_mark(card, 267, 280, "paw", GREEN if count else SUB)
	_text(card, 299, 266, 78, 49, "%d마리" % count, 20, GREEN if count else SUB)
	_target(card, Rect2(Vector2.ZERO, card.size), show_member.bind(index), hero.name).name = "Member%d" % index
	if count:
		_target(card, Rect2(253, 260, 123, 63), show_pet.bind(index, 0), "길들인 몬스터 보기")


func _member_info(p: Panel, hero: Dictionary) -> void:
	_heading(p, "모험가 정보" if hero.me else "동료 정보")
	_line(p, 200, 32, 115, 2)
	var role := "파티장" if hero.me else "파티원"
	if hero.known and not hero.me and hero.current[0] == 0:
		role = "전투 불능"
	_tag(p, 332, 14, 106, role, hero.me)
	var photo := _panel(p, 20, 60, 186, 138, PALE, TRIM)
	Profiles.avatar(photo, hero, 4, 0, 178, 114 if hero.me else 138, 4)
	_text(p, 226, 54, 211, 44, hero.name, 32, ui.INK)
	if hero.known:
		_text(p, 226, 96, 210, 35, "Lv.%d" % hero.level, 24, SUB)
		_line(p, 226, 132, 210, 2)
		var grade := "모험가 %s등급" % hero.adventurerRank if hero.adventurerRank in Game.GRADES and hero.adventurerRank.length() == 1 else "길드 미가입"
		_text(p, 226, 134, 210, 35, grade, 23, BLUE)
		var age := "%d세" % hero.age
		_text(p, 226, 166, 210, 35, age if hero.me else age + " · " + hero.personality, 22, SUB)
		var person: Dictionary = Game.player if hero.me else hero.npc
		var band := _panel(p, 20, 207, 420, 40, Color("#f8e6bd"), TRIM)
		_text(band, 9, 0, 78, 40, "전투 성향", 17, SUB)
		_text(band, 89, 0, 100, 40, Game.CombatStyle.style_name(person), 19, GREEN).name = "MemberStyle"
		_line(band, 191, 8, 2, 24)
		_text(band, 201, 0, 116, 40, "선호하는 무기", 17, SUB)
		_text(band, 319, 0, 99, 40, Game.CombatStyle.weapon_name(person), 19, GREEN).name = "MemberPreference"
		_text(p, 24, 248, 128, 34, "경험치", 21, SUB)
		_text(p, 158, 248, 278, 34, str(hero.experience), 22, ui.INK, RIGHT).name = "MemberExperience"
		if hero.me:
			_resource(p, 282, "체력", hero.current[0], hero.maxima[0])
		else:
			_resource(p, 282, "호감도", Game.social.score(hero.id), 100)
		_gear(p, hero.equipment)
		var link := _button(p, 20, 584, 293, 57, "", show_pet.bind(selected, 0), "ivory")
		link.name = "MemberPets"
		link.accessibility_name = "길들인 몬스터 보기"
		_mark(link, 16, 17, "paw")
		_text(link, 54, 0, 159, 57, "길들인 몬스터", 21, DARK)
		_text(link, 193, 0, 64, 57, "%d마리" % hero.pets.size(), 20, GREEN, RIGHT)
		_button(p, 323, 584, 117, 57, "가방", _open_bag.bind(hero), "ivory").name = "CarrierBag"
		if not hero.pets.is_empty():
			_text(link, 259, 0, 29, 57, ">", 22, BRASS, CENTER)
		else:
			link.disabled = true
			link.mouse_default_cursor_shape = CURSOR_ARROW
	else:
		_text(p, 0, 344, 460, 70, "이전 여정에 이름만 남아 있습니다.", 22, SUB, CENTER)
	_line(p, 20, 655, 420, 2)
	if hero.me:
		_button(p, 97, 673, 266, 58, "캐릭터 정보", ui._service_popup.bind("character"), "gold", 25)
	else:
		_removal_button(p, false)
		var detail := _button(p, 226, 673, 214, 58, "상세 정보", Profiles.show_detail.bind(ui, get_window(), hero), "gold", 26)
		detail.disabled = not hero.known
		detail.name = "MemberDetail"


func _gear(p: Panel, gear: Dictionary) -> void:
	_heading(p, "주요 장비", 348)
	_line(p, 170, 364, 267, 2)
	var offhand: bool = gear.has("right") and gear.right != "arrow"
	for i in 3:
		var key: String = gear.get(["left", "right" if offhand else "head", "body"][i], "")
		var y := 392 + i * 62
		var icon := _panel(p, 20, y, 56, 56, PALE, TRIM)
		_item(icon, 1, 1, 54, key)
		_text(p, 95, y, 95, 56, ["무기 1", "무기 2" if offhand else "투구", "갑옷"][i], 21, SUB)
		_text(p, 175, y, 263, 56, Game.data.items.get(key, {}).get("name", "없음"), 22, ui.INK, RIGHT)
		if i < 2:
			_line(p, 95, y + 59, 340, 2)


func _monsters() -> void:
	var mine := _panel(board, 0, 0, 810, 280, PAPER, DARK)
	var other := _panel(board, 0, 294, 810, 459, PAPER, DARK)
	var own_count: int = members[0].pets.size()
	var charm: int = Game.player.attributes.cha
	var limit := Game.Pets.capacity(charm)
	_heading(mine, "내가 길들인 몬스터")
	var count_text := "보유 %d마리 · 한도 %d마리" % [own_count, limit]
	_text(mine, 272, 12, 249, 38, count_text, 21, BRASS, CENTER).name = "PetCapacity"
	# Old rosters with more than three pets use the right edge for page controls.
	if own_count <= 3:
		var hint := "매력 %d  ·  최대 한도 도달" % charm
		if own_count > limit:
			hint = "기존 몬스터 유지"
		elif limit < Game.Pets.MAX_PETS:
			hint = "매력 %d  ·  %d부터 %d마리" % [charm, (limit + 1) * Game.Pets.CHARM_STEP, limit + 1]
		_line(mine, 528, 31, 29, 2)
		_text(mine, 562, 12, 225, 38, hint, 19, SUB, RIGHT)
	if own_count == 0:
		_text(mine, 0, 128, 810, 54, "아직 길들인 몬스터가 없습니다.", 23, SUB, CENTER)
	else:
		_pet_page(mine, 0, 0)
	var total := 0
	for i in range(1, members.size()):
		total += members[i].pets.size()
	_heading(other, "동료가 길들인 몬스터", 17)
	_text(other, 285, 17, 95, 38, "%d마리" % total, 23, BRASS, CENTER)
	_line(other, 384, 36, 403, 2)
	if members.size() == 1:
		_text(other, 0, 215, 810, 60, "함께하는 파티원이 없습니다.", 23, SUB, CENTER)
	for i in range(1, members.size()):
		var hero := members[i]
		var pad := 30 if members.size() < 4 else 0
		var focus := selected == i
		var count: int = hero.pets.size()
		var row := _panel(other, 16, 73 + (i - 1) * (125 + pad * 2), 778, 116 + pad * 2,
			Color("#f8e2af") if focus else Color("#f5e4c2"), BRASS if focus else TRIM)
		Profiles.avatar(row, hero, 11, 1 + pad, 87, 114, 3)
		_text(row, 106, 12 + pad, 117, 44, hero.name, 22, ui.INK)
		_mark(row, 106, 67 + pad, "paw", GREEN if count else SUB)
		_text(row, 139, 57 + pad, 87, 41, "%d마리" % count, 20, GREEN if count else SUB)
		_line(row, 223, 13, 2, 90 + pad * 2)
		_target(row, Rect2(0, 0, 222, row.size.y), show_member.bind(i), hero.name)
		if count:
			_pet_page(row, i, pad)
		else:
			_text(row, 238, 0, 522, row.size.y, "길들인 몬스터가 없습니다.", 22, SUB, CENTER)


# Page the display, not the inventory. No pet is reassigned or hidden by a cap.
func _pet_page(parent: Panel, who: int, pad: int) -> void:
	var pets: Array = members[who].pets
	var mine := who == 0
	var limit := 3 if mine else 2
	var page := int(pet_index / limit) if selected == who else 0
	var pages := ceili(float(pets.size()) / limit)
	var width := 250 if mine else (263 if pages == 1 else 219)
	if pages > 1:
		var last := _button(parent, 598 if mine else 229, 10 if mine else 31 + pad, 42, 44,
			"<", show_pet.bind(who, (page - 1) * limit))
		var next := _button(parent, 749 if mine else 731, 10 if mine else 31 + pad, 42, 44,
			">", show_pet.bind(who, (page + 1) * limit))
		last.disabled = page == 0
		next.disabled = page == pages - 1
		if mine:
			_text(parent, 640, 10, 109, 44, "%d / %d" % [page + 1, pages], 21, SUB, CENTER)
	for slot in limit:
		var index := page * limit + slot
		if index >= pets.size():
			break
		var x := 16 + 264 * slot if mine else (236 if pages == 1 else 275) + slot * (width + 8)
		var row := _card(parent, x, 62 if mine else pad + 7, width, 201 if mine else 102, selected == who and index == pet_index)
		var pet: Dictionary = pets[index]
		var species: Dictionary = Game.data.monsters.get(pet.get("kind", ""), {})
		var caption := _pet_name(pet)
		var level := "Lv.%d" % pet.get("level", species.get("level", 0))
		if mine and Growth.ready(pet):
			_pet_dot(row,211,16)
		if mine:
			_pet_art(row, pet, 5, 6, 240, 139, 2)
			_line(row, 14, 147, 222, 2)
			_text(row, 12, 150, 148, 45, caption, 18 if caption.length() > 7 else (20 if caption.length() > 5 else 24), ui.INK)
			_text(row, 160, 151, 78, 44, level, 20, SUB, RIGHT)
		else:
			var text_x := 106 if pages == 1 else 78
			_pet_art(row, pet, 6, 5, text_x - 4, 92, 1.5)
			_text(row, text_x, 11, width - text_x - 5, 46, caption, 19 if caption.length() > 5 else 23, ui.INK, CENTER)
			_text(row, text_x, 56, width - text_x - 5, 38, level, 20, SUB, CENTER)
		_target(row, Rect2(Vector2.ZERO, row.size), show_pet.bind(who, index), caption).name = "Pet%d_%d" % [who, index]


func _pet_name(pet: Dictionary) -> String:
	var label: String = pet.get("name", "")
	return label if not label.is_empty() else Game.data.monsters.get(pet.get("kind", ""), {}).get("name", "몬스터")


func _pet_info(p: Panel, pet: Dictionary) -> void:
	var hero := members[selected]
	_heading(p, "몬스터 정보")
	_line(p, 205, 32, 73, 2)
	_tag(p, 292, 14, 148, "내 몬스터" if hero.me else "동료 몬스터", hero.me)
	if Game.data.monsters.has(pet.get("kind", "")):
		var health: float = pet.get("hp", Growth.maximum(pet))
		if ui.path == "field":
			var key: Variant = ui.field.FieldParty.pet_key(hero.id, pet_index) if ui.field.testing else ui.field.party.slot(hero.id, pet)
			health = ui.field.companion_hp.get(key, health)
		_growth_info(p,pet,hero.me,_pet_name(pet),health)
	else:
		_text(p, 0, 326, 460, 60, "몬스터 정보를 찾을 수 없습니다.", 22, SUB, CENTER)
	var owner_box := _panel(p, 20, 626, 420, 106, PALE, TRIM)
	Profiles.avatar(owner_box, hero, 10, 0, 87, 106, 3)
	_text(owner_box, 110, 8, 147, 41, "길들인 모험가", 19, SUB)
	_text(owner_box, 110, 48, 145, 47, hero.name + (" (나)" if hero.me else ""), 23, ui.INK)
	if hero.me:
		_removal_button(owner_box, true)
	else:
		_button(owner_box, 263, 27, 143, 53, "동료 정보", show_member.bind(selected), "normal", 22)


func _removal_button(parent: Panel, pet: bool) -> void:
	var button := _button(parent, 263 if pet else 20, 27 if pet else 673, 143 if pet else 194,
		53 if pet else 58, "풀어주기" if pet else "헤어지기", _confirm_removal.bind(pet), "danger", 22 if pet else 24)
	button.name = "ReleasePet" if pet else "DismissMember"
	button.tooltip_text = Game.social.manage_block(ui.path == "city")
	if not pet and selected > 0 and Game.loot.owes(members[selected].id):
		button.tooltip_text = "이 동료가 참여한 탐험의 전리품을 먼저 정산하세요."
	button.disabled = not button.tooltip_text.is_empty()


func _confirm_removal(pet: bool) -> void:
	if not is_inside_tree() or selected < 0 or (selected == 0) != pet or pet != monster_tab:
		return
	if not Game.social.manage_block(ui.path == "city").is_empty():
		return
	var hero := members[selected]
	var index := pet_index if pet else selected - 1
	var entry: Variant = hero.pets[index] if pet else hero.record
	var caption: String = _pet_name(entry) if pet else hero.name
	var popup: PopupPanel = ui._skill_popup(get_window(), "companion_confirm")
	var body: Control = ui._service_popup_body(popup, "몬스터 풀어주기" if pet else "동료와 헤어지기", true)
	var paper := _panel(body, 0, 0, 690, 379, PAPER, DARK)
	paper.custom_minimum_size = Vector2(690, 379)
	var photo := _panel(paper, 20, 20, 165, 155, PALE, TRIM)
	if pet:
		_pet_art(photo, entry, 1, 2, 163, 151, 1.8)
	else:
		Profiles.avatar(photo, hero, 1, 2, 163, 151, 4)
	_text(paper, 210, 35, 450, 46, caption, 31, ui.INK)
	_line(paper, 210, 93, 454, 2)
	var question := Dialog._with_particle(caption, "을", "를") + " 풀어주시겠습니까?" if pet else Dialog._with_particle(caption, "과", "와") + " 헤어지시겠습니까?"
	_text(paper, 210, 101, 468, 65, question, 24, DARK)
	var warning := "이 동료가 파티에서 떠납니다."
	var note := "이전 여정에 남아 있는 기록을 삭제합니다."
	if pet:
		warning = "풀어준 몬스터는 다시 데려올 수 없습니다."
		note = "이 몬스터의 성장 기록도 함께 사라집니다."
	elif hero.known:
		warning = "헤어진 동료는 현재 도시에 남습니다."
		note = "호감도는 유지되며 조건이 맞으면 다시 영입할 수 있습니다."
		if Game.NpcParties.prefers_solo(hero.pets):
			warning = "길들인 몬스터가 2마리 이상인 동안은 다시 영입할 수 없습니다."
			note = "헤어진 동료는 현재 도시에 남고 호감도는 유지됩니다."
		if Game.gear.has_loans(hero.id):
			note = "대여 장비는 파티장 가방으로 돌아옵니다."
	_text(paper, 5, 187, 680, 48, warning, 23, RUST if pet else SUB, CENTER)
	_text(paper, 5, 226, 680, 45, note, 21, SUB, CENTER)
	_line(paper, 20, 282, 650, 2)
	_button(paper, 135, 301, 202, 56, "취소", popup.hide, "normal", 24)
	var confirm := _button(paper, 353, 301, 202, 56, "풀어주기" if pet else "헤어지기",
		_remove.bind(popup, pet, index, entry), "danger", 24)
	confirm.name = "ConfirmRemoval"
	ui._fit_service(popup)


func _remove(popup: PopupPanel, pet: bool, index: int, entry: Variant) -> void:
	if not is_instance_valid(popup) or not popup.visible or not is_inside_tree():
		return
	var city: bool = ui.path == "city"
	Game.gear.failure = ""
	var ok: bool = Game.social.release_pet(index, entry, city) if pet else Game.social.dismiss(index, entry, city)
	popup.hide()
	if not ok:
		Toast.post(Game.gear.failure if not Game.gear.failure.is_empty() else "동료 목록을 다시 확인하세요.")
	_read_party()
	if pet:
		show_pet(0, index)
	else:
		show_member(mini(selected, members.size() - 1))


func _loot_controls(grid: Panel) -> void:
	_text(grid, 278, 6, 157, 51, "물품 획득 설정", 22, SUB)
	var id := Game.loot.recipient()
	var who := _button(grid, 435, 9, 217, 46, "", _recipients, "ivory")
	who.name = "LootRecipient"
	var label := "랜덤"
	for person in members:
		if person.id == id:
			label = person.name + (" (파티장)" if person.me else "")
	_text(who, 6, 0, 168, 46, label, 21 if label.length() < 9 else 17, ui.INK, CENTER)
	_text(who, 176, -1, 32, 46, "▼", 18, BRASS, CENTER)
	who.accessibility_name = "물품 획득 설정 " + label
	who.tooltip_text = "다음에 획득하는 물품부터 적용됩니다. 랜덤은 받을 수 있는 모험가 중에서 한 개씩 추첨합니다."
	var available: bool = ui.path == "city" and not Game.loot.pending().is_empty()
	var settle := _button(grid, 664, 9, 129, 46, "정산", _settlement, "gold" if available else "normal")
	settle.name = "Settle"
	settle.disabled = not available
	if available:
		ui._place_notice(settle)
	else:
		settle.tooltip_text = "도시에서 공동 전리품을 정산할 수 있습니다."


func _recipients() -> void:
	if has_node("RecipientMenu"):
		return
	var overlay := Control.new()
	overlay.name = "RecipientMenu"
	_place(self, overlay, 0, 0, 1284, 821)
	var shield := _target(overlay, Rect2(0, 0, 1284, 821), overlay.queue_free, "닫기")
	for state in ["hover", "pressed"]:
		shield.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var menu := _panel(overlay, 435, 123, 217, 6 + 52 * (members.size() + 1), LIGHT, DARK)
	for i in members.size() + 1:
		var random := i == members.size()
		var id: String = "random" if random else members[i].id
		var label: String = "랜덤" if random else members[i].name + (" (파티장)" if i == 0 else "")
		var y := 3 + i * 52
		if Game.loot.recipient() == id:
			var active := ColorRect.new()
			active.color = GOLD
			_place(menu, active, 3, y, 211, 52)
		if i:
			_line(menu, 8, y, 201, 1)
		if random:
			_text(menu, 9, y - 1, 35, 52, "?", 27, BRASS, CENTER)
		else:
			_mark(menu, 15, y + 15, "person" if i else "crown", BLUE if i else BRASS)
		var locked: bool = not random and (not members[i].known or members[i].current[0] <= 0)
		_text(menu, 51, y, 163, 51, label, 22 if label.length() < 9 else 17, SUB if locked else ui.INK)
		var entry := _target(menu, Rect2(3, y, 211, 52), _choose_carrier.bind(id), label)
		entry.name = "Pick_" + id
		entry.disabled = locked
		if locked:
			entry.tooltip_text = "물품을 받을 수 없는 동료입니다."


func _choose_carrier(id: String) -> void:
	Game.loot.choose(id)
	_render()


func _settlement() -> void:
	if ui.path != "city" or Game.loot.pending().is_empty():
		return
	var owner_popup := get_window() as PopupPanel
	var window: PopupPanel = ui._skill_popup(owner_popup, "settlement")
	var body: Control = ui._service_popup_body(window, "전리품 정산", true)
	var panel := SettlementPanel.new()
	body.add_child(panel)
	panel.setup(ui)
	var title: Label = window.get_node("Contents").get_child(0).get_child(0)
	panel.paid.connect(func():
		title.text = "정산 완료"
		ui._refresh_world_resources()
	)
	window.popup_hide.connect(ui._refresh_service.bind(owner_popup), CONNECT_DEFERRED)
	ui._fit_service(window)


func _open_bag(hero: Dictionary) -> void:
	var window: PopupPanel = ui._skill_popup(get_window(), "carrier_bag")
	var body: Control = ui._service_popup_body(window, hero.name + "의 가방", true)
	var bag := Game.loot.inventory(hero.id)
	var paper := _panel(body, 0, 0, 764, 551, PAPER, DARK)
	paper.custom_minimum_size = Vector2(764, 551)
	Profiles.avatar(paper, hero, 15, 8, 118, 140, 4)
	_text(paper, 145, 12, 286, 45, "소지금  %s 실링" % ui._guild_number(Game.loot.wallet(hero.id)), 22, DARK)
	_text(paper, 145, 53, 316, 42, "무게  %.1f / %.1f kg" % [bag.weight / 10.0, hero.combat.capacityKg], 22, SUB)
	_text(paper, 145, 95, 250, 42, "가방  %d / 64칸" % bag.slots, 21, SUB)
	var highest := Game.group_discovery(ui.field if ui.path == "field" else null)
	_text(paper, 430, 12, 310, 45, "개인 발견력  %d" % hero.combat.discovery, 22, DARK, RIGHT)
	_text(paper, 430, 53, 310, 42, "파티 발견력  %d" % highest, 22, GREEN, RIGHT)
	_text(paper, 403, 95, 337, 42, "드랍 확률 보정  %+.1f%%" % Game.discovery_bonus(highest), 21, GREEN, RIGHT)
	_line(paper, 18, 151, 728, 2)
	var list := ScrollContainer.new()
	_place(paper, list, 16, 166, 732, 366)
	var rows := VBoxContainer.new()
	list.add_child(rows)
	for category in ["common", "personal"]:
		var heading := Control.new()
		heading.custom_minimum_size = Vector2(697, 48)
		rows.add_child(heading)
		_heading(heading, "공동 전리품" if category == "common" else "개인 물품", 5)
		if bag[category].is_empty():
			_text(heading, 210, 5, 420, 38, "없음", 21, SUB)
		for type: String in bag[category]:
			var row := _panel(rows, 0, 0, 690, 66, LIGHT, TRIM)
			row.custom_minimum_size = Vector2(690, 66)
			_item(row, 8, 3, 60, type)
			var count: int = bag[category][type]
			_text(row, 81, 0, 345, 66, Game.data.items[type].name, 22, DARK)
			_text(row, 415, 0, 110, 66, "%d개" % count, 22, BRASS, RIGHT)
			_text(row, 537, 0, 135, 66, "%.1f kg" % (Game._unit_tenths(type) * count / 10.0), 21, SUB, RIGHT)
	ui._fit_service(window)
