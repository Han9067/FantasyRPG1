extends "res://scripts/field_heavy_swing.gd"

# The mace shares the axe's fan and single impact. D holds the weight behind
# the shoulder first, then stops the head low before lifting it back to rest.
const PUSH_TIME := 0.27


func _init(skill: Dictionary, scale_factor: float, ray: Vector2, power: float, order_epoch: int) -> void:
	super(skill, scale_factor, ray, power, order_epoch)
	contact = lerpf(start, end, 0.62)
	duration = end + (0.430 if heavy else 0.334)


func extension(t: float) -> float:
	var windup := start - (0.042 if heavy else 0.024)
	return smoothstep(0.0, windup, t) - smoothstep(end + 0.083, duration, t)


func drive(t: float) -> float:
	return smoothstep(lerpf(start, end, 0.04), lerpf(start, end, 0.69), t) \
		- smoothstep(end + 0.082, end + (0.391 if heavy else 0.301), t)


func pull(t: float) -> float:
	return extension(t) * (1.0 - smoothstep(lerpf(start, end, 0.095), lerpf(start, end, 0.55), t))


func step_offset(t: float) -> Vector2:
	var shift := (7.4 if heavy else 3.8) * drive(t) - (3.75 if heavy else 2.25) * pull(t)
	return (aim * shift).round() * Weapon.SCALE


func lean(t: float) -> Vector2:
	var forward := (3 if heavy else 2) * (drive(t) - pull(t))
	var bob := (1.1 if heavy else 0.5) * pull(t) + (2 if heavy else 1) * drive(t)
	return Vector2(-absf(aim.x) * forward, aim.y * forward + bob).round()


func cut_angle(progress: float) -> float:
	return deg_to_rad(lerpf(-154.0 if heavy else -144.0, 65.0 if heavy else 62.0, progress))


func grip_at(ray: Vector2, _progress: float, t: float) -> Vector2:
	var grip := Vector2(ray.x * (11.8 if heavy else 10.5), -2.0)
	grip.x += 1.45 + (2.3 + 3.6 * maxf(0, ray.y)) * drive(t) - 3.9 * pull(t)
	grip.y += (6.75 if heavy else 5.0) * minf(0, ray.y) + (3 if heavy else 2) * maxf(0, ray.y) - 3.7 * pull(t)
	return grip


# The push survives a later stun of the caster, but never a floor change.
# Keep the movement separate from status effects and the boss threat table.
class Push:
	var started: float
	var travel: Vector2
	var fraction := 0.0

	func _init(time: float, offset: Vector2) -> void:
		started = time
		travel = offset

	func age(now: float) -> float:
		return clampf((now - started) / PUSH_TIME, 0, 1)

	func advance(field, actor: Dictionary) -> bool:
		var t := age(field.clock)
		var next := 1.0 - pow(1.0 - t, 2.4)
		var from: Vector2 = actor.at
		var to: Vector2 = from + travel * (next - fraction)
		# Sweep the entire step, including a possible single-frame displacement.
		# Shorten the step along the ray instead of sliding around a wall.
		if not field._clamp_position(to).is_equal_approx(to) or not field._open_segment(from, to):
			var last := from
			for i in 8:
				var mid := last.lerp(to, 0.5)
				if mid.is_equal_approx(field._clamp_position(mid)) and field._open_segment(from, mid):
					last = mid
				else:
					to = mid
			actor.at = last
			return true
		actor.at = to
		fraction = next
		return t >= 1.0


static func can_push(field, enemy: Dictionary) -> bool:
	return not enemy.get("boss", false) and not field.TEST_BOSSES.has(enemy.kind) and not enemy.has("egg")


static func push(field, enemy: Dictionary, distance: float, delay: float, ray := Vector2.ZERO) -> void:
	if not can_push(field, enemy):
		return
	# A committed dash or spider charge writes absolute positions each frame.
	# Interrupt that movement so it cannot snap the target back after impact.
	if enemy.has("dash"):
		enemy.dash.length = 0.0
	if enemy.kind == "armored_spider" and enemy.has("animal_skills"):
		enemy.animal_skills.cancel()
	if ray.is_zero_approx():
		ray = field.position_on_map.direction_to(enemy.at)
		if ray.is_zero_approx():
			ray = field.attack_direction
	enemy.route.clear()
	enemy.repath_at = 0.0
	if not enemy.has("knockback"):
		field.skills.pushed.append(enemy)
	enemy.knockback = Push.new(field.clock - delay, ray * distance)
