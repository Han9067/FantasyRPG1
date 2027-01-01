extends RefCounted

const Weapon := preload("res://scripts/field_weapon.gd")
const Preview := preload("res://scripts/adventurer_preview.gd")
const Positions := preload("res://scripts/party_positions.gd")
const ShieldFx := preload("res://scripts/field_shield_fx.gd")
const PIVOT := Vector2(0, -20)
const JAB_REACH := 42.0
const JAB_CONTACT := 0.130
const JAB_END := 0.327


class Hand:
	var sprite: Dictionary
	var art: Texture2D
	var swing: Weapon.Swing
	var length := 0.0
	var width := 5.0
	var reach := JAB_REACH
	var duration := JAB_END
	var thrust := false
	var second: bool

	func _init(spec: Dictionary) -> void:
		second = spec.slot == "right"
		sprite = Game.npc_weapon_sprite(spec.type)
		if sprite.is_empty():
			return
		art = Game.texture(Preview.ROOT + sprite.path + ".png")
		length = Weapon.blade_length(art, sprite)
		width = clampf(Weapon.visible_rect(art).size.x * 0.32, 1, 4) * Weapon.SCALE
		duration = Weapon.motion_duration(sprite, spec.interval)
		thrust = sprite.family == "two_spear"
		swing = Weapon.basic_swing(sprite, duration)
		reach = (length + (20 if thrust else 11)) * Weapon.SCALE

	func center(actor: Dictionary) -> Vector2:
		if not art:
			return actor.at.round() + Vector2.UP * 16
		var bob := Preview.body_bob(int(actor.motion), actor.walking)
		return actor.at.round() + PIVOT + (Vector2(0, bob) + Weapon.grip_offset(sprite)) * Weapon.SCALE


var spear_carry: Weapon.SpearCarry
var _waiting_for_thrust := false
var hands: Array[Hand] = []
var shortest := INF
var attack: Dictionary = {}
var strike_stats: Dictionary = {}
var active: Hand
var elapsed := 0.0
var aim := Vector2.RIGHT
var facing := 1
var previous_center := Vector2.ZERO
var victims: Array[Dictionary] = []
var epoch := 0


func _init(specs: Array) -> void:
	for spec: Dictionary in specs:
		var hand := Hand.new(spec)
		hands.append(hand)
		if hand.thrust:
			spear_carry = Weapon.SpearCarry.new()
		shortest = minf(shortest, hand.reach)


func cancel() -> void:
	_waiting_for_thrust = false
	active = null
	attack = {}
	strike_stats = {}
	victims.clear()
	elapsed = 0.0


# Leave room for limb motion and the target's idle bob. Both hands need
# to connect without shuffling between the two reaches every other blow.
func radius(bounds: Rect2, feet: Vector2, ray: Vector2) -> float:
	var edge := Weapon.bounds_entry(bounds.get_center() + ray * (bounds.size.length() + 1), bounds.get_center(), bounds)
	var extra := (edge - feet - PIVOT).dot(ray) if edge.is_finite() else 0.0
	return maxf(36.0, floorf(shortest * 0.82 + extra))


# Bounds and station offset here are both relative to the enemy's feet.
# Keep the shorter hand in reach and predict tip contact only for choosing
# a station. Actual damage always uses the animated weapon sweep.
func fits(actor: Dictionary, offset: Vector2, box: Rect2) -> bool:
	for hand in hands:
		var origin: Vector2 = offset + hand.center(actor) - actor.at.round()
		if origin.distance_to(origin.clamp(box.position, box.end)) > hand.reach + 1:
			return false
	return true


func tip_penalty(actor: Dictionary, offset: Vector2, box: Rect2) -> float:
	var hand := hands[0]
	var origin: Vector2 = offset + hand.center(actor) - actor.at.round()
	var split := origin + origin.direction_to(box.get_center()) * hand.length * Weapon.SCALE * Weapon.POLEARM_TIP_START
	var bounds := box.grow(hand.width)
	var entry := Weapon.bounds_entry(origin, box.get_center(), bounds)
	if entry.is_finite() and origin.distance_squared_to(entry) >= origin.distance_squared_to(split):
		return 0.0
	return 0.0 if bounds.has_point(split) else 32.0


func _ready_to_strike(field: Control, actor: Dictionary, hand: Hand, bounds: Rect2) -> bool:
	var center := hand.center(actor)
	if center.distance_to(center.clamp(bounds.position, bounds.end)) > hand.reach + 1:
		return false
	if not Positions.clear_path(field, actor.at, actor.focus.at):
		return false
	if actor.get("raid_hold", false) or field.party.orders.stationary():
		return true
	if not actor.has("member") and actor.at.distance_to(field.position_on_map) < 48.0:
		return false
	# Let the enemy close the gap. Never drag a melee enemy backwards
	# just to restore the ideal weapon distance.
	var offset: Vector2 = actor.at - actor.focus.at
	var desired: Vector2 = actor.station.offset
	var axis := desired.normalized()
	if offset.dot(axis) < 0:
		return false
	if absf(offset.cross(axis)) <= 14.0:
		return true
	# A polearm following a moving party may already have a clean tip strike
	# before lining up with the reserved ray. Never reach through a blocker
	# or keep swinging from an ally's feet. Resume the approach in recovery.
	if actor.has("member") or actor.tactic != Positions.Tactics.Role.POLEARM or field.clock < actor.next_attack:
		return false
	for other: Dictionary in field.party.actors:
		if not is_same(actor, other) and other.hp > 0 and actor.at.distance_squared_to(other.at) < 40 * 40:
			return false
	return tip_penalty(actor, Vector2.ZERO, Rect2(bounds.position - actor.at, bounds.size)) == 0.0


