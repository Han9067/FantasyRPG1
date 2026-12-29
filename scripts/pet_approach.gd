extends RefCounted

# Combat-only geometry. Unarmed pets close until their collision boxes touch,
# with a small bite allowance. Armed pets still need a real weapon intersection.
const Attack := preload("res://scripts/monster_attack.gd")
const Humanoid := preload("res://scripts/field_humanoid.gd")
const Wolf := preload("res://scripts/field_red_wolf.gd")
const Mane := preload("res://scripts/field_white_mane.gd")
const Queen := preload("res://scripts/field_queen_spider.gd")
const INNER := 88.0
const OUTER := 124.0
const MARGIN := 5.0
const HERO_GAP := 28.0
const REVIEW := 0.25


static func radius(actor: Dictionary, foe: Dictionary, ray: Vector2) -> float:
	if actor.has("humanoid"):
		return 48.0
	# Slab exit along the approach ray in feet coordinates. The two sprites
	# can face either way, so allow for the horizontal offset on both sides.
	var half: Vector2 = actor.contact_half_size + foe.contact_half_size
	half.x += absf(actor.contact_offset.x) + absf(foe.contact_offset.x)
	var edge := INF
	if absf(ray.x) > 0.001:
		edge = half.x / absf(ray.x)
	if absf(ray.y) > 0.001:
		var dy: float = foe.contact_offset.y - actor.contact_offset.y
		edge = minf(edge, (half.y + signf(ray.y) * dy) / absf(ray.y))
	return clampf(edge + 1.0, Attack.REACH - MARGIN, 84.0)


static func reaches(actor: Dictionary, foe: Dictionary) -> bool:
	var offset: Vector2 = actor.at - foe.at
	if actor.has("humanoid"):
		return offset.length_squared() <= Humanoid.ATTACK_DISTANCE ** 2
	if offset.length_squared() <= Attack.REACH ** 2:
		return true
	return offset.length() <= radius(actor, foe, offset.normalized()) + MARGIN


static func overlaps(actor: Dictionary, point: Vector2, other: Dictionary, pos: Vector2) -> bool:
	var separation: Vector2 = (point - pos).abs()
	var half: Vector2 = actor.contact_half_size + other.contact_half_size
	if separation.x >= half.x + absf(actor.contact_offset.x) + absf(other.contact_offset.x) + 1:
		return false
	return absf(point.y - pos.y + actor.contact_offset.y - other.contact_offset.y) < half.y + 1


static func attacking(actor: Dictionary) -> bool:
	return actor.has("strike") or (actor.has("humanoid") and actor.humanoid.duration > 0)


static func ready(field: Control, actor: Dictionary, foe: Dictionary) -> bool:
	var hold: bool = field.party.orders.stationary()
	if not hold and not actor.has("station") and actor.has("humanoid"):
		return false
	if not reaches(actor, foe) or not field._open_segment(actor.at, foe.at) or not field._clear_line(actor.at, foe.at):
		return false
	if hold or (field.party.actors.is_empty() and field.field_companions.size() == 1):
		return true
	if actor.at.distance_squared_to(foe.at) <= 22 * 22:
		return true
	# A moving enemy can come into real contact before the next slot
	# review. Let unarmed pets bite without crossing to the opposite side.
	if not actor.has("humanoid"):
		return actor.at.distance_squared_to(field.position_on_map) >= HERO_GAP * HERO_GAP
	# Let the last few pixels be taken up by separation, not by walking
	# through the target to a slot on its opposite side.
	var offset: Vector2 = actor.station.offset
	return actor.at.distance_squared_to(foe.at + offset) <= maxf(22.0, offset.length() * 0.6) ** 2 \
		and actor.at.distance_squared_to(field.position_on_map) >= HERO_GAP * HERO_GAP


