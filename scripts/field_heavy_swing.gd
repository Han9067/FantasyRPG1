extends RefCounted

# Shared downstroke for axes and maces. The fan and fixed circle both
# use the equipped hand, blade dimensions and the same mirrored trail.
const Weapon := preload("res://scripts/field_weapon.gd")
const PIVOT := Vector2(0, -12)
const FADE := 0.086
const BLUE := [Color("#4388bf"), Color("#a0deed"), Color("#e0fcff"), Color("#aff0ff")]

var definition: Dictionary
var heavy: bool
var aim: Vector2
var reach: float
var half_angle: float
var damage: float
var epoch: int
var start: float
var end: float
var duration: float
var contact: float
var struck := false


func _init(skill: Dictionary, scale_factor: float, ray: Vector2, power: float, order_epoch: int) -> void:
	definition = skill
	heavy = scale_factor > 1.0
	aim = ray
	if skill.has("radius"):
		reach = skill.radius * scale_factor
	else:
		reach = skill.width * scale_factor
		if skill.has("height") or skill.has("angle"):
			half_angle = aperture(skill)
	damage = power
	epoch = order_epoch
	var middle := 23.0 / 60 if heavy else 0.25
	var span := 0.240 if heavy else 0.188
	start = middle - span * 0.5
	end = middle + span * 0.5
	contact = middle + span * 0.069
	duration = end + (0.325 if heavy else 0.252)


# The sheet specifies radial depth and the chord between the two outer tips.
static func aperture(skill: Dictionary) -> float:
	if skill.has("angle"):
		return deg_to_rad(skill.angle * 0.5)
	return asin(skill.height / (2.0 * skill.width))


static func draw_aim(canvas: CanvasItem, origin: Vector2, ray: Vector2, skill: Dictionary, scale_factor: float,
		fill := Color("#d943434d"), edge := Color("#ff5a52ef")) -> void:
	var half := aperture(skill)
	var length: float = (skill.radius if skill.has("radius") else skill.width) * scale_factor
	var outline := PackedVector2Array([origin])
	for i in 65:
		outline.append(origin + ray.rotated(lerpf(-half, half, i / 64.0)) * length)
	canvas.draw_colored_polygon(outline, fill)
	outline.append(origin)
	canvas.draw_polyline(outline, edge, 2)


# If the closest point on a body misses the angle, a partial overlap must
# cross one of the two radial edges. This also catches large bosses at the rim.
func contact_point(origin: Vector2, body: Rect2) -> Vector2:
	return fan_contact(origin, body, aim, reach, half_angle)


static func fan_contact(origin: Vector2, body: Rect2, ray: Vector2, radius: float, half: float) -> Vector2:
	var nearest := origin.clamp(body.position, body.end)
	var delta := nearest - origin
	if delta.length_squared() > radius * radius:
		return Vector2.INF
	if ray.dot(delta) >= delta.length() * cos(half):
		return nearest
	for angle in [-half, half]:
		var edge := Weapon.bounds_entry(origin, origin + ray.rotated(angle) * radius, body)
		if edge.is_finite():
			return edge
	return Vector2.INF


func advance(field) -> void:
	if struck or field.attack_elapsed < contact:
		return
	struck = true
	var origin: Vector2 = field.position_on_map + PIVOT
	var practice := {"earned": false}
	for enemy: Dictionary in field.enemies:
		if enemy.hp <= 0 or field._airborne(enemy):
			continue
		var body: Rect2 = field._enemy_bounds(enemy)
		var at := contact_point(origin, body)
		if at.is_finite() and field._clear_line(field.position_on_map, enemy.at):
			var delta := body.get_center() - origin
			if delta.length() <= reach and aim.dot(delta) >= delta.length() * cos(half_angle):
				at = body.get_center()
			field.skills.hit(enemy, definition, damage, practice, epoch, at)


func extension(t: float) -> float:
	return smoothstep(0.0, start, t) - smoothstep(end + 0.045, duration, t)


func drive(t: float) -> float:
	return smoothstep(start, lerpf(start, end, 0.63), t) - smoothstep(end + 0.03, duration, t)


func pull(t: float) -> float:
	return smoothstep(0.0, start, t) * (1.0 - smoothstep(start, lerpf(start, end, 0.49), t))


# Shift the drawn sprite with the weight transfer, leaving the collision
# body and attack area on the player's actual position.
func step_offset(t: float) -> Vector2:
	var shift := (6.3 if heavy else 2.9) * drive(t) - (3.25 if heavy else 1.8) * pull(t)
	return (aim * shift).round() * Weapon.SCALE


func lean(t: float) -> Vector2:
	var forward := drive(t) * (3 if heavy else 2) - pull(t) * (2 if heavy else 1)
	return Vector2(-absf(aim.x) * forward, aim.y * forward + drive(t)).round()


# Work in right-facing sprite coordinates, then mirror both the axe and the
# trail. The attacking hand follows the cursor even on a vertical swing.
func cut_angle(progress: float) -> float:
	return deg_to_rad(lerpf(-152.0 if heavy else -145.0, 82.0 if heavy else 77.0, progress))


