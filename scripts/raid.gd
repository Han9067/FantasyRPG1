extends RefCounted

# The journey owns the entire test contract. No pointers to a previous
# character, UI nodes or NPC objects survive a slot change.
const Muster := preload("res://scripts/raid_muster.gd")
const BOSS := "death_knight"
const TITLE := "죽음의 기사 토벌"
const MINIMUM := 12
const LEGACY_MINIMUM := 16
const DAYS := 60
const CHANCES := [35, 45, 60, 75, 100, 100]
const PENALTY_PREVIEW := "도시 평판 -500  ·  길드 공헌도 -1,000  ·  30일 참여 제한"

var state: Dictionary:
	get: return Game.player.get("raid", {})


func start() -> bool:
	if Game.player.is_empty() or not state.is_empty() or Game.city(Game.player.city).is_empty():
		return false
	var today := int(Game.player.elapsedDays)
	Game.player.raid = {
		"boss": BOSS, "recruitLimit": MINIMUM, "city": int(Game.player.city), "started": today, "deadline": today + DAYS,
		"seed": randi(), "status": "open", "npcs": [], "joined": false, "allies": [],
		"announced": false, "warning": 0, "failureSeen": false,
	}
	Game.add_activity("guild", "레이드 발생", "%s · %s" % [city_name(), TITLE])
	return true


func reset() -> void:
	Game.player.erase("raid")


func city_name() -> String:
	return Game.city(state.city).name


func local() -> bool:
	return not state.is_empty() and int(Game.player.city) == state.city


func active() -> bool:
	return state.get("status") == "open"


func remaining() -> int:
	if not active():
		return 0
	return maxi(0, int(state.deadline) - int(Game.player.elapsedDays))


func count() -> int:
	if state.is_empty():
		return 0
	return state.npcs.size() + (1 + state.allies.size() if state.joined else 0)


func participants() -> Array:
	return Muster.participants()


func ready() -> bool:
	return active() and state.joined and count() >= MINIMUM


func departure_due() -> bool:
	return ready() and state.announced and local()


func join() -> bool:
	if not active() or not local() or state.joined or Guild.rank_index() < 0:
		return false
	state.allies = Muster.allies()
	state.joined = true
	Game.add_activity("guild", "레이드 참여", "%s · 일행 %d명" % [TITLE, 1 + state.allies.size()])
	if ready():
		_log_ready()
	return true


func _log_ready() -> void:
	Game.add_activity("guild", "출발 준비 완료", "%s 길드 · %d명" % [city_name(), count()])


# Older journeys may assign their first NPC pets on load. Recheck only the
# external roster after that step. Never split a team or rewrite history.
func restore_enrollment() -> void:
	var r := state
	if r.get("status") not in ["open", "standby"]:
		return
	var excluded := {}
	for id: String in r.npcs:
		if not Muster.accepts_raid(id):
			excluded[id] = true
	if excluded.is_empty():
		return
	for team: Array in Game.player.npcParties:
		if team.any(func(id): return excluded.has(id)):
			for id: String in team:
				excluded[id] = true
	var was_full := count() >= MINIMUM
	r.npcs = r.npcs.filter(func(id): return not excluded.has(id))
	if not was_full:
		return
	# Keep an earned departure available without rerolling the whole list,
	# spending days, drawing from the global RNG or repeating the ready alert.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([r.seed, "raid_replacements", r.npcs])
	while count() < MINIMUM:
		var ids := Muster.recruit(r.npcs, rng)
		if ids.is_empty():
			r.announced = false
			r.status = "open" if r.deadline > Game.player.elapsedDays else "expired"
			return
		r.npcs.append_array(ids)


