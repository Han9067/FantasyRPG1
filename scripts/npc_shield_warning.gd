extends RefCounted

# Read only committed telegraphs. A casting enemy cannot simultaneously
# make an ordinary attack, even if this NPC is outside the danger area.
const Safety := preload("res://scripts/pet_safety.gd")
const King := Safety.King
const Wolf := Safety.Wolf
const Mane := Safety.Mane
const Queen := Safety.Queen
const Spider := preload("res://scripts/field_spider.gd")
const Goblin := preload("res://scripts/field_hobgoblin_skills.gd")
const Bandit := preload("res://scripts/field_bandit_leader.gd")
const Hood := preload("res://scripts/field_red_hood_slam.gd")
const Knight := preload("res://scripts/field_knight_smash.gd")


static func _fan(offset: Vector2, radius: float, axis: Vector2, half: float) -> bool:
	return offset.length_squared() <= radius * radius and absf(axis.angle_to(offset)) <= half


# Time from the start of a rush to the moving front reaching these feet.
static func _lane(offset: Vector2, axis: Vector2, length: float, half: float, speed: float, nose := 0.0) -> float:
	var along := offset.dot(axis)
	if along < 0 or along > length or absf(offset.cross(axis)) > half:
		return INF
	return maxf(0, along - nose) / speed


