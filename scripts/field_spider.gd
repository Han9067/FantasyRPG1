extends RefCounted

const Lane := preload("res://scripts/field_charge_warning.gd")
const Fx := preload("res://scripts/field_white_mane_fx.gd")
const Venom := preload("res://scripts/field_spider_venom.gd")
const SWEEP := preload("res://resource/Sprites/VFX/monster/spider_sweep.png")
# Trigger distances are measured between feet. The direction locks at windup.
const RULES := {
	"giant_spider": {"near": 80.0, "far": 360.0, "windup": 0.8, "cooldown": 7.0},
	"armored_spider": {"near": 96.0, "far": 320.0, "windup": 1.04, "cooldown": 9.0},
	"blade_spider": {"near": 0.0, "far": 128.0, "windup": 0.88, "cooldown": 8.0},
}
const SPEED := 740.0
const DISTANCE := 370
const HALF_WIDTH := 36.0
const HALF_ANGLE := PI / 3
const CUT_TIME := 0.115

var kind: String
var rule: Dictionary
var first_ready := 0.0
var ready_at := 0.0
var impact := 0.0
var casting := false
var released := false
var origin := Vector2.ZERO
var aim := Vector2.LEFT
var facing := -1
var warning: Lane
var distance := 0.0
var target := Vector2.ZERO
var victims: Array[Dictionary] = []
var previous := 0.0


func _init(id: String) -> void:
	kind = id
	rule = RULES[id]


func active() -> bool:
	return casting


func cancel() -> void:
	casting = false
	warning = null
	victims.clear()


func try_skill(field: Control, actor: Dictionary, gap: float, goal := Vector2.INF) -> bool:
	if casting or actor.has("strike") or field.clock < maxf(first_ready, ready_at):
		return false
	if gap < rule.near or gap > rule.far:
		return false
	origin = actor.at
	target = goal if goal.is_finite() else field.position_on_map
	aim = origin.direction_to(target)
	if aim.is_zero_approx():
		aim = Vector2(actor.animal.facing, 0)
	facing = 1 if aim.x > 0 else -1
	if kind == "armored_spider":
		# Clip both the warning and the run to the last traversable point.
		distance = 0.0
		for step in range(5, DISTANCE + 1, 5):
			var point := origin + aim * step
			if field._clamp_position(point) != point or not field._open_segment(origin + aim * distance, point):
				break
			distance = step
		if distance < gap:
			return false
		warning = Lane.new(origin, aim, distance, HALF_WIDTH, rule.windup)
		for ally: Dictionary in [{}] + field.field_companions + field.party.actors:
			if ally.is_empty() or ally.hp > 0:
				victims.append({"ally": ally, "feet": field.position_on_map if ally.is_empty() else ally.at})
	casting = true
	released = false
	previous = field.clock
	impact = field.clock + rule.windup
	ready_at = field.clock + rule.cooldown
	actor.route.clear()
	actor.repath_at = 0.0
	actor.animal.advance(Vector2.ZERO, 0.0)
	actor.animal.facing = facing
	return true


func _hit(field: Control, ally: Dictionary, when: float, multiplier: float, push: float) -> void:
	var attacker: Dictionary = Game.data.monsters[kind]
	if ally.is_empty():
		if when < field.skills.dodge_until or not field._take_monster_hit(attacker, multiplier) or field.closed:
			return
		field.position_on_map = field._move(field.position_on_map, aim * push)
	else:
		field._hit_companion(ally, attacker, multiplier)
		ally.at = field._move(ally.at, aim * push)
	var at: Vector2 = field.position_on_map if ally.is_empty() else ally.at
	field.action_fx.melee_hit(at + Vector2.UP * 23, aim, field.clock, false)


