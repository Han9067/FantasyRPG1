extends RefCounted

const FieldWeapon := preload("res://scripts/field_weapon.gd")
const MIN_RANGE := 200.0
const RANGE_PX := 500.0
const SPEED := 500.0
const COUNT := 5
const DAMAGE_FRACTION := 0.2
const WINDUP := 0.8
const INTERVAL := 0.2
const LAST_SHOT := WINDUP + (COUNT - 1) * INTERVAL
const LIFETIME := RANGE_PX / SPEED
const COOLDOWN := 5.0
const MOUTH := Vector2(-2, -24)
const PLAYER_CENTER := Vector2(0, -24)
# Relative hit area from the preview, including the 10px projectile radius.
const CONTACT := Rect2(-23, -29, 46, 58)

var started := -INF
var fired := 0
var shots: Array[Dictionary] = []
var origin := Vector2.ZERO
var previous_player := Vector2.ZERO
var previous_time := 0.0
static var frames: Array[Texture2D] = []


func _init() -> void:
	if frames.is_empty():
		frames.append(_sprite(["kk", "lb", "dk"]))
		frames.append(_sprite([".kk.", "kllk", "kbdk", ".kk."]))
		frames.append(_sprite(["..kk..", ".kllk.", "klbbbk", "kbbbdk", ".kddk.", "..kk.."]))
		frames.append(_sprite([
			"..kkkk..", ".kllllk.", "klwbbbbk", "klbbbbbk",
			"kbbbbbdk", "kbbbbddk", ".kddddk.", "..kkkk.."]))
		frames.append(_sprite([
			"...kkkk...", "..kllllk..", ".klwwbbbk.", "klwwbbbbbk", "klbbbbbbbk",
			"kbbbbbbbdk", "kbbbbbbddk", ".kbbbdddk.", "..kddddk..", "...kkkk..."]))


static func _sprite(rows: Array) -> Texture2D:
	var palette := {"k": Color("#183951"), "d": Color("#3688bb"), "b": Color("#65b9df"),
		"l": Color("#b2e9fa"), "w": Color("#e4faff")}
	var image := Image.create(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in image.get_width():
			image.set_pixel(x, y, palette.get(rows[y][x], Color.TRANSPARENT))
	return ImageTexture.create_from_image(image)


func begin(feet: Vector2, player: Vector2, now: float) -> void:
	started = now
	fired = 0
	origin = feet.round() + MOUTH
	previous_player = player + PLAYER_CENTER
	previous_time = now
	shots.clear()


func _player_at(time: float, current: Vector2, now: float) -> Vector2:
	if now <= previous_time:
		return current
	return previous_player.lerp(current, clampf((time - previous_time) / (now - previous_time), 0, 1))


# Sample aim once at each scheduled release. Sweep relative to the moving player so
# a slow browser frame cannot merge two releases or let a shot skip the hit area.
func advance(player: Vector2, now: float) -> Array[float]:
	var current := player + PLAYER_CENTER
	var hits: Array[float] = []
	while fired < COUNT:
		var release := started + WINDUP + fired * INTERVAL
		if release > now + 0.000001:
			break
		var aim := _player_at(release, current, now)
		var direction := origin.direction_to(aim)
		if direction == Vector2.ZERO:
			direction = Vector2.RIGHT
		shots.append({"start": release, "velocity": direction * SPEED, "at": origin})
		fired += 1
	for index in range(shots.size() - 1, -1, -1):
		var shot := shots[index]
		var start := maxf(previous_time, shot.start)
		var end := clampf(now, shot.start, shot.start + LIFETIME)
		var from: Vector2 = shot.at - _player_at(start, current, now)
		shot.at = origin + shot.velocity * (end - shot.start)
		var to: Vector2 = shot.at - _player_at(end, current, now)
		var entry := FieldWeapon.bounds_entry(from, to, CONTACT)
		if entry.is_finite():
			var fraction := from.distance_to(entry) / maxf(0.000001, from.distance_to(to))
			hits.append(lerpf(start, end, fraction))
			shots.remove_at(index)
		elif now >= shot.start + LIFETIME:
			shots.remove_at(index)
	previous_player = current
	previous_time = now
	hits.sort()
	return hits


func _stamp(canvas: Node2D, at: Vector2, frame: int) -> void:
	var image := frames[frame]
	canvas.draw_texture_rect(image, Rect2(at - image.get_size(), image.get_size() * 2), false)


func draw_charge(canvas: Node2D, now: float) -> void:
	var age := now - started
	if age < WINDUP:
		var frame := mini(4, floori(age * 5 / WINDUP))
		if frame < 4:
			var offset := Vector2([26, 20, 16, 12][frame], -2 * (3 - frame))
			for side in [-1, 1]:
				var corner := origin + Vector2(offset.x * side, offset.y) - Vector2(2, 2)
				canvas.draw_rect(Rect2(corner, Vector2(4, 4)), Color("#183951"))
				canvas.draw_rect(Rect2(corner, Vector2(4, 2)), Color("#b2e9fa"))
		_stamp(canvas, origin, frame)
	elif fired < COUNT:
		var p := fposmod(age - WINDUP, INTERVAL) / INTERVAL
		if p > 0.28:
			_stamp(canvas, origin, 1 if p < 0.52 else (2 if p < 0.77 else 3))


func draw_shots(canvas: Node2D) -> void:
	for shot: Dictionary in shots:
		_stamp(canvas, origin + ((shot.at - origin) / 2).round() * 2, 4)
