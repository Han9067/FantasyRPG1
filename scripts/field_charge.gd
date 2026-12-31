extends RefCounted

const Weapon := preload("res://scripts/field_weapon.gd")
const Fx := preload("res://scripts/field_action_fx.gd")
const ID := "charge"
const OUT := 0.225
const RUSH := 0.48
const RAMP := 0.08
const FINISH := OUT + RUSH
const RETRACT := FINISH + 0.04
const DURATION := RETRACT + (1.0 - Weapon.Thrust.RELEASE) * Weapon.Thrust.DURATION
const EPS := 0.0001

var start: Vector2
var ray: Vector2
var distance: float
var width: float
var weapon: String
var damage: float
var started: float
var epoch: int
var traveled := 0.0
var _tip: float
var _front := -1.0
var _tracked: Array[Dictionary] = []
var _offsets: Array[Vector2] = []
var _hit: Array[Dictionary] = []
var _trail := Fx.new()


# Test the entire ray, not only the endpoint. Never slide sideways at a corner.
static func path_length(field, origin: Vector2, direction: Vector2, maximum: float) -> float:
	if direction.is_zero_approx() or maximum <= 0.0:
		return 0.0
	var low := 0.0
	var high := maximum
	var length := high
	for i in 13:
		var point := origin + direction * length
		if field._clamp_position(point) == point and field._open_segment(origin, point) and field._passable(point):
			if i == 0:
				return length
			low = length
		else:
			high = length
		length = (low + high) * 0.5
	return low


func _init(field, slot: String, direction: Vector2, reach: float, breadth: float, power: float) -> void:
	weapon = Game.item_at_slot(slot).type
	start = field.position_on_map
	ray = direction
	distance = reach
	width = breadth
	damage = power
	started = field.clock
	epoch = field.party.orders.epoch
	var pivot: Vector2 = field._weapon_center(Game.player.appearance.weapon)
	field.play_weapon_skill(slot, "spear", pivot + ray * distance, DURATION)
	field.attack_duration = DURATION
	field.walk_target = Vector2(-1, -1)
	field.waypoints.clear()
	var sprite: Dictionary = field.attack_sprite
	_tip = (Weapon.Thrust.reach(Weapon.Thrust.END) + Weapon.blade_length(field._weapon_image(sprite), sprite)) * Weapon.SCALE
	_trail.dash_direction = ray
	_trail.dash_facing = field.facing
	_trail.silhouette = field.AdventurerPreview.body_mask(Game.player.appearance, 1)


# Map onto the ordinary spear gesture. Keep both palms and the white streak
# fully extended until the run has ended, then resume the ordinary retract.
func phase(elapsed: float) -> float:
	if elapsed < OUT:
		return Weapon.Thrust.END * smoothstep(0.0, OUT, elapsed)
	if elapsed < RETRACT:
		return 0.185 / Weapon.Thrust.DURATION
	return minf(1.0, Weapon.Thrust.RELEASE + (elapsed - RETRACT) / Weapon.Thrust.DURATION)


func driving(elapsed: float) -> bool:
	return elapsed >= OUT - 0.026 and elapsed < FINISH


# Integrate a trapezoidal speed curve so a slow frame cannot shorten the run.
func _distance_at(t: float) -> float:
	var speed := distance / (RUSH - RAMP)
	if t <= 0:
		return 0.0
	if t >= RUSH:
		return distance
	if t < RAMP:
		return speed * t * t / (2.0 * RAMP)
	if t > RUSH - RAMP:
		return distance - speed * (RUSH - t) * (RUSH - t) / (2.0 * RAMP)
	return speed * (t - RAMP * 0.5)