func grip_at(ray: Vector2, progress: float, t: float) -> Vector2:
	var grip := ray * (Vector2(12.1, 6.6) if heavy else Vector2(10.5, 5))
	grip.x += 2.0 * (1.0 - progress) + 2.2 * drive(t)
	grip.y += (1.7 if heavy else 0.7) * pull(t) - 0.5
	return grip


func cut_pose(center: Vector2, facing: int, t: float) -> Transform2D:
	var progress := smoothstep(start, end, t)
	var ray := Vector2.from_angle(cut_angle(progress))
	var grip := grip_at(ray, progress, t)
	var rotation := atan2(aim.y, absf(aim.x))
	var mirror := Vector2(facing, 1) * Weapon.SCALE
	ray = ray.rotated(rotation)
	return Transform2D(-ray.orthogonal() * mirror, -ray * mirror, center + grip.rotated(rotation) * mirror)


func pose(rest: Transform2D, center: Vector2, facing: int, t: float) -> Transform2D:
	var cut := cut_pose(center, facing, t)
	var weight := extension(t)
	# Unwrap the return stroke. A shortest-path rotation past 180 degrees
	# would pull the axe back through the face instead of lifting it in front.
	var idle := atan2(-rest.y.y, -rest.y.x * facing)
	var angle := cut_angle(smoothstep(start, end, t)) + atan2(aim.y, absf(aim.x))
	var y := rest.y.rotated((angle - idle) * facing * weight)
	return Transform2D(y.orthogonal() * facing, y, rest.origin.lerp(cut.origin, weight))


func mace_palette() -> Array:
	return BLUE


func axe_palette(head: float) -> Array:
	return [Color("#ce1637"), Color("#ff5269"), Color("#ff938e").lerp(Color.WHITE, head), Color("#ffdaeb")]


func draw_trail(canvas: CanvasItem, center: Vector2, facing: int, t: float, current: Transform2D,
		art: Texture2D, sprite: Dictionary) -> void:
	if t <= start or t >= end + FADE:
		return
	var head := smoothstep(start, end, t)
	var fade := smoothstep(end + 0.007, end + FADE, t)
	var strength := smoothstep(0.03, 0.34, head) * (1.0 - fade)
	if strength < 0.035:
		return
	# Follow the visible weapon head in its mirrored grip coordinates.
	var mace: bool = definition.requiredWeapon == "mace"
	var width := floorf(art.get_width() * 0.5) - Weapon.visible_rect(art).position.x
	var blade := Vector2(width - 1.5, 2.5 - Weapon.blade_length(art, sprite))
	var span := 0.69
	var thickness := 12.8 if heavy else 10.7
	if mace:
		blade.x = clampf(blade.x, 0.5, 3.5)
		var aura: bool = definition.get("usesAura", false)
		span = deg_to_rad(0.98 * 159 if aura else 0.86 * 144) / (cut_angle(1.0) - cut_angle(0.0))
		thickness = (12.0 if heavy else 10.3) if aura else (8.76 if heavy else 7.3)
	var tail := maxf(0, head - span * (1.0 - fade * 0.91))
	thickness *= 0.36 + 0.64 * strength
	var steps := maxi(2, ceili(190 * (head - tail)))
	var edge := PackedVector2Array()
	var ribbon := PackedVector2Array()
	var core := PackedVector2Array()
	var streak := PackedVector2Array()
	for i in steps + 1:
		var u := float(i) / steps
		var q := lerpf(tail, head, u)
		# Inverse smoothstep distributes the samples uniformly along the arc.
		var age := lerpf(start, end, 0.5 - sin(asin(1.0 - 2.0 * q) / 3.0))
		var sample := current if i == steps else cut_pose(center, facing, age)
		var point := sample * blade
		var across := sample.y * thickness * (0.83 + 0.17 * sin(PI * u))
		var taper := 1.0 - smoothstep(0.78, 1.0, u)
		var outside := point - across * (0.43 * taper)
		var inside := point + across * (0.57 * taper)
		inside = outside.lerp(inside, smoothstep(0.0, 0.39 if mace else 0.28, u))
		edge.append(outside.round())
		edge.append(inside.round())
		ribbon.append(outside.lerp(inside, 0.09).round())
		ribbon.append(outside.lerp(inside, 0.90).round())
		if u > 0.06:
			core.append(outside.lerp(inside, 0.16).round())
			core.append(outside.lerp(inside, 0.77 * smoothstep(0.06, 0.3, u) + 0.08).round())
		if mace and u > 0.14 and u < 0.81:
			var glint := sin(PI * (u - 0.14) / 0.67)
			streak.append((outside - across * 0.22 * glint).round())
			streak.append((outside - across * 0.36 * glint).round())
		elif not mace and u < 0.38:
			var flare := 1.0 - u / 0.38
			streak.append((point + across * 0.35 * flare).round())
			streak.append((point + across * (0.35 * flare + 0.24 * sin(PI * flare))).round())
	var tint := Color(1, 1, 1, sqrt(strength))
	var palette := mace_palette() if mace else axe_palette(smoothstep(0.21, 0.67, head))
	canvas.draw_multiline(edge, palette[0] * tint, 3)
	canvas.draw_multiline(ribbon, palette[1] * tint, 3)
	canvas.draw_multiline(core, palette[2] * tint, 3)
	if not streak.is_empty():
		canvas.draw_multiline(streak, palette[3] * tint, 2)
