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
const BOAR_FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/Boar/1.png"),
	preload("res://resource/Sprites/Monster/Boar/2.png"),
	preload("res://resource/Sprites/Monster/Boar/3.png"),
	preload("res://resource/Sprites/Monster/Boar/4.png"),
]
const BOAR_RUN_FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/Boar/5.png"),
	preload("res://resource/Sprites/Monster/Boar/6.png"),
	preload("res://resource/Sprites/Monster/Boar/7.png"),
	preload("res://resource/Sprites/Monster/Boar/8.png"),
	preload("res://resource/Sprites/Monster/Boar/9.png"),
	preload("res://resource/Sprites/Monster/Boar/10.png"),
	preload("res://resource/Sprites/Monster/Boar/11.png"),
	preload("res://resource/Sprites/Monster/Boar/12.png"),
]
const IDLE_FPS := 4.0
# World pixels per running cycle at the field's 2x sprite size.
const STRIDE := 82.5
const RED_STRIDE := 96.0
const BOAR_STRIDE := 72.0
static var white_mane := {}
static var body_rects: Dictionary[Texture2D, Rect2] = {}
var frames: Array[Texture2D]
var run_frames: Array[Texture2D]
var stride_length: float
var run_offset: Vector2
var feet: Vector2
var top_offset: float
var moving := false
var facing := -1
var phase := 0.0


func _init(kind: String) -> void:
	frames = frames_for(kind)
	match kind:
		"redmane_boar":
			run_frames = _white_mane_frames(true)
			stride_length = BOAR_STRIDE
		"boar":
			run_frames = BOAR_RUN_FRAMES
			stride_length = BOAR_STRIDE
		"gray_wolf":
			run_frames = RED_RUN_FRAMES
			stride_length = RED_STRIDE
		"wolf":
			run_frames = RUN_FRAMES
			stride_length = STRIDE
			# The gray run frames use the left margin for the outstretched rear paw.
			run_offset = Vector2.RIGHT
	feet = Vector2(frames[0].get_width() * 0.5, _body_rect(frames[0]).end.y)
	# The highest pose varies by species. Keep the nameplate fixed throughout a stride.
	for frame in frames + run_frames:
		top_offset = minf(top_offset, _body_rect(frame).position.y - feet.y)


# Prefer the numbered boss sprites. A four-frame set also works on its own.
static func _white_mane_frames(running: bool) -> Array[Texture2D]:
	if white_mane.is_empty():
		var idle: Array[Texture2D] = []
		var run: Array[Texture2D] = []
		for folder in ["WhiteMane", "White Mane"]:
			if not ResourceLoader.exists("res://resource/Sprites/Monster/%s/1.png" % folder):
				continue
			for index in range(1, 13):
				var path := "res://resource/Sprites/Monster/%s/%d.png" % [folder, index]
				if not ResourceLoader.exists(path):
					break
				if index <= 4:
					idle.append(load(path))
				else:
					run.append(load(path))
			break
		if idle.is_empty():
			# Keep the normal boar animation and layer the mane at the shoulder.
			var mane := preload("res://resource/Sprites/Monster/Boar/Mane.png").get_image()
			for frame in BOAR_FRAMES + BOAR_RUN_FRAMES:
				var image := frame.get_image().duplicate() as Image
				var top := 0
				while top < image.get_height() and image.get_pixel(25, top).a < 0.5:
					top += 1
				image.blend_rect(mane, Rect2i(Vector2i.ZERO, mane.get_size()), Vector2i(17, top - 6))
				if idle.size() < BOAR_FRAMES.size():
					idle.append(ImageTexture.create_from_image(image))
				else:
					run.append(ImageTexture.create_from_image(image))
		white_mane = {"idle": idle, "run": run if not run.is_empty() else idle}
	return white_mane.run if running else white_mane.idle


static func frames_for(kind: String) -> Array[Texture2D]:
	match kind:
		"boar": return BOAR_FRAMES
		"redmane_boar": return _white_mane_frames(false)
		"gray_wolf": return RED_FRAMES
		_: return FRAMES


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
	return at.round().y + top_offset * scale_factor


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
