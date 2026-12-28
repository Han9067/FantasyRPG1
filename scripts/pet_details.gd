extends "res://scripts/companion_art.gd"

signal pet_changed

const Growth := preload("res://scripts/pet_growth.gd")
const TITLES := ["체력", "근력", "민첩"]


func _pet_dot(parent: Control, x: int, y: int) -> void:
	var dot: TextureRect = ui._texture_rect(parent, ui.NOTICE_ICON, ui.NOTICE_ICON.get_size())
	dot.name = "GrowthNotice"
	dot.position = Vector2(x, y)
	dot.mouse_filter = MOUSE_FILTER_IGNORE


func _growth_info(p: Panel, pet: Dictionary, mine: bool, caption: String, health: float) -> void:
	var weapon: String = pet.get("weapon", "")
	var stats := Growth.stats(pet, weapon if Game.data.items.has(weapon) else "")
	var spent := Growth.spent(pet)
	var level: int = Growth.original_level(pet) + spent
	var photo := _panel(p, 20, 60, 142, 135, PALE, TRIM)
	_pet_art(photo, pet, 2, 2, 138, 131, 1.8)
	_text(p, 178, 51, 262, 47, caption, 26 if caption.length() > 6 else 31, DARK)
	_text(p, 179, 98, 260, 37, "%s   Lv.%d" % [stats.name, level], 21 if stats.name.length() > 6 else 23, SUB)
	var kind := _text(p, 177, 144, 125 if mine else 255, 44, "%s · %s" % [stats.monsterType, stats.grade], 18, BLUE)
	kind.tooltip_text = "%s · %s등급" % [stats.monsterType, stats.grade]
	if mine:
		var rename := _button(p, 309, 143, 131, 46, "이름 변경", _rename_dialog.bind(pet, caption), "ivory", 20)
		rename.name = "RenamePet"
		rename.disabled = ui.path != "city"
		if rename.disabled:
			rename.tooltip_text = "도시에서 이름을 변경할 수 있습니다."
	var meters := _panel(p, 20, 207, 420, 180, LIGHT, TRIM)
	var cap := Growth.cost(pet)
	var xp: int = pet.get("experience", 0)
	var bond: int = pet.get("bond", 0)
	var full := spent >= Growth.LIMIT
	var values := [clampi(floori(health),0,stats.max), cap if full else xp, bond]
	var maxima := [stats.max, cap, 100]
	for i in 3:
		var y := 5 + i * 57
		var value := "%d / %d" % [values[i], maxima[i]]
		if i == 1 and full:
			value = "최대 레벨"
		if i == 2:
			value = "%s   %s" % [Growth.STAGES[Growth.stage(pet)], value]
		var tint: Color = [RUST, BLUE, GREEN][i]
		_text(meters, 13, y, 104, 32, ["HP","경험치","친밀도  >"][i], 21, tint)
		_text(meters, 109, y, 298, 32, value, 21, DARK, RIGHT)
		_gauge(meters, 13, y+34, 394, 15, [0,2,1][i], values[i], maxima[i])
	var bond_link := _target(meters, Rect2(3,117,414,60), _bond_dialog.bind(pet, caption, mine), "친밀도 단계 보기")
	bond_link.name = "PetBond"
	_heading(p, "능력치", 394)
	_line(p, 141, 414, 117, 2)
	_text(p, 262, 394, 175, 38, "성장  %d / %d" % [spent,Growth.LIMIT], 21, BRASS, RIGHT)
	var can_train := mine and Growth.ready(pet) and not _testing()
	for i in 3:
		var key: String = Growth.ATTRIBUTES[i]
		var y := 438 + 37 * i
		var point: int = stats.attributes[key]
		_text(p, 24, y, 52, 35, TITLES[i], 20, DARK)
		_text(p, 77, y, 43, 35, str(point), 21, GREEN if pet.get("growth",{}).get(key,0) else DARK, RIGHT)
		_text(p, 190, y, 250, 35, _hint(key,point,stats,Growth.LIMIT - spent), 18, SUB, RIGHT)
		if mine:
			var plus := _button(p, 135, y, 43, 34, "+", _train.bind(pet,key), "gold" if can_train else "ivory", 21)
			plus.name = "Train_" + key
			plus.disabled = not can_train
			for state in ["normal","hover","pressed","disabled"]:
				var skin := plus.get_theme_stylebox(state).duplicate() as StyleBox
				skin.set_content_margin_all(2)
				plus.add_theme_stylebox_override(state,skin)
			plus.size = Vector2(43,32)
			plus.tooltip_text = "최대 성장에 도달했습니다." if full else "경험치 %d 소모 · %s %d → %d" % [cap,TITLES[i],point,point+1]
			if _testing():
				plus.tooltip_text = "시험장에서는 성장할 수 없습니다."
	_line(p, 20, 552, 420, 2)
	var values2 := [str(int(stats.damage)),str(int(stats.defense)),str(stats.attackInterval)+"초",str(int(stats.magicDefense))]
	for i in 4:
		var x := 25 + 217 * (i % 2)
		var y := 555 + 32 * int(i / 2)
		_text(p, x, y, 110, 33, ["공격력","방어력","공격 간격","마법 방어력"][i], 19, SUB)
		_text(p, x+112, y, 82, 33, values2[i], 20, DARK, RIGHT)


