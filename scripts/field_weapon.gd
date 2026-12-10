extends RefCounted

const SCALE := 2.0
const BOW_ORBIT_RADIUS := 12.0 * SCALE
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

const THRUST_FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/VFX/weapon/weaponfx03/13.png"),
	preload("res://resource/Sprites/VFX/weapon/weaponfx03/14.png"),
	preload("res://resource/Sprites/VFX/weapon/weaponfx03/15.png"),
]

static var visible_rects: Dictionary[Texture2D, Rect2] = {}


static func visible_rect(art: Texture2D) -> Rect2:
	if not visible_rects.has(art):
		visible_rects[art] = Rect2(art.get_image().get_used_rect())
	return visible_rects[art]


static func grip_offset(sprite: Dictionary) -> Vector2:
	return Vector2.UP if sprite.get("family") in ["two_spear", "two_polearm"] else Vector2.ZERO


# Native weapon art points up. The sheet's Y measures the grip from the image center.
static func image_origin(art: Texture2D, sprite: Dictionary) -> Vector2:
	var center := -(art.get_size() / 2).floor()
	return center if sprite.get("family") == "two_bow" else center - Vector2(0, sprite.get("y", 0))


static func blade_length(art: Texture2D, sprite: Dictionary) -> float:
	if art == null:
		return 5.0
	return maxf(1.0, -(visible_rect(art).position.y + image_origin(art, sprite).y))


# Work in right-facing space so upper and lower aims mirror consistently on either side.
static func pose(center: Vector2, aim: Vector2, facing: int, phase: float, offhand: bool, bow: bool, armed := true, extra_reach := 0.0, thrust := false) -> Transform2D:
	# The bow artwork faces left. Keep its center and both palms on one rigid transform.
	if bow:
		return Transform2D(-aim * SCALE, -aim.orthogonal() * SCALE, center + aim * BOW_ORBIT_RADIUS)
	if thrust:
		var reach := 8.0
		if phase >= 0.0:
			if phase < CUT_START:
				reach = lerpf(8.0, 4.0, smoothstep(0.0, CUT_START, phase))
			elif phase <= CUT_END:
				reach = lerpf(4.0, 20.0, smoothstep(CUT_START, CUT_END, phase))
			else:
				reach = lerpf(20.0, 8.0, smoothstep(CUT_END, 1.0, phase))
		return Transform2D(aim.orthogonal() * SCALE, -aim * SCALE, center + aim * reach * SCALE)
	var elevation := atan2(aim.y, absf(aim.x))
	var rest_angle := -1.94 + 0.52 * elevation
	var angle := rest_angle
	var extension := 0.0
	if phase >= 0.0:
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
		aim: Vector2, facing: int, offhand := false, armed := true, extra_reach := 0.0, thrust := false) -> Array[Transform2D]:
	var poses: Array[Transform2D] = []
	var start := maxf(previous, CUT_START)
	var end := minf(phase, CUT_END)
	if end <= start:
		return poses
	var samples := maxi(1, ceili((end - start) * CUT_SAMPLES / (CUT_END - CUT_START)))
	for i in range(samples + 1):
		var t := lerpf(start, end, float(i) / samples)
		var at := old_center.lerp(center, (t - previous) / (phase - previous))
		poses.append(pose(at, aim, facing, t, offhand, false, armed, extra_reach, thrust))
	return poses


static func slash_frame(phase: float) -> int:
	if phase < CUT_START or phase >= CUT_END:
		return -1
	return mini(2, floori(3 * (phase - CUT_START) / (CUT_END - CUT_START)))


static func draw_thrust(canvas: CanvasItem, spear_pose: Transform2D, phase: float, length: float) -> void:
	var frame := slash_frame(phase)
	if frame < 0:
		return
	var tip := spear_pose * (Vector2.UP * length)
	# The streak points left. Keep its core on the tip as the three frames dissipate.
	var back := spear_pose.y
	canvas.draw_set_transform_matrix(Transform2D(back, back.orthogonal(), tip))
	canvas.draw_texture(THRUST_FRAMES[frame], -Vector2(24, 16))
	canvas.draw_set_transform(Vector2.ZERO)


static func draw_slash(canvas: CanvasItem, center: Vector2, aim: Vector2, facing: int, offhand: bool, phase: float, length: float, extra_reach := 0.0) -> void:
	var frame := slash_frame(phase)
	if frame < 0:
		return
	var middle := pose(center, aim, facing, (CUT_START + CUT_END) / 2, offhand, false, true, extra_reach)
	var mirror := Vector2(facing, 1)
	var ray := -middle.y
	var rotation := Transform2D((ray * mirror).angle(), Vector2.ZERO)
	# Place the leading edge of frame 10 (25 source pixels from center) at the blade tip.
	var pivot := middle.origin + ray * (length - 25.0)
	canvas.draw_set_transform_matrix(Transform2D(-rotation.x * mirror * SCALE, rotation.y * mirror * SCALE, pivot))
	canvas.draw_texture(SLASH_FRAMES[frame], -SLASH_FRAMES[frame].get_size() / 2)
	canvas.draw_set_transform(Vector2.ZERO)


static func crosses_bounds(from: Vector2, to: Vector2, bounds: Rect2) -> bool:
	return bounds.has_point(to) or bounds_entry(from, to, bounds).is_finite()


static func bounds_entry(from: Vector2, to: Vector2, bounds: Rect2) -> Vector2:
	if bounds.has_point(from):
		return from
	var nearest := Vector2.INF
	var distance := INF
	var corners := [bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)]
	for edge in range(4):
		var contact: Variant = Geometry2D.segment_intersects_segment(from, to, corners[edge], corners[(edge + 1) % 4])
		if contact != null and from.distance_squared_to(contact) < distance:
			nearest = contact
			distance = from.distance_squared_to(contact)
	return nearest
