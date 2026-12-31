extends RefCounted

const Melee := preload("res://scripts/field_melee_skill.gd")
const Pose := preload("res://scripts/field_leap_pose.gd")
const Effects := preload("res://scripts/field_leaping_strike_fx.gd")
const LAUNCH := Effects.LAUNCH
const CONTACT := Effects.CONTACT
const HEIGHT := 86.0
const DURATION := 0.92
const FADE_END := CONTACT + 1.3

var start: Vector2
var center: Vector2
var landing: Vector2
var face: int
var radius: float
var damage: float
var epoch: int
var started: float
var motion: Pose
var fx: Effects
var landed := false


# Aiming and confirmation share this plan. The axe bit, not the feet, should
# meet the selected point. Don't throw the player backwards on a close cast.
static func plan(field, point: Vector2, slot: String) -> Dictionary:
	var origin: Vector2 = field.position_on_map
	var offset := point - origin
	var face: int = field.facing if absf(offset.x) < 0.5 else int(signf(offset.x))
	var sprite := Melee.sprite(slot)
	var pose := Pose.new(sprite, field._weapon_image(sprite), Melee.two_handed(slot))
	var grip := pose.contact_offset(face)
	var dest := point - grip
	if offset.dot(dest - origin) <= 0:
		dest = origin
	else:
		dest = origin + (dest - origin).limit_length(offset.length())
	# Ignore bodies while jumping, never walls, terrain or map limits.
	var valid: bool = field._clamp_position(point).is_equal_approx(point) and field._clear_line(origin, point) \
		and field._open_segment(origin, point) and field._clamp_position(dest).is_equal_approx(dest) \
		and field._passable(dest) and field._open_segment(origin, dest) and field._clear_line(dest, point)
	return {"valid": valid, "landing": dest, "face": face, "pose": pose}


func _init(field, target: Vector2, route: Dictionary, slot: String, reach: float, power: float) -> void:
	start = field.position_on_map
	center = target
	landing = route.landing
	face = route.face
	motion = route.pose
	radius = reach
	damage = power
	epoch = field.party.orders.epoch
	started = field.clock
	fx = Effects.new(start, center, radius, face)
	field.play_weapon_skill(slot, "axe", center, DURATION)
	field.facing = face
	field.attack_duration = DURATION
	field.walk_target = Vector2(-1, -1)
	field.waypoints.clear()


func progress(age: float) -> float:
	return clampf((age - LAUNCH) / (CONTACT - LAUNCH), 0, 1)


func height(age: float) -> float:
	var t := progress(age)
	return HEIGHT * 4 * t * (1 - t)


func feet_at(age: float) -> Vector2:
	return start.lerp(landing, progress(age)) + Vector2.UP * height(age)


func move(field) -> void:
	if not landed:
		field.position_on_map = start.lerp(landing, progress(field.attack_elapsed))


func impact(field) -> void:
	if landed or field.attack_elapsed + 0.000001 < CONTACT:
		return
	landed = true
	var practiced := false
	# C preview uses the ground contact of each enemy. No early hit on the way
	# over, and enemies that left the circle are no longer valid at touchdown.
	for enemy: Dictionary in field.enemies:
		if enemy.hp <= 0 or field._airborne(enemy) or center.distance_squared_to(enemy.at) > radius * radius:
			continue
		if not field._clear_line(center, enemy.at):
			continue
		var result: Dictionary = field._direct_hit(enemy, damage, false, 1.0, false, "normal", {}, epoch)
		if result.is_empty():
			continue
		if not practiced:
			Game.practice("axe", 1)
			practiced = true
		var bounds: Rect2 = field._enemy_bounds(enemy)
		var spark := center + (bounds.get_center() - center).limit_length(radius - 12.0)
		field.action_fx.melee_hit(spark, field.attack_direction, field.clock, false, center, radius)
