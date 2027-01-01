extends RefCounted

const Hero := preload("res://scripts/adventurer_preview.gd")
const SCALE := Hero.FieldWeapon.SCALE
const SPACING := 54.0
const SPEED := 220.0
const Orders := preload("res://scripts/party_orders.gd")
const Front := preload("res://scripts/raid_positions.gd")
const Rear := preload("res://scripts/raid_ranged.gd")
const DeathStrike := preload("res://scripts/field_death_strike.gd")
const PATH_BUDGET := 2

var front := Front.new()
var aim_point := Vector2.ZERO
var engaged := false
var tactics := preload("res://scripts/raid_threat.gd").new()
var command := Orders.Command.AUTO
var _paths := 0
var _paths_waiting: Array[int] = []
var _requested := {}
var _called_at := -INF
var actors: Array[Dictionary] = []
var _extent := Vector2.ZERO
var _leader: Vector2
var _boss: Vector2
var _last_bounds := Rect2()


func _init(field, participants: Array, slots: PackedVector2Array) -> void:
	_leader = slots[0]
	_boss = field.enemies[0].at
	# Resolve the same equipment and cosmetic overrides as the town square once.
	var preview := Hero.new()
	for i in range(1, participants.size()):
		var person: Dictionary = participants[i].actor
		var at := slots[i]
		var actor := {"ordinal":i, "kind":"raid_member", "member":participants[i], "at":at,
			"offset":at - _leader, "goal":at, "route":PackedVector2Array(),
			"route_goal":at, "repath_at":0.0, "facing":-1 if at.x < _boss.x else 1,
			"motion":float(i % 4), "walking":false}
		_extent = _extent.max((at - _leader).abs())
		if person.has_all(["appearance", "equipment", "gender", "hideHelmet"]):
			var stats: Dictionary = field.party.Profiles.profile({"id":person.id, "npc":person})
			actor.merge(field.party.combatant(preview, stats, i, Rear), true)
			Game.Potions.prepare_raid(actor)
			actor.raid_hold = false
			if actor.hp <= 0:
				actor.fallen_here = true
			field.party.actors.append(actor)
		else:
			# Early save slots may have only the companion's name.
			actor.look = {"gender":0, "armor":"Shirt", "skin":1, "eye":1, "hair":1, "color":0, "weapon":{}}
			actor.second = {}
		actors.append(actor)
	preview.free()
	field.party.orders.enter(field.party.actors)


func _available(field, point: Vector2, reserved: PackedVector2Array) -> bool:
	if not field._passable(point):
		return false
	for other in reserved:
		if point.distance_squared_to(other) < SPACING * SPACING:
			return false
	return true


func _targets(field, player: Vector2, boss: Vector2) -> void:
	_leader = player
	_boss = boss
	# Keep the wings together along the walls. Reserve individual standing
	# positions instead of sending everyone to the player's nearest open cell.
	var anchor := player.clamp(Vector2(220 + _extent.x, 300), field.world_size - _extent - Vector2(220, 160))
	var reserved := PackedVector2Array([player, boss])
	for actor in actors:
		var target: Vector2 = anchor + actor.offset
		if not _available(field, target, reserved):
			for i in 48:
				var candidate := target + Vector2.RIGHT.rotated(i * TAU / 8.0) * (SPACING + 2) * (1 + floori(i / 8.0))
				if _available(field, candidate, reserved):
					target = candidate
					break
			if not _available(field, target, reserved):
				target = actor.at
		actor.goal = target
		reserved.append(target)


# Only detours request a path. Remove stale requests when an actor changes
# orders, dies, stops or regains a direct route. Never throttle the hero.
func allow_path(actor: Dictionary) -> bool:
	var id: int = actor.ordinal
	_requested[id] = true
	if not _paths_waiting.has(id):
		_paths_waiting.append(id)
	if _paths >= PATH_BUDGET or _paths_waiting[0] != id:
		return false
	_paths_waiting.pop_front()
	_paths += 1
	return true


func toggle(field: Control, order: int) -> void:
	if not actors.any(func(actor): return actor.member.is_ally):
		return
	command = Orders.Command.AUTO if order == command else order
	_called_at = field.clock
	if command == Orders.Command.RALLY:
		_leader = Vector2.INF
		field.attack_held = false
		field.pending_offhand = {}
		field.skills.held_slot = -1
	for actor in actors:
		if not actor.member.is_ally:
			continue
		front.evasion.forget(actor)
		# Keep the reservation until the planner releases it this frame.
		if actor.has("melee"):
			actor.melee.cancel()
		elif actor.has("shooter"):
			actor.shooter.cancel()
		actor.route.clear()
		actor.repath_at = 0.0
		actor.erase("bench")
		actor.erase("waiting_since")


