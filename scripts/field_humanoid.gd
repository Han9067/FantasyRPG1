extends RefCounted

const Weapon := preload("res://scripts/field_weapon.gd")
const Preview := preload("res://scripts/adventurer_preview.gd")
const BANDITS := ["bandit", "bandit_leader", "red_hood_bandit", "red_hood_bandit_leader"]
const BOW_RANGE := 280.0
const DRAW_TIME := 0.32
const BANDIT_HAND := preload("res://resource/Sprites/Characters/hand/1.png")
const SKELETONS := ["skeleton", "skeleton_elite", "skeleton_knight"]
const SKELETON_ROOT := "Monster/Skeleton/"
const SKELETON_HAND := preload("res://" + Preview.ROOT + SKELETON_ROOT + "Hand1.png")
const SKELETON_SWORD_HAND := preload("res://" + Preview.ROOT + SKELETON_ROOT + "Hand2.png")
const DEATH_KNIGHT_ROOT := "Monster/DeathKnight/"
const DEATH_KNIGHT_ART := "res://" + Preview.ROOT + DEATH_KNIGHT_ROOT
static var layered_frames := {}
const HAND := preload("res://resource/Sprites/Monster/Goblin/Hand.png")
const FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/Goblin/1.png"),
	preload("res://resource/Sprites/Monster/Goblin/2.png"),
	preload("res://resource/Sprites/Monster/Goblin/3.png"),
	preload("res://resource/Sprites/Monster/Goblin/4.png"),
	preload("res://resource/Sprites/Monster/Goblin/5.png"),
	preload("res://resource/Sprites/Monster/Goblin/6.png"),
	preload("res://resource/Sprites/Monster/Goblin/7.png"),
	preload("res://resource/Sprites/Monster/Goblin/8.png"),
]
const HOBGOBLIN_HAND := preload("res://resource/Sprites/Monster/Hobgoblin/Hand1.png")
const HOBGOBLIN_SWORD_HAND := preload("res://resource/Sprites/Monster/Hobgoblin/Hand2.png")
const HOBGOBLIN_FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/Hobgoblin/1.png"),
	preload("res://resource/Sprites/Monster/Hobgoblin/2.png"),
	preload("res://resource/Sprites/Monster/Hobgoblin/3.png"),
	preload("res://resource/Sprites/Monster/Hobgoblin/4.png"),
	preload("res://resource/Sprites/Monster/Hobgoblin/5.png"),
	preload("res://resource/Sprites/Monster/Hobgoblin/6.png"),
	preload("res://resource/Sprites/Monster/Hobgoblin/7.png"),
	preload("res://resource/Sprites/Monster/Hobgoblin/8.png"),
]
const ORC_ROOT := "res://resource/Sprites/Monster/Orc/"
const ORC_FRAMES: Array[Texture2D] = [
	preload(ORC_ROOT + "1.png"), preload(ORC_ROOT + "2.png"),
	preload(ORC_ROOT + "3.png"), preload(ORC_ROOT + "4.png"),
	preload(ORC_ROOT + "5.png"), preload(ORC_ROOT + "6.png"),
	preload(ORC_ROOT + "7.png"), preload(ORC_ROOT + "8.png"),
]
const ATTACK_DISTANCE := 28.0 * Weapon.SCALE
const STOP_DISTANCE := 24.0 * Weapon.SCALE
const DEFAULT_SPRITES := {
	"orc_greatsword": {"family":"two_sword", "path":"Weapons/two_sword/OrcGreatsword", "y":13, "equip_type":1},
	"skeleton_knight_greatsword": {"family":"two_sword", "path":"Weapons/two_sword/SkeletonKnightGreatsword", "y":12, "equip_type":1},
	"death_knight_longsword": {"family":"two_sword", "path":"Weapons/two_sword/DeathKnightLongsword", "y":11, "equip_type":1},
	"broadsword": {"family":"one_sword", "path":"Weapons/one_sword/Broadsword", "y":8, "equip_type":0},
	"bandit_sword": {"family":"one_sword", "path":"Weapons/one_sword/BanditSword", "y":8, "equip_type":0},
	"bandit_longsword": {"family":"two_sword", "path":"Weapons/two_sword/BanditLongsword", "y":10, "equip_type":1},
	"bow": {"family":"two_bow", "path":"Weapons/two_bow/Shortbow", "y":0, "equip_type":3},
	"footman_longsword_new": {"family": "two_sword", "path": "Weapons/two_sword/FootmanLongsword", "y": 10, "equip_type": 1},
	"axe": {"family": "one_axe", "path": "Weapons/one_axe/HandAxe", "y": 4, "equip_type": 0},
	"mace": {"path": "Weapons/one_blunt/WoodenClub", "y": 5, "equip_type": 0},
}
var is_orc := false
var ground_shadow: Texture2D
var frames: Array[Texture2D] = FRAMES
var hand: Texture2D = HAND
var sword_hand: Texture2D
var weapon: String
var offhand := ""
var look: Dictionary
var ranged := false
var aiming := false
var walking := false
var motion := 0.0
var facing := -1
var aim := Vector2.LEFT
var elapsed := 0.0
var duration := 0.0
var cooldown := 0.0
var committed := false
var landed := false
var contact := Vector2.INF
var swing: Weapon.Swing


