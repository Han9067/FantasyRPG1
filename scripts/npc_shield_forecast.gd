extends RefCounted

# Reused scratch state, one per shield bearer. No simulated attack rolls or
# target references: only attacks that are visible and can reach this NPC.
const Warning := preload("res://scripts/npc_shield_warning.gd")
const Death := preload("res://scripts/field_death_strike.gd")
const Body := preload("res://scripts/field_humanoid.gd")
const Strike := preload("res://scripts/monster_attack.gd")
const Threat := preload("res://scripts/field_threat.gd")
const RaidThreat := preload("res://scripts/raid_threat.gd")
const LEAD := 0.50
const LOOKAHEAD := 1.2
var defense := 0.0
var first := 0
var next := INF
var total := 0
var count := 0
var attackers := 0
var special := false


func reset(armor: float) -> void:
	defense = armor
	first = 0
	next = INF
	total = 0
	count = 0
	attackers = 0
	special = false


func add(foe: Dictionary, seconds: float, multiplier: float, hits: int, heavy: bool) -> void:
	if seconds < -0.001 or seconds > LOOKAHEAD or hits < 1:
		return
	var strength := RaidThreat.incoming(foe.combat.damage, defense)
	var damage := maxi(1, roundi(strength * multiplier))
	total += damage * hits
	count += hits
	attackers += 1
	if seconds < next:
		next = seconds
		first = damage
		special = heavy


func _raid(field, foe: Dictionary, actor: Dictionary, cast: Death) -> void:
	if cast.released or cast.lightning or not cast.contains(actor.at) or not field._clear_line(cast.origin, actor.at):
		return
	var at := Death.Leap.CONTACT if cast.leap else Death.Visuals.CONTACT
	if cast.flurry:
		at = Death.Flurry.CONTACT + cast.cuts * Death.Flurry.INTERVAL
	var until: float = cast.started + at - field.clock
	if until > LOOKAHEAD:
		return
	# Use the escape route the formation already chose. Never stop walking
	# to block. A guard who can clear the area in time spends nothing.
	var escape := INF
	if field.company and not actor.get("raid_hold", false):
		escape = field.company.front.evasion.escape_seconds(actor, cast)
	if escape <= until:
		return
	if cast.flurry:
		var hits := Death.Flurry.COUNT - cast.cuts
		if is_finite(escape):
			hits = mini(hits, ceili((escape - until) / Death.Flurry.INTERVAL))
		add(foe, until, Death.FLURRY_DAMAGE, hits, true)
	else:
		add(foe, until, Death.LEAP_DAMAGE if cast.leap else Death.DAMAGE, 1, true)


func _read(field, foe: Dictionary, actor: Dictionary) -> void:
	if foe.hp <= 0 or foe.has("egg") or foe.behavior != field.Behavior.CHASE or foe.get("status", {}).get("type") == "기절":
		return
	var cast = foe.get("technique")
	if cast is Death and cast.active():
		_raid(field, foe, actor, cast)
		return
	if Warning.read(field, foe, actor, self) or foe.kind == "queen_spider":
		return
	# A committed swing stays on its first victim even after a taunt.
	var body: Body = foe.get("humanoid")
	var strike: Strike = foe.get("strike")
	var key := Threat.current(foe)
	var time: float = foe.cooldown + Strike.CONTACT
	var reach := Strike.REACH
	if body:
		reach = Body.BOW_RANGE if body.ranged else Body.ATTACK_DISTANCE
		if body.duration > 0 and not body.landed:
			key = foe.get("swing_key", key)
			time = maxf(0, body.duration * (1.0 if body.ranged else 0.5) - body.elapsed)
		else:
			time = body.cooldown + (Body.DRAW_TIME if body.ranged else 0.2)
	elif strike and not strike.resolved:
		key = strike.victim_key
		time = strike.started + Strike.CONTACT - field.clock
	if key != actor.id or time > LOOKAHEAD or foe.at.distance_squared_to(actor.at) > (reach + 1.0) ** 2:
		return
	if not field._clear_line(actor.at, foe.at):
		return
	# Only project repeated blows under sustained pressure. A solitary
	# swing is not proof of six seconds of uninterrupted attacks.
	var interval := maxf(0.7, foe.combat.attackInterval)
	var hits := 1
	if not foe.get("boss", false):
		hits = mini(3, ceili((6.0 - time) / interval))
	add(foe, time, 1.0, hits, foe.get("boss", false))


func read(field, actor: Dictionary) -> void:
	reset(actor.combat.defense)
	if field.company:
		_read(field, field.enemies[0], actor)
	else:
		for entry in field.party.orders.threats:
			_read(field, entry.enemy, actor)