func advance(field: Control, actor: Dictionary, delta: float) -> void:
	if active:
		_sweep(field, actor, delta)
		return
	if not actor.has("station") and not actor.get("raid_hold", false) and not field.party.orders.stationary():
		return
	var enemy: Dictionary = actor.focus
	var bounds: Rect2 = field._enemy_bounds(enemy)
	var hand := hands[actor.hand]
	var point := hand.center(actor)
	aim = point.direction_to(bounds.get_center())
	if absf(aim.x) > 0.01:
		facing = 1 if aim.x > 0 else -1
	actor.facing = -facing
	if not _ready_to_strike(field, actor, hand, bounds):
		if not actor.has("member"):
			Positions.approach(field, actor, actor.combat.walkSpeed, delta)
		return
	if actor.has("station"):
		actor.station.blocked = 0.0
	# Only the next swing waits. Movement, an ongoing swing and evasion continue.
	if delta <= 0 or field.clock - actor.get("taunt_started", -INF) < 0.47 or field.clock < actor.get("cover_until", -INF):
		return
	if not field.party.orders.can_hit(enemy, field.clock):
		return
	var spec: Dictionary = field.party.begin_attack(actor, field.clock)
	if spec.is_empty():
		# Only an otherwise eligible, in-range follow-up holds the spear level.
		_waiting_for_thrust = hand.thrust and field.clock < actor.next_attack
		return
	if hand.thrust:
		spear_carry.begin()
	active = hand
	attack = spec
	# A level gained mid-swing should first affect the next attack.
	strike_stats = actor.combat
	previous_center = point
	epoch = field.party.orders.epoch
	_sweep(field, actor, delta)


func contact_finished() -> bool:
	if not active or not active.art:
		return elapsed >= JAB_CONTACT
	var end := active.swing.end if active.swing else Weapon.CUT_END
	return elapsed >= active.duration * (Weapon.Thrust.END if active.thrust else end)


func _sweep(field: Control, actor: Dictionary, delta: float) -> void:
	var before := elapsed
	elapsed = minf(elapsed + delta, active.duration)
	var center := active.center(actor)
	if not active.art:
		if before < JAB_CONTACT and elapsed >= JAB_CONTACT:
			var jab := Transform2D(0, center)
			jab.y = -aim * JAB_REACH
			_contact(field, actor, [jab], 1.0)
	else:
		var poses := Weapon.sweep_poses(before / active.duration, elapsed / active.duration, previous_center,
				center, aim, facing, active.second, true, 0.0, active.thrust, active.swing)
		if not poses.is_empty():
			_contact(field, actor, poses, active.length)
	previous_center = center
	if elapsed >= active.duration:
		cancel()
		_waiting_for_thrust = spear_carry != null
		if field.threat.taunt_level(actor) > 0 and field.clock >= actor.get("taunt_ready", 0.0):
			field.threat.next_guard = field.clock


func _contact(field: Control, actor: Dictionary, poses: Array[Transform2D], length: float) -> void:
	# Check authorization and bounds once per engaged target per tick, not once
	# per sample. Idle enemies and creatures being tamed never join a cleave.
	var area := Rect2(poses[0].origin, Vector2.ZERO)
	for pose in poses:
		area = area.expand(pose.origin).expand(pose * (Vector2.UP * length))
	for entry: Dictionary in field.party.orders.threats:
		var enemy: Dictionary = entry.enemy
		if enemy.hp <= 0 or enemy in victims:
			continue
		var bounds: Rect2 = field._enemy_bounds(enemy).grow(active.width)
		if not area.intersects(bounds, true) or not field.party.orders.can_hit(enemy, field.clock, epoch):
			continue
		for pose in poses:
			var tip := pose * (Vector2.UP * length)
			var contact := Weapon.bounds_entry(pose.origin, tip, bounds)
			if not contact.is_finite():
				continue
			if not Positions.clear_path(field, actor.at, enemy.at):
				break
			victims.append(enemy)
			var bonus: bool = attack.kind == "polearm" and Weapon.polearm_tip_hit(pose.origin, tip, bounds, contact)
			if field.npc_weapon_hit(actor, enemy, attack, bonus, strike_stats) > 0:
				if active.art:
					field.action_fx.melee_hit(contact, aim, field.clock, active.thrust)
				else:
					field.action_fx.jab_hit(contact, aim, field.clock)
			break


