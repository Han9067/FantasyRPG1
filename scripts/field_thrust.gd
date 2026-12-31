extends RefCounted

const Pose := preload("res://scripts/field_thrust_pose.gd")
const SpearPose := preload("res://scripts/field_piercing_pose.gd")
const PIVOT := Vector2(0, -12)
const START := 20.0
const COUNTER := "opportunistic_thrust"
const PIERCING := "piercing_thrust"

var motion: Pose
var direction: Vector2
var dimensions: Vector2
var shape: Transform2D
var epoch: int
var struck := false
var damage: float
var slot: String
var started: float
var expires: float
var _kind: String
var _weapon: String
var _two_handed: bool


# Both skills commit their rectangle on release. Only the sword waits for a hit.
func _init(field, skill: Dictionary, hand: String, scale_factor: float, power: float) -> void:
	slot = hand
	_kind = skill.requiredWeapon
	_weapon = Game.item_at_slot(slot).type
	damage = power
	dimensions = Vector2(skill.width, skill.height) * scale_factor
	started = field.clock
	expires = started + skill.get("stanceSeconds", 0.0)
	epoch = field.party.orders.epoch
	_two_handed = scale_factor > 1.0
	field.attack_held = false
	field.pending_offhand = {}
	field.attack_duration = 0.0


func ready(field) -> bool:
	return field.clock + 0.000001 < expires and Game.player.hp > 0 and not field.closed and not field.raid_spectating \
		and Game.item_at_slot(slot).get("type", "") == _weapon


static func area(origin: Vector2, ray: Vector2) -> Transform2D:
	return Transform2D(ray.angle(), origin + PIVOT + ray * START)


func release(field, rectangle: Transform2D) -> void:
	shape = rectangle
	direction = shape.x
	motion = SpearPose.new(direction, _two_handed) if _kind == "spear" else Pose.new(direction, _two_handed)
	var pivot: Vector2 = field._weapon_center(Game.player.appearance.weapon)
	field.play_weapon_skill(slot, _kind, pivot + direction * dimensions.x, motion.duration)
	field.attack_duration = motion.duration


func draw_ground(canvas: CanvasItem, elapsed: float) -> void:
	var opacity := 1.0 - smoothstep(motion.contact + 0.04, motion.contact + 0.19, elapsed)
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
	if struck or field.attack_elapsed + 0.000001 < motion.contact:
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
		var impact: Dictionary = field._direct_hit(enemy, damage, false, 1.0, false, "normal", {}, epoch)
		if impact.is_empty():
			continue
		if not practiced:
			Game.practice(_kind, 1)
			practiced = true
		var body: Rect2 = field._enemy_bounds(enemy)
		var spark: Vector2 = (local * body.get_center()).clamp(Vector2(10, -half + 10), Vector2(dimensions.x - 10, half - 10))
		field.action_fx.thrust_hit(shape * spark, direction, field.clock, _kind == "spear")
