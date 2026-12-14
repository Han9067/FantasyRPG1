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
const RUN_FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/Wolf/5.png"),
	preload("res://resource/Sprites/Monster/Wolf/6.png"),
	preload("res://resource/Sprites/Monster/Wolf/7.png"),
	preload("res://resource/Sprites/Monster/Wolf/8.png"),
	preload("res://resource/Sprites/Monster/Wolf/9.png"),
	preload("res://resource/Sprites/Monster/Wolf/10.png"),
	preload("res://resource/Sprites/Monster/Wolf/11.png"),
	preload("res://resource/Sprites/Monster/Wolf/12.png"),
]
const RED_RUN_FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/Red Wolf/5.png"),
	preload("res://resource/Sprites/Monster/Red Wolf/6.png"),
	preload("res://resource/Sprites/Monster/Red Wolf/7.png"),
	preload("res://resource/Sprites/Monster/Red Wolf/8.png"),
	preload("res://resource/Sprites/Monster/Red Wolf/9.png"),
	preload("res://resource/Sprites/Monster/Red Wolf/10.png"),
	preload("res://resource/Sprites/Monster/Red Wolf/11.png"),
	preload("res://resource/Sprites/Monster/Red Wolf/12.png"),
]
const IDLE_FPS := 4.0
# World pixels per running cycle at the field's 2x sprite size.
const STRIDE := 82.5
const RED_STRIDE := 96.0
static var body_rects: Dictionary[Texture2D, Rect2] = {}
var frames: Array[Texture2D]
var run_frames: Array[Texture2D]
var stride_length: float
var run_offset: Vector2
var feet: Vector2
var moving := false
var facing := -1
var phase := 0.0


func _init(kind: String) -> void:
	var red := kind == "gray_wolf"
	frames = frames_for(kind)
	run_frames = RED_RUN_FRAMES if red else RUN_FRAMES
	stride_length = RED_STRIDE if red else STRIDE
	# The gray run frames use the left margin for the outstretched rear paw.
	run_offset = Vector2.ZERO if red else Vector2.RIGHT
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
	if moving:
		phase = fmod(phase + displacement.length() / stride_length, 1.0)
	else:
		phase = fmod(phase + delta * IDLE_FPS / frames.size(), 1.0)


func body() -> Texture2D:
	if moving:
		return run_frames[roundi(phase * run_frames.size()) % run_frames.size()]
	return frames[floori(phase * frames.size())]


func pose(at: Vector2, scale_factor: float) -> Transform2D:
	var scale_xy := Vector2(-facing, 1) * scale_factor
	return Transform2D(0, scale_xy, 0, at.round() - feet * scale_xy)


func draw(canvas: CanvasItem, at: Vector2, scale_factor: float, tint: Color) -> void:
	canvas.draw_set_transform_matrix(pose(at, scale_factor))
	canvas.draw_texture(body(), run_offset if moving else Vector2.ZERO, tint)
	canvas.draw_set_transform(Vector2.ZERO)


func bounds(at: Vector2, scale_factor: float) -> Rect2:
	# Keep combat bounds grounded even when the legs are fully extended.
	return pose(at, scale_factor) * _body_rect(frames[0] if moving else body())


func label_top(at: Vector2, scale_factor: float) -> float:
	# Reserve room for the highest pose so the health bar never covers the ears.
	return at.round().y + (_body_rect(run_frames[0]).position.y - feet.y) * scale_factor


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
