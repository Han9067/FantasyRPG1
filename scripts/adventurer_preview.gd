extends Control

const FieldWeapon := preload("res://scripts/field_weapon.gd")
const SHADOW_ABOVE_FEET := 3.0
const SHADOW := preload("res://resource/Sprites/Characters/shadow.png")
const ROOT := "resource/Sprites/"
const HAIR_STYLE_COUNTS := [17, 10] # Male and female, excluding no hair (ID 0).
const COLORS := Game.HAIR_COLORS
const BODY := Vector2(64, 48)
const FEET := BODY + Vector2(16, 32)
var appearance: Dictionary
var offhand_weapon: Dictionary
var walking := false
var fixed_zoom := 0.0
var npc_top := 0.0
var frame := 0
var elapsed := 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func use_equipped_appearance() -> void:
	npc_top = 0.0
	appearance = Game.player.appearance
	var type: String = Game.item_at_slot("right").get("type", "")
	offhand_weapon = offhand_sprite(type)


func use_npc(npc: Dictionary) -> void:
	var gear: Dictionary = npc.equipment
	var armor: Variant = Game.armor_types.find_key(gear.get("body", ""))
	var primary: String = gear.get("left", "")
	appearance = npc.appearance.duplicate()
	appearance.gender = 1 if npc.gender == "여" else 0
	appearance.armor = armor if armor != null else "Shirt"
	appearance.helmet = "" if npc.hideHelmet else Game.helmet_ids.get(gear.get("head", ""), "")
	appearance.weapon = Game.npc_weapon_sprite(primary)
	offhand_weapon = offhand_sprite(gear.get("right", ""))
	# Leave enough space for the entire weapon in both sizes of square portrait.
	npc_top = BODY.y + 4
	if not appearance.weapon.is_empty():
		var weapon: Dictionary = appearance.weapon
		var art := Game.texture(ROOT + weapon.path + ".png")
		if art:
			var height: float = weapon.get("draw_size", art.get_size()).y
			var tip := preview_weapon_center(weapon).y - height / 2.0
			npc_top = minf(npc_top, tip + FieldWeapon.visible_rect(art).position.y * height / art.get_height())
	queue_redraw()


static func offhand_sprite(type: String) -> Dictionary:
	if type == "arrow":
		return {}
	return Game.weapon_sprites.get(type, {})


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


static func _layer(canvas: CanvasItem, path: String, at: Vector2, centered := false, tint := Color.WHITE) -> void:
	var image := Game.texture(ROOT + path + ".png")
	if image:
		var offset := (image.get_size() / 2).floor() if centered else Vector2.ZERO
		canvas.draw_texture(image, at - offset, tint)


func _draw() -> void:
	if appearance.is_empty():
		return
	# Center the character's feet and keep each source pixel on the pixel grid.
	var zoom := fixed_zoom if fixed_zoom > 0.0 else float(maxi(1, mini(6, floori(minf(size.x / 61, size.y / 68)))))
	var center := Vector2(80, 63)
	var weapon: Dictionary = appearance.get("weapon", {})
	if npc_top > 0:
		var bottom := FEET.y + 4
		zoom = minf(zoom, (size.y - 8) / (bottom - npc_top))
		center.y = (bottom + npc_top) / 2.0
		if not weapon.is_empty() and offhand_weapon.is_empty():
			center.x -= 2
	elif weapon.get("family") == "two_sword":
		var art := Game.texture(ROOT + weapon.path + ".png")
		if art:
			var tip := preview_weapon_center(weapon).y - art.get_height() / 2.0 + FieldWeapon.visible_rect(art).position.y
			if (center.y - tip) * zoom > size.y / 2 - 2:
				var bottom := FEET.y + 4
				zoom = minf(zoom, maxf(1, (size.y - 4) / (bottom - tip)))
				center.y = (bottom + tip) / 2
	draw_set_transform((size / 2 - center * zoom).round(), 0, Vector2.ONE * zoom)
	draw_ground_shadow(self, FEET + Vector2.DOWN, 1.0)
	draw_body(self, appearance, frame, walking)
	draw_resting_equipment(self, appearance, offhand_weapon, frame, walking)


