extends RefCounted

# Runtime priorities only. The personal preference in the save never decides
# reach, attack hands, eligibility for taunt or the side an NPC fights on.
enum Role { NONE, GUARD, DUAL, ONE_HAND, TWO_HAND, SPEAR, POLEARM }
const DETOUR_SECONDS := 0.4
const FRONT := 0.92387953 # cos(22.5 degrees)
const FLANK := 0.38268343 # cos(67.5 degrees)


static func role(behavior: String, attacks: Array) -> Role:
	if behavior == "melee_defense":
		return Role.GUARD
	if behavior != "melee_attack" or attacks.is_empty():
		return Role.NONE
	if attacks.size() == 2:
		return Role.DUAL
	var attack: Dictionary = attacks[0]
	match attack.kind:
		"spear": return Role.SPEAR
		"polearm": return Role.POLEARM
	var item: Dictionary = Game.data.items.get(attack.type, {})
	return Role.TWO_HAND if item.get("hands") == 2 else Role.ONE_HAND


# Look only at live, already engaged targets. A guard already being chased
# holds that enemy. No skill, threat, or damage is granted for standing here.
static func protection(field: Control, actor: Dictionary, foe: Dictionary) -> float:
	var key: String = field.threat.current(foe)
	if key == actor.id:
		return 100.0 if foe.has("taunt_until") else 35.0
	if foe.has("humanoid") and foe.humanoid.ranged:
		return 0.0
	if not field.threat.alive(key):
		return 0.0
	if key == "player":
		if not _ranged_hero():
			return 0.0
	elif not field.threat.units[key].get("ranged", false):
		return 0.0
	return 95.0 if foe.at.distance_squared_to(field.target_feet(foe)) <= 160 * 160 else 30.0


static func _ranged_hero() -> bool:
	return Game.data.items.get(Game.item_at_slot("left").get("type", ""), {}).get("kind", "") in ["bow", "staff"]


# Compute the reference once per new claim, never chase a rotating target
# with an existing, usable station. A targeted dual wielder stops circling.
static func front(field: Control, actor: Dictionary, foe: Dictionary) -> Vector2:
	var key: String = field.threat.current(foe)
	if key != actor.id:
		return foe.at.direction_to(field.target_feet(foe))
	if actor.tactic != Role.GUARD:
		return Vector2.ZERO
	# When a fresh claim is required after a taunt, choose a nearby direction
	# away from the back line. Don't run through the boss to reach it.
	var here: Vector2 = foe.at.direction_to(actor.at)
	var away := Vector2.ZERO
	for ally: Dictionary in field.party.actors:
		if ally.ranged and ally.hp > 0:
			away += ally.at.direction_to(foe.at)
	if _ranged_hero():
		away += field.position_on_map.direction_to(foe.at)
	return (here + away.normalized() * 0.72).normalized()


# A nonnegative distance penalty preserves the existing distance lower bound.
# A dual wielder cannot spend more than 0.4 s of extra approach for a flank.
static func penalty(actor: Dictionary, forward: Vector2, ray: Vector2) -> float:
	if forward == Vector2.ZERO:
		return 0.0
	var dot := forward.dot(ray)
	match actor.tactic:
		Role.GUARD:
			return 0.0 if dot >= FRONT else (30.0 if dot >= FLANK else 90.0)
		Role.DUAL:
			var budget: float = actor.combat.walkSpeed * DETOUR_SECONDS
			if dot < -FRONT: return budget * 0.35 # rear
			if dot < -FLANK: return 0.0 # rear quarter
			if dot < FLANK: return budget * 0.16 # side
			return budget * (0.75 if dot < FRONT else 1.0)
		Role.ONE_HAND:
			return 28.0 if absf(dot) >= FLANK else 0.0
		Role.TWO_HAND:
			return 38.0 if dot >= FLANK else (12.0 if dot <= -FLANK else 0.0)
	return 0.0
