extends RefCounted

# Only visible cast cues. Read the live cast once for the entire
# party, including attacks by enemies other than the pet's current target.
const Wolf := preload("res://scripts/field_red_wolf.gd")
const Mane := preload("res://scripts/field_white_mane.gd")
const Queen := preload("res://scripts/field_queen_spider.gd")
const King := preload("res://scripts/field_slime_king.gd")
const Orders := preload("res://scripts/party_orders.gd")
const PAD := 12.0
const LEAD := 0.18
const VOLLEY_SPACE := 168.0
var warnings: Array[Dictionary] = []


func _area(at: Vector2, radius: float, when: float, axis := Vector2.ZERO, angle := 0.0) -> void:
	warnings.append({"at":at, "radius":radius, "when":when, "axis":axis, "angle":angle})


func _lane(at: Vector2, axis: Vector2, length: float, width: float, when: float, speed: float, nose := 0.0) -> void:
	warnings.append({"at":at, "axis":axis, "length":length, "radius":width, "when":when, "speed":speed, "nose":nose})


func read(field: Control) -> void:
	warnings.clear()
	if field.field_companions.is_empty() or field.party.orders.command != Orders.Command.AUTO:
		return
	for foe: Dictionary in field.enemies:
		if foe.hp <= 0 or not foe.get("boss", false):
			continue
		var king: King = foe.get("king")
		if king and king.phase == King.Phase.JUMP:
			_area(king.target, King.RADIUS, king.started + King.IMPACT)
		var skill = foe.get("animal_skills")
		if skill is Wolf:
			match skill.phase:
				Wolf.Phase.BITE:
					if skill.hits == 0:
						_area(skill.target, Wolf.BITE_RADIUS, skill.impact)
				Wolf.Phase.CLAWS:
					if skill.hits < 3:
						_area(skill.target, Wolf.CLAW_RADIUS, skill.impact + skill.hits * Wolf.SWIPE_INTERVAL)
				Wolf.Phase.CHARGE:
					_lane(skill.origin, skill.charge.direction, skill.charge.length, Wolf.Charge.HALF_WIDTH, skill.impact, Wolf.Charge.SPEED)
		elif skill is Mane:
			match skill.phase:
				Mane.Phase.STOMP:
					if skill.stomp and skill.stomp.resolved < skill.stomp.landings.size():
						_area(skill.stomp.center, Mane.Stomp.RADIUS, skill.stomp.landings[skill.stomp.resolved])
				Mane.Phase.TUSK:
					_area(skill.origin, Mane.RADIUS, skill.impact + 0.06, skill.direction, Mane.HALF_ANGLE)
				Mane.Phase.CHARGE:
					_lane(skill.origin, skill.direction, skill.distance + Mane.NOSE, Mane.HALF_WIDTH,
						skill.impact, Mane.SPEED, Mane.NOSE)
		elif skill is Queen:
			match skill.action:
				Queen.Action.SWIPE:
					if skill.released == 0:
						_area(skill.origin, Queen.SWIPE_RANGE, skill.impact + 0.115, skill.aim, Queen.SWIPE_HALF_ANGLE)
				Queen.Action.MIST:
					if skill.released == 0:
						_area(skill.origin, Queen.MIST_RADIUS, skill.impact + Queen.MIST_HIT_DELAY)
				Queen.Action.MASS:
					# The visible windup is the cue. Make room between the
					# spokes, without predicting or steering around bullets.
					_area(skill.origin, VOLLEY_SPACE, maxf(field.clock, skill.impact))
				Queen.Action.RAIN:
					for i in range(skill.released, skill.rain.size()):
						var drop: Dictionary = skill.rain[i]
						_area(drop.at, drop.radius, drop.when)


# The vector is the shortest displacement out of the marked area. A cone
# can be left through either edge or its arc. A charge has a moving front.
static func _exit(zone: Dictionary, at: Vector2, now: float, speed: float, step: float) -> Vector2:
	var offset: Vector2 = at - zone.at
	var when: float = zone.when
	var depth: float
	var normal: Vector2
	if zone.has("length"):
		var along: float = offset.dot(zone.axis)
		if along < -PAD or along > zone.length + PAD:
			return Vector2.ZERO
		when += maxf(0.0, along - zone.nose) / zone.speed
		var side: Vector2 = zone.axis.orthogonal()
		var cross := offset.dot(side)
		normal = side if cross >= 0 else -side
		depth = zone.radius - absf(cross)
	else:
		depth = zone.radius - offset.length()
		if depth < -PAD:
			return Vector2.ZERO
		normal = offset.normalized() if not offset.is_zero_approx() else Vector2.UP
		if zone.angle > 0:
			var axis: Vector2 = zone.axis
			var turn := 1.0 if axis.cross(offset) >= 0 else -1.0
			var edge := axis.rotated(turn * (zone.angle + PI / 2))
			var across := -offset.dot(edge)
			if across < depth:
				normal = edge
				depth = across
	# Leave time to finish a safe attack. Once outside, wait on the lip
	# instead of walking back across it immediately before impact.
	if when < now or depth < -PAD or when - now > LEAD + (depth + PAD) / speed:
		return Vector2.ZERO
	return normal * maxf(0.01, minf(depth + PAD, step))


func evade(field: Control, pet: Dictionary, speed: float, delta: float) -> bool:
	if warnings.is_empty() or speed <= 0 or delta <= 0 or pet.get("order") in [Orders.State.WITHDRAW, Orders.State.REGROUP] \
			or field.clock < pet.get("safe_until", -INF):
		return false
	var escape := Vector2.ZERO
	for area in warnings:
		var move := _exit(area, pet.at, field.clock, speed, speed * delta)
		if move.length_squared() > escape.length_squared():
			escape = move
	if escape.is_zero_approx():
		return false
	if not pet.has("evading"):
		Orders.Positions.clear(pet)
		pet.erase("strike")
		if pet.has("humanoid"):
			pet.humanoid.stop_attack()
		pet.route.clear()
		pet.repath_at = 0.0
		pet.evading = true
	# A full frame of movement can be under a pixel at high refresh rates.
	if escape.length_squared() < minf(1.0, speed * delta * 0.5) ** 2:
		return true
	var at: Vector2 = pet.at
	# Try both shoulders at walls, always obey terrain collision.
	for turn: float in [0.0, PI / 3, -PI / 3]:
		var next: Vector2 = field._move(at, escape.rotated(turn))
		if (next - at).dot(escape) >= escape.length_squared() * 0.4:
			pet.at = next
			break
	return true
