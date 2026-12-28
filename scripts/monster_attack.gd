extends RefCounted

const FieldWeapon := preload("res://scripts/field_weapon.gd")
const SPIDER_STATUS_CHANCE := 30
# Allow a short escape window before the next 0.8 s attack.
const SPIDER_STUN := 0.68
const WAVE := preload("res://resource/Sprites/VFX/monster/slime_wave.png")
const CLAWS := preload("res://resource/Sprites/VFX/monster/wolf_claws.png")
const IMPACT_OFFSET := Vector2(2, 3)
const REACH := 36.0
const CONTACT := 0.10
const PEAK := 4.0 / 60.0
const RELEASE := 8.0 / 60.0
const RETURNED := 14.0 / 60.0
const END := 18.0 / 60.0

var started: float
var direction: Vector2
var center: Vector2
var texture: Texture2D
var resolved := false
var status := ""
# Hostile strikes remember the party slot without a circular focus reference.
var victim_key := "player"
# A tamed attacker targets an enemy.
var target: Dictionary


func _init(actor: Dictionary, feet: Vector2, point: Vector2, now: float, victim: Dictionary = {}) -> void:
	started = now
	target = victim
	center = point
	var origin: Vector2 = actor.at
	direction = origin.direction_to(feet)
	if actor.has("animal") and absf(direction.x) > 0.001:
		actor.animal.facing = 1 if direction.x > 0 else -1
	if direction == Vector2.ZERO:
		direction = Vector2(actor.animal.facing, 0) if actor.has("animal") else Vector2.LEFT
	match actor.kind:
		"slime", "slime_king", "giant_spider":
			texture = WAVE
		"armored_spider":
			texture = WAVE
			status = "기절"
		"blade_spider":
			texture = FieldWeapon.SLASH_FRAMES[0]
			status = "출혈"
		"wolf", "gray_wolf":
			texture = CLAWS


func roll_status() -> String:
	if not status.is_empty() and randi_range(1, 100) <= SPIDER_STATUS_CHANCE:
		return status
	return ""


# Draw only. Never move the actor, its collision box, or its nameplate.
static func offset(actor: Dictionary, now: float, scale_factor: float) -> Vector2:
	if not actor.has("strike"):
		return Vector2.ZERO
	var elapsed: float = now - actor.strike.started
	var aim: Vector2 = actor.strike.direction
	var push := smoothstep(0.0, PEAK, elapsed) - smoothstep(RELEASE, RETURNED, elapsed)
	return (aim * 3.0 * scale_factor * push).round()


func frame(now: float) -> int:
	var tick := floori((now - started) * 60.0 + 0.00001) - 4
	if not texture or tick < 0 or tick >= 14:
		return -1
	if texture == FieldWeapon.SLASH_FRAMES[0]:
		return mini(2, tick / 4)
	return mini(5, (tick + 2) / 3 if texture == CLAWS else tick / 2)


func draw(canvas: Node2D, now: float, scale_factor: float) -> void:
	var index := frame(now)
	if index < 0:
		return
	if texture == FieldWeapon.SLASH_FRAMES[0]:
		# The crescent faces left in the source art. Keep its edge on the victim.
		var slash := FieldWeapon.SLASH_FRAMES[index]
		var pivot := center - direction * 17.0 * scale_factor
		var flip_y := -1.0 if direction.x > 0 else 1.0
		canvas.draw_set_transform(pivot.round(), (-direction).angle(), Vector2(1, flip_y) * scale_factor)
		canvas.draw_texture(slash, -slash.get_size() / 2)
		canvas.draw_set_transform(Vector2.ZERO)
		return
	var mirror := -1 if texture == CLAWS else 1
	canvas.draw_set_transform(center.round() + IMPACT_OFFSET, 0.0, Vector2(mirror, 1) * scale_factor)
	canvas.draw_texture_rect_region(texture, Rect2(-24, -24, 48, 48), Rect2(48 * index, 0, 48, 48))
	canvas.draw_set_transform(Vector2.ZERO)
