extends RefCounted

const Venom := preload("res://scripts/field_queen_venom.gd")
const Fx := preload("res://scripts/field_queen_fx.gd")
const Brood := preload("res://scripts/field_queen_brood.gd")
const SPIT_RANGE := 460.0
const SWIPE_RANGE := 150.0
const SWIPE_HALF_ANGLE := PI / 3
const MIST_RADIUS := 148.0
const MIST_WINDUP := 1.05
const MIST_HIT_DELAY := 0.09
const MIST_COOLDOWN := 10.0
const MASS_INTERVAL := 0.30
const MASS_COOLDOWN := 12.0
const RAIN_RADIUS := 480.0
const RAIN_COOLDOWN := 16.0
const RAIN_WARNING := 0.98
enum Action { IDLE, SPIT, MASS, SWIPE, RAIN, MIST }

var action := Action.IDLE
var first_ready := 0.0
var next_attack := 0.0
var next_mass := INF
var next_rain := INF
var next_mist := INF
var origin: Vector2
var aim: Vector2
var impact: float
var released := 0
var rain: Array[Dictionary] = []


func active() -> bool:
	return action != Action.IDLE


func cancel() -> void:
	action = Action.IDLE
	rain.clear()


func try_skill(field: Control, actor: Dictionary, gap: float) -> bool:
	var now: float = field.clock
	if is_inf(next_mass):
		next_mist = first_ready + 2.0
		next_mass = first_ready + 3.0
		next_rain = first_ready + 8.0
	if active() or now < maxf(first_ready, next_attack):
		return false
	origin = actor.at
	aim = origin.direction_to(field.position_on_map)
	if aim.is_zero_approx():
		aim = Vector2(actor.animal.facing, 0)
	released = 0
	if now >= next_rain and gap <= RAIN_RADIUS:
		_plan_rain(field, now)
		if rain.is_empty():
			return false
		action = Action.RAIN
		next_rain = now + RAIN_COOLDOWN
		impact = rain.back().when
		next_attack = impact + 1.0
	elif now >= next_mass and gap <= SPIT_RANGE:
		action = Action.MASS
		next_mass = now + MASS_COOLDOWN
		impact = now + 1.1
		next_attack = impact + 5 * MASS_INTERVAL + 0.9
	elif now >= next_mist and gap <= MIST_RADIUS:
		action = Action.MIST
		next_mist = now + MIST_COOLDOWN
		impact = now + MIST_WINDUP
		next_attack = impact + Fx.MIST_DURATION + 0.5
	elif gap <= SWIPE_RANGE:
		action = Action.SWIPE
		impact = now + 1.02
		next_attack = now + 2.25
	elif gap <= SPIT_RANGE:
		action = Action.SPIT
		impact = now + 0.41
		next_attack = now + Game.data.monsters.queen_spider.attackInterval
	else:
		return false
	actor.route.clear()
	actor.repath_at = 0.0
	actor.animal.advance(Vector2.ZERO, 0.0)
	actor.animal.facing = 1 if aim.x > 0 else -1
	return true


func _plan_rain(field: Control, now: float) -> void:
	rain.clear()
	for wave in 5:
		for index in 4:
			var radius := randf_range(40, 47)
			var when := now + 1.71 + wave * 0.78 + index * 0.08
			for attempt in 64:
				var p := origin + Vector2.from_angle(randf() * TAU) * sqrt(randf()) * (RAIN_RADIUS - radius)
				# One roll per wave favours the target's position at cast time.
				if index == 0 and attempt < 12:
					p = field.position_on_map + Vector2.from_angle(randf() * TAU) * randf_range(0, 80)
				if p.distance_to(origin) + radius > RAIN_RADIUS or not field._passable(p) or not field._clear_line(origin, p):
					continue
				var crowded := false
				for drop in rain:
					if when - drop.when < 1.18 and p.distance_to(drop.at) < radius + drop.radius:
						crowded = true
						break
				if not crowded:
					rain.append({"at": p, "radius": radius, "when": when})
					break