func _init(kind: String, equipped := "") -> void:
	var definition: Dictionary = Game.data.monsters[kind]
	weapon = Game.choose_monster_weapon(kind, equipped)
	ranged = Game.data.items[weapon].kind == "bow"
	offhand = Game.monster_offhand(kind, weapon)
	if kind in BANDITS:
		hand = BANDIT_HAND
		look = {"gender":0, "skin":1, "eye":1, "hair":0, "armor":definition.armor}
		if definition.has("helmetPath"):
			look.helmetPath = definition.helmetPath
		else:
			look.helmet = definition.helmet
	elif kind in SKELETONS:
		hand = SKELETON_HAND
		sword_hand = SKELETON_SWORD_HAND
		look = {"armor":definition.armor, "head":SKELETON_ROOT + "Head"}
		if definition.has("helmet"):
			look.helmet = definition.helmet
	elif kind == "death_knight":
		hand = preload(DEATH_KNIGHT_ART + "Hand1.png")
		sword_hand = preload(DEATH_KNIGHT_ART + "Hand2.png")
		ground_shadow = preload(DEATH_KNIGHT_ART + "Shadow.png")
		# The jaw ends three source pixels above the standard skeleton's collar.
		look = {"armor":definition.armor, "head":DEATH_KNIGHT_ROOT + "Head", "head_y":3}
	elif kind == "orc":
		is_orc = true
		ground_shadow = preload(ORC_ROOT + "Shadow.png")
		frames = ORC_FRAMES
		hand = preload(ORC_ROOT + "Hand1.png")
		sword_hand = preload(ORC_ROOT + "Hand2.png")
	elif kind == "hobgoblin":
		frames = HOBGOBLIN_FRAMES
		hand = HOBGOBLIN_HAND
		sword_hand = HOBGOBLIN_SWORD_HAND
	if not look.is_empty():
		frames = _layered_frames(kind, look)


# One shared set of body textures per outfit. Equipment and hands move independently.
static func _layered_frames(kind: String, appearance: Dictionary) -> Array[Texture2D]:
	if not layered_frames.has(kind):
		var images: Array[Texture2D] = []
		for index in 8:
			var image := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
			var layers: Array[String]
			if appearance.has("head"):
				layers = ["Armor/%s/%d" % [appearance.armor, index + 1], appearance.head]
			else:
				layers = Preview._body_layers(appearance, index + 1)
				if appearance.has("helmetPath"):
					layers.append(appearance.helmetPath)
			for i in layers.size():
				var art := Game.texture(Preview.ROOT + layers[i] + ".png").get_image()
				var bob := 0 if i == 0 else Preview.body_bob(index % 4, index >= 4) + int(appearance.get("head_y", 0))
				image.blend_rect(art, Rect2i(Vector2i.ZERO, art.get_size()), Vector2i(0, bob))
			images.append(ImageTexture.create_from_image(image))
		layered_frames[kind] = images
	return layered_frames[kind]


func body() -> Texture2D:
	return frames[int(motion) + (4 if walking else 0)]


func body_anchor() -> Vector2:
	var size := body().get_size()
	return Vector2(size.x * 0.5, size.y)


func body_bounds(feet: Vector2) -> Rect2:
	var rect := Weapon.visible_rect(body())
	if facing > 0:
		rect.position.x = body().get_width() - rect.end.x
	return Rect2(feet + (rect.position - body_anchor()) * Weapon.SCALE, rect.size * Weapon.SCALE)


