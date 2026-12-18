extends RefCounted

const Humanoid := preload("res://scripts/field_humanoid.gd")
const Visuals := preload("res://scripts/field_knight_smash_fx.gd")
const Blades := preload("res://scripts/field_knight_blades.gd")
const TRIGGER := 168.0
const RADIUS := 192.0
const WINDUP := 1.5
const WAVE_TIME := 0.30
const RECOVERY := 1.21
const COOLDOWN := 10.0
const DAMAGE := 1.6
const PUSH_DISTANCE := 42.0
const PUSH_TIME := 0.25

var blades := Blades.new()
var impact := -1.0
var ready_at := 0.0
var origin := Vector2.ZERO
var released := false
var targets: Array[Dictionary] = []
var pushes: Array[Dictionary] = []


func active() -> bool:
	return impact >= 0 or blades.casting


func try_skill(field: Control, actor: Dictionary, gap: float) -> bool:
	var body: Humanoid = actor.humanoid
	if active() or not blades.shots.is_empty() or field.clock < actor.notice_until:
		return false
	if body.duration > 0 or actor.dash.active() or field.clock < actor.dash.recovery_until:
		return false
	if gap > TRIGGER or field.clock < ready_at:
		return blades.try_skill(field, actor, gap)
	# Lock the circle under the point of contact, including on a mirrored swing.
	var facing := -1 if field.position_on_map.x < actor.at.x else 1
	var point: Vector2 = actor.at + Vector2(78 * facing, 3)
	if point != field._clamp_position(point) or not field._clear_line(actor.at, point):
		return false
	if not field._clear_line(point, field.position_on_map):
		return false
	origin = point
	impact = field.clock + WINDUP
	ready_at = field.clock + COOLDOWN
	body.facing = facing
	body.walking = false
	body.motion = 0.0
	actor.route.clear()
	actor.repath_at = 0.0
	released = false
	return true


func _finish() -> void:
	impact = -1.0
	targets.clear()
	pushes.clear()


func _wave(field: Control, actor: Dictionary, age: float) -> void:
	# Match the easing in the sprite sheet. Consume a target even when it dodges.
	var radius := RADIUS * (1.0 - pow(1.0 - clampf((age + 0.01) / (WAVE_TIME + 0.01), 0, 1), 1.9))
	var attacker: Dictionary = Game.data.monsters[actor.kind]
	for i in range(targets.size() - 1, -1, -1):
		var ally := targets[i]
		var player := ally.is_empty()
		var feet: Vector2 = field.position_on_map if player else ally.at
		var distance := feet.distance_to(origin)
		if distance > radius:
			continue
		targets.remove_at(i)
		if not field._clear_line(origin, feet):
			continue
		if player:
			if field.clock < field.skills.dodge_until:
				continue
			field._take_monster_hit(attacker, DAMAGE)
			if field.closed:
				return
		else:
			if ally.hp <= 0:
				continue
			field._hit_companion(ally, attacker, DAMAGE)
			if ally.hp <= 0:
				continue
		var direction := origin.direction_to(feet)
		# A target between the hilt and tip must not be pushed into the knight.
		var from_knight: Vector2 = feet - actor.at
		if direction.dot(from_knight) < 0 or direction.is_zero_approx():
			direction = from_knight.normalized()
		if direction.is_zero_approx():
			direction = Vector2.RIGHT * actor.humanoid.facing
		pushes.append({"ally": ally, "direction": direction, "start": field.clock, "moved": 0.0})
	if age >= WAVE_TIME:
		targets.clear()


func _push(field: Control) -> void:
	for i in range(pushes.size() - 1, -1, -1):
		var push := pushes[i]
		var progress := clampf((field.clock - push.start) / PUSH_TIME, 0, 1)
		var travel := PUSH_DISTANCE * (1.0 - pow(1.0 - progress, 3))
		var step: Vector2 = push.direction * (travel - push.moved)
		if push.ally.is_empty():
			field.position_on_map = field._move(field.position_on_map, step)
		elif push.ally.hp > 0:
			push.ally.at = field._move(push.ally.at, step)
		push.moved = travel
		if progress >= 1:
			pushes.remove_at(i)


func advance(field: Control, actor: Dictionary) -> void:
	if impact < 0:
		if blades.casting or not blades.shots.is_empty():
			blades.advance(field, actor)
		return
	var age: float = field.clock - impact
	if not released:
		if actor.get("status", {}).get("type", "") == "기절":
			_finish()
			return
		if age < 0:
			return
		released = true
		targets.append({}) # The player uses the same wave as living companions.
		for ally: Dictionary in field.field_companions:
			if ally.hp > 0:
				targets.append(ally)
	if not targets.is_empty():
		_wave(field, actor, age)
		if field.closed:
			return
	if not pushes.is_empty():
		_push(field)
	if age < 0.28:
		var amplitude := 8.0 * pow(1.0 - age / 0.28, 2)
		field.world_view.position += (Vector2(sin(age * 130), cos(age * 104)) * amplitude).round()
	if age >= RECOVERY:
		_finish()


func draw_ground(canvas: Node2D, _actor: Dictionary, now: float) -> void:
	if impact >= 0:
		Visuals.ground(canvas, origin, now - impact, RADIUS, WINDUP)


func draw_body(canvas: Node2D, actor: Dictionary, now: float, tint: Color) -> void:
	if blades.casting:
		actor.humanoid.draw(canvas, actor.at, tint)
		return
	Visuals.swing(canvas, actor.humanoid, actor.at, now - impact, tint)


func draw_front(canvas: Node2D, now: float) -> void:
	if impact >= 0:
		Visuals.flash(canvas, origin, now - impact)
	else:
		blades.draw_front(canvas, now)