func _testing() -> bool:
	return ui.path == "field" and is_instance_valid(ui.field) and ui.field.testing


func _hint(key: String, point: int, stats: Dictionary, remaining: int) -> String:
	if remaining == 0:
		return ["최대 HP %d" % stats.max, "공격력 %d" % stats.damage, "이동속도 %s px/초" % Game.field_walk_speed(point)][Growth.ATTRIBUTES.find(key)]
	if (key == "str" and 4 - point % 4 > remaining) or (key == "agi" and 10 - point % 10 > remaining):
		return "남은 성장으로는 변화 없음"
	if key == "vit":
		return "최대 HP  %d → %d" % [stats.max, stats.max+4]
	if key == "str":
		if point % 4 == 3:
			return "공격력  %d → %d" % [stats.damage,stats.damage+1]
		return "근력 %d 더 올리면 공격력 +1" % (4 - point % 4)
	if point >= 200:
		return "이동속도 최대"
	return "이속 +7.5px/초까지 %d점" % (10 - point % 10)


func _train(pet: Dictionary, key: String) -> void:
	if _testing() or not Growth.train(pet,key):
		return
	if ui.path == "field":
		ui.field.apply_pet_growth(pet)
	pet_changed.emit()


func _pet_dialog(popup: PopupPanel, title: String, height: int) -> Panel:
	var body: Control = ui._service_popup_body(popup, title, true)
	var paper := _panel(body, 0, 0, 690, height, PAPER, DARK)
	paper.custom_minimum_size = Vector2(690, height)
	return paper


func _rename_dialog(pet: Dictionary, caption: String) -> void:
	if ui.path != "city" or not Growth.owned(pet):
		return
	var popup: PopupPanel = ui._skill_popup(get_window(), "companion_confirm")
	var p := _pet_dialog(popup, "몬스터 이름 변경", 365)
	var photo := _panel(p, 28, 28, 171, 167, PALE, TRIM)
	_pet_art(photo, pet, 3, 3, 165, 161, 2)
	_text(p, 222, 31, 435, 53, caption + "  ·  " + Game.data.monsters[pet.kind].name, 26, DARK)
	var edit := LineEdit.new()
	edit.name = "PetName"
	edit.max_length = 8
	edit.text = caption
	edit.placeholder_text = "새 이름"
	edit.add_theme_font_size_override("font_size", 26)
	_place(p,edit,222,104,349,66)
	var count := _text(p, 577, 104, 82, 66, "%d / 8" % edit.text.length(), 23, SUB, RIGHT)
	var note := _text(p, 17, 203, 656, 48, "이름을 바꿔도 레벨과 친밀도는 유지됩니다.", 22, SUB, CENTER)
	_line(p, 28, 259, 634, 2)
	_button(p, 126, 281, 210, 58, "취소", popup.hide, "normal", 24)
	var submit := func():
		if not Growth.rename_pet(pet, edit.text, ui.path == "city"):
			note.text = "공백만 있는 이름과 대괄호는 사용할 수 없습니다."
			return
		popup.hide()
		pet_changed.emit()
	_button(p, 354, 281, 210, 58, "변경", submit, "gold", 24).name = "SavePetName"
	edit.text_changed.connect(func(value: String): count.text = "%d / 8" % value.length())
	edit.text_submitted.connect(func(_value: String): submit.call())
	ui._fit_service(popup)
	edit.grab_focus()
	edit.select_all()


