extends "res://scripts/field_knockback_swing.gd"

const ArmorFx := preload("res://scripts/field_armor_break_fx.gd")
const GOLD := [Color("#cf611e"), Color("#ffb949"), Color("#fff2ab"), Color("#ffda69")]

# The caster uses the overhead mace motion and locks the target circle at cast time.
var center_point: Vector2


func _init(skill: Dictionary, scale_factor: float, ray: Vector2, power: float, order_epoch: int, point: Vector2) -> void:
	super(skill, scale_factor, ray, power, order_epoch)
	center_point = point
	contact = 0.45 if heavy else 0.30
	var middle := contact - (0.021 if heavy else 0.017)
	var span := 0.244 if heavy else 0.181
	start = middle - span * 0.5
	end = middle + span * 0.5
	duration = contact + (0.738 if heavy else 0.532)


func cut_angle(progress: float) -> float:
	return deg_to_rad(lerpf(-155.0 if heavy else -143.0, 62.0 if heavy else 58.0, progress))


func mace_palette() -> Array:
	return GOLD


func advance(field) -> void:
	if struck or field.attack_elapsed + 0.000001 < contact:
		return
	struck = true
	var hits := PackedVector2Array()
	for enemy: Dictionary in field.skills.melee_targets(center_point, reach):
		if field._airborne(enemy):
			continue
		var body: Rect2 = field._enemy_bounds(enemy)
		var impact: Dictionary = field.armor_break_hit(enemy, damage, epoch)
		if impact.is_empty():
			continue
		hits.append(center_point + (body.get_center() - center_point).limit_length(reach - 6.0))
	if not hits.is_empty():
		Game.practice("mace", 1)
	# Store positions only. A kill, respawn or interrupted recovery cannot
	# carry the broken plates to another actor or cancel the impact.
	var fx: Dictionary = field.skills.effect("armor_break", center_point, 0.66)
	fx.start -= field.attack_elapsed - contact
	fx.radius = reach
	fx.hits = hits


static func draw_impact(canvas: Node2D, fx: Dictionary, age: float) -> void:
	ArmorFx.draw(canvas, fx, age)


static func draw_badge(canvas: Node2D, at: Vector2) -> void:
	ArmorFx.badge(canvas, at)
