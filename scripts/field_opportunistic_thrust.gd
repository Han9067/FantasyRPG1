extends RefCounted

const Pose := preload("res://scripts/field_thrust_pose.gd")
const PIVOT := Vector2(0, -12)
const START := 20.0
const ID := "opportunistic_thrust"

var motion: Pose
var direction: Vector2
var dimensions: Vector2
var shape: Transform2D
var epoch: int
var struck := false
var _normal: float
var _bonus: float
var _window: float
var _contact_time: float


# Only an attack aimed at the player can turn the player. The bonus itself
# belongs to each individual opponent, including one fighting an ally.
static func counter_direction(field, skill: Dictionary, scale_factor: float) -> Vector2:
	var oldest := INF
	var result := Vector2.ZERO
	var reach: float = START + skill.width * scale_factor
	for enemy: Dictionary in field.enemies:
		if enemy.hp <= 0 or not enemy.has("counter_order") or enemy.counter_order >= oldest:
			continue
		if field.clock - enemy.basic_end > skill.openingSeconds:
			continue
		var offset: Vector2 = enemy.at - field.position_on_map
		if offset.length_squared() < START * START or offset.length_squared() > reach * reach:
			continue
		if field._airborne(enemy) or not field._clear_line(field.position_on_map, enemy.at):
			continue
		oldest = enemy.counter_order
		result = offset.normalized()
	return result


static func rectangle(origin: Vector2, ray: Vector2) -> Transform2D:
	return Transform2D(ray.angle(), origin + PIVOT + ray * START)


func _init(field, skill: Dictionary, slot: String, ray: Vector2, scale_factor: float, normal: float, attack: float) -> void:
	direction = ray
	dimensions = Vector2(skill.width, skill.height) * scale_factor
	shape = rectangle(field.position_on_map, ray)
	epoch = field.party.orders.epoch
	_normal = normal
	_bonus = attack * skill.openingBonus
	_window = skill.openingSeconds
	_contact_time = field.clock + Pose.CONTACT
	motion = Pose.new(ray, scale_factor > 1.0)
	var pivot: Vector2 = field._weapon_center(Game.player.appearance.weapon)
	field.play_weapon_skill(slot, "sword", pivot + ray * dimensions.x, motion.duration)
	field.attack_duration = motion.duration


func power(enemy: Dictionary, now: float) -> float:
	var age: float = now - enemy.get("basic_end", -INF)
	return _normal + _bonus if age >= 0.0 and age <= _window + 0.000001 else _normal


func draw_ground(canvas: CanvasItem, elapsed: float) -> void:
	var opacity := 1.0 - smoothstep(Pose.CONTACT + 0.04, Pose.CONTACT + 0.19, elapsed)
	if opacity > 0.0:
		draw_range(canvas, shape, dimensions, opacity)


static func draw_range(canvas: CanvasItem, transform: Transform2D, size: Vector2, opacity := 1.0) -> void:
	canvas.draw_set_transform_matrix(transform)
	var box := Rect2(0, -size.y * 0.5, size.x, size.y)
	var fade := Color(1, 1, 1, opacity)
	canvas.draw_rect(box, Color("#d943434d") * fade)
	canvas.draw_rect(box, Color("#ff5a52cc") * fade, false, 2)
	canvas.draw_set_transform(Vector2.ZERO)


func advance(field) -> void:
	if struck or field.attack_elapsed + 0.000001 < Pose.CONTACT:
		return
	struck = true
	var practiced := false
	var local := shape.affine_inverse()
	var half := dimensions.y * 0.5
	for enemy: Dictionary in field.enemies:
		if enemy.hp <= 0 or field._airborne(enemy):
			continue
		# Match the telegraph using the same foot-relative pivot for all body sizes.
		var point: Vector2 = local * (enemy.at + PIVOT)
		if point.x < -0.0001 or point.x > dimensions.x + 0.0001 or absf(point.y) > half + 0.0001:
			continue
		if not field._clear_line(field.position_on_map, enemy.at):
			continue
		var impact: Dictionary = field._direct_hit(enemy, power(enemy, _contact_time), false, 1.0, false, "normal", {}, epoch)
		if impact.is_empty():
			continue
		if not practiced:
			Game.practice("sword", 1)
			practiced = true
		var body: Rect2 = field._enemy_bounds(enemy)
		var spark: Vector2 = (local * body.get_center()).clamp(Vector2(10, -half + 10), Vector2(dimensions.x - 10, half - 10))
		field.action_fx.counter_hit(shape * spark, direction, field.clock)
