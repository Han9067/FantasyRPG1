extends RefCounted

const Flurry := preload("res://scripts/field_red_hood_flurry.gd")
const Visuals := preload("res://scripts/field_red_hood_slam_fx.gd")
const WINDUP := 1.0
const COOLDOWN := 10.0
const RECOVERY := 1.18
const DAMAGE := 2.5
const STUN := 1.0

var flurry := Flurry.new()
var ready_at := 0.0
var impact := -1.0
var fx: Visuals
var pending: Array[Dictionary] = []
var previous_front := -1.0


func active() -> bool:
	return impact >= 0.0 or flurry.active()


func try_skill(field: Control, actor: Dictionary, gap: float) -> bool:
	if active() or field.clock < actor.notice_until or gap > Visuals.LENGTH:
		return false
	if actor.humanoid.duration > 0 or actor.dash.active() or field.clock < actor.dash.recovery_until:
		return false
	if flurry.try_skill(field, actor, gap):
		return true
	if field.clock < ready_at:
		return false
	var origin: Vector2 = actor.at
	var direction := origin.direction_to(field.position_on_map)
	if direction.is_zero_approx():
		direction = Vector2.RIGHT * actor.humanoid.facing
	# Lock the lane once, so moving out of the warning is a reliable dodge.
	fx = Visuals.new(origin, direction)
	impact = field.clock + WINDUP
	ready_at = field.clock + COOLDOWN
	previous_front = -1.0
	actor.humanoid.facing = fx.side
	actor.humanoid.walking = false
	actor.humanoid.motion = 0.0
	actor.route.clear()
	actor.repath_at = 0.0
	return true


func _finish() -> void:
	impact = -1.0
	fx = null
	pending.clear()


func _wave(field: Control, actor: Dictionary, age: float) -> void:
	var front := fx.wave_front(age)
	var attacker: Dictionary = Game.data.monsters[actor.kind]
	# Sweep the whole distance since the last frame. A missed or dodged wave
	# cannot hit the same target again while the ground mark fades.
	for i in range(pending.size() - 1, -1, -1):
		var ally := pending[i]
		var player := ally.is_empty()
		var feet: Vector2 = field.position_on_map if player else ally.at
		var offset := feet - fx.pivot
		var along := offset.dot(fx.aim)
		if along > front:
			continue
		pending.remove_at(i)
		if along < 0 or along <= previous_front or absf(offset.cross(fx.aim)) > Visuals.HALF_WIDTH:
			continue
		if not field._clear_line(fx.pivot, feet):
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
		field.stun_party_member(ally, field.clock + STUN)
	previous_front = front
	if front >= Visuals.LENGTH:
		pending.clear()


func advance(field: Control, actor: Dictionary) -> void:
	if flurry.active():
		flurry.advance(field, actor)
		return
	if not active():
		return
	var age: float = field.clock - impact
	if previous_front < 0:
		if actor.get("status", {}).get("type", "") == "기절":
			_finish()
			return
		if age < 0:
			return
		pending.append({}) # Player
		for ally: Dictionary in field.field_companions:
			if ally.hp > 0:
				pending.append(ally)
	if not pending.is_empty():
		_wave(field, actor, age)
		if field.closed:
			return
	if age < 0.24:
		var intensity := 3.4 * (1.0 - smoothstep(0.0, 0.24, age))
		field.world_view.position += (Vector2(sin(age * 130), cos(age * 104)) * intensity).round()
	if age >= RECOVERY:
		_finish()


func draw_ground(canvas: Node2D, _actor: Dictionary, now: float) -> void:
	if flurry.active():
		flurry.draw_ground(canvas, now)
	elif impact >= 0:
		fx.ground(canvas, now - impact, WINDUP)


func draw_body(canvas: Node2D, actor: Dictionary, now: float, tint: Color) -> void:
	if flurry.active():
		flurry.draw_body(canvas, actor, now, tint)
	else:
		fx.swing(canvas, actor.humanoid, now - impact, tint)


func draw_front(_canvas: Node2D, _now: float) -> void:
	pass
