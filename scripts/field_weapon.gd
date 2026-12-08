extends RefCounted

const SCALE := 2.0
const PRIMARY_GRIP_OUTSET := 1.0
const CUT_START := 0.24
const CUT_END := 0.62
# The cursor lies 68–154 degrees ahead of the resting blade in right-facing space.
# A 20-degree approach keeps it inside the original 2.52-radian damaging arc.
const APPROACH_ANGLE := PI / 9.0
const CUT_ANGLE := 2.52
const CUT_SAMPLES := 28
const SLASH_FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/VFX/weapon/weaponfx03/10.png"),
	preload("res://resource/Sprites/VFX/weapon/weaponfx03/11.png"),
	preload("res://resource/Sprites/VFX/weapon/weaponfx03/12.png"),
]

static var visible_rects: Dictionary[Texture2D, Rect2] = {}


static func visible_rect(art: Texture2D) -> Rect2:
	if not visible_rects.has(art):
		visible_rects[art] = Rect2(art.get_image().get_used_rect())
	return visible_rects[art]


# Native weapon art points up. The sheet's Y measures the grip from the image center.
static func image_origin(art: Texture2D, sprite: Dictionary) -> Vector2:
	return -(art.get_size() / 2).floor() - Vector2(0, sprite.get("y", 0))


static func blade_length(art: Texture2D, sprite: Dictionary) -> float:
	if art == null:
		return 5.0
	return maxf(1.0, -(visible_rect(art).position.y + image_origin(art, sprite).y))


# Work in right-facing space so upper and lower aims mirror consistently on either side.
static func pose(center: Vector2, aim: Vector2, facing: int, phase: float, offhand: bool, ranged: bool, armed := true, extra_reach := 0.0) -> Transform2D:
	var elevation := atan2(aim.y, absf(aim.x))
	var rest_angle := -1.94 + 0.52 * elevation
	var angle := rest_angle
	var extension := 0.0
	if ranged:
		angle = elevation + PI / 2
	elif phase >= 0.0:
		var cut_start_angle := rest_angle + APPROACH_ANGLE
		var finish := cut_start_angle + CUT_ANGLE
		if phase < CUT_START:
			extension = smoothstep(0.0, CUT_START, phase)
			angle = lerpf(rest_angle, cut_start_angle, extension)
		elif phase <= CUT_END:
			extension = 1.0
			angle = lerpf(cut_start_angle, finish, smoothstep(CUT_START, CUT_END, phase))
		else:
			extension = 1.0 - smoothstep(CUT_END, 1.0, phase)
			angle = lerpf(rest_angle, finish, extension)
	var ray := Vector2.from_angle(angle)
	var grip := Vector2(-7 if offhand else 8, 0).lerp(ray * (11.0 + extra_reach), extension)
	if armed and not offhand:
		grip.x += PRIMARY_GRIP_OUTSET
	var mirror := Vector2(facing, 1)
	return Transform2D(-ray.orthogonal() * mirror * SCALE, -ray * mirror * SCALE, center + grip * mirror * SCALE)


# Sample the damaging portion even when a long frame spans the entire cut.
static func sweep_poses(previous: float, phase: float, old_center: Vector2, center: Vector2,
		aim: Vector2, facing: int, offhand := false, armed := true, extra_reach := 0.0) -> Array[Transform2D]:
	var poses: Array[Transform2D] = []
	var start := maxf(previous, CUT_START)
	var end := minf(phase, CUT_END)
	if end <= start:
		return poses
	var samples := maxi(1, ceili((end - start) * CUT_SAMPLES / (CUT_END - CUT_START)))
	for i in range(samples + 1):
		var t := lerpf(start, end, float(i) / samples)
		var at := old_center.lerp(center, (t - previous) / (phase - previous))
		poses.append(pose(at, aim, facing, t, offhand, false, armed, extra_reach))
	return poses


static func slash_frame(phase: float) -> int:
	if phase < CUT_START or phase >= CUT_END:
		return -1
	return mini(2, floori(3 * (phase - CUT_START) / (CUT_END - CUT_START)))


static func draw_slash(canvas: CanvasItem, center: Vector2, aim: Vector2, facing: int, offhand: bool, phase: float, length: float, extra_reach := 0.0) -> void:
	var frame := slash_frame(phase)
	if frame < 0:
		return
	var middle := pose(center, aim, facing, (CUT_START + CUT_END) / 2, offhand, false, true, extra_reach)
	var mirror := Vector2(facing, 1)
	var ray := -middle.y.normalized()
	var rotation := Transform2D((ray * mirror).angle(), Vector2.ZERO)
	# The left edge of frame 10 is 25 native pixels from the effect's pivot.
	var scale_factor := (length + 11 + extra_reach) * SCALE / 25.0
	var pivot := middle.origin - ray * (11 + extra_reach) * SCALE
	canvas.draw_set_transform_matrix(Transform2D(-rotation.x * mirror * scale_factor, rotation.y * mirror * scale_factor, pivot))
	canvas.draw_texture(SLASH_FRAMES[frame], -SLASH_FRAMES[frame].get_size() / 2)
	canvas.draw_set_transform(Vector2.ZERO)


static func crosses_bounds(from: Vector2, to: Vector2, bounds: Rect2) -> bool:
	if bounds.has_point(from) or bounds.has_point(to):
		return true
	var corners := [bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)]
	for edge in range(4):
		if Geometry2D.segment_intersects_segment(from, to, corners[edge], corners[(edge + 1) % 4]) != null:
			return true
	return false
