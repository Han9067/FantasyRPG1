extends RefCounted

const PIXEL := 2
const FILLED := Color("e02732", 0.61)
const FRONT := Color("ffe0a4", 0.95)

var origin: Vector2
var direction: Vector2
var length: float
var half_width: float
var windup: float
var top_left: Vector2
var image: Image
var texture: ImageTexture
var strips: Array[PackedVector2Array] = []
var front := -1


func _init(start: Vector2, ray: Vector2, distance: float, width: float, seconds: float) -> void:
	origin = start
	direction = ray
	length = distance
	half_width = width
	windup = seconds


func _build_warning() -> void:
	# Rasterize once in world space so diagonal borders keep the same square pixels.
	var end := origin + direction * length
	var margin := direction.orthogonal().abs() * half_width
	top_left = ((origin.min(end) - margin) / PIXEL).floor() * PIXEL
	var size := ((origin.max(end) + margin - top_left) / PIXEL).ceil()
	image = Image.create_empty(int(size.x), int(size.y), false, Image.FORMAT_RGBA8)
	strips.resize(ceili(length / PIXEL))
	for y in image.get_height():
		for x in image.get_width():
			var offset := top_left + (Vector2(x, y) + Vector2.ONE * 0.5) * PIXEL - origin
			var along := offset.dot(direction)
			var edge := minf(minf(along, length - along), half_width - absf(offset.cross(direction)))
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
	var progress := clampf((elapsed + windup) / (windup - 1.0 / 60.0), 0, 1)
	var next := floori(progress * strips.size()) - 1
	if next > front:
		for i in range(maxi(front, 0), next + 1):
			var color := FRONT if i == next else FILLED
			for point in strips[i]:
				image.set_pixelv(Vector2i(point), color)
		front = next
		texture.update(image)
	canvas.draw_texture_rect(texture, Rect2(top_left, Vector2(image.get_size()) * PIXEL), false)
