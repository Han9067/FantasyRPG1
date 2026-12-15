extends RefCounted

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
# Only a tamed attacker needs to remember which enemy it started attacking.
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
		"slime", "slime_king":
			texture = WAVE
		"wolf", "gray_wolf":
			texture = CLAWS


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
	return mini(5, (tick + 2) / 3 if texture == CLAWS else tick / 2)


func draw(canvas: Node2D, now: float, scale_factor: float) -> void:
	var index := frame(now)
	if index < 0:
		return
	var mirror := -1 if texture == CLAWS else 1
	canvas.draw_set_transform(center.round() + IMPACT_OFFSET, 0.0, Vector2(mirror, 1) * scale_factor)
	canvas.draw_texture_rect_region(texture, Rect2(-24, -24, 48, 48), Rect2(48 * index, 0, 48, 48))
	canvas.draw_set_transform(Vector2.ZERO)