func head_top(feet: Vector2) -> float:
	var top := body_bounds(feet).position.y
	# Skeleton helmets are a separate visual layer, outside the body hitbox.
	if look.has("head") and look.has("helmet"):
		var helmet := Game.texture(Preview.ROOT + "Helmet/" + look.helmet + ".png")
		if helmet:
			var offset := Weapon.visible_rect(helmet).position.y + Preview.body_bob(int(motion), walking) - body_anchor().y
			top = minf(top, feet.y + offset * Weapon.SCALE)
	return top


func sprite() -> Dictionary:
	return Game.weapon_sprites.get(weapon, DEFAULT_SPRITES.get(weapon, {}))


func grip_hand(equipment: Dictionary) -> Texture2D:
	return sword_hand if sword_hand and equipment.get("family") == "two_sword" else hand


func _aim_origin(feet: Vector2) -> Vector2:
	var bob := Preview.body_bob(int(motion), walking)
	var height := 11 if is_orc else 10
	return feet.round() + (Vector2(0, bob - height) + Weapon.grip_offset(sprite())) * Weapon.SCALE


func center(feet: Vector2) -> Vector2:
	# Keep facing relative to the body. Move both the sword arc and hit sampling out to the wider palms.
	var outset := Vector2(2 * facing, 0) if is_orc else Vector2.ZERO
	return _aim_origin(feet) + outset * Weapon.SCALE


func stop_attack() -> void:
	aiming = false
	duration = 0
	elapsed = 0
	swing = null


# Target geometry is passed in world coordinates for both wild and tamed fighters.
func advance(before: Vector2, feet: Vector2, target: Rect2, can_start: bool, delta: float) -> bool:
	committed = false
	var previous_center := center(before)
	var moving := not before.is_equal_approx(feet)
	if moving != walking:
		motion = 0.0
		walking = moving
	else:
		motion = fmod(motion + delta * (12 if moving else 6), 4.0)
	cooldown = maxf(0, cooldown - delta)
	aiming = ranged and target.has_area()
	if duration <= 0:
		var direction := target.get_center() - _aim_origin(feet) if target.has_area() else feet - before
		if direction.length_squared() > 0.01:
			aim = direction.normalized()
			if absf(direction.x) >= 0.5:
				facing = 1 if direction.x > 0 else -1
		if not can_start or cooldown > 0 or not target.has_area():
			return false
		cooldown = maxf(0.001, Game.data.items[weapon].get("attackInterval", 0.42))
		duration = DRAW_TIME if ranged else Weapon.motion_duration(sprite(), cooldown)
		swing = Weapon.basic_swing(sprite(), duration)
		committed = true
		contact = Vector2.INF
		previous_center = center(feet)
		elapsed = 0
		landed = false
	var previous := elapsed / duration
	elapsed = minf(duration, elapsed + delta)
	var phase := elapsed / duration
	if ranged:
		# Lock aim during the draw. The field resolves damage on arrow contact.
		if phase < 1:
			return false
		stop_attack()
		aiming = true
		return true
	var hit := false
	if not landed and target.has_area():
		var equipment := sprite()
		var art := Game.texture(Preview.ROOT + equipment.path + ".png")
		var length := Weapon.blade_length(art, equipment)
		var width := clampf(Weapon.visible_rect(art).size.x * 0.32, 1, 4)
		var bounds := target.grow(width * Weapon.SCALE)
		for pose in Weapon.sweep_poses(previous, phase, previous_center, center(feet), aim, facing, false, true, 0.0, false, swing):
			contact = Weapon.bounds_entry(pose.origin, pose * (Vector2.UP * length), bounds)
			if contact.is_finite():
				landed = true
				hit = true
				break
	if phase >= 1:
		stop_attack()
	return hit


func _draw_body(canvas: CanvasItem, tint: Color, lean: Vector2) -> void:
	if look.has("head"):
		# Keep the helmet out of the cached body used for collision bounds.
		var head_at := lean + Vector2(0, Preview.body_bob(int(motion), walking)) - body_anchor()
		if lean == Vector2.ZERO:
			canvas.draw_texture(body(), -body_anchor(), tint)
		else:
			var frame := int(motion) + (5 if walking else 1)
			Preview._layer(canvas, "Armor/%s/%d" % [look.armor, frame], -body_anchor(), false, tint)
			Preview._layer(canvas, look.head, head_at + Vector2.DOWN * int(look.get("head_y", 0)), false, tint)
		if look.has("helmet"):
			Preview._layer(canvas, "Helmet/" + look.helmet, head_at, false, tint)
		return
	if lean == Vector2.ZERO:
		canvas.draw_texture(body(), -body_anchor(), tint)
		return
	# Move only the head above the collar.
	var size := body().get_size()
	var collar := 19 if is_orc else (14 if look.is_empty() else 22)
	var split := collar + Preview.body_bob(int(motion), walking)
	var lower := Rect2(0, split, size.x, size.y - split)
	var upper := Rect2(0, 0, size.x, split)
	canvas.draw_texture_rect_region(body(), Rect2(lower.position - body_anchor(), lower.size), lower, tint)
	canvas.draw_texture_rect_region(body(), Rect2(lean - body_anchor(), upper.size), upper, tint)