func _charge(field: Control, actor: Dictionary, age: float) -> void:
	var before: Vector2 = actor.at
	actor.at = origin + aim * clampf(age * SPEED, 0, distance)
	actor.animal.advance(actor.at - before, field.clock - previous)
	if age >= distance / SPEED:
		actor.animal.facing = -facing
	# Sweep the moving front against each party member, even on a slow frame.
	for i in range(victims.size() - 1, -1, -1):
		var entry := victims[i]
		var ally: Dictionary = entry.ally
		if not ally.is_empty() and ally.hp <= 0:
			victims.remove_at(i)
			continue
		var start: Vector2 = entry.feet
		var end: Vector2 = field.position_on_map if ally.is_empty() else ally.at
		entry.feet = end
		if age < 0:
			continue
		var gap := (start - origin).dot(aim) - (previous - impact) * SPEED
		var closing: float = (field.clock - previous) * SPEED - (end - start).dot(aim)
		if closing <= 0 or gap < 0 or gap > closing:
			continue
		var fraction := gap / closing
		var point := start.lerp(end, fraction)
		var along := (point - origin).dot(aim)
		victims.remove_at(i)
		if along < 0 or along > distance or absf((point - origin).cross(aim)) > HALF_WIDTH:
			continue
		if field._clear_line(origin + aim * along, point):
			_hit(field, ally, impact + along / SPEED, 1.4, 25)
			if field.closed:
				return
	previous = field.clock
	if age >= distance / SPEED + 0.65:
		cancel()


func advance(field: Control, actor: Dictionary, delta: float) -> void:
	var age: float = field.clock - impact
	if kind == "armored_spider":
		_charge(field, actor, age)
		return
	actor.animal.advance(Vector2.ZERO, delta)
	if kind == "giant_spider":
		if not released and age >= 0:
			released = true
			field.venom_shots.append(Venom.new(origin, target, facing, impact))
		if age >= 0.48:
			cancel()
		return
	if not released and age >= CUT_TIME:
		released = true
		for ally: Dictionary in [{}] + field.field_companions + field.party.actors:
			if not ally.is_empty() and ally.hp <= 0:
				continue
			var feet: Vector2 = field.position_on_map if ally.is_empty() else ally.at
			var ray := feet - origin
			if ray.length() <= rule.far and absf(aim.angle_to(ray)) <= HALF_ANGLE and field._clear_line(origin, feet):
				_hit(field, ally, impact + CUT_TIME, 1.3, 11)
				if field.closed:
					return
	if age >= 0.60:
		cancel()


func offset(now: float) -> Vector2:
	if not casting or warning:
		return Vector2.ZERO
	var age := now - impact
	var reach := 8.0 if kind == "giant_spider" else 17.0
	var pull := smoothstep(-0.42, -0.08, age) - smoothstep(-0.08, 0.03, age)
	return (aim * (-4 * pull + reach * (smoothstep(-0.045, 0.085, age) - smoothstep(0.16, 0.43, age)))).round()


func draw_ground(canvas: Node2D, now: float) -> void:
	if not casting:
		return
	var age := now - impact
	if warning:
		if age < 0:
			warning.draw_warning(canvas, age)
		else:
			Fx.trail(canvas, origin, aim, distance, SPEED, age)
	elif kind == "blade_spider":
		Fx.fan(canvas, origin, aim, rule.far, HALF_ANGLE, age, rule.windup)


func draw_front(canvas: Node2D, now: float) -> void:
	if not casting:
		return
	var age := now - impact
	if kind == "giant_spider" and age < 0:
		Venom.draw_charge(canvas, origin + offset(now) + Venom.mouth(facing), 1.0 + age / rule.windup)
	elif kind == "blade_spider" and age >= 0 and age < 0.48:
		canvas.draw_set_transform(origin.round() + Vector2.UP * 12, Vector2.LEFT.angle_to(aim))
		canvas.draw_texture_rect_region(SWEEP, Rect2(-192, -168, 200, 336), Rect2(floori(age * 25) * 100, 0, 100, 168))
		canvas.draw_set_transform(Vector2.ZERO)
