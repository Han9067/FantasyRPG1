extends RefCounted

# v318 FieldCore.weaponPose uses world pixels and mirrors a right-facing swing.
const SCALE := 2.0
const AdventurerPreview := preload("res://scripts/adventurer_preview.gd")
const HALF_ARC := 1.25

static var visible_rects: Dictionary[Texture2D, Rect2] = {}


static func visible_rect(art: Texture2D) -> Rect2:
	if art == null:
		return Rect2()
	if not visible_rects.has(art):
		visible_rects[art] = Rect2(art.get_image().get_used_rect())
	return visible_rects[art]


static func resting_transform(body: Transform2D, grip: Dictionary, offhand: bool) -> Transform2D:
	var anchor: Vector2 = grip.primary
	if offhand:
		anchor.x = 2 * AdventurerPreview.FEET.x - anchor.x
	return body.translated_local(anchor)


static func grip_center(feet: Vector2, grip: Dictionary) -> Vector2:
	return feet + Vector2(0, (grip.primary.y - AdventurerPreview.FEET.y) * SCALE)


static func grip_radius(grip: Dictionary) -> float:
	return absf(AdventurerPreview.FEET.x - grip.primary.x) * SCALE


static func pose(center: Vector2, direction: Vector2, kind: String, grip_distance: float, phase := -1.0) -> Transform2D:
	var mirror := -1.0 if direction.x < 0 else 1.0
	var angle := atan2(direction.y, absf(direction.x))
	var rotation := angle
	var radius := grip_distance
	if phase >= 0.0 and kind != "bow":
		if kind == "spear":
			radius += -6.0 + 48.0 * sin(PI * phase)
		else:
			angle += lerpf(-HALF_ARC, HALF_ARC, phase)
		rotation = angle + PI / 2
	var basis := Transform2D(Vector2(mirror, 0), Vector2.DOWN, center)
	return basis.translated_local(Vector2.from_angle(angle) * radius).rotated_local(rotation)


static func art_offset(image: Texture2D, grip: Dictionary) -> Vector2:
	# Use the same grip pixel as the fixed preview, including off-center handles.
	return (grip.weapon_center - grip.primary - image.get_size() / 2) * SCALE


static func touches(transform: Transform2D, blade: Rect2, target: Rect2) -> bool:
	# Project the two rectangles onto both pairs of axes.
	var delta := transform * blade.get_center() - target.get_center()
	var half := blade.size / 2
	var extent := target.size / 2
	var x := transform.x
	var y := transform.y
	return (absf(delta.x) <= extent.x + absf(x.x) * half.x + absf(y.x) * half.y
		and absf(delta.y) <= extent.y + absf(x.y) * half.x + absf(y.y) * half.y
		and absf(delta.dot(x)) <= half.x + extent.dot(x.abs())
		and absf(delta.dot(y)) <= half.y + extent.dot(y.abs()))
