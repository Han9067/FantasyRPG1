extends RefCounted

# This state belongs to one expedition. Never attach party targeting information
# to a saved NPC, a monster definition, or the hostile pursuit controller.
const Positions := preload("res://scripts/party_positions.gd")

enum State { FOLLOW, WATCH, ENGAGE, WITHDRAW, REGROUP }
const WATCH := 320.0
const MELEE := 256.0
const RANGED := 384.0
const DIRECT := 640.0
const RECALL := 512.0
const CLOSE := 160.0
const CHANGE_MARGIN := 25.0

enum Command { AUTO, RALLY, HOLD, STOP }
const TITLES := ["", "집결", "대기", "정지"]
var command := Command.AUTO
var rally: bool:
	get: return command == Command.RALLY
var epoch := 0
var _last_recall := 0
var threats: Array[Dictionary] = []
var _alert := false
var _scan_at := 0.0
var _rate_at := 0.0
var _check_at := 0.0
var _offense := -INF
var _withdraw_until := -INF
var _away_time := 0.0
var _away_length := 0.0
var _heading := Vector2.ZERO
var _away := false
var _retreat_point := Vector2.ZERO
var _explicit := false
var _pending: Array[Dictionary] = []


func _reset_motion() -> void:
	_away_time = 0.0
	_away_length = 0.0
	_heading = Vector2.ZERO
	_away = false


func _clear() -> void:
	_explicit = false
	epoch += 1
	_last_recall = epoch
	threats.clear()
	_pending.clear()
	_reset_motion()
	_rate_at = 0.0
	_check_at = 0.0


func enter(actors: Array) -> void:
	_clear()
	_alert = false
	_scan_at = 0.0
	_withdraw_until = -INF
	_offense = -INF
	for actor: Dictionary in actors:
		_assign(actor, State.FOLLOW)


static func _assign(actor: Dictionary, state: State, target: Dictionary = {}) -> void:
	if actor.get("order") == state and (target.is_empty() or is_same(actor.get("focus"), target)):
		return
	if actor.has("focus") and not is_same(actor.focus, target):
		Positions.clear(actor)
		actor.erase("strike")
		if actor.has("humanoid"):
			actor.humanoid.stop_attack()
	# A formation detour must not leak into a new engagement (or vice versa).
	if actor.get("order") == State.ENGAGE or state == State.ENGAGE or state == State.WITHDRAW:
		actor.route = PackedVector2Array()
		actor.repath_at = 0.0
		actor.blocked_time = 0.0
	actor.order = state
	if target.is_empty():
		actor.erase("focus")
	else:
		actor.focus = target


func _withdraw(field: Control) -> void:
	_clear()
	for group: Array in [field.party.actors, field.field_companions]:
		for actor: Dictionary in group:
			_assign(actor, State.WITHDRAW)


func prepare_flanks() -> bool:
	return command == Command.AUTO and not is_finite(_withdraw_until) and not _away and (_alert or not threats.is_empty())


func stationary() -> bool:
	return command == Command.HOLD or command == Command.STOP


func toggle(field: Control, requested := Command.RALLY) -> void:
	command = Command.AUTO if requested == command else requested
	_withdraw_until = -INF
	if requested == Command.HOLD:
		# Keep valid threats but release all movement reservations and unfinished swings.
		_reset_motion()
		_rate_at = 0.0
		for group: Array in [field.party.actors, field.field_companions]:
			for actor: Dictionary in group:
				_assign(actor, State.WATCH)
	else:
		_withdraw(field)
	if rally:
		field.attack_held = false
		field.pending_offhand = {}
		field.skills.held_slot = -1


# Only a new, successful offensive input releases a command. Delayed impacts
# carry their launch epoch, including projectiles already in flight at recall.
func offensive_input(now: float) -> void:
	_explicit = true
	_offense = now
	_withdraw_until = -INF
	if rally:
		command = Command.AUTO
	_reset_motion()


func _entry(enemy: Dictionary) -> Dictionary:
	for entry in threats:
		if is_same(entry.enemy, enemy):
			return entry
	return {}


func _register(enemy: Dictionary, now: float) -> Dictionary:
	var entry := _entry(enemy)
	if entry.is_empty():
		entry = {"enemy":enemy, "focus_until":-INF, "victims":{}}
		threats.append(entry)
	entry.last = now
	_rate_at = 0
	return entry


func contact(field: Control, enemy: Dictionary, launched: int) -> void:
	if field.party.actors.is_empty() and field.field_companions.is_empty():
		return
	if rally or command == Command.STOP or launched < _last_recall or is_finite(_withdraw_until) or enemy.hp <= 0:
		return
	if launched < enemy.get("party_protected_epoch", 0):
		return
	if field.position_on_map.distance_squared_to(enemy.at) > DIRECT * DIRECT:
		return
	enemy.erase("party_protected_until")
	_explicit = true
	var entry := _register(enemy, field.clock)
	entry.focus_until = field.clock + 2.0


