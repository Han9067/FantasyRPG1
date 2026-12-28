extends SceneTree

const Arena := preload("res://scripts/raid_arena.gd")
var arena := Arena.new()
var failures := 0


func check(ok: bool, context: String) -> void:
	if not ok:
		printerr("FAIL ", context)
		failures += 1


func _initialize() -> void:
	for count in range(16, 24):
		var slots := Arena.formation(count)
		check(slots.size() == count and slots[0].x == Arena.BOSS.x, "centred player, %d slots" % count)
		for i in slots.size():
			check(slots[i].y >= 860 and slots[i].y <= 1068, "south spawn band")
			for j in i:
				check(slots[j].distance_to(slots[i]) >= 90, "separate participants")
			check(arena.clear_segment(slots[i], Arena.BOSS), "clear approach to boss")
			check_route(slots[i], Arena.BOSS)
	for x in range(928, 1377, 8):
		var entry := Vector2(x, 1196)
		check(arena.clear_segment(entry + Vector2.UP * 16, entry + Vector2.UP * 16), "open floor")
		check(not arena.clear_segment(entry, entry), "south mouth")
		check(not arena.clear_segment(Arena.BOSS, entry + Vector2.DOWN * 64), "dash south")
		check(not arena.clear_segment(Arena.BOSS, entry, true), "sight outside chamber")
	for p in [Vector2(80, 640), Vector2(2224, 640), Vector2(180, 240), Vector2(2124, 1060), Vector2(1152, 190)]:
		check(not arena.clear_segment(p, p), "wall or raised stair at %s" % p)
	for side in [-1, 1]:
		for base in [Vector2(302, 254), Vector2(860, 420), Vector2(1004, 620), Vector2(860, 870), Vector2(262, 1194)]:
			var p := Vector2(1152 + side * base.x, base.y)
			check(not arena.clear_segment(p, p), "brazier at %s" % p)
		for freed in [Vector2(634, 420), Vector2(634, 850), Vector2(958, 794)]:
			var p := Vector2(1152 + side * freed.x, freed.y)
			check(arena.clear_segment(p, p), "former column or coffin at %s" % p)
	# Paths whose endpoints are legal but whose direct shortcut clips geometry.
	for pair in [[Vector2(292, 336), Vector2(292, 516)], [Vector2(756, 204), Vector2(1548, 204)]]:
		check(not arena.clear_segment(pair[0], pair[1]), "no shortcut through prop or dais")
		check(not arena.clear_segment(pair[1], pair[0], true), "sight blocked in reverse")
		check_route(pair[0], pair[1])
	print("RAID 09 arena checks, failures = ", failures)
	quit(1 if failures else 0)


func check_route(start: Vector2, finish: Vector2) -> void:
	var grid := arena.movement
	var path := grid.get_point_path(Vector2i(start / grid.cell_size), Vector2i(finish / grid.cell_size))
	check(not path.is_empty(), "no route from %s to %s" % [start, finish])
	path.append(finish)
	for step in path:
		check(arena.clear_segment(start, step), "route clipped geometry at %s" % step)
		start = step
