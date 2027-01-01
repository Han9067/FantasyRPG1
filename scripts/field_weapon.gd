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
const POLEARM_TIP_START := 0.70
const POLEARM_TIP_MULTIPLIER := 1.15
const SLASH_FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/VFX/weapon/weaponfx03/10.png"),
	preload("res://resource/Sprites/VFX/weapon/weaponfx03/11.png"),
	preload("res://resource/Sprites/VFX/weapon/weaponfx03/12.png"),
]

static var visible_rects: Dictionary[Texture2D, Rect2] = {}
static var mirrored_rects: Dictionary[Texture2D, Rect2] = {}


# Player attacks use seconds for the gesture, independent of the item cooldown.
# The legacy phase range is reserved for choreographed skill poses.
class Swing:
	var heavy: bool
	var reverse_cut := false
	var wave := false
	var start: float
	var end: float
	var release: float
	var linger: float
	var fade_end: float

	func _init(two_handed: bool, duration: float) -> void:
		heavy = two_handed
		# Only compress the gesture for sheet intervals shorter than the animation.
		var span := maxf(duration, 0.60 if heavy else 0.42)
		start = (0.150 if heavy else 0.060) / span
		end = start + (0.075 if heavy else 0.050) / span
		release = end + (0.175 if heavy else 0.070) / span
		linger = end + (0.050 if heavy else 0.036) / span
		fade_end = end + (0.160 if heavy else 0.120) / span

	func progress(phase: float) -> float:
		var fraction := smoothstep(start, end, phase)
		return 1.0 - fraction if reverse_cut else fraction

	func extension(phase: float) -> float:
		return smoothstep(0.0, start, phase) - smoothstep(release, 1.0, phase)

	func lean(phase: float) -> Vector2:
		var pixels := (4 if heavy else 2) * extension(phase) * (progress(phase) * 1.5 - 0.5)
		return Vector2(-roundf(pixels / 2), roundf(pixels / 4))

	# Flatten the light swing across the aim axis, never along it. The hand,
	# blade tip and ribbon use the same projection even for vertical attacks.
	func grip(ray: Vector2, normal: Vector2) -> Vector2:
		if heavy:
			return ray * 11.0
		return ray * 11.0 + normal * (1.0 - 9.0 * ray.dot(normal))

	func draw(canvas: CanvasItem, center: Vector2, aim: Vector2, facing: int, offhand: bool, phase: float, length: float) -> void:
		if phase <= start or phase >= fade_end:
			return
		var shrink := clampf(inverse_lerp(linger, fade_end, phase), 0, 1)
		var tail := pow(shrink, 1.5)
		var head := smoothstep(start, end, phase)
		var mirror := Vector2(facing, 1)
		var normal := Vector2(absf(aim.x), aim.y).orthogonal()
		var origin := center + Vector2.RIGHT * (0.0 if offhand else PRIMARY_GRIP_OUTSET * facing * SCALE)
		var angle := rest_angle(aim) + APPROACH_ANGLE
		var radius := length + 11.0
		var steps := maxi(1, ceili(radius * CUT_ANGLE * (head - tail) * 2))
		var strokes := PackedVector2Array()
		var rim := PackedVector2Array()
		for i in steps + 1:
			var q := lerpf(tail, head, float(i) / steps)
			var f := (q - tail) / (1.0 - tail)
			var width := (14.0 * pow(f, 0.69) if heavy else 7.0 * pow(maxf(0, sin(f * PI)), 0.8)) * (1.0 - shrink * 0.6)
			if width < 0.5:
				continue
			var ray := Vector2.from_angle(angle + CUT_ANGLE * (1.0 - q if reverse_cut else q))
			var tip := (grip(ray, normal) + ray * length) * mirror
			var edge := tip.round() * SCALE
			strokes.append(edge)
			strokes.append((tip * (1.0 - width / radius)).round() * SCALE)
			rim.append(edge)
			rim.append((tip * (1.0 - minf(1.5, width) / radius)).round() * SCALE)
		if not strokes.is_empty():
			var alpha := 0.97 * (1.0 - shrink * shrink * shrink)
			var fill := Color("#479ffc", alpha * 0.76) if wave else Color("#fff3d9", alpha)
			var edge_color := Color("#98eaff" if wave else "#fffdf1", alpha)
			canvas.draw_set_transform(origin.round())
			canvas.draw_multiline(strokes, fill, SCALE * 1.5)
			canvas.draw_multiline(rim, edge_color, SCALE * 1.5)
			canvas.draw_set_transform(Vector2.ZERO)

	static func rest_angle(aim: Vector2) -> float:
		return -1.94 + 0.52 * atan2(aim.y, absf(aim.x))


