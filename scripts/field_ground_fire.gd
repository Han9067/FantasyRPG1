extends RefCounted

const COUNT := 5
const SPACING := 80.0
const IGNITION := 0.82
const CONTACT := Vector2(25, 11)
const LIFETIMES := [2.6, 2.825, 3.05, 3.275, 3.5]
const FLAME := preload("res://assets/skills/ground_fire.png")
const BASE := preload("res://assets/skills/ground_fire_base.png")

var points: Array[Vector2] = []
var lifetimes := LIFETIMES.duplicate()
var start := 0.0


func ignite(field: Control, center: Vector2, radius: float) -> void:
	start = field.clock + IGNITION
	lifetimes.shuffle()
	# Keep the entire 60 px footprint inside the spell, even after pixel snapping.
	points = layout(field, center, radius - 31.0)
	points.sort_custom(func(a: Vector2, b: Vector2): return a.y < b.y)


func available(field: Control, center: Vector2, at: Vector2) -> bool:
	return Rect2(Vector2.ZERO, field.world_size).grow_individual(-27, -12, -27, -12).has_point(at) \
		and field._clear_line(center, at) and field._passable(at)


func layout(field: Control, center: Vector2, reach: float) -> Array[Vector2]:
	# Start with a random rotation of a pentagon as a fallback on open ground.
	var best: Array[Vector2] = []
	var angle := randf() * TAU
	for i in COUNT:
		var at := (center + Vector2.from_angle(angle + TAU * i / COUNT) * reach * 0.9).round()
		if available(field, center, at):
			best.append(at)
	var best_gap := SPACING if best.size() == COUNT else 0.0
	# Prefer irregular layouts. In a narrow corridor keep the widest feasible gaps.
	for trial in 5:
		var group: Array[Vector2] = []
		var gap := INF
		for i in COUNT:
			var chosen := Vector2.ZERO
			var widest := 0.0
			for attempt in 48:
				var at := (center + Vector2.from_angle(randf() * TAU) * sqrt(randf()) * reach).round()
				var nearest := INF
				for other in group:
					nearest = minf(nearest, at.distance_squared_to(other))
				if nearest <= widest or not available(field, center, at):
					continue
				chosen = at
				widest = nearest
				if widest >= SPACING * SPACING:
					break
			if widest == 0.0:
				break
			group.append(chosen)
			gap = minf(gap, sqrt(widest))
		if group.size() == COUNT and gap >= SPACING:
			return group
		if group.size() > best.size() or (group.size() == best.size() and gap > best_gap):
			best = group
			best_gap = gap
	return best


func advance(field: Control) -> void:
	var age: float = field.clock - start
	if points.is_empty() or age < 0:
		return
	if age >= LIFETIMES.back():
		points.clear()
		return
	for enemy: Dictionary in field.enemies:
		if enemy.hp <= 0 or field.clock + 0.00001 < enemy.get("fire_next", 0.0):
			continue
		if enemy.has("king") and enemy.king.airborne(field.clock):
			continue
		for i in points.size():
			if age >= lifetimes[i] or ((enemy.at - points[i]) / CONTACT).length_squared() > 1.0:
				continue
			var hp: float = enemy.hp
			var damage := maxi(1, floori(5 * Game.element_multiplier(enemy.combat, "fire")))
			field._deal_damage(enemy, damage, field.DamageKind.GROUND_FIRE)
			if enemy.hp < hp:
				enemy.fire_next = field.clock + 0.5
			break


func draw(view: CanvasItem, clock: float, behind: bool) -> void:
	var age := clock - start
	if age < 0:
		return
	for i in points.size():
		var life: float = lifetimes[i]
		if age >= life:
			continue
		var alpha := minf(smoothstep(0, 0.16, age), 1.0 - smoothstep(life - 0.24, life, age))
		var tint := Color(1, 1, 1, alpha)
		var frame := (floori(age * 12) + i * 3) % 8
		var src := Rect2(20 * frame, 0, 20, 32)
		var dest := Rect2(points[i] - Vector2(30, 81), Vector2(60, 96))
		# Only the bottom nine rows overlap an actor's feet.
		if behind:
			view.draw_texture_rect_region(BASE, dest, src, tint)
			src.size.y = 23
			dest.size.y = 69
		else:
			src.position.y = 23
			src.size.y = 9
			dest.position.y += 69
			dest.size.y = 27
		view.draw_texture_rect_region(FLAME, dest, src, tint)