static func draw_ground_shadow(canvas: CanvasItem, feet: Vector2, scale_factor: float) -> void:
	var dimensions := SHADOW.get_size() * scale_factor
	canvas.draw_texture_rect(SHADOW, Rect2(feet - Vector2(dimensions.x / 2, SHADOW_ABOVE_FEET * scale_factor), dimensions), false)


static func body_bob(step: int, moving: bool) -> int:
	return [0, 1, 0, -1][step] if moving else [0, 1, 2, 1][step]


static func draw_hand(canvas: CanvasItem, skin: int, weapon: Dictionary, at: Vector2, mirrored := false, tint := Color.WHITE) -> void:
	var variant := skin + (10 if weapon.get("family") == "two_sword" else 0)
	var image := Game.texture(ROOT + "Characters/hand/%d.png" % variant)
	if image:
		draw_centered(canvas, image, at, mirrored, tint)


static func draw_centered(canvas: CanvasItem, image: Texture2D, at: Vector2, mirrored: bool, tint := Color.WHITE) -> void:
	var dimensions := image.get_size()
	var top_left := at - (dimensions / 2).floor()
	if mirrored:
		# Mirror around the grip pixel, including on even-width textures.
		top_left.x += int(image.get_width() % 2 == 0)
		dimensions.x = -dimensions.x
	canvas.draw_texture_rect(image, Rect2(top_left, dimensions), false, tint)


# Applied only when drawing the texture, in the weapon's local pixel coordinates.
static func weapon_art_offset(weapon: Dictionary) -> Vector2:
	return Vector2.UP if weapon.get("family") == "two_bow" else Vector2.ZERO


# Native pixels from the unadjusted weapon center to the palm.
static func palm_offset(weapon: Dictionary) -> Vector2:
	var y := float(weapon.get("y", 0))
	match weapon.get("family", ""):
		"two_bow": return Vector2(-2, y - 1)
		"crossbow": return Vector2(-1, 5)
	return Vector2(0, y)


static func field_palm(art: Texture2D, weapon: Dictionary) -> Vector2:
	return FieldWeapon.image_origin(art, weapon) + (art.get_size() / 2).floor() + palm_offset(weapon)


static func support_offset(weapon: Dictionary) -> Vector2:
	match int(weapon.get("equip_type", 0)):
		1: return Vector2(0, 3)
		2: return Vector2(0, 4)
		3: return Vector2(4, -2)
	return Vector2.ZERO


static func free_palm(offhand: bool, step: int, moving: bool) -> Vector2:
	var swing := int(moving and step in [1, 2])
	return Vector2(FEET.x + (9 if offhand else -9), 73 + body_bob(step, moving) + (-swing if offhand else swing))


static func dual_pose(pose: Transform2D, sprite: Dictionary, offhand: bool, active: bool, extension: float, facing: int, raised: bool) -> Transform2D:
	# The portrait grip includes the main hand's extra pixel and each weapon's height.
	var grip := preview_weapon_center(sprite, offhand) + palm_offset(sprite) - FEET
	grip.x *= 1 if offhand else -1
	if raised:
		grip.y += 1
	# The field pivot is ten pixels above the feet and already follows the body bob.
	# The offset must vanish during contact so the artwork and swept blade agree.
	var rest := Vector2(FieldWeapon.rest_grip_x(offhand, true), -10)
	pose.origin += (grip - rest) * Vector2(facing, 1) * FieldWeapon.SCALE * (1.0 - extension)
	if offhand:
		var twist := Vector2.DOWN.angle_to(pose.y) * extension
		pose.x = Vector2.RIGHT.rotated(twist) * (facing if active else -facing) * FieldWeapon.SCALE
		pose.y = Vector2.DOWN.rotated(twist) * FieldWeapon.SCALE
	return pose


