extends RefCounted

# Each skill locks its own telegraphs and recharges from cast start.
const Visuals := preload("res://scripts/field_death_strike_fx.gd")
const Flurry := preload("res://scripts/field_death_flurry_fx.gd")
const Leap := preload("res://scripts/field_death_leap_fx.gd")
const Lightning := preload("res://scripts/field_black_lightning.gd")
const SOUND := preload("res://assets/audio/death_strike.wav")
const FIRST_DELAY := 4.0
const TRIGGER := 150.0
const COOLDOWN := 12.0
const DAMAGE := 1.0
const FLURRY_DELAY := 10.0
const FLURRY_TRIGGER := 180.0
const FLURRY_COOLDOWN := 24.0
const FLURRY_DAMAGE := 0.20
const LEAP_DELAY := 6.0
const LEAP_MIN := 220.0
const LEAP_MAX := 480.0
const LEAP_COOLDOWN := 18.0
const LEAP_DAMAGE := 1.15
const LIGHTNING_DELAY := 15.0
const LIGHTNING_COOLDOWN := 22.0
const CAST_SPACING := 5.0

# Hold the three large textures only for the lifetime of this knight.
# Casts use load() on the same paths so they reuse Godot's resource cache.
# This moves decoding out of combat without pinning them in Game._textures.
var _atlases: Array[Texture2D] = [load(Flurry.ATLAS), load(Leap.ATLAS), load(Lightning.Effect.ATLAS)]
var ready_at := INF
var flurry_ready_at := INF
var leap_ready_at := INF
var lightning_ready_at := INF
var started := -1.0
var origin := Vector2.ZERO
var direction := Vector2.ZERO
var released := false
var cuts := 0
var fx: Visuals
var flurry: Flurry
var leap: Leap
var lightning: Lightning
# The floor stays lit after the knight can act again. It never deals damage.
var _embers: Leap
var _embers_start := -1.0
var sound: AudioStreamPlayer


func engage(now: float) -> void:
	ready_at = now + FIRST_DELAY
	flurry_ready_at = now + FLURRY_DELAY
	leap_ready_at = now + LEAP_DELAY
	lightning_ready_at = now + LIGHTNING_DELAY


func active() -> bool:
	return started >= 0.0


func airborne(now: float) -> bool:
	return leap != null and leap.airborne(now - started)


# Set the feet slightly behind the impact so the sword lands in the circle.
# Try the opposite stance or a shorter offset near walls and braziers. Every
# point along the jump must be walkable in case a stun interrupts it.
func _landing(field: Control, from: Vector2, target: Vector2) -> Vector2:
	var facing := -1.0 if target.x < from.x else 1.0
	for scale: float in [1.0, 0.6, 0.25]:
		for side: float in [facing, -facing]:
			var feet: Vector2 = field._clamp_position(target - Vector2(57 * side, 12) * scale)
			if field._open_segment(from, feet) and field._open_segment(feet, target):
				return feet
	return Vector2.INF


func try_skill(field: Control, actor: Dictionary, gap: float) -> bool:
	if active() or field.clock < actor.notice_until:
		return false
	var use_lightning: bool = field.clock >= lightning_ready_at and gap <= Lightning.RANGE
	var use_flurry: bool = field.clock >= flurry_ready_at and gap <= FLURRY_TRIGGER
	var use_leap: bool = not use_lightning and field.clock >= leap_ready_at and gap >= LEAP_MIN and gap <= LEAP_MAX \
			and field.clock >= actor.get("taunt_until", -INF)
	if not use_lightning and not use_leap and not use_flurry and (gap > TRIGGER or field.clock < ready_at):
		return false
	if actor.humanoid.duration > 0 or actor.get("status", {}).get("type") == "기절":
		return false
	if not field.threat.alive(field.Threat.current(actor)):
		return false
	if use_lightning:
		lightning = Lightning.new(field, actor)
		if lightning.centers.size() != Lightning.COUNT:
			lightning = null
			lightning_ready_at = field.clock + 1.0
			return false
	var landing := Vector2.ZERO
	if use_leap:
		landing = _landing(field, actor.at, field.target_feet(actor))
		if not landing.is_finite():
			return false
	var target: Vector2 = field.commit_aim(actor)
	origin = target if use_leap else actor.at
	direction = actor.at.direction_to(target)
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
	ready_at = maxf(ready_at, started + CAST_SPACING)
	flurry_ready_at = maxf(flurry_ready_at, started + CAST_SPACING)
	leap_ready_at = maxf(leap_ready_at, started + CAST_SPACING)
	lightning_ready_at = maxf(lightning_ready_at, started + CAST_SPACING)
	if lightning:
		lightning_ready_at = started + LIGHTNING_COOLDOWN
		return true
	if use_leap:
		leap_ready_at = started + LEAP_COOLDOWN
		actor.humanoid.facing = -1 if target.x < landing.x else 1
		leap = Leap.new(actor.at, target, landing)
		return true
	if use_flurry:
		flurry_ready_at = started + FLURRY_COOLDOWN
		flurry = Flurry.new()
		return true
	ready_at = started + COOLDOWN
	fx = Visuals.new()
	if not sound:
		sound = AudioStreamPlayer.new()
		sound.stream = SOUND
		field.add_child(sound)
	sound.play()
	return true


