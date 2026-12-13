extends RefCounted

const Weapon := preload("res://scripts/field_weapon.gd")
const Preview := preload("res://scripts/adventurer_preview.gd")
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
const HOBGOBLIN_HAND := preload("res://resource/Sprites/Monster/Hobgoblin/Hand.png")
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
const ATTACK_DISTANCE := 28.0 * Weapon.SCALE
const STOP_DISTANCE := 24.0 * Weapon.SCALE
const EXTRA_REACH := 9.0 # Native pixels at full extension.
const WEAPONS := ["axe", "mace"]
const DEFAULT_SPRITES := {
	"footman_longsword_new": {"path": "Weapons/two_sword/FootmanLongsword", "y": 10, "equip_type": 1},
	"axe": {"path": "Weapons/one_axe/HandAxe", "y": 4, "equip_type": 0},
	"mace": {"path": "Weapons/one_blunt/WoodenClub", "y": 5, "equip_type": 0},
}
var frames: Array[Texture2D] = FRAMES
var hand: Texture2D = HAND
var weapon: String
var walking := false
var motion := 0.0
var facing := -1
var aim := Vector2.LEFT
var elapsed := 0.0
var duration := 0.0
var cooldown := 0.0
var landed := false


func _init(kind: String, equipped := "") -> void:
	if kind == "hobgoblin":
		frames = HOBGOBLIN_FRAMES
		hand = HOBGOBLIN_HAND
		weapon = Game.data.monsters[kind].defaultWeapon
	else:
		weapon = equipped if equipped in WEAPONS else WEAPONS.pick_random()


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


func sprite() -> Dictionary:
	return Game.weapon_sprites.get(weapon, DEFAULT_SPRITES[weapon])


func center(feet: Vector2) -> Vector2:
	return feet + Vector2(0, (Preview.body_bob(int(motion), walking) - 9) * Weapon.SCALE)


func stop_attack() -> void:
	duration = 0
	elapsed = 0


# Target geometry is passed in world coordinates for both wild and tamed goblins.
func advance(before: Vector2, feet: Vector2, target: Rect2, can_start: bool, delta: float) -> bool:
	var previous_center := center(before)
	var moving := not before.is_equal_approx(feet)
	if moving != walking:
		motion = 0.0
		walking = moving
	else:
		motion = fmod(motion + delta * (12 if moving else 6), 4.0)
	cooldown = maxf(0, cooldown - delta)
	if duration <= 0:
		var look := target.get_center() - center(feet) if target.has_area() else feet - before
		if look.length_squared() > 0.01:
			aim = look.normalized()
			if absf(look.x) >= 0.5:
				facing = 1 if look.x > 0 else -1
		if not can_start or cooldown > 0 or not target.has_area():
			return false
		cooldown = maxf(0.001, Game.data.items[weapon].get("attackInterval", 0.42))
		duration = minf(0.6, cooldown)
		elapsed = 0
		landed = false
	var previous := elapsed / duration
	elapsed = minf(duration, elapsed + delta)
	var phase := elapsed / duration
	var hit := false
	if not landed and target.has_area():
		var equipment := sprite()
		var art := Game.texture(Preview.ROOT + equipment.path + ".png")
		var length := Weapon.blade_length(art, equipment)
		var width := clampf(Weapon.visible_rect(art).size.x * 0.32, 1, 4)
		var bounds := target.grow(width * Weapon.SCALE)
		for pose in Weapon.sweep_poses(previous, phase, previous_center, center(feet), aim, facing, false, true, EXTRA_REACH):
			if Weapon.crosses_bounds(pose.origin, pose * (Vector2.UP * length), bounds):
				landed = true
				hit = true
				break
	if phase >= 1:
		stop_attack()
	return hit


func draw(canvas: CanvasItem, feet: Vector2, tint: Color, skill_pose := -1.0) -> void:
	var equipment := sprite()
	var art := Game.texture(Preview.ROOT + equipment.path + ".png")
	var phase := elapsed / duration if duration > 0 else skill_pose
	var reach := EXTRA_REACH if skill_pose < 0 else 0.0
	var pose := Weapon.pose(center(feet), aim, facing, phase, false, false, true, reach)
	var in_front := phase >= 0 and -pose.y.y > 0
	var basis := Transform2D(0, Vector2(-facing, 1) * Weapon.SCALE, 0, feet)
	for front: bool in [false, true]:
		if front:
			canvas.draw_set_transform_matrix(basis)
			canvas.draw_texture(body(), -body_anchor(), tint)
			if int(equipment.equip_type) == 0:
				var free := Preview.free_palm(true, int(motion), walking) - Preview.FEET
				Preview.draw_centered(canvas, hand, free, true, tint)
			canvas.draw_set_transform(Vector2.ZERO)
		if front == in_front:
			if phase >= 0:
				Weapon.draw_slash(canvas, center(feet), aim, facing, false, phase, Weapon.blade_length(art, equipment), reach)
			canvas.draw_set_transform_matrix(pose)
			canvas.draw_texture(art, Weapon.image_origin(art, equipment), tint)
			Preview.draw_centered(canvas, hand, Vector2.ZERO, false, tint)
			if int(equipment.equip_type) > 0:
				Preview.draw_centered(canvas, hand, Preview.support_offset(equipment), false, tint)
			canvas.draw_set_transform(Vector2.ZERO)
