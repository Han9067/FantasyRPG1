extends RefCounted

# 망자의 일격. Keep the chosen direction even if the threat target changes.
const Visuals := preload("res://scripts/field_death_strike_fx.gd")
const SOUND := preload("res://assets/audio/death_strike.wav")
const FIRST_DELAY := 4.0
const TRIGGER := 150.0
const COOLDOWN := 12.0
const DAMAGE := 1.0

var ready_at := INF
var started := -1.0
var origin := Vector2.ZERO
var direction := Vector2.ZERO
var released := false
var fx: Visuals
var sound: AudioStreamPlayer


func active() -> bool:
	return started >= 0.0


func try_skill(field: Control, actor: Dictionary, gap: float) -> bool:
	if active() or gap > TRIGGER or field.clock < ready_at or field.clock < actor.notice_until:
		return false
	if actor.humanoid.duration > 0 or actor.get("status", {}).get("type") == "기절":
		return false
	if not field.threat.alive(field.Threat.current(actor)):
		return false
	origin = actor.at
	direction = origin.direction_to(field.commit_aim(actor))
	if direction.is_zero_approx():
		direction = Vector2(actor.humanoid.facing, 0)
	started = field.clock
	ready_at = started + COOLDOWN
	released = false
	actor.route.clear()
	actor.repath_at = 0.0
	actor.humanoid.facing = -1 if direction.x < 0 else 1
	actor.humanoid.walking = false
	actor.humanoid.motion = 0.0
	fx = Visuals.new()
	if not sound:
		sound = AudioStreamPlayer.new()
		sound.stream = SOUND
		field.add_child(sound)
	sound.play()
	return true


func contains(feet: Vector2) -> bool:
	var offset := feet - origin
	# Include both edges and the outer rim despite float32 position rounding.
	return offset.length() <= Visuals.REACH + 0.0001 and offset.dot(direction) >= cos(Visuals.HALF_ANGLE) * offset.length() - 0.0001


func cancel(field: Control, actor: Dictionary) -> void:
	if sound:
		sound.stop()
		sound.queue_free()
		sound = null
	field.release_aim(actor)
	started = -1.0
	fx = null


func _strike(field: Control, actor: Dictionary) -> void:
	for ally: Dictionary in field.allied_units():
		if ally.hp <= 0 or not contains(ally.at) or not field._clear_line(origin, ally.at):
			continue
		var before: int = ally.hp
		field._hit_companion(ally, actor.combat, DAMAGE)
		if ally.hp < before:
			fx.hit(ally.at)
	var feet: Vector2 = field.position_on_map
	if contains(feet) and field._clear_line(origin, feet) and field._take_monster_hit(actor.combat, DAMAGE):
		fx.hit(feet)


func advance(field: Control, actor: Dictionary) -> void:
	if not active():
		return
	var age: float = field.clock - started
	if not released:
		if actor.get("status", {}).get("type") == "기절":
			cancel(field, actor)
			return
		if age + 0.000001 < Visuals.CONTACT:
			return
		released = true
		_strike(field, actor)
		if field.closed:
			return
	var since := age - Visuals.CONTACT
	if since >= 0.0 and since < 0.2:
		var intensity := 5.0 * (1.0 - smoothstep(0, 0.2, since))
		field.world_view.position += (Vector2(cos(since * 72) * actor.humanoid.facing, sin(since * 62)) * intensity).round()
	if age + 0.000001 >= Visuals.DURATION:
		field.release_aim(actor)
		started = -1.0
		fx = null


func draw_ground(canvas: Node2D, _actor: Dictionary, now: float) -> void:
	if active():
		fx.draw_warning(canvas, origin, direction, now - started)


func draw_body(canvas: Node2D, actor: Dictionary, now: float, tint: Color) -> void:
	fx.draw_body(canvas, actor, direction, now - started, tint)


func draw_front(canvas: Node2D, now: float) -> void:
	if active():
		fx.draw_slash(canvas, origin, direction, now - started)
