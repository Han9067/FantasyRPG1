extends RefCounted

const Humanoid := preload("res://scripts/field_humanoid.gd")
const Weapon := preload("res://scripts/field_weapon.gd")
const ATLAS := preload("res://resource/Sprites/VFX/monster/knight_crescent.png")
const BURST_INTERVAL := 22.0 / 60.0
const FLURRY_INTERVAL := 5.0 / 60.0
const AIM_LOCK := 0.1
const RECOVERY := 0.85 # Time from the final release to the next action.
const SPREAD := PI / 10.0
const SPEED := 480.0
const LIFETIME := 1.25
const OFFSET := 41.0
const BURST_COOLDOWN := 5.0
const FLURRY_COOLDOWN := 10.0

var burst_ready := 0.0
var flurry_ready := 0.0
var casting := false
var radial := false
var origin := Vector2.ZERO
var release := 0.0
var interval := 0.0
var fired := 0
var directions: Array[Vector2] = []
var shots: Array[Dictionary] = []
var previous := 0.0
var targets: Array[Dictionary] = []


func try_skill(field: Control, actor: Dictionary, gap: float) -> bool:
	if casting or not shots.is_empty() or gap > 540.0:
		return false
	var now: float = field.clock
	var injured: bool = actor.hp * 2 <= Game.data.monsters[actor.kind].max
	# At range, keep the aimed volley available even after the second phase begins.
	if gap >= 180.0 and now >= burst_ready:
		radial = false
		burst_ready = now + BURST_COOLDOWN
		interval = BURST_INTERVAL
		release = now + 0.85
		directions.clear()
		directions.resize(randi_range(1, 3))
	elif injured and now >= flurry_ready:
		radial = true
		flurry_ready = now + FLURRY_COOLDOWN
		interval = FLURRY_INTERVAL
		release = now + 1.1
		_scatter(randi_range(8, 10))
	else:
		return false
	origin = actor.at
	casting = true
	previous = now
	fired = 0
	var body: Humanoid = actor.humanoid
	body.walking = false
	body.motion = 0.0
	body.facing = -1 if field.position_on_map.x < origin.x else 1
	actor.route.clear()
	actor.repath_at = 0.0
	targets.assign([{"ally": {}, "at": field.position_on_map}])
	for ally: Dictionary in field.field_companions:
		if ally.hp > 0:
			targets.append({"ally": ally, "at": ally.at})
	return true


func _scatter(count: int) -> void:
	# One jittered direction per sector prevents duplicates and large empty arcs.
	directions.clear()
	var phase := randf_range(-PI, PI)
	for i in count:
		directions.append(Vector2.from_angle(phase + TAU * (i + randf_range(-0.22, 0.22)) / count))
	directions.shuffle()


func _cast(field: Control, actor: Dictionary) -> void:
	var now: float = field.clock
	var body: Humanoid = actor.humanoid
	if actor.get("status", {}).get("type", "") == "기절":
		casting = false
		body.stop_attack()
		return
	# Lock each aimed swing separately. A late frame can cross several releases.
	while fired < directions.size():
		var when := release + interval * fired
		if now < when - AIM_LOCK:
			break
		if not radial and directions[fired].is_zero_approx():
			var aim := origin.direction_to(field.position_on_map)
			directions[fired] = Vector2.RIGHT * body.facing if aim.is_zero_approx() else aim
		if now < when:
			break
		var ray := directions[fired]
		var sides := 1 if not radial and actor.hp * 2 <= Game.data.monsters[actor.kind].max else 0
		for side in range(-sides, sides + 1):
			shots.append({"time": when, "ray": ray.rotated(side * SPREAD), "distance": 0.0})
		fired += 1

	# Three rapid releases share one greatsword gesture in the flurry.
	var stride := 3 if radial else 1
	var duration := interval * stride
	var elapsed := now - release + AIM_LOCK
	if elapsed < 0:
		body.motion = fposmod((now - release) * 6.0, 4.0)
		return
	var cycle := floori(elapsed / duration)
	if cycle * stride >= directions.size():
		body.stop_attack()
		body.motion = fposmod(elapsed * 6.0, 4.0)
		casting = now < release + interval * (directions.size() - 1) + RECOVERY
		return
	if body.swing == null:
		body.swing = Weapon.basic_swing(body.sprite(), duration)
	body.duration = duration
	body.elapsed = elapsed - cycle * duration
	body.aim = directions[cycle * stride]
	body.facing = -1 if body.aim.x < 0 else 1
	body.motion = 0.0


func _travel(field: Control, shot: Dictionary) -> bool:
	var axis: Vector2 = shot.ray
	var age: float = field.clock - shot.time
	var end := OFFSET + minf(age, LIFETIME) * SPEED
	var start: float = shot.distance
	var steps := maxi(1, ceili((end - start) / 8.0))
	# Sweep against moving targets instead of sampling only the final frame.
	for step in range(1, steps + 1):
		var distance := lerpf(start, end, float(step) / steps)
		var center := origin + axis * distance
		if field._clamp_position(center) != center or not field._walkable_tile(field._tile_at(center)):
			return true
		if distance < OFFSET:
			continue
		var when: float = shot.time + (distance - OFFSET) / SPEED
		var fraction := clampf((when - previous) / maxf(0.000001, field.clock - previous), 0, 1)
		for target in targets:
			var ally: Dictionary = target.ally
			var player := ally.is_empty()
			if not player and ally.hp <= 0:
				continue
			var at: Vector2 = field.position_on_map if player else ally.at
			var feet: Vector2 = target.at.lerp(at, fraction)
			var offset := feet - center
			if absf(offset.dot(axis)) >= 24 or absf(offset.cross(axis)) >= 37:
				continue
			if not field._clear_line(center, feet):
				continue
			if player and when < field.skills.dodge_until:
				return true
			var attacker: Dictionary = Game.data.monsters.skeleton_knight
			var damage := 0.6 if radial else 0.75
			field.action_fx.melee_hit(feet + Vector2.UP * 21, axis, field.clock, false)
			if player:
				field._take_monster_hit(attacker, damage)
			else:
				field._hit_companion(ally, attacker, damage)
			return true
	shot.distance = end
	return age >= LIFETIME


func advance(field: Control, actor: Dictionary) -> void:
	if casting:
		_cast(field, actor)
	for i in range(shots.size() - 1, -1, -1):
		if _travel(field, shots[i]):
			shots.remove_at(i)
		if field.closed:
			return
	if not casting and shots.is_empty():
		targets.clear()
	for target in targets:
		target.at = field.position_on_map if target.ally.is_empty() else target.ally.at
	previous = field.clock


func draw_front(canvas: Node2D, now: float) -> void:
	for shot in shots:
		var age: float = now - shot.time
		var frame := floori(age * 15.0) % 5
		var center: Vector2 = origin + Vector2.UP * 21 + shot.ray * shot.distance
		canvas.draw_set_transform(center.round(), shot.ray.angle())
		canvas.draw_texture_rect_region(ATLAS, Rect2(-16, -32, 48, 64),
			Rect2(frame * 24, 0, 24, 32), Color(Color.WHITE, 1.0 - smoothstep(1.0, LIFETIME, age)))
		canvas.draw_set_transform(Vector2.ZERO)