func draw_ground_shadow(canvas: CanvasItem, feet: Vector2) -> void:
	var size := ground_shadow.get_size() * Weapon.SCALE
	canvas.draw_texture_rect(ground_shadow, Rect2(feet.round() - Vector2(size.x / 2, size.y), size), false)


func draw_rest(canvas: CanvasItem, feet: Vector2, tint: Color, unarmed := false) -> void:
	var basis := Transform2D(0, Vector2(-facing, 1) * Weapon.SCALE, 0, feet)
	canvas.draw_set_transform_matrix(basis)
	_draw_body(canvas, tint, Vector2.ZERO)
	if is_orc and unarmed:
		# Native 32 x 32 frame: palm centers at (5, 21) and (26, 21).
		var y := Preview.body_bob(int(motion), walking) - 11
		Preview.draw_centered(canvas, hand, Vector2(-11, y), false, tint)
		Preview.draw_centered(canvas, hand, Vector2(10, y), true, tint)
		canvas.draw_set_transform(Vector2.ZERO)
		return
	canvas.draw_set_transform_matrix(basis.translated_local(-Preview.FEET))
	var equipped := {} if unarmed else sprite()
	var second := {} if unarmed else Preview.offhand_sprite(offhand)
	Preview.draw_resting_equipment(canvas, {"skin":1, "weapon":equipped}, second, int(motion), walking, tint, grip_hand(equipped))
	canvas.draw_set_transform(Vector2.ZERO)


func draw(canvas: CanvasItem, feet: Vector2, tint: Color, skill_pose := -1.0) -> void:
	if not look.is_empty() and duration == 0 and not aiming:
		draw_rest(canvas, feet, tint)
		return
	var equipment := sprite()
	var art := Game.texture(Preview.ROOT + equipment.path + ".png")
	var phase := elapsed / duration if duration > 0 else skill_pose
	var point := center(feet)
	var pose := Weapon.pose(point, aim, facing, phase, false, ranged, true, 0, false, swing)
	var in_front := ranged or (phase >= 0 and -pose.y.y > 0)
	var basis := Transform2D(0, Vector2(-facing, 1) * Weapon.SCALE, 0, feet)
	for front: bool in [false, true]:
		if front:
			canvas.draw_set_transform_matrix(basis)
			var lean := swing.lean(phase) if swing else Vector2.ZERO
			_draw_body(canvas, tint, lean)
			var shield := Preview.offhand_sprite(offhand)
			if not shield.is_empty():
				canvas.draw_set_transform_matrix(basis.translated_local(-Preview.FEET))
				Preview.draw_shield(canvas, 1, shield, int(motion), walking, tint, hand)
			elif int(equipment.equip_type) == 0:
				var free := Preview.free_palm(true, int(motion), walking) - Preview.FEET
				Preview.draw_centered(canvas, hand, free, true, tint)
			canvas.draw_set_transform(Vector2.ZERO)
		if front == in_front:
			if phase >= 0 and not ranged:
				Weapon.draw_trail(canvas, pose, point, aim, facing, false, phase, Weapon.blade_length(art, equipment), false, swing)
			canvas.draw_set_transform_matrix(pose)
			var rect := Weapon.held_rect(art, equipment)
			rect.position += Preview.weapon_art_offset(equipment)
			canvas.draw_texture_rect(art, rect, false, tint)
			var palm := Preview.field_palm(art, equipment)
			var grip := grip_hand(equipment)
			Preview.draw_centered(canvas, grip, palm, false, tint)
			if int(equipment.equip_type) > 0:
				var draw_back := Vector2.RIGHT * roundf(maxf(phase, 0) * 3.0) if ranged else Vector2.ZERO
				Preview.draw_centered(canvas, grip, palm + Preview.support_offset(equipment) + draw_back, false, tint)
			canvas.draw_set_transform(Vector2.ZERO)