static func read(field: Control, foe: Dictionary, actor: Dictionary, forecast) -> bool:
	if foe.kind == "death_knight":
		return false
	var cast = foe.get("animal_skills", foe.get("technique", foe.get("king")))
	if not cast or not cast.active():
		return false
	var at: Vector2 = actor.at
	var when := INF
	var multiplier := 1.0
	var hits := 1
	if cast is King:
		if cast.phase == King.Phase.JUMP and at.distance_to(cast.target) <= King.RADIUS and field._clear_line(cast.target, at):
			when = cast.started + King.IMPACT
		elif cast.phase == King.Phase.VOLLEY:
			hits = 0
			multiplier = King.Volley.DAMAGE_FRACTION
			for shot in cast.volley.shots:
				var end: Vector2 = cast.volley.origin + shot.velocity * King.Volley.LIFETIME
				var bounds := Rect2(at + King.Volley.PLAYER_CENTER + King.Volley.CONTACT.position, King.Volley.CONTACT.size)
				var point := King.Volley.FieldWeapon.bounds_entry(shot.at, end, bounds)
				if point.is_finite() and field._clear_line(shot.at, point):
					when = minf(when, shot.start + cast.volley.origin.distance_to(point) / King.Volley.SPEED)
					hits += 1
	elif cast is Wolf:
		if cast.phase == Wolf.Phase.CHARGE:
			var rush: Wolf.Charge = cast.charge
			when = cast.impact + _lane(at - cast.origin, rush.direction, rush.length, Wolf.Charge.HALF_WIDTH, Wolf.Charge.SPEED)
			multiplier = Wolf.Charge.DAMAGE
		elif cast._in_area(field, at):
			hits = (1 if cast.phase == Wolf.Phase.BITE else 3) - cast.hits
			when = cast.impact + cast.hits * Wolf.SWIPE_INTERVAL
			multiplier = 1.8 if cast.phase == Wolf.Phase.BITE else 0.55
	elif cast is Mane:
		var stomp: Mane.Stomp = cast.stomp
		if stomp:
			hits = stomp.landings.size() - stomp.resolved
			if hits > 0 and at.distance_to(stomp.center) <= Mane.Stomp.RADIUS and field._clear_line(stomp.center, at):
				when = stomp.landings[stomp.resolved]
				multiplier = Mane.Stomp.DAMAGE
		elif cast.phase == Mane.Phase.CHARGE:
			var delay := _lane(at - cast.origin, cast.direction, cast.distance + Mane.NOSE, Mane.HALF_WIDTH, Mane.SPEED, Mane.NOSE)
			if is_finite(delay) and field._open_segment(cast.origin, at):
				when = cast.impact + delay
				multiplier = 1.5
		elif _fan(at - cast.origin, Mane.RADIUS, cast.direction, Mane.HALF_ANGLE) and field._open_segment(cast.origin, at):
			when = cast.impact + 0.06
			multiplier = 1.3
	elif cast is Queen:
		# All of the queen's venom attacks are magical.
		if cast.action == Queen.Action.SWIPE and not cast.released and _fan(at - cast.origin, Queen.SWIPE_RANGE, cast.aim, Queen.SWIPE_HALF_ANGLE) and field._clear_line(cast.origin, at):
			when = cast.impact + 0.115
			multiplier = 1.05
	elif cast is Spider:
		if cast.kind == "armored_spider":
			var delay := _lane(at - cast.origin, cast.aim, cast.distance, Spider.HALF_WIDTH, Spider.SPEED)
			if is_finite(delay) and field._clear_line(cast.origin + cast.aim * delay * Spider.SPEED, at):
				when = cast.impact + delay
				multiplier = 1.4
		elif cast.kind == "blade_spider" and not cast.released and _fan(at - cast.origin, cast.rule.far, cast.aim, Spider.HALF_ANGLE) and field._clear_line(cast.origin, at):
			when = cast.impact + Spider.CUT_TIME
			multiplier = 1.3
		elif cast.kind == "giant_spider" and not cast.released:
			# Only the initial physical hit, never the later poison ticks.
			var start: Vector2 = cast.origin + Spider.Venom.mouth(cast.facing) - Spider.Venom.HEIGHT
			var end: Vector2 = start + start.direction_to(cast.target) * Spider.Venom.RANGE_PX
			var entry := Geometry2D.segment_intersects_circle(start, end, at, Spider.Venom.RADIUS)
			if entry >= 0 and field._clear_line(start, at):
				when = cast.impact + entry * Spider.Venom.RANGE_PX / Spider.Venom.SPEED
				multiplier = 0.8
	elif cast is Goblin:
		if cast.phase == Goblin.Phase.FLURRY and at.distance_to(cast.target) <= Goblin.RADIUS and field._clear_line(cast.target, at):
			when = cast.started + Goblin.ARRIVAL + 0.03 + cast.hits * 0.17
			multiplier = 0.4
			hits = Goblin.STRIKES - cast.hits
	elif cast is Bandit:
		var cut: Bandit.TripleSlash = cast.triple
		if cut.casting and not cut.released and _fan(at - cut.origin, Bandit.TripleSlash.RADIUS, cut.direction, Bandit.TripleSlash.HALF_ANGLE) and field._clear_line(cut.origin, at):
			when = cut.started + Bandit.TripleSlash.RELEASE
			multiplier = Bandit.TripleSlash.DAMAGE
		elif cast.started >= 0 and not cast.resolved and at.distance_to(cast.origin) <= Bandit.RADIUS and field._clear_line(cast.origin, at):
			when = cast.started + Bandit.CONTACT
			multiplier = Bandit.DAMAGE
	elif cast is Hood:
		var combo: Hood.Flurry = cast.flurry
		if combo.active():
			# The next moving swing can turn, so never assume a future aim.
			var i := combo.hits
			if i < combo.origins.size():
				var reach := Hood.Flurry.Visuals.FINAL_REACH if i == 3 else Hood.Flurry.Visuals.REACH
				if _fan(at - combo.origins[i], reach, combo.directions[i], Hood.Flurry.Visuals.HALF_ANGLE) and field._clear_line(combo.origins[i], at):
					when = combo.first_step + (Hood.Flurry.LAST if i == 3 else i * Hood.Flurry.INTERVAL + Hood.Flurry.CONTACT)
					multiplier = 1.8 if i == 3 else 0.9
		else:
			var fx: Hood.Visuals = cast.fx
			var delay := _lane(at - fx.pivot, fx.aim, Hood.Visuals.LENGTH, Hood.Visuals.HALF_WIDTH, Hood.Visuals.SPEED, Hood.Visuals.CONTACT)
			if is_finite(delay) and (at - fx.pivot).dot(fx.aim) > cast.previous_front and field._clear_line(fx.pivot, at):
				when = cast.impact + delay
				multiplier = Hood.DAMAGE
	elif cast is Knight:
		var distance := at.distance_to(cast.origin)
		if cast.impact >= 0 and distance <= Knight.RADIUS and field._clear_line(cast.origin, at):
			# Invert the same eased expanding shockwave used by the smash.
			var progress := 1.0 - pow(1.0 - distance / Knight.RADIUS, 1.0 / 1.9)
			when = cast.impact + maxf(0, progress * (Knight.WAVE_TIME + 0.01) - 0.01)
			multiplier = Knight.DAMAGE
		else:
			var blades: Knight.Blades = cast.blades
			hits = 0
			multiplier = 0.6 if blades.radial else 0.75
			for shot in blades.shots:
				var delay := _lane(at - blades.origin, shot.ray, Knight.Blades.OFFSET + Knight.Blades.SPEED * Knight.Blades.LIFETIME + 24, 37, Knight.Blades.SPEED, Knight.Blades.OFFSET + 24)
				if is_finite(delay) and shot.time + delay >= field.clock and field._clear_line(blades.origin, at):
					when = minf(when, shot.time + delay)
					hits += 1
	if hits > 0 and when >= field.clock and when <= field.clock + 1.2:
		forecast.add(foe, when - field.clock, multiplier, hits, true)
	return true
