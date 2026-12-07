extends Control

const ROOT := "resource/Sprites/"
const COLORS := ["black", "dark brown", "light brown", "dark gold", "gold", "light gold"]
const COLOR_NAMES := ["검정", "진한 갈색", "밝은 갈색", "진한 금색", "금색", "밝은 금색"]
const BODY := Vector2(64, 48)
const FEET := BODY + Vector2(16, 32)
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


static func hand_image(skin: int, weapon: Dictionary) -> String:
	return "Characters/hand/%d" % (skin + (10 if weapon.get("family") == "two_sword" else 0))


static func draw_hand(canvas: CanvasItem, skin: int, weapon: Dictionary, center: Vector2, flip_x := false) -> void:
	var image := Game.texture(ROOT + hand_image(skin, weapon) + ".png")
	if image:
		var dimensions := image.get_size()
		var top_left := center - (dimensions / 2).floor()
		if flip_x:
			dimensions.x = -dimensions.x
		canvas.draw_texture_rect(image, Rect2(top_left, dimensions), false)


static func draw_resting_equipment(canvas: CanvasItem, look: Dictionary, step: int, moving: bool) -> void:
	var weapon: Dictionary = look.weapon
	var pose := motion_grip(weapon, step, moving)
	if not weapon.is_empty():
		_layer(canvas, weapon.path, pose.weapon_center, true)
	draw_hand(canvas, look.skin, weapon, pose.support, int(weapon.get("equip_type", 0)) == 0)
	draw_hand(canvas, look.skin, weapon, pose.primary)


static func motion_grip(weapon: Dictionary, step: int, moving: bool) -> Dictionary:
	var swing := int([0, 1, 1, 0][step]) if moving else 0
	return hand_pose(weapon, body_bob(step, moving), swing)


static func draw_body(canvas: CanvasItem, look: Dictionary, step: int, moving: bool) -> void:
	var armor_frame := step + (5 if moving else 1)
	var head := BODY + Vector2(0, body_bob(step, moving))
	var prefix := "m" if look.gender == 0 else "f"
	_layer(canvas, "Armor/%s/%d" % [look.armor, armor_frame], BODY)
	_layer(canvas, "Characters/head/%s%d" % [prefix, look.skin], head)
	_layer(canvas, "Characters/eye/%d" % look.eye, head)
	if look.hair > 0:
		_layer(canvas, "Characters/hair/%s/%s%d" % [COLORS[look.color], prefix, look.hair], head)


# Native pixel centers. Type 1 and 2 put the support hand 3 and 4 pixels below the grip.
static func hand_pose(weapon: Dictionary, bob: int, swing: int) -> Dictionary:
	var family: String = weapon.get("family", "")
	var kind := int(weapon.get("equip_type", -1))
	var motion := Vector2(0, bob + swing)
	var support := Vector2(89, 73 + bob - swing)
	var primary := Vector2(67, 73) + motion
	if weapon.is_empty():
		primary.x = 2 * FEET.x - support.x
		return {"primary": primary, "support": support}

	if str(weapon.get("path", "")).begins_with("Weapons/Melee/"):
		primary.x += 1
	if kind == 3:
		primary.y = 69 + motion.y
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