func move(field) -> void:
	var elapsed: float = field.attack_elapsed
	if elapsed < OUT:
		return
	traveled = _distance_at(elapsed - OUT)
	field.position_on_map = start + ray * traveled
	var front := minf(distance, traveled + _tip)
	if front <= _front:
		return
	# Enemy movement happens after the player tick. Compare their positions
	# relative to the tip on both frames, so a charging enemy cannot skip it.
	var contacts: Array[Dictionary] = []
	var next_offsets: Array[Vector2] = []
	for i in field.enemies.size():
		var enemy: Dictionary = field.enemies[i]
		var offset: Vector2 = enemy.at - start
		next_offsets.append(offset)
		if enemy.hp <= 0 or field._airborne(enemy) or enemy in _hit:
			continue
		var along := offset.dot(ray)
		if along < -EPS or along > front + EPS:
			continue
		# A summon can disappear or be added mid-run. A new enemy has no
		# history and must be in the newly swept strip to count.
		var index: int = i if i < _tracked.size() and is_same(_tracked[i], enemy) else _tracked.find(enemy)
		var previous := _offsets[index] if index >= 0 else offset
		var gap := previous.dot(ray) - _front
		if gap <= EPS:
			continue
		var crossing := previous.lerp(offset, gap / (gap + maxf(0.0, front - along)))
		if absf(crossing.cross(ray)) > width * 0.5 + EPS:
			continue
		if field._open_segment(start, enemy.at) and field._clear_line(start, enemy.at):
			contacts.append(enemy)
	_tracked.assign(field.enemies)
	_offsets = next_offsets
	_front = front
	# A single long frame may include multiple contacts in reverse spawn order.
	if contacts.size() > 1:
		contacts.sort_custom(func(a: Dictionary, b: Dictionary): return ray.dot(a.at) < ray.dot(b.at))
	for enemy in contacts:
		var result: Dictionary = field._direct_hit(enemy, damage, false, 1.0, false, "normal", {}, epoch)
		if result.is_empty():
			continue
		if _hit.is_empty():
			Game.practice("spear", 1)
		_hit.append(enemy)
		field.action_fx.thrust_hit(enemy.at + Vector2.UP * 22, ray, field.clock, true)


static func draw_range(view: Node2D, origin: Vector2, direction: Vector2, reach: float, breadth: float, now: float, opacity := 1.0) -> void:
	if reach <= 0.0 or opacity <= 0.0:
		return
	var box := Rect2(0, -breadth * 0.5, reach, breadth)
	var fade := Color(1, 1, 1, opacity)
	view.draw_set_transform(origin, direction.angle())
	view.draw_rect(box, Color("#d943434d") * fade)
	view.draw_rect(box, Color("#ff5a52cc") * fade, false, 2)
	for i in 3:
		var x := reach - 16.0 - 10.0 * i
		if x < 8:
			break
		var tint := Color("#ffe2b2", opacity * (0.50 + 0.45 * pow(cos(now * 6 - i * 0.75), 2.0)))
		view.draw_polyline(PackedVector2Array([Vector2(x - 8, -12), Vector2(x, 0), Vector2(x - 8, 12)]), tint, 2)
	view.draw_set_transform(Vector2.ZERO)


func draw_ground(view: Node2D, now: float) -> void:
	var elapsed := now - started
	if elapsed < OUT:
		draw_range(view, start, ray, distance, width, now, 1.0 - smoothstep(0.0, OUT, elapsed))
		return
	var t := elapsed - OUT
	# Sample the same curve as movement, including acceleration at both ends.
	for i in 17:
		var stamp := i * 0.03
		var age := t - stamp
		if age < 0 or age >= Fx.DUST_LIFE:
			continue
		var at := (start + ray * _distance_at(stamp)).round()
		if age < 0.139 and i > 0 and i < 15 and _trail.silhouette:
			var tint := Color("#fff6d6", 0.41 * (1.0 - age / 0.139))
			view.draw_set_transform(at, 0, Vector2(-_trail.dash_facing, 1) * Weapon.SCALE)
			view.draw_texture(_trail.silhouette, -_trail.silhouette.get_size() * Vector2(0.5, 1), tint)
			view.draw_set_transform(Vector2.ZERO)
		if i % 2 == 0:
			_trail._draw_dust(view, at, age, i)
	if t < RUSH + RAMP:
		var speed := smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(RUSH - RAMP, RUSH + RAMP, t))
		view.draw_set_transform(start + ray * traveled + Vector2.UP * 21, ray.angle())
		for i in 7:
			var f := fmod(t * 5.5 + 0.371 * i, 1.0)
			var opacity := sin(f * PI) * speed
			var head := Vector2(12 + 8 * (i % 3) - 102 * f, (-1 if i % 2 else 1) * (10 + 3 * i))
			var tail := head + Vector2.LEFT * (17 + 19 * (i % 3)) * opacity
			view.draw_line(head.round(), tail.round(), Color("#fffbdc", opacity * 0.91), 2)
		view.draw_set_transform(Vector2.ZERO)