# Decide whether an unproductive claim should be yielded. Compare progress
# across frames AFTER separation, not just the walk step before collision.
static func stalled(actor: Dictionary, now: float) -> bool:
	var slot: Dictionary = actor.station
	var remaining: float = actor.at.distance_to(actor.focus.at + slot.offset)
	if attacking(actor) or remaining < 5 or remaining < slot.get("remaining", INF) - 4:
		slot.remaining = remaining
		slot.progress = now
		return false
	return now - slot.progress >= 0.7


static func _vacant(field: Control, actor: Dictionary, point: Vector2) -> bool:
	if point.distance_squared_to(field.position_on_map) < 42 * 42 or field._clamp_position(point) != point or not field._passable(point):
		return false
	for other in field.field_companions:
		if is_same(actor, other) or other.hp <= 0 or not other.has("focus"):
			continue
		if other.has("station") and overlaps(actor, point, other, other.focus.at + other.station.offset):
			return false
		if other.has("staging") and overlaps(actor, point, other, other.focus.at + other.staging):
			return false
	for npc in field.party.actors:
		if npc.has("station") and npc.has("focus") and point.distance_squared_to(npc.focus.at + npc.station.offset) < 44 * 44:
			return false
	return true


# Check only on a reservation review. Prefer a free shoulder on our side,
# then a second row. Never move a pet backwards just to reach a waiting ring.
static func stage(field: Control, actor: Dictionary) -> void:
	actor.station_retry = field.clock + REVIEW
	actor.get_or_add("waiting_since", field.clock)
	actor.erase("staging")
	var center: Vector2 = actor.focus.at
	var dir: Vector2 = center.direction_to(actor.at)
	if dir.is_zero_approx():
		return
	# A free gap between two reserved directions can still fit a small
	# animal. Check its actual footprint, not just the eight slot indices.
	if not actor.has("humanoid") and actor.at.distance_squared_to(center) <= 168 * 168:
		for turn: float in [0.0, -0.39, 0.39, -0.79, 0.79]:
			var ray := dir.rotated(turn)
			var gap := ray * radius(actor, actor.focus, ray)
			if _vacant(field, actor, center + gap) and field._open_segment(center, center + gap):
				actor.staging = gap
				return
	if actor.at.distance_squared_to(center) <= INNER * INNER:
		return
	for distance: float in [INNER, OUTER]:
		for turn: float in [0.0, -0.52, 0.52, -1.04, 1.04]:
			var offset := dir.rotated(turn) * distance
			var point := center + offset
			if _vacant(field, actor, point) and field._open_segment(center, point):
				actor.staging = offset
				return


static func approach(field: Control, actor: Dictionary, step: float) -> void:
	if not actor.has("staging"):
		return
	var offset: Vector2 = actor.staging
	var center: Vector2 = actor.focus.at
	if offset.length_squared() < (INNER - 1) ** 2 or actor.at.distance_squared_to(center) > (offset.length() + 3.0) ** 2:
		field._pursue_point(actor, center + offset, step)


# Only gate an approach across an active warning boundary. No teleport,
# dodge, immunity or interference with a pet already inside the attack.
static func wait_at_edge(actor: Dictionary, now: float, step: float) -> bool:
	var skill = actor.focus.get("animal_skills")
	if not skill:
		return false
	var center: Vector2
	var radius: float
	if skill is Wolf and skill.phase == Wolf.Phase.BITE and now < skill.impact:
		center = skill.target
		radius = Wolf.BITE_RADIUS
	elif skill is Mane and skill.stomp and skill.stomp.resolved < skill.stomp.landings.size():
		center = skill.stomp.center
		radius = Mane.Stomp.RADIUS
	elif skill is Queen and skill.action == Queen.Action.MIST and now < skill.impact + Queen.MIST_HIT_DELAY:
		center = skill.origin
		radius = Queen.MIST_RADIUS
	else:
		return false
	var distance: float = actor.at.distance_to(center)
	return distance > radius and distance <= radius + step + 2.0
