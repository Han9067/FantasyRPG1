extends "res://scripts/companion_art.gd"

const Profiles := preload("res://scripts/companion_profiles.gd")
const Dialog := preload("res://scripts/square_dialog.gd")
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
	name = "CompanionPanel"
	texture_filter = TEXTURE_FILTER_NEAREST
	custom_minimum_size = Vector2(1284, 821)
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
			for actor: Dictionary in ui.field.party.actors:
				if actor.id == row.id:
					live = actor
					break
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
	for i in 2:
		var pet := i == 1
		var chosen := monster_tab == pet
		var action := show_pet.bind(0, 0) if pet else show_member.bind(selected)
		var button := _button(self, i * 648, 0, 636, 55, "", action, "gold" if chosen else "normal")
		button.name = "MonsterTab" if pet else "PartyTab"
		var foreground := DARK if chosen else LIGHT
		var x := 261 if pet else 273
		_mark(button, x, 16, "paw" if pet else "person", foreground)
		var caption := _text(button, x + 38, 0, 146, 55, "몬스터" if pet else "파티", 27, foreground)
		button.accessibility_name = caption.text
	board = Control.new()
	_place(self, board, 0, 68, 1284, 753)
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
	_line(grid, 268, 31, 524, 2)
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
			_text(empty, 0, 205, 382, 38, "광장에서 동료를 영입하세요.", 21, SUB, CENTER)


func _member_card(card: Panel, index: int) -> void:
	var hero := members[index]
	_mark(card, 18, 21, "crown" if hero.me else "person", Color("#6f411c") if hero.me else BLUE)
	_text(card, 55, 8, 206, 48, hero.name, 28, ui.INK)
	_text(card, 266, 8, 99, 48, "Lv.%d" % hero.level if hero.known else "", 23, SUB, RIGHT)
	if hero.me and hero.name.length() <= 4:
		var badge := _panel(card, 60 + 29 * hero.name.length(), 15, 88, 35, Color("#fae5b2"), TRIM)
		_text(badge, 0, -1, 88, 35, "파티장", 18, BRASS, CENTER)
	_line(card, 17, 62, 348, 2)
	Profiles.avatar(card, hero, 7, 65, 170, 193, 5)
	if hero.known:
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
	var photo := _panel(p, 20, 66, 186, 168, PALE, TRIM)
	Profiles.avatar(photo, hero, 4, 0, 178, 168, 4)
	_text(p, 226, 59, 211, 55, hero.name, 32, ui.INK)
	if hero.known:
		_text(p, 226, 110, 210, 40, "Lv.%d" % hero.level, 24, SUB)
		_line(p, 226, 157, 210, 2)
		var grade := "모험가 %s등급" % hero.adventurerRank if hero.adventurerRank in Game.GRADES and hero.adventurerRank.length() == 1 else "길드 미가입"
		_text(p, 226, 160, 210, 40, grade, 23, BLUE)
		var age := "%d세" % hero.age
		_text(p, 226, 195, 210, 40, age if hero.me else age + " · " + hero.personality, 22, SUB)
		if hero.me:
			_resource(p, 249, "체력", hero.current[0], hero.maxima[0])
		else:
			_resource(p, 249, "호감도", Game.social.score(hero.id), 100)
		_gear(p, hero.equipment)
		var link := _button(p, 20, 584, 420, 57, "", show_pet.bind(selected, 0), "ivory")
		link.name = "MemberPets"
		link.accessibility_name = "길들인 몬스터 보기"
		_mark(link, 16, 17, "paw")
		_text(link, 54, 0, 213, 57, "길들인 몬스터", 22, DARK)
		_text(link, 267, 0, 104, 57, "%d마리" % hero.pets.size(), 22, GREEN, RIGHT)
		if not hero.pets.is_empty():
			_text(link, 380, 0, 36, 57, ">", 24, BRASS, CENTER)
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
	_heading(p, "주요 장비", 329)
	_line(p, 170, 348, 267, 2)
	var offhand: bool = gear.has("right") and gear.right != "arrow"
	for i in 3:
		var key: String = gear.get(["left", "right" if offhand else "head", "body"][i], "")
		var y := 384 + i * 64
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
	_heading(mine, "내가 길들인 몬스터")
	_text(mine, 263, 12, 95, 38, "%d마리" % own_count, 23, BRASS, CENTER)
	_line(mine, 363, 31, 215 if own_count > 3 else 424, 2)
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
		if mine:
			_pet_art(row, pet, 5, 6, 240, 139, 2)
			_line(row, 14, 147, 222, 2)
			_text(row, 12, 150, 148, 45, caption, 20 if caption.length() > 5 else 24, ui.INK)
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
	var photo := _panel(p, 20, 66, 187, 174, PALE, TRIM)
	_pet_art(photo, pet, 4, 3, 179, 168, 2)
	var caption := _pet_name(pet)
	_text(p, 223, 76, 221, 52, caption, 25 if caption.length() > 5 else 32, ui.INK)
	var kind: String = pet.get("kind", "")
	if Game.data.monsters.has(kind):
		var weapon: String = pet.get("weapon", "")
		var stats := Game.monster_stats(kind, weapon if Game.data.items.has(weapon) else "")
		_text(p, 224, 129, 215, 40, "Lv.%d" % pet.get("level", stats.level), 24, SUB)
		_line(p, 224, 177, 207, 2)
		_text(p, 224, 184, 212, 42, "%s  ·  %s등급" % [stats.monsterType, stats.grade], 22, SUB)
		var health: float = pet.get("hp", stats.max)
		if ui.path == "field":
			var key: Variant = ui.field.FieldParty.pet_key(hero.id, pet_index) if ui.field.testing else ui.field.party.slot(hero.id, pet)
			health = ui.field.companion_hp.get(key, health)
		_resource(p, 256, "체력", clampi(floori(health), 0, int(stats.max)), int(stats.max))
		_heading(p, "능력치", 342)
		_line(p, 145, 361, 290, 2)
		var traits := _panel(p, 20, 392, 420, 218, LIGHT, TRIM)
		var values := ["%d" % stats.damage, "%d" % stats.defense, "%d" % stats.magicDefense, str(stats.attackInterval) + "초"]
		for i in 4:
			var y := 6 + 51 * i
			_text(traits, 22, y, 215, 52, ["공격력", "방어력", "마법 방어력", "공격 간격"][i], 23, SUB)
			_text(traits, 223, y, 175, 52, values[i], 24, ui.INK, RIGHT)
			if i < 3:
				_line(traits, 20, y + 50, 380, 2)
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
	var ok: bool = Game.social.release_pet(index, entry, city) if pet else Game.social.dismiss(index, entry, city)
	popup.hide()
	if not ok:
		Toast.post("동료 목록을 다시 확인하세요.")
	_read_party()
	if pet:
		show_pet(0, index)
	else:
		show_member(mini(selected, members.size() - 1))
