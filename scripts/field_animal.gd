extends RefCounted

const FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/Wolf/1.png"),
	preload("res://resource/Sprites/Monster/Wolf/2.png"),
	preload("res://resource/Sprites/Monster/Wolf/3.png"),
	preload("res://resource/Sprites/Monster/Wolf/4.png"),
]
const RED_FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/RedWolf/1.png"),
	preload("res://resource/Sprites/Monster/RedWolf/2.png"),
	preload("res://resource/Sprites/Monster/RedWolf/3.png"),
	preload("res://resource/Sprites/Monster/RedWolf/4.png"),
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
	preload("res://resource/Sprites/Monster/RedWolf/5.png"),
	preload("res://resource/Sprites/Monster/RedWolf/6.png"),
	preload("res://resource/Sprites/Monster/RedWolf/7.png"),
	preload("res://resource/Sprites/Monster/RedWolf/8.png"),
	preload("res://resource/Sprites/Monster/RedWolf/9.png"),
	preload("res://resource/Sprites/Monster/RedWolf/10.png"),
	preload("res://resource/Sprites/Monster/RedWolf/11.png"),
	preload("res://resource/Sprites/Monster/RedWolf/12.png"),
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
const WHITE_MANE_SHADOW := preload("res://resource/Sprites/Monster/WhiteMane/shadow.png")
const WHITE_MANE_FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/WhiteMane/1.png"),
	preload("res://resource/Sprites/Monster/WhiteMane/2.png"),
	preload("res://resource/Sprites/Monster/WhiteMane/3.png"),
	preload("res://resource/Sprites/Monster/WhiteMane/4.png"),
]
const WHITE_MANE_RUN_FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/WhiteMane/5.png"),
	preload("res://resource/Sprites/Monster/WhiteMane/6.png"),
	preload("res://resource/Sprites/Monster/WhiteMane/7.png"),
	preload("res://resource/Sprites/Monster/WhiteMane/8.png"),
	preload("res://resource/Sprites/Monster/WhiteMane/9.png"),
	preload("res://resource/Sprites/Monster/WhiteMane/10.png"),
	preload("res://resource/Sprites/Monster/WhiteMane/11.png"),
	preload("res://resource/Sprites/Monster/WhiteMane/12.png"),
]
const SPIDER_SHADOW := preload("res://resource/Sprites/Monster/GiantSpider/Shadow.png")
const SPIDER_FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/GiantSpider/1.png"),
	preload("res://resource/Sprites/Monster/GiantSpider/2.png"),
	preload("res://resource/Sprites/Monster/GiantSpider/3.png"),
	preload("res://resource/Sprites/Monster/GiantSpider/4.png"),
]
const SPIDER_RUN_FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/GiantSpider/5.png"),
	preload("res://resource/Sprites/Monster/GiantSpider/6.png"),
	preload("res://resource/Sprites/Monster/GiantSpider/7.png"),
	preload("res://resource/Sprites/Monster/GiantSpider/8.png"),
	preload("res://resource/Sprites/Monster/GiantSpider/9.png"),
	preload("res://resource/Sprites/Monster/GiantSpider/10.png"),
	preload("res://resource/Sprites/Monster/GiantSpider/11.png"),
	preload("res://resource/Sprites/Monster/GiantSpider/12.png"),
]
const BLADE_SPIDER_SHADOW := preload("res://resource/Sprites/Monster/GiantBladeSpider/Shadow.png")
const BLADE_SPIDER_FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/GiantBladeSpider/1.png"),
	preload("res://resource/Sprites/Monster/GiantBladeSpider/2.png"),
	preload("res://resource/Sprites/Monster/GiantBladeSpider/3.png"),
	preload("res://resource/Sprites/Monster/GiantBladeSpider/4.png"),
]
const BLADE_SPIDER_RUN_FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/GiantBladeSpider/5.png"),
	preload("res://resource/Sprites/Monster/GiantBladeSpider/6.png"),
	preload("res://resource/Sprites/Monster/GiantBladeSpider/7.png"),
	preload("res://resource/Sprites/Monster/GiantBladeSpider/8.png"),
	preload("res://resource/Sprites/Monster/GiantBladeSpider/9.png"),
	preload("res://resource/Sprites/Monster/GiantBladeSpider/10.png"),
	preload("res://resource/Sprites/Monster/GiantBladeSpider/11.png"),
	preload("res://resource/Sprites/Monster/GiantBladeSpider/12.png"),
]
const ARMORED_SPIDER_SHADOW := preload("res://resource/Sprites/Monster/GiantArmoredSpider/Shadow.png")
const ARMORED_SPIDER_FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/GiantArmoredSpider/1.png"),
	preload("res://resource/Sprites/Monster/GiantArmoredSpider/2.png"),
	preload("res://resource/Sprites/Monster/GiantArmoredSpider/3.png"),
	preload("res://resource/Sprites/Monster/GiantArmoredSpider/4.png"),
]
const ARMORED_SPIDER_RUN_FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/GiantArmoredSpider/5.png"),
	preload("res://resource/Sprites/Monster/GiantArmoredSpider/6.png"),
	preload("res://resource/Sprites/Monster/GiantArmoredSpider/7.png"),
	preload("res://resource/Sprites/Monster/GiantArmoredSpider/8.png"),
	preload("res://resource/Sprites/Monster/GiantArmoredSpider/9.png"),
	preload("res://resource/Sprites/Monster/GiantArmoredSpider/10.png"),
	preload("res://resource/Sprites/Monster/GiantArmoredSpider/11.png"),
	preload("res://resource/Sprites/Monster/GiantArmoredSpider/12.png"),
]
const IDLE_FPS := 4.0
# World pixels per running cycle at the field's 2x sprite size.
const STRIDE := 82.5
const RED_STRIDE := 96.0
const BOAR_STRIDE := 72.0
const WHITE_MANE_STRIDE := 96.0
const SPIDER_STRIDE := 86.25 # One cycle per second on patrol, two in pursuit at 30 agility.
const FAST_SPIDER_STRIDE := 90.0 # Blade and queen spiders at 40–49 agility (180 px/s).
const ARMORED_SPIDER_STRIDE := 82.5 # Same gait at 24 agility (165 px/s).
const QUEEN_SHADOW := preload("res://resource/Sprites/Monster/GiantQueenSpider/Shadow.png")
const QUEEN_FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/GiantQueenSpider/1.png"),
	preload("res://resource/Sprites/Monster/GiantQueenSpider/2.png"),
	preload("res://resource/Sprites/Monster/GiantQueenSpider/3.png"),
	preload("res://resource/Sprites/Monster/GiantQueenSpider/4.png"),
]
const QUEEN_RUN_FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/GiantQueenSpider/5.png"),
	preload("res://resource/Sprites/Monster/GiantQueenSpider/6.png"),
	preload("res://resource/Sprites/Monster/GiantQueenSpider/7.png"),
	preload("res://resource/Sprites/Monster/GiantQueenSpider/8.png"),
	preload("res://resource/Sprites/Monster/GiantQueenSpider/9.png"),
	preload("res://resource/Sprites/Monster/GiantQueenSpider/10.png"),
	preload("res://resource/Sprites/Monster/GiantQueenSpider/11.png"),
	preload("res://resource/Sprites/Monster/GiantQueenSpider/12.png"),
]

