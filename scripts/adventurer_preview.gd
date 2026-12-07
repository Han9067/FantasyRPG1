extends Control

const ROOT := "resource/Sprites/"
const COLORS := ["black", "dark brown", "light brown", "dark gold", "gold", "light gold"]
const COLOR_NAMES := ["검정", "진한 갈색", "밝은 갈색", "진한 금색", "금색", "밝은 금색"]
const BODY := Vector2(64, 48)
# Native-pixel grip travel from the six-frame chop and thrust references.
const CHOP_TRAVEL := [Vector2.ZERO, Vector2(6, -25), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2(-3, -2)]
const THRUST_TRAVEL := [Vector2.ZERO, Vector2(13, 6), Vector2(0, 6), Vector2(0, 6), Vector2(0, 6), Vector2(-4, 6)]
const CHOP_TURNS := [0, 1, 0, 0, 0, -1]
const ATTACK_FRAMES := 6
const IMPACT_FRAME := 2

var appearance: Dictionary
var walking := false
var fixed_zoom := 0.0
var frame := 0
var elapsed := 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_walking(value: bool) -> void:
	walking = value
	frame = 0
	elapsed = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	elapsed += delta * (12 if walking else 6)
	var steps := floori(elapsed)
	if steps > 0:
		frame = (frame + steps) % 4
		elapsed -= steps
		queue_redraw()


static func _layer(canvas: CanvasItem, path: String, at: Vector2, centered := false) -> void:
	var image := Game.texture(ROOT + path + ".png")
	if image:
		var offset := (image.get_size() / 2).floor() if centered else Vector2.ZERO
		canvas.draw_texture(image, at - offset)


func _draw() -> void:
	if appearance.is_empty():
		return
	# Center the character's feet and keep each source pixel on the pixel grid.
	var zoom := fixed_zoom if fixed_zoom > 0.0 else float(maxi(1, mini(6, floori(minf(size.x / 61, size.y / 68)))))
	draw_set_transform((size / 2 - Vector2(80, 63) * zoom).round(), 0, Vector2.ONE * zoom)
	draw_body(self, appearance, frame, walking)
	draw_resting_equipment(self, appearance, frame, walking)


static func body_bob(step: int, moving: bool) -> int:
	return [0, 1, 0, -1][step] if moving else [0, 1, 2, 1][step]


static func motion_grip(weapon: Dictionary, step: int, moving: bool) -> Dictionary:
	var swing := int([0, 1, 1, 0][step]) if moving else 0
	return hand_pose(weapon, body_bob(step, moving), swing)


static func draw_resting_equipment(canvas: CanvasItem, look: Dictionary, step: int, moving: bool) -> void:
	var weapon: Dictionary = look.weapon
	var family: String = weapon.get("family", "")
	var pose := motion_grip(weapon, step, moving)
	var hand := "Characters/hand/%d" % (int(look.skin) + (10 if family == "two_sword" else 0))
	if not weapon.is_empty():
		_layer(canvas, weapon.path, pose.weapon_center, true)
	_layer(canvas, hand, pose.support - Vector2(8, 8))
	_layer(canvas, hand, pose.primary - Vector2(8, 8))


static func draw_body(canvas: CanvasItem, look: Dictionary, step: int, moving: bool) -> void:
	var armor_frame := step + (5 if moving else 1)
	var head := BODY + Vector2(0, body_bob(step, moving))
	var prefix := "m" if look.gender == 0 else "f"
	_layer(canvas, "Armor/%s/%d" % [look.armor, armor_frame], BODY)
	_layer(canvas, "Characters/head/%s%d" % [prefix, look.skin], head)
	_layer(canvas, "Characters/eye/%d" % look.eye, head)
	if look.hair > 0:
		_layer(canvas, "Characters/hair/%s/%s%d" % [COLORS[look.color], prefix, look.hair], head)


