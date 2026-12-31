extends RefCounted

# A single paid cast owns the hand sequence. The normal weapon renderer supplies
# poses and trails, but only the confirmed area can produce combat hits.
const Weapon := preload("res://scripts/field_weapon.gd")
const ActionFx := preload("res://scripts/field_action_fx.gd")
const KINDS := ["sword", "axe", "mace", "spear", "polearm"]
const FIRST := 8.0 / 60
const SECOND := FIRST + 0.15
const CHANGE_HAND := (FIRST + SECOND) / 2.0
const DURATION := 0.50

var center: Vector2
var started: float
var epoch: int
var radius: float
var dash: bool
var arrival: float
var hands: Array[Dictionary] = []
var hits := 0
var returning := false


static func kind(slot: String) -> String:
	var item := Game.attack_weapon(slot)
	return Game.data.items.get(item.get("type", ""), {}).get("kind", "")


static func sprite(slot: String) -> Dictionary:
	return Game.weapon_sprites.get(Game.item_at_slot(slot).get("type", ""), {})


static func two_handed(slot: String) -> bool:
	if slot.is_empty():
		return false
	var item := Game.item_at_slot(slot)
	return Game.data.items.get(item.get("type", ""), {}).get("hands", 1) == 2


# Clip the aimed segment against the first body, independent of spawn order.
# A long blade stops farther away. Keep the same ring for preview and impact.
static func dash_plan(field, point: Vector2, slot: String) -> Dictionary:
	var origin: Vector2 = field.position_on_map
	var ray := origin.direction_to(point)
	var distance := origin.distance_to(point)
	var nearest := INF
	for enemy: Dictionary in field.enemies:
		if enemy.hp <= 0 or field._airborne(enemy):
			continue
		var bounds: Rect2 = field._enemy_bounds(enemy)
		if (bounds.get_center() - origin).dot(ray) < 0 and not bounds.has_point(point):
			continue
		var entry := Weapon.bounds_entry(origin, point, bounds.grow(4))
		if not entry.is_finite() or not field._clear_line(origin, enemy.at):
			continue
		var along := origin.distance_to(entry)
		if along >= nearest:
			continue
		nearest = along
		var midpoint := (bounds.get_center() - origin).dot(ray)
		distance = clampf(midpoint, along, origin.distance_to(point))
	var stop := distance
	if is_finite(nearest):
		var art := sprite(slot)
		var grip := 20.0 if art.get("family") == "two_spear" else 11.0
		var reach := (Weapon.blade_length(field._weapon_image(art), art) + grip) * Weapon.SCALE
		stop = maxf(0, minf(distance - reach, nearest - 12))
	var destination := origin + ray * stop
	var target := origin + ray * distance
	var valid: bool = destination.is_equal_approx(field._clamp_position(destination)) and field._open_segment(origin, destination) and field._clear_line(origin, target)
	return {"point": target, "travel": stop, "valid": valid}


func _init(field, skill: Dictionary, point: Vector2, slot: String, stats: Dictionary, level: int, travel: float) -> void:
	center = point
	# Both hits and the dash arrival keep the area confirmed at cast time.
	radius = field.skills.melee_radius(skill, slot)
	started = field.clock
	epoch = field.party.orders.epoch
	dash = skill.id == "dash_attack"
	arrival = travel / ActionFx.DASH_SPEED
	var multiplier: float = skill.multiplier + skill.additionalDamage * level
	_add_hand(slot, stats, multiplier)
	if not dash and slot == "left" and Game.dual_wielding() and kind("right") in KINDS:
		_add_hand("right", stats, multiplier)
	field.play_weapon_skill(slot, hands[0].kind, point, DURATION)
	# This timeline also drives spears whose ordinary thrust lasts only 460 ms.
	field.attack_duration = DURATION


func _add_hand(slot: String, stats: Dictionary, multiplier: float) -> void:
	hands.append({"kind": kind(slot), "power": maxf(1, Game.attack_power(stats, slot) * multiplier), "practiced": false})


func update_motion(field) -> void:
	if dash or returning or field.attack_elapsed < CHANGE_HAND:
		return
	returning = true
	if hands.size() == 2:
		field.attack_slot = "right"
		field.attack_kind = hands[1].kind
		field.attack_sprite = sprite("right")
		field.swing = Weapon.basic_swing(field.attack_sprite, DURATION)
	elif field.swing:
		field.swing.reverse_cut = true


# Map time onto the original melee gesture. The direction of the aimed ray
# determines where in the arc the blade makes contact, including diagonal cuts.
func phase(elapsed: float, swing: Weapon.Swing, aim: Vector2) -> float:
	var start := CHANGE_HAND if returning else 0.0
	var end := CHANGE_HAND if not dash and not returning else DURATION
	var contact := arrival if dash else (SECOND if returning else FIRST)
	var strike := Weapon.Thrust.END
	if swing:
		var angle := atan2(aim.y, absf(aim.x)) - Weapon.Swing.rest_angle(aim) - Weapon.APPROACH_ANGLE
		var ratio := clampf(angle / Weapon.CUT_ANGLE, 0, 1)
		if swing.reverse_cut:
			ratio = 1.0 - ratio
		# Invert smoothstep so contact, not the start of the swing, is on arrival.
		var progress := 0.5 - sin(asin(1.0 - 2.0 * ratio) / 3.0)
		strike = lerpf(swing.start, swing.end, progress)
	var continuous := swing != null and hands.size() == 1 and not dash
	if elapsed < contact:
		var ready := swing.start if continuous and returning else 0.0
		return lerpf(ready, strike, inverse_lerp(start, contact, elapsed))
	var finish := swing.linger if continuous and not returning else 1.0
	return lerpf(strike, finish, clampf(inverse_lerp(contact, end, elapsed), 0, 1))


func advance(field) -> void:
	if dash:
		return
	# Handle both deadlines even on a single long frame. Re-query occupants.
	while hits < 2 and field.clock - started + 0.000001 >= (FIRST if hits == 0 else SECOND):
		impact(field)


func impact(field) -> void:
	var hand := hands[mini(hits, hands.size() - 1)]
	for enemy in field.skills.melee_targets(center, radius):
		if field._airborne(enemy):
			continue
		var result: Dictionary = field._direct_hit(enemy, hand.power, false, 1.0, false, "normal", {}, epoch)
		if result.is_empty():
			continue
		if not hand.practiced:
			Game.practice(hand.kind, 1)
			hand.practiced = true
		if not dash:
			field.effects.back().at.x += -16 if hits == 0 else 16
			if hits == 0 and enemy.hp > 0:
				enemy.hit_until = field.clock + 0.10
		var bounds: Rect2 = field._enemy_bounds(enemy)
		var at := center + (bounds.get_center() - center).limit_length(radius - 12.0)
		field.action_fx.melee_hit(at, field.attack_direction, field.clock, hand.kind == "spear", center, radius)
	hits += 1
