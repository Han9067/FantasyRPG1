extends RefCounted

const FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/Wolf/1.png"),
	preload("res://resource/Sprites/Monster/Wolf/2.png"),
	preload("res://resource/Sprites/Monster/Wolf/3.png"),
	preload("res://resource/Sprites/Monster/Wolf/4.png"),
]
const RED_FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/Red Wolf/1.png"),
	preload("res://resource/Sprites/Monster/Red Wolf/2.png"),
	preload("res://resource/Sprites/Monster/Red Wolf/3.png"),
	preload("res://resource/Sprites/Monster/Red Wolf/4.png"),
]
const IDLE_FPS := 4.0
const HOP_PERIOD := 0.56
const HOP_HEIGHT := 2.0
static var body_rects: Dictionary[Texture2D, Rect2] = {}
static var hop_layers: Dictionary[Texture2D, Dictionary] = {}
var frames: Array[Texture2D]
var feet: Vector2
var moving := false
var facing := -1
var phase := 0.0


func _init(kind: String) -> void:
	frames = frames_for(kind)
	# Anchor the first frame at the paws, above the translucent ground shadow.
	feet = Vector2(frames[0].get_width() * 0.5, _body_rect(frames[0]).end.y)


static func frames_for(kind: String) -> Array[Texture2D]:
	return RED_FRAMES if kind == "gray_wolf" else FRAMES


func advance(displacement: Vector2, delta: float) -> void:
	var is_moving := not displacement.is_zero_approx()
	if absf(displacement.x) > 0.001:
		facing = 1 if displacement.x > 0 else -1
	if moving != is_moving:
		moving = is_moving
		phase = 0.0
	elif moving:
		phase = fmod(phase + delta / HOP_PERIOD, 1.0)
	else:
		phase = fmod(phase + delta * IDLE_FPS, frames.size())


func body() -> Texture2D:
	return frames[0] if moving else frames[int(phase)]


func pose(at: Vector2, scale_factor: float) -> Transform2D:
	var scale_xy := Vector2(-facing, 1) * scale_factor
	return Transform2D(0, scale_xy, 0, at.round() - feet * scale_xy)


func hop_height() -> float:
	return HOP_HEIGHT * sin(PI * minf(phase / 0.85, 1.0)) if moving else 0.0


func draw(canvas: CanvasItem, at: Vector2, scale_factor: float, tint: Color) -> void:
	canvas.draw_set_transform_matrix(pose(at, scale_factor))
	if moving:
		var layers := _hop_layers(frames[0])
		canvas.draw_texture(layers.shadow, Vector2.ZERO)
		canvas.draw_texture(layers.body, Vector2.UP * roundf(hop_height() * scale_factor) / scale_factor, tint)
	else:
		canvas.draw_texture(body(), Vector2.ZERO, tint)
	canvas.draw_set_transform(Vector2.ZERO)


static func _hop_layers(art: Texture2D) -> Dictionary:
	if hop_layers.has(art):
		return hop_layers[art]
	var sprite := art.get_image()
	var shadow := Image.create_empty(sprite.get_width(), sprite.get_height(), false, Image.FORMAT_RGBA8)
	# The first frame has an opaque wolf and a translucent shadow partly hidden by its feet.
	for y in sprite.get_height():
		var first := -1
		var last := -1
		var ink := Color.TRANSPARENT
		for x in sprite.get_width():
			var pixel := sprite.get_pixel(x, y)
			if pixel.a > 0 and pixel.a <= 0.5:
				if first < 0:
					first = x
				last = x
				ink = pixel
				sprite.set_pixel(x, y, Color.TRANSPARENT)
		if first >= 0:
			shadow.fill_rect(Rect2i(first, y, last - first + 1, 1), ink)
	hop_layers[art] = {"body": ImageTexture.create_from_image(sprite), "shadow": ImageTexture.create_from_image(shadow)}
	return hop_layers[art]


func bounds(at: Vector2, scale_factor: float) -> Rect2:
	return pose(at, scale_factor) * _body_rect(body())


static func _body_rect(art: Texture2D) -> Rect2:
	if not body_rects.has(art):
		# The shadow is baked into the frame at half opacity. Only the opaque body can be hit.
		var img := art.get_image()
		var minimum := img.get_size()
		var end := Vector2i.ZERO
		for y in img.get_height():
			for x in img.get_width():
				if img.get_pixel(x, y).a > 0.5:
					var pixel := Vector2i(x, y)
					minimum = minimum.min(pixel)
					end = end.max(pixel + Vector2i.ONE)
		body_rects[art] = Rect2(minimum, end - minimum)
	return body_rects[art]