func protect(field: Control, enemy: Dictionary) -> void:
	# Ignore pre-taming attacks on this enemy alone, including delayed magic.
	epoch += 1
	enemy.party_protected_epoch = epoch
	enemy.party_protected_until = field.clock + 3.0
	for list: Array in [threats, _pending]:
		for i in range(list.size() - 1, -1, -1):
			if is_same(list[i].enemy, enemy):
				list.remove_at(i)
	for group: Array in [field.party.actors, field.field_companions]:
		for actor: Dictionary in group:
			if is_same(actor.get("focus"), enemy):
				_assign(actor, State.WATCH)


static func _key(actor: Dictionary) -> String:
	if actor.is_empty():
		return "player"
	return actor.id if actor.has("id") else "pet:%s" % actor.get("roster_index", -1)


static func _valid(enemy: Dictionary, now: float) -> bool:
	return not enemy.is_empty() and enemy.hp > 0 and now >= enemy.get("party_protected_until", -INF)


func incoming(field: Control, enemy: Dictionary, victim: Dictionary) -> void:
	if field.party.actors.is_empty() and field.field_companions.is_empty():
		return
	if rally or command == Command.STOP or is_finite(_withdraw_until) or not _valid(enemy, field.clock):
		return
	if not threats.is_empty():
		_register(enemy, field.clock).victims[_key(victim)] = field.clock + 4.0
		return
	# Simultaneous hits must not restart the half-second reaction window.
	for hit in _pending:
		if is_same(hit.enemy, enemy):
			hit.victims[_key(victim)] = field.clock + 4.0
			return
	var victims := {}
	victims[_key(victim)] = field.clock + 4.0
	_pending.append({"enemy":enemy, "due":field.clock + 0.5, "victims":victims})


# Measure voluntary displacement, excluding knockback, dashes and blocked input.
# Use the direction away from the group even if enemies run at the same speed.
func moved(field: Control, previous: Vector2, delta: float, dash: bool) -> void:
	if command != Command.AUTO or (threats.is_empty() and _pending.is_empty() and not is_finite(_withdraw_until)):
		if _away:
			_reset_motion()
		return
	var step: Vector2 = field.position_on_map - previous
	if dash or step.length_squared() < 0.0001:
		_reset_motion()
		return
	var away := _heading
	if not is_finite(_withdraw_until):
		var nearest := INF
		var points: Array = threats if not threats.is_empty() else _pending
		for item: Dictionary in points:
			var distance := previous.distance_squared_to(item.enemy.at)
			if distance < nearest:
				nearest = distance
				_retreat_point = item.enemy.at
		away = _retreat_point.direction_to(previous)
	elif away == Vector2.ZERO:
		away = _retreat_point.direction_to(previous)
	var direction := step.normalized()
	if away.dot(direction) < 0.45:
		_reset_motion()
		return
	if direction.dot(_heading) < 0.6:
		_reset_motion()
		_heading = direction
	_away = true
	_away_time += delta
	_away_length += step.length()


func _check_motion(field: Control) -> void:
	var now: float = field.clock
	if is_finite(_withdraw_until):
		if _away:
			_withdraw_until = maxf(_withdraw_until, now + 0.2)
		elif now >= _withdraw_until:
			_withdraw_until = -INF
		return
	if not threats.is_empty() and now - _offense >= 1.5 and _away_time >= 1.0 and _away_length >= CLOSE:
		var heading := _heading
		_withdraw(field)
		_heading = heading
		_withdraw_until = now + 3.0
		return
	for i in range(_pending.size() - 1, -1, -1):
		var hit := _pending[i]
		if now < hit.due and threats.is_empty():
			continue
		_pending.remove_at(i)
		if _valid(hit.enemy, now) and (not _away or not threats.is_empty()):
			_register(hit.enemy, now).victims.merge(hit.victims, true)


# A waiting pet may assist on a different, already engaged target. Check
# only closer enemies and never steal a claim or open a new encounter.
func split_claim(field: Control, actor: Dictionary) -> Dictionary:
	if threats.size() < 2 or command != Command.AUTO or is_finite(_withdraw_until):
		return {}
	var distance: float = actor.at.distance_squared_to(actor.focus.at)
	var chosen := {}
	var claim := {}
	for entry in threats:
		var foe: Dictionary = entry.enemy
		if is_same(actor.focus, foe) or not _valid(foe, field.clock) or field.position_on_map.distance_squared_to(foe.at) > MELEE * MELEE:
			continue
		var d: float = actor.at.distance_squared_to(foe.at)
		if d >= distance or not Positions.clear_path(field, actor.at, foe.at):
			continue
		var spot := Positions.find(field, actor, foe)
		if not spot.is_empty() and field._open_segment(actor.at, foe.at + spot.offset):
			distance = d
			chosen = foe
			claim = spot
	if not chosen.is_empty():
		_assign(actor, State.ENGAGE, chosen)
		actor.split_until = field.clock + 1.0
	return claim


