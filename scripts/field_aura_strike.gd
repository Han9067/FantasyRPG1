extends "res://scripts/field_heavy_swing.gd"

# The arm recovers independently of the projectiles. Keep the launch geometry
# and damage fixed even if the adventurer moves or switches hands afterwards.
const AXE := "axe_throw"
const WAVE := "swing_wave"
const Fx := preload("res://scripts/field_aura_strike_fx.gd")
const Sweep := preload("res://scripts/field_line_sweep.gd")
const Push := preload("res://scripts/field_knockback_swing.gd")
const AXE_SPEED := 445.0
const WAVE_SPEED := 263.0 / 0.324
const ICE_TRAIL := [Color("#064fc6"), Color("#1685fa"), Color("#b9f5ff"), Color("#e4ffff")]

class Lane:
	var start: Vector2
	var ray: Vector2
	var length: float
	var index: int
	var sweep := Sweep.new()
	var dist := 0.0
	var ended := INF

	func _init(origin: Vector2, direction: Vector2, distance: float, number: int) -> void:
		start = origin
		ray = direction
		length = distance
		index = number

var weapon: String
var _axe: bool
var _tip: Vector2
var _angle := 0.54
var _side: int
var _feet: Vector2
var _origin: Vector2
var _release: float
var _lanes: Array[Lane] = []
var _hits: Array[Dictionary] = []
var _fade_end := 0.0


# Red guides and actual travel use the same three separate wall tests.
# The centre lane also covers the distance from the caster to the weapon.
static func lanes(field, skill: Dictionary, ray: Vector2, scale_factor: float) -> Array[Lane]:
	var axe: bool = skill.id == AXE
	var heavy_weapon := scale_factor > 1.0
	var tip := (74.0 if heavy_weapon else 54.0) if axe else (62.0 if heavy_weapon else 52.0)
	var from: Vector2 = field.position_on_map
	var offset := Sweep.path_length(field, from, ray, tip)
	var result: Array[Lane] = []
	if offset < 8.0:
		return result
	var origin := from + ray * offset
	var spread := deg_to_rad(skill.get("spreadDegrees", 0.0))
	var flanks := 1 if axe else 0
	for i in range(-flanks, flanks + 1):
		var d := ray.rotated(spread * i)
		var length := 0.0
		if offset >= tip:
			length = Sweep.path_length(field, origin, d, skill.castDistance - offset)
		if i == 0 or length > 0.0:
			result.append(Lane.new(origin, d, length, i))
	return result


static func draw_guides(field, skill: Dictionary, ray: Vector2, scale_factor: float) -> void:
	var paths := lanes(field, skill, ray, scale_factor)
	for lane in paths:
		Fx.draw_lane(field.world_view, lane.start, lane.ray, lane.length, skill.width * scale_factor, skill.id == AXE)
	if skill.id == AXE and not paths.is_empty():
		Fx.draw_origin(field.world_view, paths[0].start)


func _init(field, skill: Dictionary, slot: String, scale_factor: float, ray: Vector2, power: float, paths: Array[Lane]) -> void:
	super(skill, scale_factor, ray, power, field.party.orders.epoch)
	_axe = skill.id == AXE
	_feet = field.position_on_map
	_lanes = paths
	_origin = paths[0].start
	weapon = Game.item_at_slot(slot).type
	start = (0.285 if heavy else 0.201) + (0.0 if _axe else 0.07)
	end = start + (0.230 if heavy else 0.192)
	duration = end + (0.37 if _axe else 0.48)
	contact = lerpf(start, end, 0.587) if _axe else end - 0.006
	_release = field.clock + contact
	field.play_weapon_skill(slot, skill.requiredWeapon, field._weapon_center(Game.player.appearance.weapon) + ray * 300.0, duration)
	field.attack_duration = duration
	_side = field.facing
	var sprite: Dictionary = field.attack_sprite
	var art: Texture2D = field._weapon_image(sprite)
	if not art:
		return
	var x := floorf(art.get_width() * 0.5) - Weapon.visible_rect(art).position.x - 1.5
	_tip = Vector2(x if _axe else 1.0, 3.0 - Weapon.blade_length(art, sprite))
	if not _axe:
		# Fit the mace to the ground in the local swing plane, then rotate it.
		aim = Vector2.RIGHT
		var center: Vector2 = field._weapon_center(sprite) + step_offset(contact)
		var low := -0.23
		var high := 1.15
		for k in 14:
			_angle = (low + high) * 0.5
			if (cut_pose(center, 1, contact) * _tip).y > _feet.y:
				high = _angle
			else:
				low = _angle
		aim = ray


