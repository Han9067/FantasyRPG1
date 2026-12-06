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
	adventure.identity.name = "서리"
	adventure.identity.weapon = "bow"
	adventure.show_world()
	await process_frame
	game.start(adventure.identity, 1)
	adventure.show_city()
	await process_frame
	check(game.data.map.cities.size() == 14 and game.data.looks.size() == 64, "v318 roster")
	check(game.data.regions.size() == 27 and game.data.regions[0].floors.size() == 2, "v318 exploration areas")
	check(game.date_label() == "526년 3월 1일", "start date")
	check(game.arrow_count() == 200 and game.consume_arrow() and game.arrow_count() == 199, "bow and starting quiver")
	check(game.travel_days(5) > 0 and game.travel(5) and game.travel(1), "travel in both directions")
	check(game.stock("smith").has("arrow") and game.buy("smith", "arrow"), "shop purchase")
	game.player.hp = 1
	check(game.use_item(game.player.items[3]) and int(game.player.hp) == int(game.stats().hp), "bag potion consumption")
	game.player.actionPoints = 80
	check(game.rest(1) and int(game.player.actionPoints) == 100, "inn restores AP")
	adventure.show_city("inventory")
	await process_frame
	adventure.show_city("character")
	await process_frame
	adventure.show_city("shops")
	await process_frame
	adventure.show_city("guild")
	await process_frame
	adventure.show_city("craft")
	await process_frame
	adventure.show_city("explore")
	await process_frame
	adventure.start_field(game.data.regions[0])
	await process_frame
	var field: Control = adventure.field
	check(not field.enemies.is_empty() and field.floor_index == 0, "field constructs archived monster spawns")
	var first: Dictionary = field.enemies[0]
	field.position_on_map = first.at - Vector2(70, 0)
	field._basic_attack(true)
	check(field.shots.size() == 1 and game.arrow_count() == 198, "bow fires an equipped arrow")
	field._tick_shots(0.2)
	check(float(first.hp) < float(game.data.monsters[first.kind].max), "projectile hits archived enemy")
	field._hit(first, 1000, false)
	check(float(first.hp) <= 0 and int(game.player.experience) > 0, "combat victory grants XP")
	field.position_on_map = Vector2(80, 900)
	field._return_to_city()
	await process_frame
	check(adventure.path == "city", "exit returns to city")
	adventure.start_field(game.data.regions[2])
	await process_frame
	field = adventure.field
	check(field.navigation != null and not field._passable(Vector2(64, 64)), "archived dungeon walls block movement")
	field._enter_floor(2, false)
	check(field.floor_index == 2 and field.enemies.any(func(enemy: Dictionary): return enemy.kind == "hobgoblin"), "dungeon boss spawned")
	field._finish()
	await process_frame
	check(not FileAccess.file_exists(game.SAVE_PATH), "test uses a clean, isolated user data folder")
	if not FileAccess.file_exists(game.SAVE_PATH):
		check(game.save_slot(3) == OK, "save")
		game.player = {}
		check(game.load_slot(3) and game.player.name == "서리" and game.arrow_count() == 198, "reload preserves character and quiver")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(game.SAVE_PATH))
	print("Godot smoke test failures: ", failures)
	quit(1 if failures else 0)