func _choose(field: Control, actor: Dictionary, now: float, ranged: bool, player: Vector2) -> Dictionary:
	var current: Dictionary = actor.get("focus", {})
	if actor.has("companion") and _valid(current, now) \
			and (now < actor.get("split_until", -INF) or Positions.Pets.attacking(actor)) \
			and not _entry(current).is_empty() and player.distance_squared_to(current.at) <= MELEE * MELEE:
		return current
	var guard: bool = actor.get("tactic") == Positions.Tactics.Role.GUARD and command == Command.AUTO
	if guard and actor.melee.active and _valid(current, now) and not _entry(current).is_empty() and player.distance_squared_to(current.at) <= MELEE * MELEE:
		return current
	var key := _key(actor)
	var choice := {}
	var best := -INF
	var retained := -INF
	for entry in threats:
		var enemy: Dictionary = entry.enemy
		var range_px := RANGED if ranged else MELEE
		if command == Command.HOLD:
			var reach := 600.0 if actor.get("ranged", false) else 64.0
			if actor.has("humanoid") and actor.humanoid.ranged:
				reach = actor.humanoid.BOW_RANGE
			if actor.has("melee"):
				reach = actor.melee.hands[actor.hand].reach + 28
			if actor.at.distance_squared_to(enemy.at) > reach * reach or not field._clear_line(actor.at, enemy.at):
				continue
		elif player.distance_squared_to(enemy.at) > range_px * range_px:
			continue
		var score := maxf(0, 20 - actor.at.distance_to(enemy.at) / 20.0)
		if entry.focus_until > now:
			score += 100
		if guard and threats.size() > 1:
			score += Positions.Tactics.protection(field, actor, enemy)
		if entry.victims.get("player", -INF) > now:
			score += 80
		if entry.victims.get(key, -INF) > now:
			score += 70
		for other in entry.victims:
			if other != key and other != "player" and entry.victims[other] > now:
				score += 60
				break
		if enemy.hp <= enemy.get("combat", {}).get("max", 0) * 0.2:
			score += 15
		if is_same(enemy, current):
			score += 40
			retained = score
		if score > best:
			best = score
			choice = enemy
	if best < retained + CHANGE_MARGIN:
		return current
	return choice


# A different weapon may change both the engagement range and the reach of HOLD.
func reconsider() -> void:
	_rate_at = 0.0


func advance(field: Control) -> void:
	var now: float = field.clock
	var player: Vector2 = field.position_on_map
	if command == Command.STOP:
		return
	if not rally and now >= _scan_at:
		_scan_at = now + 0.2
		_alert = false
		for enemy: Dictionary in field.enemies:
			if enemy.hp > 0 and player.distance_squared_to(enemy.at) <= WATCH * WATCH and field._clear_line(player, enemy.at):
				_alert = true
				break
	for i in range(threats.size() - 1, -1, -1):
		var row := threats[i]
		var enemy: Dictionary = row.enemy
		if not _valid(enemy, now) or player.distance_squared_to(enemy.at) > DIRECT * DIRECT or (now - row.last > 4.0 and enemy.behavior != field.Behavior.CHASE):
			threats.remove_at(i)
			_rate_at = 0
	if now >= _check_at:
		_check_at = now + 0.1
		_check_motion(field)
	var rate := now >= _rate_at
	if rate:
		_rate_at = now + 0.3
	for group: Array in [field.party.actors, field.field_companions]:
		for actor: Dictionary in group:
			if actor.hp <= 0:
				continue
			if actor.get("retreating", false) or now < actor.get("safe_until", -INF):
				_assign(actor, State.FOLLOW)
				continue
			var distance := player.distance_to(actor.at)
			var prior: int = actor.get("order", State.FOLLOW)
			var returning: bool = prior in [State.WITHDRAW, State.REGROUP] and actor.at.distance_to(actor.goal) > 36 and not (_explicit and distance <= RANGED)
			if not stationary() and (rally or is_finite(_withdraw_until) or distance >= RECALL or (distance > RANGED and (prior == State.ENGAGE or not threats.is_empty())) or returning):
				_assign(actor, State.WITHDRAW if distance > CLOSE else State.REGROUP)
				continue
			if threats.is_empty():
				_assign(actor, State.WATCH if _alert else State.FOLLOW)
				continue
			var target: Dictionary = actor.get("focus", {})
			if rate or (not target.is_empty() and not _valid(target, now)):
				var ranged: bool = actor.get("ranged", false) or (actor.has("humanoid") and actor.humanoid.ranged)
				target = _choose(field, actor, now, ranged, player)
			if not target.is_empty():
				_assign(actor, State.ENGAGE, target)
			else:
				_assign(actor, State.WATCH)
	_explicit = false


func can_hit(enemy: Dictionary, now: float, launched: int = epoch) -> bool:
	return launched >= maxi(_last_recall, enemy.get("party_protected_epoch", 0)) and not rally and command != Command.STOP and not is_finite(_withdraw_until) and _valid(enemy, now) and not _entry(enemy).is_empty()
