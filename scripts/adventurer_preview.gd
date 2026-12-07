extends Control

const ROOT := "resource/Sprites/"
const COLORS := ["black", "dark brown", "light brown", "dark gold", "gold", "light gold"]
const COLOR_NAMES := ["검정", "진한 갈색", "밝은 갈색", "진한 금색", "금색", "밝은 금색"]
const BODY := Vector2(64, 48)
const FEET := BODY + Vector2(16, 32)
# Across the head and armor sets, the merged opaque bounds are (9, 10 + bob) to (25, 32).
const FACE_TORSO_CENTER := BODY + Vector2(17, 21)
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
	draw_resting_equipment(self, appearance, frame, walking)
	draw_body(self, appearance, frame, walking)


static func body_bob(step: int, moving: bool) -> int:
	return [0, 1, 0, -1][step] if moving else [0, 1, 2, 1][step]


static func draw_resting_equipment(canvas: CanvasItem, look: Dictionary, step: int, moving: bool) -> void:
	var weapon: Dictionary = look.weapon
	if not weapon.is_empty():
		var swing := int([0, 1, 1, 0][step]) if moving else 0
		_layer(canvas, weapon.path, preview_weapon_center(weapon) + Vector2(0, body_bob(step, moving) + swing), true)


static func draw_body(canvas: CanvasItem, look: Dictionary, step: int, moving: bool) -> void:
	var armor_frame := step + (5 if moving else 1)
	var head := BODY + Vector2(0, body_bob(step, moving))
	var prefix := "m" if look.gender == 0 else "f"
	_layer(canvas, "Armor/%s/%d" % [look.armor, armor_frame], BODY)
	_layer(canvas, "Characters/head/%s%d" % [prefix, look.skin], head)
	_layer(canvas, "Characters/eye/%d" % look.eye, head)
	if look.hair > 0:
		_layer(canvas, "Characters/hair/%s/%s%d" % [COLORS[look.color], prefix, look.hair], head)


static func preview_weapon_center(weapon: Dictionary) -> Vector2:
	var family: String = weapon.get("family", "")
	if family == "crossbow":
		return Vector2(74, 68)
	var center := Vector2(70, 73)
	if family == "bow":
		center = Vector2(69, 70)
	elif int(weapon.get("equip_type", 0)) == 2:
		center.y -= 7
	if family in ["one_axe", "one_blunt"]:
		center.y -= 2
	elif family == "two_sword":
		center.y -= 3
	return center - Vector2(0, weapon.get("y", 0))