# Run even while following, evading, or out of combat. Consume readiness once
# per tick so losing a target or aborting an attack releases the pose.
func advance_spear(actor: Dictionary, moved: Vector2, delta: float) -> void:
	if not active:
		facing = -actor.facing
	var running: bool = moved.length() > actor.combat.walkSpeed * delta * 1.25
	var follow: bool = _waiting_for_thrust and not actor.spRecovering and actor.sp >= actor.combat.attacks[actor.hand].spCost
	var phase := elapsed / active.duration if active else -1.0
	spear_carry.advance(delta, phase, follow, actor.motion, actor.walking, running)
	_waiting_for_thrust = false


func aiming(actor: Dictionary, clock: float) -> bool:
	return active != null or ((spear_carry != null or actor.has("station")) and clock - actor.get("taunt_started", -INF) >= 0.47)


func draw(view: Node2D, actor: Dictionary, bash_age := -1.0) -> void:
	var step := ShieldFx.step_offset(facing, bash_age, aim) if bash_age >= 0 else Vector2.ZERO
	var body := Transform2D(0, Vector2(-facing, 1) * Weapon.SCALE, 0, actor.at.round() + step).translated_local(-Preview.FEET)
	var phase := elapsed / active.duration if active else -1.0
	var lean := ShieldFx.lean(bash_age) if bash_age >= 0 else Vector2.ZERO
	if active and active.thrust:
		lean = Weapon.Thrust.lean(phase)
	elif active and active.swing:
		lean = active.swing.lean(phase)
	for front: bool in [false, true]:
		if front:
			view.draw_set_transform_matrix(body)
			Preview.draw_body(view, actor.look, int(actor.motion), actor.walking, Color.WHITE, lean)
			if actor.second.get("family") == "one_shield":
				if bash_age >= 0:
					var grip := Preview.free_palm(true, int(actor.motion), actor.walking) + Vector2.RIGHT
					view.draw_set_transform_matrix(ShieldFx.shield_pose(body, grip, bash_age, aim))
				Preview.draw_shield(view, actor.look.skin, actor.second, int(actor.motion), actor.walking)
			elif hands[0].second:
				# Removing the main weapon can leave the offhand as the sole attack.
				Preview.draw_hand(view, actor.look.skin, {}, Preview.free_palm(false, int(actor.motion), actor.walking))
			elif actor.second.is_empty() and int(actor.look.weapon.get("equip_type", 0)) == 0:
				Preview.draw_hand(view, actor.look.skin, {}, Preview.free_palm(true, int(actor.motion), actor.walking), true)
			view.draw_set_transform(Vector2.ZERO)
		for hand in hands:
			if not hand.art:
				if front:
					var rest := body * Preview.free_palm(false, int(actor.motion), actor.walking)
					var extension := smoothstep(0.07, JAB_CONTACT, elapsed) - smoothstep(0.167, JAB_END, elapsed)
					var palm := rest.lerp(hand.center(actor) + aim * JAB_REACH, extension)
					view.draw_set_transform(palm.round(), 0, Vector2(-facing, 1) * Weapon.SCALE)
					Preview.draw_hand(view, actor.look.skin, {}, Vector2.ZERO)
					view.draw_set_transform(Vector2.ZERO)
			else:
				_draw_weapon(view, actor, hand, front, phase if hand == active else -1.0, step)


func _draw_weapon(view: Node2D, actor: Dictionary, hand: Hand, front: bool, phase: float, step: Vector2) -> void:
	var point := hand.center(actor) + step
	var swinging := hand == active
	var pose := Weapon.pose(point, aim, facing, phase, hand.second, false, true, 0, hand.thrust, hand.swing if swinging else null)
	var extension := hand.swing.extension(phase) if swinging and hand.swing else 0.0
	if hands.size() == 2:
		pose = Preview.dual_pose(pose, hand.sprite, hand.second, swinging, extension, facing, false)
	var foreground := hand.thrust or (swinging and -pose.y.y > 0) or (hand.second and extension < 0.35)
	if front != foreground:
		return
	if hand.thrust:
		pose = spear_carry.pose(pose, point, facing)
	if swinging:
		Weapon.draw_trail(view, pose, point, aim, facing, hand.second, phase, hand.length, hand.thrust, hand.swing)
	view.draw_set_transform_matrix(pose)
	var rect := Weapon.held_rect(hand.art, hand.sprite)
	rect.position += Preview.weapon_art_offset(hand.sprite)
	view.draw_texture_rect(hand.art, rect, false)
	var palm := Preview.field_palm(hand.art, hand.sprite)
	Preview.draw_hand(view, actor.look.skin, hand.sprite, palm, hand.second and not swinging)
	if int(hand.sprite.equip_type) > 0:
		Preview.draw_hand(view, actor.look.skin, hand.sprite, palm + Preview.support_offset(hand.sprite))
	view.draw_set_transform(Vector2.ZERO)
