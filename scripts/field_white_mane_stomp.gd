extends RefCounted

const GROUND := preload("res://resource/Sprites/VFX/monster/white_mane_stomp.png")
const DEBRIS := preload("res://resource/Sprites/VFX/monster/white_mane_debris.png")
const STARS := preload("res://resource/Sprites/VFX/monster/white_mane_stun.png")
const TRIGGER := 120.0
const RADIUS := 142.0
const COOLDOWN := 12.0
const DAMAGE := 1.2
const WINDUP := 1.3
const INTERVAL := 1.09
const REPEAT_WINDUP := 0.84
const STUN := 0.68
const HOP := 0.36
const HEIGHT := 18.0
const SETTLE := 0.22
const FADE := 1.16

var center: Vector2
var landings: Array[float] = []
var resolved := 0


func _init(actor: Dictionary, now: float) -> void:
	# Keep the warning under the forefeet. Lock the count and position before the first tell.
	center = actor.at.round() + Vector2(24 * actor.animal.facing, -15)
	landings.append(now + WINDUP)
	if actor.hp <= Game.data.monsters.redmane_boar.max * 0.4:
		landings.append(landings[0] + INTERVAL)


func advance(field: Control, actor: Dictionary, delta: float) -> void:
	actor.animal.advance(Vector2.ZERO, delta)
	for when in landings:
		var age: float = field.clock - when
		if age >= -HOP and age < SETTLE:
			actor.animal.phase = 0.0
		if age >= 0 and age < 0.238:
			var amplitude := 6.0 * pow(1.0 - age / 0.238, 2)
			field.world_view.position += (Vector2(sin(age * 129), cos(age * 101)) * amplitude).round()


func offset(now: float) -> Vector2:
	for when in landings:
		var age := now - when
		if age >= -HOP and age < 0:
			var t := 1.0 + age / HOP
			return Vector2.UP * roundf(4.0 * HEIGHT * t * (1.0 - t))
		if age >= 0 and age < SETTLE:
			var t := age / SETTLE
			return Vector2.DOWN * roundf(3.0 * sin(TAU * t) * (1.0 - t))
	return Vector2.ZERO


func draw_ground(canvas: Node2D, now: float) -> void:
	for i in landings.size():
		var age := now - landings[i]
		var windup := WINDUP if i == 0 else REPEAT_WINDUP
		if age >= 0 and age < FADE:
			var fade := 1.0 - smoothstep(0.65, FADE, age)
			_frame(canvas, GROUND, center, mini(23, int(age * 36)), fade)
		if age <= -windup or age >= 0.085:
			continue
		var fill := minf(1, 1.0 + age / windup)
		var opacity := smoothstep(-windup, -windup + 0.09, age) * (1 - smoothstep(0, 0.085, age))
		canvas.draw_circle(center, RADIUS, Color("87161c", 0.33 * opacity))
		canvas.draw_circle(center, RADIUS * fill, Color("fb362b", 0.44 * opacity))
		canvas.draw_arc(center, RADIUS * fill, 0, TAU, 96, Color("ffb499", 0.87 * opacity), 2)
		canvas.draw_arc(center, RADIUS, 0, TAU, 96, Color("751515", 0.8 * opacity), 6)
		canvas.draw_arc(center, RADIUS, 0, TAU, 96, Color("ff7059", opacity), 2)


func draw_front(canvas: Node2D, now: float) -> void:
	for when in landings:
		var age := now - when
		if age >= 0 and age * 36 < 24:
			_frame(canvas, DEBRIS, center, int(age * 36))


static func draw_stun(canvas: Node2D, feet: Vector2, remaining: float) -> void:
	if remaining > 0:
		var frame := posmod(floori((STUN - remaining) * 18 * 18 / TAU), 18)
		_frame(canvas, STARS, feet + Vector2.UP * 75, frame, minf(1, remaining * 6))


static func _frame(canvas: Node2D, atlas: Texture2D, at: Vector2, index: int, opacity := 1.0) -> void:
	# All three sheets use six square frames per row at native sprite resolution.
	var cell := Vector2.ONE * (atlas.get_width() / 6.0)
	var src := Rect2(Vector2(index % 6, floori(index / 6.0)) * cell, cell)
	canvas.draw_texture_rect_region(atlas, Rect2(at.round() - cell, cell * 2), src, Color(1, 1, 1, opacity))
