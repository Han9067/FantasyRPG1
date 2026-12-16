extends RefCounted

const Fx := preload("res://scripts/field_action_fx.gd")
const Humanoid := preload("res://scripts/field_humanoid.gd")
const Skills := preload("res://scripts/field_skills.gd")
const MIN_RANGE := 180.0
const MAX_RANGE := 400.0
const SIDE_DISTANCE := 72.0
const SIDE_CHANCE := 0.30
const RECOVERY := 0.18

var fx := Fx.new()
var length := 0.0
var ready_at := 0.0
var dodge_until := 0.0
var recovery_until := 0.0


func active() -> bool:
	return length > 0.0


func _begin(field: Control, actor: Dictionary, offset: Vector2) -> bool:
	var at: Vector2 = actor.at
	var goal: Vector2 = field._clamp_position(at + offset)
	if at.distance_to(goal) < SIDE_DISTANCE * 0.5 or not field._open_segment(at, goal):
		return false
	var dir := at.direction_to(goal)
	var body: Humanoid = actor.humanoid
	body.aim = dir
	if absf(dir.x) > 0.01:
		body.facing = 1 if dir.x > 0 else -1
	body.walking = true
	body.motion = 0
	fx.begin_dash(field.clock, at, dir, body.facing, body.body())
	length = at.distance_to(goal)
	dodge_until = field.clock + Skills.DODGE_SECONDS
	ready_at = field.clock + Game.data.active.dash.cooldown
	actor.route.clear()
	actor.repath_at = 0.0
	return true


func approach(field: Control, actor: Dictionary, distance: float) -> bool:
	if field.clock < ready_at or actor.humanoid.duration > 0 or distance < MIN_RANGE or distance > MAX_RANGE:
		return false
	var travel := minf(Game.data.active.dash.distance, distance - Humanoid.STOP_DISTANCE)
	return _begin(field, actor, actor.at.direction_to(field.position_on_map) * travel)


# Roll only on swing completion. A blocked side can use the opposite lane.
func sidestep(field: Control, actor: Dictionary) -> void:
	var toward: Vector2 = field.position_on_map - actor.at
	if field.clock < ready_at or toward.length() > 100 or randf() >= SIDE_CHANCE:
		return
	var side := toward.normalized().orthogonal() * SIDE_DISTANCE
	if randf() < 0.5:
		side = -side
	if not _begin(field, actor, side):
		_begin(field, actor, -side)


func advance(field: Control, actor: Dictionary, delta: float) -> void:
	var traveled := minf(length, (field.clock - fx.dash_start) * Fx.DASH_SPEED)
	var goal := fx.dash_origin + fx.dash_direction * traveled
	var before: Vector2 = actor.at
	actor.at = goal
	fx.dash_distance = traveled
	actor.humanoid.advance(before, goal, Rect2(), false, delta)
	if traveled >= length:
		length = 0
		recovery_until = field.clock + RECOVERY
		actor.humanoid.cooldown = maxf(actor.humanoid.cooldown, RECOVERY)


# Create room for the telegraphed rush when the player stays in melee range.
func make_space(field: Control, actor: Dictionary) -> bool:
	if field.clock < ready_at:
		return false
	var away: Vector2 = field.position_on_map.direction_to(actor.at)
	if away == Vector2.ZERO:
		away = Vector2.RIGHT
	for dir in [away, away.orthogonal(), -away.orthogonal()]:
		var offset: Vector2 = dir * 128
		var goal: Vector2 = field._clamp_position(actor.at + offset)
		if goal.distance_to(field.position_on_map) >= 120 and field._open_segment(goal, field.position_on_map):
			if _begin(field, actor, offset):
				return true
	return false
