extends RefCounted

const Visuals := preload("res://scripts/field_red_hood_flurry_fx.gd")
const COOLDOWN := 18.0
const STEP := 48.0
const INTERVAL := 0.35
const CONTACT := 0.151
const LAST := 2 * INTERVAL + CONTACT + Visuals.WARNING
const RECOVERY := 1.5
const MAX_TURN := PI / 12
const PUSH := 44.0
const PUSH_TIME := 0.146

var ready_at := 0.0
var first_step := -1.0
var hits := 0
var origins: Array[Vector2] = []
var directions: Array[Vector2] = []
var travel := 0.0
var pushes: Array[Dictionary] = []
var fx: Visuals


func active() -> bool:
	return first_step >= 0


func try_skill(field: Control, actor: Dictionary, gap: float) -> bool:
	if gap > Visuals.REACH or field.clock < ready_at or actor.hp * 2 > Game.data.monsters[actor.kind].max:
		return false
	var start: Vector2 = actor.at
	var aim := start.direction_to(field.position_on_map)
	if aim.is_zero_approx():
		aim = Vector2.RIGHT * actor.humanoid.facing
	origins.assign([start])
	directions.assign([aim])
	first_step = field.clock + Visuals.WARNING
	ready_at = field.clock + COOLDOWN
	hits = 0
	travel = 0.0
	actor.humanoid.facing = -1 if aim.x < 0 else 1
	actor.humanoid.walking = false
	actor.humanoid.motion = 0
	actor.route.clear()
	actor.repath_at = 0.0
	fx = Visuals.new(actor.humanoid)
	return true


func _finish(actor: Dictionary) -> void:
	first_step = -1.0
	actor.humanoid.walking = false
	pushes.clear()
	fx = null


func _strike(field: Control, actor: Dictionary, ally: Dictionary) -> void:
	var player := ally.is_empty()
	if (player and field.clock < field.skills.dodge_until) or (not player and ally.hp <= 0):
		return
	var point: Vector2 = field.position_on_map if player else ally.at
	var offset := point - origins[hits]
	var direction := directions[hits]
	var radius := Visuals.FINAL_REACH if hits == 3 else Visuals.REACH
	if offset.length() > radius or absf(direction.angle_to(offset)) > Visuals.HALF_ANGLE:
		return
	if not field._clear_line(origins[hits], point):
		return
	var attacker: Dictionary = Game.data.monsters[actor.kind]
	var multiplier := 1.8 if hits == 3 else 0.9
	if player:
		field._take_monster_hit(attacker, multiplier)
		if field.closed:
			return
	else:
		field._hit_companion(ally, attacker, multiplier)
		if ally.hp <= 0:
			return
	field.action_fx.melee_hit(point + Vector2.UP * 21, direction, field.clock, false)
	pushes.append({"ally": ally, "direction": direction, "moved": 0.0})


func _push(field: Control, age: float) -> void:
	if pushes.is_empty():
		return
	var contact := LAST if hits == 4 else (hits - 1) * INTERVAL + CONTACT
	var distance := PUSH * smoothstep(0.0, PUSH_TIME, age - contact)
	for push in pushes:
		var step: Vector2 = push.direction * (distance - push.moved)
		if push.ally.is_empty():
			field.position_on_map = field._move(field.position_on_map, step)
		elif push.ally.hp > 0:
			push.ally.at = field._move(push.ally.at, step)
		push.moved = distance
	if age >= contact + PUSH_TIME:
		pushes.clear()


func _aim_next(field: Control, actor: Dictionary) -> void:
	var at: Vector2 = actor.at
	var previous: Vector2 = directions.back()
	var goal := at.direction_to(field.position_on_map)
	# Keep the previous aim if a step puts the axe over the target.
	var turn := 0.0
	if at.distance_to(field.position_on_map) > 16.0:
		turn = clampf(previous.angle_to(goal), -MAX_TURN, MAX_TURN)
	origins.append(at)
	directions.append(previous.rotated(turn))
	travel = 0.0


func advance(field: Control, actor: Dictionary) -> void:
	if actor.get("status", {}).get("type", "") == "기절":
		_finish(actor)
		return
	var age: float = field.clock - first_step
	var body = actor.humanoid
	body.walking = false
	body.motion = fposmod((age + 2.0) * 6, 4)
	# Resolve every crossed contact even when a frame spans multiple swings.
	_push(field, age)
	while hits < 4:
		if hits < 3:
			var elapsed := age - hits * INTERVAL
			if elapsed < 0:
				break
			if origins.size() == hits:
				_aim_next(field, actor)
			var distance := STEP * smoothstep(0.007, CONTACT, elapsed)
			var before: Vector2 = actor.at
			actor.at = field._move(before, directions[hits] * (distance - travel))
			travel = distance
			body.walking = actor.at != before
			if body.walking:
				body.motion = fposmod((age + 2.0) * 13, 4)
			if elapsed < CONTACT:
				break
		elif age < LAST:
			break
		_strike(field, actor, {})
		if field.closed:
			return
		for ally: Dictionary in field.field_companions:
			_strike(field, actor, ally)
		hits += 1
		if hits == 3:
			# The fourth attack never steps or re-aims once its warning appears.
			_aim_next(field, actor)
			body.walking = false
		_push(field, age)
	if age >= LAST + RECOVERY:
		_finish(actor)


func draw_ground(canvas: Node2D, now: float) -> void:
	fx.ground(canvas, origins, directions, now - first_step, INTERVAL, LAST)


func draw_body(canvas: Node2D, actor: Dictionary, now: float, tint: Color) -> void:
	fx.draw(canvas, actor.at, directions, now - first_step, INTERVAL, LAST, tint)
