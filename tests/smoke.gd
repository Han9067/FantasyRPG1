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
	var menu_buttons := adventure.find_children("*", "Button", true, false)
	check(menu_buttons.size() == 3, "main menu has three actions")
	for button: Button in menu_buttons:
		check(button.size == Vector2(180, 100), "menu button dimensions " + button.text)
		check(button.disabled == (button.text != "새게임"), "only new game responds")
	menu_buttons[0].pressed.emit()
	await process_frame
	check(adventure.path == "creator", "menu opens the creator")
	check(adventure.identity.weapon.label == "훈련용 검", "new adventurer holds the training sword")
	var buttons := adventure.find_children("*", "Button", true, false)
	for button: Button in buttons:
		check(button.text != "공격", "attack remains inaccessible")
		check(button.text not in ["한글 입력", "시트 새로고침", "시트 붙여넣기"], "creator has no auxiliary actions")
		if button.tooltip_text == "의상 다음" or button.tooltip_text == "무기 이전":
			button.pressed.emit()
	check(adventure.identity.armor == "PeasantTunic" and adventure.identity.weapon.label == "나무 곤봉", "equipment arrows cycle and wrap")
	var age_slider: HSlider = adventure.find_children("*", "HSlider", true, false)[0]
	age_slider.value = 31
	for button: Button in buttons:
		if button.text == "여":
			button.pressed.emit()
			break
	check(adventure.identity.gender == 1 and adventure.identity.age == 31, "age survives gender choice")
	await process_frame
	await process_frame
	buttons = adventure.find_children("*", "Button", true, false)
	var stat_buttons := buttons.filter(func(b: Button): return b.tooltip_text.ends_with(" 증가"))
	check(stat_buttons.size() == 8, "eight attribute steppers")
	for i in stat_buttons.size():
		var inc: Button = stat_buttons[i]
		var controls := inc.get_parent()
		check(controls.get_child(0).size == inc.size and controls.get_child(1).size == inc.size, "equal stat control dimensions")
		check(inc.position.y == 0 and controls.get_parent().get_parent().columns == 4, "four attributes per row")
	var first: Button = stat_buttons[0]
	for i in range(5):
		first.pressed.emit()
	var number_box := first.get_parent().get_child(1) as PanelContainer
	check(number_box.get_child(0).text == "10" and number_box.size == first.size, "two-digit value fits at fixed width")
	var sheet: Node = adventure.sheet
	check(sheet.weapons.size() == 5 and sheet.weapons.TrainingSword.label == "훈련용 검", "verified starting weapon options")
	check(sheet.armor.get("Shirt") == "셔츠" and sheet.armor.size() == 4, "sheet-matched Korean body names")
	for arrow: Button in buttons:
		if arrow.tooltip_text == "얼굴 이전":
			arrow.pressed.emit()
			check(adventure.identity.skin == 7, "face wraps back from the first to last sprite")
	for arrow: Button in buttons:
		if arrow.tooltip_text == "얼굴 다음":
			arrow.pressed.emit()
			check(adventure.identity.skin == 1, "face wraps forward to the first sprite")
	var art: Script = load("res://scripts/adventurer_preview.gd")
	var centers := {"TrainingSword": Vector2(70, 67), "OutdatedLongsword": Vector2(70, 60),
		"HandAxe": Vector2(70, 67), "LoggingAxe": Vector2(70, 61), "WoodenClub": Vector2(70, 66)}
	for id: String in centers:
		check(art.preview_weapon_center(sheet.weapons[id]) == centers[id], "preview weapon placement " + id)
	sheet.read_table("ID,Y,착용 타입,공격속도(초 단위)\nLoggingAxe,-2,0,0.81")
	check(is_equal_approx(game.data.items.logging_axe.attackInterval, 0.81), "live weapon cooldown in seconds")
	check(sheet.weapons.LoggingAxe.y == -2 and sheet.weapons.LoggingAxe.equip_type == 0, "live sheet overrides packaged grip")
	sheet.read_table("이름(한글),ID,Y\n나무 몽둥이,WoodenClub,4\n틀린 대소문자,woodenclub,2\n없음,unknown,0")
	check(sheet.weapons.keys() == ["WoodenClub"], "only exact sheet and image IDs are selectable")
	check(sheet.weapons.WoodenClub.label == "나무 몽둥이" and sheet.weapons.WoodenClub.y == 4, "weapon label and offset")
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
	for prefix in ["m", "f"]:
		for color: String in preview.COLORS:
			for style in range(1, 8 if prefix == "m" else 9):
				check(game.texture("resource/Sprites/Characters/hair/%s/%s%d.png" % [color, prefix, style]) != null, "hair variant")
	preview.set_walking(true)
	preview._process(0.1)
	check(preview.frame == 1, "walking animation advances")
	preview.set_walking(false)
	check(preview.frame == 0, "idle restarts at frame one")
	sheet.read_table("name\nWoodenClub")
	check(sheet.weapons.keys() == ["TrainingSword"], "invalid response preserves verified options")
	for button: Button in buttons:
		if button.text == "캐릭터 생성":
			check(button.size == Vector2(200, 50), "create button dimensions")
			button.pressed.emit()
			break
	check(adventure.path == "world", "creation opens starting city selection")
	var chooser: OptionButton = adventure.screen.find_children("*", "OptionButton", true, false)[0]
	chooser.item_selected.emit(1)
	check(adventure.selected_city == 2 and adventure.path == "world", "city choice updates the preview")
	var starts: Array = adventure.screen.find_children("*", "Button", true, false).filter(func(b: Button): return b.text == "이 도시에서 시작")
	check(starts.size() == 1 and not starts[0].disabled, "starting city is enabled")
	starts[0].pressed.emit()
	check(adventure.fading and adventure.path == "world", "city start fades out first")
	while adventure.fading:
		await process_frame
	check(adventure.path == "city" and game.player.city == 2, "enter selected city")
	for button: BaseButton in adventure.screen.find_children("*", "BaseButton", true, false):
		check(not button.disabled, "world map control enabled: " + button.text)
	check(game.player.appearance.gender == 1 and game.item_at_slot("body").type == "peasant_tunic", "creator equipment preserved")
	check(game.quantity("health") == 4 and game.player.items.size() == 3, "starting potions stack")
	check(game.item_at_slot("left").type == "sword", "equipped sheet weapon")
	test_field_attack()
	check(not game.stock("smith").has("axe") and not game.stock("smith").has("arrow") and game.stock("smith").has("sword"), "smith filters unlisted weapon IDs")
	check(game.buy("smith", "sword"), "purchase from eligible city shop")
	var purchased: Dictionary = game.bag_item_at(Vector2i(1, 0))
	check(purchased.type == "sword" and game.sell("smith", purchased) and not game.sell("smith", purchased), "sell owned weapon once")
	var health: Dictionary = game.bag_item_at(Vector2i.ZERO)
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
	adventure.show_city("inventory")
	check(adventure.screen.find_children("*", "PopupPanel", true, false).size() == 1, "inventory popup opens")
	for section in ["character", "journal", "companions", "inventory"]:
		adventure._service_popup(section)
		await process_frame
		var personal: PopupPanel = adventure.personal_popup
		check(personal.visible and personal.get_meta("section") == section, "switch to " + section)
		check(personal.size.x >= 540 and personal.size.y >= 450, "visible popup content for " + section)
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
	sheet.updated.emit()
	check(game.data.npcs.is_empty() and game.data.drops.is_empty(), "NPC and drop tables disabled")
	check(game.save_slot(1) == OK, "save active journey")
	var saved_gold := int(game.player.gold)
	var saved_name := str(game.player.name)
	game.player.gold += 300
	adventure.new_character()
	adventure.show_load()
	var load_button: Button = adventure.screen.find_children("*", "Button", true, false).filter(func(b: Button): return b.text == "불러오기")[0]
	load_button.pressed.emit()
	check(adventure.fading and adventure.path == "slots", "slot load fades out first")
	while adventure.fading:
		await process_frame
	check(adventure.path == "city" and game.player.gold == saved_gold and game.player.name == saved_name, "loading restores the journey")
	game.player = {"experience": 0, "items": [], "gold": 17}
	for kind: String in game.data.monsters:
		var before := int(game.player.experience)
		check(game.defeat(kind).is_empty() and game.player.experience > before, "XP-only kill " + kind)
	check(game.player.items.is_empty() and game.player.gold == 17, "kill preserves inventory and gold")
	check(not game.load_slot(0), "invalid slot cannot replace the active game")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	print("Godot smoke test failures: ", failures)
	quit(1 if failures else 0)


