extends SceneTree

var failures := 0
var game: Node
var adventure: Control


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, context: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", context)


func run() -> void:
	game = root.get_node("Game")
	game.save_path = "user://smoke-slots-%d.cfg" % Time.get_ticks_usec()
	adventure = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(adventure)
	await process_frame
	check(adventure.path == "menu", "main scene starts on menu")
	var ui_font := adventure.get_theme_font("font", "Label") as FontVariation
	check(ui_font != null and ui_font.base_font.resource_path == "res://assets/fonts/Ramche.ttf", "Ramche is the UI font")
	check(root.get_node("Toast").caption.get_theme_font("font") == ui_font, "toast uses the shared game font")
	for glyph in "약재상 HP 0123456789, × ★ —":
		check(ui_font.has_char(glyph.unicode_at(0)), "game glyph available: " + glyph)
	var menu_buttons := adventure.find_children("*", "Button", true, false)
	check(menu_buttons.size() == 3, "main menu has three actions")
	for button: Button in menu_buttons:
		check(button.get_theme_font_size("font_size") == 34, "main menu font size")
		check(button.size == Vector2(180, 100), "menu button dimensions " + button.text)
		check(button.disabled == (button.text == "종료하기" and not OS.has_feature("windows")), "new game and load are reachable")
	test_monster_data()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	for caption in ["불러오기", "새게임"]:
		var button: Button = adventure.screen.find_children("*", "Button", true, false).filter(func(b): return b.text == caption)[0]
		click.position = button.get_global_rect().get_center()
		click.pressed = true
		root.push_input(click, true)
		click.pressed = false
		root.push_input(click, true)
		if caption == "불러오기":
			await process_frame
			var empty: Array = adventure.screen.find_children("*", "Button", true, false).filter(func(b): return b.text == "불러오기")
			check(adventure.path == "slots" and empty.size() == 3 and empty.all(func(b): return b.disabled), "three empty slots from the title screen")
			var escape := InputEventKey.new()
			escape.keycode = KEY_ESCAPE
			escape.pressed = true
			adventure._input(escape)
			await process_frame
			await process_frame
			check(adventure.path == "menu", "escape from load returns to the title screen")
	await process_frame
	check(adventure.path == "creator", "menu opens the creator")
	check(adventure.identity.weapon.label == "훈련용 검", "new adventurer holds the training sword")
	var buttons := adventure.find_children("*", "Button", true, false)
	for button: Button in buttons:
		check(button.text != "공격", "attack remains inaccessible")
		check(button.text not in ["한글 입력", "시트 새로고침", "시트 붙여넣기", "대기", "걷기", "저장된 게임 불러오기", "메인 메뉴"], "creator has no auxiliary actions")
		check(button.tooltip_text not in ["의상 다음", "무기 이전", "복장 다음"], "old equipment arrows removed")
	await test_starting_slots(buttons)
	buttons = adventure.screen.find_children("*", "Button", true, false)
	var age_slider: HSlider = adventure.find_children("*", "HSlider", true, false)[0]
	age_slider.value = 31
	var hair_next: Button = buttons.filter(func(b): return b.tooltip_text == "머리 다음")[0]
	for style in range(2, 18):
		hair_next.pressed.emit()
		check(adventure.identity.hair == style, "male hair selector reaches %d" % style)
	hair_next.pressed.emit()
	check(adventure.identity.hair == 0, "no hair follows male style seventeen")
	var hair_prev: Button = buttons.filter(func(b): return b.tooltip_text == "머리 이전")[0]
	hair_prev.pressed.emit()
	check(adventure.identity.hair == 17, "male no-hair selector steps back to seventeen")
	for button: Button in buttons:
		if button.text == "여":
			button.pressed.emit()
			break
	check(adventure.identity.gender == 1 and adventure.identity.age == 31, "age survives gender choice")
	check(adventure.identity.weapon.label == "단궁" and adventure.identity.armor == "Shirt", "rebuilding creator preserves starter and shirt")
	await process_frame
	await process_frame
	buttons = adventure.find_children("*", "Button", true, false)
	check(adventure.identity.hair == 10, "switching from male 17 selects female style ten")
	hair_next = buttons.filter(func(b): return b.tooltip_text == "머리 다음")[0]
	hair_next.pressed.emit()
	check(adventure.identity.hair == 0, "no hair follows female style ten")
	hair_next.pressed.emit()
	var stat_buttons := buttons.filter(func(b: Button): return b.accessibility_name.ends_with(" 증가"))
	check(stat_buttons.size() == 8, "eight attribute steppers")
	for i in stat_buttons.size():
		var inc: Button = stat_buttons[i]
		var controls := inc.get_parent()
		check(controls.get_child(0).size == inc.size and controls.get_child(1).size == inc.size, "equal stat control dimensions")
		var caption := controls.get_parent().get_child(0) as Label
		check(caption.text == game.data.attributes[i][1], "attributes retain sheet order")
		if i > 0:
			var previous: Button = stat_buttons[i - 1]
			check(inc.global_position.x == previous.global_position.x and inc.global_position.y > previous.get_global_rect().end.y, "one attribute per row")
	test_creator_layout(buttons)
	var guide = adventure.screen.get_node("CreatorStatGuide")
	var before_guide: Dictionary = adventure.identity.duplicate(true)
	for i in stat_buttons.size():
		var stepper: Button = stat_buttons[i]
		guide.hover(stepper.get_global_rect().get_center())
		check(guide.visible and guide.active == game.data.attributes[i][0] and not guide.values.is_empty(), "hover guide " + guide.active)
		check(guide.get_global_rect().end.x < stepper.get_parent().get_parent().global_position.x, "guide stays left of controls")
		if guide.active == "str":
			check(guide.values[1] == ["소지 한도", "100.0kg", "101.0kg"], "STR preview in tenths")
		if guide.active == "cha":
			guide.identity.attributes.cha = 11
			guide.refresh()
			check(guide.values[1] == ["보유 한도", "0마리", "1마리"], "charm guide previews the first pet")
			guide.identity.attributes.cha = before_guide.attributes.cha
		if guide.active == "agi":
			check(guide.values.map(func(row): return row[0]) == ["물리 공격력", "치명타 피해", "이동속도"], "AGI previews only its three shared combat effects")
	guide.hover(Vector2.ZERO)
	check(not guide.visible and adventure.identity == before_guide, "preview does not allocate points")
	guide.hover(stat_buttons[0].get_global_rect().get_center())
	var first: Button = stat_buttons[0]
	var remaining: Label = adventure.screen.find_children("*", "Label", true, false).filter(func(l): return l.text.begins_with("남은 능력치 점수"))[0]
	check(remaining.text == "남은 능력치 점수 10" and remaining.get_global_rect().end.y < first.global_position.y, "remaining points above attributes")
	for i in range(11):
		first.pressed.emit()
	check(guide.values[0] == ["최대 HP", "60", "64"], "preview follows stat clicks")
	guide.hover(Vector2.ZERO)
	check(remaining.text == "남은 능력치 점수 0" and adventure.identity.attributes.vit == 15, "stop allocating at zero")
	for i in range(5):
		first.get_parent().get_child(0).pressed.emit()
	check(remaining.text == "남은 능력치 점수 5", "refund updates remaining points")
	var number_box := first.get_parent().get_child(1) as PanelContainer
	check(number_box.get_child(0).text == "10" and number_box.size == first.size, "two-digit value fits at fixed width")
	var sheet: Node = adventure.sheet
	check(sheet.weapons.size() == 62 and sheet.weapons.TrainingSword.label == "훈련용 검", "packaged weapon sheet including ammo")
	check(sheet.armor.get("Shirt") == "셔츠" and sheet.armor.size() == 15, "sheet-matched Korean body names")
	var art: Script = load("res://scripts/adventurer_preview.gd")
	var centers := {"TrainingSword": Vector2(69, 65), "OutdatedLongsword": Vector2(69, 60),
		"HandAxe": Vector2(69, 67), "LoggingAxe": Vector2(69, 61), "WoodenClub": Vector2(69, 66)}
	var palms := {"TrainingSword": 73, "OutdatedLongsword": 70, "HandAxe": 71, "LoggingAxe": 66, "WoodenClub": 71}
	var support_y := {"TrainingSword": 0, "OutdatedLongsword": 3, "HandAxe": 0, "LoggingAxe": 4, "WoodenClub": 0}
	for id: String in centers:
		check(art.preview_weapon_center(sheet.weapons[id]) == centers[id], "preview weapon placement " + id)
		var weapon: Dictionary = sheet.weapons[id]
		var palm: Vector2 = centers[id] + art.palm_offset(weapon)
		check(palm == Vector2(69, palms[id]), "palm lies on sheet grip " + id)
		check(art.support_offset(weapon) == Vector2(0, support_y[id]), "second hand placement " + id)
	for id: String in ["ShortSpear", "Bill", "Fauchard", "Voulge", "Bardiche", "Poleaxe", "TrainingStaff"]:
		var sprite: Dictionary = sheet.weapons[id]
		var expected_y := 66 if id == "TrainingStaff" else 65
		var palm: Vector2 = art.preview_weapon_center(sprite) + art.palm_offset(sprite)
		check(palm == Vector2(69, expected_y) and art.support_offset(sprite) == Vector2(0, 4), "long weapon hand spacing " + id)
	for skin in range(1, 8):
		for variant: int in [skin, skin + 10]:
			check(game.texture("resource/Sprites/Characters/hand/%d.png" % variant) != null, "restored hand " + str(variant))
	check(art.free_palm(true, 0, false).x + art.free_palm(false, 0, false).x == 2 * art.FEET.x, "empty hands flank the torso symmetrically")
	var book_ids := {}
	for item: Dictionary in game.data.items.values():
		if item.get("itemClass") == "스크롤":
			var scroll_icon: Texture2D = game.texture(item.image)
			check(item.image.ends_with("/Scroll.png") and scroll_icon != null and scroll_icon.get_size() == Vector2(32, 32), "shared scroll icon " + item.name)
		elif item.has("learnSkill"):
			check(item.image.ends_with("/SkillBook.png") and game.texture(item.image) != null, "shared book cover " + item.name)
			book_ids[item.inventoryId] = true
		elif item.get("itemClass") in ["가죽", "전리품"] and item.has("inventoryId"):
			var icon: Texture2D = game.texture(item.image)
			check(icon != null and icon.get_size() == Vector2(32, 32) and item.image.get_file() == item.inventoryId + ".png", "sheet loot texture " + item.name)
	check(book_ids.size() == 45 and book_ids.has("SkillBook_DivineBlessing") and book_ids.has("SkillBook_DivineWard") and book_ids.has("SkillBook_AxeThrow") and book_ids.has("SkillBook_SwingWave")
		and book_ids.has("SkillBook_Hemostasis") and book_ids.has("SkillBook_MassHeal")
		and book_ids.has("SkillBook_HolyHeal") and book_ids.has("SkillBook_Regeneration") and book_ids.has("SkillBook_HealingSpring")
		and book_ids.has("SkillBook_BodyEnhancement") and book_ids.has("SkillBook_SlashingWave") and book_ids.has("SkillBook_ShieldBlock") and book_ids.has("SkillBook_DefensiveStance") and book_ids.has("SkillBook_ShieldBash")
		and book_ids.has("SkillBook_Charge") and book_ids.has("SkillBook_ArmorBreak") and book_ids.has("SkillBook_OpportunisticThrust")
		and book_ids.has("SkillBook_KnockbackSwing") and book_ids.has("SkillBook_LeapingStrike"),
		"distinct skill books retain individual IDs")
	test_city_markets()
	test_market_trades()
	test_market_restock()
	test_caravans()
	test_food_and_materials()
	test_new_weapons(sheet)
	var weights: Dictionary = sheet._parse_table("ID,무게\nTrainingSword,0.8\nShirt,0.4\nArrow,").items
	check(is_equal_approx(weights.TrainingSword.trade.weight, 0.8) and is_equal_approx(weights.Shirt.trade.weight, 0.4) and not weights.Arrow.trade.has("weight"), "decimal sheet weights and blank fallback")
	sheet.read_table("ID,이름(한글),종류,가격,효과,판매 장소,판매 도시\nTrainingSword,훈련용 검,한손검,200,공격력 +5,대장간,-11\nArrow,화살,화살,10,공격력 +2,대장간,0")
	check(sheet.weapons.Arrow.trade.attack == 2 and game.weapon_types.Arrow == "arrow", "live arrow effect and stable ammo ID")
	sheet.read_table("ID,Y,착용 타입,공격속도(초 단위)\nLoggingAxe,-2,0,0.81")
	check(is_equal_approx(game.data.items.logging_axe.attackInterval, 0.81), "live weapon cooldown in seconds")
	check(sheet.weapons.LoggingAxe.y == -2 and sheet.weapons.LoggingAxe.equip_type == 0, "live sheet overrides packaged grip")
	sheet.read_table("이름(한글),ID,Y\n나무 몽둥이,WoodenClub,4\n틀린 대소문자,woodenclub,2\n없음,unknown,0")
	check(sheet.weapons.keys() == ["WoodenClub"], "only exact sheet and image IDs are selectable")
	check(sheet.weapons.WoodenClub.label == "나무 몽둥이" and sheet.weapons.WoodenClub.y == 4, "weapon label and offset")
	var sword: Button = adventure.screen.find_child("TrainingSword", true, false)
	var club: Button = adventure.screen.find_child("WoodenClub", true, false)
	check(club.button_pressed and sword.disabled and adventure.identity.weapon.label == "나무 몽둥이", "sheet removal keeps a valid starter")
	var original_position := sword.global_position
	sheet.read_table("이름(한글),ID\n폭이 넓은 이름의 테스트 훈련용 검,TrainingSword")
	await process_frame
	await process_frame
	check(sword.global_position == original_position and sword.size == Vector2(70, 70), "long labels do not move or stretch slots")
	check(sword.button_pressed and club.disabled and sword.tooltip_text == "폭이 넓은 이름의 테스트 훈련용 검", "selected weapon follows sheet and retains full name")
	sheet.read_table("ID\t이름\nTrainingSword\t훈련용 검")
	check(sheet.weapons.keys() == ["TrainingSword"], "pasted rows replace previous weapons")
	var preview: Control = adventure.find_children("*", "Control", true, false).filter(
		func(node): return node.get_script() != null and node.get_script().resource_path == "res://scripts/adventurer_preview.gd"
	)[0]
	preview.set_process(false)
	for id: String in sheet.armor:
		var folder := id + "/"
		for frame in range(1, 9):
			check(game.texture("resource/Sprites/Armor/%s%d.png" % [folder, frame]) != null, "armour frame " + folder + str(frame))
	check(preview.COLORS == ["black", "dark brown", "light brown", "dark gold", "gold", "light gold",
		"red", "blue", "purple", "silver"], "hair palette preserves saved color IDs")
	for gender in 2:
		var look: Dictionary = adventure.identity.duplicate(true)
		look.name = "머리 확인"
		look.gender = gender
		var prefix := "m" if gender == 0 else "f"
		var last_style: int = preview.HAIR_STYLE_COUNTS[gender]
		for color_id in preview.COLORS.size():
			look.color = color_id
			for style in range(1, last_style + 1):
				look.hair = style
				var layer := "Characters/hair/%s/%s%d" % [preview.COLORS[color_id], prefix, style]
				var texture: Texture2D = game.texture("resource/Sprites/" + layer + ".png")
				check(texture != null and texture.get_size() == Vector2(32, 32), "hair texture " + layer)
				check(preview._body_layers(look, 1).back() == layer and preview._body_layers(look, 5).back() == layer, "idle and moving hair " + layer)
				check(not adventure.CreatorPresets.capture(look).is_empty(), "preset accepts " + layer)
		look.hair = last_style + 1
		check(adventure.CreatorPresets.capture(look).is_empty(), "reject missing hairstyle")
		look.hair = 0
		check(not adventure.CreatorPresets.capture(look).is_empty() and preview._body_layers(look, 1).size() == 3, "legacy no-hair preset")
	var idle_frame: int = preview.frame
	preview._process(1.0 / 6.0)
	check(not preview.walking and preview.frame == (idle_frame + 1) % 4, "creator cycles idle frames")
	sheet.read_table("name\nWoodenClub")
	check(sheet.weapons.keys() == ["TrainingSword"], "invalid response preserves verified options")
	for style in range(2, 11):
		hair_next.pressed.emit()
		check(adventure.identity.hair == style, "female hair selector reaches %d" % style)
	var create: Button = buttons.filter(func(b): return b.text == "캐릭터 생성")[0]
	check(create.size == Vector2(200, 50), "create button dimensions")
	check(create.disabled and adventure._remaining_points() == 5, "sheet refresh cannot enable incomplete creator")
	create.pressed.emit()
	check(adventure.path == "creator", "partial allocation cannot reach city selection")
	for i in 5:
		stat_buttons[6].pressed.emit()
	check(not create.disabled and adventure._remaining_points() == 0, "ready after assigning the last point")
	stat_buttons[6].get_parent().get_child(0).pressed.emit()
	check(create.disabled, "refunding one point locks city selection again")
	stat_buttons[6].pressed.emit()
	var name_input: LineEdit = adventure.screen.find_children("*", "LineEdit", true, false)[0]
	for blank in ["", "  ", "\u3000\u200b", "\u3164"]:
		name_input.text = blank
		name_input.text_changed.emit(blank)
		check(create.disabled, "blank name disables creation")
		create.pressed.emit()
		check(adventure.path == "creator", "blank name cannot reach city selection")
	name_input.text = "  세린  "
	name_input.text_changed.emit(name_input.text)
	check(not create.disabled, "name completes creator")
	await click_window(create.get_global_rect().get_center())
	check(adventure.path == "world", "creation opens starting city selection")
	check(not adventure.screen.find_children("*", "Button", true, false).any(func(b): return b.text in ["테스트", "레이드 테스트"]), "no tests before starting a city")
	var city_map: Control = adventure.screen.find_children("*", "Control", true, false).filter(func(c): return c.has_signal("city_selected"))[0]
	# At 1920x1080 the central boundary previously rounded to both 633 and 634.
	var edges: PackedInt32Array = city_map._grid_edges(62.38892, 1028.0 / 18.0, 20)
	check(edges.size() == 21 and edges[10] == 634 and edges[20] == 1205, "shared world map boundaries")
	for col in range(20):
		check(edges[col + 1] - edges[col] in [57, 58], "even tile spacing")
	city_map.city_selected.emit(2)
	check(adventure.selected_city == 2 and adventure.path == "world", "city choice updates the preview")
	var starts: Array = adventure.screen.find_children("*", "Button", true, false).filter(func(b: Button): return b.text == "이 도시에서 시작")
	check(starts.size() == 1 and not starts[0].disabled, "starting city is enabled")
	await process_frame
	await process_frame
	var starting_panel: Control = starts[0].get_parent().get_parent()
	var starting_sidebar_width := starting_panel.size.x
	var starting_map: Control = adventure.screen.find_children("*", "Control", true, false).filter(func(c): return c.has_signal("city_selected"))[0]
	check(starting_map.position.y == 0 and starting_map.size.distance_to(starting_map.board().size) < 1, "starting map fits without a calendar")
	var terrain: SubViewport = starting_map._ground
	check(terrain.size == Vector2i(starting_map.size.ceil()), "terrain follows final starting map layout")
	var redraws := [0]
	starting_map._terrain_layer.draw.connect(func(): redraws[0] += 1)
	for city: Dictionary in game.data.map.cities:
		var point: Vector2 = starting_map._center(city, starting_map.board())
		check(starting_map._city_at(point, true) == city.id, "city marker selection over cached terrain")
		starting_map._set_hovered(city.id)
		await process_frame
	check(redraws[0] == 0, "moving between all markers leaves terrain cached")
	starts[0].pressed.emit()
	check(adventure.fading and adventure.path == "world", "city start fades out first")
	while adventure.fading:
		await process_frame
	check(adventure.path == "city" and game.player.city == 2, "enter selected city")
	check(game.player.name == "세린" and game.level() == 1 and game.level_cost() == 1000, "trimmed name, ten assigned points and level one")
	var city_actions := []
	var place_icons := ["Guild", "Square", "Inn", "Smith", "Tailor", "Apothecary", "Bookstore", "Market", "Explore"]
	for button: BaseButton in adventure.screen.find_children("*", "BaseButton", true, false):
		check(not button.disabled, "world map control enabled: " + button.text)
		if button.is_in_group("personal_menu_buttons"):
			check(button.get_theme_font_size("font_size") == 22 and button.size.y == 45 and button.size.x in [152.0, 153.0], "personal action dimensions: " + button.text)
		if button.is_in_group("city_service_buttons"):
			city_actions.append(button.text)
			check(button.get_theme_font_size("font_size") == 28 and button.size == Vector2(262, 62), "city action dimensions: " + button.text)
			var style := button.get_theme_stylebox("normal") as StyleBoxFlat
			check(style.bg_color == adventure.IVORY and style.border_width_bottom == 2, "ivory row and underline " + button.text)
			check(button.alignment == HORIZONTAL_ALIGNMENT_LEFT and style.content_margin_left == 80, "space for place icon " + button.text)
			check(button.position == Vector2(0, (city_actions.size() - 1) * 68), "single column and row spacing " + button.text)
			var icon := button.get_node("PlaceIcon") as TextureRect
			check(icon.texture.resource_path.get_file() == place_icons[city_actions.size() - 1] + ".png", "place artwork " + button.text)
			check(icon.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST and icon.mouse_filter == Control.MOUSE_FILTER_IGNORE, "pixel icon passes clicks through " + button.text)
			if button.text == "길드":
				check(icon.texture.get_size() == Vector2(32, 32) and icon.get_rect() == Rect2(24, 14, 32, 32), "centered native-size guild icon")
				var notice := button.get_node("PlaceNotice") as TextureRect
				check(notice.size == Vector2(27, 27) and notice.stretch_mode == TextureRect.STRETCH_SCALE, "city guild notice at 150%")
				var font := button.get_theme_font("font")
				var width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
				check(notice.mouse_filter == Control.MOUSE_FILTER_IGNORE, "guild notice passes clicks through")
				check(notice.position.x == 80 + ceilf(width) + 18, "guild notice sits 18px after the caption")
				check(absf(notice.get_rect().get_center().y - button.size.y / 2.0) <= 1, "guild notice centered vertically")
			else:
				check(icon.texture.get_size() == Vector2(20, 20) and icon.get_rect() == Rect2(25, 15, 30, 30), "centered 150% place icon " + button.text)
	check(city_actions == ["길드", "광장", "여관", "대장간", "재단소", "약재상", "서점", "시장", "탐험"], "city action captions")
	check(game.player.appearance.gender == 1 and game.item_at_slot("body").type == "shirt", "creator equipment preserved")
	check(game.player.appearance.hair == 10, "female style ten carries into the starting city")
	check(game.quantity("health") == 4 and game.player.items.size() == 3, "starting potions stack")
	check(game.item_at_slot("left").type == "sword", "equipped sheet weapon")
	test_hair_saves()
	test_carry_capacity()
	await test_personal_notices()
	await test_outfit_preview()
	await test_inventory_hover()
	await test_slot_actions_and_guild()
	test_local_guild_contracts()
	test_urgent_orders()
	test_region_contracts()
	await test_guild_promotion()
	test_guild_contract_limit()
	test_guild_contract_sizes()
	await test_delivery_notice()
	test_monthly_outpost_contracts()
	await test_journal()
	await test_boss_arena()
	await test_exploration_cards()
	await test_city_squares()
	load("res://tests/npc_pets.gd").new().run(self)
	await load("res://tests/party_social.gd").new().run(self)
	load("res://tests/skillbooks.gd").new().run(self)
	load("res://tests/slashing_wave.gd").new().run(self)
	load("res://tests/aura_strikes.gd").new().run(self)
	load("res://tests/body_enhancement.gd").new().run(self)
	load("res://tests/field_party.gd").new().run(self)
	load("res://tests/party_combat.gd").new().run(self)
	load("res://tests/party_orders.gd").new().run(self)
	load("res://tests/party_hud.gd").new().run(self)
	load("res://tests/party_hp.gd").new().run(self)
	load("res://tests/party_experience.gd").new().run(self)
	load("res://tests/party_loot_field.gd").new().run(self)
	load("res://tests/party_settlement.gd").new().run(self)
	load("res://tests/party_gear.gd").new().run(self)
	load("res://tests/party_gear_field.gd").new().run(self)
	load("res://tests/party_growth.gd").new().run(self)
	load("res://tests/party_growth_field.gd").new().run(self)
	await load("res://tests/party_inventory_ui.gd").new().run(self)
	await load("res://tests/party_transfer.gd").new().run(self)
	await load("res://tests/party_growth_ui.gd").new().run(self)
	await load("res://tests/party_supplies.gd").new().run(self)
	load("res://tests/party_threat.gd").new().run(self)
	load("res://tests/party_melee.gd").new().run(self)
	load("res://tests/party_ranged.gd").new().run(self)
	load("res://tests/party20_routes.gd").new().run(self)
	load("res://tests/pet07.gd").new().run(self)
	load("res://tests/pet08.gd").new().run(self)
	load("res://tests/healing.gd").new().run(self)
	load("res://tests/party_care.gd").new().run(self)
	load("res://tests/pet_growth.gd").new().run(self)
	load("res://tests/taunt.gd").new().run(self)
	await test_city_ui_reuse()
	await test_inn()
	await test_scrim_clicks()
	await test_world_menu()
	await test_city_travel(starting_sidebar_width)
	test_exploration_time()
	await test_activity_log()
	test_helmets()
	test_inventory_gear()
	await test_unarmed()
	test_field_attack()
	test_combat_growth()
	test_combat_passives()
	test_status_cards()
	load("res://tests/field_ailments.gd").new().run(self)
	test_luck()
	test_element_damage()
	test_active_skills()
	load("res://tests/shared_melee.gd").new().run(self)
	load("res://tests/shield_skills.gd").new().run(self)
	load("res://tests/npc_shield_bash.gd").new().run(self)
	load("res://tests/npc_shield_defense.gd").new().run(self)
	await test_taming_effect()
	await test_skill_wheel()
	await test_field_shortcuts()
	await test_rescue()
	await test_character_info()
	check(not game.stock("smith").has("axe") and not game.stock("smith").has("arrow") and game.stock("smith").has("sword"), "smith filters unlisted weapon IDs")
	check(game.buy("smith", "sword"), "purchase from eligible city shop")
	var purchased: Dictionary = game.bag_item_at(Vector2i(1, 0))
	check(purchased.type == "sword" and game.sell("smith", purchased) and not game.sell("smith", purchased), "sell owned weapon once")
	var health: Dictionary = game.bag_item_at(Vector2i.ZERO)
	# Exercise stack and slot limits independently of weight.
	var saved_strength: int = game.player.attributes.str
	game.player.attributes.str = 3000
	health.quantity = 9999
	check(game.add_item("health") and game.bag_item_at(Vector2i(1, 0)).quantity == 1, "stack overflows to next slot")
	game.player.hp = 1
	check(game.use_item(health) and health.quantity == 9998, "use consumes one from selected stack")
	for i in range(62):
		check(game.add_item("sword"), "each weapon occupies a slot")
	check(not game.add_item("sword") and game.bag_item_at(Vector2i(7, 7)).type == "sword", "64-cell capacity")
	check(game.add_item("health") and health.quantity == 9999, "existing stack accepts items in full bag")
	check(not game.unequip(game.item_at_slot("body")), "full bag cannot accept equipped item")
	game.player.items = []
	for i in range(64):
		check(game.add_item("sword"), "distinct weapons fill 64 cells")
	check(not game.add_item("sword"), "65th weapon rejected")
	game.player.items = []
	game.add_item("arrow")
	var arrows: Dictionary = game.bag_item_at(Vector2i.ZERO)
	arrows.quantity = 9999
	game.add_item("arrow")
	arrows.quantity = 9998
	check(game.move_item(game.bag_item_at(Vector2i(1, 0)), Vector2i.ZERO) and arrows.quantity == 9999 and game.player.items.size() == 1, "arrow stacks merge up to the cap")
	game.player.attributes.str = saved_strength
	adventure.show_city("inventory")
	check(adventure.screen.find_children("*", "PopupPanel", true, false).size() == 1, "inventory popup opens")
	for section in ["character", "journal", "companions", "inventory"]:
		adventure._service_popup(section)
		await process_frame
		var personal: PopupPanel = adventure.personal_popup
		check(personal.visible and personal.get_meta("section") == section, "switch to " + section)
		var header := personal.get_node("Contents").get_child(0) as PanelContainer
		var title := header.get_child(0) as Label
		var close := header.get_child(1) as Button
		check(personal.content_scale_factor == 1.0, "native popup scale for " + section)
		check(header.size.y == 75 and title.get_theme_font_size("font_size") == 42, "personal title dimensions: " + section)
		check(close.size == Vector2(57, 57) and close.position == Vector2(header.size.x - 66, 9), "personal close button geometry: " + section)
		check(personal.size == adventure.FIXED_POPUP_SIZES[section], "fixed size after switching to " + section)
		if section == "companions":
			check(personal.size == Vector2i(1326, 938), "companion window dimensions")
			check(personal.find_children("*", "Label", true, false).filter(func(l): return l.text == "빈자리").size() == 3,
				"solo adventurer has three vacant human slots")
			check(not personal.find_children("*", "Button", true, false).any(func(b):
				return b.text in ["현재 도시", "전체 인물", "대기", "출전", "교체"]),
				"no resident directory or reserve management in the companion window")
		check(adventure.screen.find_children("*", "PopupPanel", true, false).size() == 1, "one personal popup")
		var shades: Array = adventure.screen.get_children().filter(func(child: Node):
			return child is ColorRect and child.color == Color(0, 0, 0, 0.25))
		check(shades.size() == 1, "one 75% transparent backdrop")
	adventure.personal_popup.hide()
	await process_frame
	await process_frame
	check(adventure.screen.find_children("*", "PopupPanel", true, false).is_empty(), "close returns to the city")
	adventure.show_city("shops")
	check(adventure.screen.find_children("*", "PopupPanel", true, false).size() == 1, "shop popup opens")
	adventure.show_menu()
	var saved_npcs: Array = game.player.randomNpcs.duplicate(true)
	var saved_parties: Array = game.player.npcParties.duplicate(true)
	sheet.updated.emit()
	check(game.data.npcs.size() == 13 and game.player.randomNpcs == saved_npcs and game.data.drops.has("slime"), "catalog refresh retains NPCs and loot")
	check(game.save_slot(1) == OK, "save active journey")
	var saved_gold := int(game.player.gold)
	var saved_name := str(game.player.name)
	game.player.gold += 300
	adventure.screen.find_children("*", "Button", true, false).filter(func(b): return b.text == "불러오기")[0].pressed.emit()
	var load_button: Button = adventure.screen.find_children("*", "Button", true, false).filter(func(b: Button): return b.text == "불러오기")[0]
	load_button.pressed.emit()
	check(adventure.fading and adventure.path == "slots", "slot load fades out first")
	while adventure.fading:
		await process_frame
	check(adventure.path == "city" and game.player.gold == saved_gold and game.player.name == saved_name, "loading restores the journey")
	check(game.player.randomNpcs == saved_npcs, "restore all generated residents and their equipment")
	check(game.player.npcParties == saved_parties, "restore party membership and leader order")
	await test_raid()
	test_roster_migration()
	test_slot_recovery()
	game.player = {"experience": 0, "items": [], "gold": 17}
	for kind: String in game.data.monsters:
		var before := int(game.player.experience)
		var rewards: Array = game.defeat(kind)
		check(game.player.experience > before and rewards.all(func(id): return game.data.items.has(id)), "valid rewards " + kind)
	check(game.player.items.is_empty() and game.player.gold == 17, "kill preserves inventory and gold")
	check(not game.load_slot(0), "invalid slot cannot replace the active game")
	clear_test_saves()
	print("Godot smoke test failures: ", failures)
	quit(1 if failures else 0)


func clear_test_saves() -> void:
	var store = game.JourneyStore.new(game.save_path, game._prepare_journey)
	for id in [1, 2, 3]:
		for backup in [true, false]:
			for ext in ["", ".damaged", ".tmp"]:
				var path: String = store.path_for(id, backup) + ext
				if FileAccess.file_exists(path):
					DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(store.directory.path_join("backup"))
	DirAccess.remove_absolute(store.directory)
	if FileAccess.file_exists(game.save_path):
		DirAccess.remove_absolute(game.save_path)


func test_raid() -> void:
	var before: Dictionary = game.player
	var history: Array = game.log_entries.duplicate()
	var original_path: String = game.save_path
	game.save_path += ".raid"
	game.player = before.duplicate(true)
	game.player.adventurerRank = "G"
	game.player.companions = []
	var raid = game.raid
	var city := int(game.player.city)
	check(raid.state.is_empty() and raid.notice() == "", "old saves have no automatic raid")
	game._advance_days(61)
	check(raid.state.is_empty(), "test raids never appear naturally")
	adventure.raid_ui.test_button()
	await process_frame
	var popup: PopupPanel = adventure._top_modal()
	check(popup.get_meta("section") == "raid_test" and raid.state.city == city, "test button uses current city")
	check(not raid.start() and raid.count() == 0 and raid.remaining() == 60, "fresh raid is empty and cannot be replaced")
	check(not raid.recruit(city, false), "no automatic recruitment on day zero")
	popup.hide()
	await process_frame
	adventure.show_city("guild")
	var guild: PopupPanel = adventure._top_modal()
	adventure._service_popup("raid_board", guild)
	var board: PopupPanel = adventure._top_modal()
	adventure._service_popup("raid_roster", board)
	var list: PopupPanel = adventure._top_modal()
	check(list.find_child("RaidRoster", true, false).empty.visible, "empty participant list")
	for key in ["melee", "ranged", "magic"]:
		check(list.find_child("RaidStyle_" + key, true, false).text == "0명", "no phantom participants before enrollment")
	list.hide()
	await process_frame
	await process_frame
	var apply: Button = board.find_child("RaidApply", true, false)
	apply.pressed.emit()
	await process_frame
	popup = adventure._top_modal()
	var submit: Button = popup.find_child("SubmitRaid", true, false)
	check(popup.get_meta("section") == "raid_apply" and not submit.disabled and not raid.party_locked(), "application awaits confirmation")
	submit.pressed.emit()
	await process_frame
	check(raid.party_locked() and not raid.join() and raid.count() == 1, "player registers exactly once")
	check(popup.find_child("ReviewParty", true, false) != null and popup.find_child("SubmitRaid", true, false) == null, "read-only confirmation")
	popup.hide()
	await process_frame
	await process_frame
	check(game.save_slot(1) == OK, "save before recruitment")
	game._advance_days(45, false, true)
	var ids: Array = raid.state.npcs.duplicate()
	check(raid.ready() and raid.count() == 12 and not raid.recruit(), "whole teams stop recruiting at threshold")
	check(raid.valid(game.player) and raid.notice() == "ready" and not raid.departure_due(), "consistent party lineup and pending announcement")
	check(game.load_slot(1) and raid.count() == 1, "restore before recruitment")
	game._advance_days(45, true)
	check(raid.state.npcs == ids and raid.remaining() == 15, "replayable after travel and month changes")
	adventure._service_popup("raid_roster", board)
	list = adventure._top_modal()
	var roster: Control = list.find_child("RaidRoster", true, false)
	var totals := {"melee":0, "ranged":0, "magic":0}
	for member: Dictionary in raid.participants():
		var style: String = member.actor.get("combatStyle", "")
		var key := style if game.CombatStyle.STYLES.has(style) else "unknown"
		totals[key] = totals.get(key, 0) + 1
	for key: String in totals:
		check(roster.find_child("RaidStyle_" + key, true, false).text == "%d명" % totals[key], "counts include registered player and NPCs " + key)
	check(roster.matches.size() == 12 and roster.matches[0].is_player and roster.pref_value.text == game.CombatStyle.weapon_name(game.player), "raid leader profile")
	list.hide()
	await process_frame
	await process_frame
	var bad: Dictionary = game.player.duplicate(true)
	bad.raid.npcs[1] = bad.raid.npcs[0]
	check(not raid.valid(bad), "duplicate registration rejected")
	adventure.raid_ui.show_notice()
	check(adventure._top_modal() == board, "raid announcement waits for a clear world map")
	board.hide()
	await process_frame
	guild.hide()
	await process_frame
	await process_frame
	popup = adventure._top_modal()
	check(popup != null and popup.get_meta("section") == "raid_alert", "ready announcement at world map")
	if popup:
		popup.hide()
	await process_frame
	await process_frame
	check(raid.departure_due() and adventure.world_guild_notice.visible and raid.notice().is_empty(), "ready red dot after notice")
	game.player.city = 1 if city != 1 else 2
	check(not raid.departure_due() and not raid.depart(), "can only depart at the hosting guild")
	game.player.city = city
	adventure.show_city("guild")
	popup = adventure._top_modal()
	check(popup.get_meta("section") == "raid_depart", "guild visit presents departure first")
	var depart: Button = popup.find_children("*", "Button", true, false).filter(func(b): return b.text == "예")[0]
	depart.pressed.emit()
	await process_frame # Popup actions run deferred.
	while adventure.fading:
		await process_frame
	await check_raid_field(ids)
	game._advance_days(61)
	check(raid.state.status == "standby" and raid.state.npcs == ids and raid.notice() == "", "standby cannot expire")
	check(game.save_slot(2) == OK and game.load_slot(2) and raid.state.status == "standby", "restore frozen raid")
	check(raid.can_enter(), "pre-map standby save can enter")
	game.player.city = 1 if city != 1 else 2
	check(not raid.can_enter(), "re-entry limited to host city")
	game.player.city = city
	adventure.enter_raid()
	while adventure.fading:
		await process_frame
	check(adventure.field.company.actors.size() == ids.size(), "same roster after load")
	var fight = adventure.field
	var starting_gold: int = game.player.gold
	fight._hurt_player(999999)
	fight._process(1.1)
	check(fight.raid_spectating and not fight.closed and game.player.hp == 0, "fallen player watches remaining combatants without regenerating")
	for actor: Dictionary in fight.party.actors:
		fight._hurt_companion(actor, 999999)
	fight._process(0.01)
	while adventure.fading:
		await process_frame
	check(adventure.path == "city" and game.player.hp > 0 and raid.state.is_empty(), "wipe closes contract and restores player")
	check(game.player.gold == starting_gold and raid.stock().is_empty(), "no rewards for defeat")
	popup = adventure._top_modal()
	check(popup and popup.find_child("RaidResult", true, false) != null, "defeat results shown")
	popup.hide()
	await process_frame
	check(game.load_slot(2) and raid.can_enter(), "standby save remains playable")
	adventure.enter_raid()
	while adventure.fading:
		await process_frame
	adventure.field._return_to_city()
	popup = adventure._top_modal()
	check(popup and popup.get_meta("section") == "raid_retreat", "retreat requires confirmation")
	popup.hide()
	await process_frame
	check(not adventure.field.closed, "cancel retreat resumes battle")
	adventure.field._return_to_city()
	popup = adventure._top_modal()
	popup.find_children("*", "Button", true, false).filter(func(b): return b.text == "철수하기")[0].pressed.emit()
	await process_frame
	while adventure.fading:
		await process_frame
	check(raid.state.is_empty() and game.player.gold == starting_gold and raid.stock().is_empty(), "confirmed retreat pays nothing")
	adventure._top_modal().hide()
	await process_frame
	check(raid.start(), "reset frees test contract")
	while raid.recruit():
		pass
	check(raid.count() == 12 and raid.closed_to_player() and not raid.join() and not raid.recruit(),
		"NPCs may fill the last seat, no late registration")
	check(raid.notice().is_empty() and not raid.departure_due() and not raid.party_locked(), "no alert or lock for bystander")
	check(game.save_slot(2) == OK and game.load_slot(2) and raid.closed_to_player(), "closed roster persists on closing day")
	adventure.show_city("guild")
	guild = adventure._top_modal()
	adventure._service_popup("raid_board", guild)
	board = adventure._top_modal()
	var closed: Button = board.find_child("RaidApply", true, false)
	check(closed.disabled and closed.text == "인원 마감", "closed board rejects enrollment")
	board.hide()
	guild.hide()
	await process_frame
	game._advance_days(1, false, true)
	check(raid.state.is_empty() and not raid.local(), "closed NPC quest vanishes the following day during exploration")
	check(raid.start(), "next test after automatic cleanup")
	game.player.companions = [{"kind":"wolf", "name":"늑대", "hp":3}, {"kind":"wolf", "name":"늑대", "hp":4}]
	game.player.party = {"members":["동료"]}
	check(raid.join() and raid.count() == 2 and raid.state.allies == ["member:0"], "legacy name-only adventurer can join without pets")
	while raid.recruit():
		pass
	check(raid.valid(game.player) and raid.count() == 12 and raid.participants()[0].is_player, "exact human roster")
	raid.acknowledge("ready")
	var pending: Dictionary = game.player.raid.duplicate(true)
	check(raid.depart(), "registered party can depart")
	adventure._enter_field(adventure.Expedition.RAID_TEST)
	var trial = adventure.field
	check(trial.field_companions.is_empty() and trial.company.actors.size() == 11, "human registrations only, no pets")
	check(trial.company.actors.all(func(a): return a.has("look")), "all human actors")
	adventure.show_city()
	game.player.raid = pending
	var today: int = game.player.elapsedDays
	raid.shorten(10)
	check(raid.notice() == "warning" and raid.misses_deadline(10), "warn before a long rest")
	raid.acknowledge("warning")
	raid.shorten(1)
	check(raid.notice() == "last" and game.player.elapsedDays == today, "test controls shorten only the contract")
	var money: int = game.player.gold
	var reputation: Dictionary = game.player.get("cityReputation", {}).duplicate()
	var points: int = root.get_node("Guild").ledger().contribution
	game._advance_days(1)
	check(raid.notice() == "expired" and not raid.depart() and not raid.recruit(), "day zero remaining expires the raid")
	check(game.player.gold == money and game.player.get("cityReputation", {}) == reputation and root.get_node("Guild").ledger().contribution == points, "test penalty is a preview")
	raid.acknowledge("expired")
	check(raid.notice().is_empty(), "expiration notice shown once")
	load("res://tests/raid_pet_rules.gd").new().run(self)
	clear_test_saves()
	game.save_path = original_path
	game.player = before
	game.log_entries.assign(history)
	adventure.show_city()
	await process_frame


func check_raid_field(ids: Array) -> void:
	var field = adventure.field
	check(adventure.path == "field" and field.testing and field.raid_test and field.exits.visible, "accept opens the returnable raid arena")
	check(field.meadow.get_size() * 2 == field.world_size and field.world_size == Vector2(2304, 1280), "2x B3 chamber")
	check(field.company.actors.map(func(a): return a.member.actor.id) == ids, "exact registered NPCs")
	var boss: Dictionary = field.enemies[0]
	field._summon_test_boss("slime_king")
	check(field.enemies.size() == 1 and boss.kind == "death_knight" and boss.boss, "one death knight, no test summons")
	check(boss.at == Vector2(1152, 404) and field.position_on_map.y >= 860, "opposing deployments")
	field.position_on_map = Vector2(1152, 1120)
	field.skills.dash_direction = Vector2.DOWN
	field.skills.dash_left = 140
	field.skills.advance_dash(1.0)
	check(field.position_on_map.y < 1196 and field.skills.dash_left == 0, "actual dash stops before the south corridor")
	field.position_on_map = Vector2(292, 336)
	field._set_destination(Vector2(292, 516))
	check(not field.waypoints.is_empty(), "player click routes around the brazier")
	var first: Vector2 = field.company.actors[0].at
	for frame in 60:
		field._process(1.0 / 30)
	check(boss.at == boss.home and field.company.actors[0].at != first, "opening grace and NPC movement")
	for actor in field.company.actors:
		check(field._passable(actor.at), "NPC stays on walkable ground")
	var original: Dictionary = field.original_player
	var gold: int = original.gold
	var raid = game.raid
	var old: Dictionary = original.duplicate(true)
	old.erase("raidSerial")
	var store = game.JourneyStore.new(game.save_path, game._prepare_journey)
	check(store.write(3, old, field.original_log) == OK, "write pre-settlement standby fixture")
	var points: int = root.get_node("Guild").ledger().contribution
	var purses := {}
	for id: String in ids:
		purses[id] = game.loot.wallet(id)
	game.player.gold += 100
	field._deal_damage(boss, 1200)
	field._hurt_player(999999)
	field._deal_damage(boss, 100000, field.DamageKind.DIRECT, true, false, "", ids[0])
	field._process(0.01)
	var receipt: Dictionary = field.raid_report
	while adventure.fading:
		await process_frame
	check(is_same(game.player, original) and not raid.can_enter() and raid.state.is_empty(), "victory restores world and consumes contract")
	var result: Control = adventure._top_modal().find_child("RaidResult", true, false)
	check(result and receipt.outcome == "victory" and result.rows.size() == 12, "victory shows all contributors")
	var paid := 0
	var damage := 0
	for row: Dictionary in receipt.rows:
		var received: int = game.loot.wallet(row.id) - (gold if row.id == "player" else purses[row.id])
		check(row.base == 10000 and received == row.base + row.extra, "individual raid payment " + row.id)
		if row.id == "player":
			check(row.down and row.damage == 1200 and row.extra > 0, "downed contributor retains share")
		elif row.id != ids[0]:
			check(row.extra == 0, "zero score gets only base")
		paid += row.extra
		damage += row.damage
	check(raid.stock().size() == 1 and raid.stock()[0].type == receipt.type, "one local listing per victory")
	check(damage == boss.combat.max and paid == receipt.pool and paid * 100 == receipt.price * 60, "capped damage and conserved payout")
	check(root.get_node("Guild").ledger().contribution == points, "raid score does not affect guild rank")
	result.confirmed.emit()
	await process_frame
	check(game.save_slot(2) == OK and game.load_slot(2), "settled world save")
	for id: String in ids:
		if not old.get("npcBags", {}).has(id):
			var volunteer := {"member":{"is_ally":false}, "id":id, "skills":[]}
			game.Potions.prepare_raid(volunteer)
			check(volunteer.potion_counts.hp == 3, "gold-only wallet preserves the next raid kit")
			break
	var shares := [{"total":2}, {"total":2}, {"total":1}]
	raid.Settlement.split(shares, 13)
	check(shares[0].extra == 5 and shares[1].extra == 5 and shares[2].extra == 3, "largest remainder conserves shillings")
	var empty := [{"total":0}, {"total":0}]
	raid.Settlement.split(empty, 10)
	check(empty[0].extra == 5 and empty[1].extra == 5, "zero score fallback")
	check(not raid.Settlement.settle(raid, receipt) and raid.stock().size() == 1 and game.player.gold == original.gold, "no repayment after load")
	game._advance_days(59)
	check(raid.stock().size() == 1, "one sale day left")
	game._advance_days(1)
	check(raid.stock().is_empty() and game.player.raidStock.is_empty(), "60 days expires even without active raid")
	check(game.load_slot(3) and raid.can_enter() and raid.battle_id() == "dk-1", "legacy standby recovered without stock")
	adventure.show_city()


func test_roster_migration() -> void:
	var original_path: String = game.save_path
	game.save_path += ".migration"
	var store = game.JourneyStore.new(game.save_path, game._prepare_journey)
	var path: String = store.path_for(1)
	DirAccess.make_dir_recursive_absolute(store.directory)
	# Recreate the v2 slot format, including a veteran in a town that no
	# longer rolls B ranks. The original 100 people cannot move or reroll.
	var previous: Dictionary = game.player.duplicate(true)
	var roster: Array = previous.randomNpcs
	previous.randomNpcs = []
	previous.erase("npcCompanions")
	previous.erase("npcPetsAssigned")
	previous.erase("npcParties")
	for npc: Dictionary in roster:
		npc.erase("trainer")
		npc.skills = npc.skills.filter(func(skill): return skill.id != "taming")
	var old_counts := [10, 7, 7, 9, 6, 5, 7, 5, 9, 6, 9, 8, 6, 6]
	var by_rank := [30, 30, 22, 12, 5, 1]
	for rank in by_rank.size():
		var candidates := roster.filter(func(n): return n.adventurerRank == game.AdventurerRoster.RANKS[rank])
		previous.randomNpcs.append_array(candidates.slice(0, by_rank[rank]))
	var index := 0
	for city in old_counts.size():
		for i in old_counts[city]:
			previous.randomNpcs[index].id = "adventurer_%03d" % (index + 1)
			previous.randomNpcs[index].city = city + 1
			index += 1
	# Older builds rolled all eight eyes on every head. Preserve the face itself.
	for i in 4:
		previous.randomNpcs[i].gender = "여" if i < 2 else "남"
		previous.randomNpcs[i].appearance.hair = 1
		previous.randomNpcs[i].appearance.skin = 6 + i % 2
		previous.randomNpcs[i].appearance.eye = 8
	previous.randomNpcs[4].appearance.skin = 5
	previous.randomNpcs[4].appearance.eye = 8
	var v2 := ConfigFile.new()
	var text := Marshalls.variant_to_base64({"player":previous, "journal":["이전 모험 기록"]})
	v2.set_value("slot_1", "version", 2)
	v2.set_value("slot_1", "payload", text)
	v2.set_value("slot_1", "checksum", text.sha256_text())
	check(v2.save(path) == OK and game.load_slot(1), "read v2 slot with 100 residents")
	var original := FileAccess.get_file_as_string(path)
	var expanded: Array = game.player.randomNpcs
	var expected: Array = previous.randomNpcs.duplicate(true)
	for i in 4:
		expected[i].appearance.eye = 1
	for npc: Dictionary in expected:
		if not game.social.pets(npc.id).is_empty():
			npc.skills.append({"id":"taming", "level":1})
	check(expanded.size() == 500 and expanded.slice(0, 100) == expected, "old residents retain their builds with corrected eyes and pet skills")
	test_npc_parties()
	var parties: Array = game.player.npcParties.duplicate(true)
	check(game.load_slot(1) and game.player.randomNpcs == expanded and FileAccess.get_file_as_string(path) == original,
		"repeatable migration without changing v2 on disk")
	check(game.player.npcParties == parties, "repeatable party assignment after expanding v2")
	var ranks := {}
	var ids := {}
	var counts := {}
	for npc: Dictionary in expanded:
		ids[npc.id] = true
		counts[npc.city] = counts.get(npc.city, 0) + 1
		ranks[npc.adventurerRank] = ranks.get(npc.adventurerRank, 0) + 1
	check(ids.size() == 500 and counts == game.AdventurerRoster.POPULATION
		and ranks == {"G":140, "F":135, "E":110, "D":80, "C":30, "B":5}, "migration preserves town totals and national rank quotas")
	check(game.save_slot(1) == OK and FileAccess.get_file_as_string(store.path_for(1, true)) == original, "retain v2 backup on first v3 save")
	var summary: Dictionary = game.slot_info(1, true)
	check(summary.state == "primary" and summary.player == {"name":previous.name, "city":previous.city}, "slot cards read only the summary")
	check(FileAccess.get_file_as_string(path).length() < original.length() and game.load_slot(1) and game.player.randomNpcs == expanded,
		"compressed 500-person save smaller than previous 100-person save and round trips")
	var broken := ConfigFile.new()
	check(broken.load(path) == OK, "read compressed save")
	broken.set_value("slot_1", "summary", "altered")
	check(broken.save(path) == OK and game.slot_info(1, true).state == "backup" and game.load_slot(1)
		and game.player.randomNpcs == expanded, "damaged v3 summary and full load both recover v2")
	clear_test_saves()
	game.save_path = original_path


func test_slot_recovery() -> void:
	var original_path: String = game.save_path
	game.save_path += ".recovery"
	var store = game.JourneyStore.new(game.save_path, game._prepare_journey)
	var old := ConfigFile.new()
	var copy: Dictionary = game.player.duplicate(true)
	copy.erase("visits")
	copy.erase("randomNpcs")
	copy.erase("npcCompanions")
	copy.erase("npcPetsAssigned")
	copy.erase("npcParties")
	copy.visited = [1, 5]
	copy.city = 1
	copy.start_city = 1
	for id in [1, 2, 3]:
		var section := "slot_%d" % id
		old.set_value(section, "version", 1)
		old.set_value(section, "player", copy if id != 2 else {"name":"incomplete"})
		old.set_value(section, "journal", ["옛 기록"])
	check(old.save(game.save_path) == OK, "create isolated legacy slots")
	var before := FileAccess.get_file_as_string(game.save_path)
	var live: Dictionary = game.player
	check(game.slot_info(2).state == "damaged" and not game.load_slot(2) and is_same(live, game.player), "bad legacy slot leaves journey intact")
	check(game.slot_info(3).state == "legacy" and game.load_slot(3), "read another slot from the same legacy file")
	check(game.slot_info(3).state == "primary" and game.log_entries[1] == "옛 기록", "migrate on first successful load")
	var residents: Array = game.player.randomNpcs.duplicate(true)
	check(residents.size() == 500 and game.slot_info(3).player.randomNpcs == residents, "legacy conversion populates and saves residents")
	# Change the leader to catch even a deterministic reroll on travel or load.
	game.player.npcParties[0].reverse()
	var parties: Array = game.player.npcParties.duplicate(true)
	check(game.player.visits == [1, 5] and game.travel(2) and game.player.visits.has(2), "legacy visits survive next trip")
	check(game.player.randomNpcs == residents, "travel does not reroll residents")
	check(game.player.npcParties == parties, "travel preserves parties and their leaders")
	check(is_same(game.player.appearance.attributes, game.player.attributes), "attribute updates remain linked after loading")
	var path: String = store.path_for(3)
	var guild: Node = root.get_node("Guild")
	game.player.adventurerRank = "D"
	var offers: Array = guild.board()
	for q: Dictionary in [offers.back(), offers.front()]:
		check(guild.accept(q), "accept two quests in chosen order")
	var order: Array = guild.active().keys()
	game.player.gold = 111
	check(game.save_slot(3) == OK, "save first generation")
	game.player.gold = 222
	check(game.save_slot(3) == OK, "rotate previous generation")
	var broken := ConfigFile.new()
	broken.set_value("slot_3", "version", 2)
	broken.set_value("slot_3", "payload", "truncated")
	check(broken.save(path) == OK, "simulate invalid slot checksum")
	check(game.slot_info(3).state == "backup" and game.load_slot(3) and game.player.gold == 111, "use last valid backup")
	check(game.player.randomNpcs == residents, "backup recovers the original residents")
	check(game.player.npcParties == parties, "backup recovers the saved party leaders")
	game.player.gold = 333
	check(guild.active().keys() == order, "quest order survives backup recovery")
	check(game.save_slot(3) == OK and FileAccess.file_exists(path + ".damaged"), "preserve damaged primary on next save")
	check(broken.save(path) == OK and game.load_slot(3) and game.player.gold == 111, "recovery never rotates a broken primary into backup")
	check(game.save_slot(1) == OK and game.slot_info(3).state == "backup", "slots remain independent")
	check(FileAccess.get_file_as_string(game.save_path) == before, "legacy source remains byte-identical")
	broken.set_value("slot_3", "version", 99)
	check(broken.save(path) == OK and game.slot_info(3).read_only and game.save_slot(3) != OK, "protect a future save format")
	clear_test_saves()
	game.save_path = original_path


func test_generated_adventurers() -> void:
	var weights := [0, 0, 0, 0, 0, 0, 0]
	for roll in range(1, 101):
		weights[game.AdventurerRoster._head_for_roll(roll) - 1] += 1
	check(weights == [26, 26, 26, 10, 10, 1, 1], "generated head probabilities across every roll")
	var ranks := {}
	var ids := {}
	var names := {game.player.name.to_lower():true}
	var everyone: Array = game.npc_roster()
	check(everyone.size() == 513 and everyone.slice(0, 13) == game.data.npcs, "random residents supplement fixed NPCs")
	for npc: Dictionary in everyone:
		check(not ids.has(npc.id) and not names.has(npc.name) and not names.has(npc.english.to_lower()), "unique NPC identity " + npc.name)
		ids[npc.id] = true
		names[npc.name] = true
		names[npc.english.to_lower()] = true
	var portrait = adventure.AdventurerPreview.new()
	for npc: Dictionary in game.player.randomNpcs:
		var shield_user: bool = npc.adventurerRank != "G" and npc.equipment.has("left") and game.data.items.get(npc.equipment.get("right", ""), {}).get("weaponClass") == "방패"
		var skills := {}
		for skill: Dictionary in npc.skills:
			check(skill.id in game.data.active and skill.id not in skills and skill.level in range(1, 11), "unique legal skill " + npc.id)
			skills[skill.id] = skill.level
		check(skills.has("taunt") == shield_user and skills.has("shield_block") == shield_user and skills.has("magic_arrow") == (npc.role == "staff")
			and skills.has("taming") == (not game.social.pets(npc.id).is_empty()), "rank, equipment and pet skills " + npc.id)
		check(npc.appearance.skin < 6 or npc.appearance.eye == 1, "generated rare head uses eyes 1 " + npc.id)
		ranks[npc.adventurerRank] = ranks.get(npc.adventurerRank, 0) + 1
		var total := 0
		for attribute: Array in game.data.attributes:
			total += int(npc.attributes[attribute[0]])
		check(npc.level == total - 49 and not game.city(npc.city).is_empty(), "NPC sheet stat budget and home " + npc.name)
		var gear: Dictionary = npc.equipment
		var weapon: Dictionary = game.data.items[gear.left]
		check(weapon.kind == npc.role and game.weapon_sprites.has(gear.left) and gear.body in game.armor_types.values(), "wearable role and body " + npc.name)
		check(npc.preferredWeapon == game.AdventurerRoster.CombatStyle.loadout(gear, game.data.items)
			and npc.combatStyle == game.AdventurerRoster.CombatStyle.style(npc.preferredWeapon), "starting combat profile " + npc.id)
		if npc.role == "bow":
			check(gear.get("right") == "arrow", "archer has ammunition " + npc.name)
		elif weapon.hands == 2 or game.weapon_sprites[gear.left].family.begins_with("two_"):
			check(not gear.has("right"), "two-handed weapon has no offhand " + npc.name + " " + gear.left)
		elif npc.preferredWeapon.ends_with("_shield"):
			check(gear.has("right") and game.data.items[gear.right].shield, "one-handed weapon and shield " + npc.name)
		elif npc.preferredWeapon == "dual":
			check(gear.has("right") and game.data.items[gear.right].hands == 1 and game.npc_stats(npc).attacks.size() == 2, "dual wielding " + npc.name)
		else:
			check(not gear.has("right"), "solo one-handed weapon " + npc.name)
		for slot: String in gear:
			var item: Dictionary = game.data.items[gear[slot]]
			check(slot in item.slots and game.meets_requirements(item, npc.attributes)
				and game.texture(item.get("image", "")) != null, "usable NPC gear " + npc.name + " " + slot)
		portrait.use_npc(npc)
		var layers: Array = adventure.AdventurerPreview._body_layers(portrait.appearance, 1)
		check(layers.all(func(path): return game.texture("resource/Sprites/" + path + ".png") != null), "generated portrait " + npc.name)
	portrait.free()
	check(ranks == {"G":140, "F":135, "E":110, "D":80, "C":30, "B":5}, "starting world has the intended adventurer ranks")
	test_npc_parties()


func test_npc_parties() -> void:
	var quotas := {30:[1, 2, 1], 40:[3, 2, 1], 50:[3, 2, 2]}
	var totals := [0, 0, 0]
	var counts := {}
	var by_id := {}
	var grouped := {}
	for npc: Dictionary in game.player.randomNpcs:
		by_id[npc.id] = npc
	for city in game.AdventurerRoster.POPULATION:
		counts[city] = [0, 0, 0]
	var parties: Array = game.player.npcParties
	check(parties.size() == 70, "seventy NPC parties")
	for ids in parties:
		if not ids is Array or ids.size() not in [2, 3, 4] or not ids.all(func(id): return id is String and id in by_id):
			check(false, "each party contains two to four generated resident IDs")
			continue
		var members: Array = ids.map(func(id): return by_id[id])
		var leader: Dictionary = members[0]
		check(game.npc_party_name(members) == leader.name + " 파티", "party named for its first member " + leader.id)
		check(members.all(func(n): return n.city == leader.city), "local party " + leader.id)
		var ranks := members.map(func(n): return game.AdventurerRoster.RANKS.find(n.adventurerRank))
		check(ranks.max() - ranks.min() <= 1, "party spans at most one rank " + leader.id)
		counts[leader.city][ids.size() - 2] += 1
		totals[ids.size() - 2] += 1
		for id in ids:
			check(id not in grouped, "one party per resident " + id)
			grouped[id] = members
	check(totals == [26, 28, 16], "national party counts by size")
	check(game.npc_party_index(game.npc_roster()) == grouped, "each party member resolves to the same ordered roster")
	for id in by_id:
		check(game.npc_is_solo(id) == (id not in grouped), "only solo residents eligible for invitation " + id)
	var solo_b := 0
	for city in counts:
		check(counts[city] == quotas[game.AdventurerRoster.POPULATION[city]], "party sizes in city %d" % city)
		var local: Array = game.player.randomNpcs.filter(func(n): return n.city == city)
		for rank: String in game.AdventurerRoster.RANKS:
			var peers := local.filter(func(n): return n.adventurerRank == rank)
			var solo := peers.filter(func(n): return n.id not in grouped).size()
			if rank == "B":
				solo_b += solo
			else:
				check(2 * solo >= peers.size(), "at least half of rank %s solo in city %d" % [rank, city])
	check(solo_b >= 3, "at least three solo B ranks nationwide")
	var sample: Array = parties.front()
	var owners := {sample[0]:[{}, {}], sample[1]:[{}, {}, {}]}
	var teams: Array = game.NpcParties.new().generate(game.player.randomNpcs, owners)
	check(game.NpcParties.valid(teams, game.player.randomNpcs) and not teams.is_empty()
		and teams.all(func(ids): return sample[0] not in ids and sample[1] not in ids),
		"NPCs with multiple pets neither lead nor join newly generated parties")
	var remote: Dictionary = game.player.randomNpcs.filter(func(n): return n.city != by_id[sample[0]].city)[0]
	for invalid in [[sample, sample], [[sample[0], "unknown"]], [[sample[0], remote.id]], [[sample[0]]]]:
		check(not game.NpcParties.valid(invalid, game.player.randomNpcs), "reject invalid saved NPC membership")


func test_city_squares() -> void:
	test_generated_adventurers()
	var snapshot: Dictionary = game.player.duplicate(true)
	check(game.data.map.cities.size() == 14, "all fourteen city squares covered")
	for city: Dictionary in game.data.map.cities:
		game.player.city = int(city.id)
		adventure.show_city()
		var entrances: Array = adventure.screen.find_children("*", "Button", true, false).filter(
			func(b): return b.is_in_group("city_service_buttons") and b.text == "광장")
		check(entrances.size() == 1 and not entrances[0].disabled, "square access " + city.name)
		entrances[0].pressed.emit()
		await process_frame
		await process_frame
		var popup: PopupPanel = adventure._top_modal()
		check(popup.get_meta("section") == "square" and popup.get_meta("scrim").color == Color(0, 0, 0, 0.75), "square popup " + city.name)
		var residents: Array = game.npc_roster().filter(func(n): return int(n.city) == int(city.id))
		var generated: Array = game.player.randomNpcs.filter(func(n): return int(n.city) == int(city.id))
		check(generated.size() == game.AdventurerRoster.POPULATION[int(city.id)], "generated residents in " + city.name)
		check(generated.any(func(n): return n.adventurerRank == "G") and generated.any(func(n): return n.adventurerRank == "F"),
			"new adventurers available " + city.name)
		var roster := popup.find_child("Roster", true, false) as Control
		var square = roster.get_parent().get_parent()
		check(not popup.find_children("*", "Button", true, false).any(func(b): return b.text in ["현재 도시", "전체 인물"]),
			"no roster scope buttons " + city.name)
		check(square.matches == residents and square.count.text == "%d명" % residents.size(), "only local residents " + city.name)
		check_local_portraits(roster, int(city.id))
		if city.id == 1:
			check_fixed_popup(popup, Vector2i(1258, 861), "광장")
			square._select(game.data.npcs[0])
			square.skills_tab.pressed.emit()
			check(square.skill_grid.get_child_count() == 4 and square.skill_grid.get_child(2).get_child(1).text == "도발"
				and square.skill_grid.get_child(2).get_child(2).text == "Lv.4"
				and square.skill_grid.get_child(3).get_child(1).text == "방패 막기"
				and square.skill_grid.get_child(3).get_child(2).text == "Lv.4", "Luke sheet skill level in square")
			square.stats_tab.pressed.emit()
			await test_npc_roster(popup)
			await test_square_parties(popup, square)
		for owner: Dictionary in generated:
			var pets: Array = game.social.pets(owner.id)
			if pets.is_empty():
				continue
			square._select(owner)
			square.skills_tab.pressed.emit()
			check(square.pet_summary.visible and pets[0].name in square.pet_summary.text
				and ("%d마리" % pets.size()) in square.pet_summary.text, "square displays owned species and count")
			square.stats_tab.pressed.emit()
			check(not square.pet_summary.visible, "pet summary stays on skills tab")
			break
		var resident: Dictionary = generated.back()
		square.scroll.scroll_vertical = 10000
		await process_frame
		var last := roster.get_child((residents.size() - 1) % square.CARD_COUNT) as Button
		check(last.get_meta("npc_id") == resident.id and last.get_node("Portrait").is_processing(), "last resident visible " + city.name)
		last.pressed.emit()
		await process_frame
		var details := popup.find_child("Details", true, false)
		var labels := details.find_children("*", "Label", true, false).map(func(l): return l.text)
		check(labels.has(resident.name) and labels.has(game.data.items[resident.equipment.left].name)
			and labels.has("Lv.%d" % resident.level), "selected local adventurer " + city.name)
		check(not popup.find_children("*", "Label", true, false).any(func(l): return "전체 인물" in l.text or "광장에서 만날 수 있습니다" in l.text),
			"no remote location prompts " + city.name)
		popup.hide()
		await process_frame
	game.player.city = snapshot.city
	adventure.show_city()
	# City time continues to run while this modal is open.
	if snapshot.has("potionCooldowns"):
		snapshot.potionCooldowns = game.player.potionCooldowns
	check(game.player == snapshot, "browsing the square does not recruit or change player gear")


func test_npc_roster(popup: PopupPanel) -> void:
	var local := popup.find_child("Roster", true, false) as Control
	var square = local.get_parent().get_parent()
	var cards := local.get_children()
	var portraits := cards.map(func(row): return row.get_node("Portrait"))
	check(square.matches.size() == game.AdventurerRoster.POPULATION[1] + 7 and square.matches[0].id == "luke",
		"fixed capital residents precede generated residents")
	check(cards.size() == 8 and square.active_portraits.size() == 7, "seven full cards and one reserved for partial rows")
	check(square.style_value.text == "근접 무기" and square.pref_value.text == "검/방패"
		and cards[0].get_node("Weapon").text == "근접 무기  ·  검/방패", "same preference in card and profile")
	var archer := local.get_child(2) as Button
	archer.pressed.emit()
	await process_frame
	var details := popup.find_child("Details", true, false) as Control
	var labels := details.find_children("*", "Label", true, false).map(func(l): return l.text)
	check(labels.has("실버스텔라") and labels.has("은빛 궁수") and labels.has("사냥용 활") and labels.has("화살"),
		"selected resident name, title and equipped weapons")
	check(game.data.attributes.all(func(a): return labels.has(a[1])) and labels.has("40"), "eight attributes including archer agility")
	var detail_nodes := details.get_children()
	var actions := details.find_children("*", "Button", true, false).filter(func(b): return b.text in ["대화하기", "선물하기", "동료 제안"])
	check(actions.size() == 3 and actions.all(func(b): return b.is_visible_in_tree()) and not square.talk_button.disabled
		and square.gift_button.disabled
		and square.invite_button.disabled, "talk available before recruitment requirements are met")
	# Move across every slot boundary, checking both partially visible ends and every resident.
	for i in range(square.matches.size() - 7):
		square.scroll.scroll_vertical = i * square.STRIDE + 20
		check(square.active_portraits.size() == 8, "partial rows animate at offset %d" % i)
		for j in range(i, i + 8):
			var row := cards[j % 8] as Button
			var npc: Dictionary = square.matches[j]
			check(row.visible and row.get_meta("npc_id") == npc.id and row.get_node("Name").text == npc.name
				and row.get_node("Weapon").text == "%s  ·  %s" % [game.CombatStyle.style_name(npc), game.CombatStyle.weapon_name(npc)]
				and row.button_pressed == (npc.id == "silverstella"), "card follows resident " + npc.name)
	square.scroll.scroll_vertical = 0
	check(square.selected_id == "silverstella" and archer.button_pressed and not portraits[7].is_processing(),
		"scrolling restores selection and stops hidden portrait animation")
	var search := popup.find_child("NameSearch", true, false) as LineEdit
	# "스텔" can also match the whole party of a generated 스텔라 or 에스텔.
	search.text = "버스텔"
	search.text_changed.emit(search.text)
	await process_frame
	var visible_rows: Array = local.get_children().filter(func(b): return b.is_visible_in_tree())
	check(visible_rows[0].get_meta("npc_id") == "silverstella" and square.matches.all(func(n): return "버스텔" in n.name),
		"partial Korean name search")
	var grade := square.rank_filter as OptionButton
	var style := square.style_filter as OptionButton
	var weapon := square.role_filter as OptionButton
	check(style.text == "전투 성향" and weapon.text == "선호하는 무기", "combat profile filters")
	style.select(game.CombatStyle.STYLES.keys().find("ranged") + 1)
	style.item_selected.emit(style.selected)
	grade.select(game.AdventurerRoster.RANKS.find("D") + 1)
	grade.item_selected.emit(grade.selected)
	weapon.select(game.CombatStyle.WEAPONS.keys().find("bow") + 1)
	weapon.item_selected.emit(weapon.selected)
	check(square.selected_id == "silverstella" and square.matches.all(
		func(n): return n.adventurerRank == "D" and n.combatStyle == "ranged" and n.preferredWeapon == "bow" and "버스텔" in n.name),
		"grade, style, preferred weapon and name filters combine")
	search.text = "실버스텔라"
	search.text_changed.emit(search.text)
	grade.select(1)
	grade.item_selected.emit(grade.selected)
	check(square.active_portraits.is_empty() and not details.visible and square.count.text == "0명", "no stale details on filter mismatch")
	grade.select(0)
	search.text = ""
	weapon.select(game.CombatStyle.WEAPONS.keys().find("sword_shield") + 1)
	weapon.item_selected.emit(weapon.selected)
	check(square.matches.is_empty(), "ranged and sword/shield do not overlap")
	style.select(game.CombatStyle.STYLES.keys().find("melee") + 1)
	style.item_selected.emit(style.selected)
	check(square.selected_id == "luke" and square.matches == square.residents.filter(
		func(n): return n.preferredWeapon == "sword_shield"), "shield preference excludes solo swords and dual wielding")
	style.select(style.item_count - 1)
	weapon.select(weapon.item_count - 1)
	search.text_changed.emit(search.text)
	check(square.matches.size() == 4 and square.matches.all(func(n): return not n.equipment.has("left"))
		and square.style_value.text == "미정" and square.pref_value.text == "미정", "unassigned fixed residents")
	check(square.gear_icons.values().all(func(icon): return icon.get_meta("item") == "" and icon.text == "-")
		and square.face.appearance.weapon.is_empty(), "reused gear slots and portrait clear on an unarmed resident")
	var reset := popup.find_child("ResetFilters", true, false) as Button
	reset.pressed.emit()
	check(style.selected == 0 and weapon.selected == 0 and square.matches == square.residents, "reset clears both preferences")
	search.text = "디오렌"
	search.text_changed.emit(search.text)
	await process_frame
	check(not local.get_children().any(func(b): return b.is_visible_in_tree()) and not details.visible
		and popup.find_children("*", "Label", true, false).any(func(l): return l.is_visible_in_tree() and "없습니다" in l.text),
		"local search cannot reveal a remote resident or stale details")
	search.text = ""
	search.text_changed.emit(search.text)
	await process_frame
	search.grab_focus()
	await process_frame
	for c in [KEY_E, KEY_L, KEY_L, KEY_I, KEY_A, KEY_N]:
		var input := InputEventKey.new()
		input.physical_keycode = c
		input.keycode = c
		input.unicode = c + 32
		input.pressed = true
		root.push_input(input, true)
		input.pressed = false
		root.push_input(input, true)
		await process_frame
	check(adventure._top_modal() == popup and search.text == "ellian", "typing a shortcut letter in search keeps the square open")
	visible_rows = local.get_children().filter(func(b): return b.is_visible_in_tree())
	check(not visible_rows.is_empty() and visible_rows[0].get_meta("npc_id") == "ellian" and visible_rows[0].button_pressed
		and details.visible, "local English search selects Ellian after an empty result")
	var resident: Dictionary = game.player.randomNpcs.filter(func(n): return n.city == game.player.city).back()
	search.text = resident.english.to_upper()
	search.text_changed.emit(search.text)
	await process_frame
	visible_rows = local.get_children().filter(func(b): return b.is_visible_in_tree())
	check(not visible_rows.is_empty() and visible_rows[0].get_meta("npc_id") == resident.id and visible_rows[0].button_pressed
		and details.find_children("*", "Label", true, false).any(func(l): return l.text == resident.name),
		"exact English search promotes a local generated adventurer")
	reset.pressed.emit()
	await process_frame
	await process_frame
	check(search.text.is_empty() and grade.selected == 0 and weapon.selected == 0 and square.matches == square.residents
		and square.selected_id == "luke" and square.scroll.get_v_scroll_bar().visible, "reset restores all residents in order with scrolling")
	check(local.get_children() == cards and cards.map(func(row): return row.get_node("Portrait")) == portraits,
		"same eight card and portrait nodes after scrolling and filtering")
	check(details.get_children() == detail_nodes and square.gear_icons.left.get_meta("item") == "footman_sword"
		and square.gear_names.right.text == game.data.items.buckler.name, "same detail nodes with refreshed gear")


func test_square_parties(popup: PopupPanel, square: Control) -> void:
	var filter: OptionButton = square.party_filter
	var cards: Array = square.roster.get_children()
	for mode in [1, 3, 2]:
		filter.select(mode)
		filter.item_selected.emit(mode)
		await process_frame
		var expected := {1:37, 2:20, 3:7}
		check(square.matches.size() == expected[mode], "capital affiliation filter %d" % mode)
		if mode == 1:
			check(square.matches.all(func(n): return not square.party_index.has(n.id)) and not square.party_button.visible,
				"solo filter excludes fixed parties")
		if mode == 3:
			check(square.matches.all(func(n): return square.party_index[n.id][0].id == n.id), "only party leaders")
			check(square.party_role.text == "파티장" and square.invite_button.disabled, "leader cannot be invited away")
	square.scroll.scroll_vertical = 99999
	await process_frame
	var offset: int = square.scroll.scroll_vertical
	var row := cards[(square.matches.size() - 1) % 8] as Button
	row.pressed.emit()
	var id: String = square.selected_id
	var party: Array = square.party_index[id]
	var title: String = party[0].name + " 파티"
	check(offset > 0 and square.party_button.text == title and row.get_node("PartyRole").text == square.party_role.text,
		"recycled card and details show the same party")
	check(square.invite_button.disabled and "파티" in square.invite_button.tooltip_text, "explain the invitation restriction")
	square.party_button.pressed.emit()
	await process_frame
	var info: PopupPanel = adventure._top_modal()
	check(info != popup and info.get_meta("section") == "npc_party", "party opens over the square")
	var labels := info.find_children("*", "Label", true, false).map(func(l): return l.text)
	check(labels.has(title) and labels.has("파티장") and labels.has("파티원")
		and party.all(func(n): return labels.has(n.name)), "party popup shows every member and role")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	adventure._input(escape)
	await process_frame
	await process_frame
	check(adventure._top_modal() == popup and square.selected_id == id and square.scroll.scroll_vertical == offset
		and filter.selected == 2, "closing member list preserves plaza context")
	square.search.text = title
	square.search.text_changed.emit(title)
	await process_frame
	check(square.matches.size() == party.size() and square.matches.all(func(n): return n in party), "search for the whole party")
	square._reset_filters()
	await process_frame
	check(filter.selected == 0 and square.matches == square.residents and square.roster.get_children() == cards
		and square.party_role.text == "단독 활동" and not square.party_button.visible, "reset clears party details and keeps cards")


func check_local_portraits(roster: Control, city_id: int) -> void:
	var npcs: Array = game.data.npcs
	if city_id == 1:
		check(npcs.size() == 13 and npcs[0].name == "루크" and npcs[-1].name == "렌우드", "unique NPC sheet range")
		check(npcs[3].equipment.right == "arrow" and not game.weapon_sprites.has("jade_staff"), "ammunition retained and jade art isolated")
	var weapons := ["footman_sword", "voulge", "poleaxe", "hunting_bow", "silver_decorated_staff", "spetum", "jade_staff", "kriegsmesser"]
	var armor := ["Gambeson", "ChainMail", "ChainMail", "HunterGambeson", "BlueMageTunic", "HunterGambeson", "BlueMageTunic", "ChainMail"]
	for i in npcs.size():
		var npc: Dictionary = npcs[i]
		if int(npc.city) != city_id:
			continue
		var found := roster.get_children().filter(func(row): return row.get_meta("npc_id") == npc.id)
		check(found.size() == 1, "fixed resident visible " + npc.name)
		var preview = found.front().get_node("Portrait")
		var look: Dictionary = preview.appearance
		var prefix := "f1" if i in [3, 4, 6, 9, 11] else "m1"
		var layers: Array = adventure.AdventurerPreview._body_layers(look, 1)
		check(layers.has("Characters/head/" + prefix) and layers.has("Characters/hair/black/" + prefix)
			and look.helmet.is_empty(), "NPC head and hair " + npc.name)
		check(layers.all(func(path): return game.texture("resource/Sprites/" + path + ".png") != null), "NPC layers " + npc.name)
		for slot: String in npc.equipment:
			check(slot in game.data.items[npc.equipment[slot]].slots, "NPC equipment slot " + npc.name)
		if i < weapons.size():
			check(npc.equipment.left == weapons[i] and look.armor == armor[i] and npc.hideHelmet
				and npc.equipment.has_all(["head", "hands", "feet"]), "NPC sheet loadout " + npc.name)
			check(game.texture("resource/Sprites/" + look.weapon.path + ".png") != null, "NPC equipped art " + npc.name)
		else:
			check(npc.equipment.is_empty() and look.armor == "Shirt" and look.weapon.is_empty(), "unarmed " + npc.name)
		check(preview.offhand_weapon == (game.weapon_sprites.buckler if i == 0 else {}), "NPC secondary weapon " + npc.name)


func test_monster_data() -> void:
	var death: Dictionary = game.data.monsters.death_knight
	check(death.level == 283 and death.grade == "B" and death.bossAppearance and death.raidBoss
		and not death.tameable and death.max == 3320 and death.traitBonus.hp == 3000, "death knight raid profile")
	check(game.monster_drop_rows.DeathKnight.is_empty() and not game.data.drops.has("death_knight"),
		"empty death knight drop cell stays empty with equipped items enabled")
	var queen: Dictionary = game.data.monsters.queen_spider
	check(queen.traitBonus.hp == 700 and queen.max == 1040 and game.kill_xp("queen_spider") == 6554, "queen HP and XP")
	var leader: Dictionary = game.data.monsters.bandit_leader
	check(leader.traitBonus.hp == 80 and leader.max == 224 and game.kill_xp("bandit_leader") == 1886, "bandit leader HP and XP")
	check(game.kill_xp("gray_wolf") == 2344, "red wolf XP follows its maximum HP")
	check(queen.bossAppearance and queen.sheetOrder == 19, "queen ends first 20 monster records")
	for monster: Dictionary in game.data.monsters.values():
		if monster.get("sheetOrder", 999) > queen.sheetOrder and monster.monsterCode != "DeathKnight":
			continue
		var bonus: Dictionary = monster.traitBonus
		var stats: Dictionary = monster.attributes
		check(monster.max == stats.vit * 4 + bonus.hp, "sheet HP " + monster.monsterCode)
		check(monster.damage == floori(stats.str / 4.0) + bonus.attack, "sheet attack " + monster.monsterCode)
		check(monster.defense == bonus.defense and monster.magicDefense == bonus.magicDefense, "sheet defenses " + monster.monsterCode)
	var packaged: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/monster_resistances.json"))
	for monster: Dictionary in game.data.monsters.values():
		var code: String = game.MONSTER_CODES.get(monster.monsterCode, monster.monsterCode)
		check(packaged.has(code) and monster.magicResistance == packaged.get(code), "sheet resistance coverage " + code)
	var csv := "전기,몬스터 코드,화염,일반,얼음,특징\n-5,SlimeKing,20%,1,2.5,\"first\nsecond\"\n3,RedWolf,4,5,6,\n0,WhiteMane,7,0,0,\n8,CursedGolem,0,0,0,\n1,Unknown,2,3,4,"
	var sheet: Node = adventure.sheet
	sheet._monster_completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), csv.to_utf8_buffer())
	check(game.data.monsters.slime_king.magicResistance == {"normal": 1.0, "fire": 20.0, "ice": 2.5, "electric": -5.0}, "match resistance headers and signed percentages by code")
	check(game.data.monsters.gray_wolf.magicResistance.ice == 6 and game.data.monsters.redmane_boar.magicResistance.fire == 7 and game.data.monsters.corrupted_golem.magicResistance.electric == 8, "legacy monster code aliases")
	check(game.data.monsters.slime.magicResistance == packaged.Slime and not game.data.monsters.has("Unknown"), "partial sheet preserves other monsters")
	game.sync_monster_resistances(sheet._parse_monsters("몬스터 코드,일반,화염,얼음,전기\nSlimeKing,0,invalid,,").resistances)
	check(game.data.monsters.slime_king.magicResistance == {"normal": 0.0, "fire": 20.0, "ice": 2.5, "electric": -5.0}, "zero is valid, missing or invalid cells keep prior values")
	check(sheet._parse_monsters("몬스터 코드,화염\nSlime,9").is_empty(), "incomplete headers ignored")
	game.sync_monster_resistances(packaged)


func test_starting_slots(buttons: Array) -> void:
	var saved: Dictionary = game.player
	var logs: Array = game.log_entries.duplicate()
	var modes := buttons.filter(func(b): return b.text in ["일반", "철인", "지옥"])
	check(modes.size() == 3 and modes[0].button_pressed and modes[2].disabled, "default normal difficulty and unavailable hell")
	await click_window(modes[1].get_global_rect().get_center())
	check(modes[1].button_pressed and not modes[0].button_pressed and adventure.identity.difficulty == game.IRONMAN, "exclusive ironman selection")
	game.start(adventure.identity, 1)
	var first_world: Array = game.player.randomNpcs.duplicate(true)
	game.start(adventure.identity, 1)
	check(game.player.randomNpcs != first_world, "another new game rolls new NPCs for the same player")
	check(game.save_slot(2) == OK and game.load_slot(2) and game.player.difficulty == game.IRONMAN, "ironman saved")
	var residents: Array = game.player.randomNpcs.duplicate(true)
	game.player.erase("npcParties")
	check(game.save_slot(2) == OK and game.load_slot(2) and game.player.randomNpcs == residents, "add parties to a 500-person save without rerolling residents")
	test_npc_parties()
	var parties: Array = game.player.npcParties.duplicate(true)
	check(game.load_slot(2) and game.player.npcParties == parties, "repeatable party migration before resaving")
	game.player.erase("difficulty")
	game.player.erase("randomNpcs")
	game.player.erase("npcCompanions")
	game.player.erase("npcPetsAssigned")
	game.player.erase("npcParties")
	check(game.save_slot(2) == OK and game.load_slot(2) and game.player.difficulty == game.IRONMAN, "legacy save retains bag loss")
	var migrated: Array = game.player.randomNpcs.duplicate(true)
	check(migrated.size() == 500 and game.load_slot(2) and game.player.randomNpcs == migrated, "old slot always gets the same NPCs before resaving")
	await click_window(modes[0].get_global_rect().get_center())
	var ids := ["TrainingSword", "HandAxe", "WoodenClub", "ShortSpear", "TrainingStaff", "Shortbow"]
	var slots := buttons.filter(func(b: Button): return str(b.name) in ids)
	check(slots.size() == 6 and slots[0].button_pressed, "six starter slots, sword selected")
	var preview: Control = adventure.screen.find_children("*", "Control", true, false).filter(func(c): return c.get_script() == adventure.AdventurerPreview)[0]
	for index in ids.size():
		var id: String = ids[index]
		var button: Button = slots[index]
		check(str(button.name) == id and button.size == Vector2(70, 70), "square starter slot " + id)
		if index > 0:
			check(button.global_position.x == slots[0].global_position.x and button.global_position.y > slots[index - 1].get_global_rect().end.y, "vertical weapon list")
		await click_window(button.get_global_rect().get_center())
		check(button.button_pressed and slots.filter(func(b): return b.button_pressed).size() == 1, "exclusive highlight " + id)
		check(preview.appearance.weapon == adventure.sheet.weapons[id] and preview.appearance.armor == "Shirt", "preview outfit " + id)
		var projected: Dictionary = game.creator_stats(adventure.identity.attributes, adventure.identity.weapon)
		game.start(adventure.identity, 1)
		check(projected == game.stats(), "creator and new adventurer use the same stats " + id)
		check(game.item_at_slot("body").type == "shirt" and game.item_at_slot("left").type == game.weapon_types[id], "starting loadout " + id)
		check(game.player.potionSlots.is_empty(), "empty consumable keys for " + id)
		check(game.arrow_count() == (200 if id == "Shortbow" else 0), "starter ammo " + id)
		var staff_start := id == "TrainingStaff"
		check(game.quantity("health") == (2 if staff_start else 4) and game.quantity("magic") == (5 if staff_start else 0), "starter potions " + id)
		if staff_start:
			check(is_equal_approx(game.carried_weight_kg(), 2.8), "staff, shirt and seven potions")
		if id == "Shortbow":
			check(is_equal_approx(game.carried_weight_kg(), 21.9), "bow, 200 equipped arrows, shirt and potions")
		var learned := ["magic_arrow"] if staff_start else []
		var quick := [null, null, null, null, null, null, null, null, null, null]
		if staff_start:
			quick[0] = "skill:magic_arrow"
			var mana_stack: Array = game.player.items.filter(func(item): return item.type == "magic")
			check(mana_stack.size() == 1 and mana_stack[0].quantity == 5, "one starting mana stack")
			game.player.mp = 0
			check(game.use_item(mana_stack[0]) and game.player.mp == 20, "starting mana potion restores 20 MP")
			check(is_equal_approx(game.carried_weight_kg(), 2.6), "drinking removes one potion weight")
			check(game.consume_type("magic") and game.consume_type("magic"), "leave two potions like older saves")
		check(game.player.activeSkills == learned and game.player.activeProgress.keys() == learned and game.player.quickSlots == quick, "initial skills " + id)
		check(game.save_slot(2) == OK and game.load_slot(2) and game.player.difficulty == game.NORMAL and game.player.activeSkills == learned and game.player.quickSlots == quick, "reload preserves starter balance " + id)
		check(game.quantity("magic") == (2 if staff_start else 0), "loading never grants extra potions " + id)
		if staff_start:
			var iron_identity: Dictionary = adventure.identity.duplicate(true)
			iron_identity.difficulty = game.IRONMAN
			game.start(iron_identity, 1)
			check(game.quantity("magic") == 5 and game.player.potionSlots.is_empty(), "ironman staff starts with five unbound mana potions")
	check(adventure._starting_weapon("Claymore").label == "훈련용 검", "legacy preset weapon fallback")
	var create: Button = buttons.filter(func(b): return b.text == "캐릭터 생성")[0]
	var name_input: LineEdit = adventure.screen.find_children("*", "LineEdit", true, false)[0]
	name_input.text = "세린"
	name_input.text_changed.emit(name_input.text)
	check(create.disabled, "a name alone cannot start a journey")
	adventure.show_world()
	check(adventure.path == "creator", "direct transition also requires all ten points")
	var increase: Button = buttons.filter(func(b): return b.accessibility_name == "체력 증가")[0]
	for i in 10:
		increase.pressed.emit()
	create.pressed.emit()
	var back: Button = adventure.screen.find_children("*", "Button", true, false).filter(func(b): return b.text == "이전으로 돌아가기")[0]
	back.pressed.emit()
	await process_frame
	check(adventure.screen.find_child("Shortbow", true, false).button_pressed and adventure.identity.armor == "Shirt", "returning from city selection preserves outfit")
	check(adventure.identity.name == "세린" and adventure._remaining_points() == 0, "returning preserves name and allocation")
	var decrease: Button = adventure.screen.find_children("*", "Button", true, false).filter(func(b): return b.accessibility_name == "체력 감소")[0]
	for i in 10:
		decrease.pressed.emit()
	game.player = saved
	game.log_entries.assign(logs)


func test_personal_notices() -> void:
	var saved: Dictionary = game.player.duplicate(true)
	var notices: Dictionary = adventure.personal_notices
	check(notices.size() == 3 and not notices.has("inventory"), "inventory has no notice icon")
	for badge: TextureRect in notices.values():
		check(not badge.visible and badge.mouse_filter == Control.MOUSE_FILTER_IGNORE, "no unread starter gear or input interception")
		check(badge.texture.resource_path.ends_with("/place_notice.png"), "shared notice artwork")
		check(badge.size == Vector2(18, 18), "personal notice keeps native size")
		var button := badge.get_parent() as Button
		check(badge.position.x >= 0 and badge.get_rect().end.x <= button.size.x, "notice fits " + button.text)
	game.gain_experience(game.level_cost() - 1)
	check(not notices.character.visible, "world growth notice hidden one XP short")
	game.gain_experience(1)
	check(notices.character.visible and not notices.journal.visible, "growth notice is independent")
	check(game.add_item("health") and game.add_item("sword"), "receive stacked and new items")
	check(not game.has_personal_notice("inventory"), "pickups never flag inventory")
	var guild := root.get_node("Guild")
	guild.on_kill("slime")
	game.mark_unread("companions")
	for section: String in ["character", "journal", "companions"]:
		check(notices[section].visible, "active notice " + section)
	adventure._service_popup("inventory")
	check(adventure.personal_popup.get_meta("section") == "inventory" and notices.journal.visible, "inventory opens without affecting other notices")
	adventure._service_popup("journal")
	guild.on_kill("slime")
	check(not notices.journal.visible, "a repeat kill does not unlock a second entry")
	adventure._service_popup("companions")
	check(not notices.companions.visible, "companion list acknowledged")
	adventure._service_popup("character")
	check(notices.character.visible and game.advance_attribute("vit") and not notices.character.visible, "growth notice reflects available experience")
	check(game.level() == 2 and game.level_cost() == 1090, "one earned point advances a new hero to level two")
	adventure.personal_popup.hide()
	await process_frame
	await process_frame
	game.gain_experience(game.level_cost() - 1)
	adventure._enter_field(game.data.regions[0])
	adventure.field.set_process(false)
	await process_frame
	var badge: TextureRect = notices.character
	var character: TextureButton = adventure.field.shortcuts.buttons.character
	check(badge.get_parent() == character and character.get_global_rect().encloses(badge.get_global_rect()), "field growth notice fits character button")
	check(not badge.visible and badge.mouse_filter == Control.MOUSE_FILTER_IGNORE, "field growth notice hidden one XP short")
	game.gain_experience(1)
	check(badge.visible, "field growth notice appears at exact cost")
	await click_window(badge.get_global_rect().get_center())
	check(adventure._top_modal() != null and badge.visible, "notice click opens character without clearing level eligibility")
	check(game.advance_attribute("vit") and not badge.visible, "field growth notice clears after spending XP during pause")
	adventure.personal_popup.hide()
	await process_frame
	game.gain_experience(game.level_cost() * 3)
	check(game.advance_attribute("vit") and badge.visible, "enough XP for another level retains field notice")
	adventure.show_city()
	check(notices.character.visible, "returning to the map preserves level eligibility")
	adventure._enter_field(game.data.regions[0])
	check(notices.character.visible, "entering exploration with enough XP shows the notice")
	game.player = saved
	adventure.show_city()
	check(not notices.character.visible, "return to map below threshold removes the notice")
	await process_frame
	await process_frame


func test_outfit_preview() -> void:
	var saved: Dictionary = game.player.duplicate(true)
	var sheet: Node = adventure.sheet
	sheet._apply_weapons(sheet._packaged_weapons)
	sheet.updated.emit()
	var actions: Array = adventure.screen.find_children("*", "Button", true, false)
	var edit: Button = actions.filter(func(b): return b.text == "외형 편집")[0]
	var test: Button = actions.filter(func(b): return b.text == "테스트")[0]
	check(edit.get_parent() == test.get_parent() and edit.get_index() == test.get_index() + 1, "outfit button beside test")
	edit.pressed.emit()
	await process_frame
	await process_frame
	var popup: PopupPanel = adventure._top_modal()
	check(popup.size == adventure.FIXED_POPUP_SIZES.outfit and popup.has_meta("scrim"), "fixed outfit popup with dim")
	var preview: Control = popup.find_children("*", "Control", true, false).filter(func(c): return c.get_script() == adventure.AdventurerPreview)[0]
	var buttons := popup.find_children("*", "Button", true, false)
	var armor: Button = buttons.filter(func(b): return b.tooltip_text == "복장 다음")[0]
	var weapon: Button = buttons.filter(func(b): return b.tooltip_text == "무기1 다음")[0]
	check(preview.appearance.armor == "Shirt" and preview.appearance.weapon.label == "훈련용 검", "preview begins with worn gear")
	check(preview.appearance.gender == 1 and preview.appearance.hair == 10, "outfit preview keeps female style ten")
	armor.pressed.emit()
	for i in 3:
		weapon.pressed.emit()
	await process_frame
	await process_frame
	check(preview.appearance.armor == "PeasantTunic" and preview.appearance.weapon == sheet.weapons.FootmanSword, "can preview nonstarter combinations")
	var shield: Button = buttons.filter(func(b): return b.tooltip_text == "무기2 다음")[0]
	for id in ["RoundShield", "Buckler", "KiteShield", "HeaterShield"]:
		shield.pressed.emit()
		await process_frame
		check(preview.offhand_weapon == sheet.weapons[id] and preview.appearance.weapon == sheet.weapons.FootmanSword, "offhand preview " + id)
	for id in ["BanditCurvedSword", "Broadsword", "LangesMesser", "Falchion"]:
		weapon.pressed.emit()
		await process_frame
		check(not shield.disabled and preview.appearance.weapon == sheet.weapons[id], "one-handed outfit with shield " + id)
	weapon.pressed.emit()
	await process_frame
	check(shield.disabled and preview.appearance.weapon.equip_type > 0, "two-handed preview blocks shields")
	check(game.player == saved, "preview changes do not mutate inventory, stats or appearance")
	await click_window(Vector2(24, 150))
	check(not adventure._top_modal() and game.player == saved, "close discards preview")
	sheet.read_table("ID\t이름\nTrainingSword\t훈련용 검")


func test_creator_layout(buttons: Array) -> void:
	var save: Button = buttons.filter(func(b): return b.text == "저장")[0]
	var create: Button = buttons.filter(func(b): return b.text == "캐릭터 생성")[0]
	var layout := save.get_parent().get_parent() as VBoxContainer
	var body := layout.get_child(1) as HBoxContainer
	var profile := body.get_child(0) as PanelContainer
	var detail := body.get_child(1) as HBoxContainer
	check(layout.get_global_rect().get_center().distance_to(adventure.get_viewport_rect().get_center()) <= 1, "creator is centered")
	check(profile.size == Vector2(352, 498), "original profile dimensions")
	check(detail.get_children().map(func(panel): return panel.size.x) == [184.0, 262.0, 246.0], "individual creator panel widths")
	check(detail.get_child_count() == 3, "three side-by-side panels")
	for panel: Control in detail.get_children():
		check(panel.global_position.y == profile.global_position.y and panel.size.y == profile.size.y, "panels align with frame")
	var presets := save.get_parent() as HBoxContainer
	check(presets.get_global_rect().end.y < profile.global_position.y and create.global_position.y > profile.get_global_rect().end.y, "preset and create actions surround portrait")
	for button: Button in presets.get_children():
		var expected := Vector2(65, 47) if button == save else Vector2(46, 47)
		check(button.size == expected and button.get_theme_font_size("font_size") == 26, "larger preset controls")
	var selectors := buttons.filter(func(b): return b.tooltip_text.ends_with(" 다음"))
	check(selectors.size() == 4, "only four appearance selectors")
	for i in selectors.size():
		var arrow := selectors[i] as Button
		var row := arrow.get_parent()
		var interval: float = arrow.position.x - row.get_child(0).get_rect().end.x
		check(interval == 80, "compact appearance spacing: " + arrow.tooltip_text)
		check(detail.get_child(0).is_ancestor_of(arrow), "selector in correct panel")
		var label := row.get_child(1) as Label
		var font := label.get_theme_font("font")
		check(font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x <= label.size.x, "selector text fits")
	var titles := ["피부", "눈", "머리", "머리 색상"]
	var keys := ["skin", "eye", "hair", "color"]
	var last_ids := [7, 8, 0, 9]
	var last_numbers := ["7", "8", "11", "10"] # Ten hairstyles followed by no hair.
	for i in titles.size():
		var next := selectors[i] as Button
		var row := next.get_parent()
		var number := row.get_child(1) as Label
		var heading := row.get_parent().get_child(0).get_child(0) as Label
		check(heading.text == titles[i] and heading.get_theme_font_size("font_size") == 23, "appearance subtitle " + titles[i])
		var arrow := row.get_child(0) as Button
		var midpoint := (arrow.get_global_rect().get_center().x + number.get_global_rect().get_center().x) / 2
		check(absf(heading.get_global_rect().get_center().x - midpoint) <= 0.5 and heading.get_global_rect().end.y < number.global_position.y, "subtitle above midpoint of arrow and value")
		var original: int = adventure.identity[keys[i]]
		check(number.text == "1", "default appearance starts at one")
		row.get_child(0).pressed.emit()
		check(number.text == last_numbers[i] and adventure.identity[keys[i]] == last_ids[i], "wrap to last " + titles[i])
		next.pressed.emit()
		check(number.text == "1" and adventure.identity[keys[i]] == original, "restore first " + titles[i])


func test_hair_saves() -> void:
	var original: Dictionary = game.player
	var logs: Array = game.log_entries.duplicate()
	var path: String = game.save_path
	game.save_path = path + ".hair"
	game.player = original.duplicate(true)
	var colors: Array = adventure.AdventurerPreview.COLORS
	for color in colors.size():
		game.player.appearance.color = color
		check(game.save_slot(1) == OK, "save journey with " + colors[color])
		game.player.appearance.color = -1
		game.player.appearance.hair = 0
		check(game.load_slot(1) and game.player.appearance.color == color and game.player.appearance.hair == 10,
			"restore female style ten with " + colors[color])
	for invalid in [-1, colors.size(), "bad"]:
		game.player.appearance.color = invalid
		check(game.save_slot(1) != OK and game.slot_info(1).player.appearance.color == colors.size() - 1, "reject invalid hair color before overwriting a good journey")
	clear_test_saves()
	game.save_path = path
	game.player = original
	game.log_entries.assign(logs)


func test_carry_capacity() -> void:
	var saved: Dictionary = game.player.duplicate(true)
	game.player.attributes.str = 5
	var weight: float = game.carried_weight_kg()
	check(game.stats().capacityKg == 100.0, "starting STR includes the base allowance")
	game.player.experience = game.level_cost()
	check(game.advance_attribute("str") and game.stats().capacityKg == 101.0, "each STR point adds one kilogram")
	game.player.attributes.str = 20
	check(game.stats().capacityKg == 115.0 and game.carried_weight_kg() == weight, "STR changes capacity only")
	var ring := {"type":"copper_ring", "options":[{"id":"str", "value":3}]}
	game.player.items.append(ring)
	check(game.stats().capacityKg == 115.0, "bagged strength bonus is inactive")
	ring.slot = "ring1"
	check(game.stats().capacityKg == 118.0, "equipped strength raises capacity")
	game.player.items = [ring, {"type":"arrow", "quantity":1178, "x":0, "y":0}]
	game.player.gold = 5000
	check(game.weight_capacity("arrow") == 1 and game.weight_capacity("health") == 0, "one tenth remains")
	check(not game.buy("merchant", "health") and game.player.gold == 5000, "failed purchase costs nothing")
	check(game.add_item("arrow") and game.carried_weight_kg() == 118.0 and not game.add_item("arrow"), "exact limit allowed, next unit rejected")
	check(game.unequip(ring) and game.stats().capacityKg == 115.0 and not game.add_item("arrow"), "strength loss preserves inventory and stops new pickups")
	check(game.quantity("arrow") == 1179 and game.discard(game.player.items[1], true) and game.add_item("arrow"), "discard to regain capacity")
	game.player.attributes.str = 5
	game.player.items = [{"type":"arrow", "quantity":998, "x":0, "y":0}]
	check(game.add_item("magic") and game.assign_consumable("F2", "magic"), "capacity filled with assigned potion")
	check(game.craft_item("sword", {"magic":1}) == game.WEIGHT_LIMIT_MESSAGE, "craft overweight after material consumption")
	check(game.quantity("magic") == 1 and game.player.potionSlots.get("F2") == "magic", "failed craft restores materials and shortcut")
	check(game.craft_item("health", {"magic":1}) == "" and game.carried_weight_kg() == 100.0, "craft can reuse material weight")
	game.player = saved


func test_inventory_hover() -> void:
	adventure._service_popup("inventory")
	await process_frame
	var popup: PopupPanel = adventure.personal_popup
	var initial := popup.size
	check(initial == Vector2i(1227, 834), "inventory uses native 1.5x dimensions")
	var grids := popup.find_children("*", "Control", true, false).filter(func(c): return c.has_signal("item_selected"))
	for grid in grids:
		var edge := 231 if grid.layout == 1 else 621
		check(grid.size == Vector2(edge, edge), "inventory grid has only internal three-pixel gaps")
		check(grid._cell_at(Vector2(74, 74)) == Vector2i.ZERO and grid._cell_at(Vector2(78, 78)) == Vector2i(1, 1), "75 pixel slots start at top left")
		check(grid._cell_at(Vector2(77, 10)).x < 0 and grid._cell_at(Vector2(10, 75)).x < 0, "horizontal and vertical gaps exclude items")
	var bag: Control = grids.filter(func(g): return g.layout == 0)[0]
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(25, 25)
	bag._gui_input(motion)
	check(bag.card.visible and bag.card.rows == [["HP 회복", "20"]] and bag.card.size == Vector2(380, 288), "hover shows actual potion effects")
	motion.position = Vector2(75, 25)
	bag._gui_input(motion)
	check(not bag.card.visible, "leaving a slot into the gap hides the tooltip")
	var gear: Control = grids.filter(func(g): return g.layout == 1)[0]
	for cell in [Vector2i.ZERO, Vector2i(1, 1)]:
		var item: Dictionary = gear._item_at(cell)
		gear.card.describe(item, "", false)
		check(gear.card.title == game.data.items[item.type].name and gear.card.grade == game.data.items[item.type].grade, "equipped item header")
		check(gear.card.durability == item.durability, "equipped item uses its own durability")
	var card = gear.card
	for type: String in game.data.items:
		var info: Dictionary = game.data.items[type]
		var kind: String = info.get("weaponClass", info.get("equipmentClass", info.get("itemClass", "")))
		card.describe({"type":type}, "", false)
		check(info.get("weight", 0.0) > 0 and card.unit_weight == "%.1fkg" % float(info.weight), "unit weight on tooltip " + type)
		check(card.kind == kind and not kind.is_empty() and card.grade == info.get("grade", "G"), "item classification " + type)
		check(card.size.x == 380 and card.size.y <= popup.size.y - 16, "tooltip fits inventory " + type)
		check((card.maximum > 0) == (info.category == "equipment" and info.get("maxDurability", 0) > 0), "equipment-only durability " + type)
		for row in card.rows:
			check(not row[1].begins_with("+") and row[0] != "없음", "plain stat values " + type)
		for line in card.description:
			check(card._width(line, 21) <= 326, "description fits " + type)
	card.describe({"type":"staff", "durability":48}, "", false)
	check(card.rows == [["공격력","1"], ["마법 공격력","7"], ["공격 간격","0.76초"], ["SP 소모","2"]], "staff shows all effects in one list")
	check(card.maximum == 60 and card.durability == 48 and card.price == "1,100", "staff gauge and shillings")
	card.place(Vector2(popup.size) - Vector2.ONE)
	check(Rect2(Vector2.ZERO, Vector2(popup.size)).encloses(card.get_global_rect()), "card flips inside bottom right edge")
	card.describe({"type":"footman_sword","options":[{"id":"movementSpeed","value":-2},{"id":"criticalChance","value":5}]}, "", false)
	check(["필요 근력","12"] in card.rows and ["이동속도","-2"] in card.rows and ["치명타 확률","5%"] in card.rows, "requirements and signed options")
	check(card._stat("마법 방어력 + 100") == ["마법 방어력", "100"] and card._stat("공격력-5") == ["공격력","-5"], "compact and spaced sheet stats")
	check(card._stat("SP 재생 8.8 SP/초") == ["SP 재생","8 SP/초"] and card._stat("공격력 -1.2") == ["공격력", "-2"], "floor signed tooltip stats and retain units")
	check(card._stat("MP 회복 2.9") == ["MP 회복","2"] and card._stat("HP 재생 3.5%") == ["HP 재생","3%"], "floor item recovery values")
	card.describe({"type":"book_dash"}, "", false)
	check(card.rows == [["질주 스킬 획득",""]], "text-only effect remains visible")
	card.describe({"type":"iron_ore"}, "", false)
	check(card.rows.is_empty() and card.maximum == 0 and card.size == Vector2(380,234), "resource omits effects and gauge")
	check(card.RULE_WIDTH >= 2 and grids.filter(func(g): return g.card.visible).size() == 1, "one card without gear comparison")
	gear._clear_hover()
	bag.item_selected.emit(game.bag_item_at(Vector2i.ZERO))
	await process_frame
	await process_frame
	check(popup.size == initial, "selecting a potion leaves inventory size unchanged")
	popup.hide()
	await process_frame
	await process_frame


func test_slot_actions_and_guild() -> void:
	var saved: Dictionary = game.player.duplicate(true)
	var logs: Array = game.log_entries.duplicate()
	var toast := root.get_node("Toast")
	var guild := root.get_node("Guild")
	adventure._service_popup("inventory")
	await process_frame
	var popup: PopupPanel = adventure.personal_popup
	var inventory_size := popup.size
	for entry: Array in [["health", ["사용하기", "퀵슬롯", "버리기", "그만두기"]], ["book_dash", ["사용하기", "버리기", "그만두기"]], ["sword", ["착용하기", "버리기", "그만두기"]], ["slime_gel", ["버리기", "그만두기"]]]:
		game.add_item(entry[0])
		var item: Dictionary = game.player.items.filter(func(i): return i.type == entry[0] and not i.has("slot"))[0]
		var grids := popup.find_children("*", "Control", true, false).filter(func(c): return c.has_signal("item_moved") and c.layout == 0)
		grids[0].item_selected.emit(item)
		await process_frame
		await process_frame
		var menu := popup.get_node("ItemActions")
		var buttons := menu.find_children("*", "Button", true, false)
		check(buttons.map(func(b): return b.text) == entry[1], "item actions for " + str(entry[0]))
		if entry[0] == "health":
			buttons[0].pressed.emit()
		elif entry[0] == "slime_gel":
			buttons[0].pressed.emit()
		else:
			buttons.back().pressed.emit()
		await process_frame
		await process_frame
		if entry[0] == "health":
			check(toast.visible and "가득" in toast.caption.text and toast.layer > 1024, "recovery failure uses global top-layer toast")
		if entry[0] == "slime_gel":
			var confirm := popup.find_children("*", "ConfirmationDialog", true, false)[0]
			check(game.quantity("slime_gel") == 1, "discard waits for confirmation")
			confirm.confirmed.emit()
			await process_frame
			await process_frame
			check(game.quantity("slime_gel") == 0, "confirmed discard removes the selected stack")
		check(popup.size == inventory_size, "inventory stays fixed after action")
	popup.hide()
	await process_frame
	await process_frame
	adventure._open_shop("smith")
	await process_frame
	popup = adventure.screen.find_children("*", "PopupPanel", true, false)[0]
	var shop_size := popup.size
	check_trade_layout(popup, "smith")
	check(adventure.screen.get_children().any(func(c): return c is ColorRect and c.color == Color(0,0,0,0.75)), "city trade dims the world by 75%")
	game.player.gold = 1000
	var start_gold := int(game.player.gold)
	var sword: Dictionary = game.data.items.sword
	var price := int(sword.price)
	for action in ["buy","sell","full"]:
		var buying: bool = action != "sell"
		var item := {"type":"sword"}
		var expected := price
		if not buying:
			item = game.player.items.filter(func(i): return i.type == "sword" and not i.has("slot"))[0]
			expected = game.sale_price("smith", item)
		if action == "full":
			while game.add_item("sword"):
				pass
		var grid := popup.find_children("*", "Control", true, false).filter(func(c): return c.has_signal("item_moved") and c.layout == (2 if buying else 0))[0] as Control
		grid.item_selected.emit(item)
		await process_frame
		await process_frame
		var buttons := popup.get_node("ItemActions").find_children("*", "Button", true, false)
		check(buttons[0].text == "%s %d" % ["구매" if buying else "판매",expected] and buttons[0].icon != null and buttons[1].text == "그만두기", "trade quote with silver coin")
		buttons[0].pressed.emit()
		await process_frame
		await process_frame
		if action == "full":
			check("빈 공간" in toast.caption.text, "full bag purchase gives specific failure")
		else:
			start_gold += -expected if buying else expected
		check(game.player.gold == start_gold and popup.size == shop_size, "exact trade amount and fixed shop geometry")
		check(adventure.world_gold.text == str(start_gold), "world balance refreshes after " + action)
	game.player = saved.duplicate(true)
	await test_market_popup()
	game.player = saved.duplicate(true)
	game.player.gold = 300
	for city_id in range(1, 15):
		game.player.city = city_id
		game.player.cityReputation[str(city_id)] = 0
		check("return_scroll" in game.stock("bookstore"), "bookstore sells return scroll in city " + str(city_id))
	check(game.stock("guild").is_empty() and not game.buy("guild", "return_scroll"), "guild shop removed")
	check(game.buy("bookstore", "return_scroll") and game.player.gold == 0, "return scroll costs 300 silver")
	var scroll: Dictionary = game.player.items.filter(func(i): return i.type == "return_scroll")[0]
	check(not game.sell("guild", scroll) and game.sale_price("bookstore", scroll) == 180 * scroll.quantity, "bookstore is the preferred buyer")
	game.player = saved.duplicate(true)
	for choice: String in ["아니오", "Esc", "예"]:
		adventure.show_city("guild")
		var windows: Array[Node] = adventure.screen.find_children("*", "PopupPanel", true, false)
		var registration := windows[0] as PopupPanel
		check(windows.size() == 1 and registration.get_meta("section") == "guild_registration", "nonmember sees only registration")
		var size_before := registration.size
		await process_frame
		check_fixed_popup(registration, Vector2i(630, 306), "길드 가입")
		var choices := registration.find_children("*", "Button", true, false)
		check(choices.map(func(b): return b.text) == ["X", "예", "아니오"], "registration choices")
		check(choices[1].size == choices[2].size, "equal registration choices")
		if choice == "Esc":
			var cancel := InputEventKey.new()
			cancel.keycode = KEY_ESCAPE
			cancel.pressed = true
			registration.window_input.emit(cancel)
		else:
			choices[1 if choice == "예" else 2].pressed.emit()
		await process_frame
		await process_frame
		if choice == "예":
			await process_frame
			check_fixed_popup(registration, Vector2i(630, 306), "길드 가입")
			choices = registration.find_children("*", "Button", true, false)
			check(game.player.adventurerRank == "G" and registration.size == size_before and choices.map(func(b): return b.text) == ["X", "확인"], "joining shows confirmation in the same registration window")
			choices[1].pressed.emit()
			await process_frame
			await process_frame
		else:
			check(guild.rank_index() < 0, "canceling registration leaves membership unchanged")
		check(adventure.screen.find_children("*", "PopupPanel", true, false).is_empty(), "registration closes to city")
	adventure.show_city("guild")
	popup = adventure.screen.find_children("*", "PopupPanel", true, false)[0]
	var guild_size := popup.size
	var board_size := Vector2i.ZERO
	var card_count: int = guild.board().size()
	check(popup.get_meta("section") == "guild", "member opens guild directly")
	await process_frame
	check_fixed_popup(popup, Vector2i(576, 642), "길드")
	var gauge := popup.find_children("*", "ProgressBar", true, false)[0] as ProgressBar
	check(gauge.size.y == 40 and gauge.max_value == 200, "guild contribution bar and next threshold")
	var quest_actions := popup.find_children("*", "Button", true, false).filter(func(b): return b.text.ends_with("퀘스트"))
	check(quest_actions.size() == 2 and quest_actions.all(func(b): return b.size == Vector2(534, 70)), "equal full-width guild actions")
	var guild_buttons := popup.find_children("*", "Button", true, false).map(func(b): return b.text)
	check(guild_buttons == ["X", "승급", "길드 퀘스트", "특수 퀘스트", "거래"], "guild services include raid equipment")
	check(popup.find_children("*", "Button", true, false).back().disabled, "guild trade disabled without listings")
	for caption in ["길드 퀘스트", "수락"]:
		var buttons := popup.find_children("*", "Button", true, false).filter(func(b): return b.text == caption)
		check(not buttons.is_empty(), "guild action available: " + caption)
		if not buttons.is_empty():
			buttons[0].pressed.emit()
		await process_frame
		await process_frame
		check(popup.size == guild_size, "guild size after " + caption)
		var board := popup.find_children("*", "PopupPanel", true, false)[0] as PopupPanel
		var grid := board.find_children("*", "GridContainer", true, false)[0] as GridContainer
		check_fixed_popup(board, Vector2i(1548, 864), "길드 퀘스트")
		check(grid.columns == 4 and grid.get_child_count() == card_count and grid.size.x == 1470 and grid.size.y <= 668, "ranked quests fit in four columns")
		for card: Control in grid.get_children():
			var action := card.find_children("*", "Button", true, false)[0] as Button
			check(card.size == Vector2(360, 216), "fixed quest card dimensions")
			check(action.position == Vector2(190, 158) and action.size == Vector2(155, 44), "quest action aligned at bottom right")
			for widget: Control in card.get_children():
				check(card.get_global_rect().encloses(widget.get_global_rect()), "all quest details fit the card")
			for label: Label in card.find_children("*", "Label", true, false):
				var font := label.get_theme_font("font")
				var size := label.get_theme_font_size("font_size")
				check(font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= label.size.x, "quest text fits: " + label.text)
		var letter_labels := grid.get_child(0).find_children("*", "Label", true, false).map(func(l): return l.text)
		var duration := int(guild.board()[0].duration)
		check(letter_labels.has(("기한 %d일" if caption == "길드 퀘스트" else "%d일 남음") % duration), "quest duration follows acceptance")
		check(letter_labels.has("편지 전달") and letter_labels.has("실링") and letter_labels.has("공헌도"), "letter category and reward columns")
		check(not letter_labels.any(func(t): return "경험치" in t or "미전달" in t), "letter card omits progress and zero XP")
		if caption == "길드 퀘스트":
			check(letter_labels.has("편도 %d일" % guild.letter_days(guild.board()[0])), "show travel time before accepting a letter")
			board_size = board.size
			for filter_name in ["처치", "전체"]:
				var filter_button := board.find_children("*", "Button", true, false).filter(func(b): return b.text == filter_name)
				check(filter_button.size() == 1, "board filter " + filter_name)
				if filter_button.size() == 1:
					filter_button[0].pressed.emit()
					await process_frame
					await process_frame
					var filtered := board.find_children("*", "GridContainer", true, false)[0] as GridContainer
					var expected: Array = guild.board().filter(func(q): return filter_name == "전체" or q.type == "hunt")
					check(filtered.get_child_count() == expected.size() and board.size == board_size, "filter in place " + filter_name)
		if caption == "수락":
			check(board.size == board_size, "board stays fixed after accepting")
			var pending := grid.get_child(0).find_children("*", "Button", true, false)[0] as Button
			check(pending.text == "진행 중" and pending.disabled, "unfinished quest cannot be reported")
	var letter: Dictionary = guild.active().values()[0]
	var origin := int(game.player.city)
	check(game.save_slot(3) == OK and game.load_slot(3), "save and load accepted guild contract")
	letter = guild.active()[letter.id]
	check(game.travel(letter.target) and guild.deliver_letters() == 1 and not guild.complete(letter), "letter delivered once at destination")
	check(game.travel(origin), "return to issuing guild")
	adventure.show_city("guild")
	await process_frame
	var owner := adventure._top_modal() as PopupPanel
	adventure._service_popup("guild_board", owner)
	await process_frame
	await process_frame
	var report_board := adventure._top_modal() as PopupPanel
	# The round trip can cross a month boundary and generate a different board.
	var before_report: int = guild.board().size()
	var reports := report_board.find_children("*", "Button", true, false).filter(func(b): return b.text == "완료 보고")
	check(reports.size() == 1 and not reports[0].disabled, "delivered letter ready to report")
	var prior_gold := int(game.player.gold)
	var prior_points := int(guild.ledger().contribution)
	if not reports.is_empty():
		reports[0].pressed.emit()
	await process_frame
	await process_frame
	check(game.player.gold == prior_gold + letter.gold and guild.ledger().contribution == prior_points + letter.points and not guild.complete(letter), "report once and receive silver and points")
	check(report_board.size == board_size and report_board.find_children("*", "GridContainer", true, false)[0].get_child_count() == before_report - 1, "report removes one card without resizing")
	game.player.quest = {"target":"slime", "city":origin, "kills":2}
	game.defeat("slime")
	var legacy: Dictionary = guild.active()["legacy"]
	check(guild.can_report(legacy) and guild.complete(legacy), "legacy three-kill contract keeps progress")
	guild.ledger().contribution = 200
	check(guild.promote() and game.player.adventurerRank == "F" and not guild.promote(), "rank promotion follows legacy thresholds")
	var camp: Dictionary = guild.board().filter(func(q): return q.type == "camp")[0]
	check(guild.accept(camp), "camp can be accepted")
	var region: Dictionary = guild.expeditions()[0]
	check(region.floors[0].monsters.size() == camp.count, "accepted camp opens its expedition")
	var spawn: Dictionary = region.floors[0].monsters[0]
	guild.on_kill(spawn.kind, region.mission, spawn.spawn)
	guild.on_kill(spawn.kind, region.mission, spawn.spawn)
	check(camp.progress == 1 and guild.expeditions()[0].floors[0].monsters.size() == camp.count - 1, "camp kills persist without double counting")
	game.player.elapsedDays = int(camp.deadline) + 1
	check(not guild.active().has(camp.id) and guild.expeditions().is_empty(), "expired contract closes the camp")
	game.player.city = 4
	check(not guild.board().any(func(q): return q.type == "camp"), "no Tiron camp at F")
	guild.ledger().contribution = 500
	check(guild.promote(), "Tiron camp unlocks at E")
	var red: Dictionary = guild.board().filter(func(q): return q.type == "camp")[0]
	check(guild.accept(red), "Tiron camp accepted")
	var red_region: Dictionary = guild.expeditions()[0]
	var roster: Array = red_region.floors[0].monsters
	check(red_region.monsters == [game.data.monsters.red_hood_bandit.name] and roster.size() == red.count
		and roster.all(func(e): return e.kind == "red_hood_bandit" and not e.boss), "Tiron camp lists and spawns only regular bandits")
	check(red.xp == floori(red.count * game.kill_xp(red.kind) * 0.1), "Tiron camp reward uses only regular bandits")
	# The final spawn in older saves could already have been defeated as a leader.
	guild.on_kill("red_hood_bandit_leader", red.id, red.count - 1)
	var remaining: Array = guild.expeditions()[0].floors[0].monsters
	check(red.progress == 1 and remaining.size() == red.count - 1 and remaining.all(
		func(e): return e.spawn != red.count - 1 and e.kind == red.kind and not e.boss), "former leader slot stays defeated")
	for enemy: Dictionary in remaining:
		guild.on_kill(enemy.kind, red.id, enemy.spawn)
	check(guild.can_report(red) and guild.complete(red), "Tiron camp can be reported without another leader")
	game.player = saved
	game.log_entries.assign(logs)
	adventure.show_city()


func test_journal() -> void:
	var saved: Dictionary = game.player.duplicate(true)
	var logs: Array = game.log_entries.duplicate()
	var guild := root.get_node("Guild")
	var shortcut := InputEventKey.new()
	shortcut.physical_keycode = KEY_J
	shortcut.pressed = true
	adventure._unhandled_key_input(shortcut)
	await process_frame
	var popup: PopupPanel = adventure.personal_popup
	var journal = popup.find_children("*", "VBoxContainer", true, false).filter(func(box): return box.get_script() == adventure.Journal)[0]
	var size_before := popup.size
	check(size_before == Vector2i(1140, 800), "journal keeps its original size")
	check(journal.tabs.size.y == 59 and journal.tabs.get_child(0).get_theme_font_size("font_size") == 33, "journal matches character tabs")
	check(journal.tabs.get_child_count() == 4 and journal.content.get_child(0).text == "진행 중인 퀘스트가 없습니다.", "J opens the empty quest tab")
	game.player.adventurerRank = "G"
	game.player.city = 1
	var offer: Dictionary = guild.board()[0]
	check(guild.accept(offer) and game.has_personal_notice("journal"), "accepted contract notifies journal")
	var hunt: Dictionary = guild.board().filter(func(q): return q.type == "hunt")[0]
	var delivery: Dictionary = guild.board().filter(func(q): return q.type == "loot")[0]
	check(guild.accept(hunt) and guild.accept(delivery), "show both local work types beside the letter")
	delivery.deadline = game.player.elapsedDays
	journal.show_tab(0)
	await process_frame
	await process_frame
	check(journal.content.size.x <= journal.content.get_parent().size.x, "journal quests fit horizontally")
	var texts: Array = journal.content.find_children("*", "Label", true, false).map(func(l): return l.text)
	check(texts.has("미전달") and texts.has(game.city(offer.origin).name + " 길드"), "journal shows progress and report city")
	check(texts.has("몬스터 처치") and texts.has("물품 납품") and texts.has(hunt.region_name), "journal work categories and hunt location")
	for work: Dictionary in [hunt, delivery]:
		check(texts.any(func(t): return t.replace("\n", " ") == guild.title(work)), "journal matches offered objective and count")
		check(texts.has(guild.progress(work) + ("마리" if work.type == "hunt" else "개")), "journal uses the correct progress unit")
	check(not texts.any(func(t): return "소규모" in t or "대규모" in t), "internal sizes do not appear in the journal")
	var urgent_card: Control = journal.content.get_child(0).get_child(0)
	check(urgent_card.find_children("*", "Label", true, false).any(func(l): return l.text == "오늘 마감"), "today's delivery appears first")
	journal.track_buttons[delivery.id].pressed.emit()
	await process_frame
	check(guild.tracked() == delivery and journal.track_buttons[delivery.id].text == "추적 해제", "journal selects a quest")
	journal.track_buttons[hunt.id].pressed.emit()
	await process_frame
	check(guild.tracked() == hunt and journal.track_buttons[delivery.id].text == "추적", "journal switches tracking")
	game.player.cityReputation["1"] = 201
	journal.show_tab(1)
	await process_frame
	await process_frame
	check(journal.content.size.x <= journal.content.get_parent().size.x, "reputation fits horizontally")
	var cities: GridContainer = journal.content.get_child(0)
	check(cities.columns == 5 and cities.get_child_count() == 14 and game.city_reputation(1).stage == 2, "city reputation cards use shop thresholds")
	journal.show_tab(2)
	var cards: GridContainer = journal.content.get_child(0)
	check(cards.get_child_count() == game.data.monsters.size() and cards.columns == 5, "full bestiary grid")
	await process_frame
	await process_frame
	check(cards.size.x <= journal.content.get_parent().size.x, "bestiary fits horizontally")
	for entry: Button in cards.get_children():
		var caption: Control = entry if not entry.text.is_empty() else entry.get_child(0).get_child(1)
		var font := caption.get_theme_font("font")
		var px := caption.get_theme_font_size("font_size")
		var available := entry.size.x - entry.get_theme_stylebox("disabled").get_minimum_size().x
		var text_size := font.get_multiline_string_size(caption.text, HORIZONTAL_ALIGNMENT_CENTER, available, px)
		check(px == 30 and text_size.y <= entry.size.y - 16, "bestiary text fits " + caption.text)
	check(cards.get_children().all(func(b): return b.disabled), "unseen monsters locked")
	var kinds: Array = game.data.monsters.keys()
	kinds.sort_custom(func(a, b): return game.data.monsters[a].sheetOrder < game.data.monsters[b].sheetOrder)
	for i in kinds.size():
		var card := cards.get_child(i) as Button
		if kinds[i] in ["slime", "slime_king", "goblin", "hobgoblin", "wolf", "gray_wolf", "boar", "redmane_boar", "bandit", "bandit_leader", "red_hood_bandit", "red_hood_bandit_leader", "skeleton", "skeleton_elite", "skeleton_knight", "death_knight", "orc", "giant_spider", "armored_spider", "blade_spider", "queen_spider"]:
			check(card.get_child_count() == 1, "animated portrait for " + kinds[i])
			if kinds[i] == "skeleton_elite":
				var portrait = card.get_child(0).get_child(0)
				check(portrait.humanoid.look.get("helmet") == "KettleHat", "elite keeps kettle hat in bestiary")
		else:
			check(card.get_child_count() == 0 and card.text == game.data.monsters[kinds[i]].name, "text only for " + kinds[i])
	game.defeat("slime")
	game.defeat("boar")
	guild.ledger().erase("kills")
	check("처치, 경험치 +" in game.log_entries[0], "new kill events use commas")
	game.log_entries[0] = game.log_entries[0].replace(", ", " " + String.chr(0xB7) + " ")
	check(game.save_slot(2) == OK and game.load_slot(2), "restore old journal")
	check(guild.ledger().kills == {"slime": 1, "boar": 1}, "recover confirmed kills from previous saves")
	game.defeat("slime")
	guild.ledger().kills.elite_spider = 3
	game.player.get_or_add("companions", []).append({"kind":"goblin", "name":"고블린", "hp":74, "weapon":"mace"})
	game.player.companions.append({"kind":"elite_spider", "name":"거대 정예 거미", "hp":348})
	check(game.save_slot(2) == OK and game.load_slot(2) and guild.ledger().kills.slime == 2, "saved kills never count twice")
	check(guild.ledger().kills.get("blade_spider") == 3 and not guild.ledger().kills.has("elite_spider"), "former elite kills transfer to blade spider")
	var ally: Dictionary = game.player.companions.pop_back()
	check(ally.kind == "blade_spider" and ally.hp == 194 and ally.name == "거대 칼날 거미", "former elite companions stay usable")
	check(game.player.companions.pop_back().hp == 50, "saved goblin health is capped at the new maximum")
	guild.ledger().kills.erase("blade_spider")
	guild.ledger().kills.queen_spider = 1
	journal.show_tab(2)
	cards = journal.content.get_child(0)
	for index in [kinds.find("slime"), kinds.find("boar"), kinds.find("queen_spider")]:
		var entry := cards.get_child(index) as Button
		check(not entry.disabled, "defeat unlocks bestiary entry")
		entry.pressed.emit()
		await process_frame
		await process_frame
		var detail: PopupPanel = adventure._top_modal()
		check(Rect2i(popup.position, popup.size).encloses(Rect2i(detail.position, detail.size)), "monster detail fits within journal")
		check(detail.size == Vector2i(1078, 760) and detail.get_contents_minimum_size().y <= detail.size.y, "monster detail has enough room for stats and traits")
		check(detail.find_children("*", "Label", true, false).any(func(l): return l.text.begins_with("일반 ") and "화염 " in l.text and "얼음 " in l.text and "전기 " in l.text), "bestiary lists all four resistances")
		check(detail != popup and detail.find_children("*", "Label", true, false).any(func(l): return l.text == "드랍 아이템"), "monster details for portrait and text cards")
		detail.hide()
		await process_frame
		await process_frame
	guild.ledger().kills.erase("queen_spider")
	journal.show_tab(3)
	await process_frame
	check(journal.content.get_child_count() == 5 and journal.content.get_child(0).get_child(1).text == "3마리", "statistics count all kills")
	check(popup.size == size_before, "stable journal window size")
	popup.window_input.emit(shortcut)
	await process_frame
	await process_frame
	check(adventure._top_modal() == null, "J closes the journal")
	adventure._enter_field(game.data.regions[0])
	adventure._unhandled_key_input(shortcut)
	await process_frame
	check(adventure.personal_popup.visible and not adventure.field.can_process(), "J pauses exploration")
	adventure.personal_popup.window_input.emit(shortcut)
	await process_frame
	await process_frame
	check(adventure._top_modal() == null and adventure.field.can_process(), "J resumes exploration")
	game.player = saved
	game.log_entries.assign(logs)
	adventure.journal_tab = 0
	adventure.show_city()


func check_fixed_popup(popup: PopupPanel, dimensions: Vector2i, title: String) -> void:
	check(popup.size == dimensions and popup.content_scale_factor == 1.0, "native dimensions: " + title)
	var header := popup.get_node("Contents").get_child(0) as PanelContainer
	var heading := header.get_child(0) as Label
	var close := header.get_child(1) as Button
	var large: bool = popup.get_meta("section") in ["explore", "shops", "guild", "guild_registration", "guild_board", "square"]
	var registration: bool = popup.get_meta("section") == "guild_registration"
	var title_size := 42 if large else 32
	var close_size := 57 if large else 43
	check(header.size.y == (75 if large else 56) and heading.text == title and heading.get_theme_font_size("font_size") == title_size, "title: " + title)
	check(close.text == "X" and close.size == Vector2(close_size, close_size), "close button: " + title)
	if large:
		check(close.position == Vector2(header.size.x - 66, 9) and close.get_theme_font_size("font_size") == 30, "character close button placement: " + title)
		check(heading.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER and heading.get_theme_color("font_color") == Color.WHITE, "centered white heading: " + title)
	var roster := popup.find_child("Roster", true, false) as Control
	for widget: Control in popup.find_children("*", "Control", true, false):
		if widget is Label or widget is Button:
			if roster and roster.is_ancestor_of(widget):
				check(roster.get_parent().clip_contents and roster.get_global_rect().encloses(widget.get_global_rect()), "scrolling roster content fits: " + widget.text)
				continue
			check(popup.get_visible_rect().encloses(widget.get_global_rect()), "popup content fits: " + widget.text)
		if (large and not registration) or widget == heading or widget == close:
			continue
		if widget is Label:
			check(widget.get_theme_font_size("font_size") == (27 if registration else 24) and widget.get_minimum_size().y <= widget.get_parent().size.y, "dialog message fits: " + title)
			if registration:
				var font := widget.get_theme_font("font") as FontVariation
				check(font.base_font.antialiasing == TextServer.FONT_ANTIALIASING_GRAY and font != heading.get_theme_font("font"), "registration body keeps its antialiased font")
				check(font.spacing_glyph == 2 and heading.get_theme_font("font").spacing_glyph == 0, "registration spacing only affects body text")
				check(widget.get_theme_color("font_color") == Color("#251b13") and widget.get_theme_stylebox("normal").bg_color == adventure.IVORY, "registration uses dark text on ivory")
				check(widget.get_line_count() == 2 and widget.get_visible_line_count() == 2, "both registration lines fit")
		if widget is Button:
			var expected_size := Vector2(112, 54) if registration else Vector2(101, 45)
			check(widget.size == expected_size and widget.get_theme_font_size("font_size") == (27 if registration else 25), "dialog button: " + widget.text)
			if registration and widget.text in ["예", "확인"]:
				check(widget.get_theme_color("font_focus_color") == adventure.OUTER, "dark text on focused gold button")


func test_boss_arena() -> void:
	await process_frame
	await process_frame
	var saved: Dictionary = game.player.duplicate(true)
	var journal: Array = game.log_entries.duplicate()
	var city_button: Button = adventure.screen.find_children("*", "Button", true, false).filter(func(b): return b.text == "테스트")[0]
	var header: Control = city_button.get_parent().get_parent()
	check(header.size.y == 50 and header.get_global_rect().encloses(city_button.get_global_rect()), "boss test in calendar header")
	game.player.actionPoints = 0
	city_button.pressed.emit()
	check(not adventure.fading and not adventure._top_modal(), "no action points keeps test shortcut in city")
	game.player.actionPoints = saved.actionPoints
	city_button.pressed.emit()
	check(adventure.fading, "test map fades in")
	while adventure.fading:
		await process_frame
	var arena: Control = adventure.field
	arena.set_process(false)
	check(arena.testing and arena.world_size == Vector2(1800, 1800) and arena.enemies.is_empty(), "empty v318 boss test field")
	check(arena.position_on_map == Vector2(112, 900) and not arena.exits.visible, "test starts beside west exit")
	var previous_time := float(game.player.explorationSeconds)
	arena._process(0.1)
	check(game.player.explorationSeconds == previous_time, "boss practice does not age the journey")
	var summons: Array = arena.title_label.get_parent().find_children("*", "Button", true, false)
	check(summons.map(func(b): return b.text) == ["대왕슬라임", "홉고블린", "붉은 늑대", "도적 두목", "흰색 갈기", "해골 기사", "붉은 두건 도적단 두목", "거대 여왕 거미", "죽음의 기사"], "all supported bosses are offered")
	arena._summon_test_boss("wolf")
	check(arena.enemies.is_empty(), "non-test boss rejected")
	for button: Button in summons:
		button.pressed.emit()
	summons[0].pressed.emit()
	check(arena.enemies.size() == summons.size() + 1 and arena.enemies[0].has("king") and arena.enemies[1].has("technique"), "repeated summons keep earlier bosses and their real skills")
	check(arena.enemies[2].kind == "gray_wolf" and arena.enemies[2].has("animal"), "red wolf summon uses the wolf animator")
	var queen: Dictionary = arena.enemies[7]
	check(queen.kind == "queen_spider" and queen.hp == 1040 and queen.has("animal") and queen.animal_skills.get_script() == arena.Queen,
		"queen test summon uses the cave boss animator and skill controller")
	var death: Dictionary = arena.enemies[8]
	check(death.kind == "death_knight" and death.hp == 3320 and death.weapon == "death_knight_longsword"
		and death.humanoid.offhand.is_empty() and death.humanoid.frames.size() == 8
		and death.humanoid.look.head == "Monster/DeathKnight/Head" and death.humanoid.look.armor == "DeathKnightArmor"
		and death.humanoid.ground_shadow.resource_path.ends_with("/DeathKnight/Shadow.png"), "death knight dedicated parts")
	var blade: Dictionary = death.humanoid.sprite()
	check(blade.path == "Weapons/two_sword/DeathKnightLongsword" and blade.y == 11 and blade.equip_type == 1
		and death.humanoid.grip_hand(blade).resource_path.ends_with("/DeathKnight/Hand2.png")
		and death.humanoid.grip_hand({}).resource_path.ends_with("/DeathKnight/Hand1.png"), "death knight sword and hands")
	var red: Dictionary = arena.enemies[6]
	check(red.kind == "red_hood_bandit_leader" and red.hp == 300 and red.has("dash")
		and red.humanoid.look.armor == "RedBrigandine" and red.humanoid.look.helmetPath == "Monster/RedHoodBandit/Helmet"
		and red.humanoid.weapon == "bandit_longaxe" and red.humanoid.offhand.is_empty(), "red hood leader test loadout")
	var knight: Dictionary = arena.enemies[5]
	check(knight.kind == "skeleton_knight" and knight.humanoid.look.armor == "PlateArmor"
		and knight.humanoid.sprite().y == 12 and knight.has("dash") and knight.technique.get_script() == arena.KnightSmash, "knight test summon with dash and smash")
	var mane: Dictionary = arena.enemies[4]
	check(mane.kind == "redmane_boar" and mane.has("animal") and mane.hp == 388, "WhiteMane uses the sheet boss and animal rig")
	check(mane.animal.frames.size() == 4 and mane.animal.body() != arena.FieldAnimal.BOAR_FRAMES[0], "WhiteMane has its own idle art")
	mane.animal.advance(Vector2.RIGHT * 12, 0.1)
	check(mane.animal.moving and mane.animal.body() != null, "WhiteMane can run")
	var leader: Dictionary = arena.enemies[3]
	check(leader.kind == "bandit_leader" and leader.humanoid.weapon == "bandit_longsword"
		and leader.humanoid.look.helmet == "BanditLeaderSpangenhelm" and leader.humanoid.look.armor == "ChainMail",
		"bandit leader summon uses fortress gear")
	check(arena.enemies[0].at == Vector2(900, 900), "first summon at arena center")
	for enemy: Dictionary in arena.enemies:
		check(enemy.boss and enemy.hp == game.data.monsters[enemy.kind].max, "summon at full HP")
		for other: Dictionary in arena.enemies:
			check(is_same(enemy, other) or enemy.at.distance_to(other.at) >= 112, "repeated summons leave space between bosses")
	var king_drops: String = game.monster_drop_rows.SlimeKing
	var gels: int = game.quantity("slime_gel")
	game.sync_monster_drops({"SlimeKing": "슬라임 젤 100%"})
	root.get_node("Toast").hide()
	arena._deal_damage(arena.enemies[0], 999)
	check(not root.get_node("Toast").visible, "no boss test kill toast")
	check(arena.combat_log.rows.size() == 2 and arena.combat_log.rows.back().parts[1].is_empty(), "arena kills do not show fake XP")
	game.sync_monster_drops({"SlimeKing": king_drops})
	arena.clock = 30
	arena.position_on_map = arena.enemies[0].at
	arena._pickup()
	check(game.quantity("slime_gel") == gels + 1 and arena.loot.is_empty(), "arena allows temporary boss loot")
	arena._tick_enemy(arena.enemies[0], 0.1)
	check(arena.enemies[0].hp <= 0 and arena.enemies.back().hp > 0 and game.player.experience == saved.experience, "no automatic respawn, shared HP or XP reward")
	summons[1].pressed.emit()
	check(arena.enemies.size() == summons.size() + 1 and arena.enemies.all(func(e): return e.hp > 0), "resummon cleans up defeated bosses only")
	arena._deal_damage(death, 9999)
	check(death.hp <= 0 and arena.loot.is_empty(), "death knight leaves no test loot")
	arena.position_on_map = Vector2(50, 900)
	arena._process(0)
	check(arena.exits.visible, "test exit appears at the west portal")
	game.player.hp = 1
	game.record("test-only log")
	arena.exits.pressed.emit()
	while adventure.fading:
		await process_frame
	check(adventure.path == "city" and game.player == saved and game.log_entries == journal, "test exit restores journey and inventory")
	adventure._enter_field(adventure.Expedition.BOSS_TEST)
	adventure.field._take_monster_hit({"damage": 999, "name": "홉고블린"})
	while adventure.fading:
		await process_frame
	check(adventure.path == "city" and not adventure._top_modal() and game.player == saved, "test defeat never applies the real rescue penalty")
	adventure._enter_field(game.data.regions[0])
	adventure.field._summon_test_boss("slime_king")
	check(not adventure.field.testing and not adventure.field.enemies.any(func(e): return e.kind == "slime_king"), "regular first grassland floor cannot summon bosses")
	adventure.show_city()


func test_exploration_cards() -> void:
	var saved: Dictionary = game.player.duplicate(true)
	var logs: Array = game.log_entries.duplicate()
	var guild := root.get_node("Guild")
	game.player.city = 1
	adventure.show_city("explore")
	await process_frame
	await process_frame
	var first: PopupPanel = adventure._top_modal()
	check_fixed_popup(first, Vector2i(1274, 745), "탐험")
	var first_grid: GridContainer = first.find_children("*", "GridContainer", true, false)[0]
	check(first_grid.get_child_count() == 4 and first_grid.get_parent().size.y == 628, "four regions still reserve a second row")
	game.player.adventurerRank = "D"
	for offer: Dictionary in guild.board():
		if offer.type == "camp":
			check(guild.accept(offer), "accept expedition contract")
	adventure.show_city("explore")
	await process_frame
	await process_frame
	var popup: PopupPanel = adventure._top_modal()
	var grid := popup.find_children("*", "GridContainer", true, false)[0] as GridContainer
	check_fixed_popup(popup, Vector2i(1274, 745), "탐험")
	check(grid.columns == 5 and grid.get_child_count() == 6, "four capital regions and two guild expeditions")
	if grid.get_child_count() == 6:
		check(grid.size.y <= grid.get_parent().size.y, "both exploration rows fit without clipping")
		check(grid.get_child(0).position.y == grid.get_child(4).position.y and grid.get_child(5).position.y > grid.get_child(4).position.y, "sixth expedition wraps below the first five")
		var captions := grid.get_child(0).find_children("*", "Label", true, false).map(func(label): return label.text)
		check(captions.has("카엘그라드 초원") and captions.has("추천 등급 : G등급"), "easiest field comes first with its rank")
		check(grid.find_children("*", "Button", true, false).size() == 6, "each expedition can be entered")
	var old_count: int = game.data.regions.size()
	for extra in 4:
		game.data.regions.append(game.data.regions[0].duplicate(true))
	adventure.show_city("explore")
	await process_frame
	await process_frame
	popup = adventure._top_modal()
	grid = popup.find_children("*", "GridContainer", true, false)[0]
	check_fixed_popup(popup, Vector2i(1274, 745), "탐험")
	check(grid.get_child_count() == 10 and grid.size.x <= grid.get_parent().size.x and grid.size.y <= grid.get_parent().size.y, "ten cards fit without scrolling")
	game.data.regions.resize(old_count)
	game.player.city = 8
	adventure.show_city("explore")
	popup = adventure._top_modal()
	var empty := popup.find_children("*", "Label", true, false).any(func(label): return label.text == "이 도시에는 등록된 탐험지역이 없습니다.")
	check(empty and popup.size == Vector2i(1274, 745), "empty exploration preserves window dimensions")
	game.player = saved
	game.log_entries.assign(logs)
	adventure.show_city()


func test_city_ui_reuse() -> void:
	var city: Control = adventure.screen
	var map: Control = adventure.world_map
	var history: ScrollContainer = adventure.activity_log
	var visits: Array = game.player.visits.duplicate()
	var buttons := city.find_children("*", "Button", true, false)
	var count := city.get_child_count()
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	for caption in ["시장", "광장", "길드", "탐험", "캐릭터", "인벤토리", "시장"]:
		var button: Button = buttons.filter(func(b): return b.text == caption)[0]
		button.pressed.emit()
		await process_frame
		var popup: PopupPanel = adventure._top_modal()
		check(popup != null and popup.get_parent() == city, "open over current city " + caption)
		adventure._input(escape)
		await process_frame
		await process_frame
		check(adventure.screen == city and adventure.world_map == map and adventure.activity_log == history,
			"retain city map and activity list after " + caption)
		check(adventure._top_modal() == null and city.get_child_count() == count, "no leftover popup or scrim " + caption)
	check(game.player.visits == visits, "city services do not count as travel")


func test_inn() -> void:
	var saved: Dictionary = game.player.duplicate(true)
	var logs: Array = game.log_entries.duplicate()
	var maximum: int = game.stats().actionPoints
	game.player.actionPoints = maximum
	game.player.gold = 120
	adventure.show_city("inn")
	await process_frame
	var inn: PopupPanel = adventure._top_modal()
	var calendar: Label = adventure.world_date
	var history: ScrollContainer = adventure.activity_log
	var inn_header := inn.get_node("Contents").get_child(0) as PanelContainer
	check(inn_header.size.y == 75 and inn_header.get_child(0).get_theme_font_size("font_size") == 42, "inn matches character header")
	var actions := inn.find_children("*", "Button", true, false)
	check(actions.map(func(b): return b.text) == ["휴식", "거래", "나가기"] and inn.size == Vector2i(418, 372), "enlarged inn actions")
	for button: Button in actions:
		check(button.get_global_rect().get_center().x == inn.size.x / 2.0, "centered inn action " + button.text)
	actions[1].pressed.emit()
	await process_frame
	await process_frame
	var trade: PopupPanel = adventure._top_modal()
	check_trade_layout(trade, "inn")
	trade.hide()
	await process_frame
	await process_frame
	actions = inn.find_children("*", "Button", true, false)
	actions[0].pressed.emit()
	await process_frame
	await process_frame
	var rest: PopupPanel = adventure._top_modal()
	check(rest != inn and rest.get_meta("section") == "inn_rest", "full action points allow paid rest")
	var days := rest.find_children("*", "HSlider", true, false)[0] as HSlider
	check(days.min_value == 1 and days.max_value == 30 and days.step == 1 and days.value == 1, "select one to thirty whole days")
	var confirm: Button = rest.find_children("*", "Button", true, false).filter(func(b): return b.text == "휴식")[0]
	days.value = 30
	check(confirm.disabled and not game.rest(30), "preview all days but refuse unaffordable stays")
	check(not game.rest(0) and game.player.gold == 120 and game.player.elapsedDays == saved.elapsedDays, "invalid rest does not cost time or money")
	days.value = 1
	check(not confirm.disabled, "single day is affordable")
	confirm.pressed.emit()
	await process_frame
	await process_frame
	check(game.player.actionPoints == maximum and game.player.gold == 80 and game.player.elapsedDays == saved.elapsedDays + 1, "one full-AP day advances the calendar and costs 40")
	check(inn == adventure._top_modal() and calendar == adventure.world_date and calendar.text == game.date_label(), "rest keeps the inn and updates the calendar")
	check(history == adventure.activity_log and history.rows.front().entry == game.player.activities.front(), "rest updates the existing history")
	inn = adventure._top_modal()
	actions = inn.find_children("*", "Button", true, false)
	actions[2].pressed.emit()
	await process_frame
	await process_frame
	check(adventure._top_modal() == null and adventure.path == "city", "leaving the inn returns to the city")
	game.player.gold = 120
	game.player.actionPoints = 0
	game.player.satiety = 10
	adventure.show_city("inn")
	inn = adventure._top_modal()
	inn.find_children("*", "Button", true, false)[0].pressed.emit()
	await process_frame
	await process_frame
	rest = adventure._top_modal()
	days = rest.find_children("*", "HSlider", true, false)[0] as HSlider
	days.value = 2
	rest.find_children("*", "Button", true, false).filter(func(b): return b.text == "휴식")[0].pressed.emit()
	await process_frame
	await process_frame
	check(adventure.world_gold.text == "40", "world balance reflects inn payment")
	check(adventure.world_action.value == 40 and adventure.world_food.value == 100, "inn updates both world gauges")
	check(game.player.gold == 40 and game.player.actionPoints == 40 and game.player.elapsedDays == saved.elapsedDays + 3, "two inn nights charge, recover, and advance the calendar")
	game.player.gold = 1240
	check(not game.rest(31) and game.rest(30), "stay capped at thirty days")
	check(game.player.gold == 40 and game.player.actionPoints == maximum and game.player.elapsedDays == saved.elapsedDays + 33, "thirty nights bill fully and cap recovery")
	game.player = saved
	game.log_entries.assign(logs)
	adventure.show_city()


func click_window(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = root.get_final_transform() * at
		event.global_position = event.position
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame
	await process_frame
	await process_frame


func test_scrim_clicks() -> void:
	var outside := Vector2(24, 150)
	for section in ["inventory", "character", "journal", "companions", "inn", "guild", "shops", "explore", "square"]:
		adventure.show_city(section)
		await process_frame
		var popup: Window = adventure._top_modal()
		await click_window(Vector2(popup.position) + Vector2(1, 1))
		await click_window(Vector2(popup.position) + Vector2(20, 20))
		if section == "explore":
			await click_window(Vector2(900, 810))
			check(adventure._top_modal() == popup, "empty slots in the exploration grid are inside the popup")
		await click_window(outside, MOUSE_BUTTON_RIGHT)
		check(adventure._top_modal() == popup, "frame, title and right clicks keep " + section)
		await click_window(outside)
		check(adventure._top_modal() == null, "backdrop closes " + section)
	adventure._world_menu()
	var menu: PopupPanel = adventure._top_modal()
	adventure._show_save(menu)
	await process_frame
	await click_window(outside)
	check(adventure._top_modal() == menu, "shared backdrop closes only save")
	await click_window(outside)
	check(adventure._top_modal() == null, "second click dismisses the menu")
	adventure.show_city("inventory")
	var parent: PopupPanel = adventure._top_modal()
	var child: PopupPanel = adventure._modal("", parent)
	adventure._modal_scrim(parent, child)
	child.popup_hide.connect(child.queue_free)
	child.popup_centered(Vector2i(200, 100))
	await process_frame
	await click_window(Vector2(parent.position) + Vector2(60, 60))
	check(adventure._top_modal() == parent, "dim over parent closes only its child")
	await click_window(outside)
	check(adventure._top_modal() == null, "parent remains dismissible")
	adventure.show_city()


func test_world_menu() -> void:
	var current_screen: Control = adventure.screen
	var nav_buttons := current_screen.find_children("*", "Button", true, false)
	nav_buttons.filter(func(b): return b.text == "메뉴")[0].pressed.emit()
	var menu: PopupPanel = current_screen.find_children("*", "PopupPanel", true, false)[0]
	var actions := menu.find_children("*", "Button", true, false)
	check(actions.map(func(b): return b.text) == ["저장하기", "불러오기", "설정", "메인 화면으로", "게임 종료"], "world menu actions in order")
	check(not actions[1].disabled and actions[2].disabled and actions[4].disabled == (not OS.has_feature("windows")), "world load and platform quit")
	actions[0].pressed.emit()
	await process_frame
	await process_frame
	var save: PopupPanel = menu.find_children("*", "PopupPanel", true, false)[0]
	check(save.visible and save.size.x == 500 and current_screen == adventure.screen, "500 pixel save dialog over active map")
	var scrims := current_screen.find_children("*", "ColorRect", true, false).filter(func(shade): return shade.color == Color(0, 0, 0, 0.75))
	check(scrims.size() == 1, "single 75 percent dim behind world menu and save")
	var cancel := InputEventKey.new()
	cancel.keycode = KEY_ESCAPE
	cancel.pressed = true
	adventure._input(cancel)
	await process_frame
	await process_frame
	check(menu.visible and menu.find_children("*", "PopupPanel", true, false).is_empty(), "map Escape dismisses only the save window")
	adventure._input(cancel)
	await process_frame
	await process_frame
	check(current_screen.find_children("*", "PopupPanel", true, false).is_empty() and adventure.screen == current_screen, "map Escape dismisses the menu and restores the same world")
	nav_buttons.filter(func(b): return b.text == "메뉴")[0].pressed.emit()
	menu = adventure._top_modal()
	menu.find_children("*", "Button", true, false)[0].pressed.emit()
	await process_frame
	await process_frame
	save = menu.find_children("*", "PopupPanel", true, false)[0]
	var slots := save.find_children("*", "Button", true, false).filter(func(b): return b.text == "저장")
	check(slots.size() == 3, "three selectable save slots")
	slots[0].pressed.emit()
	await process_frame
	await process_frame
	check(adventure.path == "city" and game.slot_info(1).player.city == game.player.city, "empty slot saves the current city")
	check(adventure.screen == current_screen and adventure._top_modal() == null, "saving closes both dialogs over the same city")
	var gold := int(game.player.gold)
	game.player.gold += 55
	adventure._world_menu()
	menu = adventure._top_modal()
	menu.find_children("*", "Button", true, false)[1].pressed.emit()
	await process_frame
	var load_popup: PopupPanel = adventure._top_modal()
	slots = load_popup.find_children("*", "Button", true, false).filter(func(b): return b.text == "불러오기")
	check(slots.size() == 3 and not slots[0].disabled, "map offers saved slots")
	for confirm in [false, true]:
		slots[0].pressed.emit()
		await process_frame
		var dialog: ConfirmationDialog = load_popup.find_children("*", "ConfirmationDialog", true, false)[0]
		check(game.player.gold == gold + 55 and dialog.visible, "confirm before discarding unsaved changes")
		dialog.hide()
		if confirm:
			dialog.confirmed.emit()
		else:
			dialog.canceled.emit()
		await process_frame
		await process_frame
		if not confirm:
			check(game.player.gold == gold + 55 and load_popup.visible, "cancel load preserves the current journey")
	while adventure.fading:
		await process_frame
	check(game.player.gold == gold and adventure.path == "city", "world menu restores the selected journey")
	check(adventure.screen != current_screen and adventure.world_gold.text == str(gold), "same-city load replaces the previous journey UI")


func test_city_travel(starting_sidebar_width: float) -> void:
	var saved: Dictionary = game.player.duplicate(true)
	var logs: Array = game.log_entries.duplicate()
	var origin := int(game.player.city)
	var destination := 1
	var days := int(game.travel_days(destination))
	var map: Control = adventure.screen.find_children("*", "Control", true, false).filter(
		func(node): return node.has_signal("city_selected"))[0]
	var sidebar: Control = map.get_parent().get_parent().get_parent().get_child(1)
	var map_panel: Control = map.get_parent().get_parent()
	check(starting_sidebar_width == 580 and sidebar.size.x == 670, "wider sidebar only on the in-game map")
	check(map.size.distance_to(map.board().size) < 1, "world map frame hugs the terrain")
	check(map_panel.global_position.x == 118 and sidebar.global_position.x == 1222, "widening the sidebar preserves the map and city positions")
	var balance: Label = adventure.world_gold
	var coin: TextureRect = balance.get_parent().get_child(1)
	var resources: GridContainer = balance.get_parent().get_parent()
	var gauge: ProgressBar = resources.get_child(1)
	var food: ProgressBar = resources.get_child(3)
	check(food.value == game.player.satiety and food.max_value == 100 and food.size == gauge.size, "world satiety meter")
	food.mouse_entered.emit()
	check(adventure.world_food_hud.popup.visible and is_equal_approx(adventure.world_food_hud.popup.self_modulate.a, 0.7), "whole satiety tooltip at 70 percent")
	food.mouse_exited.emit()
	check(not adventure.world_food_hud.popup.visible, "tooltip closes on exit")
	for title: Label in [resources.get_child(0), resources.get_child(2), resources.get_child(4)]:
		check(title.get_theme_font_size("font_size") == 25 and title.get_theme_font("font").variation_embolden == 0, "regular world resource label " + title.text)
	check(gauge.size.y == 32 and gauge.get_child(0).get_theme_font_size("font_size") == 24, "larger action gauge and value")
	check(gauge.get_child(0).get_theme_constant("outline_size") > 4, "stronger contrast for action points")
	check(balance.text == "%d" % game.player.gold and balance.global_position.x == gauge.global_position.x and balance.global_position.y > gauge.get_global_rect().end.y, "gold aligned below action points")
	check(coin.texture == preload("res://resource/UI/silver_coin.png") and coin.global_position.x == balance.get_global_rect().end.x + 6, "silver coin follows amount")
	check(sidebar.get_child(0).size.y == 198 and sidebar.get_child(1).get_global_rect().end.y == map_panel.get_global_rect().end.y, "city panel fills the remaining height")
	var calendar: Label = adventure.screen.find_children("*", "Label", true, false).filter(func(l): return l.text == game.date_label())[0]
	var header := calendar.get_parent() as PanelContainer
	var city_row: HBoxContainer = sidebar.get_child(1)
	var town: Control = city_row.get_child(0)
	check(town.size == Vector2(290, 829) and town.global_position.x == sidebar.global_position.x, "fixed half-width city panel")
	var extra: PanelContainer = city_row.get_child(1)
	check(extra.global_position == town.global_position + Vector2(town.size.x + 9, 0) and extra.size == Vector2(371, 829), "activity panel aligns beside the city services")
	check(extra.get_global_rect().end.x == adventure.screen.size.x - 28 and extra.is_ancestor_of(adventure.activity_log), "activity panel reaches the world frame margin")
	var right_edge := extra.get_global_rect().end.x
	check(sidebar.get_child(0).get_global_rect().end.x == right_edge and gauge.get_global_rect().end.x == right_edge - 17, "character panel and action gauge fill the new width")
	var shortcuts := header.find_children("*", "Button", true, false)
	check(shortcuts.map(func(b): return b.text) == ["레이드 테스트", "테스트", "외형 편집", "메뉴"], "calendar shortcuts in order")
	var widths := {"레이드 테스트":134, "테스트":76, "외형 편집":106, "메뉴":76}
	var longest := calendar.get_theme_font("font").get_string_size("526년 12월 31일", HORIZONTAL_ALIGNMENT_LEFT, -1, 28)
	check(shortcuts[0].global_position.x >= calendar.get_global_rect().get_center().x + longest.x / 2 + 10, "calendar keeps space for full dates")
	for button: Button in shortcuts:
		check(button.size == Vector2(widths[button.text], 37), "calendar action dimensions " + button.text)
		check(absf(button.get_global_rect().get_center().y - header.get_global_rect().get_center().y) <= 1, "calendar action centered")
	check(header.get_parent() == map.get_parent() and header.position == Vector2.ZERO, "calendar starts inside the left map panel")
	check(header.size == Vector2(map.size.x, 50) and header.get_rect().end.y == map.position.y, "50px calendar fits exactly above the map")
	check(sidebar.global_position.y == map_panel.global_position.y, "sidebar starts alongside the calendar")
	check(calendar.get_theme_font_size("font_size") == 28 and calendar.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER and calendar.get_global_rect().get_center().distance_to(header.get_global_rect().get_center()) <= 1, "date centered in title band")
	var motion := InputEventMouseMotion.new()
	var target: Vector2 = map._center(game.city(destination), map.board())
	check(map._marker_radius(destination) == 12.75 and map._marker_radius(origin) == 16.5, "city radii scaled by 1.5")
	check(map._marker_fill(origin) == Color("#ffbd00") and map._marker_fill(destination) == Color.WHITE, "only current city is gold")
	motion.position = target + Vector2(12, 0)
	map._gui_input(motion)
	check(map._marker_fill(destination) == Color("#fff3a6"), "enlarged marker highlights near its edge")
	motion.position = map._center(game.city(origin), map.board())
	map._gui_input(motion)
	check(map._marker_fill(destination) == Color.WHITE and map._marker_fill(origin) == Color("#ffbd00"), "leaving restores white and hovering current city keeps gold")
	motion.position = map._city_label(game.city(destination), target, map.board()).get_center()
	map._gui_input(motion)
	check(map._marker_fill(destination) == Color("#fff3a6"), "city label also highlights its marker")
	map.mouse_exited.emit()
	check(map._marker_fill(destination) == Color.WHITE, "leaving map clears highlight")
	map.city_selected.emit(origin)
	check(adventure.screen.find_children("*", "PopupPanel", true, false).is_empty(), "current city has no travel prompt")
	map.city_selected.emit(destination)
	var popup: PopupPanel = adventure.screen.find_children("*", "PopupPanel", true, false)[0]
	var message := "%s까지 %d일이 걸립니다." % [game.city(destination).name, days]
	check(days > 0 and popup.find_children("*", "Label", true, false).any(func(l): return l.text == message), "travel prompt shows actual route duration")
	popup.find_children("*", "Button", true, false).filter(func(b): return b.text == "그만두기")[0].pressed.emit()
	await process_frame
	await process_frame
	check(game.player == saved and adventure.selected_city == origin and map.current == origin, "cancel leaves player and map at origin")
	check(adventure.screen.find_children("*", "OptionButton", true, false).is_empty(), "cities selected directly on the map")
	var board: Rect2 = map.board()
	var terrain: Dictionary = game.data.map.terrain
	check(is_equal_approx(board.size.aspect(), float(terrain.columns) / terrain.rows) and (is_equal_approx(board.size.x, map.size.x) or is_equal_approx(board.size.y, map.size.y)), "map fills an axis and preserves its aspect ratio")
	for city: Dictionary in game.data.map.cities:
		var label: Rect2 = map._city_label(city, map._center(city, board), board)
		check(board.encloses(label), "city caption fits map: " + city.name)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = map._center(game.city(destination), board)
	map._gui_input(click)
	popup = adventure.screen.find_children("*", "PopupPanel", true, false)[0]
	popup.find_children("*", "Button", true, false).filter(func(b): return b.text == "이동하기")[0].pressed.emit()
	await process_frame
	await process_frame
	check(game.player.city == destination and adventure.selected_city == destination and game.player.elapsedDays == saved.elapsedDays + days, "confirmed trip updates city and date exactly once")
	check(game.player.visits.has(destination), "arrival records destination visit")
	check(game.player.activities.front().kind == "travel" and game.player.activities.front().date == game.date_label(), "arrival is dated after travel")
	game.player = saved
	game.log_entries.assign(logs)
	adventure.selected_city = origin
	adventure.show_city()


func test_exploration_time() -> void:
	var saved: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.start(adventure.identity.duplicate(true), 1)
	var ap := int(game.player.actionPoints)
	var base: Dictionary = game.stats()
	check(game.player.satiety == 100 and game.satiety_status().name == "정상", "start fed")
	check(game.tick_exploration(11.5) == 0 and game.player.satiety == 100, "first meal tick waits twelve seconds")
	check(game.tick_exploration(0.5) == 0 and game.player.satiety == 99, "satiety drains twice as fast as action points")
	check(game.tick_exploration(467) == 19 and game.player.satiety == 61 and game.player.elapsedDays == 0, "no early day at 479 seconds")
	check(game.save_slot(3) == OK and game.load_slot(3), "reload mid-day")
	check(game.player.explorationSeconds == 23 and game.player.explorationPoints == 19 and game.player.satiety == 61, "field counters preserved")
	game.add_item("bread")
	var bread: Dictionary = game.player.items.filter(func(i): return i.type == "bread")[0]
	check(game.use_item(bread) and game.player.satiety == 91 and game.player.actionPoints == ap - 18, "bread restores both resources")
	game.player.elapsedDays = 30
	_pause_dispatch()
	game.player.marketStock["1"].apple = 0
	check(game.tick_exploration(1) == 1 and game.player.explorationPoints == 0 and game.player.satiety == 90, "eating preserves the day counter")
	check(game.date_label() == "526년 4월 1일" and game.market_count("apple") == 60, "field day runs month transition once")
	check(game.player.activities.size() == 1, "no local market notifications while away")
	for row in [[31,"정상",12,1.0], [30,"허기",14,0.85], [1,"허기",14,0.85], [0,"배고픔",16,0.5]]:
		game.player.satiety = row[0]
		var actual: Dictionary = game.stats()
		check(game.satiety_status().name == row[1] and actual.runSpCost == row[2], "hunger boundary %d" % row[0])
		check(is_equal_approx(actual.spRecoveryPerSecond, base.spRecoveryPerSecond * row[3]) and actual.attack == base.attack, "hunger affects SP but not damage")
	game.player.gold = 39
	check(not game.rest(1) and game.player.satiety == 0, "failed rest does not feed")
	game.player.gold = 40
	check(game.rest(1) and game.player.satiety == 100 and game.player.actionPoints == ap, "one inn day fills satiety")
	game.add_item("apple")
	var apple: Dictionary = game.player.items.filter(func(i): return i.type == "apple")[0]
	check(not game.use_item(apple) and game.quantity("apple") == 1, "full resources do not waste food")
	game.tick_consumables(2.0)
	game.player.satiety = 96
	check(game.use_item(apple) and game.player.satiety == 100 and game.quantity("apple") == 0, "can eat at full AP without overflowing")
	for key in ["satiety", "explorationSeconds", "explorationPoints"]:
		game.player.erase(key)
	check(game.save_slot(3) == OK and game.load_slot(3) and game.player.satiety == 100 and game.player.explorationSeconds == 0 and game.player.explorationPoints == 0, "upgrade existing journey")
	game.player = saved
	game.log_entries.assign(journal)


func test_activity_log() -> void:
	var saved: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.start(adventure.identity.duplicate(true), 1)
	game.player.gold = 10000
	game.player.actionPoints = game.stats().actionPoints - 15
	var entries: Array = game.player.activities
	check(entries.size() == 1 and entries.front().date == "526년 3월 1일", "fresh journey starts a separate activity log")
	check(not game.rest(0) and entries.size() == 1, "invalid rest not recorded")
	check(game.rest(3) and entries.front().money == -120 and entries.front().detail == "행동력 15 회복", "rest records actual recovery and total cost")
	var paid: int = game.trade_market({"type":"apple"}, true, 3)
	check(paid > 0 and entries.front().money == -paid and entries.front().title == "사과 3개 구매", "market purchase records the settled price")
	var stack: Dictionary = game.player.items.filter(func(i): return i.type == "apple")[0]
	var received: int = game.trade_market(stack, false, 2)
	check(received > 0 and entries.front().money == received and entries.front().title == "사과 2개 판매", "partial sale records actual quantity and payment")
	for i in 100:
		game.add_activity("guild", "기록 %d" % i, "길드")
	adventure.show_city()
	await process_frame
	await process_frame
	var view: ScrollContainer = adventure.activity_log
	check(view._icon({"kind": "return"}) == game.texture(game.data.items.return_scroll.image), "return activity uses the inventory scroll icon")
	check(view.get_rect().end.y == view.get_parent().size.y, "activity list fills the panel below its heading")
	check(entries.size() == 100 and entries.back().title == "기록 0" and view.rows.size() == 100, "activity history is limited to the latest 100 entries")
	view.scroll_vertical = 535
	var anchor: Dictionary = view.reading_position()
	game.player.elapsedDays += 1
	game.add_activity("guild", "기록 100", "길드")
	await process_frame
	await process_frame
	check(entries.size() == 100 and entries.back().title == "기록 1" and entries.front().title == "기록 100", "only oldest activity rolls off")
	check(not anchor.is_empty() and view.reading_position() == anchor and view.scroll_vertical == 659, "new day and event keep the same entry under the reader")
	adventure.show_city()
	await process_frame
	await process_frame
	check(adventure.activity_log.reading_position() == anchor, "reopening the city preserves the scrolled position")
	adventure.activity_log.scroll_vertical = 0
	game.add_activity("market", "사과 5개 판매", "카엘그라드 시장", 60)
	await process_frame
	check(adventure.activity_log.scroll_vertical == 0 and adventure.activity_log.rows.front().entry.money == 60, "at the top new activity is visible immediately")
	check(game.save_slot(3) == OK and game.load_slot(3) and game.player.activities == entries, "activities survive save and load without duplicates")
	game.player.erase("activities")
	check(game.save_slot(3) == OK and game.load_slot(3) and game.player.activities.is_empty(), "legacy journey without activity data loads")
	game.player = saved
	game.log_entries.assign(journal)
	adventure.show_city()


func test_helmets() -> void:
	var saved: Dictionary = game.player.duplicate(true)
	var log_copy: Array = game.log_entries.duplicate()
	var expected := ["Hood", "FarmerHat", "GambesonCoif", "ChainmailCoif", "Spangenhelm",
		"BanditLeaderSpangenhelm", "KettleHat", "Bascinet", "BlueMageHat"]
	check(game.helmet_ids.size() == expected.size(), "sheet and sprite helmet count")
	for id: String in expected:
		var type: Variant = game.helmet_ids.find_key(id)
		check(type != null and game.texture(game.data.items[type].image) != null, "helmet icon " + id)
	check(game.stock("tailor").has("farmer_hat") and game.buy("tailor", "hood"), "city 2 tailor helmet stock")
	var hood: Dictionary = game.player.items.filter(func(i): return i.type == "hood")[0]
	var defense: int = game.stats().defense
	check(game.equip(hood) and game.item_at_slot("head") == hood, "equip hood in head slot")
	check(game.player.appearance.helmet == "Hood" and game.stats().defense == defense + 1, "hood appearance and defense")
	game.player.appearance.erase("helmet")
	check(game.save_slot(3) == OK and game.load_slot(3) and game.player.appearance.helmet == "Hood", "restore worn helmet from older save")
	check(game.unequip(game.item_at_slot("head")) and game.player.appearance.helmet == "", "remove hood and restore hairstyle")
	game.player.city = 1
	game.player.cityReputation["1"] = 600
	check("farmer_hat" not in game.stock("tailor") and "spangenhelm" in game.stock("smith"), "helmet sale cities")
	var helm := "bandit_leader_spangenhelm"
	check(helm in game.stock("smith") and game.data.items[helm].defense == 4 and game.data.items[helm].price == 900, "leader helm sheet values and availability")
	game.player.items.append({"type":"nasal_helmet", "slot":"head", "quantity":1, "durability":32})
	check(game.save_slot(3) == OK and game.load_slot(3), "old nasal helmet save still loads")
	check(game.item_at_slot("head").type == helm and game.item_at_slot("head").durability == 32 and game.player.appearance.helmet == "BanditLeaderSpangenhelm", "worn helmet migration preserves condition")
	check("great_helm" not in game.stock("smith"), "no new stock for helmets without sheet IDs")
	game.player = saved
	game.log_entries.assign(log_copy)


func test_mage_gear() -> void:
	var saved: Dictionary = game.player.duplicate(true)
	var log_copy: Array = game.log_entries.duplicate()
	game.player.city = 1
	game.player.cityReputation["1"] = 600
	check("outdated_mage_outfit" in game.stock("tailor") and "blue_mage_gloves" not in game.stock("tailor"), "mage outfit sale cities")
	game.player.city = 9
	game.player.cityReputation["9"] = 600
	game.player.gold = 63200
	game.player.attributes.str = 10
	game.player.attributes["for"] = 20
	game.player.attributes["int"] = 5
	var base_magic: float = game.stats().magicAttack
	for id in ["OutdatedMageOutfit", "BlueMageTunic"]:
		var item: Dictionary = game.data.items[game.armor_types[id]]
		check(item.image == game.ARMOR_ICONS + id + ".png" and game.texture(item.image).get_size() == Vector2(32, 32), "mage inventory icon " + id)
		for frame in range(1, 9):
			check(game.texture("resource/Sprites/Armor/%s/%d.png" % [id, frame]) != null, "mage frame " + id)
	for type in ["outdated_mage_outfit", "blue_mage_tunic", "blue_mage_hat", "blue_mage_gloves"]:
		check(game.buy("tailor", type), "mage purchase " + type)
		var piece: Dictionary = game.player.items.back()
		game.player.attributes["int"] = 11 if type == "outdated_mage_outfit" else 19
		check(not game.equip(piece), "mage intelligence requirement " + type)
		game.player.attributes["int"] += 1
		check(game.equip(piece), "wear mage gear " + type)
		if type == "outdated_mage_outfit":
			check(game.player.appearance.armor == "OutdatedMageOutfit" and game.stats().magicAttack == base_magic + 6 + 1.75, "old robe and intelligence")
	check(game.player.gold == 0 and game.player.appearance.armor == "BlueMageTunic" and game.player.appearance.helmet == "BlueMageHat", "blue mage set and prices")
	check(game.item_at_slot("hands").type == "blue_mage_gloves" and game.stats().magicAttack == base_magic + 20 + 3.75, "blue mage bonuses and intelligence")
	check(game.stats().mp == 120 and game.stats().mpRegen == 1 and game.stats().runSpCost == 12, "mage MP bonuses and neutral running")
	var original: Dictionary = game.data.items.blue_mage_tunic.duplicate(true)
	var csv := "ID,종류,효과\nBlueMageTunic,경갑옷,\"방어력 +21,\n마법 방어력 +19,\n마법 공격력 +5\""
	game.sync_inventory_gear(adventure.sheet._parse_table(csv).items)
	var tunic: Dictionary = game.data.items.blue_mage_tunic
	check(tunic.defense == 21 and tunic.magicDefense == 19 and game.stats().magicAttack == base_magic + 15 + 3.75, "live mage effects")
	check(game.stats().mp == 100 and game.stats().mpRegen == 0, "removed mage effects do not linger")
	game.sync_inventory_gear({"BlueMageTunic": {"kind":"경갑옷", "label":"", "trade":{}, "effect":"MP +20, MP 재생 +5"}})
	check(game.stats().mp == 120 and game.stats().mpRegen == 3, "equipment MP regeneration cap")
	game.data.items.blue_mage_tunic = original
	game.player.mp = 120
	check(game.unequip(game.item_at_slot("body")) and game.player.mp == 100 and game.stats().mpRegen == 0, "unequipping clamps current MP")
	game.player = saved
	game.log_entries.assign(log_copy)


func test_inventory_gear() -> void:
	test_mage_gear()
	var saved: Dictionary = game.player.duplicate(true)
	var counts := {"신발": 0, "장갑": 0, "목걸이": 0, "반지": 0}
	for item: Dictionary in game.data.items.values():
		var kind: String = item.get("equipmentClass", "")
		if not counts.has(kind) or not item.has("inventoryId"):
			continue
		counts[kind] += 1
		var path := "resource/Sprites/Inventory/%s/%s.png" % [game.INVENTORY_GEAR[kind], item.inventoryId]
		var art: Texture2D = game.texture(path)
		check(item.image == path and art != null and art.get_size() == Vector2(32, 32), path)
	check(counts == {"신발": 6, "장갑": 8, "목걸이": 4, "반지": 4}, "packaged gear IDs")
	check(game.data.items.death_knight_greave.inventoryId == "DeathKnightGreave"
		and game.data.items.death_knight_gauntlet.inventoryId == "DeathKnightGauntlet", "distinct death knight hand and foot icons")
	for type in ["death_knight_armor", "death_knight_greave", "death_knight_gauntlet"]:
		var piece: Dictionary = game.data.items[type]
		var body: bool = type == "death_knight_armor"
		var strength := 36 if body else 30
		var agility := 18 if body else 16
		check(piece.grade == "B" and piece.price == (180000 if body else 156000)
			and piece.defense == (80 if body else 30) and piece.magicDefense == (62 if body else 26),
			"death knight equipment sheet " + type)
		check(game.meets_requirements(piece, {"str":strength, "agi":agility})
			and not game.meets_requirements(piece, {"str":strength - 1, "agi":agility})
			and not game.meets_requirements(piece, {"str":strength, "agi":agility - 1}),
			"death knight equipment requirements " + type)
	# Dedicated inventory art is independent of wearable animation frames.
	for type in ["shirt", "peasant_tunic", "carpenter_tunic", "merchant_tunic", "black_leather_vest", "gambeson",
			"bandit_leather_armor", "hunter_gambeson", "bandit_gambeson", "death_knight_armor"]:
		var gear: Dictionary = game.data.items[type]
		var id := str(gear.englishName).replace(" ", "")
		check(gear.slots == ["body"], "body item " + id)
		if id != "BlackLeatherVest":
			check(game.armor_types[id] == type and gear.name == adventure.sheet.armor[id], "wearable armor " + id)
		var icon: Texture2D = game.texture(gear.image)
		check(gear.image == game.ARMOR_ICONS + id + ".png" and not gear.has("armorIconRegion")
			and icon != null and icon.get_size() == Vector2(32, 32), "dedicated inventory icon " + id)
	check("footman_boots" in game.stock("smith") and "hunter_gloves" not in game.stock("tailor"), "city 2 gear")
	game.player.city = 9
	game.player.cityReputation["9"] = 600
	check("footman_boots" not in game.stock("smith") and "hunter_gloves" in game.stock("tailor")
		and "blue_mage_gloves" in game.stock("tailor"), "gear sale city and ID filters")
	for id in ["ChainMail", "Brigandine", "PlateArmor", "RedBrigandine"]:
		var type: String = game.armor_types[id]
		var armor: Dictionary = game.data.items[type]
		check(armor.name == adventure.sheet.armor[id] and armor.slots == ["body"], "heavy armor mapping " + id)
		check(armor.image == game.ARMOR_ICONS + id + ".png" and not armor.has("armorIconRegion")
			and game.texture(armor.image).get_size() == Vector2(32, 32), "dedicated icon " + id)
		check((type in game.stock("smith")) == (id in ["Brigandine", "PlateArmor"]), "city 9 smith " + id)
		check(game.add_item(type), "add heavy armor " + id)
		var piece: Dictionary = game.player.items.back()
		game.player.attributes.str = 26
		game.player.attributes.agi = {"ChainMail":7, "RedBrigandine":13, "PlateArmor":13}.get(id, 11)
		check(not game.equip(piece), "armor agility requirement " + id)
		game.player.attributes.agi += 1
		check(game.equip(piece) and game.player.appearance.armor == id, "wear armor " + id)
	game.player.city = 13
	game.player.cityReputation["13"] = 600
	var stock: Array = game.stock("smith")
	check("chain_mail" in stock and "brigandine" not in stock and "plate_armor" not in stock, "city 13 armor restrictions")
	var plate: Dictionary = game.data.items.plate_armor.duplicate(true)
	var update := "ID,종류,착용 조건,효과,가격\nPlateArmor,중갑옷,근력 26,\"방어력 +30, 마법 방어력 +6\",8500"
	game.sync_inventory_gear(adventure.sheet._parse_table(update).items)
	var refreshed: Dictionary = game.data.items.plate_armor
	check(refreshed.price == 8500 and refreshed.defense == 30 and refreshed.magicDefense == 6
		and refreshed.requirement == "근력 26", "live plate armor changes")
	game.data.items.plate_armor = plate
	game.player = saved.duplicate(true)
	var defense: int = game.stats().defense
	for type in ["footman_boots", "footman_gloves", "jade_necklace", "copper_ring", "gold_ring"]:
		check(game.add_item(type), "add gear " + type)
		var piece: Dictionary = game.player.items.back()
		if type.begins_with("footman_"):
			game.player.attributes.str = 9
			game.player.attributes.agi = 6
			check(not game.equip(piece), type + " requires strength")
			game.player.attributes.str = 10
			game.player.attributes.agi = 5
			check(not game.equip(piece), type + " requires agility")
			game.player.attributes.agi = 6
		check(game.equip(piece), "equip " + type)
	check(game.item_at_slot("ring1").type == "copper_ring" and game.item_at_slot("ring2").type == "gold_ring", "independent ring slots")
	check(game.stats().defense == defense + 8 and game.player.appearance == saved.appearance, "gear changes defense only")
	var original: Dictionary = game.data.items.greave.duplicate(true)
	var csv := "ID,종류,착용 조건,효과,가격\nGreave,신발,근력 20,\"방어력 +12\n마법 방어력 +6\",8300"
	game.sync_inventory_gear(adventure.sheet._parse_table(csv).items)
	var greave: Dictionary = game.data.items.greave
	check(greave.defense == 12 and greave.magicDefense == 6 and greave.price == 8300 and greave.requirement == "근력 20", "live gear data and multiline effects")
	game.data.items.greave = original
	game.player = saved


func test_thrust_geometry() -> void:
	const Weapon = preload("res://scripts/field_weapon.gd")
	const Thrust = Weapon.Thrust
	var carry := Weapon.SpearCarry.new()
	for direction: int in [-1, 1]:
		var pivot := Vector2(180, 120)
		var aim := Vector2.RIGHT * direction
		var level := Weapon.pose(pivot, aim, direction, -1.0, false, false, true, 0, true)
		for sample in [[false, false, 4], [true, false, 8], [true, true, 20]]:
			carry.advance(0.5, -1, false, 0, sample[0], sample[1])
			var pose := carry.pose(level, pivot, direction)
			var axis := Vector2.UP.rotated(deg_to_rad(sample[2] * direction))
			check((-pose.y).normalized().is_equal_approx(axis) and pose.origin == pivot + Vector2(18 * direction, -10), "carry angle and grip")
		carry.begin()
		carry.advance(0.0525, Thrust.START / 2, false, 0, false, false)
		check(is_equal_approx(carry.upright, 0.5), "lower the shaft during windup")
		carry.advance(0.0525, Thrust.START, false, 0, false, false)
		check(carry.pose(level, pivot, direction) == level, "carry does not affect the active thrust")
		carry.advance(0.30, -1, true, 0, false, false)
		carry.begin()
		carry.advance(0.04, 0.08, true, 0, false, false)
		check(carry.upright == 0, "no vertical flicker on repeated thrusts")
		carry.advance(0.13, -1, false, 0, false, false)
		check(is_equal_approx(carry.upright, 0.5), "raise through the midpoint")
		carry.begin()
		carry.advance(0.0, 0.0, false, 0, false, false)
		check(is_equal_approx(carry.upright, 0.5), "new input can interrupt the rise smoothly")
		carry.advance(0.26, -1, false, 0, false, false)
		check(carry.upright == 1.0, "back to carry after release")
	check(is_equal_approx(Thrust.DURATION, 0.460), "spear returns in 460 ms")
	for sample in [[-1, 8], [0, 8], [105, 4], [160, 20], [255, 20], [460, 8]]:
		var phase: float = sample[0] / 460.0
		check(is_equal_approx(Thrust.reach(phase), float(sample[1])), "spear grip at %s ms" % sample[0])
	check(Thrust.trail_length(0.0) == 0 and Thrust.trail_length(Thrust.END) == 53, "trail grows only on extension")
	check(Thrust.trail_length(Thrust.RELEASE) > 0 and Thrust.trail_length(275.0 / 460) == 0, "trail fades after hold")
	for degrees in range(0, 360, 45):
		var aim := Vector2.from_angle(deg_to_rad(degrees))
		var facing := 1 if aim.x >= 0 else -1
		var center := Vector2(120, 80)
		var poses := Weapon.sweep_poses(0, 1, center, center, aim, facing, false, true, 0, true)
		check(poses.front().origin.is_equal_approx(center + aim * 8), "thrust starts from retracted hand")
		check(poses.back().origin.is_equal_approx(center + aim * 40), "full reach even on slow frames")
		for pose in poses:
			check((-pose.y).normalized().is_equal_approx(aim), "spear does not rotate during extension")
		for span in [[0.0, Thrust.START], [Thrust.END, 1.0]]:
			check(Weapon.sweep_poses(span[0], span[1], center, center, aim, facing, false, true, 0, true).is_empty(), "no hit during windup, hold or return")


func test_held_weapons(sheet: Node) -> void:
	const Weapon := preload("res://scripts/field_weapon.gd")
	var mirrored := 0
	for id: String in sheet.weapons:
		var sprite: Dictionary = sheet.weapons[id]
		var item: Dictionary = game.data.items[game.weapon_types[id]]
		var art: Texture2D = game.texture(item.image)
		if sprite.family == "projectile":
			check(id == "Arrow" and item.category == "ammo" and not item.melee and item.slots == ["right"], "projectile stays offhand ammo")
			check(art == adventure.Expedition.FieldActionFx.ARROW and art.resource_path.ends_with("/Weapons/projectile/Arrow.png"), "inventory and field share arrow artwork")
			continue
		var rect := Weapon.held_rect(art, sprite)
		var origin := Weapon.image_origin(art, sprite)
		if not item.melee:
			check(rect == Rect2(origin, art.get_size()), "unchanged ranged sprite " + id)
			continue
		mirrored += 1
		var grip_column := floori(art.get_width() / 2.0)
		check(rect.size.x == -art.get_width() and rect.size.y == art.get_height(), "mirrored melee artwork " + id)
		check(rect.position.x + art.get_width() - 1 - grip_column == 0 and rect.position.y == origin.y, "fixed grip " + id)
		var changed := sprite.duplicate()
		changed.y += 2
		check(Weapon.held_rect(art, changed).position == rect.position + Vector2.UP * 2, "live grip update " + id)
		check(Weapon.held_rect(art, sprite) == rect, "no accumulated mirror or offset " + id)
	check(mirrored == 51, "all packaged melee weapons")
	for family in ["one_shield", "crossbow"]:
		var art: Texture2D = game.texture("resource/Sprites/Weapons/one_shield/RoundShield.png")
		var sprite := {"family": family, "y": 3}
		check(Weapon.held_rect(art, sprite) == Rect2(Weapon.image_origin(art, sprite), art.get_size()), "unchanged " + family)


func test_shields(sheet: Node) -> void:
	var saved: Dictionary = game.player.duplicate(true)
	var defense: int = game.stats().defense
	var primary: Dictionary = game.item_at_slot("left")
	var expected := {"RoundShield":[4, 300, 0], "Buckler":[5, 1400, 0], "KiteShield":[8, 4800, 10], "HeaterShield":[12, 12000, 15]}
	game.player.cityReputation["1"] = 600
	for id: String in expected:
		var type: String = game.weapon_types[id]
		var item: Dictionary = game.data.items[type]
		var stats: Array = expected[id]
		check(type in game.stock("smith") and item.price == stats[1], "smith shield " + id)
		check(item.slots == ["right"] and item.shield and not item.melee, "offhand only " + id)
		check(game.add_item(type), "add " + id)
		var piece: Dictionary = game.player.items.back()
		if stats[2] > 0:
			game.player.attributes.str = stats[2] - 1
			check(not game.equip(piece), "minimum strength " + id)
		game.player.attributes.str = maxi(1, stats[2])
		check(game.equip(piece) and piece.slot == "right" and game.item_at_slot("left") == primary, "equip " + id)
		check(game.stats().defense == defense + stats[0] and game.attack_weapon("right").is_empty(), "passive defense " + id)
		var sprite: Dictionary = adventure.AdventurerPreview.offhand_sprite(type)
		check(sprite.path == "Weapons/one_shield/" + id and game.texture(item.image) != null, "held shield " + id)
	game.player.city = 9
	game.player.cityReputation["9"] = 600
	check("shield" in game.stock("smith") and "kite_shield" not in game.stock("smith"), "shield city exclusions")
	var csv := "ID,종류,착용 조건,효과,가격\nKiteShield,방패,근력 13,방어력 +11,5000"
	var trade: Dictionary = sheet._parse_table(csv).items.KiteShield.trade
	check(trade.defense == 11 and trade.requirement == "근력 13" and trade.price == 5000, "shield sheet overrides")
	game.player = saved


func test_swords_axes_and_bows(sheet: Node) -> void:
	var saved: Dictionary = game.player.duplicate(true)
	var expected := {"BanditCurvedSword": [8, 11, 3], "Broadsword": [8, 12, 3],
		"LangesMesser": [9, 17, 4], "Falchion": [9, 19, 4]}
	for id: String in expected:
		var sprite: Dictionary = sheet.weapons[id]
		var item: Dictionary = game.data.items[game.weapon_types[id]]
		check(sprite.family == "one_sword" and sprite.y == expected[id][0] and sprite.equip_type == 0, "one-handed grip " + id)
		check(item.image == "resource/Sprites/Weapons/one_sword/" + id + ".png" and item.melee, "bag sword artwork " + id)
		check(item.attack == expected[id][1] and item.spCost == expected[id][2] and is_equal_approx(item.attackInterval, 0.42), "sword stats " + id)
	for city in range(1, 15):
		game.player.city = city
		game.player.cityReputation[str(city)] = 600
		var stock: Array = game.stock("smith")
		check("bandit_curved_sword" not in stock and ("broadsword" in stock) == (city not in [8, 11])
			and ("langes_messer" in stock) == (city == 11) and ("falchion" in stock) == (city not in [9, 11]), "sword sales in city " + str(city))
		check("bandit_axe" not in stock and ("bearded_axe" in stock) == (city in [12, 13, 14])
			and ("footman_axe" in stock) == (city not in [9, 11]), "axe sales in city " + str(city))
		check(("logging_axe" in stock) == (city in [3, 6]) and "bandit_longaxe" not in stock
			and ("militia_longaxe" in stock) == (city not in [8, 9])
			and ("footman_longaxe" in stock) == (city not in [8, 9]), "longaxe sales in city " + str(city))
		check("longbow" in stock and ("militia_bow" in stock) == (city not in [9, 11])
			and ("hunting_bow" in stock) == (city in [2, 3, 6])
			and ("eastern_composite_bow" in stock) == (city in [4, 8])
			and ("sniper_longbow" in stock) == (city not in [9, 11]), "bow sales in city " + str(city))
	game.player.city = 4
	game.player.gold = 26000
	for row in [["EasternCompositeBow", 14, 24, 44, 9, 1.6, 220], ["SniperLongbow", 16, 28, 56, 14, 2.0, 180]]:
		var id: String = row[0]
		var type: String = game.weapon_types[id]
		var info: Dictionary = game.data.items[type]
		check(info.grade == "D" and info.price == 13000 and info.attack == row[3] and info.spCost == row[4]
			and is_equal_approx(info.attackInterval, row[5]) and info.maxDurability == row[6], "D bow stats " + id)
		game.player.cityReputation["4"] = 500
		check(type not in game.stock("smith"), "D bow reputation lock " + id)
		game.player.cityReputation["4"] = 501
		check(game.buy("smith", type), "D bow purchase " + id)
		var bow: Dictionary = game.player.items.back()
		game.player.attributes.str = row[1]
		game.player.attributes.agi = row[2] - 1
		check(not game.equip(bow), "D bow agility requirement " + id)
		game.player.attributes.agi = row[2]
		game.player.attributes.str -= 1
		check(not game.equip(bow), "D bow strength requirement " + id)
		game.player.attributes.str += 1
		check(game.equip(bow) and game.item_at_slot("left").type == type, "D bow equip " + id)
	check(game.player.gold == 0 and is_equal_approx(game.data.items.longbow.attackInterval, 2.0), "bow prices and longbow interval")
	var csv := "ID,종류,착용 조건,효과\nFalchion,한손검,근력 18,\"공격력 +21, SP소모 +5\""
	var trade: Dictionary = sheet._parse_table(csv).items.Falchion.trade
	check(trade.attack == 21 and trade.spCost == 5 and trade.requirement == "근력 18", "live sword stats")
	game.player = saved


func check_trade_layout(popup: PopupPanel, shop: String) -> void:
	check_fixed_popup(popup, Vector2i(1410, 873), game.data.merchants[shop])
	check(popup.find_children("*", "OptionButton", true, false).is_empty(), "no location switcher in " + shop)
	var grids := popup.find_children("*", "Control", true, false).filter(func(c): return c.has_signal("item_moved"))
	check(grids.size() == 2, "stock and bag in " + shop)
	var buttons := popup.find_children("*", "Button", true, false)
	var labels := popup.find_children("*", "Label", true, false)
	check(not buttons.any(func(b): return b.text == "제작") and not labels.any(func(l): return l.text.begins_with("판매 품목") or l.text.ends_with("실링")), "no legacy trade headers " + shop)
	var rumors := buttons.filter(func(b): return b.text == "최근 소문")
	check(rumors.size() == (1 if shop == "market" else 0), "only the market offers rumors")
	if not rumors.is_empty():
		check(rumors[0].pressed.get_connections().is_empty() and rumors[0].global_position.y >= grids[0].get_global_rect().end.y, "rumors is an inactive action below market stock")
	check(grids[0].global_position.y == grids[1].global_position.y, "aligned stock and bag " + shop)
	var footer: HBoxContainer = grids[1].get_parent().get_child(1)
	check(footer.global_position.y >= grids[1].get_global_rect().end.y and footer.get_child(0).text == "무게 : %.1f/%.1fkg" % [game.carried_weight_kg(), game.stats().capacityKg], "weight below slots " + shop)
	check(footer.get_child(2).text == "소지금 : %d" % game.player.gold and footer.get_child(3).texture == preload("res://resource/UI/silver_coin.png"), "balance with silver coin " + shop)
	for grid in grids:
		check(grid.get_index() == 0, "slots begin at top " + shop)
		check(grid.merchant == shop and grid.size == Vector2(621, 621), "inventory geometry in " + shop)
		check(grid._cell_at(Vector2(74,74)) == Vector2i.ZERO and grid._cell_at(Vector2(77,10)).x < 0 and grid._cell_at(Vector2(78,0)).x == 1, "75px slots with 3px gaps in " + shop)


func test_market_popup() -> void:
	game.player.city = 1
	game.player.gold = 300
	game.player.marketStock["1"].apple = 2
	adventure._open_shop("market")
	await process_frame
	var popup: PopupPanel = adventure.screen.find_children("*", "PopupPanel", true, false)[0]
	var size_before := popup.size
	var grid: Control = popup.find_children("*", "Control", true, false).filter(func(c): return c.has_signal("item_moved") and c.layout == 2)[0]
	var item: Dictionary = grid._item_at(Vector2i.ZERO)
	check(item.type == "apple" and item.quantity == 2, "market slot displays city stock")
	check_trade_layout(popup, "market")
	check(not popup.find_children("*", "Button", true, false).any(func(b): return b.text == "제작"), "market omits crafting")
	grid.card.describe(item, "market", true)
	check(grid.card.kind == "과일" and grid.card.maximum == 0 and grid.card.caption == "구매가" and grid.card.market_count == "재고 2개", "market item details")
	check(grid.card.price == str(game.market_unit_price("apple", true)) and grid.card.market_detail == "(기본 가격 : 12)", "purchase quote with base unit price")
	grid._clear_hover()
	grid.item_selected.emit(item)
	await process_frame
	await process_frame
	var order := popup.get_node("ItemActions")
	var shade: ColorRect = order.get_meta("scrim")
	check(shade.color == Color(0, 0, 0, 0.75) and shade.size == Vector2(popup.size), "purchase dim covers the market")
	await click_window(Vector2(popup.position) + Vector2(45, 75))
	await click_window(Vector2(24, 150))
	check(adventure._top_modal() == order, "clicks on either dim keep the purchase open")
	var cancel := InputEventKey.new()
	cancel.keycode = KEY_ESCAPE
	cancel.pressed = true
	order.window_input.emit(cancel)
	await process_frame
	await process_frame
	check(adventure._top_modal() == popup and not is_instance_valid(shade), "Escape closes only the purchase and removes its dim")
	check(game.market_count("apple") == 2 and game.player.gold == 300, "cancel leaves money and stock unchanged")
	grid.item_selected.emit(item)
	await process_frame
	await process_frame
	order = popup.get_node("ItemActions")
	shade = order.get_meta("scrim")
	var slider: HSlider = order.find_children("*", "HSlider", true, false)[0]
	check(slider.max_value == 2 and slider.value == 1, "market order starts at one and caps by available stock")
	slider.value = 2
	var cost: int = game.market_totals(item, true)[1]
	check(order.find_children("*", "Label", true, false).any(func(l): return l.text == "2개  /  합계 %d 실링" % cost), "quantity slider displays progressive total")
	order.find_children("*", "Button", true, false).filter(func(b): return b.text == "구매")[0].pressed.emit()
	await process_frame
	await process_frame
	check(game.market_count("apple") == 0 and game.player.gold == 300 - cost and popup.size == size_before, "market settles visible quote without resizing")
	check(adventure.world_gold.text == str(300 - cost), "market updates world money")
	check(not is_instance_valid(shade), "purchase removes the dim on settlement")
	var bag: Control = popup.find_children("*", "Control", true, false).filter(func(c): return c.has_signal("item_moved") and c.layout == 0)[0]
	var apples: Dictionary = game.player.items.filter(func(i): return i.type == "apple")[0]
	bag.card.describe(apples, "market", false)
	check(bag.card.caption == "판매가" and bag.card.market_count == "보유 2개" and bag.card.price == "32" and bag.card.market_detail == "(기본 가격 : 12)", "sale quote with base unit price")
	for example in [[apples, "inn"], [{"type": "bread"}, "market"], [apples, ""]]:
		bag.card.describe(example[0], example[1], false)
		check(bag.card.market_detail.is_empty(), "base price limited to market goods at market")
	bag._clear_hover()
	await click_window(Vector2(24, 150))
	check(adventure._top_modal() == null, "market still closes on its own backdrop")
	for shop in ["tailor", "merchant", "bookstore"]:
		adventure._open_shop(shop)
		await process_frame
		await process_frame
		popup = adventure._top_modal()
		check_trade_layout(popup, shop)
		popup.hide()
		await process_frame


func test_city_markets() -> void:
	var saved: Dictionary = game.player
	game.start(adventure.identity.duplicate(true), 1)
	# Expected counts are base supplies, new A goods and new B goods.
	var counts := [
		[9,3,0], [10,1,0], [6,2,2], [6,0,1], [9,2,1], [7,2,0], [6,0,1],
		[4,3,0], [5,0,1], [6,2,0], [7,2,2], [3,1,1], [8,0,1], [4,0,1],
	]
	for city in range(1, 15):
		game.player.city = city
		for deferred in ["platinum", "platinum_ore", "crimsonite"]:
			check(not game.is_trade_good(deferred) and not game.buy("market", deferred), "deferred market item " + deferred)
		var inn: Array = game.stock("inn")
		check("bread" in inn and "beer" in inn and "water" in inn and "honey" not in inn, "common inn food and drink")
		check(("milk" in inn) == (city in [7, 11]) and ("apple_cider" in inn) == (city == 3) and ("grape_wine" in inn) == (city == 7), "local inn drinks by city")
		var tiers: Array = counts[city - 1]
		var imports: Array = game.player.marketImports[str(city)]
		check(imports.size() in range(4, 7), "four to six imports per market")
		for item in imports:
			var info: Dictionary = game.data.items[item]
			check(not game._city_sells(info, city) and game.market_count(item) in range(1, 41), "1 to 40 imported units of " + item)
			check(game.data.map.cities.any(func(t): return game._city_sells(info, int(t.id)) and not info.get("marketReputation", {}).has(str(int(t.id)))), "ordinary supply at origin " + item)
		var previous := []
		var previous_shops := {}
		for value in [0, 200, 201, 500, 501, 999, 1000, 1001, 1999, 2000, 2001, 5000, 5001, 99999]:
			game.player.cityReputation[str(city)] = value
			for shop in ["smith", "tailor", "merchant", "bookstore", "inn"]:
				var goods: Array = game.stock(shop)
				for item in previous_shops.get(shop, []):
					check(item in goods, "city %d %s retains %s at reputation %d" % [city, shop, item, value])
				previous_shops[shop] = goods
			check(game.stock("inn") == inn, "basic inn food remains available at every reputation level")
			var stock: Array = game.stock("market")
			for drink in ["milk", "water", "beer", "apple_cider", "grape_wine"]:
				check(drink not in stock and not game.is_trade_good(drink), "inn drinks stay out of markets")
			var expected: int = tiers[0] + (tiers[1] if value >= 1000 else 0) + (tiers[2] if value >= 2000 else 0)
			check(stock.size() == expected + imports.size() and imports.all(func(t): return t in stock.slice(expected)), "city %d local goods then imports at %d" % [city, value])
			for item in previous:
				check(item in stock, "market stock persists with reputation " + item)
			previous = stock
	game.player.gold = 1000000
	game.player.city = 4
	game.player.cityReputation["4"] = 0
	check(game.buy("market", "olive_oil"), "Tyrone supplies olive oil immediately")
	game.player.city = 8
	game.player.cityReputation["8"] = 999
	check(not game.buy("market", "olive_oil"), "Elcar specialty locked before 1000")
	game.player.cityReputation["8"] = 1000
	check(game.buy("market", "olive_oil"), "Elcar specialty opens at 1000")
	game.player.city = 9
	game.player.cityReputation["9"] = 1999
	check(not game.buy("market", "mana_stone"), "Luderia B locked at 1999")
	game.player.cityReputation["9"] = 2000
	check(game.buy("market", "mana_stone"), "Luderia B opens independently of A and grade")
	game.player.city = 7
	game.player.cityReputation["7"] = 1999
	check(not game.buy("market", "emerald"), "Selden B locked below 2000")
	game.player.cityReputation["7"] = 2000
	check(game.buy("market", "emerald"), "Selden B sells emerald")
	game.player.city = 5
	game.player.cityReputation["5"] = 0
	var supplies: Array = game.stock("market")
	check("cotton" in supplies and "flax" in supplies and ("honey" in supplies) == ("honey" in game.player.marketImports["5"]) and "linen_cloth" not in supplies, "Brien updated supplies")
	game.player.cityReputation["5"] = 1000
	check("cotton_cloth" in game.stock("market") and "linen_cloth" in game.stock("market"), "Brien textile specialties")
	for type: String in game.data.items:
		var info: Dictionary = game.data.items[type]
		if info.get("saleLocation") != "시장" and type not in ["adamant_ore", "orichalcum_ore"]:
			continue
		if info.saleLocation == "시장":
			check(info.price > 0 and info.grade != "" and info.craftValue >= 0, "market values " + type)
		var texture: Texture2D = game.texture(info.image)
		check(texture != null and texture.get_size() == Vector2(32, 32), "market icon " + type)
	game.player = saved


# Keep calendar-only checks independent of randomly scheduled departures.
func _pause_dispatch() -> void:
	for city: String in game.player.marketStock:
		game.player.caravanLast[city] = 1000


func test_market_restock() -> void:
	var saved: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.start(adventure.identity.duplicate(true), 1)
	game.player.gold = 100000
	_pause_dispatch()
	var stock: Dictionary = game.player.marketStock
	var local: Dictionary = stock["1"]
	var cases := {"apple": [0, 60], "wheat": [49, 109], "rice": [50, 90], "beef": [99, 139],
		"chicken": [100, 120], "pork": [149, 150], "egg": [150, 150], "cotton": [250, 230]}
	for type in cases:
		local[type] = cases[type][0]
	var imports := {"carrot": [3, 0], "potato": [10, 5], "onion": [50, 45], "turnip": [55, 49],
		"cabbage": [80, 72], "barley": [150, 135], "rye": [200, 180]}
	game.player.marketImports["1"] = imports.keys()
	for type in imports:
		local[type] = imports[type][0]
	stock["4"].olive_oil = 20
	stock["8"].olive_oil = 20
	stock["9"].mana_stone = 20
	stock["1"].saffron = 15
	stock["2"].saffron = 151
	stock["3"].apple = 152
	game.player.cityReputation["8"] = 2000
	game.player.cityReputation["9"] = 2000
	var before := stock.duplicate(true)
	check(game.rest(30) and game.date_label() == "526년 3월 31일" and stock == before, "no automatic deliveries within March")
	check("apple" not in game.stock("market"), "sold-out goods stay hidden before delivery")
	check(game.rest(1) and game.date_label() == "526년 4월 1일", "arrive at first day of April")
	for type in cases:
		check(local[type] == cases[type][1], "monthly stock adjustment " + type)
	var deliveries: Array = game.player.activities.filter(func(entry): return entry.kind == "delivery")
	check(deliveries.any(func(entry): return entry.date == "526년 4월 1일" and "사과 60개" in entry.detail and "돼지고기 1개" in entry.detail), "deliveries report stock changes including the actual capped amount")
	check(deliveries.size() == 1 and deliveries[0].title == "정기 물자 보충", "only the current city reports regular replenishment")
	for type in imports:
		check(local[type] == imports[type][1], "imports consume ten percent rounded with a five-unit minimum " + type)
	check(stock["2"].saffron == 150 and stock["3"].apple == 151, "small surpluses shrink by one")
	check("apple" in game.stock("market"), "delivery makes a sold-out supply available")
	check(stock["4"].olive_oil == 80 and stock["8"].olive_oil == 20, "only ordinary local supplies refill, even when specialty A is unlocked")
	check(stock["9"].mana_stone == 20 and stock["1"].saffron == 15, "specialty B and unlisted goods unchanged")
	check(game.save_slot(3) == OK and game.load_slot(3) and game.market_count("apple") == 60, "loading on the first does not repeat deliveries")
	check(game.rest(1) and game.market_count("apple") == 60, "no duplicate delivery the day after")
	check(game.market_count("cotton") == 230, "loading and resting within the month do not repeat consumption")
	game.player.elapsedDays = 305 # December 31
	check(game.travel(5) and game.player.marketStock["1"].apple == 100, "travel over New Year replenishes the previous city")
	check(game.player.marketStock["1"].cotton == 214, "travel consumes the previous city's surplus")
	check(not game.player.activities.any(func(entry): return entry.date == "527년 1월 1일" and entry.kind == "delivery"), "no market news while travelling")
	game.player.elapsedDays = 336 # January 31, 527
	game.player.marketStock["5"].cotton = 0
	game.player.marketStock["1"].apple = 0
	game.player.marketStock["1"].saffron = 230
	game.player.marketStock["8"].olive_oil = 230
	check(game.rest(30) and game.player.marketStock["1"].apple == 100, "February and March deliveries in one long stay")
	for date in ["527년 2월 1일", "527년 3월 1일"]:
		check(game.player.activities.any(func(entry): return entry.date == date and entry.kind == "delivery"), "reports use calendar delivery date " + date)
	check(game.player.marketStock["1"].saffron == 201 and game.player.marketStock["8"].olive_oil == 201,
		"unlisted and specialty surpluses compound monthly, rounding to whole units")
	game.player = saved
	game.log_entries.assign(journal)


func test_caravans() -> void:
	var saved: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.start(adventure.identity.duplicate(true), 2)
	var p: Dictionary = game.player
	# Advancing across month boundaries must match single-day simulation.
	game.player = p.duplicate(true)
	game._advance_days(65)
	var batch: Dictionary = game.player
	game.player = p.duplicate(true)
	for day in 65:
		game._advance_days(1)
	check(game.player == batch, "multi-month trade, RNG, stock and notices match daily progression")
	game.player = p
	# Only Arvel can supply either shortage. All other markets are at the target.
	for city: String in p.marketStock:
		p.marketImports[city] = []
		for type in p.marketStock[city]:
			p.marketStock[city][type] = 80
	p.marketStock["2"].potato = 170
	p.marketStock["2"].onion = 125
	p.marketStock["4"].potato = 25
	p.marketStock["4"].onion = 32
	p.elapsedDays = 3
	p.caravanRng = 24
	var trade = game.CaravanTrade.new(game)
	for source in [80, 200, 201, 9999]:
		var cost := 0
		var revenue := 0
		for offset in 5:
			cost += game.price_at_stock("potato", source, true, offset)
			revenue += game.price_at_stock("potato", 0, false, offset)
		check(trade._profit("potato", source, 0, 5) == float(revenue - cost) / cost,
			"caravan lot prices match individual quotes at source stock %d" % source)
	check(is_equal_approx(trade._profit("potato", 170, 25, 15), 134.0 / 135.0), "caravan evaluates the whole order")
	check(trade._offers("2", "4", 4, {"potato":51, "onion":48}).is_empty(), "incoming loads reserve destination space")
	check("olive_oil" in game.regular_supplies["4"] and "olive_oil" not in game.regular_supplies["8"], "specialties cannot be exported")
	check(not game._city_sells({"saleCity":"2,-4"}, 4, true), "explicit bans override imports")
	var gold: int = p.gold
	var bag: Array = p.items.duplicate(true)
	game._advance_days(1)
	check(p.caravans.size() == 1 and p.caravans[0].cargo == {"potato":15, "onion":10}, "one weighted multi-item load")
	check(p.marketStock["2"].potato == 155 and p.marketStock["2"].onion == 115 and p.marketStock["4"].potato == 25, "departure removes cargo only at source")
	check(p.activities.front().title == "티론행 상단 출발" and "3월 9일 도착 예정" in p.activities.front().detail, "departure shows route ETA")
	check(game.save_slot(3) == OK and game.load_slot(3) and game.player.caravans == p.caravans, "in-flight cargo survives reload")
	check(game.travel(4) and game.player.caravans.is_empty(), "arrives on same day as travelling player with no early repeat departure")
	check(game.market_count("potato") == 40 and game.market_count("onion") == 42, "full cargo added at destination")
	check(game.player.activities[1].title == "아르벨 상단 도착" and game.player.activities[1].date == "526년 3월 9일", "local arrival news on travel day")
	check(game.player.gold == gold and game.player.items == bag, "NPC trade never uses player assets")
	check(game.load_slot(3), "restore departure day")
	game._advance_days(3)
	check(game.player.marketStock["4"].potato == 25, "no early delivery")
	game.player.marketStock["4"].potato = 96
	game._advance_days(1)
	check(game.player.marketStock["4"].potato == 111 and game.player.activities == p.activities, "distant arrivals silently deliver fixed cargo after stock changes")
	check(game.save_slot(3) == OK and game.load_slot(3) and game.player.caravans.is_empty(), "settled shipment cannot arrive twice")
	# A sold-out import can return by caravan. On the first, consume before unloading.
	_pause_dispatch()
	game.player.city = 1
	game.player.elapsedDays = 30
	game.player.marketImports["1"] = ["potato", "onion"]
	game.player.marketStock["1"].potato = 0
	game.player.marketStock["1"].onion = 100
	game.player.caravans.append({"origin":"2", "destination":"1", "departed":20, "due":31, "cargo":{"potato":15, "onion":10}})
	check("potato" not in game.stock("market"), "sold-out import hidden in transit")
	game._advance_days(1)
	check(game.market_count("potato") == 15 and "potato" in game.stock("market") and game.market_count("onion") == 100, "consume before first-day arrivals, restore import listing")
	for key in ["caravans", "caravanLast", "caravanRng"]:
		game.player.erase(key)
	check(game.save_slot(3) == OK and game.load_slot(3) and game.player.caravans.is_empty() and game.player.marketStock["1"].potato == 15, "legacy save gains empty routes without changing stock")
	game.player = saved
	game.log_entries.assign(journal)


func test_market_trades() -> void:
	var saved: Dictionary = game.player
	game.start(adventure.identity.duplicate(true), 8)
	game.player.gold = 100000
	_pause_dispatch()
	var imports: Dictionary = game.player.marketImports.duplicate(true)
	var imported: String = imports["8"][0]
	var count: int = game.market_count(imported)
	game.player.attributes.str = 1000 # Imported stacks can weigh more than a fresh character can carry.
	check(game.trade_market({"type": imported}, true, count) > 0 and imported not in game.stock("market"), "import can be bought until sold out")
	check(game.save_slot(3) == OK and game.load_slot(3) and imports == game.player.marketImports, "save preserves all import selections")
	check(game.rest(30) and game.rest(1) and game.market_count(imported) == 0 and imported not in game.stock("market"), "no monthly refill for sold-out import")
	check(game.sell("market", game.player.items.back()) and game.market_count(imported) == count and imported in game.stock("market"), "resale returns imported goods to display")
	var original: Dictionary = game.player.marketStock.duplicate(true)
	game.player.erase("marketImports")
	check(game.save_slot(3) == OK and game.load_slot(3) and game.player.marketStock == original, "old saves gain listings without changing quantities")
	game.start(adventure.identity.duplicate(true), 8)
	var stock: Dictionary = game.player.marketStock
	check(stock.size() == 14 and stock["8"].saffron >= 100 and stock["8"].saffron <= 200, "campaign rolls local supply")
	check(stock["1"].saffron >= 1 and stock["1"].saffron <= 20, "remote demand stock")
	stock["8"].saffron = 150
	stock["1"].saffron = 10
	game.player.cityReputation["8"] = 1000
	var bread := {"type": "bread", "quantity": 1}
	check(not game.is_trade_good("bread") and game.market_unit_price("bread", false) == 0, "inn goods have no market quote")
	check(game.sale_price("market", bread) == 24 and game.sale_price("inn", bread) == 36, "inn goods retain ordinary resale rates")
	check(game.sale_price("inn", {"type": "saffron"}) == 40, "market goods use ordinary resale rates outside the market")
	var offer := {"type":"saffron"}
	var old_items: Array = game.player.items
	var old_str: int = game.player.attributes.str
	game.player.attributes.str = 5
	game.player.items = [{"type":"arrow", "quantity":995, "x":0, "y":0}]
	game.player.gold = 10000
	check(game.market_totals(offer, true).size() == 5, "market slider capped by remaining weight")
	check(game.trade_market(offer, true, 6) == 0 and game.market_count("saffron") == 150 and game.player.gold == 10000, "overweight order leaves gold and stock unchanged")
	check(game.trade_market(offer, true, 5) > 0 and game.carried_weight_kg() == 100.0, "order can reach exact capacity")
	check(game.sell("market", game.player.items.back()) and game.market_count("saffron") == 150, "sales allowed at capacity")
	game.player.items = old_items
	game.player.attributes.str = old_str
	game.player.gold = 797
	check(game.market_totals(offer, true).size() == 9, "slider capped by money")
	check(game.trade_market(offer, true, 10) == 0 and game.market_count("saffron") == 150 and game.player.gold == 797, "unaffordable order is atomic")
	game.player.gold = 798
	check(game.trade_market(offer, true, 10) == 798 and game.player.gold == 0 and game.quantity("saffron") == 10, "per-unit progressive cost")
	check(game.market_count("saffron") == 140, "buy reduces stock")
	var stack: Dictionary = game.player.items.back()
	check(game.sale_price("market", stack) == 798, "local resale quote equals purchase cost")
	check(game.sell("market", stack) and game.player.gold == 798 and game.market_count("saffron") == 150, "bulk resale restores cash and stock")
	var paid: int = game.trade_market(offer, true, 10)
	stack = game.player.items.back()
	check(game.trade_market(stack, false, 3) == 242 and game.sell("market", stack), "split resale at successive stock levels")
	check(game.player.gold == paid and game.market_count("saffron") == 150, "split resale restores cash and stock")
	check(game.trade_market(offer, true, 10) == 798, "repeat trades do not create profit")
	stack = game.player.items.back()
	game.player.city = 1
	check(game.market_unit_price("saffron", false) == 214, "full market price at ten in stock")
	check(game.market_totals(stack, false)[2] == 628, "order quotes full prices at successive stock levels")
	check(game.sale_price("market", stack) == 1968, "ten units at the destination")
	check(game.trade_market(stack, false, 3) == 628 and stack.quantity == 7 and game.market_count("saffron") == 13, "partial sale")
	check(game.sell("market", stack) and game.player.gold == 1968 and game.market_count("saffron") == 20, "split sale matches quote")
	check(not game.sell("market", stack) and not game.buy("market", "saffron"), "cannot resell or bypass local supply list")
	game.player.city = 8
	stock["8"].saffron = 1
	var last_price: int = game.market_unit_price("saffron", true)
	check(game.buy("market", "saffron") and not game.buy("market", "saffron"), "last unit sells once")
	check(game.save_slot(3) == OK and game.load_slot(3) and game.market_count("saffron") == 0 and game.player.marketStock["1"].saffron == 20, "sold out and remote stocks survive reload")
	check(game.market_unit_price("saffron", false) == last_price, "last unit retains its sale price after loading")
	check(game.sell("market", game.player.items.back()) and game.market_count("saffron") == 1 and game.player.gold == 1968, "sale restores local listing and purchase amount")
	game.player.erase("marketStock")
	check(game.save_slot(3) == OK and game.load_slot(3) and game.market_count("saffron") >= 100, "legacy save initializes markets")
	game.player.gold = 10000
	game.add_item("saffron")
	stack = game.player.items.back()
	game.player.attributes.str = 3000 # Isolate the stack limit.
	stack.quantity = 9998
	while game.add_item("sword"):
		pass
	check(game.market_totals(offer, true).size() == 1 and game.trade_market(offer, true, 2) == 0 and stack.quantity == 9998, "near-full stack limits order")
	check(game.buy("market", "saffron") and stack.quantity == 9999 and not game.buy("market", "saffron"), "full bag respects stack limit")
	game.player = saved


func test_food_and_materials() -> void:
	var saved: Dictionary = game.player
	game.start(adventure.identity.duplicate(true), 10)
	# Isolate local food and material rules from random imports tested in test_city_markets.
	game.player.marketImports["10"] = []
	game.player.marketImports["13"] = []
	for type: String in game.data.items:
		var item: Dictionary = game.data.items[type]
		if item.get("heal") != "actionPoints":
			continue
		if item.saleLocation == "시장":
			check(game.is_trade_good(type), "edible trade good " + type)
		elif item.saleLocation == "여관":
			check(not game.is_trade_good(type), "inn food " + type)
	var classes := {"apple": "과일", "olives": "채소", "wheat": "곡물", "fish": "고기", "pork": "음식", "butter": "유제품", "salt": "조미료", "olive_oil": "기름", "saffron": "향신료", "milk": "음료", "beer": "주류"}
	for type in classes:
		check(game.data.items[type].itemClass == classes[type], "sheet item class " + type)
	var food := [
		"apple", "bean", "blueberry", "cabbage", "carrot", "cherry", "grapes", "olives", "onion", "potato", "raspberry", "turnip",
		"water", "milk", "wheat", "barley", "rice", "rye", "butter", "cheese", "fish", "honey",
		"olive_oil", "soybean_oil", "salt", "apple_cider", "grape_wine", "beer", "bread", "saffron", "lamb",
	]
	var materials := [
		"lumber", "iron_ore", "black_iron_ore", "meteoric_iron_ore", "coal", "copper_ore", "silver_ore", "gold_ore", "crimsonite",
		"jade", "amethyst", "sapphire", "ruby", "emerald", "diamond", "mana_stone",
		"iron", "steel", "black_iron", "meteoric_iron", "copper", "silver", "gold",
		"cotton", "flax", "cotton_cloth", "linen_cloth", "leather", "wool", "silk",
	]
	for type: String in food + materials:
		var definition: Dictionary = game.data.items[type]
		var path: String = definition.get("image", "")
		var icon: Texture2D = game.texture(path)
		check(icon != null and icon.get_size() == Vector2(32, 32) and path.get_file() == definition.get("inventoryId", "") + ".png", "sheet icon " + type)
	check(game.data.items.iron_ore.inventoryId == "Iron Ore", "iron ore preserves the space in the sheet ID")
	var market: Array = game.stock("market")
	check("iron_ore" in market and "steel" in market and "lumber" not in market and "gold" not in market, "materials follow city and sale restrictions")
	check("cotton" not in market and "cotton_cloth" not in market, "local stock excludes cotton in city 10")
	game.player.city = 13
	var textile_market: Array = game.stock("market")
	check("fish" in textile_market and "cotton" not in textile_market and "cotton_cloth" not in textile_market, "Blackford excludes unassigned textiles")
	game.player.city = 10
	var ore: Dictionary = game.data.items.crimsonite
	check(ore.name == "진홍석" and ore.itemClass == "광석" and ore.price == 240 and ore.grade == "E", "crimsonite metadata")
	for type: String in ["crimsonite", "mana_stone", "cotton", "cotton_cloth", "wool", "silk"]:
		check(game.add_item(type) and not game.use_item(game.player.items.back()), "material stays in inventory " + type)
	game.player.gold = 235
	check(game.data.items.leather.name == "가공된 가죽" and game.data.items.leather.inventoryId == "Leather", "processed leather matches sheet")
	check(game.buy("tailor", "leather") and game.player.gold == 35 and not game.use_item(game.player.items.back()), "tailor sells non-edible leather")
	game.player.actionPoints = 0
	for type: String in food:
		game.tick_consumables(2.0)
		if type == "lamb":
			check(not game.buy("market", type), "Madris cannot sell lamb")
			game.player.city = 13
			game.player.gold = game.market_unit_price(type, true)
			check(game.buy("market", type) and game.player.gold == 0, "Blackford sells lamb at its quote")
		else:
			check(type not in market and game.add_item(type), "food outside Madris stock " + type)
		check(game.add_item(type), "stack food " + type)
		var stack: Dictionary = game.player.items.back()
		var before: int = game.player.actionPoints
		check(stack.type == type and stack.quantity == 2 and game.use_item(stack) and stack.quantity == 1 and game.player.actionPoints == before + 1, "one food item restores one action point " + type)
		var inn_food := type in ["water", "milk", "beer", "apple_cider", "grape_wine", "bread"]
		var market_price: int = floori(game.data.items[type].price * 0.4) if inn_food else game.market_unit_price(type, false)
		var inn_rate := 0.6 if inn_food else 0.4
		var price: int = game.data.items[type].price
		check(game.sale_price("market", stack) == market_price, "market resale " + type)
		check(game.sale_price("inn", stack) == floori(price * inn_rate), "inn resale " + type)
	check(game.add_item("apple"), "stack two apples for resale")
	for item: Dictionary in game.player.items:
		if item.type == "apple":
			var quote: int = game.sale_price("market", item)
			check(quote == game.market_unit_price("apple", false) + game.market_unit_price("apple", false, 1) and game.sale_price("inn", item) == 9, "market and inn calculate separate resale prices")
			check(game.sell("market", item) and game.player.gold == quote, "market pays the quoted amount")
			break
	game.player = saved


func test_spears(sheet: Node) -> void:
	var saved: Dictionary = game.player.duplicate(true)
	var csv := "ID,종류,가격,착용 조건,효과\nPartisan,창,56000,\"근력 46, 민첩 24\",\"공격력 +72, SP소모 +16\""
	var trade: Dictionary = sheet._parse_table(csv).items.Partisan.trade
	check(trade.weaponClass == "창" and trade.kind == "spear" and trade.attack == 72
		and trade.spCost == 16 and trade.price == 56000 and trade.requirement == "근력 46, 민첩 24", "live spear stats")
	game.player.gold = 150000
	for row in [["ShortSpear", "G", 0, 0, 7, 3, 60, 460], ["MilitaryFork", "F", 14, 10, 16, 4, 100, 1200],
			["WingedSpear", "F", 16, 12, 18, 6, 120, 1650], ["BoarSpear", "E", 22, 16, 26, 7, 160, 4750],
			["Langdebeve", "E", 24, 16, 30, 8, 180, 5200], ["Spetum", "D", 28, 16, 38, 10, 220, 15500],
			["Ranseur", "D", 30, 18, 40, 10, 240, 17000], ["Swordstaff", "C", 42, 24, 64, 14, 280, 38000],
			["Partisan", "C", 46, 24, 72, 16, 300, 56000]]:
		var id: String = row[0]
		var type: String = game.weapon_types[id]
		var info: Dictionary = game.data.items[type]
		var sprite: Dictionary = sheet.weapons[id]
		check(info.weaponClass == "창" and info.kind == "spear" and info.hands == 2
			and sprite.family == "two_spear" and sprite.equip_type == 2 and sprite.y == 6, "spear grip " + id)
		check(info.grade == row[1] and info.attack == row[4] and info.spCost == row[5]
			and info.maxDurability == row[6] and info.price == row[7] and is_equal_approx(info.attackInterval, 0.76), "spear stats " + id)
		for city in range(1, 15):
			var allowed := city in [3, 6, 13] if id == "BoarSpear" else city not in [9, 11]
			check(game._city_sells(info, city) == allowed, "spear sale city %d %s" % [city, id])
		game.player.city = 3
		var threshold: int = {"G":0, "F":0, "E":201, "D":501, "C":1001}[row[1]]
		if threshold > 0:
			game.player.cityReputation["3"] = threshold - 1
			check(type not in game.stock("smith"), "spear locked before reputation threshold " + id)
		game.player.cityReputation["3"] = threshold
		var gold: int = game.player.gold
		check(game.buy("smith", type) and game.player.gold == gold - row[7], "spear purchase " + id)
		var item: Dictionary = game.player.items.back()
		if row[2] > 0:
			game.player.attributes.str = row[2] - 1
			game.player.attributes.agi = row[3]
			check(not game.equip(item), "spear strength requirement " + id)
			game.player.attributes.str = row[2]
			game.player.attributes.agi -= 1
			check(not game.equip(item), "spear agility requirement " + id)
			game.player.attributes.agi = row[3]
		check(game.equip(item) and game.player.appearance.weapon == sprite, "spear equip " + id)
	game.player = saved


func test_polearm_contacts(field: Control, sheet: Node, identity: Dictionary) -> void:
	var grip := Vector2(100, 40)
	for length: int in [40, 80]:
		var tip := grip + Vector2.LEFT * length
		var split := grip.lerp(tip, 0.7)
		for offset in [1, 0, -1, -12]:
			var bounds := Rect2(split + Vector2(offset, -4), Vector2(8, 8))
			var contact: Vector2 = field.FieldWeapon.bounds_entry(grip, tip, bounds)
			check(field.FieldWeapon.polearm_tip_hit(grip, tip, bounds, contact) == (offset <= 0),
				"polearm shaft, boundary, overlap and tip %s/%s" % [length, offset])
	# Compare each sweep with the same damage roll and an explicit multiplier.
	for row in [["Poleaxe", 35, 1.0], ["Poleaxe", 92, 1.15], ["Swordstaff", 92, 1.0]]:
		identity.weapon = sheet.weapons[row[0]]
		game.start(identity, 1)
		var weapon: Dictionary = game.data.items[game.item_at_slot("left").type]
		var foe: Dictionary = field._spawn("slime", field.position_on_map + Vector2.RIGHT * row[1])
		foe.hp = 10000
		field.enemies.assign([foe])
		field._begin_weapon_motion("left", field._weapon_center(identity.weapon) + Vector2.RIGHT * 200, weapon.kind, weapon.attackInterval)
		field.attack_damage = 100
		seed(120)
		var expected: int = field._hit(foe.duplicate(), field.attack_damage, false, row[2])
		seed(120)
		field._sweep_melee(0.0, 1.0)
		check(field.hit_enemies.size() == 1 and foe.hp == 10000 - expected,
			"one hit with correct range multiplier %s at %s" % [row[0], row[1]])


func test_polearms(sheet: Node) -> void:
	var saved: Dictionary = game.player.duplicate(true)
	var csv := "ID,종류,착용 조건,효과,공격속도(초 단위)\nPoleaxe,폴암,\"근력 34, 민첩 18\",\"공격력 +48, SP소모 +11\",1.05"
	var trade: Dictionary = sheet._parse_table(csv).items.Poleaxe.trade
	check(trade.weaponClass == "폴암" and trade.kind == "polearm", "live polearm type")
	check(sheet._parse_table(csv.replace("폴암", "도끼창")).items.Poleaxe.trade.kind == "polearm", "legacy sheet label")
	check(trade.attack == 48 and trade.spCost == 11 and is_equal_approx(trade.attackInterval, 1.05)
		and trade.requirement == "근력 34, 민첩 18", "polearm sheet bonuses")
	game.player.gold = 60000
	game.player.city = 1
	game.player.cityReputation["1"] = 501
	for row in [["Bill", "F", 18, 8, 22, 5, 140, 1400, 1.05], ["Fauchard", "E", 26, 12, 34, 7, 170, 6200, 1.05],
			["Voulge", "E", 28, 12, 37, 8, 180, 7000, 1.10], ["Bardiche", "D", 32, 16, 45, 10, 220, 15000, 1.10],
			["Poleaxe", "D", 34, 18, 48, 11, 240, 16000, 1.05]]:
		var id: String = row[0]
		var type: String = game.weapon_types[id]
		var info: Dictionary = game.data.items[type]
		var sprite: Dictionary = sheet.weapons[id]
		check(info.weaponClass == "폴암" and info.kind == "polearm", "packaged polearm type " + id)
		check(sprite.family == "two_polearm" and sprite.equip_type == 2 and sprite.y == 6 and info.hands == 2, "polearm grip " + id)
		check(info.grade == row[1] and info.attack == row[4] and info.spCost == row[5] and info.maxDurability == row[6]
			and info.price == row[7] and is_equal_approx(info.attackInterval, row[8]), "polearm stats " + id)
		check(not game._city_sells(info, 9) and not game._city_sells(info, 11), "polearm city exclusions " + id)
		check(game.buy("smith", type), "polearm purchase " + id)
		var item: Dictionary = game.player.items.back()
		game.player.attributes.str = row[2] - 1
		game.player.attributes.agi = row[3]
		check(not game.equip(item), "polearm strength requirement " + id)
		game.player.attributes.str = row[2]
		check(game.equip(item) and game.player.appearance.weapon == sprite, "polearm equip " + id)
	game.player.skills.erase("polearm")
	game.player.skills.axe = {"level": 3, "xp": 7}
	check(game.save_slot(2) == OK and game.load_slot(2), "pre-polearm save loads")
	check(game.item_at_slot("left").type == "poleaxe" and game.player.skills.axe.level == 3 and game.player.skills.axe.xp == 7
		and game.player.skills.polearm.level == 0 and game.player.skills.polearm.xp == 0, "old gear and axe practice kept separate")
	game.practice("polearm", 3)
	check(game.save_slot(2) == OK and game.load_slot(2) and game.player.skills.polearm.xp == 3, "polearm XP survives reload")
	game.player = saved


func test_decorated_staves(sheet: Node) -> void:
	var saved: Dictionary = game.player.duplicate(true)
	var csv := "ID,종류,착용 조건,효과\nIronDecoratedStaff,지팡이,\"기력 12, 지성 12\",\"공격력 +4, SP소모 +3,\n마법 공격력 +18\""
	var trade: Dictionary = sheet._parse_table(csv).items.IronDecoratedStaff.trade
	check(trade.attack == 4 and trade.spCost == 3 and trade.magicAttack == 18 and trade.requirement == "기력 12, 지성 12", "multiline staff sheet bonuses")
	game.player.gold = 30000
	game.player.city = 9
	game.player.cityReputation["9"] = 501
	for row in [["IronDecoratedStaff", 12, 18], ["BronzeDecoratedStaff", 20, 28], ["SilverDecoratedStaff", 32, 40]]:
		var id: String = row[0]
		var type: String = game.weapon_types[id]
		var sprite: Dictionary = sheet.weapons[id]
		check(sprite.family == "two_staff" and sprite.equip_type == 2 and sprite.y == 5, "staff grip " + id)
		check(game.buy("smith", type), "Ruderia staff purchase " + id)
		var item: Dictionary = game.player.items.back()
		game.player.attributes["for"] = row[1]
		game.player.attributes["int"] = row[1] - 1
		check(not game.equip(item), "staff requirement " + id)
		game.player.attributes["int"] = row[1]
		check(game.equip(item) and game.stats().magicAttack == row[2] + (row[1] - 5) / 4.0 and game.player.appearance.weapon == sprite, "staff magic and appearance " + id)
	game.player = saved


func test_blunt_weapons(sheet: Node) -> void:
	var saved: Dictionary = game.player.duplicate(true)
	game.player.city = 3
	game.player.gold = 40000
	game.player.attributes.agi = 10
	for row in [["Morningstar", "D", 28, 36, 7, 10, 10000, 501], ["Warhammer", "C", 32, 48, 8, 12, 22000, 1001]]:
		var id: String = row[0]
		var type: String = game.weapon_types[id]
		var info: Dictionary = game.data.items[type]
		var sprite: Dictionary = sheet.weapons[id]
		check(sprite.family == "one_blunt" and sprite.y == 5 and info.kind == "mace" and info.hands == 1
			and info.grade == row[1] and info.maxDurability == 200, "one-handed blunt grip and tier " + id)
		for city in range(1, 15):
			check(game._city_sells(info, city) == (city not in [9, 11]), "blunt sale city %d %s" % [city, id])
		game.player.cityReputation["3"] = row[7] - 1
		check(type not in game.stock("smith"), "blunt reputation threshold " + id)
		game.player.cityReputation["3"] = row[7]
		var gold: int = game.player.gold
		check(game.buy("smith", type) and game.player.gold == gold - row[6], "blunt purchase " + id)
		var item: Dictionary = game.player.items.back()
		game.player.attributes.str = row[2] - 1
		check(not game.equip(item), "blunt strength requirement " + id)
		game.player.attributes.str = row[2]
		if id == "Warhammer":
			game.player.attributes.agi = 9
			check(not game.equip(item), "warhammer agility requirement")
			game.player.attributes.agi = 10
		check(game.equip(item), "blunt equip " + id)
		var attack: Dictionary = game.attack_spec(game.stats(), "left", item)
		check(info.attack == row[3] and attack.spCost == row[4] and is_equal_approx(attack.stunChance, row[5] / 100.0)
			and is_equal_approx(info.attackInterval, 0.42), "blunt attack " + id)
	var csv := "ID,종류,효과\nWarhammer,한손둔기,\"공격력 +48, SP소모 +8, 기절 12%\""
	var trade: Dictionary = sheet._parse_table(csv).items.Warhammer.trade
	check(trade.attack == 48 and trade.spCost == 8 and is_equal_approx(trade.stunChance, 0.12), "sheet blunt stats")
	check(trade.effect == game.data.items.warhammer.effect, "packaged warhammer tooltip matches sheet")
	check(sheet._parse_table(csv.replace("12%", "120%")).items.Warhammer.trade.is_empty(), "reject malformed stun chance")
	game.player = saved


func test_new_weapons(sheet: Node) -> void:
	test_held_weapons(sheet)
	test_thrust_geometry()
	var saved: Dictionary = game.player
	var identity: Dictionary = adventure.identity.duplicate(true)
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions[0]
	identity.weapon = sheet.weapons.TrainingSword
	game.start(identity, 1)
	check("arrow" in game.stock("smith") and game.data.items.arrow.price == 10 and game.data.items.arrow.attack == 2, "packaged F-grade arrow available at smith")
	check(game.buy("smith", "arrow") and not game.equip(game.player.items.back()), "arrows require a bow")
	test_shields(sheet)
	test_swords_axes_and_bows(sheet)
	test_decorated_staves(sheet)
	test_spears(sheet)
	test_polearms(sheet)
	test_blunt_weapons(sheet)
	check(sheet.armor.ChainMail == "사슬 갑옷" and sheet.armor.PlateArmor == "판금 갑옷", "armor sheet spacing")
	check(sheet.weapons.Kriegsmesser.y == 11, "Kriegsmesser grip")
	for type in ["orc_greatsword", "skeleton_knight_greatsword"]:
		var item: Dictionary = game.data.items[type]
		var sprite: Dictionary = game.weapon_sprites[type]
		var orc: bool = type == "orc_greatsword"
		check(sprite.family == "two_sword" and sprite.y == (13 if orc else 12) and item.hands == 2, "greatsword grip " + type)
		check(item.attack == (35 if orc else 52) and item.spCost == (12 if orc else 16)
			and is_equal_approx(item.attackInterval, 1.2) and type not in game.stock("smith"), "greatsword stats " + type)
	root.add_child(field)
	field.set_process(false)
	for id: String in ["Bauernwehr", "BanditSword", "FootmanSword", "BanditCurvedSword", "Broadsword",
			"LangesMesser", "Falchion", "BanditLongsword", "FootmanLongsword",
			"Claymore", "Flamberge", "Kriegsmesser", "OrcGreatsword", "SkeletonKnightGreatsword",
			"SpikedClub", "IronClub", "Mace", "Morningstar", "Warhammer",
			"LargeWoodenMallet", "LargeClub", "ShortSpear", "MilitaryFork", "WingedSpear",
			"BoarSpear", "Langdebeve", "Spetum", "Ranseur", "Swordstaff", "Partisan",
			"Bill", "Fauchard", "Voulge", "Bardiche", "Poleaxe", "TrainingStaff",
			"IronDecoratedStaff", "BronzeDecoratedStaff", "SilverDecoratedStaff", "BeardAxe", "BanditAxe", "FootmanAxe",
			"LoggingAxe", "MilitiaLongaxe", "FootmanLongaxe", "BanditLongaxe",
			"Shortbow", "MilitiaBow", "HuntingBow", "Longbow", "EasternCompositeBow", "SniperLongbow"]:
		field.shots.clear()
		field.action_fx.reset()
		identity.weapon = sheet.weapons[id]
		game.start(identity, 1)
		check("dash" not in game.player.activeSkills and "skill:dash" not in game.player.quickSlots, "no test dash: " + id)
		var type: String = game.item_at_slot("left").type
		check(type == game.weapon_types[id] and game.texture(game.data.items[type].image) != null, "starting equipment resolves " + id)
		if identity.weapon.family == "two_axe":
			check(identity.weapon.equip_type == 2 and identity.weapon.y == 5 and game.data.items[type].hands == 2
				and is_equal_approx(game.data.items[type].attackInterval, 0.95), "longaxe grips and timing " + id)
		var is_bow: bool = identity.weapon.family == "two_bow"
		if is_bow:
			# This input test ticks the attack timer without ticking SP recovery.
			game.player.attributes.end = 10
			game.player.sp = game.stats().sp
		var thrust: bool = game.data.items[type].kind == "spear"
		var grip_shift := Vector2(0, -2) if thrust or identity.weapon.family == "two_polearm" else Vector2.ZERO
		check(field._weapon_center(identity.weapon) == field._weapon_center() + grip_shift, "field weapon grip height " + id)
		var start: Vector2 = field.position_on_map
		var foe: Dictionary = field._spawn("slime", start + Vector2.RIGHT * (135 if is_bow else 50))
		var side: Dictionary = field._spawn("slime", start + Vector2(0, -75))
		foe.hp = 10000
		field.enemies.assign([foe, side] if thrust else [foe])
		var starting_arrows: int = game.arrow_count()
		var starting_sp: float = game.player.sp
		field.attack_delay = 0
		field._basic_attack(true)
		check(field.attack_delay > 0 and field.attack_sprite.path == identity.weapon.path, "starts attack with " + id)
		if identity.weapon.family == "two_polearm":
			check(is_equal_approx(starting_sp - game.player.sp, game.data.items[type].spCost)
				and is_equal_approx(field.attack_delay, game.data.items[type].attackInterval), "polearm SP and cooldown " + id)
		if thrust or is_bow:
			check(field.swing == null, "ranged and thrust keep their own gestures " + id)
		else:
			var heavy: bool = game.data.items[type].hands == 2
			var swing = field.swing
			check(swing != null and swing.heavy == heavy, "hand count selects swing " + id)
			var duration: float = field.attack_duration
			check(is_equal_approx(swing.start * duration, 0.150 if heavy else 0.060), "windup " + id)
			check(is_equal_approx((swing.end - swing.start) * duration, 0.075 if heavy else 0.050), "cut " + id)
			check(is_equal_approx((swing.release - swing.end) * duration, 0.175 if heavy else 0.070), "hold " + id)
			check(is_equal_approx((swing.fade_end - swing.end) * duration, 0.160 if heavy else 0.120), "trail " + id)
			field._tick_basic_attack(swing.start * duration - 0.001)
			check(foe.hp == 10000, "windup cannot hit " + id)
		if thrust:
			check(is_equal_approx(starting_sp - game.player.sp, game.data.items[type].spCost), "thrust SP " + id)
			check(is_equal_approx(field.attack_delay, game.data.items[type].attackInterval), "original thrust cooldown " + id)
			check(is_equal_approx(field.attack_duration, 0.460), "fast thrust gesture " + id)
			field._tick_basic_attack(0.104)
			check(field.spear_carry.upright < 0.001, "spear lowered before first contact " + id)
			check(foe.hp == 10000 and field.action_fx.sparks.is_empty(), "no early damage or sparks " + id)
			field._tick_basic_attack(0.057)
			var struck_hp: float = foe.hp
			check(struck_hp < 10000 and field.action_fx.sparks.size() == 1 and field.action_fx.sparks[0].thrust, "single thrust flash " + id)
			field._tick_basic_attack(0.30)
			check(field.attack_duration == 0 and field.attack_delay > 0 and foe.hp == struck_hp, "return is harmless and respects cooldown " + id)
			field.action_fx.advance(field.clock + 0.106)
			check(field.action_fx.sparks.is_empty(), "thrust flash expires " + id)
			field._tick_basic_attack(0.26)
			check(field.spear_carry.upright == 1.0 and field.attack_delay > 0, "single thrust recovers before cooldown " + id)
		if is_bow:
			check(identity.weapon.equip_type == 3 and identity.weapon.y == 0
				and game.texture(game.data.items[type].image).get_size() == Vector2(32, 36), "bow artwork and grip " + id)
			check(is_equal_approx(starting_sp - game.player.sp, game.data.items[type].spCost)
				and is_equal_approx(field.attack_delay, game.data.items[type].attackInterval), "bow SP and delay " + id)
			check(starting_arrows == 200 and not game.data.items[type].melee, "archer starts with equipped arrows")
			check(game.attack_weapon("right").is_empty() and adventure.AdventurerPreview.offhand_sprite("arrow").is_empty(), "arrows are never wielded as a second weapon")
			var weapon: Script = load("res://scripts/field_weapon.gd")
			for angle in range(0, 360, 15):
				var aim := Vector2.from_angle(deg_to_rad(angle))
				var pose: Transform2D = weapon.pose(Vector2.ZERO, aim, 1 if aim.x >= 0 else -1, -1, false, true)
				check(pose.origin.is_equal_approx(aim * 24) and (-pose.x).normalized().is_equal_approx(aim), "bow center orbits and points at cursor")
			check(game.arrow_count() == starting_arrows - 1 and field.shots.size() == 1, "fires once in the input handler before any tick")
			check(field.shots[0].at.is_equal_approx(field._weapon_center() + field.aim_direction * 24), "arrow leaves from bow center")
			var fx = field.action_fx
			check(fx.recoil(field.clock) == 4 and fx.recoil(field.clock + 0.1) == 0, "brief bow recoil")
			var arrow: Dictionary = field.shots[0]
			field._tick_shots(0.1)
			check(is_equal_approx(arrow.at.distance_to(arrow.origin), 53.0), "trail does not change arrow speed")
			var contact: Vector2 = weapon.bounds_entry(arrow.at, arrow.at + arrow.direction * 212, field._enemy_bounds(foe))
			field._tick_shots(0.4)
			check(fx.impacts.size() == 1 and fx.impacts[0].at.is_equal_approx(contact), "sparks use first contact, not the end of the step")
			fx.advance(field.clock + 0.15)
			check(fx.impacts.is_empty(), "impact particles expire")
			var press := InputEventMouseButton.new()
			press.button_index = MOUSE_BUTTON_LEFT
			press.pressed = true
			Input.parse_input_event(press)
			Input.flush_buffered_events()
			field._gui_input(press)
			var interval: float = game.data.items[type].attackInterval
			field._tick_basic_attack(interval - 0.02)
			check(game.arrow_count() == starting_arrows - 1 and field.shots.is_empty(), "holding and repeated clicks respect bow cooldown")
			field._tick_basic_attack(0.03)
			check(game.arrow_count() == starting_arrows - 2 and field.shots.size() == 1, "held bow fires as soon as cooldown expires")
			var release: InputEventMouseButton = press.duplicate()
			release.pressed = false
			Input.parse_input_event(release)
			Input.flush_buffered_events()
			field._input(release)
			field._tick_basic_attack(interval)
			check(game.arrow_count() == starting_arrows - 2, "releasing the bow stops repeat fire")
			game.player.quickSlots[1] = "skill:meditation"
			game.player.quickSlots[5] = "skill:dash"
			check(game.save_slot(2) == OK, "save an archer with a legacy dash binding")
			check(game.load_slot(2) and game.player.quickSlots[1] == "skill:meditation" and not game.player.quickSlots.has("skill:dash"), "dedicated dash preserves occupied quick slot")
		else:
			check(game.data.items[type].melee, "melee inventory art for " + id)
		if id in ["LargeWoodenMallet", "LargeClub"]:
			check(is_equal_approx(field.attack_stun_chance, 0.15), "sheet stun chance " + id)
			field.attack_stun_chance = 1.0
		field._tick_basic_attack(0.8)
		if id in ["LargeWoodenMallet", "LargeClub"]:
			check(foe.get("status", {}).has("기절"), "melee hit applies stun " + id)
		check(foe.hp < 10000, "basic attack hits with " + id)
		if field.swing:
			check(field.action_fx.sparks.size() == 1, "single contact on a long frame " + id)
			field.action_fx.advance(field.clock + 0.1)
			check(field.action_fx.sparks.is_empty(), "contact expires " + id)
		if identity.weapon.family == "two_polearm":
			check(field.attack_kind == "polearm" and field.skills.equipped_slot("axe").is_empty(), "no axe skill with " + id)
			check(game.player.skills.polearm.xp == 1 and game.player.skills.axe.xp == 0, "polearm practice " + id)
			side.at = foe.at + Vector2(1, 0)
			side.hp = 10000
			field.enemies.append(side)
			game.player.sp = 100
			field._tick_basic_attack(1.3)
			field._basic_attack(true)
			field._tick_basic_attack(1.3)
			check(side.hp < 10000 and field.hit_enemies.size() == 2 and game.player.skills.polearm.xp == 2, "one XP for multiple contacts " + id)
			field.enemies.clear()
			field._basic_attack(true)
			field._tick_basic_attack(1.3)
			check(game.player.skills.polearm.xp == 2, "no polearm practice on miss " + id)
		if thrust:
			check(side.hp == game.data.monsters.slime.max, "thrust misses target to the side")
			if id == "ShortSpear":
				field.enemies.clear()
				game.player.sp = 100
				field._tick_basic_attack(0.04)
				var mouse := InputEventMouseButton.new()
				mouse.button_index = MOUSE_BUTTON_LEFT
				mouse.pressed = true
				Input.parse_input_event(mouse)
				Input.flush_buffered_events()
				field._gui_input(mouse)
				for repeat in 3:
					field._tick_basic_attack(0.46)
					field._tick_basic_attack(0.29)
					check(field.spear_carry.upright == 0.0 and field.attack_duration == 0.0, "keep level through the cooldown")
					field._tick_basic_attack(0.011)
					check(field.spear_carry.upright == 0.0 and field.attack_duration > 0.0, "follow-up starts level")
				mouse = mouse.duplicate()
				mouse.pressed = false
				Input.parse_input_event(mouse)
				Input.flush_buffered_events()
				field._input(mouse)
				field._tick_basic_attack(0.46)
				check(field.spear_carry.upright == 0.0, "finish retracting even after early release")
				field._tick_basic_attack(0.26)
				check(field.spear_carry.upright == 1.0, "raise only once after four attacks")
		if id in ["Swordstaff", "Poleaxe"]:
			var queen: Dictionary = field._spawn("queen_spider", start + Vector2.RIGHT * 82, "", true)
			var egg: Dictionary = field._spawn("giant_spider", start + Vector2.RIGHT * 56)
			egg.hp = field.Queen.Brood.EGG_HP
			egg.egg = {"start": field.clock}
			egg.brood_owner = queen
			var far: Dictionary = field._spawn("giant_spider", start + Vector2.RIGHT * 220)
			field.enemies.assign([egg, queen, far])
			game.player.sp = 100
			field.attack_delay = 0
			field._basic_attack(true)
			field._tick_basic_attack(1.3)
			check(egg.hp < 25 and queen.hp < 1040 and far.hp == 190 and field.hit_enemies.size() == 2, "one long weapon pass through egg and queen " + id)
	test_polearm_contacts(field, sheet, identity)
	game.player = saved
	field.free()


func check_forest_paths(field: Control) -> void:
	var label: String = field.floor_data.grove
	check(field.forest != null and field.meadow.get_size() * 2 == field.world_size, "forest ground " + label)
	var west := Vector2(145, 900)
	var east := Vector2(2255, 900)
	check(field._open_segment(Vector2(24, 900), west) and field._open_segment(east, Vector2(2376, 900)), "clear forest gates " + label)
	var grid: AStarGrid2D = field._enemy_grid()
	var entry: Vector2i = field._route_cell(grid, west)
	for enemy: Dictionary in field.enemies:
		var spawn: Vector2i = field._route_cell(grid, enemy.home)
		check(spawn.x >= 0 and not grid.get_id_path(spawn, entry).is_empty(), "connected spawn " + label)
	if field.floor_index == 1:
		var center: Vector2 = field.world_size / 2
		var saved: Vector2 = field.position_on_map
		var blocked := false
		var full := false
		for direction in 16:
			var ray := Vector2.RIGHT.rotated(direction * TAU / 16)
			check(field._open_segment(center, center + ray * 428), "clear inner glade " + label)
			var boar: Dictionary = field._spawn("redmane_boar", center)
			var rush = boar.animal_skills
			field.position_on_map = center + ray * 420
			check(rush.try_skill(field, boar, 420), "charge starts inside clearing")
			var goal: Vector2 = center + ray * rush.distance
			check(field._open_segment(center, goal), "WhiteMane cannot charge through a tree")
			if field._open_segment(center, center + ray * 520):
				full = true
				check(rush.distance == 520, "unobstructed charge reaches 520px")
			else:
				blocked = true
				check(rush.distance < 520 and not field._open_segment(goal, goal + ray * 8), "charge stops at trunk")
		check(full and blocked, "glade includes both open and tree-limited rushes")
		field.position_on_map = saved
	var test_tree: Dictionary = field.forest.trees[0]
	var trunk: Vector2 = test_tree.at
	var start := trunk - Vector2(48, 0)
	var end := trunk + Vector2(48, 0)
	check(not field._passable(trunk) and not field._open_segment(start, end), "trunk blocks crossing " + label)
	check(field._move(start, end - start).x < trunk.x, "movement stops before trunk " + label)
	var pursuer := {"at": start, "route": PackedVector2Array(), "route_goal": start, "repath_at": 0.0}
	for tick in 60:
		field._pursue_point(pursuer, end, 5.0)
		check(field._passable(pursuer.at), "tree detour stays clear " + label)
		if pursuer.at.is_equal_approx(end):
			break
	check(pursuer.at.is_equal_approx(end), "pursuit rounds the trunk " + label)


func test_region_bosses(region: Dictionary, forest: bool) -> void:
	var original := region.duplicate(true)
	var expected := ["gray_wolf", "redmane_boar"] if forest else ["slime_king", "hobgoblin"]
	var labels := ["늑대", "멧돼지"] if forest else ["슬라임", "고블린"]
	check(region.bossPool == expected and region.monsters == labels, "boss pool and exploration card in " + region.id)
	for kind: String in expected:
		var field: Control = load("res://scripts/expedition.gd").new()
		field.region = region.duplicate(true)
		field.region.bossPool = [kind]
		root.add_child(field)
		field.set_process(false)
		if forest and kind == expected[0]:
			check_forest_paths(field)
		var dominant: String = game.data.monsters[kind].baseKind
		var groups := {"wolf": 0, "boar": 0} if forest else {"slime": 0, "goblin": 0}
		var outskirts := [0, 0]
		for enemy: Dictionary in field.enemies:
			check(not enemy.boss and groups.has(enemy.kind) and field._passable(enemy.home), "valid first floor spawn in " + region.id)
			groups[enemy.kind] += 1
			if not forest:
				check(enemy.home.x < 1000 if enemy.kind == "slime" else enemy.home.x > 1400, "ordered spawn zones in " + region.id)
			if enemy.home.y < 300 or enemy.home.y > field.world_size.y - 300:
				outskirts[0 if enemy.home.y < 300 else 1] += 1
		var per_edge := 1 if forest else 2
		check(outskirts[0] >= per_edge and outskirts[1] >= per_edge, "both outer edges populated in " + region.id)
		for species: String in groups:
			var count := 9 if forest else (12 if species == dominant else 8)
			check(groups[species] == count, "first floor population " + kind)
		field._enter_floor(1, false)
		if forest and kind == expected[0]:
			check_forest_paths(field)
		var arena_size := Vector2(2400, 1800) if forest else Vector2(1680, 1260)
		check(field.world_size == arena_size and field.position_on_map == Vector2(145, arena_size.y / 2), "arena and aligned entry")
		check(field.enemies.size() == 1, "boss alone in " + region.id)
		var boss: Dictionary = field.enemies[0]
		check(boss.boss and boss.kind == kind and boss.home == arena_size / 2 and field._passable(boss.home), "centered boss " + kind)
		var base: Dictionary = game.data.monsters[kind]
		check(boss.hp == base.max, "full HP on spawn " + kind)
		if kind == "gray_wolf":
			check(base.level == 121 and base.grade == "D" and is_equal_approx(base.attackInterval, 0.8), "red wolf sheet stats")
			check(boss.hp == 300 and base.traitBonus.hp == 140 and base.damage == 35 and base.defense == 13 and base.magicDefense == 10, "woodland uses full red wolf stats")
			field.skills.apply_status(boss, "출혈", 1)
			check(boss.status["출혈"].damage == 3, "bleed uses full red wolf HP")
		boss.hp -= 1
		field._enter_floor(0, true)
		check(field.enemies.size() == (18 if forest else 20) and field.position_on_map == Vector2(2255, 900), "return to the first floor")
		field._enter_floor(1, false)
		check(field.enemies.size() == 1 and is_same(field.enemies[0], boss) and boss.hp == base.max - 1, "boss retained on revisit " + kind)
		field.free()
	check(region == original, "expeditions never rewrite shared region data")


func test_local_guild_contracts() -> void:
	var saved: Dictionary = game.player
	var logs: Array = game.log_entries.duplicate()
	var guild := root.get_node("Guild")
	var hunt := func(q): return q.type == "hunt"
	var camp := func(q): return q.type == "camp"
	var loot := func(q): return q.type == "loot"
	var letter := func(q): return q.type == "letter"
	game.start(adventure.identity.duplicate(true), 1)
	game.player.adventurerRank = "G"
	var first: Array = guild.board()
	var hunts: Array = first.filter(hunt)
	check(hunts.size() == 2 and hunts.all(func(q): return q.rank == "G" and q.region_id == "grassland"), "G local meadow only")
	check(first.filter(camp).is_empty(), "no outposts before F")
	var q: Dictionary = hunts.filter(func(entry): return entry.kind == "goblin")[0]
	var delivery: Dictionary = first.filter(loot)[0]
	check(delivery.item in ["slime_gel", "goblin_heart"] and game.quantity(delivery.item) == 0, "local G delivery before collecting any trophies")
	var locked: Dictionary = guild.ledger().boards["1"].offers.filter(camp)[0]
	check(not guild.accept(locked), "cannot accept locked camp directly")
	check(guild.accept(q) and guild.accept(delivery), "accept local contracts")
	check(guild.toggle_track(q) and guild.tracked() == q, "track a hunt")
	check(guild.toggle_track(delivery) and guild.tracked() == delivery, "switch the single tracked contract")
	game.player.city = 2
	var others: Array = guild.board()
	check(not others.any(func(a): return a.get("item") == delivery.item), "a second guild cannot request the same active delivery")
	var other: Dictionary = others.filter(func(a): return a.type == "hunt" and a.kind == q.kind)[0]
	check(guild.accept(other), "different regions can have independent hunts")
	guild.on_kill(q.kind, "", -1, other.region_id)
	check(other.progress == 1 and q.progress == 0, "one regional kill advances only the right contract")
	game.player.city = 1
	var days: int = q.duration
	game.player.elapsedDays = days
	check(guild.deadline_label(q) == "오늘 마감" and not guild.can_report(delivery), "last day is inclusive")
	game.defeat("goblin", "", -1, "", "goblin_den")
	check(q.progress == 0, "same monster in another region does not count")
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions.filter(func(r): return r.id == q.region_id)[0]
	root.add_child(field)
	field.set_process(false)
	var trophies: Array[String] = []
	trophies.resize(delivery.count)
	trophies.fill(delivery.item)
	field.loot.append(field.FieldLoot.drop(field.position_on_map, trophies, field.clock))
	field.clock += 0.6
	field._pickup()
	check(guild.can_report(delivery), "field pickup counts towards delivery on final day")
	var enemy: Dictionary = field.enemies.filter(func(e): return e.kind == "goblin")[0]
	field._deal_damage(enemy, 100000)
	check(q.progress == 1, "the combat kill passes the real region through Game.defeat")
	field.free()
	for i in range(1, q.count):
		guild.on_kill(q.kind, "", -1, q.region_id)
	check(guild.deadline_label(q) == "보고 대기", "last-day hunter may report later")
	check(guild.is_pending(q) and not guild.is_pending(delivery) and guild.active_count() == 2, "reportable hunt frees a slot but unsubmitted goods do not")
	check(other.progress == 1, "second city progress unaffected")
	guild.on_kill(other.kind, "", -1, other.region_id)
	check(other.progress == 1, "mismatched city cannot complete a contract")
	other.deadline += 1
	var misses := func(e): return e.title == "의뢰 실패, 기한 만료"
	game.tick_exploration(480)
	check(guild.ledger().failed == 1 and not guild.ledger().active.has(delivery.id), "holding goods without submitting does not protect delivery")
	check(guild.tracked().is_empty(), "expiration clears tracking")
	check(game.quantity(delivery.item) == delivery.count and game.player.activities.filter(misses).size() == 1, "one deadline event on field day transition")
	check(game.save_slot(3) == OK and game.load_slot(3), "reload after deadline")
	q = guild.active()[q.id]
	check(guild.board().filter(func(a): return a.get("kind") == "goblin" and a.type == "hunt").size() == 1, "no replacement hunt while waiting to report")
	check(guild.complete(q) and not guild.complete(q), "late report exactly once")
	check(game.player.activities.filter(misses).size() == 1, "expiration never repeats")
	game.player.gold += game.INN_DAILY_COST * 3
	check(game.rest(3) and guild.ledger().failed == 2 and game.player.activities.filter(misses).size() == 2, "multi-day rest processes another city's deadline exactly once")
	guild.ledger().contribution = 1000
	var lower: Array = guild.board()
	check(guild.promote() and guild.board().filter(camp).size() == 1, "F unlocks camp during current month")
	check(lower.all(func(a): return guild.board().has(a)) and not guild.board().has(q), "keep lower offers without restoring completed ones")
	check(guild.promote() and guild.board().filter(camp).size() == 1, "E still excludes fort")
	check(guild.promote() and guild.board().filter(camp).size() == 2, "D unlocks fort")
	var envelope: Dictionary = guild.board().filter(letter)[0]
	check(guild.accept(envelope), "accept letter")
	check(guild.toggle_track(envelope) and guild.active_count() == 1, "letter counts until delivery")
	game.player.elapsedDays = envelope.deadline - game.travel_days(envelope.target)
	check(game.travel(envelope.target) and guild.deliver_letters() == 1, "deliver on final day")
	check(guild.is_pending(envelope) and guild.active_count() == 0 and guild.active().has(envelope.id), "letter awaits report outside the limit")
	check(game.travel(1) and guild.complete(envelope), "return after deadline for letter payment")
	check(guild.tracked().is_empty(), "reporting clears tracking")
	game.start(adventure.identity.duplicate(true), 1)
	game.player.adventurerRank = "G"
	var old := {"type":"hunt", "kind":"slime", "origin":1, "progress":2, "count":4, "deadline":10}
	var ledger: Dictionary = guild.ledger()
	for id in ["old1", "old2"]:
		ledger.active[id] = old.duplicate()
		ledger.active[id].id = id
	ledger.boards["1"] = {"month":"526년 3월", "offers":[{"type":"hunt", "kind":"wolf"}]}
	check(game.save_slot(3) == OK and game.load_slot(3), "restore previous format with duplicate hunts")
	guild.on_kill("slime", "", -1, "grassland")
	check(guild.active().old1.progress + guild.active().old2.progress == 5, "one kill advances just one legacy hunt")
	check(guild.board().size() == 2 and guild.active().size() == 2, "drop ineligible old offer without refilling, preserve both contracts")
	for city in range(1, 15):
		game.start(adventure.identity.duplicate(true), city)
		game.player.adventurerRank = "S"
		var cards: Array = guild.board()
		var seen := {}
		for card: Dictionary in cards:
			var id: String = guild._objective(card)
			check(not seen.has(id), "unique monthly target " + id)
			seen[id] = true
		check(cards.size() <= 12, "ranked monthly board size")
		for type in ["supply", "boss", "dungeon"]:
			check(cards.filter(func(a): return a.type == type).size() <= 1, "monthly limit " + type)
		if city in [8, 12, 13, 14]:
			check(cards.all(func(a): return a.type in ["letter", "supply"]), "no made-up local hunts")
		if city == 2:
			check(cards.filter(loot).size() == 2, "two local delivery offers even with no trophies")
		if city == 10:
			check(cards.any(func(a): return a.get("kind") == "mine_slime" and a.type == "hunt"), "a local static sprite also supports hunting")
		if city == 3:
			check(cards.filter(func(a): return a.get("region_id") == "orc_forest" and a.kind == "orc").size() == 1, "Hillenwood orc contract")
	game.player = saved
	game.log_entries.assign(logs)


func test_urgent_orders() -> void:
	var saved: Dictionary = game.player
	var logs: Array = game.log_entries.duplicate()
	var guild := root.get_node("Guild")
	game.start(adventure.identity.duplicate(true), 8)
	game.player.adventurerRank = "G"
	game.player.marketImports["8"] = ["cabbage"]
	game.player.marketStock["8"].cabbage = 5
	var request := func(q): return q.type == "supply"
	var incoming := {"destination":"8", "cargo":{"cabbage":6}}
	game.player.caravans = [incoming]
	check(not guild.board().any(request), "inbound shipment covers the shortage")
	incoming.cargo.cabbage = 5
	check(not guild.board().any(request), "a changed shipment cannot reroll a posted board")
	game.player.elapsedDays += 31
	var q: Dictionary = guild.board().filter(request)[0]
	check(q.source == 2 and q.count == 5 and q.rank == "G" and q.duration >= 2 * game.route_days(8, 2) + 7, "reachable source for ten expected units")
	var price := 80
	for offset in q.count:
		price += game.market_unit_price(q.item, false, offset)
	check(q.gold == price and guild.accept(q) and guild.toggle_track(q), "market sale quote plus a fixed premium")
	game.player.caravans.clear()
	game.player.gold = 10000
	check(game.trade_market({"type":q.item}, true, 5) > 0 and game.quantity(q.item) == 5, "buy five locally")
	check(guild.delivery_count(q) == 0 and not guild.complete(q), "no immediate hand-in from the requesting market")
	var stack: Dictionary = game.player.items.filter(func(i): return i.type == q.item)[0]
	check(game.trade_market(stack, false, 2) > 0 and game.discard(stack, false), "sell two and discard one local unit")
	game.player.marketStock["8"].cabbage = 70
	for i in q.count - 1:
		check(game.add_item(q.item), "obtain import")
	check(not guild.complete(q) and game.market_count(q.item) == 70, "no partial settlement")
	check(game.add_item(q.item) and guild.has_notice() and not guild.is_pending(q), "possession alone cannot protect an order")
	game.player.city = 2
	check(not guild.complete(q) and guild.delivery_count(q) == 5 and game.quantity(q.item) == 7, "only issuing town takes imports")
	game.player.city = 8
	check(game.save_slot(3) == OK and game.load_slot(3) and guild.tracked() == q, "saved order and quote")
	q = guild.tracked()
	game.player.elapsedDays = q.deadline
	var gold: int = game.player.gold
	check(guild.complete(q) and not guild.complete(q), "one hand-in on the last day")
	check(game.market_count(q.item) == 75 and game.quantity(q.item) == 2 and guild.delivery_count(q) == 0
		and game.player.gold == gold + price, "keep local units and credit outside stock exactly once after reload")
	check(guild.tracked().is_empty(), "untrack reported supply")
	game.player.elapsedDays += 31
	game.player.marketStock["8"].cabbage = 0
	q = guild.board().filter(request)[0]
	check(q.count == 10 and guild.accept(q), "sold-out listed import requests ten")
	for i in q.count:
		game.add_item(q.item)
	game.player.elapsedDays = q.deadline + 1
	check(not guild.complete(q) and guild.delivery_count(q) == 10 and game.market_count(q.item) == 0, "expired order keeps goods without restocking")
	game.player = saved
	game.log_entries.assign(logs)


func test_region_contracts() -> void:
	var saved: Dictionary = game.player
	var logs: Array = game.log_entries.duplicate()
	var guild := root.get_node("Guild")
	game.start(adventure.identity.duplicate(true), 1)
	game.player.adventurerRank = "F"
	check(not guild.board().any(func(q): return q.type in ["boss", "dungeon"]), "region missions unlock from E")
	game.player.adventurerRank = "S"
	var boss: Dictionary = guild.board().filter(func(q): return q.type == "boss")[0]
	check(boss.bosses.size() == 2 and guild.accept(boss), "both possible field bosses are valid")
	guild.on_boss_kill("boss_test", boss.bosses[0])
	guild.on_boss_kill(boss.region_id, "goblin")
	game.defeat(boss.bosses[0], "", -1, "", boss.region_id)
	check(boss.progress == 0, "wrong map, species and ordinary kills do not count as bosses")
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions.filter(func(r): return r.id == boss.region_id)[0]
	root.add_child(field)
	field.set_process(false)
	field._enter_floor(1, false)
	field._deal_damage(field.enemies[0], 100000)
	field.free()
	guild.on_boss_kill(boss.region_id, boss.bosses[1])
	check(boss.progress == 1 and guild.is_pending(boss), "real field boss and repeat kill count once")
	game.player.elapsedDays = boss.deadline + 1
	check(guild.complete(boss) and not guild.complete(boss), "late boss report once")
	game.start(adventure.identity.duplicate(true), 10)
	game.player.adventurerRank = "S"
	var dungeon: Dictionary
	for month in 24:
		game.player.elapsedDays = month * 31
		dungeon = guild.board().filter(func(q): return q.type == "dungeon")[0]
		if dungeon.region_id == "gnoll_den":
			break
	check(dungeon.region_id == "gnoll_den" and guild.accept(dungeon), "bossless dungeon contract")
	guild.on_dungeon_clear("crypt")
	for outcome in ["partial", "rescue", "walk"]:
		field = load("res://scripts/expedition.gd").new()
		field.region = game.data.regions.filter(func(r): return r.id == dungeon.region_id)[0]
		root.add_child(field)
		field.set_process(false)
		for index in 3:
			if index > 0:
				field._enter_floor(index, false)
			for enemy: Dictionary in field.enemies:
				if outcome == "partial" and index == 2 and enemy == field.enemies.back():
					break
				field._deal_damage(enemy, 100000)
		check(not guild.can_report(dungeon), "return still required")
		if outcome == "rescue":
			field._rescue(field.RescueCause.DEFEAT)
		else:
			field._enter_floor(1, true)
			field._enter_floor(0, true)
			field.position_on_map = field._city_exit_area().get_center()
			field._return_to_city()
		check(guild.is_pending(dungeon) == (outcome == "walk"), "dungeon return " + outcome)
		field.free()
	check(guild.complete(dungeon) and not guild.complete(dungeon), "dungeon settlement once")
	game.player = saved
	game.log_entries.assign(logs)


func test_guild_promotion() -> void:
	var saved: Dictionary = game.player
	var logs: Array = game.log_entries.duplicate()
	var guild := root.get_node("Guild")
	game.start(adventure.identity.duplicate(true), 1)
	check(guild.active_limit() == 0 and not guild.can_promote() and not guild.promote(), "join before advancing")
	game.player.adventurerRank = "G"
	var thresholds := [0, 200, 500, 1000, 2000, 6000, 16000, 40000]
	var limits := [6, 6, 6, 7, 7, 8, 9, 10]
	var state: Dictionary = guild.ledger()
	for i in thresholds.size():
		var progress: Dictionary = guild.rank_progress()
		check(progress.current == i and progress.floor == thresholds[i] and progress.earned == 0, "start of grade " + game.GRADES[i])
		check(guild.active_limit() == limits[i] and not guild.has_notice(), "grade capacity and no unearned promotion alert")
		if progress.maximum:
			check(i == 7 and progress.next == -1 and not guild.promote(), "no promotion after S")
			break
		var goal: int = thresholds[i + 1]
		state.contribution = goal - 1
		check(guild.rank_progress().remaining == 1 and not guild.can_promote() and not guild.promote(), "one point short")
		state.contribution = goal
		check(guild.has_notice() and not guild.has_quest_notice() and guild.can_promote(), "only the promotion notice is due")
		check(guild.promote() and state.contribution == goal, "promotion retains lifetime contribution")

	# A returning player can qualify for multiple steps. Only a button press
	# advances a grade, keeping quest IDs, tracking and surplus points intact.
	game.player.adventurerRank = "B"
	state.contribution = 40140
	var hunt: Dictionary = guild.board().filter(func(q): return q.type == "hunt")[0]
	check(guild.accept(hunt) and guild.toggle_track(hunt), "track before promotion")
	var board: Array = guild.board().duplicate(true)
	check(game.save_slot(3) == OK and game.load_slot(3) and game.player.adventurerRank == "B", "load never promotes")
	adventure.show_city("guild")
	await process_frame
	await process_frame
	var popup := adventure._top_modal() as PopupPanel
	for rank in ["B", "A"]:
		var promote := popup.find_children("*", "Button", true, false).filter(func(b): return b.text == "승급")
		var bar := popup.find_children("*", "ProgressBar", true, false)[0] as ProgressBar
		check(bar.value == bar.max_value and bar.max_value == (10000 if rank == "B" else 24000), "progress capped at this grade")
		check(adventure.world_guild_notice.visible and promote.size() == 1 and promote[0].has_node("PlaceNotice"), "promotion dot in city and guild")
		if promote.is_empty():
			break
		promote[0].pressed.emit()
		await process_frame
		await process_frame
		check(game.player.adventurerRank == ("A" if rank == "B" else "S"), "one step per click")
	check(not adventure.world_guild_notice.visible and not guild.can_promote() and guild.rank_progress().points == 40140, "highest grade keeps surplus without alerts")
	check(guild.board() == board and guild.tracked() == hunt, "no reroll or tracking loss at A or S")
	game.player = saved
	game.log_entries.assign(logs)
	adventure.show_city()


func test_guild_contract_limit() -> void:
	var saved: Dictionary = game.player
	var logs: Array = game.log_entries.duplicate()
	var guild := root.get_node("Guild")
	game.start(adventure.identity.duplicate(true), 1)
	game.player.adventurerRank = "S"
	var offers: Array = guild.board()
	var hunts := offers.filter(func(q): return q.type == "hunt")
	var letter: Dictionary = offers.filter(func(q): return q.type == "letter")[0]
	var camp: Dictionary = offers.filter(func(q): return q.type == "camp")[0]
	check(guild.active_limit() == 10 and guild.tracked().is_empty(), "ten simultaneous objectives for S and no initial tracking")
	check(not guild.toggle_track(letter) and not guild.abandon(letter), "unaccepted offer cannot be tracked or abandoned")
	var work := hunts + offers.filter(func(q): return q.type in ["loot", "boss"])
	for job: Dictionary in work.slice(0, 6):
		check(guild.accept(job), "fill active contract slots")
	game.player.city = 2
	var elsewhere: Array = guild.board()
	for job: Dictionary in elsewhere.slice(0, 4):
		check(guild.accept(job), "fill remaining S slots in another city")
	check(guild.active_count() == 10 and not guild.accept(elsewhere[4]), "ten-contract limit spans issuing cities")
	game.player.city = 1
	var first: Dictionary = hunts[0]
	for i in first.count:
		guild.on_kill(first.kind, "", -1, first.region_id)
	check(guild.is_pending(first) and guild.active_count() == 9 and guild.accept(letter), "pending report makes room for another contract")

	# Reproduce an over-limit save with an unfinished objective and old letter terms.
	first.progress = 0
	letter.duration = 90
	letter.deadline = 90
	letter.gold = 91
	letter.points = 18
	check(guild.toggle_track(first) and game.save_slot(3) == OK and game.load_slot(3), "reload above the new limit")
	check(guild.active_count() == 11 and guild.active()[letter.id] == letter and not guild.accept(camp), "keep old terms and block new work without truncating")
	first = guild.active()[first.id]
	check(guild.tracked() == first and guild.toggle_track(first) and guild.tracked().is_empty(), "persist and release the tracked objective")
	check(guild.toggle_track(first) and guild.abandon(first) and not guild.abandon(first), "abandon exactly once")
	check(guild.tracked().is_empty() and guild.active_count() == 10 and not guild.accept(camp), "still full after removing the excess objective")
	var second: Dictionary = guild.active()[hunts[1].id]
	check(guild.abandon(second) and guild.accept(camp), "free space below the cap")
	check(not guild.board().any(func(q): return q.id == first.id or q.id == second.id), "abandonment leaves same-month vacancies")
	var gold: int = game.player.gold
	for i in camp.count:
		guild.on_kill(camp.kind, camp.id, i)
	check(guild.is_pending(camp) and guild.abandon(camp) and not guild.complete(camp), "discard a pending report without claiming it")
	check(game.player.gold == gold and guild.ledger().contribution == 0, "abandonment grants no rewards")
	game.player.elapsedDays += 31
	# Abandon a carried-over hunt before opening the new month's board.
	var carried: Dictionary = guild.active()[hunts[2].id]
	check(guild.abandon(carried) and game.save_slot(3) == OK and game.load_slot(3), "reload with a deferred monthly board")
	check(not guild.board().any(func(q): return q.type == "hunt" and q.kind == carried.kind), "same objective cannot return under a new ID this month")
	check(guild.board().any(func(q): return q.type == "hunt" and q.kind == first.kind and q.id != first.id), "abandoned objective may return in a later month")
	game.player = saved
	game.log_entries.assign(logs)


func check_guild_terms(guild: Node, q: Dictionary) -> void:
	if q.type == "letter":
		var days: int = game.route_days(q.origin, q.target)
		check(days > 0 and guild.letter_days(q) == days, "letter uses actual one-way travel days")
		check(q.duration == days + maxi(7, ceili(days * 0.5)), "delivery deadline includes a travel buffer")
		check(q.gold == maxi(60, days * 11) and q.points == 10 + floori(days * 0.6) and q.xp == 0, "distance-based letter rewards")
		return
	var small: bool = q.get("size_class") == "small"
	check(small or q.get("size_class") == "large", "two internal contract sizes")
	var hunting: bool = q.type == "hunt"
	var minimum := 5 if hunting else 4
	var maximum := 30 if hunting else 20
	check(q.count >= (minimum if small else 11) and q.count <= (10 if small else maximum), "contract count matches size " + q.id)
	check(q.points == 10 + q.count * q.stars and q.xp == floori(game.kill_xp(q.kind) * q.count / 10.0), "contract points and XP " + q.id)
	if hunting:
		check(guild.title(q) == "%s %d마리 처치" % [game.data.monsters[q.kind].name, q.count], "hunt title with quantity")
		check(q.gold == 20 * q.count * q.stars, "hunt reward " + q.id)
		return
	var item: Dictionary = game.data.items[q.item]
	check(guild.title(q) == "%s %d개 납품" % [item.name, q.count], "delivery title with quantity")
	check(item.category in ["loot", "material"] and item.has("inventoryId") and item.get("saleLocation") != "시장", "deliverable trophy " + q.item)
	check(game.data.drops[q.kind].any(func(d): return d.type == q.item and d.percent > 0), "live drop source " + q.item)
	var best := 0
	for merchant: String in game.data.merchants:
		if merchant != "market":
			best = maxi(best, game.sale_price(merchant, {"type":q.item}))
	check(q.gold == best * q.count + (80 if small else 160) * q.stars, "best unit resale plus one size premium " + q.item)


func test_guild_contract_sizes() -> void:
	var saved: Dictionary = game.player
	var logs: Array = game.log_entries.duplicate()
	var guild := root.get_node("Guild")
	game.start(adventure.identity.duplicate(true), 1)
	game.player.adventurerRank = "S"
	var totals := {"hunt":0, "loot":0}
	var small := {"hunt":0, "loot":0}
	var rare := {}
	var arbel_destinations := {}
	# Sample deterministic monthly boards without acquiring any drops.
	for city in range(1, 15):
		game.player.city = city
		for month in 24:
			game.player.elapsedDays = month * 31
			var cards: Array = guild.board()
			check(cards.filter(func(q): return q.type == "loot").size() <= 2, "monthly delivery cap")
			for q: Dictionary in cards:
				if q.type == "letter":
					check_guild_terms(guild, q)
					if city == 2:
						arbel_destinations[q.target] = true
				if q.type not in totals:
					continue
				check_guild_terms(guild, q)
				totals[q.type] += 1
				small[q.type] += int(q.get("size_class") == "small")
				if q.get("item") in ["armored_spider_carapace", "blade_spider_leg"]:
					check(city == 2 and q.rank == "D", "local spider trophies respect rank")
					rare[q.item] = true
				if q.type == "hunt" and q.kind == "armored_spider":
					check(q.count > 4, "dungeon contracts can span multiple visits")
	for type: String in totals:
		check(totals[type] > 0 and absf(float(small[type]) / totals[type] - 0.6) < 0.1, "monthly 60/40 sizes for " + type)
	check(rare.size() == 2, "both D spider drops appear without inventory gating")
	check(arbel_destinations.size() > 2, "Arbel keeps the nearest route and rotates other destinations")

	game.start(adventure.identity.duplicate(true), 1)
	game.player.adventurerRank = "S"
	var delivery: Dictionary = guild.board().filter(func(q): return q.type == "loot")[0]
	var posted: Array = guild.board().duplicate(true)
	check(game.add_item(delivery.item) and guild.board() == posted, "a first drop does not reroll this month")
	check(guild.accept(delivery), "accept with only one trophy")
	var gold := int(game.player.gold)
	var xp := int(game.player.experience)
	for i in range(1, delivery.count - 1):
		check(game.add_item(delivery.item), "accumulate trophies")
	check(not guild.can_report(delivery) and not guild.complete(delivery), "one short cannot report")
	check(game.quantity(delivery.item) == delivery.count - 1 and game.player.gold == gold, "no partial submission")
	check(game.save_slot(3) == OK and game.load_slot(3), "reload partial delivery")
	check(guild.active()[delivery.id] == delivery, "accepted size and rewards persist")
	delivery = guild.active()[delivery.id]
	check(game.add_item(delivery.item) and guild.can_report(delivery), "last trophy enables reporting")
	check(game.consume_type(delivery.item) and not guild.can_report(delivery), "spending a trophy invalidates readiness")
	check(game.add_item(delivery.item) and game.add_item(delivery.item), "collect one extra")
	check(guild.complete(delivery) and not guild.complete(delivery), "one delivery pays once")
	check(game.quantity(delivery.item) == 1 and game.player.gold == gold + delivery.gold and game.player.experience == xp + delivery.xp, "exact hand-in, excess kept")
	check(guild.ledger().contribution == delivery.points, "delivery contribution")
	posted = posted.filter(func(q): return q.id != delivery.id)
	check(guild.board() == posted, "same-month completion leaves the remaining board unchanged")

	# Simulate a partially used ranked board saved before sizes were introduced.
	var hunt: Dictionary = guild.board().filter(func(q): return q.type == "hunt")[0]
	check(guild.accept(hunt), "legacy active fixture")
	hunt.erase("size_class")
	hunt.count = 38
	hunt.progress = 2
	hunt.gold = 20 * hunt.count * hunt.stars
	hunt.points = 10 + hunt.count * hunt.stars
	hunt.xp = floori(game.kill_xp(hunt.kind) * hunt.count / 10.0)
	var cached: Dictionary = guild.ledger().boards["1"]
	for q: Dictionary in cached.offers:
		if q.type == "letter":
			q.duration = 90
			q.gold = 91
			q.points = 18
		elif q.type in ["hunt", "loot"]:
			q.erase("size_class")
			q.count = 1
			q.gold = 1
	guild.ledger().boards["1"] = {"month":cached.month, "ranked":true, "offers":cached.offers}
	check(game.save_slot(3) == OK and game.load_slot(3), "reload ranked board from before sizing")
	var renewed: Array = guild.board().duplicate(true)
	check(guild.active()[hunt.id] == hunt, "preserve accepted count, progress and rewards")
	check(renewed.size() == posted.size() and posted.all(func(q): return renewed.any(func(r): return q.id == r.id)), "upgrade only remaining offers without restoring paid ones")
	for q: Dictionary in renewed:
		if not q.has("deadline") and q.type in ["hunt", "loot", "letter"]:
			check_guild_terms(guild, q)
	check(game.save_slot(3) == OK and game.load_slot(3) and guild.board() == renewed, "migrated offers do not reroll on reload")
	game.player = saved
	game.log_entries.assign(logs)


func test_delivery_notice() -> void:
	var saved: Dictionary = game.player
	var logs: Array = game.log_entries.duplicate()
	var guild := root.get_node("Guild")
	game.start(adventure.identity.duplicate(true), 1)
	game.player.adventurerRank = "G"
	var q: Dictionary = guild.board().filter(func(entry): return entry.type == "loot")[0]
	check(guild.accept(q) and not guild.has_notice(), "missing trophies do not light the guild indicator")
	for action in ["sell", "discard"]:
		for i in q.count:
			check(game.add_item(q.item), "collect the requested quantity")
		if action == "sell":
			adventure._open_shop("tailor")
		else:
			adventure.show_city("inventory")
		await process_frame
		check(guild.has_notice() and adventure.world_guild_notice.visible, "delivery ready before " + action)
		var stack: Dictionary = game.player.items.filter(func(i): return i.type == q.item)[0]
		adventure._apply_item_action(adventure._top_modal(), action, stack, "tailor" if action == "sell" else "")
		check(not guild.has_notice() and not adventure.world_guild_notice.visible and not guild.complete(q), "clear stale guild notice immediately after " + action)
	game.player = saved
	game.log_entries.assign(logs)
	adventure.show_city()


func test_monthly_outpost_contracts() -> void:
	var saved: Dictionary = game.player.duplicate(true)
	var logs: Array = game.log_entries.duplicate()
	var guild := root.get_node("Guild")
	var is_outpost := func(q): return q.type == "camp"
	for city in [1, 4]:
		game.start(adventure.identity, city)
		game.player.adventurerRank = "D"
		var camp: Dictionary = guild.board().filter(func(q): return q.type == "camp" and not q.fort)[0]
		check(guild.accept(camp), "accept camp before monthly refresh")
		guild.on_kill(camp.kind, camp.id, 0)
		game._advance_days(31)
		var cards: Array = guild.board()
		check(cards.filter(func(q): return q.type == "camp" and not q.fort).size() == 1 and cards.has(camp) and camp.progress == 1, "carry over camp progress instead of duplicating the contract")

		# An older save can already contain an unaccepted duplicate for this month.
		var before_duplicate := cards.size()
		var board: Dictionary = guild.ledger().boards[str(city)]
		var duplicate: Dictionary = guild._offers(city, board.month).filter(func(q): return q.type == "camp" and not q.fort)[0]
		board.offers.append(duplicate)
		check(game.save_slot(3) == OK and game.load_slot(3), "restore cached outpost board")
		check(not guild.accept(duplicate) and guild.board().size() == before_duplicate, "reject cached duplicate even before opening the board")
		if city == 1:
			var fort: Dictionary = guild.board().filter(func(q): return q.type == "camp" and q.fort)[0]
			check(guild.accept(fort), "active camp does not block a fort")
			game.player.city = 2
			check(guild.board().filter(is_outpost).size() == 2, "other cities retain both outposts")
			game.player.city = city
			for i in int(fort.count):
				guild.on_kill(fort.kind, fort.id, i)
			game._advance_days(30)
			var sites: Array = guild.board().filter(is_outpost)
			check(sites.size() == 2 and not sites.has(camp) and sites.has(fort), "expired camp replaced while fort awaits report")
			check(guild.complete(fort) and guild.board().filter(is_outpost).size() == 1, "no duplicate after reporting the fort")
			game._advance_days(31)
			check(guild.board().filter(is_outpost).size() == 2, "reported fort available at next refresh")
	game.player = saved
	game.log_entries = logs


func test_guild_outposts() -> void:
	var saved: Dictionary = game.player.duplicate(true)
	var logs: Array = game.log_entries.duplicate()
	var guild := root.get_node("Guild")
	for city in [1, 4]:
		game.start(adventure.identity, city)
		game.player.adventurerRank = "D"
		for q: Dictionary in guild.board():
			if q.type == "camp":
				if not q.fort:
					q.count = 10
				check(guild.accept(q), "accept outpost contract")
		for region: Dictionary in guild.expeditions():
			var field: Control = load("res://scripts/expedition.gd").new()
			field.region = region
			field.size = Vector2(1920, 1080)
			root.add_child(field)
			field.set_process(false)
			var site: String = region.floors[0].outpost
			check(field.enemies.filter(func(e): return e.boss).size() == int(site == "fort"), "only the fort has a boss: " + site)
			var entry: Vector2 = field.position_on_map
			check(field.world_size == field.size and field.meadow.get_size() * 2 == field.size, "single screen " + site)
			check(field._open_segment(entry, field._city_exit_area().get_center()), "reachable return " + site)
			var grid: AStarGrid2D = field.navigation
			for enemy: Dictionary in field.enemies:
				check(field._passable(enemy.at) and field._clear_line(enemy.at, enemy.at), "open spawn " + site)
				check(not grid.get_id_path(field._tile_at(enemy.at), field._tile_at(entry)).is_empty(), "route to entry " + site)
				field.position_on_map = enemy.at
				field._update_camera()
				check(field.camera == Vector2.ZERO, "camera fixed " + site)
			if site == "fort":
				check(field._open_segment(entry, Vector2(680, 540)), "open gate")
				check(not field._clear_line(Vector2(336, 378), Vector2(660, 378)), "tower blocks shots")
				check(not field._passable(Vector2(1418, 265)), "hall blocks walking")
				var guard: Dictionary = field.enemies[1]
				guard.at = Vector2(660, 378)
				var outside := Vector2(336, 378)
				for step in 160:
					field.clock += 1.0 / 30
					field._pursue_point(guard, outside, 5.0)
					check(field._passable(guard.at), "guard avoids tower")
					if guard.at.distance_to(outside) < 1:
						break
				check(guard.at.distance_to(outside) < 1, "pursuit through gate")
			else:
				var red := site == "redcamp"
				var fire := Vector2(1010, 554) if red else Vector2(974, 512)
				var start := fire + Vector2.UP * 100
				var end := fire + Vector2.DOWN * 90
				check(not field._open_segment(start, end) and field._clear_line(start, end), "low fire blocks feet only")
				field.position_on_map = start
				field.skills.dash_direction = Vector2.DOWN
				field.skills.dash_left = 192.0
				field.skills.advance_dash(0.25)
				check(field.position_on_map.y < fire.y and field._passable(field.position_on_map), "dash stops at fire")
				check(not field._passable(Vector2(1000, 210)), "tent blocks walking")
				if site == "camp":
					field.position_on_map = Vector2(1250, 440)
					var exit_goal: Vector2 = field._city_exit_area().get_center()
					field._set_destination(exit_goal)
					check(field.waypoints.size() > 2, "return path around camp obstacles")
					field.position_on_map = field.walk_target
					field.walk_target = field.waypoints[0]
					field.waypoints.remove_at(0)
					var next: Vector2 = field.walk_target
					field._set_destination(exit_goal)
					check(field.walk_target == next, "repeat tap keeps next waypoint")
					field._set_destination(field.position_on_map)
					check(field.waypoints.is_empty(), "different destination replaces route")
			field.free()
	game.player = saved
	game.log_entries.assign(logs)


func check_meadow_paths(field: Control, label: String) -> void:
	var size: Vector2 = field.world_size
	var west := Vector2(145, size.y / 2)
	var east := Vector2(size.x - 145, size.y / 2)
	check(field.grassland != null and field.meadow.get_size() * 2 == size, "native meadow " + label)
	check(field._open_segment(west, west - Vector2(120, 0)) and field._open_segment(east, east + Vector2(120, 0)), "clear meadow gates " + label)
	check(field.obstacles == null and field.navigation == null, "open terrain without rock collisions " + label)
	for enemy: Dictionary in field.enemies:
		check(field._open_segment(west, enemy.home), "connected meadow spawn " + label)
	var meadow = field.grassland
	var visible: Array[Dictionary] = []
	meadow.sort_with_bushes(visible, Rect2(Vector2.ZERO, size))
	check(visible.size() == meadow.bushes.size() and not visible.is_empty(), "only bushes enter depth sort " + label)
	for prop: Dictionary in meadow.mushrooms:
		check(prop.kind == "Mushrooms" and prop not in visible, "mushrooms stay on ground " + label)
	for bush: Dictionary in visible:
		check(bush.kind in ["Bush", "BerryBush"], "only foliage remains " + label)
		var at: Vector2 = bush.at
		check(field._passable(at) and field._clear_line(at - Vector2.UP * 40, at + Vector2.UP * 40), "passable foliage " + label)
		if field.floor_index == 1:
			check(at.distance_to(size / 2) > 460, "open meadow arena " + label)
		# A small slime can be entirely under the leaves. Other bushes and
		# transparent corners must stay opaque, including flipped sprites.
		var bodies: Array[Rect2] = [Rect2(at - Vector2(14, 30), Vector2(28, 18))]
		check(meadow.bush_opacity(bush, bodies) == meadow.OCCLUDED_ALPHA, "reveal small actor " + label)
		bodies[0].position.x += 100
		bodies.append(Rect2(bush.dst.position, Vector2(6, 6)))
		check(meadow.bush_opacity(bush, bodies) == 1.0, "ignore adjacent actor and empty corner " + label)
		bodies.append(Rect2(at - Vector2(12, 40), Vector2(24, 38)))
		check(meadow.bush_opacity(bush, bodies) == meadow.OCCLUDED_ALPHA, "any covered actor fades foliage " + label)
		bodies.clear()
		check(meadow.bush_opacity(bush, bodies) == 1.0, "restore foliage after crossing " + label)
		var player := {"at": at - Vector2.DOWN, "kind": ""}
		var enemy := {"at": at, "kind": "goblin"}
		var ally := {"at": at + Vector2.DOWN, "kind": "slime", "companion": true}
		var order: Array[Dictionary] = [ally, enemy, player]
		meadow.sort_with_bushes(order, bush.dst)
		check(order.find(player) < order.find(bush) and order.find(bush) < order.find(enemy) and order.find(enemy) < order.find(ally), "bush crosses feet and loses ties " + label)
		player.at = at + Vector2.DOWN
		ally.at = at - Vector2.DOWN
		order.assign([player, ally])
		meadow.sort_with_bushes(order, bush.dst)
		check(order.find(ally) < order.find(bush) and order.find(bush) < order.find(player), "bush reverses order after crossing " + label)


func test_spider_skills(field: Control) -> void:
	var saved_hp: int = game.player.hp
	game.player.hp = 1000
	field.field_companions.clear()
	var origin := Vector2(1248, 410)
	field.position_on_map = origin + Vector2.LEFT * 140
	var spider: Dictionary = field._spawn("giant_spider", origin)
	var venom = spider.animal_skills
	field._tick_enemy(spider, 0)
	check(not venom.active(), "no instant spit on detection")
	field.clock = 0.25
	field._tick_enemy(spider, 0)
	check(venom.active() and venom.ready_at == 7.25, "spit after notice, seven second cooldown")
	field.clock = venom.impact - 0.01
	field._tick_enemy(spider, 0.79)
	check(field.venom_shots.is_empty(), "spit waits for charge")
	field.clock = venom.impact + 0.01
	field._tick_enemy(spider, 0.02)
	check(field.venom_shots.size() == 1, "one venom projectile")
	field.clock += 0.5
	field._tick_venom()
	field._tick_enemy(spider, 0.5)
	check(game.player.hp < 1000 and not field.player_poison.is_empty(), "projectile hits across a long frame")
	check(not venom.active() and not venom.try_skill(field, spider, 140), "spit stays on cooldown after recovery")
	var hp: int = game.player.hp
	var damage := maxi(1, floori(game.stats().hp * 0.01))
	var history: Array = field.combat_log.rows
	check(history.back().parts[1] == "중독" and "거대 거미" in history.back().parts[2], "poison onset shows immediately with source")
	var initial_count := history.size()
	field.clock += 0.5
	field._apply_poison({}, "거대 거미")
	check(history.size() == initial_count, "poison refresh is quiet")
	field._apply_bleed({}, "거대 칼날 거미")
	field.clock += 0.51
	field._tick_periodic_damage(field.player_poison, {}, "중독")
	check(game.player.hp == hp - damage and history.size() == initial_count + 1 and history.back().parts[1] == "출혈", "poison refresh keeps first tick, log shows only bleed onset")
	field._tick_periodic_damage(field.player_bleed, {}, "출혈")
	check(game.player.hp < hp - damage, "bleeding coexists with poison")
	field.clock += 4.5
	field._tick_periodic_damage(field.player_poison, {}, "중독")
	check(field.player_poison.is_empty() and game.player.hp == hp - 5 * damage - field.player_bleed.damage, "five poison ticks then expiry")
	field._tick_periodic_damage(field.player_bleed, {}, "출혈")
	check(field.player_bleed.is_empty() and game.player.hp == hp - 13 * damage, "eight bleed ticks and five poison ticks")
	check(history.size() == initial_count + 1, "ticks and expiry add no entries")
	field._tick_venom()
	field.clock = venom.ready_at
	check(venom.try_skill(field, spider, 140), "spit ready at cooldown boundary")
	field.clock += 1.2
	field._tick_enemy(spider, 1.2)
	field.skills.dodge_until = field.clock + 0.1
	field._tick_venom()
	check(field.venom_shots.is_empty() and field.player_poison.is_empty(), "dodging avoids poison")
	field.skills.dodge_until = 0
	field.position_on_map = origin + Vector2.DOWN * 310
	field.venom_shots.append(field.SpiderSkills.Venom.new(origin, field.position_on_map, -1, field.clock))
	field.clock += 0.8
	field._tick_venom()
	check(field.venom_shots.is_empty() and field.player_poison.is_empty(), "cave wall stops venom")
	field.position_on_map = origin + Vector2.LEFT * 140
	var ally: Dictionary = field.add_field_companion({"kind": "wolf", "hp": 200}, origin + Vector2.LEFT * 80)
	hp = game.player.hp
	field.venom_shots.append(field.SpiderSkills.Venom.new(origin, field.position_on_map, -1, field.clock))
	field.clock += 0.5
	field._tick_venom()
	check(game.player.hp == hp and ally.hp < 200 and not ally.get("poison", {}).is_empty(), "venom stops at first companion")
	var armor: Dictionary = field._spawn("armored_spider", origin)
	var run = armor.animal_skills
	field.position_on_map = origin + Vector2.DOWN * 120
	check(run.try_skill(field, armor, 120) and run.ready_at == field.clock + 9, "armored charge cooldown")
	check(run.distance >= 120 and run.distance < 370 and field._passable(origin + Vector2.DOWN * run.distance), "cave wall clips charge")
	field.clock = run.impact + 0.52
	field._tick_enemy(armor, 0.52)
	check(game.player.hp < hp and armor.at == origin + Vector2.DOWN * run.distance, "charge sweeps once up to advertised end")
	hp = game.player.hp
	field.clock += 0.7
	field._tick_enemy(armor, 0.7)
	check(game.player.hp == hp and not run.active(), "charge does not hit twice")
	field.clock = run.ready_at
	armor.at = origin
	field.position_on_map = origin + Vector2.LEFT * 140
	check(run.try_skill(field, armor, 140), "charge available again after nine seconds")
	field.position_on_map.y += 50
	field.clock = run.impact - 0.05
	field._tick_enemy(armor, 0.99)
	field.clock += 0.55
	field._tick_enemy(armor, 0.55)
	check(game.player.hp == hp, "stepping out of charge lane before launch avoids hit")
	var blade: Dictionary = field._spawn("blade_spider", origin)
	var slash = blade.animal_skills
	field.position_on_map = origin + Vector2.LEFT * 110
	check(not slash.try_skill(field, blade, 129) and slash.try_skill(field, blade, 110) and slash.ready_at == field.clock + 8, "slash range and cooldown")
	field.position_on_map = origin + Vector2.DOWN * 100
	var previous_hp: int = ally.hp
	field.clock = slash.impact + 0.13
	field._tick_enemy(blade, 0.13)
	check(ally.hp < previous_hp and game.player.hp == hp, "slash hits inside fan only, does not turn")
	field.clock += 1
	field._tick_enemy(blade, 1)
	field.clock = slash.ready_at
	slash.try_skill(field, blade, 100)
	field.skills.apply_status(blade, "기절", 0)
	field._tick_enemy(blade, 0)
	check(not slash.active() and slash.ready_at > field.clock, "stun interrupts windup without resetting cooldown")
	game.player.hp = saved_hp


func test_queen_mist(field: Control, origin: Vector2) -> void:
	var actor: Dictionary = field._spawn("queen_spider", origin, "", true)
	var cast = actor.animal_skills
	field.position_on_map = origin + Vector2.LEFT * 148
	field._tick_enemy(actor, 0)
	field.clock = cast.first_ready
	field._tick_enemy(actor, 0)
	check(cast.action == cast.Action.SWIPE, "first close attack uses the fan")
	field.clock = cast.next_attack
	field._tick_enemy(actor, 0)
	field._tick_enemy(actor, 0)
	check(cast.action == cast.Action.MIST and is_equal_approx(cast.impact, field.clock + 1.2), "mist warns after the first fan")
	check(is_equal_approx(cast.next_mist, field.clock + 12.0), "mist cooldown")
	check(is_equal_approx(cast.next_attack, cast.impact + 0.09 + 1.8), "mist recovery from hit")
	var ally: Dictionary = field.add_field_companion({"kind": "wolf", "hp": 200}, origin + Vector2.RIGHT * 110)
	var outside: Dictionary = field.add_field_companion({"kind": "wolf", "hp": 200}, origin + Vector2.DOWN * 149)
	var hp: int = game.player.hp
	field.clock = cast.impact - 0.01
	field._tick_enemy(actor, 0.01)
	check(actor.at == origin and hp == game.player.hp and field.player_poison.is_empty(), "stationary mist warning is safe")
	field.clock = cast.impact + 0.1
	field._tick_enemy(actor, 0.11)
	check(game.player.hp < hp and not field.player_poison.is_empty(), "mist poisons player on boundary")
	check(ally.hp < 200 and not ally.get("poison", {}).is_empty() and outside.hp == 200, "mist hits behind but outside companion is safe")
	hp = game.player.hp
	var expiry: float = field.player_poison.until
	field.clock = cast.impact + 0.77
	field._tick_enemy(actor, 0.67)
	check(not cast.active() and game.player.hp == hp and field.player_poison.until == expiry, "fading mist has no repeated hits")
	field.field_companions.clear()
	field.player_poison.clear()
	# Isolate the cooldown and dodge checks from other specials.
	cast.next_mass = field.clock + 60
	cast.next_rain = field.clock + 60
	cast.first_brood = INF
	field.clock = cast.next_attack
	field._tick_enemy(actor, 0)
	check(cast.action == cast.Action.SWIPE, "mist on cooldown yields to swipe")
	cast.cancel()
	field.clock = cast.next_mist
	field._tick_enemy(actor, 0)
	check(cast.action == cast.Action.MIST, "mist becomes available again")
	field.skills.dodge_until = cast.impact + 0.2
	field.clock = cast.impact + 0.8
	field._tick_enemy(actor, 0.8)
	check(game.player.hp == hp and field.player_poison.is_empty(), "dash across mist impact avoids damage even on slow frame")
	field.skills.dodge_until = 0


func test_queen_skills(field: Control, queen: Dictionary) -> void:
	var saved_hp: int = game.player.hp
	game.player.hp = 2000
	field.field_companions.clear()
	field.skills.dodge_until = 0
	var origin: Vector2 = queen.at
	var cast = queen.animal_skills
	field.position_on_map = origin + Vector2.RIGHT * 205
	field.clock = cast.first_ready
	field._tick_enemy(queen, 0.01)
	check(cast.action == cast.Action.SPIT and not queen.has("strike"), "queen uses spit at range")
	field.clock = cast.impact + 0.01
	field._tick_enemy(queen, 0.01)
	check(field.venom_shots.size() == 1, "one aimed venom shot")
	field.clock += 0.4
	field._tick_venom()
	check(game.player.hp < 2000 and not field.player_poison.is_empty(), "queen venom hits and poisons")
	field.venom_shots.clear()
	field.player_poison.clear()
	field.position_on_map = origin + Vector2.LEFT * 80
	field.clock = cast.next_attack
	field._tick_enemy(queen, 0.01)
	check(cast.action == cast.Action.SWIPE, "queen uses fan instead of contact attack")
	var hp: int = game.player.hp
	field.position_on_map = origin + Vector2.RIGHT * 80
	field.clock = cast.impact + 0.65
	field._tick_enemy(queen, 0.65)
	check(game.player.hp == hp, "queen fan direction locked")
	field.clock = maxf(cast.next_mass, cast.next_attack)
	field._tick_enemy(queen, 0)
	check(cast.action == cast.Action.MASS and cast.next_mass == field.clock + 14, "mass cast priority and cooldown")
	check(is_equal_approx(cast.impact, field.clock + 1.3) and is_equal_approx(cast.next_attack, cast.impact + 3.0), "mass timing")
	field.clock = cast.impact - 0.02
	field._tick_enemy(queen, 0.1)
	check(field.venom_shots.is_empty(), "mass windup")
	for wave in 6:
		field.clock = cast.impact + wave * 0.3
		field._tick_enemy(queen, 0.3)
		check(field.venom_shots.size() == (wave + 1) * 12, "12 shots per wave")
		for i in 12:
			var shot = field.venom_shots[wave * 12 + i]
			var ray := Vector2.from_angle(deg_to_rad(i * 30 + wave * 4))
			check(shot.direction.is_equal_approx(ray) and shot.speed == 230.0, "mass shot direction and speed")
	field.clock += 1
	field._tick_enemy(queen, 1)
	field._tick_venom()
	check(game.player.hp < hp, "mass hit even on slow frame")
	field.venom_shots.clear()
	field.player_poison.clear()
	# The first available slot after the volley goes to brood, even at full HP.
	check(is_equal_approx(cast.first_brood, cast.first_ready + 6.75), "first brood after seven seconds of combat")
	field.clock = maxf(cast.first_brood, cast.next_attack)
	field._tick_enemy(queen, 0)
	var laid: float = field.clock
	check(cast.action == cast.Action.BROOD and is_equal_approx(cast.impact, laid + 1.2), "brood cast at full HP")
	field.clock = cast.impact - 0.01
	field._tick_enemy(queen, 0)
	check(queen.flights.is_empty() and cast.rain.is_empty(), "brood windup excludes other skills")
	field.clock = cast.impact
	field._tick_enemy(queen, 0)
	check(queen.flights.size() == 3 and field.enemies.size() == 1, "airborne eggs cannot be hit")
	check(cast.Brood.available(field, queen) == 1, "in-flight eggs reserve slots")
	field.clock = cast.next_attack
	field._tick_enemy(queen, 0)
	check(field.enemies.size() == 4 and field.enemies[-1].hp == 25, "three eggs land")
	check(cast.action == cast.Action.RAIN and cast.next_rain == field.clock + 16 and cast.rain.size() == 4, "only first wave targets now")
	var point: Vector2 = cast.rain.front().at
	var when: float = cast.rain.front().when
	check(is_equal_approx(when, field.clock + 1), "rain gives one second warning")
	field.position_on_map = origin + Vector2.RIGHT * 350
	field.clock = cast.next_wave
	field._tick_enemy(queen, 0)
	check(cast.rain.size() == 8 and cast.rain[0].at == point and cast.rain[0].when == when, "warned targets never move")
	for i in [4, 5]:
		check(cast.rain[i].at.distance_to(field.position_on_map) <= 150, "next wave reacquires moved target")
	field.position_on_map = point
	hp = game.player.hp
	field.clock = when - 0.01
	field._tick_enemy(queen, 0.01)
	check(game.player.hp == hp, "rain warning safe")
	field.clock += 0.02
	field._tick_enemy(queen, 0.02)
	check(game.player.hp < hp and not field.player_poison.is_empty(), "rain impact deals poison damage")
	for wave in 3:
		field.clock = cast.next_wave
		field._tick_enemy(queen, 0)
	check(cast.rain.size() == 20, "five waves of four")
	for drop in cast.rain:
		check(drop.at.distance_to(origin) + drop.radius <= 600.01 and field._passable(drop.at), "rain extent and valid floor")
	cast.cancel()
	field.player_poison.clear()
	var egg: Dictionary = field.enemies[-1]
	field._deal_damage(egg, 99)
	field.clock = laid + 6
	for i in range(1, 4):
		field._tick_enemy(field.enemies[i], 0)
	check(egg.hp <= 0 and field.enemies[1].hp == 190 and not field.enemies[1].has("egg"), "broken egg stays dead, surviving egg hatches")
	check(cast.Brood.available(field, queen) == 2, "hatchlings keep their slots")
	queen.hp = 729
	check(not cast._brood_ready(queen, laid + 13.99) and cast._brood_ready(queen, laid + 14), "phase one brood cooldown")
	queen.hp = 728
	check(not cast._brood_ready(queen, laid + 11.99) and cast._brood_ready(queen, laid + 12), "phase two brood cooldown")
	field.clock = laid + 12
	field.position_on_map = origin + Vector2.LEFT * 220
	field._tick_enemy(queen, 0)
	field.clock = cast.impact
	field._tick_enemy(queen, 0)
	check(queen.flights.size() == 2 and cast.Brood.available(field, queen) == 0, "clutch fits remaining slots")
	cast.next_mass = INF
	cast.next_rain = INF
	queen.hp = 520
	field.clock = laid + 24
	for i in 3:
		field._tick_enemy(queen, 0)
		check(cast.action == cast.Action.SPIT, "full brood yields to aimed spit")
		field.clock = cast.impact
		field._tick_enemy(queen, 0)
		check(field.venom_shots.size() == (3 if i == 2 else 1), "every third low HP spit fans out")
		if i == 2:
			for j in 3:
				check(is_equal_approx(cast.aim.angle_to(field.venom_shots[j].direction), deg_to_rad(15 * (j - 1))), "spit fan angle")
		field.venom_shots.clear()
		field.clock = cast.next_attack
	# A second queen in the test arena owns separate slots. Cancelling the
	# windup must never release eggs or queue a second special.
	var other: Dictionary = field._spawn("queen_spider", origin, "", true)
	var other_cast = other.animal_skills
	other_cast.engage(field.clock - 7.0)
	check(other_cast.Brood.available(field, other) == 4, "brood cap belongs to the individual queen")
	check(other_cast.try_skill(field, other, 220) and other_cast.action == cast.Action.BROOD, "independent brood windup")
	other_cast.cancel()
	other_cast.advance(field, other, 2.0)
	check(not other.has("flights") and not other_cast.active(), "interrupted brood has no launch")
	test_queen_mist(field, origin)
	field._enter_floor(1, true)
	field._enter_floor(2, false)
	queen.hp = 1
	field._tick_enemy(queen, 0)
	check(field.enemies.size() == 6 and queen.flights.is_empty(), "floor reset does not replay broods")
	var was_testing: bool = field.testing
	field.testing = true
	field._deal_damage(queen, 1)
	field._tick_enemy(queen, 0)
	check(field.enemies.size() == 6 and field.enemies[-1].hp == 0, "no egg at death and unhatched eggs removed")
	field.testing = was_testing
	game.player.hp = saved_hp


func test_spider_cave() -> void:
	var armor: Dictionary = game.data.monsters.armored_spider
	var blade: Dictionary = game.data.monsters.blade_spider
	check(armor.monsterCode == "GiantArmoredSpider" and armor.max == 304 and armor.damage == 39 and armor.defense == 40 and armor.magicDefense == 24, "armored spider sheet and trait")
	check(blade.monsterCode == "GiantBladeSpider" and blade.max == 194 and blade.damage == 59 and blade.defense == 20 and blade.magicDefense == 16, "blade spider sheet and trait")
	for monster in [armor, blade]:
		check(monster.level == 135 and monster.grade == "D" and monster.tameable and is_equal_approx(monster.attackInterval, 0.8), "D-grade spider settings")
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions.filter(func(r): return r.id == "spider_cave")[0]
	root.add_child(field)
	field.set_process(false)
	test_spider_skills(field)
	check(field.region.floors.size() == 3, "three spider cave floors")
	for floor_index in field.region.floors.size():
		field._enter_floor(floor_index, false)
		var entry: Vector2 = field.position_on_map
		var grid: AStarGrid2D = field.navigation
		check(field.obstacles != null and field.meadow.get_size() * 2 == field.world_size, "cave art and collision scale")
		check(field._passable(entry) and field._open_segment(entry, Vector2(35, 900)), "walkable west stairs")
		check(not field._passable(Vector2(160, 120)), "rock is solid")
		for enemy: Dictionary in field.enemies:
			var route := grid.get_point_path(field._tile_at(enemy.at), field._tile_at(entry))
			check(field._passable(enemy.at) and not route.is_empty(), "cave spawn connected to entrance")
			for step in range(1, route.size()):
				check(field._open_segment(route[step - 1], route[step]), "cave route clears walls")
		if floor_index == 2:
			check(field.enemies.size() == 1 and field.enemies[0].boss and field.enemies[0].kind == "queen_spider", "queen alone on final floor")
			var queen: Dictionary = field.enemies[0]
			var stats: Dictionary = game.data.monsters.queen_spider
			check(queen.hp == 1040 and stats.level == 282 and stats.grade == "B" and not stats.tameable, "queen sheet identity and health")
			check(stats.damage == 77 and stats.magicAttack == 97 and stats.defense == 50 and stats.magicDefense == 40 and stats.attackInterval == 0.8, "queen combat stats")
			field._tick_enemy(queen, 6.0)
			check(queen.at == field.world_size / 2 and queen.animal.run_frames.size() == 8, "queen waits at centre")
			for i in 16:
				check(field._open_segment(queen.at, queen.at + Vector2.from_angle(TAU * i / 16) * 500), "clear combat arena")
			field.position_on_map = queen.at + Vector2.LEFT * 200
			field._tick_enemy(queen, 0.1)
			check(is_equal_approx(queen.home.x - queen.at.x, 17.25) and queen.animal.moving, "queen starts pursuit")
			test_queen_skills(field, queen)
			continue
		field._set_destination(Vector2(2360, 900))
		check(not field.waypoints.is_empty() and field.waypoints[-1] == Vector2(2360, 900), "route around rock to east stairs")
		check(not field._clear_line(entry, Vector2(2360, 900)), "cave walls block straight shots")
		check(field.enemies.size() == 10, "ten spiders per outer floor")
		var spiders: Array = field.enemies.filter(func(e): return e.kind == "giant_spider")
		var blades: Array = field.enemies.filter(func(e): return e.kind == "blade_spider")
		check(blades.size() == 3 and blades.all(func(e): return e.has("animal") and e.hp == 194), "blade spiders on cave floor " + str(floor_index + 1))
		var armored: Array = field.enemies.filter(func(e): return e.kind == "armored_spider")
		check(armored.size() == 2 and armored.all(func(e): return e.has("animal") and e.hp == armor.max), "armored spiders on cave floor " + str(floor_index + 1))
		check(spiders.size() == 5 and spiders.all(func(e): return e.has("animal") and e.hp == 190), "giant spiders on cave floor " + str(floor_index + 1))
	field.free()


func test_field_spawns() -> void:
	test_spider_cave()
	var count := 0
	var forests := 0
	for region: Dictionary in game.data.regions:
		if region.id == "woodland" or region.id.begins_with("woodland_"):
			forests += 1
			test_region_bosses(region, true)
			continue
		if region.get("terrain") != "grassland":
			check(not region.has("bossPool"), "other regions keep their original spawns")
			continue
		var brown: bool = region.id == "madris_grassland"
		if not brown:
			count += 1
			test_region_bosses(region, false)
		var field: Control = load("res://scripts/expedition.gd").new()
		field.region = region
		root.add_child(field)
		var initial_ground: PackedByteArray = field.meadow.get_image().get_data()
		check(field.region_boss.is_empty() == brown, "only brown grassland keeps its fixed boss")
		for index in region.floors.size():
			field._enter_floor(index, false)
			var playable := Rect2(Vector2.ZERO, field.world_size)
			var arena: bool = not brown and index == 1
			check(playable.size == (Vector2(1680, 1260) if arena else Vector2(2400, 1800)), "grassland floor dimensions")
			if not brown:
				check_meadow_paths(field, region.id + str(index))
			else:
				check(field.grassland == null and field.ground_tile_size == 32 and field.meadow == field.GRASSLAND_ATLAS, "brown grassland unchanged")
				check(field.enemies.size() == 16 and field.enemies.all(func(e): return e.kind == ("giant_warg" if e.boss else "warg")), "brown grassland population unchanged")
			var left_entry: Vector2 = field.position_on_map
			var right_entry := Vector2(playable.size.x - left_entry.x, left_entry.y)
			for enemy: Dictionary in field.enemies:
				var radius: float = field.BOSS_DETECTION_DISTANCE if enemy.boss else field.DETECTION_DISTANCE
				check(enemy.home.distance_to(left_entry) > radius and enemy.home.distance_to(right_entry) > radius, "safe grassland entrances in " + region.id)
				check(playable.has_point(enemy.home) and playable.encloses(field._enemy_bounds(enemy)), "spawn and respawn inside " + region.id)
		if not brown:
			field.terrain_seed += 1
			field._enter_floor(0, true)
			check(field.meadow.get_image().get_data() == initial_ground, "terrain independent of outing seed " + region.id)
		field.free()
	check(count == 9 and forests == 6, "nine grasslands and six woodlands use the two-map progression")


func test_orc_forest() -> void:
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions.filter(func(r): return r.id == "orc_forest")[0]
	check(game.city(field.region.city).name == "힐렌우드" and field.region.maps == 1 and field.region.floors.size() == 1, "Hilenwood has one orc forest map")
	root.add_child(field)
	field.set_process(false)
	check_forest_paths(field)
	check(field.enemies.size() == 18, "orc forest population")
	for enemy: Dictionary in field.enemies:
		check(enemy.kind == "orc" and enemy.has("dash"), "forest orc knows dash")
		var unit = enemy.humanoid
		check(field._passable(enemy.at), "orc spawns clear of trees")
		check(enemy.at.distance_to(field.position_on_map) > field.DETECTION_DISTANCE, "orc spawns outside detection range")
		check(unit.weapon == "orc_greatsword" and unit.offhand.is_empty() and not unit.ranged, "orc wields one greatsword")
		check(unit.sprite().path == "Weapons/two_sword/OrcGreatsword" and unit.sprite().y == 13, "orc greatsword grip")
	var orc = field.enemies[0].humanoid
	for frame in 8:
		orc.walking = frame >= 4
		orc.motion = frame % 4
		check(orc.body().resource_path.ends_with("/Orc/%d.png" % (frame + 1)), "orc idle and walk frames")
		var y: int = field.AdventurerPreview.body_bob(frame % 4, orc.walking) - 11
		for side in [-1, 1]:
			orc.facing = side
			var grip: Transform2D = field.FieldWeapon.pose(orc.center(Vector2.ZERO), Vector2.RIGHT * side, side, -1, false, false)
			check(grip.origin == Vector2(side * 11, y) * 2, "orc hands match wider stance on both sides")
	check(orc.body_bounds(Vector2.ZERO).end.y < 0, "orc shadow excluded from hitbox")
	var actor: Dictionary = field.enemies[0]
	field.position_on_map = actor.at + Vector2(120, 0)
	var start: float = field.clock
	field._tick_enemy(actor, 0)
	check(actor.dash.active() and actor.dash.fx.silhouette == orc.body(), "orc dashes on detection")
	check(actor.dash.ready_at == start + 7 and field._hit(actor, 10, false) == 0, "orc dash cooldown and dodge")
	field.clock = start + 0.1
	field._tick_enemy(actor, 0.1)
	check(is_equal_approx(actor.at.distance_to(field.position_on_map), 48) and not actor.dash.active(), "orc stops at sword range")
	field.clock = start + 0.2
	field._tick_enemy(actor, 0.1)
	check(orc.duration == 0, "orc recovers before swinging")
	field.clock = start + 0.3
	field._tick_enemy(actor, 0.1)
	check(orc.duration > 0, "orc starts greatsword swing after recovery")
	field.position_on_map = Vector2(field.world_size.x - 40, field.world_size.y / 2)
	field._process(0)
	check(field.floor_index == 0 and not field._is_exit(), "east edge stays on the only map")
	field.position_on_map = Vector2(50, field.world_size.y / 2)
	check(field._is_exit(), "west edge returns to Hilenwood")
	for direction in 8:
		var unit = field.FieldHumanoid.new("orc")
		var target := Rect2(Vector2.RIGHT.rotated(direction * TAU / 8) * 48 - Vector2(12, 46), Vector2(24, 46))
		var hits := 0
		for tick in 60:
			if unit.advance(Vector2.ZERO, Vector2.ZERO, target, true, 0.01):
				hits += 1
		check(hits == 1, "orc greatsword hits only once, direction %d" % direction)
	field.free()


func test_spider_hits(field: Control, origin: Vector2) -> void:
	var saved_hp: int = game.player.hp
	check(field.MonsterAttack.SPIDER_STATUS_CHANCE == 30, "spider chance per contact")
	var foe: Dictionary = field._spawn("slime_king", origin)
	field.enemies.append(foe)
	for kind in ["giant_spider", "armored_spider", "blade_spider"]:
		var actor: Dictionary = field._spawn(kind, origin + Vector2(32, 0))
		var expected: String = {"giant_spider": "", "armored_spider": "기절", "blade_spider": "출혈"}[kind]
		for mode in ["dodge", "player", "tamed"]:
			var applied := 0
			for i in 100:
				field.clock += 5.0
				field.skills.dodge_until = field.clock + 1 if mode == "dodge" else 0
				field.player_stun_until = 0.0
				field.player_bleed.clear()
				foe.erase("status")
				foe.hp = 1000
				game.player.hp = 1000
				actor.strike = field.MonsterAttack.new(actor, origin, origin, field.clock, foe if mode == "tamed" else {})
				field.clock += 0.11
				field._advance_strike(actor, 0.11)
				var actual: String = foe.status.keys()[0] if foe.has("status") else ""
				if mode != "tamed":
					actual = "기절" if field.clock < field.player_stun_until else ("" if field.player_bleed.is_empty() else "출혈")
				if mode == "dodge":
					check(game.player.hp == 1000 and actual.is_empty(), kind + " no effect on dodge")
				if not actual.is_empty():
					applied += 1
					check(actual == expected, kind + " correct status on " + mode)
			if mode != "dodge" and not expected.is_empty():
				check(applied > 0 and applied < 100, kind + " sometimes applies status on " + mode)
	field.enemies.erase(foe)
	field.effects.clear()
	field.player_stun_until = 0.0
	field.player_bleed.clear()
	game.player.hp = saved_hp


func check_monster_equipment(field: Control, at: Vector2) -> void:
	# Expected totals include traits once, the selected weapon, armor and any shield or arrows.
	for row in [
		["goblin", "axe", 7, 0, 0], ["goblin", "mace", 8, 0, 0], ["goblin", "bow", 11, 0, 0],
		["hobgoblin", "", 28, 4, 0], ["orc", "", 58, 40, 26],
		["bandit", "bandit_sword", 11, 12, 2], ["bandit", "bow", 13, 12, 2],
		["bandit_leader", "", 27, 38, 12],
		["red_hood_bandit", "bandit_curved_sword", 17, 58, 24],
		["red_hood_bandit", "bandit_axe", 20, 58, 24],
		["red_hood_bandit", "militia_bow", 23, 50, 24],
		["red_hood_bandit_leader", "", 53, 70, 38],
		["skeleton", "", 19, 50, 20], ["skeleton_elite", "", 33, 55, 22],
		["skeleton_knight", "", 80, 64, 32], ["death_knight", "", 135, 210, 168],
		["gnoll", "iron_mace", 61, 30, 14], ["gnoll", "doubleheaded_axe", 50, 30, 14],
		["lizardman", "", 35, 20, 18],
	]:
		var actor: Dictionary = field._spawn(row[0], at, row[1])
		var stats: Dictionary = actor.combat
		check(stats.damage == row[2] and stats.defense == row[3] and stats.magicDefense == row[4], "equipped stats " + row[0] + " " + row[1])
	var soldier: Dictionary = field._spawn("skeleton", at)
	var physical: int = field._direct_hit(soldier, 40, false).base
	var magic: int = field._direct_hit(soldier, 40, true).base
	check(physical in range(16, 20) and magic in range(24, 30), "physical and magical hits use equipped defenses")
	var archer: Dictionary = field._spawn("red_hood_bandit", at, "militia_bow")
	field._fire_monster_arrow(archer)
	field._equip_monster(archer, "bandit_axe")
	check(field.shots.back().attacker.damage == 23 and archer.combat.damage == 20 and archer.combat.defense == 58, "shot keeps original bow damage after reroll")
	field.shots.clear()
	check(game.data.monsters.red_hood_bandit.damage == 6 and game.data.monsters.red_hood_bandit.defense == 28, "base stats unchanged across variants")
	var ally: Dictionary = field.add_field_companion({"kind":"skeleton", "hp":200}, at)
	field._hit_companion(ally, {"damage":40}, 1.0)
	check(ally.hp in range(181, 185) and ally.combat.damage == 19, "companion keeps its equipment")
	field.field_companions.clear()

	var goblin: Dictionary = field._spawn("goblin", at + Vector2(120, 0), "bow")
	goblin.behavior = field.Behavior.CHASE
	field._tick_enemy(goblin, 0.0)
	field._tick_enemy(goblin, field.FieldHumanoid.DRAW_TIME + 0.01)
	check(field.shots.size() == 1 and field.shots[0].enemy_kind == "goblin" and field.shots[0].attacker.damage == 11, "wild goblin draws and fires its shortbow")
	field.shots.clear()
	var target: Dictionary = field._spawn("slime", at + Vector2(180, 0))
	field.enemies.append(target)
	field.add_field_companion({"kind":"goblin", "hp":50, "weapon":"bow"}, at)
	var before: int = game.player.hp
	field._tick_companions(0.0)
	check(field.shots.is_empty() and field.field_companions[0].humanoid.duration == 0, "passive archers wait for engagement")
	field.provoke(target, 3.0)
	field._tick_companions(0.0)
	field._tick_companions(field.FieldHumanoid.DRAW_TIME + 0.01)
	check(field.shots.size() == 1 and field.shots[0].get("companion", false) and target.hp == 28, "tamed goblin fires at range without immediate damage")
	field._tick_shots(0.5)
	check(target.hp < 28 and game.player.hp == before and field.shots.is_empty(), "companion arrow hits the enemy only")
	field.field_companions.clear()
	field.enemies.clear()


func test_monster_attacks() -> void:
	test_orc_forest()
	var old_hp: int = game.player.hp
	game.player.hp = 1000
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions[0].duplicate(true)
	root.add_child(field)
	field.set_process(false)
	field.enemies.clear()
	field.field_companions.clear()
	field.floor_data.trees = []
	var origin := Vector2(1200, 900)
	field.position_on_map = origin
	check_monster_equipment(field, origin)
	for kind in ["slime", "slime_king", "wolf", "gray_wolf", "boar", "redmane_boar", "giant_spider", "armored_spider", "blade_spider"]:
		var start: float = field.clock + 2
		field.clock = start
		var feet := origin + Vector2(32, 0)
		var actor: Dictionary = field._spawn(kind, feet, "", kind in ["slime_king", "gray_wolf", "redmane_boar"])
		var hp: int = game.player.hp
		field._tick_enemy(actor, 0)
		check(actor.has("strike") and game.player.hp == hp, kind + " prepares contact")
		var strike = actor.strike
		var separate_shadow: bool = kind in ["redmane_boar", "giant_spider", "armored_spider", "blade_spider"]
		var bar: Vector2 = field._enemy_health_bar_anchor(actor)
		var expected: Texture2D
		if kind in ["wolf", "gray_wolf"]:
			expected = field.MonsterAttack.CLAWS
		elif kind in ["slime", "slime_king", "giant_spider", "armored_spider"]:
			expected = field.MonsterAttack.WAVE
		elif kind == "blade_spider":
			expected = field.FieldWeapon.SLASH_FRAMES[0]
		check(strike.texture == expected and strike.frame(start) == -1, kind + " selects the family effect")
		field.clock = start + 0.08
		field._tick_enemy(actor, 0.08)
		check(field.MonsterAttack.offset(actor, field.clock, field.OBJECT_SCALE) == Vector2(-6, 0) and actor.at == feet, kind + " visual lunge only")
		if separate_shadow:
			check(field._shadow_anchor(actor) == feet + Vector2(-6, 0), kind + " shadow follows contact")
			check(field._enemy_health_bar_anchor(actor) == bar and field._visual_feet(actor) == feet, kind + " stable bar and hitbox origin")
		check((strike.frame(field.clock) >= 0) == (expected != null) and game.player.hp == hp, kind + " impact begins at full extension")
		field.clock = start + 0.10
		field._tick_enemy(actor, 0.02)
		var after: int = game.player.hp
		check(after < hp and strike.resolved, kind + " hits on contact")
		field.clock = start + 0.25
		field._tick_enemy(actor, 0.15)
		check(field.MonsterAttack.offset(actor, field.clock, field.OBJECT_SCALE) == Vector2.ZERO and actor.at == feet, kind + " returns in place")
		if separate_shadow:
			check(field._shadow_anchor(actor) == feet, kind + " shadow returns with body")
		field.clock = start + 0.32
		field._tick_enemy(actor, 0.07)
		check(not actor.has("strike") and game.player.hp == after, kind + " clears effect without a second hit")
	test_spider_hits(field, origin)
	for kind in ["goblin", "hobgoblin", "bandit", "bandit_leader", "red_hood_bandit_leader", "skeleton", "skeleton_elite", "skeleton_knight", "death_knight", "orc"]:
		var boss: bool = kind in ["hobgoblin", "bandit_leader", "red_hood_bandit_leader", "skeleton_knight", "death_knight"]
		var heavy: bool = boss or kind in ["skeleton_elite", "orc"]
		var actor: Dictionary = field._spawn(kind, origin + Vector2(48, 0), "bandit_sword" if kind == "bandit" else "axe", boss)
		if kind in ["bandit", "bandit_leader"]:
			var fighter = actor.humanoid
			check(fighter.look.helmet == ("BanditLeaderSpangenhelm" if heavy else "GambesonCoif"), kind + " helmet")
			check(fighter.look.armor == ("ChainMail" if heavy else "BanditLeatherArmor"), kind + " armor")
			check(fighter.weapon == ("bandit_longsword" if heavy else "bandit_sword"), kind + " sword")
			check(fighter.frames.size() == 8 and fighter.hand == field.FieldHumanoid.BANDIT_HAND, kind + " player parts")
		if kind in ["hobgoblin", "skeleton", "skeleton_elite", "skeleton_knight", "orc"]:
			var unit = actor.humanoid
			var folder := "Hobgoblin" if kind == "hobgoblin" else ("Orc" if kind == "orc" else "Skeleton")
			var base := "/%s/Hand1.png" % folder
			var sword := "/%s/Hand2.png" % folder
			check(unit.grip_hand(unit.sprite()).resource_path.ends_with(sword if heavy else base), kind + " equipped hands")
			check(unit.grip_hand({}).resource_path.ends_with(base), kind + " unarmed bestiary hands")
			check(unit.grip_hand({"family":"two_spear","equip_type":2}).resource_path.ends_with(base), kind + " other two-handed equipment")
			var blade: Dictionary = field.FieldHumanoid.DEFAULT_SPRITES.footman_longsword_new
			check(unit.grip_hand(blade).resource_path.ends_with(sword), kind + " offline longsword hands")
			var art = game.texture("resource/Sprites/" + blade.path + ".png")
			check(field.AdventurerPreview.field_palm(art, blade) == Vector2.ZERO
				and field.AdventurerPreview.support_offset(blade) == Vector2(0, 3), kind + " player sword grips")
		if kind in ["skeleton", "skeleton_elite", "skeleton_knight"]:
			var soldier = actor.humanoid
			if kind == "skeleton_knight":
				check(soldier.weapon == "skeleton_knight_greatsword" and soldier.offhand.is_empty(), "knight greatsword")
			elif kind == "skeleton_elite":
				check(soldier.weapon == "footman_longsword_new" and soldier.offhand.is_empty(), "elite wields only the two-handed longsword")
			else:
				check(soldier.weapon == "broadsword" and soldier.sprite().path.ends_with("/Broadsword") and soldier.offhand == "kite_shield", "skeleton loadout")
			check(soldier.frames.size() == 8 and soldier.hand == field.FieldHumanoid.SKELETON_HAND
				and soldier.look.head == "Monster/Skeleton/Head" and soldier.look.armor == ("PlateArmor" if kind == "skeleton_knight" else "ChainMail"), "shared skeleton parts")
			check(soldier.look.get("helmet", "") == ("KettleHat" if kind == "skeleton_elite" else ""), "only the elite wears a kettle hat")
		if kind == "bandit_leader":
			actor.technique.ready_at = field.clock + 8.0  # Exercise the regular attack between spins.
		field._tick_enemy(actor, 0)
		var attack = actor.humanoid.swing
		if kind == "death_knight":
			check(is_equal_approx(actor.humanoid.cooldown, 0.86), "death knight uses the equipped sword interval")
		check(attack.heavy == heavy, kind + " matches the player weapon class")
		check(is_equal_approx(attack.start * actor.humanoid.duration, 0.15 if heavy else 0.06), kind + " matches player windup")
		check(is_equal_approx((attack.end - attack.start) * actor.humanoid.duration, 0.075 if heavy else 0.05), kind + " matches player cut")
		field._tick_enemy(actor, actor.humanoid.duration * 0.42)
		check(actor.humanoid.landed and actor.humanoid.contact.is_finite(), kind + " hits during the player cut")
		check(field.MonsterAttack.offset(actor, field.clock, field.OBJECT_SCALE) == Vector2.ZERO and not actor.has("strike"), kind + " uses only the player swing")
		actor.humanoid.stop_attack()
		check(field.MonsterAttack.offset(actor, field.clock, field.OBJECT_SCALE) == Vector2.ZERO, kind + " stops cleanly")
	for weapon in ["bandit_curved_sword", "bandit_axe", "militia_bow"]:
		var ranged: bool = weapon == "militia_bow"
		var actor: Dictionary = field._spawn("red_hood_bandit", origin + Vector2(140 if ranged else 48, 0), weapon)
		var fighter = actor.humanoid
		check(fighter.look.armor == "ChainMail" and fighter.look.helmetPath == "Monster/RedHoodBandit/Helmet"
			and fighter.frames.size() == 8, "red hood outfit " + weapon)
		check(fighter.weapon == weapon and fighter.ranged == ranged and fighter.offhand == ("" if ranged else "kite_shield"), "red hood loadout " + weapon)
		if not ranged:
			field._tick_enemy(actor, 0)
			field._tick_enemy(actor, fighter.duration * 0.42)
			check(fighter.landed, "red hood melee contact " + weapon)
	for kind in ["bandit", "red_hood_bandit"]:
		var bow := "bow" if kind == "bandit" else "militia_bow"
		var enemy: Dictionary = field._spawn(kind, origin - Vector2(140, 0), bow)
		var arrows: int = game.arrow_count()
		for shot in 4:
			field._tick_enemy(enemy, 0.33)
			check(field.shots.size() == 1 and field.shots[0].enemy_kind == kind, "renewable monster arrows " + kind)
			field._tick_shots(0.4)
			field._tick_enemy(enemy, 1.5)
			check(field.shots.is_empty() and game.arrow_count() == arrows, "independent monster cooldown and ammo " + kind)
	var archer: Dictionary = field._spawn("bandit", origin - Vector2(140, 0), "bow")
	var before_arrow: int = game.player.hp
	field._tick_enemy(archer, 0.16)
	check(archer.humanoid.ranged and archer.humanoid.duration > 0 and field.shots.is_empty(), "bandit draws shortbow")
	field._tick_enemy(archer, 0.17)
	check(field.shots.size() == 1 and game.player.hp == before_arrow and not archer.has("strike"), "bandit releases one arrow")
	field._tick_shots(0.4)
	check(field.shots.is_empty() and game.player.hp < before_arrow, "bandit arrow hits the player in flight")
	field._tick_enemy(archer, 0.4)
	check(field.shots.is_empty(), "bandit respects shortbow cooldown")
	before_arrow = game.player.hp
	field._fire_monster_arrow(archer)
	field.skills.dodge_until = field.clock + 1
	field._tick_shots(0.4)
	check(field.shots.is_empty() and game.player.hp == before_arrow, "bandit arrow can be dodged")
	field.skills.dodge_until = 0
	for action in ["leave", "dodge", "stun"]:
		var actor: Dictionary = field._spawn("wolf", origin + Vector2(32, 0))
		var hp: int = game.player.hp
		field._tick_enemy(actor, 0)
		match action:
			"leave": field.position_on_map = origin - Vector2(50, 0)
			"dodge": field.skills.dodge_until = field.clock + 0.2
			"stun": actor.status = {"기절": {"damage": 0, "until": field.clock + 1}}
		field.clock += 0.11
		field._tick_enemy(actor, 0.11)
		field.position_on_map = origin
		field.clock += 0.21
		field._tick_enemy(actor, 0.21)
		check(game.player.hp == hp and not actor.has("strike"), "avoids pending monster hit: " + action)
	var foe: Dictionary = field._spawn("slime_king", origin + Vector2(30, 0))
	field.enemies.append(foe)
	field.add_field_companion({"kind": "wolf", "hp": 50}, origin)
	field._tick_companions(0)
	check(not field.field_companions[0].has("strike"), "watching wolf does not pull enemies")
	field.provoke(foe, 3.0)
	field._tick_companions(0)
	var hp: float = foe.hp
	field.clock += 0.12
	field._tick_companions(0.12)
	check(foe.hp < hp and field.field_companions[0].strike.center == field._enemy_bounds(foe).get_center(), "tamed wolf strikes its target")
	field.free()
	game.player.hp = old_hp


func test_slime_king_leap() -> void:
	var old_hp: int = game.player.hp
	game.player.hp = 500
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions[0].duplicate(true)
	field.region.bossPool = ["slime_king"]
	root.add_child(field)
	field.set_process(false)
	field._enter_floor(1, false)
	var boss: Dictionary = field.enemies.filter(func(e: Dictionary): return e.kind == "slime_king")[0]
	var leap = boss.king
	leap.volley_ready = INF  # Isolate jump timing in the shared 200-360px range.
	var target := Vector2(1200, 900)
	boss.at = target - Vector2(200, 0)
	field.position_on_map = target
	field._tick_enemy(boss, 0)
	field.clock = 0.59
	field._tick_enemy(boss, 0)
	check(not leap.active(), "king delays the first jump after detection")
	field.clock = 0.6
	field._tick_enemy(boss, 0)
	check(leap.active() and not leap.follow_up and leap.target == target, "single jump locks the player's feet")
	field.position_on_map += Vector2(111, 0)
	field.clock = 1.425
	field._tick_enemy(boss, 0)
	check(leap.airborne(field.clock) and boss.at.is_equal_approx(target - Vector2(100, 0)), "king reaches jump midpoint")
	check(field._enemy_bounds(boss).end.y < target.y - 155, "hitbox follows the airborne king")
	field.clock = 1.86
	field._tick_enemy(boss, 0)
	check(boss.at == target and game.player.hp == 500, "moving beyond the 110px radius evades landing")
	field.position_on_map = target
	field.clock = 2.55
	field._tick_enemy(boss, 0)
	check(game.player.hp == 500 and leap.active(), "no lingering shockwave or contact damage during recovery")
	field.position_on_map += Vector2(160, 0)
	field.clock = 2.57
	field._tick_enemy(boss, 0)
	check(not leap.active(), "single recovery lasts 0.7 seconds")
	boss.hp = game.data.monsters.slime_king.max / 2.0
	field.clock = 7.85
	field._tick_enemy(boss, 0)
	check(not leap.active(), "six second cooldown from impact")
	field.position_on_map = target + Vector2(361, 0)
	field.clock = 7.87
	field._tick_enemy(boss, 0)
	check(not leap.active(), "outside jump range the king keeps pursuing")
	field.position_on_map = target + Vector2(360, 0)
	field._tick_enemy(boss, 0)
	check(leap.follow_up, "exactly half HP enables the double jump")
	field.position_on_map.x -= 110
	field.clock = 9.16
	field._tick_enemy(boss, 0)
	var after: int = game.player.hp
	check(after < 500 and boss.at == target + Vector2(360, 0), "late frame still hits once on the boundary")
	field.clock = 9.55
	field._tick_enemy(boss, 0)
	check(game.player.hp == after and leap.follow_up, "pause before retargeting with no extra hit")
	field.clock = 9.57
	field._tick_enemy(boss, 0)
	check(not leap.follow_up and leap.target == field.position_on_map and leap.origin == boss.at, "second jump starts from first landing with a fresh target")
	field.skills.dodge_until = 10.9
	field.clock = 10.83
	field._tick_enemy(boss, 0)
	check(game.player.hp == after and boss.at == field.position_on_map, "active dodge cancels landing damage")
	field.clock = 12.02
	field._tick_enemy(boss, 0)
	check(leap.active() and game.player.hp == after, "double jump gives 1.2 seconds to counter")
	field.position_on_map.x += 120
	field.clock = 12.04
	field._tick_enemy(boss, 0)
	check(not leap.active(), "double recovery ends")
	field.clock = 16.84
	field._tick_enemy(boss, 0)
	check(leap.active(), "repeat cooldown is counted from second landing")
	field._enter_floor(0, true)
	field._enter_floor(1, false)
	check(not boss.king.active() and not field._spawn("slime", target).has("king"), "no stale landing after changing floors and no leap effects on regular slimes")
	field.free()
	game.player.hp = old_hp


func test_slime_king_volley() -> void:
	const King = preload("res://scripts/field_slime_king.gd")
	var old_hp: int = game.player.hp
	game.player.hp = 500
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions[0].duplicate(true)
	field.region.bossPool = ["slime_king"]
	root.add_child(field)
	field.set_process(false)
	field._enter_floor(1, false)
	var boss: Dictionary = field.enemies.filter(func(e: Dictionary): return e.kind == "slime_king")[0]
	var king: King = boss.king
	var origin := Vector2(800, 900)
	boss.at = origin
	field.position_on_map = origin + Vector2(400, 0)
	field._tick_enemy(boss, 0)
	check(is_inf(king.next_skill), "volley range does not increase natural detection")
	boss.hit_until = 0.2
	field._tick_enemy(boss, 0)
	field.clock = 0.59
	field._tick_enemy(boss, 0)
	check(not king.active(), "provocation respects initial skill delay")
	field.clock = 0.6
	field._tick_enemy(boss, 0)
	check(king.phase == King.Phase.VOLLEY, "provoked king opens with volley beyond leap range")
	field.clock = 1.39
	field._tick_enemy(boss, 0.79)
	check(king.volley.fired == 0, "no projectile during windup")
	field.clock = 1.4
	field._tick_enemy(boss, 0.01)
	check(king.volley.fired == 1, "first release after 0.8 seconds")
	field.position_on_map.y += 123
	field.clock = 2.22
	field._tick_enemy(boss, 0.82)
	check(king.volley.shots.size() == 5 and boss.at == origin, "long frame retains all five releases without moving king")
	for i in king.volley.shots.size():
		var shot := king.volley.shots[i]
		var aim := Vector2(402, i * 30).normalized() * 500
		check(shot.velocity.is_equal_approx(aim) and is_equal_approx(shot.start, 1.4 + i * 0.2), "shot samples aim at release and flies straight")
	field.position_on_map.y += 150
	field.clock = 3.21
	field._tick_enemy(boss, 0)
	check(not king.active() and king.volley.shots.is_empty() and game.player.hp == 500, "sidestep evades entire volley and shots expire")
	field.position_on_map = origin + Vector2(150, 0)
	field.clock = 4.19
	field._tick_enemy(boss, 0)
	check(not king.active(), "two second shared skill delay after final release")
	field.clock = 4.21
	field._tick_enemy(boss, 0)
	check(king.leaping(), "leap can follow volley before volley cooldown ends")

	var logic := King.new(field.SLIME_KING_FRAMES[0])
	logic.next_skill = 0
	var far := origin + Vector2(500, 0)
	check(not logic.try_skill(origin, far + Vector2.RIGHT, 0, true), "cannot shoot beyond 500px")
	check(logic.try_skill(origin, far, 0, true) and logic.phase == King.Phase.VOLLEY, "low HP still fires at 500px")
	check(logic.advance_volley(far, 2.61).size() == 5 and logic.volley.shots.is_empty(), "swept collisions register once per shot across a long frame")
	check(not logic.try_skill(origin, far, 6.59, true) and logic.try_skill(origin, far, 6.61, true), "volley cooldown starts at last shot")
	logic.advance_volley(far, 9.3)
	check(logic.try_skill(origin, origin + Vector2(360, 0), 14, false) and logic.leaping(), "two volleys force leap when both are available")
	logic = King.new(field.SLIME_KING_FRAMES[0])
	logic.next_skill = 0
	logic.last_skill = King.Phase.JUMP
	logic.streak = 2
	check(logic.try_skill(origin, origin + Vector2(200, 0), 0, false) and logic.phase == King.Phase.VOLLEY, "two leaps force volley at 200px")

	field._enter_floor(0, true)
	field._enter_floor(1, false)
	boss = field.enemies.filter(func(e: Dictionary): return e.kind == "slime_king")[0]
	boss.at = origin
	field.position_on_map = origin + Vector2(400, 0)
	field.clock = 10
	boss.hit_until = 10.2
	field._tick_enemy(boss, 0)
	field.clock = 10.6
	field._tick_enemy(boss, 0)
	field.skills.dodge_until = 12.2
	field.clock = 12.21
	field._tick_enemy(boss, 0)
	check(game.player.hp == 500 and boss.king.volley.shots.size() == 4, "dash at contact dodges first shot even if frame ends later")
	field.clock = 12.41
	field._tick_enemy(boss, 0)
	var after: int = game.player.hp
	field._tick_enemy(boss, 0)
	check(after < 500 and after >= 495 and game.player.hp == after, "next projectile hits only once for reduced damage")
	field._enter_floor(0, true)
	check(not boss.king.active() and boss.king.volley.shots.is_empty(), "floor exit clears volley")
	field.free()
	game.player.hp = old_hp


func test_skeleton_knight_dash() -> void:
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions.filter(func(r): return r.id == "crypt")[0]
	root.add_child(field)
	field.set_process(false)
	field._enter_floor(2, false)
	var knight: Dictionary = field.enemies.filter(func(e): return e.kind == "skeleton_knight")[0]
	var start: Vector2 = knight.at
	var hp: int = game.player.hp
	field.position_on_map = start - Vector2(220, 0)
	field._tick_enemy(knight, 0)
	check(knight.dash.active() and field._locked_in_skill(knight), "crypt knight dashes on detection")
	check(knight.dash.fx.silhouette == knight.humanoid.body(), "knight uses its plate armor for the dash echo")
	for kind in ["skeleton", "skeleton_elite"]:
		check(not field._spawn(kind, start).has("dash"), "dash limited to knight: " + kind)
	field.clock = 0.1
	field._tick_enemy(knight, 0.1)
	check(knight.at == start - Vector2(96, 0) and field._hit(knight, 10, false) == 0, "moving knight evades during dash")
	field.clock = 0.2
	field._tick_enemy(knight, 0.1)
	check(not field._locked_in_skill(knight) and knight.at == field.position_on_map + Vector2(48, 0)
		and game.player.hp == hp, "knight stops short without contact damage")
	field.clock = 0.3
	field._tick_enemy(knight, 0.1)
	check(knight.humanoid.duration == 0, "knight recovers before swinging")
	field.clock = 0.4
	field._tick_enemy(knight, 0.1)
	check(knight.humanoid.duration > 0 and knight.humanoid.swing.heavy, "knight follows dash with greatsword")
	knight.humanoid.stop_attack()
	field.clock = 1.2
	field._tick_enemy(knight, 0)
	check(knight.technique.active(), "crypt knight prepares smash after the opening attack")
	field._enter_floor(1, true)
	check(not knight.technique.active(), "floor change cancels the pending smash")
	check(not knight.dash.active() and knight.dash.fx.silhouette == null, "floor change clears knight dash")
	field.free()


func test_knight_smash() -> void:
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = field.BOSS_TEST
	root.add_child(field)
	field.set_process(false)
	var saved_hp: int = game.player.hp
	game.player.hp = 500
	var start := Vector2(900, 900)
	var knight: Dictionary = field._spawn("skeleton_knight", start, "", true)
	field.position_on_map = start + Vector2(164, 0)
	field._tick_enemy(knight, 0)
	check(not knight.technique.active(), "knight respects detection delay")
	field.clock = 1.2
	field._tick_enemy(knight, 0)
	var center: Vector2 = knight.technique.origin
	check(field._locked_in_skill(knight) and center == start + Vector2(78, 3), "smash locks the right-facing blade impact")
	field.position_on_map = center - Vector2(86, 0)
	field.add_field_companion({"kind":"wolf", "hp":300}, center + Vector2(0, 192))
	var wolf: Dictionary = field.field_companions.back()
	field.add_field_companion({"kind":"wolf", "hp":300}, start + Vector2(48, 0))
	var near: Dictionary = field.field_companions.back()
	field.clock = 2.69
	field._tick_enemy(knight, 1.49)
	check(game.player.hp == 500 and knight.at == start and knight.humanoid.facing == 1, "telegraph cannot track or hurt the player")
	field.clock = 2.78
	field._tick_enemy(knight, 0.09)
	var hp: int = game.player.hp
	check(hp < 500 and wolf.hp == 300, "inner shockwave arrives before outer rim")
	field.clock = 3.02
	field._tick_enemy(knight, 0.24)
	var wolf_hp: int = wolf.hp
	check(0 < wolf_hp and wolf_hp < 220 and game.player.hp == hp, "outer rim hits companion and does not hit player twice")
	field.clock = 3.4
	field._tick_enemy(knight, 0.38)
	check(field.position_on_map.is_equal_approx(center - Vector2(128, 0))
		and wolf.at.is_equal_approx(center + Vector2(0, 234)), "smash pushes targets 42px away from impact")
	check(near.at.is_equal_approx(start + Vector2(90, 0)), "point blank smash does not push into knight")
	field.clock = 4.0
	field._tick_enemy(knight, 0.6)
	check(wolf.hp == wolf_hp and game.player.hp == hp and not knight.technique.active()
		and not knight.technique.try_skill(field, knight, 50), "smash finishes once and respects cooldown")
	field.field_companions.clear()
	for action in ["leave", "dodge", "stun"]:
		field.clock = knight.technique.ready_at + 0.1
		field.position_on_map = start - Vector2(144, 0)
		field._tick_enemy(knight, 0)
		check(knight.technique.active() and knight.technique.origin == start + Vector2(-78, 3), "smash mirrors after cooldown")
		field.clock += 1.4
		match action:
			"leave": field.position_on_map = knight.technique.origin - Vector2(193, 0)
			"dodge": field.skills.dodge_until = field.clock + 0.22
			"stun": knight.status = {"기절": {"damage":0, "until":field.clock + 2}}
		var feet: Vector2 = field.position_on_map
		for step in [0.0, 0.18, 0.32, 1.0]:
			field.clock += step
			field._tick_enemy(knight, step)
		check(game.player.hp == hp and field.position_on_map == feet and not knight.technique.active(), action + " avoids smash")
	game.player.hp = saved_hp
	field.free()


func test_knight_blades() -> void:
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = field.BOSS_TEST
	root.add_child(field)
	field.set_process(false)
	var start := Vector2(900, 900)
	var saved_hp: int = game.player.hp
	game.player.hp = 500
	var half := int(game.data.monsters.skeleton_knight.max / 2)
	for hp in [half + 1, half]:
		var knight: Dictionary = field._spawn("skeleton_knight", start, "", true)
		knight.hp = hp
		knight.behavior = field.Behavior.CHASE
		field.position_on_map = start + Vector2(393, 0)
		field.clock = 1.0
		field._tick_enemy(knight, 0)
		var blades = knight.technique.blades
		check(blades.casting and not blades.radial and not knight.dash.active(), "knight aims before dashing at range")
		check(blades.directions.size() in [1, 2, 3], "one to three aimed swings")
		# Force all three swings, independently of the random count.
		blades.directions.resize(3)
		field.clock = 1.8
		field._tick_enemy(knight, 0.8)
		check(blades.shots.is_empty() and knight.at == start, "stationary preparation")
		field.clock = 1.86
		field._tick_enemy(knight, 0.06)
		var count := 1 if hp > half else 3
		check(blades.shots.size() == count, "half HP fan threshold")
		for i in blades.shots.size():
			var expected_angle := float(i - 1) * PI / 10.0 if count == 3 else 0.0
			check(is_equal_approx(blades.shots[i].ray.angle(), expected_angle), "simultaneous fan angles")
		field.position_on_map = start + Vector2(0, 393)
		field.clock = 2.23
		field._tick_enemy(knight, 0.37)
		check(blades.shots.size() == count * 2 and blades.shots[count / 2].ray == Vector2.RIGHT
			and blades.shots[count + count / 2].ray == Vector2.DOWN, "new aim without steering existing blades")
		field.clock = 2.6
		field._tick_enemy(knight, 0.37)
		check(blades.shots.size() == count * 3 and knight.at == start, "third burst without moving")
		field.skills.dodge_until = 4.0
		field.clock = 3.1
		field._tick_enemy(knight, 0.5)
		check(blades.casting and knight.humanoid.duration == 0 and not knight.dash.active(), "recover before dashing")
		field.clock = 3.9
		field._tick_enemy(knight, 0.8)
		check(game.player.hp == 500 and not blades.casting and blades.shots.is_empty(), "dodge and late frame cleanup")
		field.skills.dodge_until = 0.0
		check(blades.try_skill(field, knight, 393) == (hp <= half),
			"burst cooldown and flurry HP gate")
		if hp > half:
			continue
		check(blades.radial and blades.directions.size() in [8, 9, 10], "flurry uses 8 to 10 releases")
		for i in blades.directions.size():
			for j in i:
				check(absf(blades.directions[i].angle_to(blades.directions[j])) > 0.3, "distinct flurry directions")
		field.clock = 5.01
		field._tick_enemy(knight, 1.11)
		check(blades.shots.size() == 1, "flurry fires single blades at half HP")
		field.clock = 5.27
		field._tick_enemy(knight, 0.26)
		check(blades.shots.size() == 4, "catch up flurry releases across a late frame")
		knight.status = {"기절": {"until":6.5, "damage":0}}
		field.clock = 5.36
		field._tick_enemy(knight, 0.09)
		check(not blades.casting and blades.fired == 4 and knight.humanoid.duration == 0, "stun cancels further releases")
		field._deal_damage(knight, 1000)
		check(knight.technique.blades.shots.is_empty(), "defeat clears projectiles")
	var attacker: Dictionary = field._spawn("skeleton_knight", start, "", true)
	attacker.behavior = field.Behavior.CHASE
	field.clock = 10
	field.position_on_map = start + Vector2(350, 0)
	field._tick_enemy(attacker, 0)
	attacker.technique.blades.directions.resize(1)
	field.clock = 11.7
	field._tick_enemy(attacker, 1.7)
	check(game.player.hp < 500 and attacker.technique.blades.shots.is_empty(), "swept blade strike on late frame")
	game.player.hp = saved_hp
	field.free()


func test_red_hood_flurry() -> void:
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = field.BOSS_TEST.duplicate(true)
	root.add_child(field)
	field.set_process(false)
	var saved_hp: int = game.player.hp
	game.player.hp = 500
	var start := Vector2(900, 900)
	var boss: Dictionary = field._spawn("red_hood_bandit_leader", start, "", true)
	boss.hp = 150
	var skill = boss.technique
	var combo = skill.flurry
	field.position_on_map = start + Vector2(108, 0)
	field._tick_enemy(boss, 0)
	check(not skill.active(), "flurry waits for the detection marker")
	field.clock = 1.2
	field._tick_enemy(boss, 0)
	var began: float = field.clock
	check(combo.active() and skill.impact < 0 and field._locked_in_skill(boss), "half HP prioritizes flurry")
	check(is_equal_approx(combo.ready_at, began + 18) and skill.ready_at == 0, "independent flurry cooldown")
	var front: Dictionary = field.add_field_companion({"kind":"wolf", "hp":100}, start + Vector2(110, 0))
	var back: Dictionary = field.add_field_companion({"kind":"wolf", "hp":100}, start - Vector2(30, 0))
	field.clock = began + .79
	field._tick_enemy(boss, 0)
	check(game.player.hp == 500 and boss.at == start, "warning precedes movement and damage")
	var hp := 500
	for i in 3:
		field.clock = began + .96 + i * .35
		field._tick_enemy(boss, 0)
		check(boss.at.is_equal_approx(start + Vector2.RIGHT * (i + 1) * 48), "one step per opening swing")
		check(game.player.hp < hp and combo.hits == i + 1, "one contact per opening swing")
		hp = game.player.hp
	var planted: Vector2 = boss.at
	field.clock = began + 2.43
	field._tick_enemy(boss, 0)
	check(game.player.hp == hp and boss.at == planted, "third hit gives way to a stationary warning")
	field.clock = began + 2.46
	field._tick_enemy(boss, 0)
	check(game.player.hp < hp and boss.at == planted and combo.hits == 4, "planted finisher")
	check(front.hp < 100 and back.hp == 100, "flurry only damages companions within the cone")
	hp = game.player.hp
	field.clock = began + 3.90
	field._tick_enemy(boss, 0)
	check(combo.active() and boss.at == planted and game.player.hp == hp, "stationary recovery without extra hits")
	field.clock = began + 3.96
	field._tick_enemy(boss, 0)
	check(not skill.active() and skill.try_skill(field, boss, 120) and skill.impact > 0, "slam available during flurry cooldown")
	field.field_companions.clear()
	for action in ["healthy", "distant", "side", "dodge", "stun"]:
		game.player.hp = 500 # Each scenario must survive all three equipped swings.
		boss = field._spawn("red_hood_bandit_leader", start, "", true)
		boss.hp = 151 if action == "healthy" else 150
		skill = boss.technique
		var gap := 171 if action == "distant" else 170
		field.position_on_map = start + Vector2.LEFT * gap
		check(skill.try_skill(field, boss, gap), "leader attack " + action)
		if action in ["healthy", "distant"]:
			check(not skill.flurry.active() and skill.impact > 0, "outside flurry conditions " + action)
			continue
		if action == "stun":
			boss.status = {"기절": {"until":field.clock + 1}}
			skill.advance(field, boss)
			check(not skill.active(), "stun cancels the flurry")
			continue
		field.clock += 2.3
		skill.advance(field, boss)
		check(skill.flurry.hits == 3, "a slow frame resolves all three opening swings")
		planted = boss.at
		hp = game.player.hp
		if action == "side":
			field.position_on_map = planted + Vector2.DOWN * 80
		else:
			field.position_on_map = planted + Vector2.LEFT * 80
			field.skills.dodge_until = field.clock + .3
		field.clock += .2
		skill.advance(field, boss)
		check(game.player.hp == hp and boss.at == planted, "evade locked finisher " + action)
	game.player.hp = saved_hp
	field.free()


func test_red_hood_slam() -> void:
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = field.BOSS_TEST.duplicate(true)
	root.add_child(field)
	field.set_process(false)
	var saved_hp: int = game.player.hp
	game.player.hp = 500
	var start := Vector2(900, 900)
	var boss: Dictionary = field._spawn("red_hood_bandit_leader", start, "", true)
	var skill = boss.technique
	field.position_on_map = start + Vector2(140, 0)
	field._tick_enemy(boss, 0)
	check(not skill.active(), "red hood waits for detection before a slam")
	field.clock = 1.2
	field._tick_enemy(boss, 0)
	check(skill.active() and field._locked_in_skill(boss) and not boss.dash.active(), "slam takes priority once ready")
	check(is_equal_approx(skill.impact, 2.2) and is_equal_approx(skill.ready_at, 11.2), "1s warning and 10s cooldown")
	field.position_on_map = start + Vector2(264, 0)
	var close: Dictionary = field.add_field_companion({"kind":"wolf", "hp":300}, start + Vector2(48, -48))
	var far: Dictionary = field.add_field_companion({"kind":"wolf", "hp":300}, start + Vector2(384, 48))
	var wide: Dictionary = field.add_field_companion({"kind":"wolf", "hp":300}, start + Vector2(160, 49))
	var back: Dictionary = field.add_field_companion({"kind":"wolf", "hp":300}, start + Vector2(-5, 0))
	var outside: Dictionary = field.add_field_companion({"kind":"wolf", "hp":300}, start + Vector2(385, 0))
	field.clock = 2.19
	field._tick_enemy(boss, .99)
	check(close.hp == 300 and boss.at == start and boss.humanoid.duration == 0, "windup holds the attacker and deals no damage")
	field.clock = 2.21
	field._tick_enemy(boss, .02)
	check(0 < close.hp and close.hp < 220 and close.get("stun_until", 0) == field.clock + 1 and game.player.hp == 500, "impact and stun begin at the axe")
	field.clock = 2.45
	field._tick_enemy(boss, .24)
	var hp: int = game.player.hp
	check(hp < 500 and field.player_stun_until == field.clock + 1 and far.hp == 300, "crack reaches player before far edge")
	field.clock = 3.4
	field._tick_enemy(boss, .95)
	check(far.hp < 300 and wide.hp == 300 and back.hp == 300 and outside.hp == 300, "384 by 96 swept lane respects boundaries")
	check(hp == game.player.hp and not skill.active() and not skill.try_skill(field, boss, 90), "a fading crack cannot deal a second hit")
	field.field_companions.clear()
	for action in ["sidestep", "dash", "stun", "hit"]:
		field.clock = skill.ready_at + .1
		field.position_on_map = start + Vector2(-120, 120)
		check(skill.try_skill(field, boss, 170) and boss.humanoid.facing == -1, "diagonal downswing " + action)
		match action:
			"sidestep": field.position_on_map += Vector2(36, 36)
			"dash": field.skills.dodge_until = skill.impact + .5
			"stun": boss.status = {"기절": {"until":skill.impact + .5}}
		field.clock = skill.impact + .4
		skill.advance(field, boss)
		if action == "stun":
			check(not skill.active(), "stun cancels unreleased strike")
			boss.erase("status")
		field.clock += 1.0
		skill.advance(field, boss)
		check(game.player.hp < hp if action == "hit" else game.player.hp == hp, "fixed diagonal aim " + action)
	game.player.hp = saved_hp
	field.free()


func test_red_hood_dash() -> void:
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = field.BOSS_TEST.duplicate(true)
	root.add_child(field)
	field.set_process(false)
	var target := Vector2(900, 900)
	field.position_on_map = target
	var melee: Dictionary = field._spawn("red_hood_bandit", target + Vector2(150, 0), "bandit_axe")
	var bow: Dictionary = field._spawn("red_hood_bandit", target + Vector2(90, 0), "militia_bow")
	var boss: Dictionary = field._spawn("red_hood_bandit_leader", target + Vector2(240, 0), "", true)
	for enemy in [melee, bow, boss]:
		field._tick_enemy(enemy, 0)
		check(enemy.dash.active() and enemy.humanoid.duration == 0, "dash instead of attacking " + enemy.humanoid.weapon)
	field.clock = 0.25
	for enemy in [melee, bow, boss]:
		field._tick_enemy(enemy, 0.25)
		check(not enemy.dash.active() and enemy.humanoid.cooldown > 0, "recover after dash")
	check(melee.at.x == 948 and boss.at.x == 948 and bow.at.x == 1118, "melee closes and archer escapes")
	check(field.shots.is_empty() and bow.dash.ready_at == 7 and melee.dash.ready_at == 7 and boss.dash.ready_at == 5, "dash cooldowns")
	field.clock = 7
	check(not bow.dash.approach(field, bow, 218), "archer keeps shooting distance")
	bow.at = target + Vector2(80, 0)
	field.floor_data.trees.append({"x":1040,"y":900})
	check(bow.dash.approach(field, bow, 80) and bow.dash.fx.dash_direction.x == 0, "archer avoids blocked retreat")
	field.floor_data.trees.clear()
	melee.at = target + Vector2(300, 0)
	check(melee.dash.approach(field, melee, 300) and melee.dash.length == 144, "ordinary bandit travel limit")
	var orc: Dictionary = field._spawn("orc", target + Vector2(300, 0))
	field.floor_data.trees.append({"x":1100,"y":900})
	check(not orc.dash.approach(field, orc, 300), "tree blocks the orc dash")
	field.floor_data.trees.clear()
	check(orc.dash.approach(field, orc, 300) and orc.dash.length == 144, "orc travel limit after pursuit")
	field.free()


func test_hobgoblin_dash() -> void:
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions[2]
	root.add_child(field)
	field.set_process(false)
	field._enter_floor(2, false)
	var hob: Dictionary = field.enemies.filter(func(e: Dictionary): return e.kind == "hobgoblin")[0]
	var origin: Vector2 = hob.at
	var hp: int = game.player.hp
	field.position_on_map = origin - Vector2(200, 0)
	field._tick_enemy(hob, 0)
	check(hob.dash.active() and hob.dash.fx.silhouette == hob.humanoid.body(), "hobgoblin starts dash with its own sprite in the den")
	check(not field._spawn("goblin", origin).has("dash"), "regular goblins do not dash")
	field.clock = 0.1
	field._tick_enemy(hob, 0.1)
	check(hob.at == origin - Vector2(96, 0) and hob.humanoid.duration == 0, "dash travels at 960px/s without an attack")
	check(field._hit(hob, 10, false) == 0 and field._hit(hob, 10, true) == 0, "physical and magic hits dodge")
	field.skills.hit(hob, {"category": "마법", "statusEffect": "기절", "statusChance": 1.0}, 10)
	check(not hob.has("status") and hob.hp == game.data.monsters.hobgoblin.max, "no status on an evaded hit")
	field.clock = 0.12
	check(field._hit(hob, 10, false) > 0, "dodge window ends at 0.12 seconds")
	field.clock = 0.25
	field._tick_enemy(hob, 0.15)
	check(hob.at == field.position_on_map + Vector2(48, 0) and not hob.dash.active() and game.player.hp == hp, "dash stops at melee reach even on late frames")
	field.clock = 0.35
	field._tick_enemy(hob, 0.1)
	check(hob.humanoid.duration == 0, "no instant attack after dash")
	field.clock = 0.45
	field._tick_enemy(hob, 0.1)
	check(hob.humanoid.duration > 0, "normal attack after recovery")
	field.clock = 5.0
	field.position_on_map = hob.at + Vector2(300, 0)
	check(not hob.dash.approach(field, hob, 300), "sword swing cannot be interrupted by dash")
	hob.humanoid.stop_attack()
	field.clock = 4.99
	check(not hob.dash.approach(field, hob, 300), "five second cooldown")
	field.clock = 5.0
	check(not hob.dash.approach(field, hob, 179) and not hob.dash.approach(field, hob, 401), "outside approach range")
	check(not hob.dash._begin(field, hob, Vector2(-192, 0)), "den wall blocks a dash")
	check(hob.dash.approach(field, hob, 300), "approach ready after five seconds")
	var before: Vector2 = hob.at
	field.clock = 5.3
	field._tick_enemy(hob, 0.3)
	check(hob.at == before + Vector2(192, 0), "max dash length 192")
	field.clock = 10.1
	field.position_on_map = hob.at + Vector2(48, 0)
	before = hob.at
	for i in 100:
		hob.dash.sidestep(field, hob)
		if hob.dash.active():
			break
	check(hob.dash.active() and hob.dash.fx.dash_direction.x == 0, "lateral dodge perpendicular to target")
	field.clock = 10.2
	field._tick_enemy(hob, 0.1)
	check(is_equal_approx(before.distance_to(hob.at), 72.0), "lateral dash travels 72 px")
	field._enter_floor(1, true)
	check(not hob.dash.active() and hob.dash.fx.silhouette == null and hob.dash.dodge_until == 0, "floor exit clears dash and echoes")
	field.free()


func test_white_mane_stomp() -> void:
	var field: Control = adventure.Expedition.new()
	field.region = adventure.Expedition.BOSS_TEST
	root.add_child(field)
	field.set_process(false)
	field.field_companions.clear()
	game.player.hp = 500
	var origin := Vector2(900, 900)
	field.position_on_map = origin + Vector2.LEFT * 100
	field._summon_test_boss("redmane_boar")
	var boss: Dictionary = field.enemies[0]
	var skills = boss.animal_skills
	var threshold: float = game.data.monsters.redmane_boar.max * 0.4
	boss.hp = threshold + 1
	boss.behavior = field.Behavior.CHASE
	field._tick_enemy(boss, 0)
	check(skills.phase == skills.Phase.STOMP and skills.stomp.landings.size() == 1, "one stomp above 40%")
	var center: Vector2 = skills.stomp.center
	field.add_field_companion({"kind": "wolf", "hp": 200}, center + Vector2(142, 0))
	field.add_field_companion({"kind": "wolf", "hp": 200}, center + Vector2(0, 143))
	var inside: Dictionary = field.field_companions[0]
	var outside: Dictionary = field.field_companions[1]
	field.clock = skills.impact - 0.18
	field._tick_enemy(boss, 1.12)
	check(skills.offset(field.clock) == Vector2.UP * 18 and skills.lunge(field.clock) == Vector2.ZERO
		and boss.at == origin and boss.animal.body() == boss.animal.frames[0], "hop lifts the body alone by 18 pixels")
	check(field._shadow_anchor(boss) == origin, "WhiteMane shadow stays grounded during stomp")
	check(game.player.hp == 500 and inside.hp == 200, "no damage in flight")
	field.clock = skills.impact
	field._tick_enemy(boss, 0.18)
	check(game.player.hp < 500 and inside.hp < 200 and outside.hp == 200 and inside.stun_until > field.clock,
		"stomp hits the player and companions up to the warned radius")
	var after: int = game.player.hp
	var feet: Vector2 = field.position_on_map
	field._move_adventurer(Vector2.RIGHT, false, 0.1)
	field._basic_attack()
	check(field.position_on_map == feet and field.attack_duration == 0 and not field.skills.can_use("dash"), "stun blocks movement, attack and skills")
	field.clock += 0.7
	field._tick_enemy(boss, 0.7)
	check(field.clock > field.player_stun_until and game.player.hp == after and is_equal_approx(feet.distance_to(field.position_on_map), 14.0),
		"short stun ends and stomp damage only resolves once")
	field.clock += 0.6
	field._tick_enemy(boss, 0.6)
	check(not skills.active() and is_equal_approx(skills.stomp_ready, 12.0), "stomp recovers and keeps its cooldown")
	boss.hp = threshold
	field.clock = skills.stomp_ready
	check(skills.try_skill(field, boss, 110) and skills.stomp.landings.size() == 2, "exactly 40% enables double stomp")
	field.clock = skills.impact
	field.skills.dodge_until = field.clock + 0.1
	field._tick_enemy(boss, 1.3)
	check(game.player.hp == after and field.clock > field.player_stun_until, "dodge avoids the first landing")
	field.clock = skills.impact + 1.09 - 0.18
	field._tick_enemy(boss, 0.91)
	check(skills.offset(field.clock) == Vector2.UP * 18, "repeat has its own hop")
	check(field._shadow_anchor(boss) == boss.at.round(), "WhiteMane shadow stays grounded during second stomp")
	field.clock = skills.impact + 1.09
	field._tick_enemy(boss, 0.18)
	check(game.player.hp < after and skills.stomp.resolved == 2, "second landing independently checks dodge")
	field.clock += 1.5
	field._tick_enemy(boss, 1.5)
	field.clock = skills.stomp_ready
	field.position_on_map = origin + Vector2.LEFT * 90
	skills.try_skill(field, boss, 90)
	field.clock = skills.impact
	field._tick_enemy(boss, 1.3)
	after = game.player.hp
	field.clock += 0.75
	field._tick_enemy(boss, 0.75)
	field.position_on_map = center + Vector2.LEFT * 150
	field.clock += 0.35
	field._tick_enemy(boss, 0.35)
	check(game.player.hp == after, "stepping out after first landing avoids the repeat")
	skills.cancel()
	field.position_on_map = origin + Vector2.LEFT * 90
	field.clock = skills.stomp_ready
	skills.try_skill(field, boss, 90)
	boss.status = {"기절": {"until": field.clock + 1.0, "damage": 0}}
	field._tick_enemy(boss, 0)
	check(not skills.active() and skills.stomp == null, "stun cancels both scheduled landings")
	field.free()


func test_white_mane_skills() -> void:
	var field: Control = adventure.Expedition.new()
	field.region = adventure.Expedition.BOSS_TEST
	root.add_child(field)
	field.set_process(false)
	field.field_companions.clear()
	game.player.hp = 500
	var origin := Vector2(900, 900)
	var ray := Vector2(0.8, 0.6)
	field.position_on_map = origin + ray * 230
	field._summon_test_boss("redmane_boar")
	var boss: Dictionary = field.enemies[0]
	var skills = boss.animal_skills
	field._tick_enemy(boss, 0)
	field.clock = 0.26
	field._tick_enemy(boss, 0.26)
	check(skills.phase == skills.Phase.CHARGE and is_equal_approx(skills.distance, 360), "WhiteMane uses minimum travel at 230px")
	var start: float = field.clock
	field.clock += 1.1
	field._tick_enemy(boss, 1.1)
	check(boss.at == origin and not boss.animal.moving and game.player.hp == 500, "WhiteMane stays idle during charge warning")
	field.position_on_map += ray.orthogonal() * 75
	field.clock = start + 1.3
	field._tick_enemy(boss, 0.2)
	check(boss.animal.moving and boss.at.is_equal_approx(origin + ray * 82.4), "WhiteMane runs in the original direction")
	field.clock = start + 2.4
	field._tick_enemy(boss, 1.1)
	check(skills.active() and game.player.hp == 500 and boss.at.is_equal_approx(origin + ray * 360), "missed rush pauses on open ground")
	field.clock += 0.1
	field._tick_enemy(boss, 0.1)
	check(not skills.active(), "WhiteMane resumes after 0.8s")
	boss.at = origin
	field.position_on_map = origin + Vector2(300, 0)
	check(not skills.try_skill(field, boss, 300), "WhiteMane charge respects cooldown")
	field.clock = skills.charge_ready
	field.position_on_map = origin + Vector2(521, 0)
	check(not skills.try_skill(field, boss, 521), "outside extended charge range")
	field.position_on_map.x -= 1
	check(skills.try_skill(field, boss, 520) and skills.distance == 520, "charge triggers at 520px")
	skills.cancel()
	field.position_on_map = origin + Vector2(300, 0)
	for dodge in [true, false]:
		boss.at = origin
		field.clock = skills.charge_ready
		check(skills.try_skill(field, boss, 300), "WhiteMane reuses charge at nine seconds")
		check(skills.distance == 420 and skills.warning.length == 420 + skills.NOSE, "300px rush locks 120px overrun and matching warning")
		field.skills.dodge_until = skills.impact + 0.31 if dodge else 0.0
		field.clock = skills.impact + 0.7
		field._tick_enemy(boss, 1.9)
		check((game.player.hp == 500) == dodge, "charge checks dodge at crossing on slow frame")
		var hp: int = game.player.hp
		check(is_equal_approx(field.position_on_map.x, 1200.0 if dodge else 1336.0), "WhiteMane charge pushes only on hit")
		field.clock += 1
		field._tick_enemy(boss, 1)
		check(game.player.hp == hp and field.player_bleed.is_empty(), "no extra damage or bleed after rush")
	boss.at = origin
	field.position_on_map = origin + Vector2(175, 0)
	field.add_field_companion({"kind": "wolf", "hp": 200}, origin + Vector2.from_angle(deg_to_rad(59)) * 178)
	field.add_field_companion({"kind": "wolf", "hp": 200}, origin + Vector2.from_angle(deg_to_rad(61)) * 120)
	check(skills.try_skill(field, boss, 175) and skills.phase == skills.Phase.TUSK, "uppercut within 180px")
	var before: int = game.player.hp
	field.clock = skills.impact
	field._tick_enemy(boss, 0.8)
	check(boss.animal.body() == boss.animal.frames[0] and game.player.hp == before, "uppercut starts with the first idle frame")
	field.clock += 0.10
	field._tick_enemy(boss, 0.1)
	check(game.player.hp < before and field.field_companions[0].hp < 200 and field.field_companions[1].hp == 200, "120 degree uppercut hits only the sector")
	check(field.WhiteMane.lift_offset(field.player_lift, field.clock).y < 0, "uppercut lifts player")
	before = game.player.hp
	field.clock += 0.8
	field._tick_enemy(boss, 0.8)
	check(field.position_on_map.distance_to(origin + Vector2(228, 0)) < 0.001 and game.player.hp == before, "uppercut resolves once and pushes 53px")
	check(not skills.try_skill(field, boss, 175), "uppercut respects cooldown")
	field.position_on_map = origin + Vector2(150, 0)
	field.clock = skills.tusk_ready
	skills.try_skill(field, boss, 150)
	boss.status = {"기절": {"until": field.clock + 1.0, "damage": 0}}
	field._tick_enemy(boss, 0.01)
	check(not skills.active() and skills.offset(field.clock) == Vector2.ZERO, "stun cancels an uppercut")
	field.free()


func test_red_wolf_charge() -> void:
	var field: Control = adventure.Expedition.new()
	field.region = adventure.Expedition.BOSS_TEST
	root.add_child(field)
	field.set_process(false)
	field.field_companions.clear()
	game.player.hp = 500
	var origin := Vector2(900, 900)
	var ray := Vector2(0.8, 0.6)
	var end := origin + ray * 500
	field.position_on_map = origin + ray * 220
	field._summon_test_boss("gray_wolf")
	var wolf: Dictionary = field.enemies[0]
	check(wolf.hp == game.data.monsters.gray_wolf.max,
		"test arena keeps full red wolf stats despite grassland terrain")
	var skills = wolf.animal_skills
	field.add_field_companion({"kind": "wolf", "hp": 200}, origin + ray * 360, 0)
	var ally: Dictionary = field.field_companions[0]
	field._tick_enemy(wolf, 0)
	field.clock = 0.5
	field._tick_enemy(wolf, 0.5)
	check(skills.phase == skills.Phase.CHARGE and skills.target.is_equal_approx(end), "red wolf locks a diagonal 500px rush")
	field.position_on_map += ray.orthogonal() * 32
	field.clock = skills.impact
	field._tick_enemy(wolf, 1.05)
	check(wolf.at == origin and not wolf.animal.moving and game.player.hp == 500, "windup stays still and deals no damage")
	field.clock += 0.45
	field._tick_enemy(wolf, 0.45)
	check(wolf.at.is_equal_approx(end) and game.player.hp == 500 and ally.hp < 200, "sidestep avoids a fixed rush, companion hit even on skipped frames")
	var hp: int = ally.hp
	field.clock += 0.7
	field._tick_enemy(wolf, 0.7)
	check(ally.hp == hp and not ally.has("bleed") and not skills.active(), "charge hits only once without bleed")
	check(skills.try_skill(field, wolf, wolf.at.distance_to(field.position_on_map)) and skills.phase == skills.Phase.CLAWS, "claws available during charge cooldown")
	skills.cancel()
	for dodge in [true, false]:
		wolf.at = origin
		field.position_on_map = origin + Vector2(250, 0)
		field.clock = skills.charge_ready
		check(skills.try_skill(field, wolf, 250) and skills.phase == skills.Phase.CHARGE, "charge ready after five seconds")
		field.skills.dodge_until = skills.impact + 0.21 if dodge else 0.0
		field.clock = skills.impact + 0.19
		field._tick_enemy(wolf, 1.24)
		check(game.player.hp == 500 and wolf.animal.moving, "no damage ahead of the wolf")
		field.clock += 0.05
		field._tick_enemy(wolf, 0.05)
		check((game.player.hp == 500) == dodge, "rush checks dodge at the actual crossing time")
		hp = game.player.hp
		field.clock += 1
		field._tick_enemy(wolf, 1)
		check(game.player.hp == hp and field.player_bleed.is_empty(), "no repeated damage in recovery")
	wolf.at = origin
	field.clock = skills.charge_ready
	field.position_on_map = origin + Vector2(481, 0)
	check(not skills.try_skill(field, wolf, 481), "red wolf cannot charge beyond 480px")
	field.position_on_map.x -= 1
	check(skills.try_skill(field, wolf, 480) and skills.phase == skills.Phase.CHARGE, "red wolf charges at 480px")
	check(is_equal_approx(skills.charge_ready - field.clock, 5.0), "five seconds from windup start")
	skills.cancel()
	field.clock += 4.99
	field.position_on_map = origin + Vector2(401, 0)
	check(not skills.try_skill(field, wolf, 401), "no early charge or extended claws")
	field.position_on_map.x -= 1
	check(skills.try_skill(field, wolf, 400) and skills.phase == skills.Phase.CLAWS, "claws still reach 400px")
	skills.cancel()
	wolf.at = Vector2(1500, 900)
	field.position_on_map = Vector2(1700, 900)
	field.clock = skills.charge_ready
	skills.try_skill(field, wolf, 200)
	check(skills.target == Vector2(1770, 900), "rush telegraph ends before the map edge")
	wolf.status = {"기절": {"until": field.clock + 1.0, "damage": 0}}
	field._tick_enemy(wolf, 0.01)
	check(not skills.active() and skills.charge == null, "stun cancels the rush and its warning")
	field.floor_data = field.floor_data.duplicate(true)
	field.floor_data.trees.append({"x": 1200, "y": 900})
	var stop: Vector2 = skills.Charge.endpoint(field, origin, Vector2(1110, 900))
	check(stop == Vector2(1170, 900), "rush stops before a tree")
	field.free()


func test_red_wolf_skills() -> void:
	var field: Control = adventure.Expedition.new()
	field.region = adventure.Expedition.BOSS_TEST
	root.add_child(field)
	field.set_process(false)
	field.field_companions.clear()
	game.player.hp = 500
	var origin := Vector2(900, 900)
	field.position_on_map = origin + Vector2(90, 0)
	field._summon_test_boss("gray_wolf")
	var wolf: Dictionary = field.enemies[0]
	var skills = wolf.animal_skills
	field.add_field_companion({"kind": "wolf", "hp": 200}, origin + Vector2(-100, 0), 0)
	var ally: Dictionary = field.field_companions[0]
	field._tick_enemy(wolf, 0)
	field.clock = 0.5
	field._tick_enemy(wolf, 0.5)
	check(skills.phase == skills.Phase.BITE and skills.target == origin, "red wolf locks a bite around its feet")
	field.clock = skills.impact - 0.1
	field._tick_enemy(wolf, 0.1)
	check(skills.bite_points.size() == 2 and game.player.hp == 500 and ally.hp == 200, "bite telegraphs both targets before dealing damage")
	field.clock = skills.impact
	field._tick_enemy(wolf, 0.1)
	check(game.player.hp < 500 and ally.hp < 200 and not field.player_bleed.is_empty() and ally.has("bleed"), "bite applies party damage and bleeding")
	var hp: int = game.player.hp
	var ally_hp: int = ally.hp
	field.clock += 0.5
	field._tick_periodic_damage(field.player_bleed, {}, "출혈")
	field._tick_periodic_damage(ally.bleed, ally, "출혈")
	check(game.player.hp < hp and ally.hp < ally_hp and ally.hp == field.companion_hp[0], "bleed ticks and persists on the companion")
	field.clock += 0.5
	field._tick_enemy(wolf, 0.5)
	check(not skills.active() and not skills.try_skill(field, wolf, 90), "bite recovers but remains on cooldown")
	field.clock += 3.1
	field._tick_periodic_damage(field.player_bleed, {}, "출혈")
	field._tick_periodic_damage(ally.bleed, ally, "출혈")
	check(field.player_bleed.is_empty() and ally.bleed.is_empty(), "party bleeds expire after four seconds")
	skills.charge_ready = INF # Isolate the claw sequence.
	field.position_on_map = origin + Vector2(320, 0)
	field._tick_enemy(wolf, 0)
	var landing: Vector2 = skills.target
	check(skills.phase == skills.Phase.CLAWS and landing != origin, "red wolf selects a fixed remote claw target")
	ally.at = landing + Vector2(0, 80)
	field.position_on_map = landing + Vector2.UP * 150
	field.clock = skills.impact - 0.15
	field._tick_enemy(wolf, 0.15)
	check(wolf.at.is_equal_approx(origin.lerp(landing, 0.5)) and wolf.animal.moving, "claw rush follows its telegraph")
	hp = game.player.hp
	ally_hp = ally.hp
	field.clock = skills.impact
	field._tick_enemy(wolf, 0.15)
	check(wolf.at == landing and game.player.hp == hp and ally.hp < ally_hp and skills.hits == 1, "only the companion remained inside the first slash")
	ally.at = landing + Vector2.DOWN * 145
	ally_hp = ally.hp
	field.position_on_map = landing
	field.skills.dodge_until = skills.impact + 0.25
	field.clock = skills.impact + 0.195
	field._tick_enemy(wolf, 0.195)
	check(game.player.hp == hp and ally.hp == ally_hp and skills.hits == 2, "second slash respects dodge and leaving the area")
	field.clock = skills.impact + 0.5
	field._tick_enemy(wolf, 0.305)
	check(game.player.hp < hp and ally.hp == ally_hp and skills.hits == 3 and field.player_bleed.has("next"), "last claw checks range independently")
	var next: float = field.player_bleed.next
	field.clock += 0.1
	field._wolf_hit({}, 0.55)
	check(field.player_bleed.next == next, "repeat hits refresh without stacking or postponing bleed")
	field.clock += 11
	field._tick_enemy(wolf, 0.2)
	field.position_on_map = landing + Vector2(200, 0)
	field._tick_enemy(wolf, 0)
	check(skills.active(), "claws available again after cooldown")
	field._deal_damage(wolf, 9999)
	check(not skills.active(), "red wolf death cancels pending hits")
	game.player.hp = 1
	field.clock += 0.6
	field._tick_periodic_damage(field.player_bleed, {}, "출혈")
	check(field.closed, "a fatal bleed ends a boss test")
	field.free()


func test_triple_slash() -> void:
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = field.BOSS_TEST
	root.add_child(field)
	field.set_process(false)
	var center := Vector2(900, 900)
	game.player.hp = 500
	for scenario in ["far", "near", "evade", "stun", "miss", "wall"]:
		field.clock += 10
		field.field_companions.clear()
		field.navigation = null
		var leader: Dictionary = field._spawn("bandit_leader", center, "", true)
		leader.behavior = field.Behavior.CHASE
		leader.technique.ready_at = field.clock + 8
		var slash = leader.technique.triple
		var hp: int = game.player.hp
		field.position_on_map = center + Vector2.RIGHT * (101 if scenario == "near" else 400)
		if scenario == "far":
			# Outside the melee cone, on the rim of the lower wave at release.
			var rim: Vector2 = Vector2.RIGHT * slash.STEP + Vector2(58, 60).rotated(slash.SPREAD)
			field.add_field_companion({"kind":"wolf", "hp":100}, center + rim)
			for side in [-1, 1]:
				field.add_field_companion({"kind":"wolf", "hp":100}, center + Vector2.RIGHT * 15 + Vector2.from_angle(side * slash.SPREAD) * 380)
		field._tick_enemy(leader, 0)
		check(slash.casting and slash.direction == Vector2.RIGHT and slash.waves.is_empty(), "telegraph locks the slash direction")
		if scenario == "miss":
			field.position_on_map = center + Vector2.UP * 200
		elif scenario == "stun":
			leader.status = {"기절": {"damage":0, "until":field.clock + 4}}
		elif scenario == "wall":
			field.navigation = AStarGrid2D.new()
			field.navigation.region = Rect2i(0, 0, 30, 30)
			field.navigation.update()
			field.navigation.set_point_solid(field._tile_at(center + Vector2.RIGHT * 190))
		elif scenario == "evade":
			field.skills.dodge_until = field.clock + 1.7
		field.clock += 1.0
		field._tick_enemy(leader, 1.0)
		check(game.player.hp == hp and not slash.released, "no damage before release")
		field.clock += 0.05
		field._tick_enemy(leader, 0.05)
		if scenario == "stun":
			check(not slash.pending(), "stun cancels the telegraph")
			continue
		check(slash.waves.size() == 3, "three blades at release")
		if scenario == "far":
			check(field.field_companions[0].hp < 100, "full-size wave hits at the rim from launch")
		var after_cut: int = game.player.hp
		field.clock += 0.8
		field._tick_enemy(leader, 0.8)
		match scenario:
			"near": check(after_cut < hp and game.player.hp == after_cut, "no double hit at melee range")
			"far":
				check(after_cut == hp and game.player.hp < hp, "swept central arc hits across skipped frames")
				check(field.field_companions.all(func(ally): return ally.hp < 100), "both side arcs hit companions")
			_: check(game.player.hp == hp, scenario + " avoids the slash")
		field.clock += 0.5
		field._tick_enemy(leader, 0.5)
		check(not slash.pending() and not slash.try_skill(field, leader, 400), "waves expire and cooldown is enforced")
	field.free()


func test_bandit_leader_skills() -> void:
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = field.BOSS_TEST
	root.add_child(field)
	field.set_process(false)
	game.player.hp = 500
	var origin := Vector2(900, 900)
	field.position_on_map = origin + Vector2.RIGHT * 232
	var boss: Dictionary = field._spawn("bandit_leader", origin, "", true)
	check(not field._spawn("bandit", origin).has("dash"), "no boss skills on regular bandits")
	field._tick_enemy(boss, 0)
	check(boss.dash.active() and not boss.technique.active(), "leader closes distance with dash")
	field.clock = 0.1
	field._tick_enemy(boss, 0.1)
	check(field._hit(boss, 20, false) == 0 and boss.at.x == origin.x + 96, "leader dodges during the dash")
	field.clock = 0.2
	field._tick_enemy(boss, 0.1)
	var center: Vector2 = boss.at
	check(center.distance_to(field.position_on_map) == 48 and not boss.dash.active(), "dash stops short")
	field.clock = 0.3
	field._tick_enemy(boss, 0.1)
	check(not boss.technique.active() and boss.humanoid.duration == 0, "dash recovery delays attacks")
	field.clock = 0.4
	field._tick_enemy(boss, 0.1)
	check(boss.technique.active() and boss.technique.origin == center, "full HP spin after dash")
	field.add_field_companion({"kind": "wolf", "hp": 100}, center - Vector2.RIGHT * 80)
	var ally: Dictionary = field.field_companions.back()
	field.clock = 1.81
	field._tick_enemy(boss, 1.41)
	check(boss.at == center and game.player.hp == 500 and ally.hp == 100, "spin warning stays fixed without damage")
	field.clock = 1.85
	field._tick_enemy(boss, 0.04)
	var after: int = game.player.hp
	var wolf_hp: int = ally.hp
	check(after < 500 and wolf_hp < 100, "spin hits both sides")
	field.clock = 2.5
	field._tick_enemy(boss, 0.65)
	check(game.player.hp == after and wolf_hp == ally.hp and boss.at == center, "one hit per target and recovery")
	check(is_equal_approx(field.position_on_map.x - center.x, 124) and is_equal_approx(center.x - ally.at.x, 156), "spin knocks targets outwards")
	field.clock = 3.0
	field._tick_enemy(boss, 0.5)
	check(game.player.hp == after and boss.at == center, "recovery frame cannot double as a chase and melee hit")
	check(not boss.technique.active() and not boss.technique.try_skill(field, boss, 80), "spin cooldown after recovery")
	for action in ["leave", "dodge", "stun"]:
		field.clock += 10.0
		boss = field._spawn("bandit_leader", origin, "", true)
		field.position_on_map = origin - Vector2.RIGHT * 100
		field._tick_enemy(boss, 0)
		check(boss.technique.active() and boss.humanoid.facing == -1, "leader faces left for spin")
		field.clock += 1.3
		match action:
			"leave": field.position_on_map = origin - Vector2.RIGHT * 121
			"dodge": field.skills.dodge_until = field.clock + 0.2
			"stun": boss.status = {"기절": {"damage": 0, "until": field.clock + 2}}
		var feet: Vector2 = field.position_on_map
		field.clock += 0.15
		field._tick_enemy(boss, 1.45)
		field.clock += 0.4
		field._tick_enemy(boss, 0.4)
		check(game.player.hp == after and field.position_on_map == feet, action + " avoids spin damage and knockback")
	field.free()


func test_hobgoblin_skills() -> void:
	var old_hp: int = game.player.hp
	game.player.hp = 500
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions[0]
	root.add_child(field)
	field.set_process(false)
	field.field_companions.clear()
	var origin := Vector2(800, 900)
	var feet := origin + Vector2(300, 0)
	field.position_on_map = feet
	var hob: Dictionary = field._spawn("hobgoblin", origin, "", true)
	var threshold := floori(game.data.monsters.hobgoblin.max * 0.4)
	hob.hp = threshold + 1
	hob.hit_until = 0.2
	field.add_field_companion({"kind": "wolf", "hp": 100}, feet + Vector2(90, 0))
	var wolf: Dictionary = field.field_companions[0]
	field._tick_enemy(hob, 0)
	var tech = hob.technique
	check(tech.phase == field.HobgoblinSkills.Phase.CRESCENT and not hob.dash.active(), "Above 40% HP does not unlock flurry")
	field.clock = 0.64
	field._tick_enemy(hob, 0.64)
	check(not tech.wave and hob.at == origin and game.player.hp == 500, "stationary windup")
	field.clock = 0.65
	field._tick_enemy(hob, 0.01)
	check(tech.wave and tech.distance == 0, "crescent fires at 0.65")
	field.clock = 1.15
	field._tick_enemy(hob, 0.5)
	var after: int = game.player.hp
	check(after < 500 and wolf.hp == 100 and is_equal_approx(tech.distance, 240), "480px/s wave hits lead target")
	check(hob.dash.active(), "approach can start after recovery while wave travels")
	field.clock = 1.4
	field._tick_enemy(hob, 0.25)
	var ally_hp: int = wolf.hp
	check(ally_hp < 100 and after == game.player.hp, "same wave pierces player to hit ally once")
	field.clock = 1.91
	tech.advance(field, hob)
	check(not tech.wave and tech.distance == 600 and wolf.hp == ally_hp and after == game.player.hp, "wave expires without repeat hits")
	hob.at = origin
	field.clock = 6.99
	check(not tech.try_skill(field, hob, 300), "crescent locked for seven seconds")
	field.clock = 7
	check(tech.try_skill(field, hob, 300), "crescent available again")
	field.position_on_map.y += 140
	field.clock = 7.65
	tech.advance(field, hob)
	field.clock = 8.91
	tech.advance(field, hob)
	check(game.player.hp == after and wolf.hp < ally_hp, "locked course misses sidestepping player on a late frame")

	hob.hp = threshold
	hob.at = origin
	field.clock = 10
	field.position_on_map = feet
	wolf.hp = 100
	wolf.at = feet + Vector2(140, 0)
	field.add_field_companion({"kind": "slime", "hp": 1}, feet, 88)
	var slime: Dictionary = field.field_companions.back()
	field._tick_enemy(hob, 0)
	check(tech.phase == field.HobgoblinSkills.Phase.FLURRY and tech.target == feet and not hob.dash.active(), "40% HP prioritizes warning at the locked position")
	field.position_on_map = feet + Vector2(0, 141)
	field.clock = 10.99
	field._tick_enemy(hob, 0.99)
	check(hob.at == origin and tech.target == feet and tech.hits == 0, "one-second warning stays planted")
	field.clock = 11.075
	field._tick_enemy(hob, 0.085)
	check(hob.at.is_equal_approx(origin.lerp(feet, 0.5)) and wolf.hp == 100, "no damage along rush")
	field.clock = 11.19
	field._tick_enemy(hob, 0.115)
	check(hob.at == feet and tech.hits == 1 and game.player.hp == after and wolf.hp < 100, "radius 140 includes ally on boundary, excludes player at 141")
	check(slime.hp == 0 and field.companion_hp[88] == 0, "downed ally stays out for this expedition")
	field.position_on_map = feet
	field.skills.dodge_until = 11.36
	field.clock = 11.37
	field._tick_enemy(hob, 0.18)
	check(tech.hits == 2 and game.player.hp == after, "dash blocks a hit at contact time")
	field.clock = 11.54
	field._tick_enemy(hob, 0.17)
	check(tech.hits == 3 and game.player.hp < after, "re-entering flurry takes damage after dodge")
	after = game.player.hp
	field.position_on_map = feet + Vector2(180, 0)
	field.clock = 11.66
	field._tick_enemy(hob, 0.12)
	field.clock = 12.1
	field._tick_enemy(hob, 0.44)
	check(tech.hits == 5 and game.player.hp == after, "leaving early avoids remaining hits and long frame catches up")
	field.clock = 13.44
	field._tick_enemy(hob, 1.34)
	check(tech.active() and hob.at == feet and hob.humanoid.duration == 0, "recovery holds boss for 1.5 seconds")
	field.clock = 13.46
	tech.advance(field, hob)
	check(not tech.active(), "recovery ends")
	# At t=20, subtracting the start from the exact deadline rounds below 0.65.
	field.clock = 20.0
	hob.at = origin
	field.position_on_map = feet
	check(tech.try_skill(field, hob, 300), "second crescent during flurry cooldown")
	field.clock = 20.0 + 39.0 / 60.0
	tech.advance(field, hob)
	check(tech.wave and tech.distance == 0.0, "crescent launches at the exact deadline")
	field.clock = 20.0 + 40.0 / 60.0
	tech.advance(field, hob)
	check(tech.wave and is_equal_approx(tech.distance, 8.0), "crescent travels on the next frame")
	field.clock = 22.0
	tech.advance(field, hob)
	tech.moon_ready = INF
	field.clock = 24.99
	check(not tech.try_skill(field, hob, 180), "flurry respects 15s cooldown")
	field.clock = 25
	check(tech.try_skill(field, hob, 180), "flurry fires again below threshold")
	field.enemies.assign([hob])
	field._enter_floor(1, false)
	check(not hob.technique.active() and not hob.technique.wave, "changing floors removes active telegraph")
	# At melee range a single backstep can create space for the advertised rush.
	var close: Dictionary = field._spawn("hobgoblin", origin, "", true)
	close.hp = threshold
	field.position_on_map = origin + Vector2(48, 0)
	field.clock = 30
	field._tick_enemy(close, 0)
	check(close.dash.active() and not close.technique.active(), "create space before the warning")
	field.clock = 30.16
	field._tick_enemy(close, 0.16)
	field.clock = 30.31
	field._tick_enemy(close, 0.15)
	check(close.technique.phase == field.HobgoblinSkills.Phase.FLURRY, "melee player can still trigger the low HP pattern")
	field.free()
	game.player.hp = old_hp


func test_unarmed() -> void:
	var saved: Dictionary = game.player.duplicate(true)
	var sword: Dictionary = game.item_at_slot("left")
	check(game.unequip(sword) and game.unarmed(), "empty hands after unequipping sword")
	game.player.city = 1
	game.player.attributes.str = 9
	game.player.sp = 20
	game.player.spRecovering = false
	check(game.stats().attack == 1, "unarmed base power")
	adventure.show_city("explore")
	await process_frame
	var explore: PopupPanel = adventure._top_modal()
	var entry: Button = explore.find_children("*", "Button", true, false).filter(func(b): return b.text == "이동")[0]
	for choice in ["돌아가기", "escape", "outside", "탐험하기"]:
		entry.pressed.emit()
		await process_frame
		await process_frame
		var warning: PopupPanel = adventure._top_modal()
		check(warning != explore and warning.get_meta("section") == "unarmed" and not adventure.fading, "warn before entering with no weapon")
		check(warning.size == Vector2i(670, 334) and warning.get_meta("scrim").color.a == 0.75, "warning layout and dim")
		if choice == "escape":
			movement_key(KEY_ESCAPE, true)
			movement_key(KEY_ESCAPE, false)
		elif choice == "outside":
			await click_window(Vector2(30, 150))
		else:
			for b: Button in warning.find_children("*", "Button", true, false):
				if b.text == choice:
					b.pressed.emit()
		await process_frame
		await process_frame
		if choice != "탐험하기":
			check(adventure._top_modal() == explore and not adventure.fading, "cancel returns to exploration list: " + choice)
		if choice == "outside":
			check(game.add_item("shield"), "shield added to bag")
			var shield: Dictionary = game.player.items.back()
			check(game.equip(shield) and shield.slot == "right" and game.unarmed(), "shield is defensive only")
	check(adventure.fading, "explicit confirmation enters field")
	while adventure.fading:
		await process_frame
	var field: Control = adventure.field
	field.set_process(false)
	check(field.region.name == "카엘그라드 초원", "confirmation keeps selected region")
	field.enemies.clear()
	var origin: Vector2 = field.position_on_map
	var near: Dictionary = field._spawn("slime", origin + Vector2(58, 0))
	var far: Dictionary = field._spawn("slime", origin + Vector2(61, 0))
	field.enemies.append(far)
	field.enemies.append(near)
	var hp: int = near.hp
	field._basic_attack(true)
	check(field.attack_kind == "unarmed" and field.swing == null and field.pending_offhand.is_empty(), "shield never swings")
	check(field.attack_delay == 0.6 and game.player.sp == 19 and field.attack_damage == 1, "jab power, cost and cooldown")
	field._tick_basic_attack(0.12)
	check(near.hp == hp and far.hp == hp, "no early hit")
	field._tick_basic_attack(0.02)
	check(field._jab_palm().distance_to(field._jab_origin() + field.attack_direction * field.JAB_REACH) <= 1, "palm follows aimed contact")
	check(near.hp == hp - 1 and far.hp == hp and field.action_fx.sparks.size() == 1, "one spark, one nearest hit")
	field._tick_basic_attack(0.25)
	field._basic_attack(true)
	check(game.player.sp == 19 and field.attack_duration == 0, "jab recovers before repeat")
	field._tick_basic_attack(0.22)
	check(near.hp == hp - 1 and field.attack_duration == 0, "shield does not follow up")
	game.unequip(game.item_at_slot("right"))
	game.player.attributes.str = 20
	near.at = origin + Vector2(0, -49)
	far.at = origin + Vector2(110, 0)
	field._basic_attack(true)
	check(field.attack_damage == 3 and field.attack_direction.y < -0.99, "bare hands scale every ten STR and aim vertically")
	field._tick_basic_attack(0.65)
	check(near.hp < hp - 1 and far.hp == hp, "long frame resolves a single directional hit")
	near.at = origin + Vector2(96, 0)
	var before: int = near.hp
	field._basic_attack(true)
	field._tick_basic_attack(0.65)
	check(near.hp == before and game.player.sp == 17, "whiff costs stamina and does not reach distant enemies")
	game.player.sp = 0
	field._basic_attack(true)
	check(field.attack_duration == 0 and game.player.sp == 0, "exhaustion blocks jab")
	game.player.sp = 20
	sword.slot = "right"
	check(not game.unarmed(), "offhand weapon alone is armed")
	field._basic_attack(true)
	check(field.attack_slot == "right" and field.swing != null, "right-hand sword keeps normal swing")
	game.player = saved
	adventure.show_city()


func test_field_loot() -> void:
	var saved: Dictionary = game.player
	game.player = saved.duplicate(true)
	var rules: Dictionary = game.monster_drop_rows.duplicate()
	check(game.data.drops.slime.size() == 2 and game.data.drops.slime[0].percent == 20 and game.data.drops.slime[1].percent == 6, "slime sheet rolls")
	check(game.data.drops.slime_king.size() == 4 and game.data.drops.gray_wolf.size() == 2, "keep repeated rolls and monster aliases")
	check(game.data.monsters.redmane_boar.monsterCode == "WhiteMane" and game.data.monsters.redmane_boar.name == "흰색 갈기", "WhiteMane sheet identity")
	var mane_drops: Array = game.data.drops.redmane_boar
	check(mane_drops.size() == 2 and mane_drops[0].type == "redmane_boar_tusk" and mane_drops[0].percent == 60
		and mane_drops[1].type == "redmane_boar_skin" and mane_drops[1].percent == 35, "WhiteMane independent trophy and hide rolls")
	check(game.data.drops.bandit_leader[0].type == "bandit_leader_spangenhelm", "leader helmet drop")
	check(game.data.drops.bandit_leader.size() == 3 and not game.data.drops.bandit_leader.any(
		func(rule): return rule.type == "chain_boots"), "bandit leader no longer drops boots")
	for kind in ["slime", "slime_king", "goblin", "hobgoblin", "wolf", "gray_wolf", "boar", "redmane_boar", "bandit", "bandit_leader", "red_hood_bandit", "red_hood_bandit_leader", "skeleton", "skeleton_elite", "skeleton_knight", "death_knight", "orc", "giant_spider", "armored_spider", "blade_spider", "queen_spider"]:
		var code: String = game.data.monsters[kind].monsterCode
		var expected: PackedStringArray = rules[code].split(",", false)
		var drops: Array = game.data.drops.get(kind, [])
		check(drops.size() == expected.size(), kind + " has no missing drop entries")
		for i in mini(expected.size(), drops.size()):
			var parts := expected[i].strip_edges().rsplit(" ", false, 1)
			var id: String = drops[i].type
			var name: String = "착용한 무기" if id == game.EQUIPPED_DROP else game.data.items[id].name
			check(name.replace(" ", "") == parts[0].trim_prefix("투구는 ").trim_prefix("자신이 ").replace(" ", ""), kind + " drop name " + name)
			check(drops[i].percent == parts[1].trim_suffix("%").to_float(), kind + " drop rate " + name)
	var csv := "몬스터 코드,일반,화염,얼음,전기,드랍아이템\nBandit,0,0,0,0,\"슬라임 젤 100%, 슬라임 젤 100%,\n자신이 착용한 무기 100%, 슬라임 핵 0%, 미등록 100%\""
	adventure.sheet._monster_completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), csv.to_utf8_buffer())
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions[0].duplicate(true)
	root.add_child(field)
	field.set_process(false)
	var origin := Vector2(1200, 900)
	field.position_on_map = origin
	var bandit: Dictionary = field._spawn("bandit", origin, "bow")
	root.get_node("Toast").hide()
	field._deal_damage(bandit, 99999)
	field._deal_damage(bandit, 99999)
	check(not root.get_node("Toast").visible, "no monster kill toast")
	var messages: Array = field.combat_log.rows
	check(messages.size() == 2 and messages[0].parts[0].contains("도적") and messages[0].parts[1] == "99999", "confirmed attack logged once")
	check(messages[1].parts[1] == str(game.kill_xp("bandit")), "kill logs actual earned XP once")
	field._refresh_loot()
	check(not field.loot_panel.visible and field.loot.size() == 1, "one pouch, no pickup before landing")
	field.clock += 0.6
	field._refresh_loot()
	check(field.loot_panel.visible and field.loot_panel.pouch.items == {"slime_gel":2, "bow":1}, "group stacks and use equipped weapon")
	field.position_on_map += Vector2(86,0)
	field._pickup()
	check(field.loot.size() == 1 and not field.loot_panel.visible, "out of range loot is preserved")
	field.position_on_map = origin
	field._refresh_loot()
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = Vector2(70,75)
	var bows: int = game.quantity("bow")
	field.loot_panel._gui_input(click)
	check(game.quantity("bow") == bows + 1 and field.loot_panel.pouch.items == {"slime_gel":2} and not field.attack_held, "left click collects only one row")
	game.player.items.clear()
	game.add_item("slime_gel")
	var prior_strength: int = game.player.attributes.str
	game.player.attributes.str = 5
	var unit: int = game._unit_tenths("slime_gel")
	game.player.items[0].quantity = floori(1000.0 / unit) - 1
	field._pickup()
	check(game.weight_capacity("slime_gel") == 0 and field.loot_panel.pouch.items == {"slime_gel":1}, "only loot that fits by weight is taken")
	field._pickup()
	check(field.loot_panel.pouch.items == {"slime_gel":1}, "overweight loot remains available")
	game.player.attributes.str = 10000 # Isolate the stack limit.
	field.loot_panel.pouch.items.slime_gel = 2
	game.player.items[0].quantity = 9998
	for i in 63:
		game.add_item("bow")
	field._pickup()
	check(game.quantity("slime_gel") == 9999 and field.loot_panel.pouch.items == {"slime_gel":1}, "only uncollected quantity stays behind")
	field._pickup()
	check(field.loot_panel.visible and game.quantity("slime_gel") == 9999, "full bag cannot duplicate or erase loot")
	game.player.items.pop_back()
	field._pickup()
	check(game.quantity("slime_gel") == 10000 and field.loot.is_empty() and not field.loot_panel.visible, "last stack closes the pouch")
	game.player.attributes.str = prior_strength
	game.player.items.clear()
	game.sync_monster_drops({
		"GiantSpider": "거대 거미의 외피 100%, 거대 거미의 거미줄 100%",
		"GiantArmoredSpider": "거대 갑옷 거미의 갑각 100%, 거대 거미의 거미줄 100%",
		"GiantBladeSpider": "거대 칼날 거미의 다리 100%, 거대 거미의 거미줄 100%",
		"GiantQueenSpider": "거대 여왕 거미의 외피 100%, 거대 여왕 거미의 거미줄 100%"
	})
	for kind in ["giant_spider", "armored_spider", "blade_spider", "queen_spider"]:
		var spider: Dictionary = field._spawn(kind, origin, "", kind == "queen_spider")
		field.enemies.append(spider)
		field._deal_damage(spider, int(spider.hp))
		field.clock += 0.6
		field._refresh_loot()
		field._pickup()
	check(game.data.items.armored_spider_carapace.inventoryId == "GiantArmoredSpiderCarapace" and is_equal_approx(game.data.items.armored_spider_carapace.weight, 1.0), "armored spider carapace ID and weight")
	check(game.data.items.blade_spider_leg.inventoryId == "GiantBladeSpiderLeg" and is_equal_approx(game.data.items.blade_spider_leg.weight, 0.7), "blade spider leg ID and weight")
	check(game.data.items.armored_spider_carapace.price == 1250 and game.data.items.blade_spider_leg.price == 1280, "spider sheet prices")
	for id in ["spider_chitin", "armored_spider_carapace", "blade_spider_leg", "spider_web", "queen_spider_chitin", "queen_spider_web"]:
		var icon: Texture2D = game.texture(game.data.items[id].image)
		check(game.quantity(id) == (3 if id == "spider_web" else 1) and icon != null and icon.get_size() == Vector2(32, 32), "spider pickup and icon " + id)
	field.free()
	game.player = saved
	game.sync_monster_drops(rules)


func test_field_attack() -> void:
	test_field_loot()
	test_field_spawns()
	test_guild_outposts()
	test_monster_attacks()
	test_slime_king_leap()
	test_slime_king_volley()
	test_hobgoblin_dash()
	test_red_hood_dash()
	test_red_hood_flurry()
	test_red_hood_slam()
	test_skeleton_knight_dash()
	test_knight_smash()
	test_knight_blades()
	test_hobgoblin_skills()
	test_bandit_leader_skills()
	test_triple_slash()
	test_red_wolf_skills()
	test_red_wolf_charge()
	test_white_mane_skills()
	test_white_mane_stomp()
	var snapshot: Dictionary = game.player.duplicate(true)
	adventure._enter_field(game.data.regions[0])
	var field: Control = adventure.field
	var first_layout: PackedByteArray = field.grassland_tiles.duplicate()
	check(field.world_size == Vector2(2400, 1800) and field.ground_tile_size == 64, "grassland size and doubled tiles")
	check(first_layout.size() == 38 * 29 and field.meadow.get_size() == Vector2(1200, 900), "partial meadow cells stop at map edges")
	for variant in 10:
		check(first_layout.has(variant), "grassland includes tile variant %d" % variant)
	field._enter_floor(1, false)
	check(field.grassland_tiles != first_layout, "different floors have different grass layouts")
	field._enter_floor(0, true)
	check(field.grassland_tiles == first_layout, "return to the same tile layout")
	field._enter_floor(0, false)
	test_field_speeds(field)
	test_running(field)
	test_sp_recovery(field)
	test_monster_behavior(field)
	test_monster_spacing(field)
	test_animal_frames(field, "wolf", "Wolf", Vector2(40, 32), 82.5)
	test_animal_frames(field, "boar", "Boar", Vector2(52, 36), 72.0)
	test_animal_frames(field, "armored_spider", "GiantArmoredSpider", Vector2(44, 40), 82.5)
	test_animal_frames(field, "blade_spider", "GiantBladeSpider", Vector2(44, 38), 90.0)
	test_animal_frames(field, "queen_spider", "GiantQueenSpider", Vector2(46, 42), 86.25)
	test_animal_frames(field, "giant_spider", "GiantSpider", Vector2(44, 40), 86.25)
	test_animal_frames(field, "redmane_boar", "WhiteMane", Vector2(68, 48), 96.0)
	test_animal_frames(field, "gray_wolf", "RedWolf", Vector2(48, 40), 96.0)
	test_goblins(field)
	test_monster_variants(field)
	test_monster_health_bars(field)
	field.enemies.clear()
	var enemy: Dictionary = field._spawn("slime", field.position_on_map + Vector2(30, 0))
	var start_time: float = field.clock
	for tick in range(5):
		field.clock = (tick + 0.5) / 4.0
		var frame: Texture2D = field._enemy_texture(enemy)
		check(frame.resource_path.get_file() == "%d.png" % (tick % 4 + 1), "slime frames loop in order")
		check(frame.get_size() == Vector2(18, 18), "native slime frame")
		var visible := Rect2(frame.get_image().get_used_rect())
		var bounds: Rect2 = field._enemy_bounds(enemy)
		check(bounds == Rect2(enemy.at - Vector2(18, 36) + visible.position * 2, visible.size * 2), "slime targets its visible frame")
	field.clock = start_time
	enemy.hp = 10000.0
	field.enemies.append(enemy)
	var weapon: Dictionary = game.data.items.sword
	var interval: float = weapon.attackInterval
	var pose: Script = load("res://scripts/field_weapon.gd")
	var body: Transform2D = field._field_body_transform(field.position_on_map.round())
	check(body.x.length() == 2.0 and body.y.length() == 2.0, "character sprite is enlarged in world space")
	var view: Transform2D = field.world_view.transform
	check(view.get_scale() == Vector2.ONE and field.exits.get_global_transform().get_scale() == Vector2.ONE, "world camera and HUD both use original zoom")
	var target: Vector2 = field.position_on_map + Vector2(43, -27)
	check(field.screen_to_world(view * target).is_equal_approx(target), "cursor matches world target at camera zoom")
	var saved_feet: Vector2 = field.position_on_map
	var grassland_size: Vector2 = field.world_size
	check(field.size == Vector2(1920, 1080), "field uses the FHD design resolution")
	field.world_size = Vector2(1440, 1080)
	for feet: Vector2 in [Vector2.ZERO, field.world_size / 2, field.world_size]:
		field.position_on_map = feet
		field._update_camera()
		check(field.screen_to_world(field.size / 2) == field.world_size / 2, "smaller maps stay centered")
	field.world_size = grassland_size
	for feet: Vector2 in [Vector2.ZERO, field.world_size / 2, field.world_size]:
		field.position_on_map = feet
		field._update_camera()
		var screen_world := Rect2(field.screen_to_world(Vector2.ZERO), field.size / field.CAMERA_ZOOM)
		check(Rect2(Vector2.ZERO, field.world_size).encloses(screen_world), "scrolling camera stays within map")
		check(screen_world.position == (feet - field.size / 2).clamp(Vector2.ZERO, grassland_size - field.size), "camera follows across the restored grassland")
	field.position_on_map = saved_feet
	field._update_camera()
	for degrees in range(360):
		var direction := Vector2.from_angle(deg_to_rad(degrees))
		var side := -1 if direction.x < 0 else 1
		var rest: Transform2D = pose.pose(Vector2.ZERO, direction, side, -1.0, false, false)
		check(rest.origin == Vector2(side * 18, 0) and rest.y.y > 0, "armed primary grip nine source pixels from torso")
		for phase: float in [-1.0, pose.CUT_START, pose.CUT_END, 1.0]:
			var armed: Transform2D = pose.pose(Vector2.ZERO, direction, side, phase, false, false)
			var empty: Transform2D = pose.pose(Vector2.ZERO, direction, side, phase, false, false, false)
			check(armed.origin.is_equal_approx(empty.origin + Vector2(side * 2, 0)), "equipped grip spacing mirrors throughout swing")
		var start: Transform2D = pose.pose(Vector2.ZERO, direction, side, pose.CUT_START, false, false)
		var finish: Transform2D = pose.pose(Vector2.ZERO, direction, side, pose.CUT_END, false, false)
		check(is_equal_approx(rest.y.angle_to(start.y) * side, deg_to_rad(20)), "same approach at every aim")
		var arc := start.y.angle_to(finish.y) * side
		var to_cursor := (-start.y).angle_to(direction) * side
		check(is_equal_approx(arc, 2.52) and to_cursor >= 0.0 and to_cursor <= arc, "same damaging arc crosses every aim")
		var previous := rest
		var travel := 0.0
		for step in range(1, 101):
			var phase := step / 100.0
			var current: Transform2D = pose.pose(Vector2.ZERO, direction, side, phase, false, false)
			var turn := previous.y.angle_to(current.y) * side
			check(turn >= -0.00001 if phase <= pose.CUT_END else turn <= 0.00001, "recovery retraces swing")
			travel += turn
			previous = current
		check(is_zero_approx(travel) and previous.is_equal_approx(rest), "no extra revolution")
	var behind: Dictionary = field._spawn("slime", field.position_on_map - Vector2(52, 0))
	var untouched: float = behind.hp
	field.enemies.append(behind)
	for cooldown: float in [0.42, 0.95]:
		weapon.attackInterval = cooldown
		var before: float = enemy.hp
		var sp: int = game.player.sp
		field._basic_attack(true)
		check(is_equal_approx(field.attack_delay, cooldown) and enemy.hp == before, "weapon cooldown and windup")
		field._basic_attack(true)
		check(game.player.sp == sp - int(weapon.spCost), "cooldown blocks extra input")
		check(is_equal_approx(field.attack_duration, minf(0.6, cooldown)), "swing fits cooldown")
		field._tick_basic_attack(0.059)
		check(enemy.hp == before, "no hit during anticipation")
		field._tick_basic_attack(0.052)
		var after: float = enemy.hp
		check(after < before, "swept blade applies damage")
		field._tick_basic_attack(cooldown)
		check(enemy.hp == after and field.attack_duration == 0.0, "one hit and return to idle")
	check(behind.hp == untouched, "target behind the swing takes no damage")
	for direction: Vector2 in [Vector2.DOWN, Vector2.UP]:
		var front: Dictionary = field._spawn("slime", field.position_on_map + direction * 48)
		var opposite: Dictionary = field._spawn("slime", field.position_on_map - direction * 72)
		front.hp = 10000
		field.enemies.assign([front, opposite])
		field._basic_attack(true)
		var locked: Vector2 = field.attack_direction
		field._tick_basic_attack(0.03)
		check(locked.dot(direction) > 0.98 and field.attack_direction == locked, "vertical aim locked for swing")
		var hp: float = opposite.hp
		field._tick_basic_attack(float(weapon.attackInterval))
		check(front.hp < 10000 and opposite.hp == hp, "vertical cut hits its target even on long frame")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	Input.parse_input_event(click)
	Input.flush_buffered_events()
	field._gui_input(click)
	var after_press: int = game.player.sp
	field._tick_basic_attack(0.96)
	check(field.attack_held and game.player.sp == after_press - int(weapon.spCost), "holding left repeats on cooldown")
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	Input.parse_input_event(release)
	Input.flush_buffered_events()
	field._input(release)
	var after_release: int = game.player.sp
	field._tick_basic_attack(1.5)
	check(not field.attack_held and game.player.sp == after_release, "release stops repeat")
	field.enemies.clear()
	game.player.sp = snapshot.sp
	field._basic_attack()
	field._process(0.01)
	field.walk_target = field.position_on_map + Vector2(120, 0)
	field._process(0.02)
	field._process(0.1)
	check(field.walking and int(field.locomotion_time) == 1, "walk frames advance during the swing")
	check(is_equal_approx(field.attack_elapsed, 0.13), "starting to walk preserves swing time")
	field.walk_target = Vector2(-1, -1)
	field._process(0.01)
	field._process(0.17)
	check(not field.walking and int(field.locomotion_time) == 1, "idle frames advance during the same swing")
	check(is_equal_approx(field.attack_elapsed, 0.31), "stopping preserves swing time")
	field._tick_basic_attack(1.0)
	var second := {"type": "sword", "slot": "right", "quantity": 1}
	game.player.items.append(second)
	field._basic_attack(true)
	check(field.attack_slot == "left", "dual wield starts with the main weapon")
	field._tick_basic_attack(float(weapon.attackInterval))
	check(field.attack_slot == "right" and field.attack_duration > 0, "one click follows with the second weapon")
	field._tick_basic_attack(field.attack_delay)
	check(field.attack_duration == 0 and field.pending_offhand.is_empty(), "dual attack returns to rest after two swings")
	test_dual_poses(field)
	weapon.attackInterval = interval
	test_dual_attack(field)
	game.player = snapshot
	adventure.show_city()


func test_dual_attack(field: Control) -> void:
	game.player.items.clear()
	game.player.attributes.str = 8
	game.player.attributes.agi = 8
	game.player.sp = 28
	game.player.spRecovering = false
	var main := {"type": "sword", "slot": "left", "quantity": 1}
	var second := {"type": "mace", "slot": "right", "quantity": 1}
	game.player.items.append(main)
	game.player.items.append(second)
	check(game.attack_text(game.stats()) == "7 / 8", "dual attack includes strength once per hand")
	game.player.attributes.str = 12
	var dual_stats: Dictionary = game.stats()
	check(is_equal_approx(dual_stats.attack, 7.7) and is_equal_approx(dual_stats.offhandAttack, 8.9), "sword and club retain distinct fractional STR weights")
	check(game.attack_text(dual_stats) == "7 / 8", "each hand is floored only for display")
	game.player.attributes.str = 8
	field._basic_attack()
	check(field.attack_damage == 7 and field.attack_stun_chance == 0 and game.player.sp == 26, "sword cannot borrow mace damage or stun")
	check(is_equal_approx(field.attack_delay, 0.336), "dual sword cooldown")
	field._tick_basic_attack(0.335)
	check(field.attack_slot == "left" and game.player.sp == 26, "no early follow-up")
	field._tick_basic_attack(0.002)
	check(field.attack_slot == "right" and field.attack_damage == 8 and game.player.sp == 24, "follow-up uses mace power and SP")
	check(is_equal_approx(field.attack_stun_chance, 0.1) and is_equal_approx(field.attack_delay, 0.335), "mace stun and carried sub-frame time")
	field._tick_basic_attack(0.34)
	main.type = "spiked_club"
	second.type = "sword"
	var interval: float = game.data.items.spiked_club.attackInterval
	game.data.items.spiked_club.attackInterval = 0.6
	field._basic_attack()
	check(is_equal_approx(field.attack_delay, 0.48) and game.player.sp == 21 and field.attack_damage == 14, "distinct primary timing, cost and attack")
	check(is_equal_approx(field.attack_stun_chance, 0.1), "mace stun in main hand")
	field._tick_basic_attack(field.attack_delay)
	check(is_equal_approx(field.attack_delay, 0.336) and field.attack_stun_chance == 0 and game.player.sp == 19 and field.attack_damage == 7, "sword resets offhand effects")
	game.data.items.spiked_club.attackInterval = interval
	field._tick_basic_attack(field.attack_delay)
	main.type = "sword"
	second.type = "spiked_club"
	game.player.sp = 4
	field._basic_attack()
	field._tick_basic_attack(field.attack_delay)
	check(field.attack_duration == 0 and game.player.sp == 2 and field.pending_offhand.is_empty(), "insufficient SP cancels only the second attack")
	second.type = "shield"
	game.player.sp = 20
	field._basic_attack()
	check(game.attack_text(game.stats()) == "7" and is_equal_approx(field.attack_delay, 0.42) and field.pending_offhand.is_empty(), "shield gives no dual bonus")
	field._tick_basic_attack(field.attack_delay)


func test_dual_poses(field: Control) -> void:
	var motion: Script = field.FieldWeapon
	var swing = motion.basic_swing(game.weapon_sprites.axe, 0.42)
	for side in [-1, 1]:
		field.facing = side
		var aim := Vector2(side, 0.5).normalized()
		for moving in [false, true]:
			field.walking = moving
			for step in 4:
				field.locomotion_time = step
				var bob: int = ([0, 2, 1, -1] if moving else [0, 1, 2, 1])[step]
				for type: String in ["sword", "axe", "mace"]:
					var sprite: Dictionary = game.weapon_sprites[type]
					var center: Vector2 = field._weapon_center(sprite)
					for second in [false, true]:
						var normal: Transform2D = motion.pose(center, aim, side, -1, second, false)
						var ready: Transform2D = field._dual_wield_pose(normal, sprite, second, false, 0.0)
						var offset := Vector2((-10 if second else 11) * side, bob - (7 if type == "sword" else 9))
						check(ready.origin == field.position_on_map.round() + offset * motion.SCALE, "weapon-specific dual grips")
						if second:
							check(ready.y == Vector2.DOWN * motion.SCALE and ready.x.x * side < 0, "offhand upright and mirrored at rest")
						else:
							check(ready.y == normal.y, "primary follows aim")
		for angle in range(0, 360, 15):
			var ray := Vector2.from_angle(deg_to_rad(angle))
			if ray.x * side < 0:
				continue
			for phase: float in [swing.start, (swing.start + swing.end) / 2.0, swing.end]:
				var cut: Transform2D = motion.pose(Vector2.ZERO, ray, side, phase, true, false, true, 0.0, false, swing)
				var attack: Transform2D = field._dual_wield_pose(cut, game.weapon_sprites.axe, true, true, swing.extension(phase))
				check(attack.is_equal_approx(cut), "offhand faces the main swing and matches hit detection during contact")


func test_field_speeds(field: Control) -> void:
	var origin: Vector2 = field.position_on_map
	var saved: Dictionary = game.player.duplicate(true)
	game.player.attributes.agi = 6
	var ring := {"type": "copper_necklace", "options": [{"id": "agi", "value": 4}, {"id": "movementSpeed", "value": 8}, {"id": "runCost", "value": 25}]}
	game.player.items.append(ring)
	check(game.stats().walkSpeed == 150, "carried accessories do not affect speed")
	for hz in [30, 60]:
		for sprint: bool in [false, true]:
			field.position_on_map = origin
			game.player.sp = game.stats().sp
			game.player.spRecovering = false
			for frame in hz:
				field._move_adventurer(Vector2(1, 1), sprint, 1.0 / hz)
			check(absf(origin.distance_to(field.position_on_map) - (225.0 if sprint else 150.0)) < 0.02, "one second of diagonal player movement at %s Hz" % hz)
	field.position_on_map = origin
	ring.slot = "neck"
	check(game.stats().walkSpeed == 169.5 and game.stats().runSpCost == 9, "equipped agility, speed and sprint-cost options")
	check(game.field_walk_speed(220, 8) == 312, "agility caps before accessory speed")
	var armor := {"slot":"body", "type":"plate_armor"}
	game.player.items = [armor, ring]
	check(game.stats().runSpCost == 11, "combine +20% and -25% before rounding once")
	game.player.items = [armor]
	for row in [["shirt",12], ["black_leather_vest",11], ["bandit_leather_armor",11], ["gambeson",11],
			["bandit_gambeson",11], ["hunter_gambeson",10], ["chain_mail",13], ["brigandine",13],
			["red_brigandine",14], ["plate_armor",14], ["blue_mage_tunic",12]]:
		armor.type = row[0]
		check(game.stats().runSpCost == row[1] and game.stats().walkSpeed == 150, "rounded run rate " + row[0])
		for hz in [30, 60]:
			field.position_on_map = origin
			game.player.sp = game.stats().sp
			game.player.spRecovering = false
			for frame in hz:
				field._move_adventurer(Vector2(1, 1), true, 1.0 / hz)
			check(game.player.sp == game.stats().sp - row[1], "actual SP used " + row[0])
	field.position_on_map = origin
	var last: float = field.last_combat
	game.player.mp = 0
	field.last_combat = field.clock
	field._recover_resources()
	check(game.player.mp == 1, "mage regen during combat")
	field.last_combat -= 5.0
	field._recover_resources()
	check(game.player.mp == 3, "natural MP plus equipment after combat")
	var fed := int(game.player.satiety)
	var prior_hp := int(game.player.hp)
	game.player.satiety = 0
	game.player.hp = 1
	field._recover_resources()
	check(game.player.hp == 1 and game.player.mp == 3 and game.stats().mpRegen == 0, "starvation stops natural and equipment recovery")
	game.player.satiety = 1
	field._recover_resources()
	check(game.player.hp == 2 and game.player.mp == 5, "one satiety reactivates normal HP and MP recovery")
	game.player.satiety = fed
	game.player.hp = prior_hp
	game.player.mp = game.stats().mp - 1
	field._recover_resources()
	check(game.player.mp == game.stats().mp, "regen respects max MP")
	field.last_combat = last
	var backup: Dictionary = game.data.items.hunter_gambeson.duplicate(true)
	var gear := {"kind":"경갑옷", "label":"", "trade":{}, "effect":"방어력 +12, 달리기 SP 소모 -13%"}
	game.sync_inventory_gear({"HunterGambeson":gear})
	armor.type = "hunter_gambeson"
	check(game.stats().runSpCost == 10 and game.stats().runSpPercent == -13, "signed sheet rate")
	gear.effect = "방어력 +1, 달리기 SP 소모 +15"
	game.sync_inventory_gear({"HunterGambeson":gear})
	check(game.data.items.hunter_gambeson.defense == 12 and game.stats().runSpPercent == -13, "invalid unit keeps all bonuses")
	game.data.items.hunter_gambeson = backup
	game.player = saved
	var expected := {"slime": 150.0, "goblin": 157.5, "wolf": 165.0, "boar": 157.5}
	for hz in [30, 60]:
		for kind: String in expected:
			var foe: Dictionary = field._spawn(kind, origin + Vector2.RIGHT * 260, "axe" if kind == "goblin" else "")
			# Start mid-chase so all monsters have a full second of running room.
			foe.behavior = field.Behavior.CHASE
			var start: Vector2 = foe.at
			for frame in hz:
				field._tick_enemy(foe, 1.0 / hz)
			check(absf(start.distance_to(foe.at) - expected[kind]) < 0.02, "one second of pursuit: %s at %s Hz" % [kind, hz])
	var patrol: Dictionary = field._spawn("slime", Vector2(900, 600))
	var home: Vector2 = patrol.home
	patrol.behavior = field.Behavior.PATROL
	patrol.destination = home + Vector2.RIGHT * 150
	for frame in 60:
		field._tick_enemy(patrol, 1.0 / 60)
	check(absf(home.distance_to(patrol.at) - 75) < 0.02, "slime patrol moves half chase speed")
	patrol.status = {"동상": {"damage": 0, "until": field.clock + 10}}
	patrol.destination = home
	field._tick_enemy(patrol, 1.0)
	check(absf(home.distance_to(patrol.at) - 22.5) < 0.02, "frost slows patrol to 70 percent")
	var ally: Dictionary = field._spawn("slime", origin + Vector2.RIGHT * 380)
	var before: Vector2 = ally.at
	var allies: Array = field.field_companions.duplicate()
	var foes: Array = field.enemies.duplicate()
	field.enemies.clear()
	field.field_companions.assign([ally])
	# The last diagonal speed check above leaves running set. Test both gaits.
	for sprint: bool in [true, false]:
		field.running = sprint
		before = ally.at
		field._tick_companions(0.1)
		var speed: float = game.stats().walkSpeed * (1.5 if sprint else 1.0)
		check(absf(before.distance_to(ally.at) - speed * 1.6 * 0.1) < 0.02, "distant follower speed while running=%s" % sprint)
	field.field_companions.assign(allies)
	field.enemies.assign(foes)


func test_running(field: Control) -> void:
	var origin: Vector2 = field.position_on_map
	var maximum: float = game.stats().sp
	game.player.sp = maximum
	field._move_adventurer(Vector2.RIGHT, false, 0.1)
	var walked := origin.distance_to(field.position_on_map)
	field.position_on_map = origin
	field._move_adventurer(Vector2.RIGHT, true, 0.1)
	check(field.running and is_equal_approx(origin.distance_to(field.position_on_map), walked * 1.5), "sprint covers 1.5x walking distance")
	check(is_equal_approx(game.player.sp, maximum - 1.2), "sprint consumes fractional SP at 12 per second")
	game.player.sp = 0.6
	field._move_adventurer(Vector2.RIGHT, true, 0.1)
	var stopped: Vector2 = field.position_on_map
	check(field.exhausted() and is_zero_approx(game.player.sp), "depleting SP causes exhaustion")
	field._move_adventurer(Vector2.RIGHT, true, 0.1)
	check(field.exhausted() and not field.running and stopped == field.position_on_map, "exhausted runner rests")
	game.player.sp = game.stats().spExhaustionThreshold - 0.01
	field._move_adventurer(Vector2.ZERO, false, 0.1)
	check(not field.exhausted(), "recovery threshold unlocks movement")
	field._move_adventurer(Vector2.RIGHT, true, 0.1)
	check(field.running, "runner can resume after recovery")
	game.player.sp = maximum
	field.position_on_map = origin
	field.running = false
	var weapon: Script = load("res://scripts/field_weapon.gd")
	for frame in 3:
		var phase: float = lerpf(weapon.CUT_START, weapon.CUT_END, (frame + 0.5) / 3.0)
		check(weapon.slash_frame(phase) == frame and weapon.SLASH_FRAMES[frame].resource_path.ends_with("/%d.png" % (10 + frame)), "ordered weapon VFX during the cut")
	check(weapon.slash_frame(0.0) < 0 and weapon.slash_frame(1.0) < 0, "no slash during idle or recovery")


func test_sp_recovery(field: Control) -> void:
	var saved: Dictionary = game.player.duplicate(true)
	var last_attack: float = field.last_attack
	field.last_attack = field.clock - 10
	for endurance in [5, 10, 20, 40]:
		game.player.attributes.end = endurance
		game.player.items = []
		game.player.sp = 0
		var stats: Dictionary = game.stats()
		var rate: float = 7 + endurance * 0.2
		check(stats.sp == endurance * 4 and is_equal_approx(stats.spRecoveryPerSecond, rate), "stamina pool and flat rate at END %d" % endurance)
		for tick in 10:
			field._move_adventurer(Vector2.ZERO, false, 0.1)
		check(is_equal_approx(game.player.sp, rate), "field restores one second of SP at END %d" % endurance)
		var threshold := minf(stats.sp / 2.0, 12)
		game.player.spRecovering = true
		game.player.sp = threshold - 0.01
		check(field.exhausted(), "below exhaustion threshold")
		game.player.sp = threshold
		check(not field.exhausted(), "unlocks at exhaustion threshold")
	game.player.items = [{"type": "legendary_shirt", "slot": "body"}]
	check(game.stats().sp > 160 and game.stats().spRecoveryPerSecond == 15, "flat capacity does not multiply regeneration")
	game.player.items.append({"type": "copper_ring", "slot": "ring1", "options": [{"id": "end", "value": 1}, {"id": "spRegen", "value": 1}]})
	check(is_equal_approx(game.stats().spRecoveryPerSecond, 16.2), "fractional endurance scaling and flat gear bonus")
	game.player.sp = 0
	field.last_attack = field.clock
	field._move_adventurer(Vector2.ZERO, false, 0.1)
	check(game.player.sp == 0, "attack delay applies even when exhausted")
	field.last_attack = field.clock - 0.75
	field._move_adventurer(Vector2.ZERO, false, 0.1)
	check(is_equal_approx(game.player.sp, 16.2 * 0.05), "only time after the attack delay counts")
	game.player = saved
	field.last_attack = last_attack


func test_monster_behavior(field: Control) -> void:
	var player_at: Vector2 = field.position_on_map
	var start: float = field.clock
	var home := Vector2(900, 900)
	seed(3737)
	var movers := 0
	for index in 24:
		var wild: Dictionary = field._spawn("slime", home)
		field._tick_enemy(wild, 0.016)
		check(wild.notice_until < 0, "spawn does not provoke distant monsters")
		if wild.at != home:
			movers += 1
	check(movers > 0 and movers < 24, "distant monsters start independently")
	var wild: Dictionary = field._spawn("slime", home)
	wild.wait = 0.0
	field._tick_enemy(wild, 0.1)
	check(wild.behavior == field.Behavior.PATROL and wild.at != home, "starts roaming")
	for tick in 150:
		field._tick_enemy(wild, 0.1)
		if wild.behavior == field.Behavior.IDLE:
			break
	check(wild.behavior == field.Behavior.IDLE and wild.wait >= 2, "rests at patrol destination")
	for tick in 45:
		field._tick_enemy(wild, 0.1)
		if wild.behavior == field.Behavior.PATROL:
			break
	check(wild.behavior == field.Behavior.PATROL, "resumes patrol after rest")
	field.position_on_map = wild.at + Vector2(163, 0)
	field._tick_enemy(wild, 0.0)
	check(wild.behavior != field.Behavior.CHASE, "no detection at the former outer range")
	field.position_on_map = wild.at + Vector2(162, 0)
	field._tick_enemy(wild, 0.1)
	var until: float = wild.notice_until
	check(wild.behavior == field.Behavior.CHASE and is_equal_approx(until - start, 1.1), "detect and show notice")
	field.clock += 1.2
	field.position_on_map = wild.at + Vector2(335, 0)
	field._tick_enemy(wild, 0.1)
	check(wild.behavior == field.Behavior.CHASE and wild.notice_until == until and until < field.clock, "sustain chase without repeating notice")
	# Switch to the legacy tree and dungeon fixtures for these synthetic maps.
	var original_grid: AStarGrid2D = field.navigation
	var original_obstacles = field.obstacles
	field.obstacles = null
	field.navigation = null
	# Both the player and the pursuer can go well outside the original patrol area.
	var trunk: Vector2 = wild.at + Vector2(160, 0)
	field.floor_data.trees.append({"x": trunk.x, "y": trunk.y, "style": 0})
	field.position_on_map = wild.at + Vector2(1000, 0)
	wild.cooldown = 30
	for tick in 90:
		field.clock += 0.1
		field._tick_enemy(wild, 0.1)
		check(field._passable(wild.at), "pursuit respects trunk collision")
	check(wild.behavior == field.Behavior.CHASE and wild.notice_until == until, "pursuit persists beyond home without a new notice")
	check(wild.at.distance_to(field.position_on_map) < 40, "pursuer detours around a trunk and reaches the player")
	field.floor_data.trees.pop_back()
	field.enemy_navigation = null
	wild.hp = 0
	field._tick_enemy(wild, 0.1)
	check(wild.at == home and wild.behavior == field.Behavior.IDLE and wild.notice_until < 0, "respawn clears pursuit")

	# A wall blocks discovery, but an alerted monster can follow around it.
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, 38, 29)
	grid.cell_size = Vector2(64, 64)
	grid.offset = grid.cell_size / 2
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	grid.set_point_solid(Vector2i(10, 10))
	field.navigation = grid
	wild = field._spawn("slime", grid.get_point_position(Vector2i(9, 10)))
	field.position_on_map = grid.get_point_position(Vector2i(11, 10))
	wild.wait = 2.0
	field._tick_enemy(wild, 0.1)
	check(wild.behavior == field.Behavior.IDLE and wild.notice_until < 0, "cannot spot player through dungeon wall")
	field.position_on_map = grid.get_point_position(Vector2i(9, 9))
	field._tick_enemy(wild, 0.0)
	check(wild.behavior == field.Behavior.CHASE, "spot player before they move behind a wall")
	for y in range(7, 14):
		grid.set_point_solid(Vector2i(10, y))
	field.position_on_map = grid.get_point_position(Vector2i(11, 10))
	wild.cooldown = 30
	for tick in 60:
		field.clock += 0.1
		field._tick_enemy(wild, 0.1)
		check(field._passable(wild.at), "pursuit respects dungeon wall")
	check(wild.behavior == field.Behavior.CHASE and wild.at.distance_to(field.position_on_map) < 40, "pursuer tracks the player through prolonged loss of sight")
	field.navigation = original_grid
	field.obstacles = original_obstacles
	field.position_on_map = player_at
	field.clock = start
	randomize()


func test_monster_health_bars(field: Control) -> void:
	var feet := Vector2(600, 400)
	for kind in ["slime", "slime_king", "goblin", "hobgoblin", "wolf", "gray_wolf", "boar",
			"redmane_boar", "bandit", "bandit_leader", "red_hood_bandit", "red_hood_bandit_leader", "skeleton", "skeleton_elite", "skeleton_knight", "death_knight", "orc", "giant_spider", "armored_spider", "blade_spider", "queen_spider"]:
		var actor: Dictionary = field._spawn(kind, feet)
		var bar: Vector2 = field._enemy_health_bar_anchor(actor)
		check(bar.x == feet.x and bar.y >= feet.y + 8 and bar.y <= feet.y + 16, "health bar just below feet: " + kind)
		check(field._enemy_overhead_anchor(actor).y < feet.y, "damage stays overhead: " + kind)
		var head_y: float = field._enemy_bounds(actor).position.y
		if actor.has("animal"):
			head_y = actor.animal.label_top(feet, field.OBJECT_SCALE)
		elif kind == "skeleton_elite":
			head_y = feet.y - 50 # Top of the kettle hat, not the skull.
		var notice: Vector2 = field._enemy_notice_anchor(actor)
		var offset_x: float = 0
		if kind in ["goblin", "hobgoblin"]:
			offset_x = -actor.humanoid.facing * (4 if kind == "goblin" else 10)
		check(notice.x == feet.x + offset_x and notice.y + 19 == head_y - 8, "notice sits just above the head: " + kind)
		if kind == "skeleton_knight":
			check(bar.y == feet.y + 12, "knight health bar sits 8px below the shadow")
			actor.technique.impact = field.clock + 0.35
		if actor.has("animal"):
			actor.animal.advance(Vector2.RIGHT * 42, 0.1)
		if actor.has("humanoid"):
			actor.humanoid.walking = true
			actor.humanoid.motion = 3
			actor.humanoid.facing *= -1
			check(field._enemy_notice_anchor(actor).x == feet.x - offset_x, "notice follows facing: " + kind)
		actor.status = {"동상": {"until":field.clock + 3}}
		check(field._enemy_health_bar_anchor(actor) == bar, "no animation bob on health bar: " + kind)
		var step := Vector2(32, -17)
		actor.at += step
		check(field._enemy_health_bar_anchor(actor) == bar + step, "health bar follows movement: " + kind)


func test_monster_spacing(field: Control) -> void:
	var foes: Array = field.enemies.duplicate()
	var allies: Array = field.field_companions.duplicate()
	var feet := Vector2(24, 24)
	var slime: Dictionary = field._spawn("slime", feet)
	var wolf: Dictionary = field._spawn("wolf", feet)
	var goblin: Dictionary = field._spawn("goblin", feet)
	var dead: Dictionary = field._spawn("wolf", feet)
	dead.hp = 0
	field.enemies.assign([slime, wolf, dead])
	field.field_companions.assign([goblin])
	check(wolf.contact_half_size.x > slime.contact_half_size.x, "footprint follows body size")
	for actor: Dictionary in [wolf, goblin, slime]:
		var body: Rect2 = field._enemy_bounds(actor, true)
		var expected_center := body.position + body.size * Vector2(0.5, 0.6)
		check(field._contact_center(actor).is_equal_approx(expected_center), "contact is below the visible body midpoint")
		check(is_equal_approx(2.0 * actor.contact_half_size.y, body.size.y * 0.44), "body contact covers 44 percent of height")
	var initial_center: Vector2 = field._contact_center(wolf)
	wolf.animal.advance(Vector2.RIGHT, 0.2)
	var mirrored_center: Vector2 = field._contact_center(wolf)
	check(mirrored_center.is_equal_approx(Vector2(2 * feet.x - initial_center.x, initial_center.y)), "turning mirrors the body contact horizontally")
	for tick in 10:
		field._separate_monsters()
	for pair in [[slime, wolf], [slime, goblin], [wolf, goblin]]:
		var gap: Vector2 = (field._contact_center(pair[0]) - field._contact_center(pair[1])).abs()
		var needed: Vector2 = pair[0].contact_half_size + pair[1].contact_half_size
		check(gap.x >= needed.x - 0.02 or gap.y >= needed.y - 0.02, "living monsters separate at map corner")
		check(field._clamp_position(pair[0].at) == pair[0].at, "separation stays on the map")
	check(dead.at == feet, "dead monsters do not participate in contacts")
	var player_at: Vector2 = field.position_on_map
	var trunk := Vector2(520, 500)
	field.floor_data.trees.append({"x": trunk.x, "y": trunk.y, "style": 0})
	slime.at = trunk + Vector2(0, 25)
	wolf.at = slime.at
	field.field_companions.clear()
	field._separate_monsters()
	check(field._passable(slime.at) and field._passable(wolf.at), "separation respects tree trunks")
	field.floor_data.trees.pop_back()
	field.position_on_map = Vector2(550, 500)
	slime.at = field.position_on_map + Vector2(90, 1)
	wolf.at = field.position_on_map + Vector2(90, 3)
	for foe: Dictionary in [slime, wolf]:
		foe.home = foe.at
		foe.cooldown = 100
	for tick in 90:
		field._tick_enemy(slime, 1.0 / 60)
		field._tick_enemy(wolf, 1.0 / 60)
		field._separate_monsters()
	var overlap: Vector2 = slime.contact_half_size + wolf.contact_half_size - (field._contact_center(slime) - field._contact_center(wolf)).abs()
	check(slime.behavior == field.Behavior.CHASE and wolf.behavior == field.Behavior.CHASE and minf(overlap.x, overlap.y) < 0.02, "pursuers share a target without stacking")
	var boss: Dictionary = field._spawn("slime_king", Vector2(680, 500), "", true)
	field.position_on_map = boss.at + Vector2(244, 0)
	field._tick_enemy(boss, 0.0)
	check(boss.behavior != field.Behavior.CHASE, "boss outside reduced detection range")
	field.position_on_map = boss.at + Vector2(243, 0)
	field._tick_enemy(boss, 0.0)
	check(boss.behavior == field.Behavior.CHASE, "boss inside reduced detection range")
	field.position_on_map = boss.home + Vector2(0, 1000)
	field._tick_enemy(boss, 0.1)
	check(boss.behavior == field.Behavior.CHASE and boss.at.y > boss.home.y, "boss follows a distant change of direction")
	var takeoff: Vector2 = boss.at
	boss.king.begin(takeoff, takeoff + Vector2.RIGHT * 60, field.clock, false)
	field.enemies.assign([boss, slime])
	slime.at = takeoff
	field._separate_monsters()
	check(boss.at == takeoff and slime.at != takeoff, "contact moves only the neighbour during jump preparation")
	boss.king.started -= boss.king.TAKEOFF + 0.01
	slime.at = takeoff
	field._separate_monsters()
	check(slime.at == takeoff, "airborne boss has no ground contact")
	field.position_on_map = player_at
	field.enemies.assign(foes)
	field.field_companions.assign(allies)


func test_animal_frames(field: Control, kind: String, folder: String, size: Vector2, stride: float) -> void:
	var feet: Vector2 = field.position_on_map
	var actor: Dictionary = field._spawn(kind, feet - Vector2(100, 0), "", kind in ["gray_wolf", "redmane_boar"])
	check(game.texture(game.data.monster_art[kind]) == field._enemy_texture(actor), "actor portrait matches the idle sprite")
	for step in 4:
		check(field._enemy_texture(actor).resource_path.ends_with("/%s/%d.png" % [folder, step + 1]), "actor cycles its idle frames in order")
		actor.animal.advance(Vector2.ZERO, 0.25)
	field._tick_enemy(actor, 0.01)
	check(actor.animal.moving and actor.animal.facing == 1, "chasing actor turns toward movement")
	var ground_bounds: Rect2 = field._enemy_bounds(actor)
	var first: Texture2D = actor.animal.frames[0]
	var red := kind == "gray_wolf"
	check(first.get_size() == size, "actor idle size " + kind)
	check((actor.animal.ground_shadow != null) == (kind in ["redmane_boar", "giant_spider", "armored_spider", "blade_spider", "queen_spider"]), "separate animal shadow " + kind)
	if kind == "redmane_boar":
		check(actor.animal.ground_shadow.get_size() == size and actor.animal.feet == Vector2(34, 44), "WhiteMane shadow and feet align")
		for texture: Texture2D in actor.animal.frames + actor.animal.run_frames:
			check(texture.get_image().detect_alpha() != Image.ALPHA_BLEND, "no baked shadow in " + texture.resource_path)
	if kind == "queen_spider":
		check(actor.animal.feet == Vector2(23, 39), "queen spider uses its own anchor")
		check(actor.animal.ground_shadow.resource_path.ends_with("/GiantQueenSpider/Shadow.png") and actor.animal.ground_shadow.get_size() == size, "queen shadow matches the frame canvas")
	if kind == "armored_spider":
		check(actor.hp == 304 and actor.animal.feet == Vector2(22, 38), "armored spider uses its own anchor")
		check(actor.animal.ground_shadow.resource_path.ends_with("/GiantArmoredSpider/Shadow.png"), "dedicated armored spider shadow")
		check(actor.animal.ground_shadow.get_size() == size, "armored spider shadow matches the frame canvas")
	if kind == "blade_spider":
		check(actor.hp == 194 and actor.animal.feet == Vector2(22, 36), "blade spider uses its own anchor")
		check(actor.animal.ground_shadow.resource_path.ends_with("/GiantBladeSpider/Shadow.png"), "dedicated blade spider shadow")
		check(actor.animal.ground_shadow.get_size() == size, "blade spider shadow matches the frame canvas")
	if kind == "giant_spider":
		check(actor.hp == 190 and actor.animal.feet == Vector2(22, 38), "spider uses sheet HP and a fixed anchor")
		check(actor.animal.ground_shadow.resource_path.ends_with("/GiantSpider/Shadow.png"), "separate spider shadow")
	if red:
		check(ground_bounds.size == Vector2(94, 60), "red wolf uses its own silhouette at 2x")
	if kind == "boar":
		check(ground_bounds.size == Vector2(92, 56) and actor.animal.feet == Vector2(26, 33), "boar hitbox excludes baked shadow")
		check(not actor.has("animal_skills"), "boar uses ordinary melee behavior")
	# The spider's longest leg extends one source pixel below its resting stance.
	var max_foot_y: float = actor.at.round().y + (field.OBJECT_SCALE if kind == "giant_spider" else 0.0)
	var label_y: float = actor.animal.label_top(actor.at, field.OBJECT_SCALE)
	for cycle in 2:
		for step in 8:
			var art: Texture2D = field._enemy_texture(actor)
			check(art.resource_path.ends_with("/%s/%d.png" % [folder, step + 5]), "actor run frame %s %d" % [folder, step + 5])
			check(art.get_size() == size, "run frame matches idle dimensions " + kind)
			check(field._enemy_bounds(actor) == ground_bounds, "running leaves combat bounds grounded")
			var visible: Rect2 = actor.animal.pose(actor.at, field.OBJECT_SCALE) * field.FieldAnimal._body_rect(art)
			check(visible.position.y >= label_y and visible.end.y <= max_foot_y, "running stays below label and above ground")
			actor.animal.advance(Vector2.RIGHT * (stride / 8.0), 0.0625 if cycle == 0 else 0.125)
	actor.animal.advance(Vector2.UP * (stride / 4.0), 0.1)
	check(actor.animal.facing == 1 and field._enemy_texture(actor).resource_path.ends_with("/7.png"), "vertical movement retains facing and advances by distance")
	actor.animal.advance(Vector2.ZERO, 0.1)
	var box: Rect2 = field._enemy_bounds(actor)
	check(field._enemy_texture(actor).resource_path.ends_with("/%s/1.png" % folder) and box.end.y == actor.at.round().y, "resting actor bounds exclude the shadow")
	actor.animal.advance(Vector2.LEFT, 0.01)
	check(actor.animal.facing == -1 and is_equal_approx(field._enemy_bounds(actor).position.x, 2 * actor.at.round().x - box.end.x), "actor bounds mirror around the feet")
	check(field._enemy_texture(actor).resource_path.ends_with("/5.png"), "actor starts a new stride after stopping")
	actor.hp = 0
	actor.home = feet + Vector2(330, 0)
	actor.respawn = field.clock - 1
	field._tick_enemy(actor, 0.01)
	check(actor.hp > 0 and field._enemy_texture(actor) == first, "actor variant survives respawn " + kind)


func test_goblins(field: Control) -> void:
	var feet: Vector2 = field.position_on_map
	var actor: Dictionary = field._spawn("goblin", feet)
	check(actor.humanoid.weapon in ["axe", "mace", "bow"], "wild goblin equips a sheet weapon")
	for moving: bool in [false, true]:
		for frame in 4:
			actor.humanoid.walking = moving
			actor.humanoid.motion = frame
			var path := "res://resource/Sprites/Monster/Goblin/%d.png" % (frame + (5 if moving else 1))
			check(actor.humanoid.body() == load(path), "original goblin body and shadow " + path)
	for direction: int in [-1, 1]:
		for weapon: String in ["axe", "mace"]:
			var foe: Dictionary = field._spawn("goblin", feet + Vector2(56 * direction, 0), weapon)
			var hp: int = game.player.hp
			field._tick_enemy(foe, 0.01)
			check(foe.humanoid.duration > 0 and game.player.hp == hp, "goblin winds up without contact damage")
			field._tick_enemy(foe, foe.humanoid.duration * 0.63)
			check(game.player.hp < hp and foe.humanoid.landed, "goblin weapon hits during the cut " + weapon)
			check(field._hit_tint(field.player_hit_until).is_equal_approx(field.HIT_FLASH_COLOR), "goblin contact flashes the player")
			var after: int = game.player.hp
			field._tick_enemy(foe, 0.05)
			check(game.player.hp == after, "one goblin hit per swing")
			game.player.hp = hp
	for weapon in ["axe", "mace", "footman_longsword_new"]:
		var kind := "hobgoblin" if weapon == "footman_longsword_new" else "goblin"
		for index in 8:
			var from: Vector2 = feet + Vector2.from_angle(TAU * index / 8) * field.FieldHumanoid.STOP_DISTANCE
			var fighter = field.FieldHumanoid.new(kind, weapon)
			var hits := 0
			for frame in 24:
				if fighter.advance(from, from, field._player_body_bounds(), frame == 0, 1.0 / 60.0):
					hits += 1
			check(hits == 1, "%s hits once at stopping distance, direction %d" % [weapon, index])
	var miss: Dictionary = field._spawn("goblin", feet + Vector2(25, 0), "axe")
	field._tick_enemy(miss, 0.01)
	var hp_before: int = game.player.hp
	field.position_on_map += Vector2(0, 180)
	field._tick_enemy(miss, 0.3)
	check(game.player.hp == hp_before, "moving away avoids the goblin swing")
	field.position_on_map = feet


func test_monster_variants(field: Control) -> void:
	var original_time: float = field.clock
	var king: Dictionary = field._spawn("slime_king", field.position_on_map)
	for step in 5:
		field.clock = step / 4.0
		var frame := load("res://resource/Sprites/Monster/SlimeKing/%d.png" % (1 + step % 4))
		check(field._enemy_texture(king) == frame, "slime king cycles through its own four frames")
	field.clock = original_time
	var hob: Dictionary = field._spawn("hobgoblin", field.position_on_map + Vector2(50, 0))
	check(hob.humanoid.weapon == "footman_longsword_new" and hob.humanoid.sprite().path.ends_with("/FootmanLongsword"), "hobgoblin equips the footman longsword")
	check(hob.humanoid.hand.resource_path.ends_with("/Hobgoblin/Hand1.png"), "hobgoblin uses its own hand")
	check(hob.humanoid.body_anchor() == Vector2(10, 22), "cropped goblin frames align to feet")
	for moving: bool in [false, true]:
		hob.humanoid.walking = moving
		for frame in 4:
			hob.humanoid.motion = frame
			var path := "res://resource/Sprites/Monster/Hobgoblin/%d.png" % (frame + (5 if moving else 1))
			check(field._enemy_texture(hob) == load(path), "hobgoblin idle and walk " + path)
	var hp: int = game.player.hp
	field._tick_enemy(hob, 0.01)
	check(hob.humanoid.duration > 0 and game.player.hp == hp, "hobgoblin winds up its sword")
	field._tick_enemy(hob, hob.humanoid.duration * 0.7)
	check(hob.humanoid.landed and game.player.hp < hp and "홉고블린" in field.combat_log.rows.back().parts[0], "hobgoblin lands its own attack")
	game.player.hp = hp


func movement_key(code: Key, pressed: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = pressed
	Input.parse_input_event(key)
	Input.flush_buffered_events()


func test_holy_books() -> void:
	var original: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.player = original.duplicate(true)
	var p: Dictionary = game.player
	var city := str(p.city)
	p.gold = 148000
	p.items.clear()
	p.activeSkills.clear()
	p.quickSlots.fill(null)
	var skills = load("res://scripts/field_skills.gd")
	var cases := [
		["holy_heal", "HolyHeal", "E", 201, 10000, 32, 6, 60],
		["regeneration", "Regeneration", "E", 201, 12000, 18, 12, 6],
		["healing_spring", "HealingSpring", "D", 501, 36000, 56, 24, 4],
		["hemostasis", "Hemostasis", "E", 201, 8000, 10, 5, 15],
		["mass_heal", "MassHeal", "D", 501, 30000, 48, 14, 38],
		["divine_ward", "DivineWard", "D", 501, 24000, 26, 16, 40],
		["divine_blessing", "DivineBlessing", "D", 501, 28000, 32, 20, 0],
	]
	for i in cases.size():
		var row: Array = cases[i]
		var id: String = row[0]
		var book := "book_" + id
		var skill: Dictionary = game.data.active[id]
		var item: Dictionary = game.data.items[book]
		check(skill.category == "마법" and skill.school == "신성 마법" and skill.castDistance == 320
			and skill.resource == "mp" and skill.cost == row[5] and skill.cooldown == row[6]
			and skills.support_amount(skill, 25, 0) == row[7] and game.texture(skill.icon) != null, "holy spell data " + id)
		check(item.inventoryId == "SkillBook_" + row[1] and item.learnSkill == id and item.price == row[4]
			and item.grade == row[2] and skill.grade == item.grade and item.weight == 0.5, "holy book data " + id)
		p.cityReputation[city] = row[3] - 1
		check(not game.buy("bookstore", book), "reputation gate " + book)
		p.cityReputation[city] = row[3]
		check(game.buy("bookstore", book) and game.add_item(book) and game.use_item(p.items.back())
			and p.activeSkills.count(id) == 1 and p.quickSlots[i] == "skill:" + id, "learn and auto-slot " + id)
		check(not game.use_item(p.items.back()) and game.quantity(book) == 1, "preserve duplicate " + book)
	check(p.gold == 0, "holy skillbook purchase total")
	var hemostasis: Dictionary = game.data.active.hemostasis
	var mass_heal: Dictionary = game.data.active.mass_heal
	check(hemostasis.castType == "target" and hemostasis.statusEffect == "출혈 해제" and hemostasis.statusChance == 1
		and skills.support_amount(hemostasis, 50, 0) == 20, "single-target bleed removal and healing scale")
	check(mass_heal.castType == "area" and mass_heal.radius == 128 and not mass_heal.has("effectDuration")
		and mass_heal.statusEffect == "범위 회복" and mass_heal.statusChance == 1
		and skills.support_amount(mass_heal, 50, 0) == 58, "two-tile instant Mass Heal and healing scale")
	check(skills.support_amount(game.data.active.holy_heal, 25, 10, 20) == 86
		and skills.support_amount(game.data.active.holy_heal, 25, 10, 21) == 86
		and skills.support_amount(game.data.active.heal, 25, 10, 20) == 48, "holy healing cap, rounding and school isolation")
	game.player = original
	game.log_entries.assign(journal)


func test_fire_books() -> void:
	var snapshot: Dictionary = game.player.duplicate(true)
	var city := str(game.player.city)
	game.player.gold = 46000
	game.player.items.clear()
	game.player.activeSkills.clear()
	game.player.quickSlots.fill(null)
	for entry in [["flamethrowing", "SkillBook_Flamethrowing", 201, 10000], ["firestorm", "SkillBook_GreatFlame", 501, 36000]]:
		var id: String = entry[0]
		var book := "book_" + id
		game.player.cityReputation[city] = entry[2] - 1
		check(book not in game.stock("bookstore"), "grade gate for " + book)
		game.player.cityReputation[city] = entry[2]
		check(game.data.items[book].inventoryId == entry[1] and game.data.items[book].price == entry[3], "sheet ID and price for " + book)
		check(game.buy("bookstore", book) and game.add_item(book), "buy and stack " + book)
		var item: Dictionary = game.player.items.back()
		check(game.use_item(item) and item.quantity == 1 and game.player.activeSkills.has(id), "learn " + id)
		check("skill:" + id in game.player.quickSlots and not game.use_item(item) and item.quantity == 1, "slot and duplicate protection for " + id)
	check(game.player.gold == 0, "both book prices deducted")
	game.player = snapshot


func test_ground_fire(field: Control, center: Vector2) -> void:
	var fire = field.skills.ground_fire
	check(fire.FLAME.get_size() == Vector2(20 * 8, 32) and fire.BASE.get_size() == fire.FLAME.get_size(), "eight-frame ground fire strips")
	check(fire.points.size() == 5, "Great Flame leaves five fires")
	for p: Vector2 in fire.points:
		check(p.distance_to(center) + 30 <= 128 and field._passable(p), "ground fire stays inside the spell on open terrain")
	var saved: Array = field.enemies.duplicate()
	var victim: Dictionary = field._spawn("slime", fire.points[0])
	var other: Dictionary = field._spawn("slime", fire.points[1])
	other.combat = other.combat.duplicate(true)
	other.combat.magicResistance.fire = -20
	field.enemies.assign([victim, other])
	var hp: float = victim.hp
	field.clock = fire.start - 0.01
	field.skills.advance(0)
	check(victim.hp == hp, "no contact damage before flames appear")
	field.clock = fire.start + 0.01
	field.skills.advance(0)
	check(victim.hp == hp - 5 and other.hp == hp - 6, "separate targets take immediate damage")
	victim.at = fire.points[2]
	other.at = center + Vector2(150, 0)
	field.clock += 0.49
	field.skills.advance(0)
	check(victim.hp == hp - 5, "switching patches cannot double tick")
	field.clock += 0.01
	field.skills.advance(0)
	check(victim.hp == hp - 10 and other.hp == hp - 6, "half-second ticks only while standing in flames")
	victim.at = fire.points[fire.lifetimes.find(2.6)]
	other.at = fire.points[fire.lifetimes.find(3.5)]
	field.clock = fire.start + 2.7
	field.skills.advance(0)
	check(victim.hp == hp - 10 and other.hp == hp - 12, "only unexpired fires harm enemies")
	field.clock = fire.start + 3.51
	field.skills.advance(0)
	check(fire.points.is_empty() and other.hp == hp - 12, "all fires expire without a final tick")
	field.enemies.assign(saved)
	var trees: Array = field.floor_data.trees
	field.floor_data.trees = []
	var open: Vector2 = field.world_size / 2
	for attempt in 32:
		fire.ignite(field, open, 128)
		check(fire.points.size() == 5, "all five fires placed")
		for i in fire.points.size():
			for j in i:
				check(fire.points[i].distance_to(fire.points[j]) >= 80, "open ground keeps fires apart")
	fire.ignite(field, Vector2(1, 1), 128)
	check(fire.points.size() == 5, "five fires at the meadow corner")
	for p: Vector2 in fire.points:
		check(Rect2(Vector2.ZERO, field.world_size).has_point(p), "corner fires stay on the map")
	field.floor_data.trees = trees
	field.skills.reset()
	check(fire.points.is_empty(), "clear fire on floor change")


func test_taming_effect() -> void:
	var snapshot: Dictionary = game.player.duplicate(true)
	game.player.companions = []
	for pair in [[5,0], [11,0], [12,1], [23,1], [24,2], [35,2], [36,3], [99,3]]:
		check(game.Pets.capacity(pair[0]) == pair[1], "taming limit at charm %d" % pair[0])
	adventure._enter_field(adventure.Expedition.BOSS_TEST)
	var field: Control = adventure.field
	field.set_process(false)
	var skills = field.skills
	var toast: Label = root.get_node("Toast").caption
	game.player.activeSkills = ["taming"]
	game.player.quickSlots = ["skill:taming"]
	game.player.activeProgress = {}
	game.player.mp = 100
	field.cooldowns.clear()
	game.player.attributes.cha = 11
	skills.select("taming", true)
	check(skills.aiming.is_empty() and "12" in toast.text and game.player.activeProgress.is_empty(),
		"insufficient charm does not enter aiming or train taming")
	game.player.attributes.cha = 12
	for success in [false, true]:
		var enemy: Dictionary = field._spawn("wolf", field.position_on_map + Vector2(220, 0))
		field.enemies.assign([enemy])
		var point: Vector2 = field._enemy_bounds(enemy).get_center()
		var before: int = game.player.mp
		seed(13 if success else 14)
		field._cast_wheel_skill(point)
		check(game.player.mp == before - 20 and field.cooldowns.taming == 8, "taming pays normal cost and cooldown")
		check(not skills.cast("taming", point) and skills.visuals.size() == 1, "one taming animation per cast")
		var fx: Dictionary = skills.visuals.back()
		var target: Dictionary = field.field_companions.back() if success else enemy
		check(fx.id == "taming" and is_same(target, fx.target), "orbs follow the current actor")
		field.clock += 0.3
		field._tick_companions(0.1)
		skills.advance(0.3)
		check(toast.text == "길들이기" and field.clock < target.tame_reveal_at, "no early result during transfer")
		field.clock += 0.55
		skills.advance(0.55)
		check(toast.text.contains("성공" if success else "실패") and not fx.has("message"), "heart and toast reveal together")
		check(field.enemies.has(enemy) != success and game.player.mp == before - 20, "reveal does not repeat the roll")
		field.clock += 1.0
		skills.advance(1.0)
		check(skills.visuals.is_empty(), "hearts expire")
		field.cooldowns.clear()
	for count in range(1, 4):
		var foe: Dictionary = field._spawn("wolf", field.position_on_map + Vector2(220, 0))
		field.enemies.assign([foe])
		var aim: Vector2 = field._enemy_bounds(foe).get_center()
		var mp: int = game.player.mp
		var progress: Dictionary = game.player.activeProgress.duplicate(true)
		game.player.attributes.cha = (count + 1) * 12 - 1
		field._cast_wheel_skill(aim)
		check(game.player.companions.size() == count and game.player.mp == mp and field.cooldowns.is_empty()
			and progress == game.player.activeProgress and skills.visuals.is_empty() and field.enemies.has(foe)
			and not foe.has("tame_reveal_at"), "full taming slot %d costs nothing" % count)
		if count < 3:
			game.player.attributes.cha += 1
			seed(13)
			check(skills.cast("taming", aim) and game.player.companions.size() == count + 1, "new charm tier allows capture")
			field.cooldowns.clear()
			skills.reset()
	adventure.show_city()
	game.player = snapshot
	await process_frame


func check_combat_history(field: Control) -> void:
	var panel = field.combat_log
	check(panel.rows.is_empty() and not panel.bar.visible, "new expedition starts with no combat history")
	check(panel.get_global_rect() == Rect2(16, 802, 420, 262), "combat log anchored at bottom left")
	check(is_equal_approx(panel.modulate.a, 0.75) and panel.bar.get_parent() == panel, "combat history and scrollbar share 25% transparency")
	for n in range(1, 7):
		panel.attack("오크", n)
	check(not panel.bar.visible, "six combat messages fit without a scrollbar")
	for n in range(7, 102):
		panel.attack("오크", n)
	check(panel.bar.visible and panel.rows.size() == 100 and panel.rows.front().parts[1] == "2" and panel.bar.value == 94, "last 100 messages follow newest")
	var cursor: Vector2 = panel.get_global_rect().get_center()
	await click_window(cursor, MOUSE_BUTTON_WHEEL_UP)
	check(panel.bar.value == 93 and field.shortcuts.wheel_index == 0, "scroll history without switching skills")
	var top: Dictionary = panel.rows[93]
	panel.hit("오크", 12)
	check(panel.bar.value == 92 and is_same(top, panel.rows[92]), "preserve the visible entry on eviction")
	await click_window(cursor, MOUSE_BUTTON_WHEEL_DOWN)
	await click_window(cursor, MOUSE_BUTTON_WHEEL_DOWN)
	await click_window(cursor, MOUSE_BUTTON_WHEEL_DOWN)
	await click_window(cursor, MOUSE_BUTTON_RIGHT)
	check(panel.bar.value == 94 and field.shortcuts.wheel_index == 0 and field.cooldowns.is_empty(), "history consumes wheel at the edge and right click")
	panel.kill("붉은 두건 도적단 두목", 12345)
	check(panel.rows.back().parts[1] == "12345" and panel.bar.value == 94, "resumed following newest kill")


func test_skill_wheel() -> void:
	adventure._enter_field(adventure.Expedition.BOSS_TEST)
	var field: Control = adventure.field
	field.set_process(false)
	game.player.activeSkills = ["magic_arrow", "lightning_bolt"]
	game.player.quickSlots = ["skill:magic_arrow", "skill:lightning_bolt"]
	game.player.activeProgress = {}
	game.player.mp = 80
	field.cooldowns.clear()
	field.refresh_slots()
	await process_frame
	await process_frame
	field._update_camera()
	var bar = field.shortcuts
	var target: Vector2 = field.position_on_map + Vector2(100, -20)
	var cursor: Vector2 = field.world_view.transform * target
	await check_combat_history(field)
	check(bar.wheel_index == 0, "first slot selected on entry")
	await click_window(cursor, MOUSE_BUTTON_WHEEL_UP)
	check(bar.wheel_index == 9, "wheel up wraps from 1 to 0")
	await click_window(cursor, MOUSE_BUTTON_RIGHT)
	check(field.walk_target.x < 0 and field.cooldowns.is_empty(), "empty slot does not move or cast")
	await click_window(cursor, MOUSE_BUTTON_WHEEL_DOWN)
	check(bar.wheel_index == 0, "wheel down wraps from 0 to 1")
	await click_window(cursor, MOUSE_BUTTON_RIGHT)
	check(field.skills.missiles.size() == 1 and game.player.mp == 76, "one projectile per right click")
	field._use_slot(1)
	await click_window(cursor, MOUSE_BUTTON_WHEEL_DOWN)
	check(field.skills.aiming.is_empty() and bar.wheel_index == 1, "wheel switches from manual aiming to quick cast")
	await click_window(cursor, MOUSE_BUTTON_RIGHT)
	check(field.skills.scheduled.size() == 1 and field.skills.scheduled[0].point.distance_to(target) < 2 and game.player.mp == 44, "area cast at world cursor without confirmation")
	await click_window(cursor, MOUSE_BUTTON_RIGHT)
	check(bar.wheel_index == 1 and not bar.skill_success and game.player.mp == 44 and field.cooldown_labels[1].visible, "cooldown keeps selection without extra cost")
	field.cooldowns.lightning_bolt = 0.101
	field._update_hud()
	check(field.cooldown_labels[1].text == "0.2", "cooldown rounds up to the next visible tenth")
	field.cooldowns.lightning_bolt = 0.1
	field._update_hud()
	check(field.cooldown_labels[1].text == "0.1", "cooldown refreshes on the tenth boundary")
	field.cooldowns.clear()
	field._update_hud()
	check(not field.cooldown_labels[1].visible and not field.quick_buttons[1].disabled, "zero cooldown restores the slot")
	game.player.mp = 0
	await click_window(cursor, MOUSE_BUTTON_RIGHT)
	check(field.cooldowns.is_empty() and field.skills.scheduled.size() == 1 and root.get_node("Toast").caption.text.contains("MP"), "low mana only posts a warning")
	game.player.mp = 80
	await click_window(bar.buttons.F2.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	var popup: Window = adventure._top_modal()
	check(popup == null and game.player.mp == 80, "right click on empty potion slot neither opens a picker nor casts")
	if popup:
		popup.hide()
		await process_frame
	adventure.show_city()
	await process_frame


func test_field_shortcuts() -> void:
	var snapshot: Dictionary = game.player.duplicate(true)
	var logs: Array = game.log_entries.duplicate()
	game.player.activeSkills.erase("dash")
	game.player.skillCooldowns.clear()
	game.player.items.clear()
	for id in ["magic_greater", "health_lesser", "magic", "health", "magic", "book_dash"]:
		game.add_item(id)
	adventure._enter_field(game.data.regions[0])
	var field: Control = adventure.field
	field.set_process(false)
	await process_frame
	await process_frame
	var bar = field.shortcuts
	var buttons: Dictionary = bar.buttons
	var first: Vector2 = buttons.character.global_position
	check(first.x - buttons.dash.get_global_rect().end.x == 112, "menu 100px farther right than preview")
	check(not buttons.dash.visible and buttons.F1.visible and buttons.F2.visible, "only unknown dash is hidden")
	for section: String in bar.MENU:
		var rect: Rect2 = buttons[section].get_global_rect()
		check(rect.position.y == first.y and rect.end.x < field.size.x, "one field menu row on screen")
		await click_window(rect.get_center())
		var panel: Window = adventure._top_modal()
		check(panel != null and panel.get_meta("section") == section and not field.can_process(), "field menu opens and pauses " + section)
		if panel:
			panel.hide()
			await process_frame
	var shortcut := InputEventKey.new()
	shortcut.pressed = true
	shortcut.physical_keycode = KEY_SPACE
	field._unhandled_key_input(shortcut)
	check(field.attack_duration == 0 and field.skills.dash_left == 0, "unlearned Space never attacks")
	adventure._service_popup("inventory")
	await process_frame
	var owner: PopupPanel = adventure.personal_popup
	adventure._apply_item_action(owner, "use", game.player.items.back(), "")
	await process_frame
	await process_frame
	var help := adventure._top_modal() as PopupPanel
	check(help != owner and help.get_meta("section") == "dash_help", "first dash lesson opens help")
	check(help.get_meta("scrim").color.a == 0.75 and owner.get_meta("scrim").color.a == 0.75, "dash help dims owner and world")
	var confirm: Button = help.find_children("*", "Button", true, false).filter(func(b): return b.text == "확인")[0]
	check(absf(confirm.get_global_rect().get_center().x - help.size.x / 2.0) <= 1, "centered dash confirmation")
	confirm.pressed.emit()
	await process_frame
	await process_frame
	check(adventure._top_modal() == owner and owner.get_meta("scrim").color.a == 0.25, "confirmation returns to inventory")
	check(game.save_slot(3) == OK and game.load_slot(3) and "dash" in game.player.activeSkills, "learned dash survives reload")
	game.add_item("book_dash")
	adventure._apply_item_action(owner, "use", game.player.items.back(), "")
	check(adventure._top_modal() == owner and game.quantity("book_dash") == 1, "duplicate book does not repeat dash help")
	owner.hide()
	await process_frame
	field.refresh_slots()
	check(buttons.dash.visible and buttons.character.global_position == first and not game.player.quickSlots.has("skill:dash"), "learned dash appears without moving menu or binding a number")
	game.player.sp = 1
	field._update_hud()
	check(bar.low_sp, "dash warns about insufficient SP")
	game.player.sp = game.stats().sp
	game.player.spRecovering = false
	movement_key(KEY_RIGHT, true)
	field._unhandled_key_input(shortcut)
	movement_key(KEY_RIGHT, false)
	check(bar.remaining == 5 and field.skills.dash_left == 192, "Space casts movement dash with cooldown")
	field.cooldowns.dash = 0
	field._update_hud()
	check(bar.flashes.has("dash"), "dash ready flash")
	check(buttons.F1.disabled and buttons.F2.disabled and buttons.F1.tooltip_text.is_empty(), "held potions do not fill shortcuts")
	var toast := root.get_node("Toast")
	toast.hide()
	game.player.hp = 1
	game.player.mp = 1
	for key in [KEY_F1, KEY_F2, KEY_F3, KEY_F4]:
		shortcut.physical_keycode = key
		field._unhandled_key_input(shortcut)
	await click_window(buttons.F1.get_global_rect().get_center())
	await click_window(buttons.F2.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	check(not toast.visible and not adventure._top_modal() and game.player.hp == 1 and game.player.mp == 1 and field.attack_duration == 0, "empty potion keys and clicks are inert")
	check(not game.assign_consumable("F1", "book_dash") and not game.assign_consumable("F2", "health_supreme"), "only an owned potion can be bound")
	adventure._service_popup("inventory")
	await process_frame
	owner = adventure.personal_popup
	var grid: Control = owner.find_children("*", "Control", true, false).filter(func(c): return c.has_signal("item_moved") and c.layout == 0)[0]
	for target in ["취소", "F1", "F2"]:
		var type := "health" if target == "F2" else "magic"
		var item: Dictionary = game.player.items.filter(func(i): return i.type == type)[0]
		grid.item_selected.emit(item)
		await process_frame
		var actions := owner.get_node("ItemActions").find_children("*", "Button", true, false)
		check(actions[1].text == "퀵슬롯", "potion action below use")
		actions[1].pressed.emit()
		await process_frame
		await process_frame
		var picker := adventure._top_modal() as PopupPanel
		check(picker.get_meta("section") == "quick_slots" and picker.get_meta("scrim").color.a == 0.75 and owner.get_meta("scrim").color.a == 0.75, "potion assignment dims inventory and world")
		var choices := picker.find_children("*", "Button", true, false).filter(func(b): return b.text != "X")
		check(choices.map(func(b): return b.text.get_slice("\n", 0)) == ["F1", "F2", "F3", "F4", "취소"], "four consumable keys and cancel")
		check(absf(choices[4].get_global_rect().get_center().x - picker.size.x / 2.0) <= 1, "centered cancel")
		for button: Button in choices:
			if button.text.get_slice("\n", 0) == target:
				button.pressed.emit()
		await process_frame
		await process_frame
		check(adventure._top_modal() == owner and not field.can_process(), "potion picker returns to inventory")
		if target == "취소":
			check(game.player.potionSlots.is_empty(), "cancel keeps all slots empty")
	owner.hide()
	await process_frame
	check(bar.amounts.F1 == 2 and bar.amounts.F2 == 1 and game.player.potionSlots == {"F1":"magic", "F2":"health"}, "mana on F1 and health on F2 without consumption")
	check(game.save_slot(3) == OK and game.load_slot(3) and game.player.potionSlots == {"F1":"magic", "F2":"health"}, "save both custom potion bindings")
	game.player.hp = game.stats().hp
	shortcut.physical_keycode = KEY_F2
	field._unhandled_key_input(shortcut)
	check(game.quantity("health") == 1 and game.consumable_remaining("health") == 0 and "최대치" in toast.caption.text, "full HP protects potion on F2")
	game.player.hp = 1
	field._unhandled_key_input(shortcut)
	check(game.quantity("health") == 0 and game.player.hp > 1 and buttons.F2.disabled and game.player.potionSlots.F2 == "health", "last health potion disables F2 without forgetting it")
	shortcut.physical_keycode = KEY_F1
	field._unhandled_key_input(shortcut)
	check(game.player.mp > 1 and bar.amounts.F1 == 1, "F1 uses assigned mana potion")
	check(game.consumable_remaining("health_lesser") == 3 and game.consumable_remaining("magic") == 3, "independent HP and MP cooldowns persist after depletion")
	game.player.hp = 1
	game.player.mp = 1
	check(game.assign_consumable("F2", "magic_greater"), "change grade and slot during cooldown")
	bar.refresh_consumables()
	bar.use_consumable("F2")
	field._unhandled_key_input(shortcut)
	await click_window(buttons.F1.get_global_rect().get_center())
	check(game.player.mp == 1 and game.quantity("magic") == 1 and game.quantity("magic_greater") == 1, "keys, clicks and changing grade share cooldown")
	check(bar.consumable_tenths.F1 == 30 and bar.consumable_tenths.F2 == 30, "both slots display the same cooldown")
	var lesser: Dictionary = game.player.items.filter(func(it): return it.type == "health_lesser")[0]
	check(not game.use_item(lesser) and game.player.hp == 1 and game.quantity("health_lesser") == 1, "inventory cannot bypass potion cooldown")
	game.tick_consumables(2.99)
	check(not game.use_item(lesser) and game.save_slot(3) == OK and game.load_slot(3) and is_equal_approx(game.consumable_remaining("health"), 0.01), "failed attempts and save/load preserve time left")
	game.tick_consumables(0.01)
	check(game.consumable_remaining("magic") == 0 and game.consumable_remaining("health") == 0, "cooldown ends after exactly three seconds")
	game.player.potionSlots.erase("F2")
	bar.refresh_consumables()
	await click_window(buttons.F1.get_global_rect().get_center())
	check(game.player.mp > 1 and buttons.F1.disabled and game.player.potionSlots.F1 == "magic" and game.quantity("magic_greater") == 1, "last potion click never changes grade")
	game.player.potionSlots = {"hp":{"type":"health_lesser","auto":false}, "mp":{"type":"","auto":true}}
	check(game.save_slot(3) == OK and game.load_slot(3) and game.player.potionSlots == {"F1":"health_lesser"}, "migrate only explicit legacy selections")
	check(game.consume_type("health_lesser") and game.player.potionSlots.F1 == "health_lesser", "empty binding retained for restock")
	game.player.potionSlots = {"Q":"health_lesser", "E":"magic_greater", "F3":"book_dash", "F4":"missing"}
	check(game.save_slot(3) == OK and game.load_slot(3) and game.player.potionSlots == {"F1":"health_lesser", "F2":"magic_greater"}, "migrate Q/E including depleted slot, discard invalid types")
	check(game.add_item("health_lesser") and game.add_item("bread") and game.add_item("apple"), "restock and add foods")
	check(game.assign_consumable("F3", "bread") and game.assign_consumable("F4", "apple"), "assign both edible goods")
	bar.refresh_consumables()
	check(not buttons.F1.disabled and buttons.F1.position.x == -260 and buttons.F4.position.x == -74 and buttons.F4.position.y == buttons.F1.position.y, "restock enables matching grade in A layout")
	game.player.satiety = 10
	shortcut.physical_keycode = KEY_F3
	field._unhandled_key_input(shortcut)
	check(game.player.satiety == 40 and game.consumable_remaining("apple") == 2 and game.consumable_remaining("health_lesser") == 0, "F3 restores satiety, food timer independent of potions")
	shortcut.physical_keycode = KEY_F4
	field._unhandled_key_input(shortcut)
	check(game.player.satiety == 40 and not game.use_item(game.player.items.filter(func(it):return it.type == "apple")[0]), "F4 and inventory respect shared food timer")
	check(game.save_slot(3) == OK and game.load_slot(3) and game.player.potionSlots.size() == 4 and game.consumable_remaining("apple") > 0, "four preferences and food cooldown survive reload")
	game.tick_consumables(2)
	shortcut.alt_pressed = true
	field._unhandled_key_input(shortcut)
	check(game.player.satiety == 40, "modified F4 never consumes items")
	shortcut.alt_pressed = false
	await click_window(buttons.F4.get_global_rect().get_center())
	check(game.player.satiety == 50 and game.player.potionSlots.F4 == "apple", "use food by click, retain registration")

	game.player = snapshot
	game.log_entries.assign(logs)
	adventure.show_city()


func test_combat_growth() -> void:
	var field: Control = adventure.Expedition.new()
	field.region = adventure.Expedition.BOSS_TEST
	root.add_child(field)
	field.set_process(false)
	var p: Dictionary = game.player
	# Isolate base equipment from practice gained in preceding field tests.
	p.skills = game.data.templates.sword.skills.duplicate(true)
	p.items.clear()
	var hand := {"type": "sword", "slot": "left", "quantity": 1}
	p.items.append(hand)
	p.attributes["int"] = 5
	for row in [["sword", 3.5], ["axe", 4.0], ["mace", 4.5],
			["spear", 2.5], ["bow", 1.0], ["staff", 2.5], ["poleaxe", 2.5]]:
		hand.type = row[0]
		p.attributes.str = 8
		p.attributes.agi = 8
		var base: float = game.stats().attack
		p.attributes.str += 20
		check(is_equal_approx(game.stats().attack, base + row[1]), "STR scaling " + row[0])
		p.attributes.agi += 20
		check(is_equal_approx(game.stats().attack, base + 5), "AGI scaling " + row[0])
	hand.type = "staff"
	check(game.stats().magicAttack == 7, "staff baseline at INT 5")
	p.attributes["int"] = 20
	check(game.stats().magicAttack == 10.75, "staff and INT stack without truncation")
	hand.type = "sword"
	check(game.stats().magicAttack == 3.75, "INT works without a staff")
	var count := 0
	for skill: Dictionary in game.data.active.values():
		if skill.category != "마법" or skill.multiplier <= 0:
			continue
		count += 1
		var previous := 0.0
		for level in 101:
			var power: float = field.FieldSkills.magic_power(skill, 7, level)
			check(power > previous and field.FieldSkills.resource_cost(skill, level) == skill.cost, "magic growth and MP " + skill.id)
			previous = power
	check(count == 13 and field.FieldSkills.resource_cost(game.data.active["return"], 10) == 37, "offensive spells and cheaper Return")
	hand.type = "staff"
	p.attributes["int"] = 5
	p.attributes["for"] = 5
	p.activeSkills = ["magic_arrow", "mana_scatter", "taming"]
	p.activeProgress = {"magic_arrow": {"level": 10, "xp": 0}}
	p.hp = 200
	p.sp = 28
	p.mp = 20
	p.spRecovering = false
	field.cooldowns.clear()
	check(field.skills.cast("magic_arrow", field.position_on_map + Vector2.RIGHT * 100), "cast trained magic arrow")
	check(p.mp == 16 and is_equal_approx(field.skills.missiles.back().damage, 8.4), "fractional projectile power and fixed MP")
	p.attributes.cha = 24
	for id in ["mana_scatter", "taming"]:
		p.activeProgress[id] = {"level": 0, "xp": 9}
		for attempt in 2:
			var target: Dictionary = field._spawn("slime", field.position_on_map + Vector2(70, 0))
			field.enemies.assign([target])
			field.cooldowns.clear()
			p.mp = game.stats().mp
			if id == "taming":
				seed(14) # Roll a failed capture without using an invalid charm value.
			check(field.skills.cast(id, field._enemy_bounds(target).get_center()) and p.mp == 0 and p.activeProgress[id].level == 1,
				"can still cast after first level up " + id + str(attempt))
	var option := {"id": "magicDefense", "value": 0}
	p.items.append({"type": "copper_ring", "slot": "ring1", "options": [option]})
	p.items.append({"type": "blue_mage_tunic", "slot": "body"})
	var queen: Dictionary = game.data.monsters.queen_spider
	for bonus in [0, 22]:
		option.value = bonus
		check(game.stats().magicDefense == 18 + bonus and game.stats().defense == 20, "armor and ring defenses")
		for magic in [true, false]:
			var power: float = queen.magicAttack if magic else queen.damage
			var defense := 18 + int(bonus) if magic else 20
			var fraction := 0.36 if magic else 1.0
			for i in 12:
				seed(2401 + i)
				var expected := maxi(1, roundi(field._damage(power, defense) * fraction))
				seed(2401 + i)
				p.hp = 200
				check(field._take_monster_hit(queen, fraction, magic) and p.hp == 200 - expected, "player defense follows damage type")
	field.free()


func test_element_damage() -> void:
	var snapshot: Dictionary = game.player.duplicate(true)
	var field: Control = adventure.Expedition.new()
	field.region = adventure.Expedition.BOSS_TEST
	root.add_child(field)
	field.set_process(false)
	var p: Dictionary = game.player
	p.items.clear()
	p.attributes["int"] = 5
	for entry: Array in game.data.attributes:
		var key: String = entry[0]
		p.attributes[key] += 40
		var raised: Dictionary = game.stats()
		p.attributes[key] -= 40
		check(raised.magicAttack == (10 if key == "int" else 0), "only INT raises shared magic power " + key)
		for element: String in game.MAGIC_ELEMENTS.values():
			check(game.resistance(raised, element) == 0, "attributes leave resistance unchanged " + key + "/" + element)
	p.attributes.luk = 55
	p.attributes.agi = 400
	var target: Dictionary = field._spawn("queen_spider", field.position_on_map + Vector2.RIGHT * 80)
	target.hp = 100000
	var groups := {
		"normal": ["magic_arrow", "mana_barrage", "mana_scatter", "magic_blade", "magic_cannon"],
		"fire": ["fireball", "flamethrowing", "firestorm"],
		"ice": ["iceball", "frost_cloud"],
		"electric": ["electric_shock", "chain_lightning", "lightning_bolt"],
	}
	check(target.combat.magicDefense == 40 and game.element_multiplier(target.combat, "fire") == 1.2, "queen fire weakness from sheet")
	check(game.element_multiplier(game.data.monsters.gray_wolf, "fire") == 0.75 and game.element_multiplier(game.data.monsters.redmane_boar, "ice") == 0.75, "forest bosses use opposite resistances")
	# Make normal and ice distinct to catch a fallback to the wrong school.
	target.combat = target.combat.duplicate(true)
	target.combat.magicResistance.ice = -10
	var factors := {"normal": 0.9, "fire": 1.2, "ice": 1.1, "electric": 0.8}
	for school: String in groups:
		for id: String in groups[school]:
			var skill: Dictionary = game.data.active[id].duplicate()
			skill.statusChance = 1.0
			for i in 8:
				target.erase("status")
				seed(3120 + i)
				var base: float = field._damage_roll(80, 40) * factors[school]
				var amount := floori(base * (2.5 if randf() < 0.3 else 1.0))
				var before: float = target.hp
				seed(3120 + i)
				field.skills.hit(target, skill, 80)
				check(target.hp == before - amount, "apply only matching resistance before crit " + id)
				if skill.get("statusEffect") == "화상":
					check(target.status["화상"].damage == floori(base * 0.1), "burn inherits resistance only once")
				if school == "electric":
					check(target.status.has("감전") and target.status["감전"].until == field.clock + 6, "initial electric hit shocks " + id)
					# Reuse the damage roll and crit so only the target's status differs.
					seed(3120 + i)
					field.skills.hit(target, skill, 80)
					check(target.hp == before - 2 * amount, "shock grants no extra AGI damage " + id)
					check(not target.status.has("감전") and target.status.has("기절") and target.status["기절"].until == field.clock + 2, "second electric hit converts shock to stun " + id)
				field.effects.clear()
	seed(88)
	var physical: int = field._damage(80, target.combat.defense)
	seed(88)
	check(field._direct_hit(target, 80, false).base == physical, "physical hits bypass resistance")
	var armor: Dictionary = game.data.items.blue_mage_tunic
	armor.magicResistance = {"normal": 20, "fire": 100, "ice": -100}
	p.items.append({"type": "blue_mage_tunic", "slot": "body"})
	p.items.append({"type": "copper_ring", "slot": "ring1", "options": [{"id": "normalResistance", "value": 10}]})
	var stats: Dictionary = game.stats()
	check(game.element_multiplier(stats, "normal") == 0.7 and game.element_multiplier(stats, "fire") == 0.25 and game.element_multiplier(stats, "ice") == 1.5, "sum equipped resistance, then cap")
	var queen: Dictionary = game.data.monsters.queen_spider
	p.hp = 200
	seed(89)
	var expected := roundi(floorf(field._damage_roll(queen.magicAttack, stats.magicDefense) * 0.7) * 0.36)
	seed(89)
	field._take_monster_hit(queen, 0.36, true)
	check(p.hp == 200 - expected, "queen venom checks player normal resistance")
	seed(89)
	expected = roundi(floorf(field._damage_roll(queen.magicAttack, 40) * 0.9) * 0.36)
	seed(89)
	var hp: float = target.hp
	field._hit_companion(target, queen, 0.36, true)
	check(target.hp == hp - expected, "companions use their own resistance")
	armor.erase("magicResistance")
	field.free()
	game.player = snapshot


func test_status_cards() -> void:
	var field: Control = adventure.Expedition.new()
	field.region = adventure.Expedition.BOSS_TEST
	root.add_child(field)
	field.set_process(false)
	var p: Dictionary = game.player
	p.hp = 1000
	p.satiety = 31
	p.sp = game.stats().sp
	var hud = field.status_cards
	var history: Array = field.combat_log.rows
	field._update_hud()
	check(not hud.visible and is_equal_approx(hud.self_modulate.a, 0.75), "hide empty status stack, use 75 percent opacity")
	check(hud.position == field.combat_log.position - Vector2(0, 8), "status stack follows combat log")
	p.sp = 3.95
	field._update_hud()
	p.attributes.end += 1
	field._update_hud()
	var limit: int = game.stats().sp
	check(field.resources.sp.meter.max_value == limit and field.resources.sp.label.text == "SP 3 / %d" % limit, "unchanged SP still reflects a new limit")
	p.sp = 4.01
	field._update_hud()
	check(field.resources.sp.label.text == "SP 4 / %d" % limit, "fractional SP updates on a whole point")
	p.attributes.end -= 1
	p.sp = game.stats().sp
	p.satiety = 30
	field._apply_bleed({}, "붉은 늑대")
	field._apply_poison({}, "거대 거미")
	field.stun_party_member({}, 1.0)
	field._update_hud()
	check(hud.visible and hud.cards.map(func(c): return c.title) == ["허기", "출혈", "중독", "기절"], "condition and timed cards stack in stable order")
	check(hud.cards[0].bar == 0 and hud.cards[1].bar == hud.BAR_WIDTH, "only timed effects get bars")
	field.clock = 0.5
	field._update_hud()
	check(hud.cards.back().bar == hud.BAR_WIDTH / 2, "stun countdown follows combat time")
	field._apply_bleed({}, "거대 칼날 거미")
	field.stun_party_member({}, 1.5)
	field._update_hud()
	check(history.size() == 3 and hud.cards.size() == 4 and hud.cards[1].bar == hud.BAR_WIDTH and hud.cards.back().bar == hud.BAR_WIDTH, "refresh bars without duplicates")
	p.satiety = 0
	field.clock = 1.5
	field._update_hud()
	check(hud.cards.size() == 3 and hud.cards[0].title == "배고픔" and hud.cards.back().title == "중독", "hunger replaced and stun expired")
	field.clock = 5.0
	field._tick_periodic_damage(field.player_bleed, {}, "출혈")
	field._tick_periodic_damage(field.player_poison, {}, "중독")
	field._update_hud()
	check(history.size() == 3 and hud.cards.size() == 1, "ticks leave history unchanged and expired cards disappear")
	field._apply_poison({}, "거대 거미")
	check(history.size() == 4, "a new infection after expiry logs again")
	p.satiety = 100
	field._enter_floor(0, false)
	check(not hud.visible, "floor change clears timed effects")
	p.sp = 0
	field._update_hud()
	check(hud.cards.size() == 1 and hud.cards[0].title == "탈진" and hud.cards[0].bar == 0, "exhaustion is untimed")
	p.sp = game.stats().sp
	field.skills.dodge_until = field.clock + field.FieldSkills.DODGE_SECONDS
	field._update_hud()
	check(hud.cards.size() == 1 and hud.cards[0].buff and hud.cards[0].bar > 0, "dodge uses green timed card")
	field.clock += 1.0
	var foe: Dictionary = field._spawn("slime", field.position_on_map)
	foe.hp = 1
	field.skills.apply_status(foe, "중독", 0)
	field.skills.apply_status(foe, "중독", 0)
	field._update_hud()
	check(not hud.visible and history.size() == 5 and history.back().parts[1] == "중독", "monster ailments never appear on player cards")
	field.clock += 1.0
	field.skills.tick_status(foe)
	check(foe.hp == 0 and history.size() == 6 and history.back().kind == field.CombatLog.Event.KILL, "lethal status tick still records kill without damage row")
	field.free()


func test_luck() -> void:
	var field: Control = adventure.Expedition.new()
	field.region = adventure.Expedition.BOSS_TEST
	root.add_child(field)
	field.set_process(false)
	var p: Dictionary = game.player
	p.items.clear()
	p.attributes.luk = 5
	p.attributes.agi = 5
	var stats: Dictionary = game.stats()
	check(stats.criticalChance == 5 and stats.criticalRate == 151 and stats.discovery == 10 and stats.dropBonus == 0, "default luck and agility")
	p.attributes.luk = 20
	p.attributes.agi = 20
	stats = game.stats()
	check(stats.criticalChance == 12.5 and stats.criticalRate == 155 and stats.discovery == 40 and stats.dropBonus == 15, "luck growth")
	check(is_equal_approx(game.drop_percent(6, stats.dropBonus), 6.9), "discovery scales the base rate proportionally")
	var ring := {"type": "copper_ring", "options": [{"id": "luk", "value": 5}, {"id": "agi", "value": 4},
		{"id": "criticalChance", "value": 3}, {"id": "criticalRate", "value": 10}, {"id": "discovery", "value": 6}]}
	p.items.append(ring)
	check(game.luck_stats().criticalChance == 12.5, "unequipped bonuses ignored")
	ring.slot = "ring1"
	stats = game.stats()
	check(stats.criticalChance == 18 and stats.criticalRate == 166 and stats.discovery == 56 and stats.dropBonus == 23, "equipped luck and critical options")
	p.attributes.luk = 55
	p.attributes.agi = 400
	stats = game.stats()
	check(stats.criticalChance == 30 and stats.criticalRate == 250 and stats.dropBonus == 50, "caps include gear")
	check(game.drop_percent(70, 50) == 95 and game.drop_percent(100, 50) == 100, "random drops capped, guaranteed drops preserved")
	var target: Dictionary = field._spawn("slime", field.position_on_map + Vector2(60, 0))
	target.hp = 100000
	var skill: Dictionary = game.data.active.fireball.duplicate(true)
	skill.statusEffect = "화상"
	skill.statusChance = 1.0
	var criticals := 0
	for i in 64:
		# Replay the rolls to check the exact order of variance, crit and rounding.
		seed(7300 + i)
		var base: float = field._damage_roll(41, target.combat.get("magicDefense", 0))
		var critical := randf() < 0.3
		var amount := floori(base * (2.5 if critical else 1.0))
		var before: float = target.hp
		seed(7300 + i)
		field.skills.hit(target, skill, 41)
		var fx: Dictionary = field.effects.back()
		var rows: Array = field.combat_log.rows
		if i == 0:
			check(rows.back().parts[1] == "화상", "first burn logs its application after the direct hit")
		var row: Dictionary = rows[-2] if i == 0 else rows.back()
		check(target.hp == before - amount and fx.critical == critical and fx.outline == Color.BLACK, "crit after defense before rounding")
		check(target.status["화상"].damage == floori(base * 0.1), "critical bonus excluded from burn")
		if critical:
			criticals += 1
			check(fx.label == str(amount) + "!" and fx.color == Color("#ff3030") and fx.px == 30 and row.parts[2] == " 피해 (치명타)", "B critical and log")
		else:
			check(fx.label == str(amount) and fx.color == Color.WHITE and fx.px == 24 and row.parts[2] == " 피해", "B normal and log")
		field.effects.clear()
	check(criticals > 0 and criticals < 64, "both outcomes exercised")
	field._deal_damage(target, 5, field.DamageKind.GROUND_FIRE)
	field._deal_damage(target, 3)
	check(field.effects[0].label == "5" and field.effects[1].label == "3" and field.effects[0].at.y < field.effects[1].at.y, "periodic damage stays fixed and labels separate")
	for i in 20:
		field._hit(target, 40, false, 1.0, true)
		check(not field.effects.back().critical, "companion never borrows player critical chance")
	var original: Array = game.data.drops.goblin
	game.data.drops.goblin = [{"type": game.EQUIPPED_DROP, "percent": 20}, {"type": "slime_gel", "percent": 20}, {"type": "slime_gel", "percent": 100}]
	for i in 64:
		seed(8400 + i)
		var weapon := randf() < 0.30
		var extra := randf() < 0.30
		seed(8400 + i)
		var rewards: Array = game.roll_monster_drops("goblin", "axe")
		check(rewards.has("axe") == weapon and rewards.count("slime_gel") == 1 + int(extra), "independent boosted loot rolls")
	game.data.drops.goblin = original
	field.free()


func test_combat_passives() -> void:
	var field: Control = adventure.Expedition.new()
	field.region = adventure.Expedition.BOSS_TEST
	root.add_child(field)
	field.set_process(false)
	var p: Dictionary = game.player
	p.skills = game.data.templates.sword.skills.duplicate(true)
	check(game.combat_passives.size() == 15, "only combat passives use the new curve")
	var original_spirit: int = p.attributes["for"]
	p.attributes["for"] = 23
	game.practice("aura", 20)
	check(p.skills.aura.level == 0 and p.skills.aura.xp == 0, "locked Aura cannot earn practice")
	p.attributes["for"] = 24
	for id: String in game.combat_passives:
		var armor := id in ["shield", "light_armor", "heavy_armor"]
		var base := 10 if armor else (20 if id.ends_with("_magic") or id == "aura" else 30)
		var rate := (4 if id == "heavy_armor" else 3) if armor else (0 if id == "aura" else 2)
		var progress: Dictionary = p.skills[id]
		for level in 20:
			var cost := base * (level + 1)
			check(game.passive_xp_needed(id, level) == cost, "XP curve " + id)
			game.practice(id, cost - 1)
			check(progress.level == level and progress.xp == cost - 1, "below threshold " + id)
			game.practice(id, 1)
			check(game.passive_percent(id) == rate * (level + 1) and progress.xp == 0, "passive growth " + id)
		game.practice(id, 500)
		check(progress.level == 20 and progress.xp == 0 and game.passive_xp_needed(id, 20) == 0, "passive cap " + id)
	p.attributes["for"] = original_spirit
	game.practice("reading", 110)
	check(p.skills.reading.level == 1 and p.skills.reading.xp == 10, "life practice unchanged")
	p.attributes.str = 8
	p.attributes.agi = 8
	p.items = [{"type": "sword", "slot": "left"}, {"type": "mace", "slot": "right"}]
	p.skills.mace.level = 5
	check(game.attack_text(game.stats()) == "9 / 8" and is_equal_approx(game.stats().offhandAttack, 8.6), "each weapon keeps its fractional mastery bonus")
	p.items[0].type = "bow"
	p.items[1].type = "arrow"
	p.items[1].quantity = 5
	check(is_equal_approx(game.stats().attack, 13.8), "arrow and attributes excluded from bow bonus")
	p.items = [{"type": "plate_armor", "slot": "body"}, {"type": "kite_shield", "slot": "right"}]
	check(is_equal_approx(game.stats().defense, 70.4) and game.stats().magicDefense == 10, "shield and heavy armor bonuses")
	p.items[0].type = "blue_mage_tunic"
	check(is_equal_approx(game.stats().defense, 44.8) and game.stats().magicDefense == 18, "only physical defense scales")
	p.skills = game.data.templates.sword.skills.duplicate(true)
	p.hp = 1000
	var attacker := {"name": "테스트", "damage": 30, "magicAttack": 30}
	field._take_monster_hit(attacker)
	field.clock += 0.49
	field._take_monster_hit(attacker)
	check(p.skills.shield.xp == 1 and p.skills.light_armor.xp == 1, "independent defensive practice with cooldown")
	field.clock += 0.01
	field._take_monster_hit(attacker, 1, true)
	check(p.skills.shield.xp == 1 and p.skills.light_armor.xp == 2, "magic cannot train shields")
	field.clock += 1
	field.skills.dodge_until = field.clock + 1
	field._take_monster_hit(attacker)
	field._hurt_player(1)
	check(p.skills.shield.xp == 1 and p.skills.light_armor.xp == 2, "no dodge or DOT practice")
	p.items = [{"type": "staff", "slot": "left"}]
	p.attributes["int"] = 5
	p.mp = 100
	p.activeSkills = ["magic_arrow", "fireball"]
	p.activeProgress = {"magic_arrow": {"level": 10, "xp": 0}}
	p.skills.normal_magic.level = 10
	field.cooldowns.clear()
	var point: Vector2 = field.position_on_map + Vector2.RIGHT * 90
	check(field.skills.cast("magic_arrow", point) and is_equal_approx(field.skills.missiles.back().damage, 9.8), "add school and active growth")
	check(not field.skills.cast("magic_arrow", point) and p.skills.normal_magic.xp == 1, "no XP for rejected cast")
	check(field.skills.cast("fireball", point) and is_equal_approx(field.skills.missiles.back().damage, 7.0) and p.skills.fire_magic.xp == 1, "separate magic schools")
	# Exercise future school tags without reclassifying any shipped skill.
	game.player = p.duplicate(true)
	var caster: Dictionary = game.player
	var arrow: Dictionary = game.data.active.magic_arrow
	game.data.active.magic_arrow = arrow.merged({"school": "신성 마법"}, true)
	caster.skills.holy_magic.level = 5
	field.cooldowns.clear()
	check(field.skills.cast("magic_arrow", point) and is_equal_approx(field.skills.missiles.back().damage, 9.1),
		"Holy Magic adds its own 10 percentage points to level 10 spell damage")
	check(not field.skills.cast("magic_arrow", point) and caster.skills.holy_magic.xp == 1 and caster.skills.normal_magic.xp == 1,
		"one Holy Magic XP per successful cast, independent of Normal Magic")
	game.data.active.magic_arrow = arrow
	var swing: Dictionary = game.data.active.heavy_swing
	game.data.active.heavy_swing = swing.merged({"usesAura": true})
	caster.items = [{"type": "axe", "slot": "left"}]
	caster.activeSkills.append("heavy_swing")
	caster.sp = 50
	caster.attributes["for"] = 23
	check(not field.skills.cast("heavy_swing", point) and caster.sp == 50 and caster.skills.aura.xp == 0,
		"Aura technique locked at 23 without cost or practice")
	caster.attributes["for"] = 24
	check(field.skills.cast("heavy_swing", point) and not field.skills.cast("heavy_swing", point) and caster.skills.aura.xp == 1,
		"Aura technique available at 24 with one XP per successful cast")
	game.data.active.heavy_swing = swing
	game.player = p
	field.free()


func test_active_skills() -> void:
	test_fire_books()
	test_holy_books()
	var snapshot: Dictionary = game.player.duplicate(true)
	check(not game.data.active.has("head_splitter"), "removed axe skill unavailable")
	var older_mace := {"startingWeapon": "mace", "activeSkills": [], "quickSlots": ["skill:meditation", null]}
	game._migrate_weapon_skills(older_mace)
	game._migrate_weapon_skills(older_mace)
	check(older_mace.activeSkills.is_empty() and older_mace.quickSlots == ["skill:meditation", null], "loading a mace never grants Smash")
	var legacy: Dictionary = snapshot.duplicate(true)
	legacy.skillSchema = 2
	legacy.skills.sword = {"level": 1, "xp": 5}
	legacy.skills.reading = {"level": 3, "xp": 12}
	legacy.skills.erase("holy_magic")
	legacy.skills.erase("aura")
	legacy.activeSkills = ["head_splitter", "double_slash"]
	legacy.activeProgress = {"head_splitter": {"level": 4, "xp": 3}}
	legacy.activeProgress.double_slash = {"level": 6, "xp": 13}
	legacy.skillCooldowns = {"head_splitter": 1.3, "double_slash": 2.25}
	legacy.quickSlots[4] = "skill:double_slash"
	legacy.items.append({"type": "book_double_slash", "x": 6, "y": 7, "quantity": 2})
	var carrier: String = legacy.randomNpcs[0].id
	var other: String = legacy.randomNpcs[1].id
	legacy.randomNpcs[0].skills = [{"id":"double_slash", "level":5}]
	legacy.npcBags = {
		carrier:{"gold":0, "items":[{"type":"book_double_slash", "x":1, "y":0, "quantity":3}]},
		other:{"gold":0, "items":{"book_double_slash":4}}}
	legacy.partyLoot = [{"region":"grassland", "returned":true,
		"members":[{"id":"player", "name":"Player", "rank":"G", "rate":90},
			{"id":carrier, "name":"NPC", "rank":"F", "rate":10}],
		"bags":{"player":{"book_double_slash":5}, carrier:{"book_double_slash":6}},
		"cells":{Vector2i(5, 7):{"type":"book_double_slash", "quantity":5, "shared":true}}}]
	legacy.quickSlots[0] = "skill:head_splitter"
	legacy.quickSlots[7] = "skill:dash"
	legacy.items.append({"type": "book_head_splitter", "x": 7, "y": 7, "count": 2})
	var original_path: String = game.save_path
	game.save_path += ".legacy"
	var slots := ConfigFile.new()
	slots.set_value("slot_3", "version", 1)
	slots.set_value("slot_3", "player", legacy)
	check(slots.save(game.save_path) == OK and game.load_slot(3), "load old axe book before checking item definitions")
	check(game.player.skillSchema == 3 and game.player.skills.sword.level == 2 and game.player.skills.sword.xp == 15, "convert 105 old sword XP")
	for id in ["holy_magic", "aura"]:
		check(game.player.skills[id].level == 0 and game.player.skills[id].xp == 0, "add missing progress for " + id)
	for id in ["holy_heal", "regeneration", "healing_spring", "hemostasis", "mass_heal", "divine_ward", "divine_blessing"]:
		check(id not in game.player.activeSkills and "skill:" + id not in game.player.quickSlots,
			"loading legacy saves does not grant holy spells " + id)
	check(game.save_slot(3) == OK and game.load_slot(3) and game.player.skills.sword.xp == 15 and game.player.skills.sword.level == 2
		and game.player.skills.reading.level == 3 and game.player.skills.reading.xp == 12, "migration runs once and preserves life skills")
	clear_test_saves()
	game.save_path = original_path
	check(game.player.activeSkills.count("double_attack") == 1 and "dash_attack" not in game.player.activeSkills
		and game.player.quickSlots[4] == "skill:double_attack" and game.player.activeProgress.double_attack == {"level": 6, "xp": 13}
		and game.player.skillCooldowns.double_attack == 2.25 and game.quantity("book_double_attack") == 2,
		"migrated Double Attack skill, progress, cooldown, slot and book stack survive two loads without granting Dash Attack")
	check(not game.data.active.has("double_slash") and not game.data.items.has("book_double_slash")
		and "double_slash" not in game.player.activeSkills and not game.player.activeProgress.has("double_slash")
		and not game.player.skillCooldowns.has("double_slash"), "no second skill, book or progress after migration")
	check(game.player.randomNpcs[0].skills[0] == {"id":"double_attack", "level":5}
		and game.player.npcBags[carrier].items[0] == {"type":"book_double_attack", "quantity":3, "x":1, "y":0}
		and game.player.npcBags[other].items == {"book_double_attack":4}, "resident skills and both NPC bag formats")
	var pending: Dictionary = game.player.partyLoot[0]
	check(pending.bags.player == {"book_double_attack":5} and pending.bags[carrier] == {"book_double_attack":6}
		and pending.cells[Vector2i(5, 7)].type == "book_double_attack", "unclaimed books match reserved cells")
	check(game.player.quickSlots[7] == null, "remove legacy numbered dash binding")
	check(game.player.items.back().type == "book_chop" and game.player.items.back().count == 2, "old book stack becomes Chop")
	check(game.player.activeSkills.has("chop") and game.player.quickSlots[0] == "skill:chop" and game.player.activeProgress.chop.level == 4 and game.player.skillCooldowns.chop == 1.3, "preserve learned axe skill")
	game.player = snapshot.duplicate(true)
	adventure._enter_field(game.data.regions[0])
	var field: Control = adventure.field
	var skills = field.skills
	game.player.activeSkills = game.data.active.keys()
	game.player.skills.sword = {"level": 0, "xp": 0}
	game.player.quickSlots[2] = "skill:double_attack"
	game.player.sp = 1000
	game.player.mp = 1000
	var origin: Vector2 = field.position_on_map
	var enemy: Dictionary = field._spawn("slime", origin + Vector2(70, 0))
	enemy.hp = 10000
	field.enemies.assign([enemy])
	var point: Vector2 = field._enemy_bounds(enemy).get_center()
	var cost_before: int = game.player.sp
	field._use_slot(2)
	check(skills.aiming == "double_attack" and game.player.sp == cost_before and field.attack_duration == 0, "aiming the circle costs nothing and does not raise the sword")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	field._gui_input(click)
	check(skills.aiming == "" and not field.cooldowns.get("double_attack", 0) and game.player.sp == cost_before, "cancel circle without cooldown or SP cost")
	var second: Dictionary = field._spawn("slime", origin + Vector2(120, 20))
	var outside: Dictionary = field._spawn("slime", origin + Vector2(20, 0))
	second.hp = 10000
	outside.hp = 10000
	field.enemies.append_array([second, outside])
	enemy.at = origin + Vector2(110, 0)
	field._use_slot(2)
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = field.world_view.transform * (origin + Vector2(310, 0))
	field._gui_input(click)
	check(skills.aiming == "" and not field.attack_held and field.skill_swing and skills.visuals.is_empty(), "start weapon motion without a remote slash animation")
	check(not skills.cast("double_attack", point) and game.player.sp == cost_before - 8, "one SP payment and shared cooldown")
	field.clock += 0.12
	field._tick_basic_attack(0.12)
	skills.advance(0.12)
	check(enemy.hp == 10000 and second.hp == 10000 and outside.hp == 10000, "no premature damage or extra basic hit during windup")
	field.clock += 0.03
	field._tick_basic_attack(0.03)
	skills.advance(0.03)
	var first_hp: float = enemy.hp
	var other_hp: float = second.hp
	check(first_hp < 10000 and other_hp < 10000 and outside.hp == 10000, "first impact at the clamped circle only")
	second.at += Vector2.RIGHT * 160
	outside.at = enemy.at
	field.clock += 0.12
	field._tick_basic_attack(0.12)
	skills.advance(0.12)
	check(enemy.hp == first_hp and second.hp == other_hp and outside.hp == 10000, "no damage between strikes")
	field.clock += 0.03
	field._tick_basic_attack(0.03)
	skills.advance(0.03)
	check(enemy.hp < first_hp and second.hp == other_hp and outside.hp < 10000, "second impact rechecks who occupies the same circle")
	check(game.player.skills.sword.xp == 1, "one sword XP across both cuts and multiple enemies")
	check(field.effects.size() == 4 and field.effects[0].at.x < field.effects[2].at.x, "both damage numbers have space")
	var frost := Color("#8bcfff")
	check(field._hit_tint(enemy.hit_until, frost).is_equal_approx(field.HIT_FLASH_COLOR), "damage flash overrides status tint")
	field.clock += 0.15
	var fading: Color = field._hit_tint(enemy.hit_until, frost)
	check(fading != frost and fading != field.HIT_FLASH_COLOR, "damage tint fades before it expires")
	check(field._hit_tint(field.clock, frost) == frost, "expired flash restores status tint")
	field.clock += 0.20
	field._tick_basic_attack(0.35)
	skills.advance(0.35)
	check(field.attack_duration == 0 and field.effects.size() == 4 and skills.visuals.is_empty(), "two motions with no extra weapon contact damage")
	enemy.at = origin + Vector2(70, 0)
	field.enemies.assign([enemy])
	field._update_hud()
	check(field.cooldown_labels[2].visible and field.cooldown_labels[2].text == "4.0", "cooldown displayed in slot")
	var before: float = enemy.hp
	var rear: Dictionary = field._spawn("slime", origin - Vector2(70, 0))
	field.enemies.append(rear)
	var rear_hp: float = rear.hp
	check(skills.cast("wide_slash", point) and enemy.hp < before and rear.hp == rear_hp, "wide slash front rectangle")
	check(game.player.skills.sword.xp == 2, "wide slash grants one sword XP")
	var equipped: Dictionary = game.item_at_slot("left")
	second.at = point + Vector2(0, 40)
	field.enemies.append(second)
	for id: String in ["chop", "smash"]:
		var skill: Dictionary = game.data.active[id]
		check(not skills.cast(id, point), "wrong weapon rejected: " + id)
		equipped.type = skill.requiredWeapon
		check(game.data.templates[equipped.type].quickSlots[0] == null and game.texture(skill.icon) != null, "learnable weapon skill and icon: " + id)
		check(skill.statusChance == 0.5 and skill.multiplier == 1.5 and skill.radius == field.TILE and skill.castDistance == field.TILE * 2, "active sheet tuning: " + id)
		var meter: int = game.player.sp
		var group_hp: float = second.hp
		before = enemy.hp
		skill.statusChance = 1.0 # Exercise both effects deterministically after checking sheet probability.
		check(skills.cast(id, point) and game.player.sp == meter - 12 and field.cooldowns[id] == 5, "area cast cost and cooldown: " + id)
		field.clock += 0.4
		field._tick_basic_attack(0.4)
		skills.advance(0.4)
		skill.statusChance = 0.5
		check(enemy.hp < before and second.hp < group_hp and rear.hp == rear_hp, "hits only the area: " + id)
		check(enemy.get("status", {}).has(skill.statusEffect) and second.get("status", {}).has(skill.statusEffect), "status on each hit: " + id)
		if id == "chop":
			before = enemy.hp
			field.clock += 0.5
			skills.tick_status(enemy)
			check(enemy.hp < before, "bleed tick damages without another cast")
	field.enemies.erase(second)
	enemy.erase("status")
	var dash_sp: int = game.player.sp
	field.walk_target = origin + Vector2.RIGHT * 200
	skills.select("dash", true)
	check(skills.aiming.is_empty() and not skills.cast("dash", origin + Vector2.UP * 100) and skills.dash_left == 0 and game.player.sp == dash_sp and not field.cooldowns.get("dash", 0), "mouse movement alone cannot dash or spend SP")
	movement_key(KEY_RIGHT, true)
	check(skills.cast("dash", origin - Vector2(250, 0)), "keyboard dash activated")
	movement_key(KEY_RIGHT, false)
	var fx = field.action_fx
	check(skills.dash_direction == Vector2.RIGHT and fx.silhouette.get_image().get_used_rect().has_area(), "arrow key overrides cursor and creates body mask")
	var dash_start: float = field.clock
	var hp: int = game.player.hp
	field.clock = dash_start + 0.1
	skills.advance_dash(0.1)
	var previous_messages: int = field.combat_log.rows.size()
	field._take_monster_hit({"damage": 1, "name": "슬라임"})
	check(game.player.hp == hp and field.player_hit_until == 0.0, "dodge blocks damage and hit flash")
	check(field.combat_log.rows.size() == previous_messages, "dodging produces no damage message")
	field.clock = dash_start + 0.12
	root.get_node("Toast").hide()
	field._take_monster_hit({"damage": 1, "name": "슬라임"})
	check(game.player.hp == hp - 1, "vulnerable again after the first 120 ms")
	check(not root.get_node("Toast").visible, "no player hit toast")
	check(field.combat_log.rows.back().parts == ["슬라임에게 ", "1", " 피해를 받았습니다."], "attacker and post-defense damage")
	check(is_equal_approx(field.position_on_map.distance_to(origin), 96.0), "dash advances over time")
	skills.advance_dash(0.2)
	check(is_equal_approx(field.position_on_map.distance_to(origin), 192.0) and fx.dash_distance == 192, "dash stops at 192 px")
	check(field.cooldowns.dash == 5 and not skills.cast("dash", origin), "dash cooldown retained")
	fx.advance(dash_start + 0.5)
	check(fx.silhouette == null, "old silhouettes expire")
	field.cooldowns.dash = 0
	movement_key(KEY_D, true)
	movement_key(KEY_W, true)
	skills.select("dash", true)
	check(skills.dash_left == 192 and skills.dash_direction.is_equal_approx(Vector2(1, -1).normalized()), "button dash follows diagonal WASD")
	movement_key(KEY_W, false)
	movement_key(KEY_D, false)
	for tick in 29:
		skills.advance_dash(1.0 / 144)
	check(skills.dash_left == 0.0 and is_equal_approx(fx.dash_distance, 192), "dash ends cleanly at 144 Hz")
	var bush: Dictionary = field.grassland.bushes[0]
	var approach := Vector2(clampf(bush.at.x - 96, 24, field.world_size.x - 216), bush.at.y)
	field.position_on_map = approach
	field.cooldowns.dash = 0
	movement_key(KEY_D, true)
	check(skills.cast("dash", approach + Vector2.RIGHT * 250), "dash toward meadow bush")
	movement_key(KEY_D, false)
	skills.advance_dash(0.3)
	check(field.position_on_map.is_equal_approx(approach + Vector2.RIGHT * 192), "dash through meadow bush")
	field.position_on_map = origin
	field.floor_data.trees.append({"x": origin.x + 50, "y": origin.y, "style": 0})
	field.cooldowns.dash = 0
	movement_key(KEY_D, true)
	check(skills.cast("dash", origin + Vector2.LEFT * 250), "dash toward solid trunk")
	movement_key(KEY_D, false)
	skills.advance_dash(0.3)
	var travelled: float = field.position_on_map.distance_to(origin)
	check(travelled > 0 and travelled < 30 and skills.dash_left == 0.0, "dash stops at solid obstacle")
	check(is_equal_approx(fx.dash_distance, travelled) and skills.dodge_until <= field.clock, "obstacle ends echoes and dodge at contact")
	field.floor_data.trees.pop_back()
	field.position_on_map = origin
	game.player.sp = 1
	game.player.mp = 1
	check(skills.cast("meditation", point) and game.player.sp > 1 and game.player.mp > 1, "meditation restores both pools")
	check(field.attack_duration == 0 and skills.visuals.back().duration == 0.8, "meditation only plays the recovery effect")
	var recovery: Dictionary = game.data.active.meditation
	for strip: String in [recovery.sheet, recovery.groundSheet]:
		var texture: Texture2D = game.texture(strip)
		check(texture != null and texture.get_width() == texture.get_height() * recovery.frames, "meditation strip " + strip)
	game.player.mp = 2000
	game.player.sp = 2000
	game.player.skills.normal_magic = {"level": 0, "xp": 0}
	for id: String in ["magic_arrow", "fireball", "iceball", "mana_scatter", "mana_barrage", "magic_blade"]:
		skills.missiles.clear()
		var front2 := enemy.duplicate(true)
		front2.at = enemy.at + Vector2(40, 0)
		field.enemies.assign([enemy, front2])
		before = enemy.hp
		var further_hp: float = front2.hp
		var previous_fx: int = skills.visuals.size()
		check(skills.cast(id, point), "can cast " + id)
		if id == "iceball":
			var ice: Dictionary = game.data.active.iceball
			var flash: Dictionary = skills.visuals.back()
			check(ice.frames == 8 and ice.animationFps == 16 and game.texture(ice.sheet).get_size() == Vector2(192, 24), "iceball eight-frame core")
			check(flash.sheet == ice.castSheet and flash.frames == 10 and flash.duration == 0.18 and game.texture(flash.sheet).get_size() == Vector2(400, 40), "iceball cast has its own frame count")
			check(is_equal_approx(flash.at.distance_to(field._weapon_center()), 32) and skills.missiles.front().at == field._weapon_center(), "iceball starts at the body")
			check(ice.statusEffect == "동상" and ice.statusChance == 0.25 and ice.range == 600 and ice.speed == 480 and ice.cooldown == 0.5 and ice.cost == 6, "iceball tuning unchanged")
		if id == "fireball":
			var ball: Dictionary = game.data.active.fireball
			var flash: Dictionary = skills.visuals.back()
			check(ball.frames == 8 and game.texture(ball.sheet).get_size() == Vector2(256, 20), "compact fireball strip")
			check(flash.sheet == ball.castSheet and flash.duration == 0.18 and ball.effectFrames == 12, "fireball launch flash")
			check(is_equal_approx(flash.at.distance_to(field._weapon_center()), 32) and skills.missiles.front().at == field._weapon_center(), "flash is ahead of the body, projectile starts at the body")
		if id == "magic_arrow":
			var arrow: Dictionary = game.data.active[id]
			var bolt: Dictionary = skills.missiles.front()
			var ring: Dictionary = skills.visuals.back()
			check(arrow.speed == 480 and arrow.range == 600 and arrow.cooldown == 0.5 and arrow.cost == 4, "sky arrow keeps spell tuning")
			check(game.texture(arrow.sheet).get_size() == Vector2(72, 7), "sky arrow ribbon and tip texture")
			check(ring.sheet == arrow.castSheet and ring.at == bolt.launch and is_equal_approx(ring.angle, bolt.ray.angle()), "cast ring faces along the shot")
			check(bolt.at == field._weapon_center() and bolt.remaining == 600, "ring does not move the collision origin")
		if id in ["mana_scatter", "mana_barrage"]:
			var spell: Dictionary = game.data.active[id]
			check(spell.frames == 1 and spell.sheet == game.data.active.mana_barrage.sheet and game.texture(spell.sheet).get_size() == Vector2(11, 11), "one shared static orb " + id)
			check(skills.visuals.size() == previous_fx + 1 and skills.visuals.back().sheet == spell.castSheet, "one flash per emission " + id)
			if id == "mana_scatter":
				check(is_equal_approx(skills.missiles.front().ray.angle_to(skills.missiles.back().ray), deg_to_rad(60)), "five shots span 60 degrees")
		check(skills.missiles.size() == (5 if id == "mana_scatter" else 1), "projectile count " + id)
		if id == "mana_barrage":
			field.clock += 0.11
			skills.advance(0.0)
			check(skills.missiles.size() == 2, "second shot fires after interval")
			field.clock += 0.10
			skills.advance(0.0)
			check(skills.missiles.size() == 3, "third shot fires after interval")
		skills.advance(0.30)
		check(enemy.hp < before, "projectile hits " + id)
		if id == "mana_barrage":
			check(game.player.skills.normal_magic.xp == 3, "one school XP each for magic arrow, scatter and barrage")
		if id == "iceball":
			var ice: Dictionary = game.data.active.iceball
			var burst: Dictionary = skills.visuals.back()
			check(front2.hp == further_hp and skills.missiles.is_empty(), "ice shards cannot damage a second enemy")
			check(burst.sheet == ice.impactSheet and is_equal_approx(burst.duration, 0.405) and ice.effectFrames == 12 and game.texture(burst.sheet).get_size() == Vector2(768, 64), "iceball shatters on contact")
		if id == "fireball":
			var burst: Dictionary = skills.visuals.back()
			check(front2.hp == further_hp and skills.missiles.is_empty(), "fireball stops on the first target")
			check(burst.sheet == game.data.active.fireball.impactSheet and burst.duration == 0.4, "fireball burst at contact")
		if id == "magic_arrow":
			var impact: Dictionary = skills.visuals.back()
			var tail: Dictionary = skills.visuals[-2]
			check(front2.hp == further_hp and skills.missiles.is_empty(), "sky arrow stops at first target")
			check(impact.sheet == game.data.active.magic_arrow.impactSheet and is_equal_approx(impact.angle, tail.ray.angle()) and impact.at == tail.at, "glints finish at directional impact")
			field.clock += 0.33
			skills.advance(0.33)
			check(not skills.visuals.any(func(v): return v.id == "magic_arrow"), "arrow effects expire independently of cooldown")
		if id in ["mana_scatter", "mana_barrage"]:
			check(skills.visuals.back().sheet == game.data.active[id].impactSheet, "separate contact burst " + id)
		if id == "magic_blade":
			check(front2.hp < further_hp, "piercing projectile hits second enemy")
	field.enemies.assign([enemy])
	var near: Dictionary = enemy.duplicate(true)
	near.at += Vector2(100, 0)
	field.enemies.append(near)
	before = near.hp
	check(skills.cast("chain_lightning", point) and near.hp < before, "chain jumps to another monster")
	var links: Array = skills.visuals.filter(func(v): return v.id == "chain_lightning")
	check(links.size() == 2 and links[0].duration == 0.36 and links[1].link.hop == 1, "two simultaneous chain links in hit order")
	var chain_hp: float = near.hp
	near.at.y += 24
	var ends: PackedVector2Array = links[1].link.endpoints(field)
	check(ends[0] == links[0].link.endpoints(field)[1] and ends[1] == field._enemy_bounds(near).get_center(), "lightning follows moving targets")
	near.at.y -= 24
	for id: String in ["electric_shock", "frost_cloud", "lightning_bolt", "magic_cannon"]:
		before = enemy.hp
		check(skills.cast(id, point), "area cast " + id)
		var delay: float = game.data.active[id].get("impactDelay", 0) / 1000.0
		if delay > 0:
			check(enemy.hp == before, "waits before impact " + id)
			if id == "lightning_bolt":
				field.clock += delay - 0.001
				skills.advance(delay - 0.001)
				check(enemy.hp == before and skills.lightning_frame(skills.visuals.back()) == 6, "no Lightning Bolt ground effect or damage before impact")
				field.clock += 0.002
				skills.advance(0.002)
			else:
				field.clock += delay + 0.001
				skills.advance(delay + 0.001)
		check(enemy.hp < before, "area damage " + id)
		if id == "lightning_bolt":
			var bolt: Dictionary = game.data.active[id]
			var strike: Dictionary = skills.visuals.back()
			check(bolt.frames == 18 and bolt.impactFrame == 7 and strike.duration == 0.64 and delay == 0.24, "Lightning Bolt timing")
			check(game.texture(bolt.sheet).get_size() == Vector2(112 * bolt.frames, 232), "Lightning Bolt foreground strip")
			check(game.texture(bolt.groundSheet).get_size() == Vector2(80 * (bolt.frames - bolt.impactFrame), 48), "Lightning Bolt ground frames start at impact")
			check(skills.lightning_frame(strike) == bolt.impactFrame, "Lightning Bolt lands on the damage tick")
		if id == "electric_shock":
			var shock: Dictionary = game.data.active[id]
			check(near.hp == chain_hp and shock.radius == 64, "electric shock excludes the distant target")
			check(skills.visuals.back().duration == 0.48 and shock.frames == 12, "electric shock timing")
			for strip: String in [shock.sheet, shock.groundSheet]:
				check(game.texture(strip).get_size() == Vector2(112 * shock.frames, 112), "electric shock layer " + strip)
		if id == "frost_cloud":
			var cloud_skill: Dictionary = game.data.active[id]
			var cloud: Dictionary = skills.visuals.back()
			check(cloud.id == id and cloud.at == point and cloud.duration == 0.8 and cloud_skill.frames == 16, "Frost Cloud timing and target")
			check(cloud_skill.sheet != cloud_skill.groundSheet, "Frost Cloud separates the mist behind actors from the snow in front")
			for strip: String in [cloud_skill.sheet, cloud_skill.groundSheet]:
				check(game.texture(strip).get_size() == Vector2(80 * cloud_skill.frames, 88), "Frost Cloud layer strip " + strip)
	var flame: Dictionary = game.data.active.firestorm
	check(flame.name == "대화염" and flame.englishName == "Great Flame" and game.data.items.book_firestorm.name == "스킬북 : 대화염", "updated Great Flame sheet names")
	check(flame.frames == 19 and flame.effectDuration == 1250 and flame.impactDelay == 250, "Great Flame animation timing")
	for strip: String in [flame.sheet, flame.groundSheet]:
		check(game.texture(strip).get_size() == Vector2(72 * flame.frames, 80), "Great Flame layer strip " + strip)
	check(flame.castDistance == 640 and flame.radius == 128 and flame.statusEffect == "화상" and flame.statusChance == 0.4, "firestorm range and burn chance")
	check(game.texture(flame.icon) != null and game.texture(flame.sheet) != null, "firestorm icon and feedback")
	var mp_before: int = game.player.mp
	check(not skills.cast("firestorm", origin + Vector2(641, 0)) and game.player.mp == mp_before, "out of range firestorm costs nothing")
	var distant: Dictionary = field._spawn("slime", point + Vector2(129, 0))
	field.enemies.append(distant)
	var distant_hp: int = distant.hp
	before = enemy.hp
	var near_hp: int = near.hp
	check(skills.cast("firestorm", point) and game.player.mp == mp_before - 40 and field.cooldowns.firestorm == 6, "firestorm cost and cooldown")
	field.clock += 0.24
	skills.advance(0.24)
	check(enemy.hp == before and near.hp == near_hp, "Great Flame waits for ignition")
	field.clock += 0.02
	skills.advance(0.02)
	check(enemy.hp < before and near.hp < near_hp and distant.hp == distant_hp, "firestorm affects only enemies within two tiles of center")
	field.enemies.erase(distant)
	test_ground_fire(field, point)
	var breath: Dictionary = game.data.active.flamethrowing
	check(skills.breath_outline(breath) == PackedVector2Array([Vector2(0,-16), Vector2(192,-48), Vector2(192,48), Vector2(0,16)]), "breath telegraph widens from half a tile to 1.5 across three tiles")
	check(breath.statusChance == 0.4 and breath.frames == 20 and breath.effectDuration == 800, "breath sheet tuning and animation")
	var aim := origin + Vector2(220, -12)
	var shape: Transform2D = skills.melee_shape(aim)
	var side: Dictionary = field._spawn("slime", shape * Vector2(24, 53))
	var edge: Dictionary = field._spawn("slime", shape * Vector2(164, 53))
	var beyond: Dictionary = field._spawn("slime", shape * Vector2(230, 12))
	for target in [side, edge, beyond]:
		target.hp = 10000
		field.enemies.append(target)
	before = enemy.hp
	check(skills.cast("flamethrowing", aim) and enemy.hp == before, "breath waits for the flame front")
	field.clock += 0.07
	skills.advance(0.07)
	check(enemy.hp < before and edge.hp == 10000, "breath hits nearby target first")
	before = enemy.hp
	field.clock += 0.15
	skills.advance(0.15)
	check(enemy.hp == before and edge.hp < 10000 and side.hp == 10000 and beyond.hp == 10000, "swept breath hits wide end once and misses narrow flank and distant target")
	field.enemies.assign([enemy, near])
	var xp: int = game.player.experience
	game.player.attributes.cha = 999
	check(skills.cast("taming", point) and game.player.companions.size() == 1 and game.has_personal_notice("companions") and not field.enemies.has(enemy) and game.player.experience == xp, "capture without kill reward")
	field._enter_floor(0, false)
	check(fx.silhouette == null and fx.impacts.is_empty() and skills.dodge_until == 0, "travel resets action effects")
	check(field.field_companions.size() == 1 and skills.scheduled.is_empty() and skills.visuals.is_empty(), "companions persist and pending effects clear on travel")
	for id: String in game.data.active:
		var definition: Dictionary = game.data.active[id]
		for key: String in ["sheet", "flightSheet", "castSheet", "impactSheet"]:
			if definition.has(key):
				var texture: Texture2D = game.texture(definition[key])
				var frames := int(definition.get("frames", 8)) if key == "sheet" else int(definition.get("effectFrames", 8))
				if key == "castSheet":
					frames = int(definition.get("castFrames", frames))
				check(texture != null and frames > 0 and texture.get_width() % frames == 0, "valid frame strip " + id + " " + key)
	field.returned.disconnect(adventure._field_returned)
	check(skills.cast("return", point) and field.closed and game.player.skillCooldowns["return"] == 200, "return to town starts persistent cooldown")
	check(game.player.activities.front().kind == "return", "return magic records the exploration return")
	adventure._enter_field(game.data.regions[0])
	check(adventure.field.cooldowns["return"] == 200, "reentering field cannot reset cooldown")
	adventure.field.cooldowns.double_attack = 0.01
	adventure.field._process(0.03)
	check(not adventure.field.cooldown_labels[2].visible and not adventure.field.quick_buttons[2].disabled, "slot reactivates on expiry")
	game.player = snapshot
	adventure.show_city()

func test_rescue() -> void:
	var saved: Dictionary = game.player.duplicate(true)
	for cause in ["defeat", "ironman", "exhaustion", "dungeon", "voluntary"]:
		game.player = saved.duplicate(true)
		game.player.difficulty = game.IRONMAN if cause == "ironman" else game.NORMAL
		game.assign_consumable("F1", "health")
		var region: Dictionary = game.data.regions[0]
		if cause == "dungeon":
			region = game.data.regions.filter(func(r): return r.id == "crypt")[0]
		adventure._enter_field(region)
		var field: Control = adventure.field
		for key in ["hp", "mp", "sp", "actionPoints"]:
			game.player[key] = 1
		game.player.spRecovering = true
		if cause in ["defeat", "ironman", "dungeon"]:
			field._take_monster_hit({"damage": 999, "name": "늑대"})
		elif cause == "exhaustion":
			game.player.explorationSeconds = 23.995
			field._process(0.01)
		else:
			field.position_on_map = field._city_exit_area().get_center()
			field._return_to_city()
		while adventure.fading:
			await process_frame
		check(adventure.path == "city", "returns to city after " + cause)
		var expected: String = {"voluntary":"return", "dungeon":"dungeon_failure"}.get(cause, "failure")
		check(game.player.activities[1].kind == "explore" and game.player.activities[0].kind == expected and region.name in game.player.activities[0].detail, "record departure and return once: " + cause)
		var popups: Array = adventure.screen.find_children("*", "PopupPanel", true, false)
		if cause == "voluntary":
			check(popups.is_empty() and game.quantity("health") == 4, "voluntary return keeps bag without a rescue dialog")
			continue
		var maximum: Dictionary = game.stats()
		check(game.player.hp == maximum.hp and game.player.mp == maximum.mp and game.player.sp == maximum.sp and not game.player.spRecovering, "restores HP, MP and SP after " + cause)
		check(game.player.actionPoints == (0 if cause == "exhaustion" else maximum.actionPoints), "correct action points after " + cause)
		var keep: bool = cause in ["defeat", "dungeon"]
		check(game.quantity("health") == (4 if keep else 0) and game.item_at_slot("left").type == "sword", "bag rule after " + cause)
		check(game.player.potionSlots.get("F1") == "health", "potion preference survives even an empty bag after " + cause)
		check(popups.size() == 1, "one rescue dialog")
		if popups.size() != 1:
			continue
		var popup: PopupPanel = popups[0]
		var shades: Array = adventure.screen.get_children().filter(func(c): return c is ColorRect and c.color == Color(0, 0, 0, 0.25))
		check(popup.visible and popup.exclusive and shades.size() == 1 and shades[0].size == adventure.screen.size, "modal rescue with fullscreen scrim")
		var labels := popup.find_children("*", "Label", true, false)
		var needle := "행동력은 0" if cause == "exhaustion" else "행동력이 모두 회복"
		check(labels.any(func(l): return needle in l.text), "dialog describes actual recovery")
		var bag_text := "보관했습니다" if keep else "잃었습니다"
		check(labels.any(func(l): return bag_text in l.text), "dialog reports bag result after " + cause)
		await process_frame
		await process_frame
		check_fixed_popup(popup, Vector2i(614, 311), "탐험 실패")
		check(labels.any(func(l): return "HP, MP, SP" in l.text), "recovery uses commas")
		var dismiss := "확인" if cause == "defeat" else "X"
		var confirm: Button = popup.find_children("*", "Button", true, false).filter(func(b): return b.text == dismiss)[0]
		confirm.pressed.emit()
		await process_frame
		await process_frame
		check(not is_instance_valid(popup) and not is_instance_valid(shades[0]), "confirmation clears dialog and scrim")
	game.player = saved

func test_character_info() -> void:
	var saved: Dictionary = game.player.duplicate(true)
	game.player.activeSkills.assign(game.data.active.keys())
	game.player.activeProgress["mana_barrage"] = {"level": 99, "xp": 6789}
	game.player.attributes.end = 9
	game.player.attributes["int"] = 8
	game.player.items.append({"type":"copper_ring", "slot":"ring1", "options":[{"id":"defense","value":1.9}, {"id":"magicDefense","value":2.8}]})
	for in_field in [false, true]:
		if in_field:
			adventure._enter_field(game.data.regions[0])
		adventure._service_popup("character")
		await process_frame
		var popup: PopupPanel = adventure.personal_popup
		var info = popup.find_child("CharacterInfo", true, false)
		var luck: Dictionary = game.luck_stats()
		var metrics: Array = info.page.find_children("*", "Label", true, false)
		var totals: Dictionary = game.stats()
		var shown := {"공격력":game.attack_text(totals), "방어력":str(floori(totals.defense)),
			"마법 공격력":str(floori(totals.magicAttack)), "마법 방어력":str(floori(totals.magicDefense)),
			"HP 재생":"1/초", "SP 재생":"8 SP/초", "MP 재생":"0 / 1 MP/초"}
		for metric: String in shown:
			var caption: Label = metrics.filter(func(l): return l.text == metric)[0]
			check(caption.get_parent().find_children("*", "Label", false, false)[1].text == shown[metric], "floored character metric " + metric)
		check(is_equal_approx(totals.spRecoveryPerSecond, 8.8), "overview preserves SP recovery precision")
		check(metrics.any(func(l): return l.text == str(floori(luck.criticalChance)) + "%" and "최대 30%" in l.tooltip_text), "chance matches combat")
		check(metrics.any(func(l): return l.text == str(floori(luck.criticalRate)) + "%" and "최대 250%" in l.tooltip_text), "total critical damage")
		check(metrics.any(func(l): return l.text == str(floori(luck.discovery)) and "드랍 확률 증가율" in l.tooltip_text), "discovery shows drop bonus")
		var initial_size := popup.size
		check(initial_size == Vector2i(1584, 866) and popup.content_scale_factor == 1.0, "native character popup dimensions")
		check(info.tabs.global_position == Vector2(215, 96) and info.tabs.size.y == 55, "character tab insets and height")
		check(info.tabs.get_child(0).get_theme_font_size("font_size") == 33, "native tab text size")
		var summary: Control = info.page.find_child("Identity", true, false)
		var combat: Control = info.page.find_child("Combat", true, false)
		var growth: Control = info.page.find_child("Experience", true, false)
		var resistance: Control = info.page.find_child("Resistance", true, false)
		var band: Control = resistance.get_child(0)
		var heading: Label = band.get_child(0)
		check(resistance.position.y == growth.get_rect().end.y + 12 and resistance.size.x == growth.size.x, "magic resistance sits below the level panel")
		check(band.size == Vector2(resistance.size.x - 10, 43) and heading.get_theme_font_size("font_size") == 27, "full width resistance header inside the frame")
		check(heading.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER and heading.get_theme_color("font_color") == Color.WHITE, "centered white resistance title")
		var labels := resistance.find_children("*", "Label", true, false).map(func(label): return label.text)
		check(labels == ["마법 저항", "일반", "0%", "화염", "0%", "얼음", "0%", "전기", "0%"], "all magic resistances are neutral")
		var attributes: Control = info.page.find_child("Attributes", true, false)
		check(resistance.get_global_rect().end.y == attributes.get_global_rect().end.y, "resistance and attributes share a baseline")
		var stat: Button = attributes.find_child("Add_vit", true, false)
		check(stat.get_theme_font_size("font_size") == 27 and stat.size == Vector2(50, 40), "native stat button font and dimensions")
		check(summary.get_global_rect().end.x == attributes.get_global_rect().end.x, "attribute panel aligns with summary")
		check(combat.size.y == attributes.size.y, "stats and attributes share a baseline")
		check(Rect2i(adventure.get_viewport_rect()).encloses(Rect2i(popup.position, popup.size)), "character popup fits the viewport")
		for tab in 4:
			info.show_tab(tab)
			await process_frame
			await process_frame
			check(info.page.find_children("*", "ScrollContainer", true, false).is_empty(), "character tab fits without scrolling")
			var bounds := popup.get_visible_rect()
			for widget: Control in info.page.find_children("*", "Control", true, false):
				check(bounds.encloses(widget.get_global_rect()), "character tab content fits: " + str(widget.get_path()))
			if tab in [1, 2]:
				var grid: GridContainer = info.page.find_children("*", "GridContainer", true, false)[0]
				if tab == 2:
					check(grid.get_child_count() == game.data.active.size(), "every learned skill has a visible card")
					var definitions: Array = game.data.active.keys()
					for id in ["holy_heal", "regeneration", "healing_spring", "hemostasis", "mass_heal", "divine_ward", "divine_blessing"]:
						var tip: String = grid.get_child(definitions.find(id)).tooltip_text
						var expected := "대상별 초당 회복량" if id in ["regeneration", "healing_spring"] else "현재 최대 회복량"
						if id == "divine_ward":
							expected = "현재 보호막 흡수량"
						elif id == "divine_blessing":
							expected = "현재 물리 공격력"
							check("물리 방어력" in tip and "12초" in tip and "회복량" not in tip,
								"blessing tooltip displays physical bonuses and duration")
						check("시전 거리 5타일" in tip and expected in tip,
							"holy card shows current recovery and range " + id)
						if id == "healing_spring":
							check("반경 2.5타일" in tip, "spring card shows radius")
						elif id == "mass_heal":
							check("반경 2타일" in tip, "Mass Heal card shows radius")
				check(grid.get_theme_constant("h_separation") == 10 and grid.get_theme_constant("v_separation") == 10, "consistent skill card gaps")
				for skill_card: Button in info.page.find_children("*", "Button", true, false):
					if skill_card.text.is_empty():
						var frame := skill_card.get_theme_stylebox("normal") as StyleBoxFlat
						check(frame != null and frame.bg_color == Color("#fff4dc") and frame.border_width_left == 2, "ivory skill card with single border")
						var bar: ProgressBar = skill_card.find_children("*", "ProgressBar", true, false)[0]
						check(bar.size == Vector2(skill_card.size.x - 28, 9), "full-width skill progress")
						check(not skill_card.tooltip_text.is_empty(), "skill tooltip")
						if tab == 2:
							var font := skill_card.get_theme_font("font", "TooltipLabel")
							var size := skill_card.get_theme_font_size("font_size", "TooltipLabel")
							var text_size := font.get_multiline_string_size(skill_card.tooltip_text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
							check(text_size.x + 28 <= bounds.size.x, "active skill tooltip fits popup")
						for child: Control in skill_card.find_children("*", "Control", true, false):
							if child is Label and child.clip_text:
								var font := child.get_theme_font("font")
								check(font.get_string_size(child.text, HORIZONTAL_ALIGNMENT_LEFT, -1, child.get_theme_font_size("font_size")).x <= child.size.x, "skill name fits beside level: " + child.text)
							check(skill_card.get_global_rect().encloses(child.get_global_rect()), "skill content fits its card: " + str(child.get_path()))
			check(popup.size == initial_size, "character popup size stays steady across tabs")
		info.show_tab(0)
		check(info.tabs.get_child_count() == 4 and info.current_tab == 0, "character overview opens first")
		game.player.experience = game.level_cost()
		var regen_label := "%d SP/초" % floori(game.stats().spRecoveryPerSecond)
		check(info.page.find_children("*", "Label", true, false).any(func(l): return l.text == regen_label), "overview shows actual SP points per second")
		var before: int = game.player.attributes.vit
		info.show_tab(0)
		info._adjust("vit", 1)
		check(game.player.attributes.vit == before and info.proposal.remaining == 0, "leader previews without spending XP")
		info._confirm()
		check(game.player.attributes.vit == before + 1 and game.player.experience == 0, "exact level cost upgrades one attribute")
		var previous: Dictionary = game.player.skills.shield
		game.player.skills.shield = {"level": 20, "xp": 0}
		info.show_tab(1)
		info._filter("전투")
		var shield_card: Button = info.page.find_children("*", "Button", true, false).filter(func(b): return "방패 물리 방어력 +60%" in b.tooltip_text)[0]
		check(shield_card.find_children("*", "Label", true, false).any(func(l): return l.text == "최대")
			and shield_card.find_children("*", "ProgressBar", true, false)[0].ratio == 1, "full mastery card at level 20")
		game.player.skills.shield = previous
		info._filter("생활")
		var cards: Array = info.page.find_children("*", "Button", true, false).filter(func(b): return b.tooltip_text.begins_with("현재 효과"))
		check(cards.size() == 5, "five life passives with tooltips")
		info.show_tab(2)
		check(not info.page.find_children("*", "Button", true, false).any(func(b): return b.text == "슬롯 비우기"), "no clear slot action")
		check(info.page.find_children("*", "Label", true, false).any(func(l): return l.text == "질주"), "dash title without key suffix")
		info._filter("일반")
		var general_labels: Array = info.page.find_children("*", "Label", true, false)
		check(general_labels.any(func(l): return l.text == "질주 공격"), "Dash Attack in the general skills tab")
		var slash_label: Label = general_labels.filter(func(l): return l.text == "연속 공격")[0]
		var slash_card := slash_label.get_parent().get_parent().get_parent() as Button
		slash_card.pressed.emit()
		await process_frame
		await process_frame
		var picker: PopupPanel = popup.find_children("*", "PopupPanel", true, false)[0]
		var header := picker.get_node("Contents").get_child(0) as PanelContainer
		check(header.size.y == 75 and header.get_child(0).text == "퀵슬롯 설정" and header.get_child(0).get_theme_font_size("font_size") == 42 and header.get_child(1).size == Vector2(57,57), "quick slots use character header")
		check(picker.get_meta("scrim").color.a == 0.75 and popup.get_meta("scrim").color.a == 0.75, "quick slots dim parent and world")
		var slots: Array = picker.find_children("*", "Button", true, false).filter(func(b): return b.text != "X")
		check(slots.size() == 10, "ten quick slots")
		slots[9].pressed.emit()
		await process_frame
		await process_frame
		check(game.player.quickSlots[9] == "skill:double_attack", "assign active skill to key 0")
		info.show_tab(3)
		check(info.page.find_children("*", "Label", true, false).any(func(l): return l.text == "보유한 특성이 없습니다."), "empty traits")
		popup.hide()
		await process_frame
		await process_frame
		if in_field:
			check(adventure.field.process_mode == Node.PROCESS_MODE_INHERIT, "closing character info resumes field")
	game.player = saved
	adventure.show_city()
