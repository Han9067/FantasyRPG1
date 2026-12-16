extends RefCounted

const Humanoid := preload("res://scripts/field_humanoid.gd")
const SpinFx := preload("res://scripts/field_bandit_spin_fx.gd")
const TripleSlash := preload("res://scripts/field_triple_slash.gd")
const TRIGGER := 110.0
const RADIUS := 120.0
const WINDUP := 1.18
const SWEEP := 0.48
const CONTACT := WINDUP + SWEEP * 0.5
const RECOVERY := 0.75
const COOLDOWN := 8.0
const DAMAGE := 1.5
const PUSH_DISTANCE := 76.0
const PUSH_TIME := 0.27

var triple := TripleSlash.new()
var ready_at := 0.0
var started := -1.0
var origin := Vector2.ZERO
var facing := 1
var resolved := false
var pushes: Array[Dictionary] = []
var pushed := 0.0


func active() -> bool:
	return started >= 0.0 or triple.casting


func try_skill(field: Control, actor: Dictionary, gap: float) -> bool:
	var body: Humanoid = actor.humanoid
	if active() or body.duration > 0:
		return false
	if actor.dash.active() or field.clock < actor.dash.recovery_until:
		return false
	if gap > TRIGGER or field.clock < ready_at:
		return triple.try_skill(field, actor, gap)
	origin = actor.at
	started = field.clock
	ready_at = started + COOLDOWN
	resolved = false
	pushed = 0.0
	facing = -1 if field.position_on_map.x < origin.x else 1
	body.facing = facing
	body.walking = false
	body.motion = 0
	actor.route.clear()
	actor.repath_at = 0.0
	return true


# Check live positions once, when the blade crosses the front of the boss.
func _strike(field: Control, actor: Dictionary, ally: Dictionary) -> void:
	var player := ally.is_empty()
	if (player and field.clock < field.skills.dodge_until) or (not player and ally.hp <= 0):
		return
	var feet: Vector2 = field.position_on_map if player else ally.at
	if origin.distance_squared_to(feet) > RADIUS * RADIUS or not field._clear_line(origin, feet):
		return
	var attacker: Dictionary = Game.data.monsters[actor.kind]
	if player:
		field._take_monster_hit(attacker, DAMAGE)
		if field.closed:
			return
	else:
		field._hit_companion(ally, attacker, DAMAGE)
		if ally.hp <= 0:
			return
	var direction := origin.direction_to(feet)
	if direction == Vector2.ZERO:
		direction = Vector2.RIGHT * actor.humanoid.facing
	field.action_fx.melee_hit(feet + Vector2.UP * 21, direction, field.clock, false)
	pushes.append({"ally": ally, "direction": direction})


func advance(field: Control, actor: Dictionary) -> void:
	if triple.pending():
		triple.advance(field, actor)
	if field.closed or started < 0:
		return
	var age: float = field.clock - started
	if not resolved and actor.get("status", {}).get("type", "") == "기절":
		started = -1.0
		return
	if not resolved and age >= CONTACT:
		resolved = true
		_strike(field, actor, {})
		if field.closed:
			return
		for ally: Dictionary in field.field_companions:
			_strike(field, actor, ally)
	if not pushes.is_empty():
		# Move incrementally so input still works and walls stop the knockback.
		var travel := PUSH_DISTANCE * (1.0 - pow(1.0 - clampf((age - CONTACT) / PUSH_TIME, 0, 1), 3))
		for push in pushes:
			var step: Vector2 = push.direction * (travel - pushed)
			if push.ally.is_empty():
				field.position_on_map = field._move(field.position_on_map, step)
			elif push.ally.hp > 0:
				push.ally.at = field._move(push.ally.at, step)
		pushed = travel
		if age >= CONTACT + PUSH_TIME:
			pushes.clear()
	if age >= WINDUP + SWEEP + RECOVERY:
		started = -1.0


func draw_ground(canvas: Node2D, _actor: Dictionary, now: float) -> void:
	if triple.casting:
		triple.draw_ground(canvas, now)
	elif started >= 0:
		SpinFx.warning(canvas, origin, RADIUS, now - started, WINDUP)


func draw_body(canvas: Node2D, actor: Dictionary, now: float, tint: Color) -> void:
	if triple.casting:
		triple.draw_body(canvas, actor.humanoid, now, tint)
		return
	SpinFx.draw_spin(canvas, actor.humanoid, origin.round(), now - started - WINDUP, SWEEP, tint)


func draw_front(canvas: Node2D, now: float) -> void:
	if triple.pending():
		triple.draw_front(canvas, now)
	if started >= 0:
		SpinFx.trail(canvas, origin.round(), now - started - WINDUP, SWEEP, RADIUS, facing)
