extends RefCounted

const DUST := preload("res://resource/Sprites/VFX/monster/white_mane_dust.png")
const BRAKE := preload("res://resource/Sprites/VFX/monster/white_mane_brake.png")
const TUSK := preload("res://resource/Sprites/VFX/monster/white_mane_tusk.png")


static func _region(canvas: Node2D, sprite: Texture2D, frames: int, pos: Vector2, progress: float) -> void:
	if progress < 0 or progress >= 1:
		return
	var size := sprite.get_size() / Vector2(frames, 1)
	var source := Rect2(Vector2(floorf(progress * frames) * size.x, 0), size)
	canvas.draw_texture_rect_region(sprite, Rect2(pos.round(), size * 2), source)


static func _orient(canvas: Node2D, origin: Vector2, direction: Vector2) -> void:
	var flip := -1 if direction.x > 0 else 1
	canvas.draw_set_transform(origin.round(), Vector2.LEFT.angle_to(direction * flip), Vector2(flip, 1))


static func tusk(canvas: Node2D, origin: Vector2, direction: Vector2, age: float) -> void:
	if age >= 0 and age < 0.43:
		_orient(canvas, origin, direction)
		_region(canvas, TUSK, 18, Vector2(-249, -186), age / 0.43)
		canvas.draw_set_transform(Vector2.ZERO)


static func brake(canvas: Node2D, at: Vector2, direction: Vector2, age: float) -> void:
	if age >= 0 and age < 0.6:
		_orient(canvas, at, direction)
		_region(canvas, BRAKE, 18, Vector2(-16, -60), age / 0.6)
		canvas.draw_set_transform(Vector2.ZERO)


static func trail(canvas: Node2D, origin: Vector2, direction: Vector2, distance: float, speed: float, elapsed: float) -> void:
	var duration := distance / speed
	var side := direction.orthogonal()
	for i in range(maxi(0, floori((elapsed - 0.48) * 38)), floori(minf(duration, elapsed) * 38) + 1):
		var age := (elapsed - i / 38.0) / 0.48
		var center := origin + direction * (speed * i / 38.0 - 30 - 54 * age) + Vector2.UP * 14 * age
		var width := 12 + (i * 17 % 32) * (1 - pow(1 - age, 3))
		for sign_x in [-1, 1]:
			_region(canvas, DUST, 16, center + side * sign_x * width - Vector2(26, 22), age)
	if elapsed < duration:
		var body := origin + direction * elapsed * speed + Vector2.UP * 40
		for i in 8:
			var seed_value := i * 43 + floori(elapsed * 25) * 17
			var start := body - direction * (32 + seed_value % 41) + side * ((seed_value * 7) % 51 - 25)
			canvas.draw_line(start.round(), (start - direction * (13 + seed_value % 31)).round(), Color("ffe8b889"), 2)
	else:
		brake(canvas, origin + direction * (distance - 40), direction, elapsed - duration)


static func fan(canvas: Node2D, origin: Vector2, direction: Vector2, radius: float, half_angle: float, age: float, windup: float) -> void:
	var fill := clampf(1.0 + age / windup, 0, 1)
	var alpha := minf(fill * 10, clampf(1 - age / 0.105, 0, 1))
	if alpha <= 0:
		return
	canvas.draw_set_transform(origin.round(), direction.angle())
	var edge := PackedVector2Array([Vector2.ZERO])
	for i in 49:
		edge.append(Vector2.from_angle(lerpf(-half_angle, half_angle, i / 48.0)) * radius)
	edge.append(Vector2.ZERO)
	canvas.draw_colored_polygon(edge, Color("861c21", 0.32 * alpha))
	var filled := Transform2D.IDENTITY.scaled(Vector2.ONE * fill) * edge
	canvas.draw_colored_polygon(filled, Color("ff3829", 0.44 * alpha))
	canvas.draw_arc(Vector2.ZERO, radius * fill, -half_angle, half_angle, 48, Color("ffb499", 0.87 * alpha), 2)
	canvas.draw_polyline(edge, Color("761f22", 0.8 * alpha), 6)
	canvas.draw_polyline(edge, Color("ff6658", alpha), 2)
	canvas.draw_set_transform(Vector2.ZERO)
