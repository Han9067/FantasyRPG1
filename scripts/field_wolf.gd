extends RefCounted

const FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/Wolf/1.png"),
	preload("res://resource/Sprites/Monster/Wolf/2.png"),
	preload("res://resource/Sprites/Monster/Wolf/3.png"),
	preload("res://resource/Sprites/Monster/Wolf/4.png"),
	preload("res://resource/Sprites/Monster/Wolf/5.png"),
	preload("res://resource/Sprites/Monster/Wolf/6.png"),
	preload("res://resource/Sprites/Monster/Wolf/7.png"),
	preload("res://resource/Sprites/Monster/Wolf/8.png"),
]
const IDLE_FPS := 4.0
const WALK_FPS := 6.0
const FEET := Vector2(20, 30)
static var body_rects: Dictionary[Texture2D, Rect2] = {}
var moving := false
var facing := -1
var phase := 0.0


func advance(displacement: Vector2, delta: float) -> void:
	var is_moving := not displacement.is_zero_approx()
	if absf(displacement.x) > 0.001:
		facing = 1 if displacement.x > 0 else -1
	if moving != is_moving:
		moving = is_moving
		phase = 0.0
	else:
		phase = fmod(phase + delta * (WALK_FPS if moving else IDLE_FPS), 4.0)


func body() -> Texture2D:
	return FRAMES[int(phase) + (4 if moving else 0)]


func pose(at: Vector2, scale_factor: float) -> Transform2D:
	var scale_xy := Vector2(-facing, 1) * scale_factor
	return Transform2D(0, scale_xy, 0, at.round() - FEET * scale_xy)


func bounds(at: Vector2, scale_factor: float) -> Rect2:
	var art := body()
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
	return pose(at, scale_factor) * body_rects[art]
