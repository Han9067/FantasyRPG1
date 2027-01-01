extends RefCounted

# One live effect per spell for this caster. Recasting replaces the old effect.
# Targets are live field actors, never copies stored on an adventurer's save.
const HEAL := "holy_heal"
const REGEN := "regeneration"
const SPRING := "healing_spring"
const HEMOSTASIS := "hemostasis"
const MASS := "mass_heal"
const WARD := "divine_ward"
const BLESSING := "divine_blessing"
const PhysicalBuff := preload("res://scripts/field_physical_buff.gd")
const WardFx := preload("res://scripts/field_ward_fx.gd")
const AREA := [SPRING, MASS]
const FADE_SECONDS := {HEAL:1.45, HEMOSTASIS:0.50, MASS:1.68, REGEN:0.62, SPRING:0.62}
const Fx := preload("res://scripts/field_holy_fx.gd")

# A ward is a finite pool, independent of every periodic healing timer.
# Keep it in the field, never in the persistent player or NPC dictionaries.
var ward: Dictionary = {}
var blessing: PhysicalBuff
var blessed: Dictionary = {}
var _original_combat: Dictionary = {}
var _boosted_combat: Dictionary = {}
var effects: Dictionary = {}
var gains: Array[Dictionary] = []
var aim_started := 0.0


func reset() -> void:
	_clear_blessing()
	ward.clear()
	effects.clear()
	gains.clear()


static func feet(field: Control, ally: Dictionary) -> Vector2:
	return field.position_on_map if is_same(ally, Game.player) else ally.at


static func can_place(field: Control, point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, field.world_size).has_point(point) and field._passable(point)


static func bleed(field: Control, ally: Dictionary) -> Dictionary:
	return field.player_bleed if is_same(ally, Game.player) else ally.get("bleed", {})


static func bleeding(field: Control, ally: Dictionary) -> bool:
	return bleed(field, ally).get("until", -1.0) > field.clock


# Mass Heal locks the list once before spending MP. The spring rechecks on each tick.
static func injured_in_area(field: Control, origin: Vector2, radius: float) -> Array[Dictionary]:
	var targets: Array[Dictionary] = []
	for group: Array in [[Game.player], field.party.actors, field.field_companions]:
		for ally: Dictionary in group:
			if ally.hp <= 0:
				continue
			var at := feet(field, ally)
			if origin.distance_squared_to(at) <= radius * radius and ally.hp < field.skills.heal_limit(ally) and field._clear_line(origin, at):
				targets.append(ally)
	return targets


func begin(field: Control, skill: Dictionary, ally: Dictionary, point: Vector2, amount: int, recipients: Array[Dictionary] = []) -> void:
	var duration := int(skill.get("effectDuration", 0)) / 1000.0
	if skill.id == WARD:
		ward = {"ally":ally, "start":field.clock, "until":field.clock + duration,
			"amount":amount, "max":amount, "broken":false}
		return
	var effect := {"id":skill.id, "start":field.clock, "ally":ally, "center":point,
		"amount":amount, "duration":duration, "radius":skill.get("radius", 0), "next":field.clock + 1.0}
	# Refresh the duration without delaying the next pulse or creating a second timer.
	# A moved spring or a new recipient starts a fresh one-second interval.
	var previous: Dictionary = effects.get(skill.id, {})
	if not previous.is_empty() and field.clock < previous.start + previous.duration:
		if (skill.id == REGEN and is_same(previous.ally, ally)) \
				or (skill.id == SPRING and point.is_equal_approx(previous.center)):
			effect.next = previous.next
	effects[skill.id] = effect
	if skill.id == MASS:
		for recipient in recipients:
			_restore(field, effect, recipient, field.clock)
	elif skill.id in [HEAL, HEMOSTASIS]:
		if skill.id == HEMOSTASIS:
			bleed(field, ally).clear()
		_restore(field, effect, ally, field.clock)