func _prepare(field: Control, boss: Dictionary, delta: float, hero_stats: Dictionary) -> void:
	if command == Orders.Command.RALLY and field.party.orders._offense > _called_at:
		command = Orders.Command.AUTO
	if not engaged and boss.hp > 0 and field.clock >= 3.0 and boss.behavior == field.Behavior.CHASE:
		engaged = true
		field.party.orders._register(boss, field.clock)
		for actor: Dictionary in field.party.actors:
			actor.review_at = field.clock + (actor.ordinal % 5) * 0.04
			actor.route.clear()
			actor.repath_at = 0.0
	if engaged and boss.hp <= 0:
		engaged = false
		_leader = Vector2.INF
		field._release_targets()
		field.party.orders.enter(field.party.actors)
		front = Front.new()
	for actor: Dictionary in field.party.actors:
		if actor.hp <= 0:
			continue
		Game.recover_stamina(actor, actor.combat, field.clock - actor.last_attack, delta)
		var order := command if actor.member.is_ally else Orders.Command.AUTO
		actor.raid_hold = order == Orders.Command.HOLD
		if engaged and order in [Orders.Command.AUTO, Orders.Command.HOLD]:
			actor.order = Orders.State.ENGAGE
			actor.focus = boss
		else:
			actor.order = Orders.State.FOLLOW
			actor.erase("focus")
		if engaged and delta > 0 and actor.potion_counts.hp > 0:
			Game.Potions.try_drink(field, actor, "hp", 0, tactics.at_risk(field, boss, actor))
	if engaged:
		tactics.protect(field, boss, hero_stats)
		var bounds: Rect2 = field._enemy_bounds(boss)
		if bounds != _last_bounds:
			_last_bounds = bounds
			aim_point = visible_center(field, bounds)
		front.plan(field, boss, delta)


# At the north ledge or a brazier the centre of a tall body may be inside
# the scenery even when its feet are on open floor. Aim within its hit box.
static func visible_center(field: Control, bounds: Rect2) -> Vector2:
	var point := bounds.get_center()
	if not field._clear_line(point, point):
		point.y = bounds.end.y - 1.0
	return point


func _separate(field: Control, actor: Dictionary, occupied: PackedVector2Array, delta: float) -> void:
	# A passing player gets a small, local correction on the NPC side only.
	# The 60 px party gap would break the two interleaved attack rows.
	var gap := 32.0 if engaged else 40.0
	var at: Vector2 = actor.at
	for other: Vector2 in occupied:
		var separation := at - other
		if separation.length_squared() >= gap * gap:
			continue
		var away := separation.normalized() if not separation.is_zero_approx() else Vector2.RIGHT
		var push := away * minf(gap - separation.length(), SPEED * delta)
		var course: Vector2 = actor.goal - at
		if course.dot(away) < 0.0:
			var side := away.orthogonal()
			push += side * minf(SPEED * delta, 10) * (-1 if side.dot(course) < 0 else 1)
		var next: Vector2 = field._move(at, push)
		if field._open_segment(at, next):
			at = next
			actor.at = next


