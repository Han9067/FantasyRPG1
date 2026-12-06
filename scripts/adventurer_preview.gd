extends Control

const ROOT := "resource/Sprites/"
const COLORS := ["black", "dark brown", "light brown", "dark gold", "gold", "light gold"]
const COLOR_NAMES := ["검정", "진한 갈색", "밝은 갈색", "진한 금색", "금색", "밝은 금색"]
const BODY := Vector2(64, 48)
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
	var origin := (size / 2 - Vector2(80, 63) * zoom).round()
	var pose_transform := Transform2D(0, Vector2.ONE * zoom, 0, origin)
	draw_pose(self, appearance, frame, walking, pose_transform)


static func draw_pose(canvas: CanvasItem, look: Dictionary, step: int, moving: bool,
		pose_transform: Transform2D, cursor := Vector2.INF) -> void:
	canvas.draw_set_transform_matrix(pose_transform)
	var bob := int([0, 1, 0, -1][step] if moving else [0, 1, 2, 1][step])
	var swing := int([0, 1, 1, 0][step]) if moving else 0
	var head := BODY + Vector2(0, bob)
	var prefix := "m" if look.gender == 0 else "f"
	_layer(canvas, "Armor/%s/%d" % [look.armor, step + (5 if moving else 1)], BODY)
	_layer(canvas, "Characters/head/%s%d" % [prefix, look.skin], head)
	_layer(canvas, "Characters/eye/%d" % look.eye, head)
	if look.hair > 0:
		_layer(canvas, "Characters/hair/%s/%s%d" % [COLORS[look.color], prefix, look.hair], head)
	var weapon: Dictionary = look.weapon
	var family: String = weapon.get("family", "")
	var pose := hand_pose(weapon, bob, swing)
	var hand := "Characters/hand/%d" % (int(look.skin) + (10 if family == "two_sword" else 0))
	var grip_transform := pose_transform
	if not weapon.is_empty():
		if cursor.is_finite():
			var pivot: Vector2 = pose.primary
			var direction := pose_transform.affine_inverse() * cursor - pivot
			var forward := Vector2.LEFT if family in ["bow", "crossbow"] else Vector2.UP
			if not direction.is_zero_approx():
				var angle := forward.angle_to(direction)
				grip_transform = pose_transform.translated_local(pivot).rotated_local(angle).translated_local(-pivot)
		canvas.draw_set_transform_matrix(grip_transform)
		_layer(canvas, weapon.path, pose.weapon_center, true)
	# Only hands that hold the weapon follow its rotation.
	if int(weapon.get("equip_type", 0)) == 0:
		canvas.draw_set_transform_matrix(pose_transform)
	_layer(canvas, hand, pose.support - Vector2(8, 8))
	canvas.draw_set_transform_matrix(grip_transform)
	_layer(canvas, hand, pose.primary - Vector2(8, 8))
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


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