func bless(field: Control, skill: Dictionary, ally: Dictionary, level: int, holy_level: int) -> void:
	_clear_blessing()
	blessing = PhysicalBuff.new(field, skill, level, holy_level)
	blessed = ally
	if is_same(ally, Game.player):
		Game.physical_buffs[BLESSING] = blessing
	else:
		sync_blessing()


# Keep new equipment and growth when the buff ends. Each new loadout gets its
# own attack specs, so attacks already in flight retain their original power.
func sync_blessing() -> void:
	if not blessing:
		return
	if blessing.remaining() <= 0.0 or blessed.hp <= 0:
		_clear_blessing()
		return
	if is_same(blessed, Game.player) or is_same(blessed.combat, _boosted_combat):
		return
	_original_combat = blessed.combat
	_boosted_combat = _original_combat.duplicate()
	_boosted_combat.defense *= blessing.defense_factor
	if _original_combat.has("attacks"):
		_boosted_combat.attack *= blessing.attack_factor
		if _boosted_combat.has("offhandAttack"):
			_boosted_combat.offhandAttack *= blessing.attack_factor
		_boosted_combat.attacks = _original_combat.attacks.duplicate(true)
		for hand: Dictionary in _boosted_combat.attacks:
			hand.power *= blessing.attack_factor
	else:
		_boosted_combat.damage *= blessing.attack_factor
	blessed.combat = _boosted_combat


func _clear_blessing() -> void:
	if not blessing:
		return
	if Game.physical_buffs.get(BLESSING) == blessing:
		Game.physical_buffs.erase(BLESSING)
	if is_same(blessed.get("combat"), _boosted_combat):
		blessed.combat = _original_combat
	blessing = null
	blessed = {}
	_original_combat = {}
	_boosted_combat = {}


func ward_remaining(field: Control, ally: Dictionary) -> int:
	if ward.is_empty() or not is_same(ward.ally, ally) or field.clock >= ward.until or ally.hp <= 0:
		return 0
	return ward.amount


func ward_max(field: Control, ally: Dictionary) -> int:
	return ward.max if ward_remaining(field, ally) > 0 else 0


# Called only after avoidance and defense. The excess still enters normal HP handling.
func absorb(field: Control, ally: Dictionary, damage: int) -> int:
	var spent := mini(damage, ward_remaining(field, ally))
	if spent <= 0:
		return damage
	ward.amount -= spent
	ward.broken = ward.amount == 0
	ward.hit = field.clock
	var at := feet(field, ally)
	var source: Dictionary = field._source
	ward.direction = at.direction_to(source.at) if source.has("at") else Vector2.RIGHT
	# Combine simultaneous hits (e.g. poison and bleeding) only in the floating text.
	if not ward.has("notice") or field.clock - ward.notice.start >= 0.22:
		ward.notice = {"at":at + Vector2.UP * 52, "start":field.clock, "until":field.clock + 0.65,
			"amount":0, "px":16, "color":Color("#ffdf7c"), "outline":Color("#422d22")}
		field.effects.append(ward.notice)
	ward.notice.amount += spent
	ward.notice.label = "흡수 %d" % ward.notice.amount
	if damage > spent:
		field.effects.append({"at":at + Vector2.UP * 26, "until":field.clock + 0.65, "label":"-%d" % (damage - spent),
			"color":Color("#ffb690"), "outline":Color("#401722")})
	return damage - spent


func draw_ward_bar(view: Node2D, field: Control, ally: Dictionary, start: Vector2, width := 48) -> void:
	var remaining := ward_remaining(field, ally)
	if remaining <= 0:
		return
	var fill := maxi(1, roundi(float(width - 2) * remaining / ward.max))
	view.draw_rect(Rect2(start, Vector2(width, 5)), Color("#251926"))
	view.draw_rect(Rect2(start + Vector2.ONE, Vector2(fill, 3)), Fx.GOLD)
	view.draw_rect(Rect2(start + Vector2.ONE, Vector2(fill, 1)), Fx.IVORY)