static var body_rects: Dictionary[Texture2D, Rect2] = {}
var ground_shadow: Texture2D
var frames: Array[Texture2D]
var run_frames: Array[Texture2D]
var stride_length: float
var run_offset: Vector2
var feet: Vector2
var top_offset: float
var shadow_bottom: float
var moving := false
var facing := -1
var phase := 0.0


func _init(kind: String) -> void:
	frames = frames_for(kind)
	ground_shadow = shadow_for(kind)
	match kind:
		"redmane_boar":
			run_frames = WHITE_MANE_RUN_FRAMES
			stride_length = WHITE_MANE_STRIDE
		"queen_spider":
			run_frames = QUEEN_RUN_FRAMES
			stride_length = FAST_SPIDER_STRIDE
		"giant_spider":
			run_frames = SPIDER_RUN_FRAMES
			stride_length = SPIDER_STRIDE
		"blade_spider":
			run_frames = BLADE_SPIDER_RUN_FRAMES
			stride_length = FAST_SPIDER_STRIDE
		"armored_spider":
			run_frames = ARMORED_SPIDER_RUN_FRAMES
			stride_length = ARMORED_SPIDER_STRIDE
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
	# Use the same ground reference throughout a stride, including baked shadows.
	var shadow := ground_shadow if ground_shadow else frames[0]
	shadow_bottom = shadow.get_height() - feet.y
	for frame in frames + run_frames:
		top_offset = minf(top_offset, _body_rect(frame).position.y - feet.y)


static func shadow_for(kind: String) -> Texture2D:
	match kind:
		"queen_spider": return QUEEN_SHADOW
		"giant_spider": return SPIDER_SHADOW
		"armored_spider": return ARMORED_SPIDER_SHADOW
		"blade_spider": return BLADE_SPIDER_SHADOW
		"redmane_boar": return WHITE_MANE_SHADOW
		_: return null


static func frames_for(kind: String) -> Array[Texture2D]:
	match kind:
		"queen_spider": return QUEEN_FRAMES
		"giant_spider": return SPIDER_FRAMES
		"armored_spider": return ARMORED_SPIDER_FRAMES
		"blade_spider": return BLADE_SPIDER_FRAMES
		"boar": return BOAR_FRAMES
		"redmane_boar": return WHITE_MANE_FRAMES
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


func draw_shadow(canvas: CanvasItem, at: Vector2, scale_factor: float) -> void:
	if ground_shadow:
		var origin := at.round() - feet * scale_factor
		canvas.draw_texture_rect(ground_shadow, Rect2(origin, ground_shadow.get_size() * scale_factor), false)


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
		# Other animals still have half-opacity shadows baked into their frames. Only the opaque body can be hit.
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