func test_field_attack() -> void:
	var snapshot: Dictionary = game.player.duplicate(true)
	adventure._enter_field(game.data.regions[0])
	var field: Control = adventure.field
	field.enemies.clear()
	var enemy: Dictionary = field._spawn("slime", field.position_on_map + Vector2(30, 0))
	enemy.hp = 10000.0
	field.enemies.append(enemy)
	var weapon: Dictionary = game.data.items.sword
	var interval: float = weapon.attackInterval
	var pose: Script = load("res://scripts/field_weapon.gd")
	var body: Transform2D = field._field_body_transform(field.position_on_map.round())
	check(body.x.length() == 2.0 and body.y.length() == 2.0, "field character draws at double size")
	for side in [-1, 1]:
		field.facing = side
		var center: Vector2 = field._weapon_center(game.weapon_sprites.sword)
		check(center == field.position_on_map.round() + Vector2(20 * side, -10), "original sword grip lowered two native pixels")
		for direction: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2(side, 0), Vector2(side, 1).normalized()]:
			field._face_target(center + direction * 100)
			var rest: Transform2D = pose.pose(center, field._aim_from(center, center + direction * 100), side, -1.0, false, false)
			check((-rest.y.normalized()).is_equal_approx(Vector2.UP), "idle blade stays upright at every orbit position")
			check(rest.origin.is_equal_approx(center + direction * 16.0), "idle grip lies on the same ray")
			for fraction: float in [0.0, 0.5, 1.0]:
				var phase := lerpf(pose.CUT_START, pose.CUT_END, fraction)
				var cut: Transform2D = pose.pose(center, direction, side, phase, false, false)
				var angle := direction.angle_to(-cut.y.normalized())
				check(is_equal_approx(angle, deg_to_rad(150.0) * side * fraction), "cut turns from the cursor heading through 150 degrees")
			var recovered: Transform2D = pose.pose(center, direction, side, 1.0, false, false)
			check(recovered.is_equal_approx(rest), "same upright pose after recovery")
		var inside: Vector2 = center - Vector2(4 * side, 0)
		field._face_target(inside)
		field._face_target(inside)
		var near: Transform2D = pose.pose(center, field._aim_from(center, inside), field.facing, -1.0, false, false)
		check(field.facing == side and near.origin.is_equal_approx(center - Vector2(side * 16, 0)), "cursor between body and hand keeps facing and orbits inward")
	var behind: Dictionary = field._spawn("slime", field.position_on_map - Vector2(45, 38))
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
		field._tick_basic_attack(field.attack_duration * 0.20)
		check(enemy.hp == before, "no hit during anticipation")
		field._tick_basic_attack(field.attack_duration * 0.38)
		var after: float = enemy.hp
		check(after < before, "swept blade applies damage")
		field._tick_basic_attack(cooldown)
		check(enemy.hp == after and field.attack_duration == 0.0, "one hit and return to idle")
	check(behind.hp == untouched, "target behind the swing takes no damage")
	for direction: Vector2 in [Vector2.DOWN, Vector2.UP]:
		var lined_up: Vector2 = field._weapon_center(game.weapon_sprites.sword)
		var front: Dictionary = field._spawn("slime", Vector2(lined_up.x, field.position_on_map.y) + direction * 48)
		var opposite: Dictionary = field._spawn("slime", field.position_on_map - direction * 92)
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
	weapon.attackInterval = interval
	game.player = snapshot
	adventure.show_city()