func advance(field, delta: float, hero_stats: Dictionary = {}) -> void:
	_paths = 0
	_requested.clear()
	var player: Vector2 = field.position_on_map
	var boss: Vector2 = field.enemies[0].at
	_prepare(field, field.enemies[0], delta, hero_stats)
	if (not engaged or command == Orders.Command.RALLY or actors.size() > field.party.actors.size()) and (
			player.distance_squared_to(_leader) >= 36 or boss.distance_squared_to(_boss) >= 144):
		_targets(field, player, boss)
	var warning = field.enemies[0].get("technique")
	if not warning is DeathStrike or not warning.active() or warning.released:
		warning = null
		front.evasion.clear()
	var occupied := PackedVector2Array([player])
	# The knight's shadow can pass over a volunteer without pushing them.
	if not field._airborne(field.enemies[0]):
		occupied.append(boss)
	for actor in actors:
		if actor.get("hp", 1) <= 0:
			front.evasion.forget(actor)
			if actor.has("shooter"):
				actor.shooter.cancel()
			continue
		var before: Vector2 = actor.at
		var order := command if actor.member.is_ally else Orders.Command.AUTO
		var stunned: bool = field.clock < actor.get("stun_until", 0.0)
		var fixed: bool = order in [Orders.Command.STOP, Orders.Command.HOLD] or stunned
		if actor.has("shooter") and (stunned or not actor.has("focus")):
			actor.shooter.cancel()
		if actor.has("focus") and actor.focus.hp > 0 and not stunned:
			if actor.ranged:
				actor.shooter.advance(field, actor, delta)
			else:
				front.advance(field, actor, delta)
		elif not fixed and (not engaged or order == Orders.Command.RALLY or not actor.has("id")) and before.distance_squared_to(actor.goal) > 1:
			field._pursue_point(actor, actor.goal, SPEED * delta)
		if actor.has("shield_ai"):
			actor.shield_ai.advance(field, actor, delta)
		if not fixed:
			var guard: bool = warning != null and actor.has("focus") and order == Orders.Command.AUTO
			# Don't cross back into a warning on the way to an attack slot,
			# or let a passing ally push an escaped fighter back inside.
			if guard and actor.at != before and Front.Evasion.hazard(warning, actor.at, field.clock) >= 0 \
					and Front.Evasion.hazard(warning, before, field.clock) < 0:
				actor.at = before
			var walked: Vector2 = actor.at
			_separate(field, actor, occupied, delta)
			if actor.at != walked:
				# A turn made of two valid moves can cut across the lip
				# of a brazier if interpolated as a single frame.
				if not field._open_segment(before, actor.at) or (guard and \
						Front.Evasion.hazard(warning, actor.at, field.clock) >= 0 and \
						Front.Evasion.hazard(warning, walked, field.clock) < 0):
					actor.at = walked
		occupied.append(actor.at)
		var moved: Vector2 = actor.at - before
		actor.walking = moved.length_squared() > 0.01
		if absf(moved.x) > 0.1:
			actor.facing = -1 if moved.x > 0 else 1
		actor.motion = fmod(actor.motion + delta * (12 if actor.walking else 6), 4.0)
		if actor.has("melee") and actor.melee.spear_carry:
			actor.melee.advance_spear(actor, moved, delta)
	for i in range(_paths_waiting.size() - 1, -1, -1):
		if not _requested.has(_paths_waiting[i]):
			_paths_waiting.remove_at(i)


static func draw_shadow(canvas: CanvasItem, actor: Dictionary, now: float) -> void:
	var at: Vector2 = actor.at.round()
	if actor.has("shield_ai") and actor.shield_ai.bash.active():
		at += actor.shield_ai.bash.step_offset(now)
	Hero.draw_ground_shadow(canvas, at + Vector2.DOWN * SCALE, SCALE)


static func draw_fallen(canvas: CanvasItem, actor: Dictionary) -> void:
	var at: Vector2 = actor.at.round() + Vector2(-24 * actor.facing, -4)
	var pose := Transform2D(PI * actor.facing / 2, Vector2(actor.facing, 1) * SCALE, 0, at)
	canvas.draw_set_transform_matrix(pose.translated_local(-Hero.FEET))
	Hero.draw_body(canvas, actor.look, 0, false, Color("#aa9c92cc"), Vector2.ZERO)
	canvas.draw_set_transform(Vector2.ZERO)


static func draw_body(canvas: CanvasItem, actor: Dictionary, clock: float) -> void:
	var at: Vector2 = actor.at.round()
	var pose := Transform2D(0, Vector2(actor.facing, 1) * SCALE, 0, at)
	canvas.draw_set_transform_matrix(pose.translated_local(-Hero.FEET))
	var age: float = clock - actor.get("taunt_started", -INF)
	var lift := smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(0.22, 0.47, age)) if age < 0.47 else 0.0
	Hero.draw_body(canvas, actor.look, int(actor.motion), actor.walking, Color.WHITE, -Vector2.ONE * lift)
	if lift > 0:
		canvas.draw_set_transform_matrix(pose.translated_local(-Hero.FEET + Vector2(1, -4) * lift))
	Hero.draw_resting_equipment(canvas, actor.look, actor.second, int(actor.motion), actor.walking)
	canvas.draw_set_transform(Vector2.ZERO)