# Phase boundaries are shared by the two hands, the tip trail and hit sampling.
# The remaining cooldown after the 460 ms gesture is spent in the ready pose.
class Thrust:
	const DURATION := 0.460
	const START := 0.105 / DURATION
	const END := 0.160 / DURATION
	const RELEASE := 0.255 / DURATION
	const FADE_START := 0.175 / DURATION
	const FADE_END := 0.275 / DURATION

	static func reach(phase: float) -> float:
		if phase < START:
			return lerpf(8.0, 4.0, smoothstep(0.0, START, phase))
		if phase < END:
			return lerpf(4.0, 20.0, smoothstep(START, END, phase))
		return lerpf(20.0, 8.0, smoothstep(RELEASE, 1.0, phase))

	static func lean(phase: float) -> Vector2:
		var offset := roundf((reach(phase) - 8.0) / 6.0)
		return Vector2(-offset, 1 if offset > 1 else 0)

	static func trail_length(phase: float) -> int:
		var fade := clampf(inverse_lerp(FADE_START, FADE_END, phase), 0, 1)
		return roundi(53 * smoothstep(START, END, phase) * (1.0 - fade))


# Visual state belongs to one wielder. The contact sweep always uses pose()
# directly, including on frames spanning both the windup and the strike.
class SpearCarry:
	const RAISE := 0.26
	const SETTLE := 0.19
	const LEAN_TIME := 0.23
	var upright := 1.0
	var tilt := deg_to_rad(4.0)
	var _start := 1.0
	var _rise := RAISE + SETTLE
	var _lean := 4.0
	var _from := 4.0
	var _to := 4.0
	var _transition := LEAN_TIME

	func begin() -> void:
		# A follow-up starts level. A new press during recovery lowers from
		# the current angle rather than jumping back to a vertical shaft.
		_start = upright
		_rise = 0.0

	func advance(delta: float, phase: float, follow: bool, motion: float, walking: bool, running: bool) -> void:
		if phase >= 0:
			upright = _start * (1.0 - smoothstep(0.0, Thrust.START, phase))
			_rise = 0.0
		elif not follow and _rise < RAISE + SETTLE:
			if _rise == 0.0:
				_start = upright
			_rise = minf(_rise + delta, RAISE + SETTLE)
			upright = lerpf(_start, 1.0, smoothstep(0.0, RAISE, _rise))

		var target := (20.0 if running else 8.0) if walking else 4.0
		if target != _to:
			_from = _lean
			_to = target
			_transition = 0.0
		_transition = minf(LEAN_TIME, _transition + delta)
		_lean = lerpf(_from, _to, smoothstep(0.0, LEAN_TIME, _transition))
		var sway := 0.0
		if walking:
			sway = sin(motion * TAU / 4.0) * (2.25 if running else 1.8)
		if _rise > RAISE and _rise < RAISE + SETTLE:
			sway -= 2.0 * sin(PI * (_rise - RAISE) / SETTLE)
		tilt = deg_to_rad(_lean + sway)

	func pose(original: Transform2D, pivot: Vector2, facing: int) -> Transform2D:
		if upright <= 0.0:
			return original
		var shaft := Vector2.UP.rotated(tilt * facing)
		if upright < 1.0 and not original.y.is_zero_approx():
			shaft = (-original.y).normalized().slerp(shaft, upright)
		var high := pivot + Vector2(9.0 * facing, -5.0) * SCALE
		var grip := original.origin.lerp(high, upright)
		grip += Vector2(1.5 * facing, -0.65) * SCALE * sin(PI * upright)
		return Transform2D(shaft.orthogonal() * SCALE, -shaft * SCALE, grip.round())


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


# Mirror melee art once about the grip pixel in the right-facing field pose.
# Keep the sheet's Y offset outside the cache so live edits apply immediately.
static func held_rect(art: Texture2D, sprite: Dictionary) -> Rect2:
	if sprite.get("family") in ["two_bow", "crossbow", "one_shield"]:
		return Rect2(image_origin(art, sprite), art.get_size())
	if not mirrored_rects.has(art):
		var size := art.get_size()
		var origin := -(size / 2).floor()
		origin.x += int(art.get_width() % 2 == 0)
		mirrored_rects[art] = Rect2(origin, Vector2(-size.x, size.y))
	var rect := mirrored_rects[art]
	rect.position.y -= float(sprite.get("y", 0))
	return rect


static func motion_duration(sprite: Dictionary, interval: float) -> float:
	return minf(Thrust.DURATION if sprite.get("family") == "two_spear" else 0.6, interval)


static func basic_swing(sprite: Dictionary, duration: float) -> Swing:
	if sprite.is_empty() or sprite.get("family") in ["two_bow", "two_spear"]:
		return null
	return Swing.new(int(sprite.get("equip_type", 0)) > 0, duration)


static func draw_trail(canvas: CanvasItem, transform: Transform2D, center: Vector2, aim: Vector2,
		facing: int, offhand: bool, phase: float, length: float, thrust: bool, swing: Swing) -> void:
	if thrust:
		draw_thrust(canvas, transform, phase, length)
	elif swing:
		swing.draw(canvas, center, aim, facing, offhand, phase, length)
	else:
		draw_slash(canvas, center, aim, facing, offhand, phase, length)


static func blade_length(art: Texture2D, sprite: Dictionary) -> float:
	if art == null:
		return 5.0
	return maxf(1.0, -(visible_rect(art).position.y + image_origin(art, sprite).y))


