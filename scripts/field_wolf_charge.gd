extends RefCounted

const Animal := preload("res://scripts/field_animal.gd")
const WINDUP := 1.05
const COOLDOWN := 6.0
const MIN_RANGE := 150.0
const DISTANCE := 500.0
const HALF_WIDTH := 29.0
const SPEED := 1250.0
const DAMAGE := 1.5
const RUN_CYCLES := 4.625
const PIXEL := 2
const FILLED := Color("e02732", 0.61)
const FRONT := Color("ffe0a4", 0.95)

var origin: Vector2
var direction: Vector2
var length: float
var duration: float
var targets: Array[Dictionary] = []
var previous_time := -WINDUP
var top_left: Vector2
var image: Image
var texture: ImageTexture
var strips: Array[PackedVector2Array] = []
var front := -1


static func endpoint(field: Control, start: Vector2, player: Vector2) -> Vector2:
	# Keep the original direction even when the map edge clips the rush.
	var ray := start.direction_to(player)
	var last := start
	for step in range(10, int(DISTANCE) + 1, 10):
		var point := start + ray * step
		if field._clamp_position(point) != point or not field._open_segment(last, point):
			break
		last = point
	return last


func _init(field: Control, start: Vector2, end: Vector2) -> void:
	origin = start
	direction = start.direction_to(end)
	length = start.distance_to(end)
	duration = length / SPEED
	targets.append({"ally": {}, "feet": field.position_on_map})
	for ally: Dictionary in field.field_companions:
		if ally.hp > 0:
			targets.append({"ally": ally, "feet": ally.at})


func advance(field: Control, elapsed: float) -> void:
	# Sweep the leading edge relative to each moving target, including on slow frames.
	var dt := elapsed - previous_time
	if dt <= 0 or previous_time >= duration:
		return
	for i in range(targets.size() - 1, -1, -1):
		var entry := targets[i]
		var ally: Dictionary = entry.ally
		var player := ally.is_empty()
		if not player and ally.hp <= 0:
			targets.remove_at(i)
			continue
		var before: Vector2 = entry.feet - origin
		entry.feet = field.position_on_map if player else ally.at
		if elapsed < 0:
			continue
		var after: Vector2 = entry.feet - origin
		var gap := before.dot(direction) - previous_time * SPEED
		var closing := dt * SPEED - (after - before).dot(direction)
		if closing <= 0 or gap < 0 or gap > closing:
			continue
		var fraction := gap / closing
		var contact := previous_time + dt * fraction
		if contact < -0.000001 or contact > duration + 0.000001:
			continue
		if absf(before.lerp(after, fraction).cross(direction)) > HALF_WIDTH:
			continue
		targets.remove_at(i)
		if player:
			if field.clock - elapsed + contact >= field.skills.dodge_until:
				field._take_monster_hit(Game.data.monsters.gray_wolf, DAMAGE)
		else:
			field._hit_companion(ally, Game.data.monsters.gray_wolf, DAMAGE)
	previous_time = elapsed


func _build_warning() -> void:
	# Rasterize once in world space so diagonal borders keep the same square pixels.
	var end := origin + direction * length
	var margin := direction.orthogonal().abs() * HALF_WIDTH
	top_left = ((origin.min(end) - margin) / PIXEL).floor() * PIXEL
	var size := ((origin.max(end) + margin - top_left) / PIXEL).ceil()
	image = Image.create_empty(int(size.x), int(size.y), false, Image.FORMAT_RGBA8)
	strips.resize(ceili(length / PIXEL))
	for y in image.get_height():
		for x in image.get_width():
			var offset := top_left + (Vector2(x, y) + Vector2.ONE * 0.5) * PIXEL - origin
			var along := offset.dot(direction)
			var edge := minf(minf(along, length - along), HALF_WIDTH - absf(offset.cross(direction)))
			if edge < 0:
				continue
			if edge < PIXEL:
				image.set_pixel(x, y, Color("7a2230", 0.84))
			elif edge < 2 * PIXEL:
				image.set_pixel(x, y, Color("ff6653", 0.94))
			else:
				image.set_pixel(x, y, Color("ff5246", 0.24))
				strips[floori(along / PIXEL)].append(Vector2(x, y))
	texture = ImageTexture.create_from_image(image)


func draw_warning(canvas: Node2D, elapsed: float) -> void:
	if not texture:
		_build_warning()
	# Leave one frame fully filled before launch. Only recolor the advancing strips.
	var progress := clampf((elapsed + WINDUP) / (WINDUP - 1.0 / 60.0), 0, 1)
	var next := floori(progress * strips.size()) - 1
	if next > front:
		for i in range(maxi(front, 0), next + 1):
			var color := FRONT if i == next else FILLED
			for point in strips[i]:
				image.set_pixelv(Vector2i(point), color)
		front = next
		texture.update(image)
	canvas.draw_texture_rect(texture, Rect2(top_left, Vector2(image.get_size()) * PIXEL), false)


func draw_echoes(canvas: Node2D, elapsed: float, facing: int) -> void:
	for i in [3, 2, 1]:
		var t: float = elapsed - 0.034 * i
		if t < 0 or t >= duration:
			continue
		var at := origin + direction * SPEED * t
		var frames := Animal.RED_RUN_FRAMES
		var frame := frames[roundi(t * RUN_CYCLES * frames.size()) % frames.size()]
		canvas.draw_set_transform(at.round(), 0, Vector2(-facing, 1) * PIXEL)
		canvas.draw_texture(frame, -Vector2(24, 39), Color("ff493a", 0.41 - 0.092 * i))
		canvas.draw_set_transform(Vector2.ZERO)
