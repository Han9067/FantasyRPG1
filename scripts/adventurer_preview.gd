extends Control

const ROOT := "resource/sprites/"
const COLORS := ["black", "dark brown", "light brown", "dark gold", "gold", "light gold"]
const COLOR_NAMES := ["검정", "진한 갈색", "밝은 갈색", "진한 금색", "금색", "밝은 금색"]
const BODY := Vector2(64, 48)
var appearance: Dictionary
var walking := false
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


func layer(path: String, at: Vector2, centered := false) -> void:
	var image := Game.texture(ROOT + path + ".png")
	if image:
		var offset := (image.get_size() / 2).floor() if centered else Vector2.ZERO
		draw_texture(image, at - offset)


func _draw() -> void:
	if appearance.is_empty():
		return
	# Center the character's feet and keep each source pixel on the pixel grid.
	var zoom := maxi(1, mini(6, floori(minf(size.x / 61, size.y / 68))))
	draw_set_transform((size / 2 - Vector2(80, 63) * zoom).round(), 0, Vector2.ONE * zoom)
	var bob := int([0, 1, 0, -1][frame] if walking else [0, 1, 2, 1][frame])
	var swing := int([0, 1, 1, 0][frame]) if walking else 0
	var head := BODY + Vector2(0, bob)
	var prefix := "m" if appearance.gender == 0 else "f"
	layer("Armor/%s/%d" % [appearance.armor, frame + (5 if walking else 1)], BODY)
	layer("Characters/head/%s%d" % [prefix, appearance.skin], head)
	layer("Characters/eye/%d" % appearance.eye, head)
	if appearance.hair > 0:
		layer("Characters/hair/%s/%s%d" % [COLORS[appearance.color], prefix, appearance.hair], head)
	var weapon: Dictionary = appearance.weapon
	var family: String = weapon.get("family", "")
	var spear := family in ["two_spear", "two_polearm"]
	var grip := Vector2(67, (66 if spear else 73) + bob + swing)
	var support := Vector2(79, 65 + bob - swing)
	var hand := "Characters/hand/%d" % (int(appearance.skin) + (10 if family == "two_sword" else 0))
	if not weapon.is_empty():
		grip.x += 6 if family == "crossbow" else 2
		if family in ["one_axe", "one_blunt"]:
			grip.y -= 2
		if family == "two_sword":
			grip.y -= 3
		if family.begins_with("two_"):
			support = grip + Vector2(-8, -4 if spear else -5)
		var center := grip
		if family == "bow":
			grip = Vector2(67, 69 + bob + swing)
			support = grip + Vector2(-4, -10)
			center = Vector2(69, 70 + bob + swing)
		elif family == "crossbow":
			center = Vector2(74, 68 + bob + swing)
		layer(weapon.path, center - Vector2(0, weapon.get("y", 0)), true)
	layer(hand, support)
	var primary := grip - Vector2(8, 8)
	if weapon.is_empty():
		primary.x = support.x
	layer(hand, primary)