# Rolls depend only on the saved seed, the day and the number already recruited.
# Loading a save or opening a board never advances the random sequence.
func recruit(observer := -1, manual := true) -> bool:
	if not active() or count() >= MINIMUM:
		return false
	var elapsed := int(Game.player.elapsedDays) - int(state.started)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([state.seed, elapsed, state.npcs.size()])
	if not manual and (elapsed < 1 or rng.randi_range(1, 100) > CHANCES[floori((elapsed - 1) / 10.0)]):
		return false
	var ids := Muster.recruit(state.npcs, rng)
	if ids.is_empty():
		return false
	state.npcs.append_array(ids)
	if (observer == -1 and local()) or observer == state.city:
		var leader: String = Game.npc_roster(state.city).filter(func(npc): return npc.id == ids[0])[0].name
		var who := "%s 파티 %d명" % [leader, ids.size()] if ids.size() > 1 else leader
		Game.add_activity("guild", "레이드 합류", "%s · 총 %d명" % [who, count()])
	if ready():
		_log_ready()
	return true


func advance_day(observer: int) -> void:
	if not active():
		return
	if remaining() == 0:
		_expire(observer)
		return
	recruit(observer, false)
	if state.joined and remaining() in [30, 10, 5, 1]:
		Game.add_activity("guild", "레이드 기한", "%s · %d일 남음" % [city_name(), remaining()])


# Debug controls shorten only this contract, never world time or markets.
func shorten(days: int) -> void:
	if not active() or days < 0 or days >= remaining():
		return
	state.deadline = int(Game.player.elapsedDays) + days
	if days == 0:
		_expire(int(Game.player.city))


func _expire(observer: int) -> void:
	state.status = "expired"
	if state.joined or observer == state.city:
		Game.add_activity("failure", "레이드 기한 만료", "%s · %s" % [city_name(), TITLE])
	# No live deductions, cooldown, guild failures, loot or city damage in the test.
	if state.joined:
		Game.record("레이드 테스트 실패 · %s · 개인 불이익 미적용" % TITLE)


# Re-use the original standby snapshot, including saves from before RAID 09.
func can_enter() -> bool:
	return local() and state.status == "standby" and state.joined and count() >= MINIMUM


func depart() -> bool:
	if not departure_due():
		return false
	state.status = "standby"
	Game.add_activity("guild", "레이드 출발 대기", "%s · %d명" % [city_name(), count()])
	return true


# Show only the current notice after a long trip, a rest or an expedition.
# A readiness notice includes the deadline, so it also counts as a warning.
func notice() -> String:
	if not state.get("joined", false):
		return ""
	if state.status == "expired" and not state.failureSeen:
		return "expired"
	if not active():
		return ""
	if ready() and not state.announced:
		return "ready"
	if remaining() <= 1 and state.warning != 1:
		return "last"
	if remaining() <= 10 and state.warning == 0:
		return "warning"
	return ""


func acknowledge(kind: String) -> void:
	if kind.is_empty() or kind != notice():
		return
	if kind == "expired":
		state.failureSeen = true
		return
	if kind == "ready":
		state.announced = true
	if remaining() <= 10:
		state.warning = 1 if remaining() <= 1 else 10


func misses_deadline(days: int) -> bool:
	return active() and state.joined and days >= remaining()


# A released pet can shift every later slot, including two otherwise identical
# pets. Preserve display data once, just before an expired roster can diverge.
func keep_expired_roster() -> void:
	var r := state
	if r.get("status") != "expired" or not r.joined or r.has("archivedSlots"):
		return
	r.archivedSlots = {}
	var allies := Muster.ally_map(Game.player, Game.npc_roster())
	for id: String in r.allies:
		if id.begins_with("pet:") or id.begins_with("member:"):
			var actor: Dictionary = allies[id]
			var kind: String = actor.get("kind", "")
			var species: Dictionary = Game.data.monsters.get(kind, {})
			r.archivedSlots[id] = {"kind":kind, "name":actor.get("name", species.get("name", "동료")),
				"level":int(actor.get("level", species.get("level", 0))), "hp":int(actor.get("hp", 0)),
				"weapon":actor.get("weapon", "")}