func _area_hit(field: Control, at: Vector2, radius: float, when: float) -> void:
	for ally: Dictionary in [{}] + field.field_companions:
		if not ally.is_empty() and ally.hp <= 0:
			continue
		var feet: Vector2 = field.position_on_map if ally.is_empty() else ally.at
		if feet.distance_to(at) > radius or not field._clear_line(at, feet):
			continue
		if action == Action.RAIN:
			Venom.poison_hit(field, ally, when, 0.48)
		elif action == Action.MIST:
			Venom.poison_hit(field, ally, when, 0.55)
		elif absf(aim.angle_to(feet - at)) <= SWIPE_HALF_ANGLE:
			if ally.is_empty():
				if when >= field.skills.dodge_until:
					field._take_monster_hit(Game.data.monsters.queen_spider, 1.05)
			else:
				field._hit_companion(ally, Game.data.monsters.queen_spider, 1.05)
		if field.closed:
			return


func advance(field: Control, actor: Dictionary, delta: float) -> void:
	actor.animal.advance(Vector2.ZERO, delta)
	var age: float = field.clock - impact
	match action:
		Action.SPIT:
			if age >= 0:
				var mouth := origin + Vector2(20 * actor.animal.facing, 0)
				aim = mouth.direction_to(field.position_on_map)
				if aim.is_zero_approx():
					aim = Vector2(actor.animal.facing, 0)
				if field._clear_line(origin, mouth):
					field.venom_shots.append(Venom.new(mouth, aim, impact, false, []))
				cancel()
		Action.MASS:
			while released < 6 and age + 0.00001 >= released * MASS_INTERVAL:
				var victims: Array[Dictionary] = []
				for i in 12:
					var ray := Vector2.from_angle(deg_to_rad(30 * i + 4 * released))
					if field._clear_line(origin, origin + ray * 38):
						field.venom_shots.append(Venom.new(origin, ray, impact + released * MASS_INTERVAL, true, victims))
				released += 1
			if age >= 5 * MASS_INTERVAL + 0.4:
				cancel()
		Action.MIST:
			# The cloud is a single pulse. Only the poison can keep ticking.
			if released == 0 and age >= MIST_HIT_DELAY:
				released = 1
				_area_hit(field, origin, MIST_RADIUS, impact + MIST_HIT_DELAY)
			if age >= Fx.MIST_DURATION:
				cancel()
		Action.SWIPE:
			if age >= 0.115 and released == 0:
				released = 1
				_area_hit(field, origin, SWIPE_RANGE, impact + 0.115)
			if age >= 0.6:
				cancel()
		Action.RAIN:
			while released < rain.size() and field.clock >= rain[released].when:
				var drop := rain[released]
				released += 1
				_area_hit(field, drop.at, drop.radius, drop.when)
				if field.closed:
					return
			if age >= 0.85:
				cancel()


func offset(now: float) -> Vector2:
	if action != Action.SWIPE:
		return Vector2.ZERO
	var age := now - impact
	var pull := smoothstep(-0.41, -0.09, age) - smoothstep(-0.09, 0, age)
	return (aim * (-6 * pull + 12 * (smoothstep(0, 0.09, age) - smoothstep(0.15, 0.41, age)))).round()


func draw_ground(canvas: Node2D, now: float) -> void:
	if action == Action.MIST:
		Fx.mist(canvas, origin, MIST_RADIUS, now - impact, MIST_WINDUP, false)
	elif action == Action.SWIPE:
		Fx.Common.fan(canvas, origin, aim, SWIPE_RANGE, SWIPE_HALF_ANGLE, now - impact, 1.02)
	elif action == Action.RAIN:
		for drop in rain:
			Fx.rain_ground(canvas, drop.at, drop.radius, now - drop.when, RAIN_WARNING)


func draw_front(canvas: Node2D, now: float) -> void:
	var age := now - impact
	match action:
		Action.SPIT:
			Fx.charge(canvas, origin + Vector2(20 if aim.x > 0 else -20, -24), 1 + age / 0.41)
		Action.MASS:
			Fx.volley(canvas, origin + Vector2.UP * 24, age, released, MASS_INTERVAL)
		Action.MIST:
			Fx.mist(canvas, origin, MIST_RADIUS, age, MIST_WINDUP, true)
		Action.SWIPE:
			Fx.sweep(canvas, origin, aim, age)
		Action.RAIN:
			Fx.sparkle(canvas, origin + Vector2.UP * 50, now)
			for drop in rain:
				Fx.rain_front(canvas, drop.at, drop.radius, now - drop.when)