func contains(feet: Vector2) -> bool:
	if lightning:
		return cuts < Lightning.COUNT and lightning.contains(feet, cuts)
	var offset := feet - origin
	if leap:
		return offset.length_squared() <= Leap.REACH * Leap.REACH
	if flurry:
		return offset.length_squared() <= Flurry.REACH * Flurry.REACH
	# Include both edges and the outer rim despite float32 position rounding.
	return offset.length() <= Visuals.REACH + 0.0001 and offset.dot(direction) >= cos(Visuals.HALF_ANGLE) * offset.length() - 0.0001


func cancel(field: Control, actor: Dictionary) -> void:
	_embers = null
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
	leap = null
	lightning = null


func _impact(feet: Vector2, age: float) -> void:
	if leap:
		leap.hit(feet)
	elif flurry:
		flurry.hit(feet, age)
	else:
		fx.hit(feet)


func _strike(field: Control, actor: Dictionary, age: float) -> void:
	var fraction := LEAP_DAMAGE if leap else (FLURRY_DAMAGE if flurry else DAMAGE)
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
	if _embers and field.clock >= _embers_start + Leap.FADE_END:
		_embers = null
	if not active():
		return
	var age: float = field.clock - started
	if not released and actor.get("status", {}).get("type") == "기절":
		cancel(field, actor)
		return
	if lightning:
		# A slow frame may span several strikes. Particles and floor light
		# are drawn separately and can never advance the hit counter.
		while cuts < Lightning.COUNT and age + 0.000001 >= lightning.impacts[cuts]:
			lightning.strike(field, cuts)
			if field.closed:
				return
			cuts += 1
		released = cuts == Lightning.COUNT
		lightning.shake(field.world_view, age, cuts)
		if age >= lightning.impacts[-1] + Lightning.Effect.FADE_END:
			_finish(field, actor)
		return
	if leap:
		_advance_leap(field, actor, age)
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


func _advance_leap(field: Control, actor: Dictionary, age: float) -> void:
	actor.at = leap.ground_position(age)
	var since := age - Leap.CONTACT
	if since < -0.000001:
		return
	if not released:
		actor.at = leap.landing
		released = true
		cuts = 1
		_strike(field, actor, Leap.CONTACT)
		if field.closed:
			return
	if since < 0.38:
		var kick := Vector2(5 * sin(since * 117 + 0.8), 11 * cos(since * 105))
		field.world_view.position += (kick * pow(1.0 - since / 0.38, 2)).round()
	if age + 0.000001 >= Leap.DURATION:
		_embers = leap
		_embers_start = started
		_finish(field, actor)


func draw_ground(canvas: Node2D, _actor: Dictionary, now: float) -> void:
	if _embers:
		_embers.draw_warning(canvas, now - _embers_start)
	if lightning:
		for i in lightning.visible_count(now - started):
			lightning.effect.draw_ground(canvas, lightning.centers[i], now - started - lightning.impacts[i], i)
	elif leap:
		leap.draw_warning(canvas, now - started)
	elif flurry:
		flurry.draw_warning(canvas, origin, now - started)
	elif fx:
		fx.draw_warning(canvas, origin, direction, now - started)


func draw_body(canvas: Node2D, actor: Dictionary, now: float, tint: Color) -> void:
	if lightning:
		lightning.effect.draw_body(canvas, actor, now - started, lightning.impacts[-1], tint)
	elif leap:
		leap.draw_body(canvas, actor, now - started, tint)
	elif flurry:
		flurry.draw_body(canvas, actor, direction, now - started, tint)
	elif fx:
		fx.draw_body(canvas, actor, direction, now - started, tint)


func draw_front(canvas: Node2D, now: float) -> void:
	if _embers:
		_embers.draw_slash(canvas, now - _embers_start)
	if lightning:
		for i in lightning.visible_count(now - started):
			lightning.effect.draw_front(canvas, lightning.centers[i], now - started - lightning.impacts[i], i)
	elif leap:
		leap.draw_slash(canvas, now - started)
	elif flurry:
		flurry.draw_slash(canvas, origin, direction, now - started)
	elif fx:
		fx.draw_slash(canvas, origin, direction, now - started)