func _bond_dialog(pet: Dictionary, caption: String, mine: bool) -> void:
	var popup: PopupPanel = ui._skill_popup(get_window(), "companion_confirm")
	var paper := _pet_dialog(popup, "몬스터 친밀도", 540)
	var stage := Growth.stage(pet)
	var box := _panel(paper, 29, 24, 154, 144, PALE, TRIM)
	var portrait := Control.new()
	_place(box,portrait,0,0,154,144)
	_pet_art(portrait, pet, 2, 2, 150, 140, 1.8)
	_mark(paper,208,42,"heart")
	_text(paper,249,27,380,55,caption + "  ·  " + Growth.STAGES[stage],27,DARK)
	var bond: int = pet.get("bond",0)
	_gauge(paper,211,91,438,21,1,bond,100)
	_text(paper,211,120,438,40, "%d / 100" % bond,23,GREEN,RIGHT)
	var rows := _panel(paper,29,186,632,209,LIGHT,TRIM)
	var notes := ["주인 곁을 따라다닙니다.", "탐험을 시작할 때 인사합니다.", "귀환할 때 주인을 반깁니다.", "교감 동작이 열립니다."]
	for i in 4:
		var y := 5 + 50*i
		if stage == i:
			_panel(rows, 5, y, 622, 49, Color("#e6f2d4"), Color("#9bb870"))
		_text(rows,20,y,112,49,Growth.STAGES[i],23,GREEN if stage == i else SUB)
		_text(rows,138,y,125,49,["0 ~ 24","25 ~ 49","50 ~ 89","90 ~ 100"][i],21,SUB)
		_text(rows,268,y,347,49,notes[i],21,DARK)
	_text(paper,10,400,670,52,"함께 싸우고 무사히 귀환하면 하루 한 번 1 오릅니다." if mine else "동료가 길들인 몬스터입니다.",21,SUB,CENTER)
	if stage == 3 and mine:
		var play := _button(paper,125,459,210,57,"교감하기",_bond_motion.bind(portrait),"ivory",23)
		play.name = "PetInteract"
	_button(paper,355 if stage == 3 and mine else 240,459,210,57,"확인",popup.hide,"gold",24)
	ui._fit_service(popup)


func _bond_motion(portrait: Control) -> void:
	if portrait.has_meta("playing"):
		return
	portrait.set_meta("playing", true)
	var tween := portrait.create_tween()
	for i in 3:
		var icon := Control.new()
		_place(portrait,icon,26+i*39,27,30,26)
		_mark(icon,0,0,"heart")
		icon.modulate.a = 0
		var hearts := icon.create_tween()
		hearts.tween_interval(i*0.22)
		hearts.tween_property(icon,"modulate:a",1.0,0.09)
		hearts.tween_property(icon,"position:y",-5,0.45)
		hearts.parallel().tween_property(icon,"modulate:a",0.0,0.45)
		hearts.tween_callback(icon.queue_free)
		tween.tween_property(portrait,"position:y",-13,0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(portrait,"position:y",0,0.13)
	tween.tween_callback(portrait.remove_meta.bind("playing"))