static func polearm_tip_hit(grip: Vector2, tip: Vector2, bounds: Rect2, contact: Vector2) -> bool:
	# The first contact lies on the blade. If it is inside the shaft section,
	# the same target also touches the tip section only if it contains the split.
	var split := grip.lerp(tip, POLEARM_TIP_START)
	return grip.distance_squared_to(contact) >= grip.distance_squared_to(split) \
		or split == split.clamp(bounds.position, bounds.end)


static func rest_grip_x(offhand: bool, armed: bool) -> float:
	if offhand:
		return -7.0
	return 8.0 + (PRIMARY_GRIP_OUTSET if armed else 0.0)


# Work in right-facing space so upper and lower aims mirror consistently on either side.
static func pose(center: Vector2, aim: Vector2, facing: int, phase: float, offhand: bool, bow: bool, armed := true, extra_reach := 0.0, thrust := false, swing: Swing = null) -> Transform2D:
	# The bow artwork faces left. Keep its center and both palms on one rigid transform.
	if bow:
		return Transform2D(-aim * SCALE, -aim.orthogonal() * SCALE, center + aim * BOW_ORBIT_RADIUS)
	if thrust:
		var reach := Thrust.reach(phase)
		return Transform2D(aim.orthogonal() * SCALE, -aim * SCALE, center + aim * reach * SCALE)
	var rest := Swing.rest_angle(aim)
	var angle := rest
	var extension := 0.0
	if phase >= 0.0:
		extension = swing.extension(phase) if swing else smoothstep(0.0, CUT_START, phase) - smoothstep(CUT_END, 1.0, phase)
		var progress := swing.progress(phase) if swing else smoothstep(CUT_START, CUT_END, phase)
		angle += extension * (APPROACH_ANGLE + CUT_ANGLE * progress)
	var ray := Vector2.from_angle(angle)
	var reach := ray * (11.0 + extra_reach)
	if swing:
		reach = swing.grip(ray, Vector2(absf(aim.x), aim.y).orthogonal())
	if armed and not offhand:
		reach.x += PRIMARY_GRIP_OUTSET
	var grip := Vector2(rest_grip_x(offhand, armed), 0).lerp(reach, extension)
	var mirror := Vector2(facing, 1)
	return Transform2D(-ray.orthogonal() * mirror * SCALE, -ray * mirror * SCALE, center + grip * mirror * SCALE)


# Sample the damaging portion even when a long frame spans the entire cut.
static func sweep_poses(previous: float, phase: float, old_center: Vector2, center: Vector2,
		aim: Vector2, facing: int, offhand := false, armed := true, extra_reach := 0.0, thrust := false, swing: Swing = null) -> Array[Transform2D]:
	var poses: Array[Transform2D] = []
	var from := swing.start if swing else CUT_START
	var to := swing.end if swing else CUT_END
	if thrust:
		from = Thrust.START
		to = Thrust.END
	var start := maxf(previous, from)
	var end := minf(phase, to)
	if end <= start:
		return poses
	var samples := maxi(1, ceili((end - start) * CUT_SAMPLES / (to - from)))
	for i in range(samples + 1):
		var t := lerpf(start, end, float(i) / samples)
		var at := old_center.lerp(center, (t - previous) / (phase - previous))
		poses.append(pose(at, aim, facing, t, offhand, false, armed, extra_reach, thrust, swing))
	return poses


static func slash_frame(phase: float) -> int:
	if phase < CUT_START or phase >= CUT_END:
		return -1
	return mini(2, floori(3 * (phase - CUT_START) / (CUT_END - CUT_START)))


static func draw_thrust(canvas: CanvasItem, spear_pose: Transform2D, phase: float, length: float) -> void:
	var trail := Thrust.trail_length(phase)
	if trail == 0:
		return
	var fade := clampf(inverse_lerp(Thrust.FADE_START, Thrust.FADE_END, phase), 0, 1)
	var tip := spear_pose * (Vector2.UP * length)
	canvas.draw_set_transform(tip, (-spear_pose.y).angle())
	# Two tapered streaks hug the point, with a shorter pair flaring out behind it.
	for i in range(0, trail, 2):
		var strength := 1.0 - float(i) / trail
		var tint := Color("#fffefa") if strength > 0.8 else Color("#ffedb8")
		tint.a = (0.28 + 0.7 * strength) * (1.0 - fade * fade)
		var offset := roundi(1.0 + minf(1.0, i / 10.0) * 4.0)
		for side in [-1, 1]:
			canvas.draw_rect(Rect2(-i - 2, side * offset - 1, 2, 3 if i < 20 else 2), tint)
	var outer := roundi(trail * 0.62)
	var light := Color("#fff8e1")
	light.a = 0.92 * (1.0 - fade)
	for i in range(0, outer, 2):
		var offset := roundi(6.0 + 5.0 * i / outer)
		for side in [-1, 1]:
			canvas.draw_rect(Rect2(-8 - i, side * offset - 1, 2, 2), light)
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
