extends RefCounted

const SCALE := 2.0
const AdventurerPreview := preload("res://scripts/adventurer_preview.gd")
# Six native-pixel poses from the chop and thrust examples in Animation Guide.
const FRAMES := 6
const IMPACT := 2
const CHOP := [Vector2.ZERO, Vector2(6, -25), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2(-3, -2)]
const THRUST := [Vector2.ZERO, Vector2(13, 6), Vector2(0, 6), Vector2(0, 6), Vector2(0, 6), Vector2(-4, 6)]
const JAB := [0, 3, -7, -9, -5, 0]
const FX_OFFSET := Vector2(-35, -28)
const SLASH := [
	preload("res://resource/Sprites/VFX/weapon/weaponfx03/weaponfx03_04.png"),
	preload("res://resource/Sprites/VFX/weapon/weaponfx03/weaponfx03_05.png"),
	preload("res://resource/Sprites/VFX/weapon/weaponfx03/weaponfx03_06.png"),
]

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


static func frame_at(phase: float) -> int:
	return clampi(floori(phase * FRAMES), 0, FRAMES - 1)


static func attack_offset(sprite: Dictionary, frame: int) -> Vector2:
	if sprite.is_empty():
		return Vector2(JAB[frame], 0)
	if sprite.get("family") == "two_spear":
		return THRUST[frame]
	return CHOP[frame]