static func draw_resting_equipment(canvas: CanvasItem, look: Dictionary, second: Dictionary, step: int, moving: bool,
		tint := Color.WHITE, hand_override: Texture2D = null) -> void:
	for offhand: bool in [false, true]:
		var weapon: Dictionary = second if offhand else look.weapon
		if weapon.is_empty():
			var free := free_palm(offhand, step, moving)
			if hand_override:
				draw_centered(canvas, hand_override, free, offhand, tint)
			else:
				draw_hand(canvas, look.skin, {}, free, offhand, tint)
			continue
		if weapon.get("family") == "one_shield":
			draw_shield(canvas, look.skin, weapon, step, moving, tint, hand_override)
			continue
		var at := preview_weapon_center(weapon, offhand) + Vector2(0, body_bob(step, moving) + int(moving and step in [1, 2]))
		var palm := at + palm_offset(weapon)
		at += weapon_art_offset(weapon)
		if offhand:
			at.x = 2 * FEET.x - at.x
			palm.x = 2 * FEET.x - palm.x
			var image := Game.texture(ROOT + weapon.path + ".png")
			if image:
				draw_centered(canvas, image, at, true, tint)
		elif weapon.has("draw_size"):
			var size: Vector2 = weapon.draw_size
			canvas.draw_texture_rect(Game.texture(ROOT + weapon.path + ".png"), Rect2(at - size / 2, size), false, tint)
		else:
			_layer(canvas, weapon.path, at, true, tint)
		for i in (2 if int(weapon.get("equip_type", 0)) > 0 else 1):
			var grip := palm + support_offset(weapon) * i
			if hand_override:
				draw_centered(canvas, hand_override, grip, offhand, tint)
			else:
				draw_hand(canvas, look.skin, weapon, grip, offhand, tint)
		if int(weapon.get("equip_type", 0)) > 0:
			break


static func draw_shield(canvas: CanvasItem, skin: int, weapon: Dictionary, step: int, moving: bool,
		tint := Color.WHITE, hand_override: Texture2D = null) -> void:
	var palm := free_palm(true, step, moving) + Vector2.RIGHT
	if hand_override:
		draw_centered(canvas, hand_override, palm, true, tint)
	else:
		draw_hand(canvas, skin, {}, palm, true, tint)
	_layer(canvas, weapon.path, palm - palm_offset(weapon), true, tint)


static func _body_layers(look: Dictionary, armor_frame: int) -> Array[String]:
	var prefix := "m" if look.gender == 0 else "f"
	var layers: Array[String] = ["Armor/%s/%d" % [look.armor, armor_frame],
		"Characters/head/%s%d" % [prefix, look.skin], "Characters/eye/%d" % look.eye]
	var helmet: String = look.get("helmet", "")
	if not helmet.is_empty():
		layers.append("Helmet/" + helmet)
	elif look.hair > 0:
		layers.append("Characters/hair/%s/%s%d" % [COLORS[look.color], prefix, look.hair])
	return layers


static func draw_body(canvas: CanvasItem, look: Dictionary, step: int, moving: bool, tint := Color.WHITE, lean := Vector2.ZERO) -> void:
	var layers := _body_layers(look, step + (5 if moving else 1))
	var head := BODY + Vector2(0, body_bob(step, moving)) + lean
	for i in layers.size():
		_layer(canvas, layers[i], BODY if i == 0 else head, false, tint)


static func body_mask(look: Dictionary, step: int) -> ImageTexture:
	var layers := _body_layers(look, step + 5)
	var mask := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	var white := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	white.fill(Color.WHITE)
	for i in layers.size():
		var art := Game.texture(ROOT + layers[i] + ".png")
		if art:
			var offset := Vector2i.ZERO if i == 0 else Vector2i(0, body_bob(step, true))
			mask.blit_rect_mask(white, art.get_image(), Rect2i(0, 0, 32, 32), offset)
	return ImageTexture.create_from_image(mask)


static func preview_weapon_center(weapon: Dictionary, offhand := false) -> Vector2:
	var outset := 0.0 if offhand else FieldWeapon.PRIMARY_GRIP_OUTSET
	var family: String = weapon.get("family", "")
	if family == "crossbow":
		return Vector2(74 - outset, 68)
	var center := Vector2(70, 73)
	if family == "two_bow":
		center = Vector2(69, 70)
	elif int(weapon.get("equip_type", 0)) == 2:
		center.y -= 7
	if family in ["one_axe", "one_blunt"]:
		center.y -= 2
	elif family == "two_sword":
		center.y -= 3
	return center + FieldWeapon.grip_offset(weapon) - Vector2(outset, weapon.get("y", 0))