func _restore(field: Control, effect: Dictionary, ally: Dictionary, when: float) -> void:
	var gain: int = field.skills.restore_hp(ally, effect.amount)
	if gain > 0:
		# Give simultaneous pulses opposite sides, leaving the head free for a shield or stun.
		var offset := 0
		var guarded: bool = not field.skills.shield.defense.is_empty() if is_same(ally, Game.player) else (
			ally.has("shield_ai") and not ally.shield_ai.defense.is_empty())
		var stunned: bool = when < (field.player_stun_until if is_same(ally, Game.player) else ally.get("stun_until", 0.0))
		if guarded or stunned or ward_remaining(field, ally) > 0 or (effect.id in [REGEN, SPRING] and effects.has(SPRING) \
				and effects.has(REGEN) and is_same(effects[REGEN].ally, ally)):
			offset = -40 if effect.id == REGEN else 40
		gains.append({"ally":ally, "id":effect.id, "at":when, "amount":gain, "offset":offset})


func advance(field: Control) -> void:
	if blessing:
		sync_blessing()
	if not ward.is_empty():
		var end: float = ward.hit + WardFx.BREAK_TIME if ward.broken else ward.until
		if field.clock >= end or ward.ally.hp <= 0:
			ward.clear()
	if effects.is_empty() and gains.is_empty():
		return
	var now: float = field.clock
	for id: String in effects.keys():
		var effect: Dictionary = effects[id]
		var age: float = now - effect.start
		if id not in AREA and effect.ally.hp <= 0:
			effects.erase(id)
			continue
		# Account for all missed seconds on a slow frame, including the final tick.
		while effect.next <= minf(now, effect.start + effect.duration) + 0.000001:
			var due: float = effect.next
			if id == SPRING:
				for ally in injured_in_area(field, effect.center, effect.radius):
					_restore(field, effect, ally, due)
			else:
				_restore(field, effect, effect.ally, due)
			effect.next += 1
		if age >= effect.duration + FADE_SECONDS[id]:
			effects.erase(id)
	for i in range(gains.size() - 1, -1, -1):
		var gain := gains[i]
		if gain.ally.hp <= 0 or now - gain.at >= (0.86 if gain.id in [REGEN, SPRING] else 1.45):
			gains.remove_at(i)


func draw_ground(field: Control) -> void:
	if blessing and field.clock - blessing.started < Fx.BLESSING_FLASH_SECONDS:
		Fx.draw_ground(field.world_view, BLESSING, feet(field, blessed), field.clock - blessing.started)
	if not ward.is_empty():
		WardFx.ground(field.world_view, feet(field, ward.ally), ward, field.clock)
	for id: String in effects:
		var effect: Dictionary = effects[id]
		var at: Vector2 = effect.center if id in AREA else feet(field, effect.ally)
		Fx.draw_ground(field.world_view, id, at, field.clock - effect.start, effect.radius)
	for gain in gains:
		if gain.id == MASS:
			Fx.draw_mass_target(field.world_view, feet(field, gain.ally), field.clock - gain.at)


func draw_front(field: Control) -> void:
	if blessing and field.clock - blessing.started < Fx.BLESSING_FLASH_SECONDS:
		Fx.draw_front(field.world_view, BLESSING, feet(field, blessed), field.clock - blessing.started)
	if not ward.is_empty():
		var target_at := feet(field, ward.ally)
		WardFx.front(field.world_view, target_at, ward, field.clock)
		if is_same(ward.ally, Game.player) or ward.ally.has("max_hp"):
			draw_ward_bar(field.world_view, field, ward.ally, target_at.round() + Vector2(-24, 12))
	for id: String in effects:
		if id not in AREA:
			var effect: Dictionary = effects[id]
			Fx.draw_front(field.world_view, id, feet(field, effect.ally), field.clock - effect.start)
	for gain in gains:
		var facing: int = gain.ally.get("facing", field.facing)
		if gain.id == MASS:
			Fx.draw_front(field.world_view, MASS, feet(field, gain.ally), field.clock - gain.at)
		Fx.draw_gain(field.world_view, gain.id, feet(field, gain.ally), field.clock - gain.at, gain.amount, facing, gain.offset)