func cut_angle(p: float) -> float:
	var initial := deg_to_rad(-152.0 if heavy else -145.0)
	return lerpf(initial, deg_to_rad(65.0 if heavy else 62.0) if _axe else _angle, p)


func extension(t: float) -> float:
	return smoothstep(0, start, t) - smoothstep(end + (0.045 if _axe else 0.12), duration, t)


func drive(t: float) -> float:
	return smoothstep(start, lerpf(start, end, 0.67), t) - smoothstep(end + (0.03 if _axe else 0.11), duration, t)


func mace_palette() -> Array:
	return ICE_TRAIL


func axe_palette(head: float) -> Array:
	return [Color("#0754db"), Color("#148cff"), Color("#7adcff").lerp(Color("#b8f0ff"), head), Color("#8fe6ff")]


func draw_trail(canvas: CanvasItem, center: Vector2, facing: int, t: float, current: Transform2D,
		art: Texture2D, sprite: Dictionary) -> void:
	super.draw_trail(canvas, center, facing, t, current, art, sprite)
	Fx.coat(canvas, current * _tip, t, start, contact)


# The swing only launches the lanes. Its normal fan must never deal damage.
func advance(field) -> void:
	if field.clock >= _release:
		struck = true


func advance_flight(field) -> bool:
	var now: float = field.clock
	var age := now - _release
	var speed := AXE_SPEED if _axe else WAVE_SPEED
	for lane in _lanes:
		if is_finite(lane.ended):
			continue
		lane.dist = minf(lane.length, speed * age)
		var from := _feet if lane.index == 0 else _origin
		var gap := from.distance_to(_origin)
		for enemy in lane.sweep.advance(field, from, lane.ray, gap + lane.dist, reach):
			var impact: Dictionary = field._direct_hit(enemy, damage, false, 1.0, false, "normal", {}, epoch)
			if impact.is_empty():
				continue
			if _hits.is_empty():
				Game.practice(definition.requiredWeapon, 1)
			lane.sweep.hit.append(enemy)
			_hits.append({"at": field._enemy_bounds(enemy).get_center(), "time": now, "ray": lane.ray})
			_fade_end = maxf(_fade_end, now + Fx.HIT_DURATION)
			var along := clampf(lane.ray.dot(enemy.at - _origin), 0.0, lane.dist)
			if _axe:
				lane.dist = along
				lane.ended = now
				break
			if enemy.hp > 0:
				Push.push(field, enemy, definition.knockbackDistance, maxf(0.0, age - along / speed), lane.ray)
		if lane.dist >= lane.length:
			lane.ended = now
		if is_finite(lane.ended):
			_fade_end = maxf(_fade_end, now + (Fx.AXE_FADE if _axe else Fx.WAVE_FADE))
	for lane in _lanes:
		if not is_finite(lane.ended):
			return false
	return now >= _fade_end


func draw_ground(canvas: CanvasItem, now: float) -> void:
	for lane in _lanes:
		if not _axe:
			Fx.wave_ground(canvas, _origin, aim, lane.length, reach, now - _release, lane.length / WAVE_SPEED)
		elif not is_finite(lane.ended):
			Fx.axe_ground(canvas, _origin + lane.ray * lane.dist)


func draw(canvas: CanvasItem, now: float) -> void:
	for lane in _lanes:
		if _axe:
			Fx.axe_front(canvas, _origin, lane.ray, lane.dist, lane.index * _side, heavy, now - _release, now - lane.ended, _side)
		else:
			Fx.wave_front(canvas, _origin, aim, lane.length, reach, now - _release, lane.length / WAVE_SPEED)
	for hit in _hits:
		Fx.draw_hit(canvas, hit.at, hit.ray, now - hit.time, _axe)
