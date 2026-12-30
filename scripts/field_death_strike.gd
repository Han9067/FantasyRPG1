extends RefCounted

# Both sword skills share one committed cast, but recharge independently.
const Visuals := preload("res://scripts/field_death_strike_fx.gd")
const Flurry := preload("res://scripts/field_death_flurry_fx.gd")
const SOUND := preload("res://assets/audio/death_strike.wav")
const FIRST_DELAY := 4.0
const TRIGGER := 150.0
const COOLDOWN := 12.0
const DAMAGE := 1.0
const FLURRY_DELAY := 10.0
const FLURRY_TRIGGER := 180.0
const FLURRY_COOLDOWN := 24.0
const FLURRY_DAMAGE := 0.20
const CAST_SPACING := 5.0

var ready_at := INF
var flurry_ready_at := INF
var started := -1.0
var origin := Vector2.ZERO
var direction := Vector2.ZERO
var released := false
var cuts := 0
var fx: Visuals
var flurry: Flurry
var sound: AudioStreamPlayer


func engage(now: float) -> void:
	ready_at = now + FIRST_DELAY
	flurry_ready_at = now + FLURRY_DELAY


func active() -> bool:
	return started >= 0.0


func try_skill(field: Control, actor: Dictionary, gap: float) -> bool:
	if active() or field.clock < actor.notice_until:
		return false
	var use_flurry: bool = field.clock >= flurry_ready_at and gap <= FLURRY_TRIGGER
	if not use_flurry and (gap > TRIGGER or field.clock < ready_at):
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
	released = false
	cuts = 0
	actor.route.clear()
	actor.repath_at = 0.0
	actor.humanoid.facing = -1 if direction.x < 0 else 1
	actor.humanoid.walking = false
	actor.humanoid.motion = 0.0
	if use_flurry:
		flurry_ready_at = started + FLURRY_COOLDOWN
		ready_at = maxf(ready_at, started + CAST_SPACING)
		flurry = Flurry.new()
		return true
	ready_at = started + COOLDOWN
	flurry_ready_at = maxf(flurry_ready_at, started + CAST_SPACING)
	fx = Visuals.new()
	if not sound:
		sound = AudioStreamPlayer.new()
		sound.stream = SOUND
		field.add_child(sound)
	sound.play()
	return true


func contains(feet: Vector2) -> bool:
	var offset := feet - origin
	if flurry:
		return offset.length_squared() <= Flurry.REACH * Flurry.REACH
	# Include both edges and the outer rim despite float32 position rounding.
	return offset.length() <= Visuals.REACH + 0.0001 and offset.dot(direction) >= cos(Visuals.HALF_ANGLE) * offset.length() - 0.0001


func cancel(field: Control, actor: Dictionary) -> void:
	if sound:
		sound.stop()
		sound.queue_free()
		sound = null
	_finish(field, actor)


func _finish(field: Control, actor: Dictionary) -> void:
	field.release_aim(actor)
	started = -1.0
	fx = null
	flurry = null


func _impact(feet: Vector2, age: float) -> void:
	if flurry:
		flurry.hit(feet, age)
	else:
		fx.hit(feet)


func _strike(field: Control, actor: Dictionary, age: float) -> void:
	var fraction := FLURRY_DAMAGE if flurry else DAMAGE
	for ally: Dictionary in field.allied_units():
		if ally.hp <= 0 or not contains(ally.at) or not field._clear_line(origin, ally.at):
			continue
		var before: int = ally.hp
		field._hit_companion(ally, actor.combat, fraction)
		if ally.hp < before:
			_impact(ally.at, age)
	var feet: Vector2 = field.position_on_map
	if contains(feet) and field._clear_line(origin, feet) and field._take_monster_hit(actor.combat, fraction) and not field.closed:
		_impact(feet, age)


func advance(field: Control, actor: Dictionary) -> void:
	if not active():
		return
	var age: float = field.clock - started
	if not released and actor.get("status", {}).get("type") == "기절":
		cancel(field, actor)
		return
	# Only the timed cuts deal damage. Drawing the opening swing never hits.
	var first := Flurry.CONTACT if flurry else Visuals.CONTACT
	while not released and age + 0.000001 >= first + cuts * Flurry.INTERVAL:
		_strike(field, actor, first + cuts * Flurry.INTERVAL)
		if field.closed:
			return
		cuts += 1
		released = not flurry or cuts >= Flurry.COUNT
	var since := age - first - (cuts - 1) * Flurry.INTERVAL
	if flurry and cuts > 0 and since < 0.088:
		var pulse := since / Flurry.INTERVAL
		var kick := (4.0 if released else 2.2) * (1.0 - smoothstep(0.0, 0.55, pulse))
		field.world_view.position += (Vector2(cos(pulse * 9 + cuts - 1), sin(pulse * 11)) * kick).round()
	elif not flurry and cuts > 0 and since < 0.2:
		var intensity := 5.0 * (1.0 - smoothstep(0, 0.2, since))
		field.world_view.position += (Vector2(cos(since * 72) * actor.humanoid.facing, sin(since * 62)) * intensity).round()
	if age + 0.000001 >= (Flurry.DURATION if flurry else Visuals.DURATION):
		_finish(field, actor)


func draw_ground(canvas: Node2D, _actor: Dictionary, now: float) -> void:
	if flurry:
		flurry.draw_warning(canvas, origin, now - started)
	elif fx:
		fx.draw_warning(canvas, origin, direction, now - started)


func draw_body(canvas: Node2D, actor: Dictionary, now: float, tint: Color) -> void:
	if flurry:
		flurry.draw_body(canvas, actor, direction, now - started, tint)
	elif fx:
		fx.draw_body(canvas, actor, direction, now - started, tint)


func draw_front(canvas: Node2D, now: float) -> void:
	if flurry:
		flurry.draw_slash(canvas, origin, direction, now - started)
	elif fx:
		fx.draw_slash(canvas, origin, direction, now - started)
