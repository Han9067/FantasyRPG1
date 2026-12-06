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
	adventure = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(adventure)
	await process_frame
	check(adventure.path == "menu", "main scene starts on menu")
	adventure.new_character()
	await process_frame
	check(adventure.path == "creator", "menu opens the creator")
	var buttons := adventure.find_children("*", "Button", true, false)
	for button: Button in buttons:
		check(button.text not in ["이어하기", "시작 도시 선택", "공격"], "creator stays inside preview")
	var sheet: Node = adventure.sheet
	sheet.read_table("이름(한글),ID,Y\n나무 몽둥이,WoodenClub,4\n틀린 대소문자,woodenclub,2\n없음,unknown,0")
	check(sheet.weapons.keys() == ["WoodenClub"], "only exact sheet and image IDs are selectable")
	check(sheet.weapons.WoodenClub.label == "나무 몽둥이" and sheet.weapons.WoodenClub.y == 4, "weapon label and offset")
	sheet.read_table("ID\t이름\nTrainingSword\t훈련용 검")
	check(sheet.weapons.keys() == ["TrainingSword"], "pasted rows replace previous weapons")
	var preview: Control = adventure.find_children("*", "Control", true, false).filter(
		func(node): return node.get_script() != null and node.get_script().resource_path == "res://scripts/adventurer_preview.gd"
	)[0]
	preview.set_process(false)
	for folder: String in ResourceLoader.list_directory("res://resource/sprites/Armor"):
		for frame in range(1, 9):
			check(game.texture("resource/sprites/Armor/%s%d.png" % [folder, frame]) != null, "armour frame " + folder + str(frame))
	for prefix in ["m", "f"]:
		for color: String in preview.COLORS:
			for style in range(1, 8 if prefix == "m" else 9):
				check(game.texture("resource/sprites/Characters/hair/%s/%s%d.png" % [color, prefix, style]) != null, "hair variant")
	preview.set_walking(true)
	preview._process(0.1)
	check(preview.frame == 1, "walking animation advances")
	preview.set_walking(false)
	check(preview.frame == 0, "idle restarts at frame one")
	sheet.read_table("name\nWoodenClub")
	check(sheet.weapons.is_empty(), "missing ID column clears weapons")
	adventure.show_menu()
	sheet.unavailable()
	check(game.data.npcs.is_empty() and game.data.drops.is_empty(), "NPC and drop tables disabled")
	game.player = {"experience": 0, "items": [], "gold": 17}
	for kind: String in game.data.monsters:
		var before := int(game.player.experience)
		check(game.defeat(kind).is_empty() and game.player.experience > before, "XP-only kill " + kind)
	check(game.player.items.is_empty() and game.player.gold == 17, "kill preserves inventory and gold")
	check(not game.load_slot(1), "loading blocked")
	print("Godot smoke test failures: ", failures)
	quit(1 if failures else 0)
