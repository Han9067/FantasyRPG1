extends RefCounted

const ID := "slashing_wave"
const Fx := preload("res://scripts/field_slashing_wave_fx.gd")
const Melee := preload("res://scripts/field_melee_skill.gd")
const Sweep := preload("res://scripts/field_line_sweep.gd")
const FLIGHT := 0.565
const SWING := 0.60

var launched := false
var weapon: String
var _start: Vector2
var _ray: Vector2
var _width: float
var _distance: float
var _damage: float
var _epoch: int
var _cast: float
var _windup: float
var _tip: float
var _flight: float
var _launch: float
var _sweep := Sweep.new()
var _fx := Fx.new()
var _sparks: Array[Dictionary] = []


static func reach(field, ray: Vector2, maximum: float) -> float:
	var length := Sweep.path_length(field, field.position_on_map, ray, maximum)
	return length if length >= 8.0 else 0.0


func _init(field, slot: String, ray: Vector2, length: float, width: float, damage: float) -> void:
	weapon = Game.item_at_slot(slot).type
	_start = field.position_on_map
	_ray = ray
	_distance = length
	_width = width
	_damage = damage
	_epoch = field.party.orders.epoch
	_cast = field.clock
	var heavy := Melee.two_handed(slot)
	_windup = 0.19 if heavy else 0.09
	_launch = _cast + _windup
	# Start at the blade tip. The first sweep still includes enemies next to the caster.
	_tip = minf(58.0 if heavy else 45.0, length)
	var speed := (float(Game.data.active[ID].castDistance) - _tip) / FLIGHT
	_flight = maxf(0.001, (length - _tip) / speed)
	field.play_weapon_skill(slot, "sword", field._weapon_center(Game.player.appearance.weapon) + ray * 300.0, SWING)
	if field.swing:
		field.swing.wave = true


func step_offset(now: float) -> Vector2:
	var t := now - _cast
	return (_ray * 7.0 * (smoothstep(0.02, _windup, t) - smoothstep(0.21, 0.51, t))).round()


func _front(now: float) -> float:
	return lerpf(_tip, _distance, clampf((now - _launch) / _flight, 0.0, 1.0))


func advance(field) -> bool:
	var now: float = field.clock
	if now < _launch:
		return false
	launched = true
	for enemy in _sweep.advance(field, _start, _ray, _front(now), _width):
		var impact: Dictionary = field._direct_hit(enemy, _damage, false, 1.0, false, "normal", {}, _epoch)
		if impact.is_empty():
			continue
		if _sweep.hit.is_empty():
			Game.practice("sword", 1)
		_sweep.hit.append(enemy)
		_sparks.append({"at": field._enemy_bounds(enemy).get_center(), "time": now})
	return now >= _launch + _flight + Fx.FADE_DURATION


func draw(canvas: CanvasItem, now: float) -> void:
	_fx.draw(canvas, _start, _ray, _front(now), _width, now - _launch, _flight)
	for spark in _sparks:
		_fx.draw_hit(canvas, spark.at, _ray, now - spark.time)