static func draw_attack_equipment(canvas: CanvasItem, look: Dictionary, weapon: Dictionary, pose: Dictionary, step: int,
		body_transform: Transform2D, aim: Vector2) -> void:
	var family: String = weapon.get("family", "")
	var hand := "Characters/hand/%d" % (int(look.skin) + (10 if family == "two_sword" else 0))
	var two_handed := int(weapon.get("equip_type", 0)) > 0
	if not two_handed:
		_layer(canvas, hand, pose.support, true)

	var grip: Vector2 = pose.primary
	var thrust := family == "two_spear"
	# Type 2 holds its weapon higher at rest. The chop reference starts at normal grip height.
	if int(weapon.get("equip_type", 0)) == 2 and not thrust:
		grip.y += 7
	var attack_transform := body_transform.translated_local(grip).rotated_local(Vector2.LEFT.angle_to(aim))
	if weapon.is_empty():
		var jab := [0, 3, -7, -9, -5, 0]
		canvas.draw_set_transform_matrix(attack_transform)
		_layer(canvas, hand, Vector2(jab[step], 0), true)
		return
	if family in ["bow", "crossbow"]:
		canvas.draw_set_transform_matrix(attack_transform)
		_layer(canvas, weapon.path, pose.weapon_center - pose.primary, true)
		_layer(canvas, hand, pose.support - pose.primary, true)
		_layer(canvas, hand, Vector2.ZERO, true)
		return

	if step >= IMPACT_FRAME and step <= 4:
		var effect := "weaponfx02" if thrust else "weaponfx03"
		var offset := Vector2(-35, -28)
		if thrust:
			offset = Vector2(-37 if step == IMPACT_FRAME else -45, -11)
			# Translate the unrotated tile's origin so the rotated 32px tile starts at offset.
			attack_transform = attack_transform.translated_local(offset + Vector2(0, 32)).rotated_local(-PI / 2)
			offset = Vector2.ZERO
		canvas.draw_set_transform_matrix(attack_transform)
		_layer(canvas, "VFX/weapon/%s/%s_%02d" % [effect, effect, step - IMPACT_FRAME + 1], offset)
		return

	var travel: Vector2 = THRUST_TRAVEL[step] if thrust else CHOP_TRAVEL[step]
	var turns: int = (0 if step == 0 else -1) if thrust else CHOP_TURNS[step]
	canvas.draw_set_transform_matrix(attack_transform.translated_local(travel).rotated_local(turns * PI / 2))
	_layer(canvas, weapon.path, pose.weapon_center - pose.primary, true)
	if two_handed:
		_layer(canvas, hand, pose.support - pose.primary, true)
	_layer(canvas, hand, Vector2.ZERO, true)


# Native pixel centers. Type 1 and 2 put the support hand 3 and 4 pixels below the grip.
static func hand_pose(weapon: Dictionary, bob: int, swing: int) -> Dictionary:
	var family: String = weapon.get("family", "")
	var kind := int(weapon.get("equip_type", -1))
	var motion := Vector2(0, bob + swing)
	var support := Vector2(87, 73 + bob - swing)
	var primary := Vector2(67, 73) + motion
	if weapon.is_empty():
		# A 32px body spans pixel indices 0..31, so mirror around 15.5.
		primary.x = 2 * (BODY.x + 15.5) - support.x
		return {"primary": primary, "support": support}

	if kind == 3:
		primary = Vector2(67, 69) + motion
		support = primary + Vector2(4, -2)
	else:
		if kind == 2:
			primary.y -= 7
		primary.x += 6 if family == "crossbow" else 2
		if family in ["one_axe", "one_blunt"]:
			primary.y -= 2
		if family == "two_sword":
			primary.y -= 3
		if kind in [1, 2]:
			support = primary + Vector2(0, 3 if kind == 1 else 4)

	var center := primary
	if family == "bow":
		center = Vector2(69, 70) + motion
	elif family == "crossbow":
		center = Vector2(74, 68) + motion
	if family != "crossbow":
		center.y -= int(weapon.get("y", 0))
	return {"primary": primary, "support": support, "weapon_center": center}