# Enrollment uses slot numbers. Never let a survivor inherit a dead pet's place.
func remove_pet(index: int) -> void:
	if not state.get("joined", false):
		return
	if state.status == "expired":
		keep_expired_roster()
		return
	for i in range(state.allies.size() - 1, -1, -1):
		var id: String = state.allies[i]
		if not id.begins_with("pet:"):
			continue
		var slot := int(id.trim_prefix("pet:"))
		if slot == index:
			state.allies.remove_at(i)
		elif slot > index:
			state.allies[i] = "pet:%d" % (slot - 1)
	if count() < MINIMUM:
		state.announced = false
		state.status = "open"


func _valid_archive(r: Dictionary) -> bool:
	if not r.has("archivedSlots"):
		return true
	if r.status != "expired" or not r.joined or not r.archivedSlots is Dictionary:
		return false
	for id: Variant in r.archivedSlots:
		if not id is String or id not in r.allies or not (id.begins_with("pet:") or id.begins_with("member:")):
			return false
		var row: Variant = r.archivedSlots[id]
		if not row is Dictionary or not row.get("name") is String or not row.get("kind") is String:
			return false
		if row.size() != 5 or not row.get("level") is int or not row.get("hp") is int or not row.get("weapon") is String:
			return false
	return true


# Validate detached slot data before it can replace the current journey.
# A corrupt registration must go through the normal backup recovery path.
func valid(saved: Dictionary) -> bool:
	if not saved.has("raid"):
		return true
	var r: Variant = saved.raid
	if not r is Dictionary or r.get("boss") != BOSS or r.get("status") not in ["open", "expired", "standby"]:
		return false
	for key in ["city", "seed", "started", "deadline", "warning"]:
		if not r.get(key) is int:
			return false
	for key in ["joined", "announced", "failureSeen"]:
		if not r.get(key) is bool:
			return false
	if not r.get("npcs") is Array or not r.get("allies") is Array or not saved.has_all(["elapsedDays", "npcParties", "randomNpcs"]):
		return false
	if Game.city(r.city).is_empty() or r.warning not in [0, 1, 10] or r.started < 0 or r.started > saved.elapsedDays:
		return false
	if r.deadline < r.started or r.deadline - r.started > DAYS or (r.status == "open" and r.deadline <= saved.elapsedDays):
		return false
	if r.status == "expired" and r.deadline > saved.elapsedDays:
		return false
	if not r.joined and (not r.allies.is_empty() or r.announced or r.warning or r.failureSeen):
		return false
	if (r.status == "standby" and not r.announced) or (r.failureSeen and r.status != "expired"):
		return false
	if r.announced and 1 + r.allies.size() + r.npcs.size() < MINIMUM:
		return false
	# An earlier contract could finish recruitment with a team of four at 15,
	# then admit the player and three allies. Never truncate a saved team.
	var limit: Variant = r.get("recruitLimit", LEGACY_MINIMUM)
	if not limit is int or limit not in [MINIMUM, LEGACY_MINIMUM]:
		return false
	if r.allies.size() > Muster.MAX_ALLIES or r.npcs.size() > limit + 3:
		return false
	var residents: Array = Game.data.npcs + saved.randomNpcs
	if not _valid_archive(r):
		return false
	var allies := Muster.registered(saved, residents)
	var used := {}
	for id in r.allies:
		if not id is String or not allies.has(id) or used.has(id):
			return false
		used[id] = true
	var locals := {}
	var towns: Dictionary = saved.get("npcCities", {})
	for actor: Dictionary in residents:
		if r.status == "expired" or int(towns.get(actor.id, actor.city)) == r.city:
			locals[actor.id] = true
	var teams := {}
	for ids: Array in saved.npcParties:
		for id in ids:
			teams[id] = ids
	var i := 0
	while i < r.npcs.size():
		var leader: Variant = r.npcs[i]
		if not leader is String or i >= limit:
			return false
		var team: Array = teams.get(leader, [leader])
		for id: String in team:
			if i >= r.npcs.size() or r.npcs[i] != id or not locals.has(id) or used.has(id):
				return false
			used[id] = true
			i += 1
	return true
