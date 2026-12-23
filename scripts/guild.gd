extends Node

const Outpost := preload("res://scripts/guild_outpost.gd")
const THRESHOLDS := [0, 200, 500, 1000, 3000, 8000, 20000, 50000]
const TROPHIES := {"slime": "slime_gel", "goblin": "goblin_heart", "wolf": "wolf_teeth", "boar": "boar_tusk"}


func ledger() -> Dictionary:
	var state: Dictionary = Game.player.get_or_add("guild", {"active": {}, "boards": {}, "contribution": 0, "completed": 0, "failed": 0})
	var old: Dictionary = Game.player.get("quest", {})
	if not old.is_empty() and Game.data.monsters.has(old.get("target", "")):
		state.active["legacy"] = {"id":"legacy", "origin":old.city, "kind":old.target, "type":"hunt", "count":Game.QUEST_TARGET,
			"progress":old.kills, "gold":100, "points":25, "xp":0, "deadline":-1, "stars":1}
		Game.player.erase("quest")
	return state


func active() -> Dictionary:
	var state := ledger()
	for id: String in state.active.keys():
		var deadline := int(state.active[id].deadline)
		if deadline >= 0 and int(Game.player.elapsedDays) > deadline:
			state.active.erase(id)
			state.failed += 1
	return state.active


func rank_index() -> int:
	var rank := str(Game.player.adventurerRank)
	return Game.GRADES.find(rank) if rank.length() == 1 else -1


func promote() -> bool:
	var next := rank_index() + 1
	if next <= 0 or next >= THRESHOLDS.size() or ledger().contribution < THRESHOLDS[next]:
		return false
	Game.player.adventurerRank = Game.GRADES[next]
	Game.add_activity("guild", "모험가 승급", "%s등급 달성" % Game.player.adventurerRank)
	return true


func _monthly_offers(city: int, current: Dictionary) -> Array:
	var state := ledger()
	var key := str(city)
	var month := Game.date_label().rsplit(" ", true, 1)[0]
	var board_data: Dictionary = state.boards.get(key, {})
	if board_data.get("month") != month:
		board_data = {"month":month, "offers":_offers(city, month)}
		state.boards[key] = board_data
	# Prune saved boards too. Contract IDs change each month even for the same outpost.
	var offers: Array = board_data.offers
	for q: Dictionary in current.values():
		if q.type != "camp" or int(q.origin) != city:
			continue
		for i in range(offers.size() - 1, -1, -1):
			var offer: Dictionary = offers[i]
			if offer.type == "camp" and offer.kind == q.kind and offer.fort == q.fort:
				offers.remove_at(i)
	return offers


func board() -> Array:
	var city := int(Game.player.city)
	var current := active()
	var cards: Array = []
	for q: Dictionary in current.values():
		if int(q.origin) == city:
			cards.append(q)
	cards.append_array(_monthly_offers(city, current))
	return cards


# Keep the last spawn index stable across quest saves and re-entry.
func _camp_leader(kind: String, fort: bool) -> String:
	if not fort:
		return ""
	return "red_hood_bandit_leader" if kind == "red_hood_bandit" else "bandit_leader"


func _offers(city: int, month: String) -> Array:
	var targets: Array[Dictionary] = []
	for place: Dictionary in Game.data.map.cities:
		var days := Game.travel_days(int(place.id))
		if days > 0:
			targets.append({"id":int(place.id), "days":days})
	targets.sort_custom(func(a,b): return a.days < b.days)
	var hops := {city:0}
	var queue := [city]
	while not queue.is_empty():
		var origin := int(queue.pop_front())
		for edge: Dictionary in Game.data.routes:
			var dest := -1
			if int(edge.from) == origin:
				dest = int(edge.to)
			elif int(edge.to) == origin:
				dest = int(edge.from)
			if dest >= 0 and not hops.has(dest):
				hops[dest] = int(hops[origin]) + 1
				queue.append(dest)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([month, city, Game.player.adventurerRank])
	var kinds: Array[String] = []
	for kind: String in TROPHIES:
		var grade := Game.GRADES.find(Game.data.monsters[kind].grade)
		if grade >= rank_index() and grade <= rank_index() + 1:
			kinds.append(kind)
	var cards: Array = []
	for i in 12:
		var q := {"id":"%s/%d/%d" % [month, city, i], "origin":city, "progress":0, "stars":1, "xp":0, "duration":60}
		var camp := i == 11 and city not in [8, 10, 12, 13, 14]
		var fort := i == 10 and city not in [4, 8, 10, 12, 13, 14]
		if camp or fort:
			var special := city == 4
			var count := 13 if fort else rng.randi_range(8,10)
			var stars := 3 if fort or special else 2
			var kind := "red_hood_bandit" if special else "bandit"
			var leader := _camp_leader(kind, fort)
			q.merge({"type":"camp", "kind":kind, "fort":fort, "count":count, "stars":stars, "defeated":[],
				"points":10 + count * stars, "gold":count * stars * 20,
				"xp":floori(((count-1) * Game.kill_xp(kind) + Game.kill_xp(kind if leader.is_empty() else leader)) * 0.1)}, true)
		elif (i % 3 == 0 or kinds.is_empty()) and not targets.is_empty():
			var target: Dictionary = targets[0 if i == 0 else rng.randi_range(0, targets.size()-1)]
			q.merge({"type":"letter", "target":target.id, "duration":maxi(int(hops.get(target.id, 1)) * 30, int(target.days) * 2),
				"gold":maxi(60, roundi(60.0 * target.days / targets[0].days)), "points":18}, true)
		elif not kinds.is_empty():
			var kind: String = kinds[rng.randi_range(0, kinds.size()-1)]
			var trophy: String = TROPHIES[kind]
			var stars := Game.GRADES.find(Game.data.monsters[kind].grade) + 1
			# Only offer deliveries the player can actually supply.
			var owned := Game.quantity(trophy)
			var loot := i % 3 == 2 and owned > 0
			var count := rng.randi_range(1, mini(16,owned)) if loot else rng.randi_range(10,40)
			q.merge({"type":"loot" if loot else "hunt", "kind":kind, "item":trophy, "stars":stars, "count":count,
				"gold":floori(Game.data.items[trophy].price * count * 1.5) if loot else count * stars * 20,
				"points":10 + count * stars, "xp":floori(Game.kill_xp(kind) * count * 0.1)}, true)
		else:
			continue
		cards.append(q)
	return cards


func accept(q: Dictionary) -> bool:
	var current := active()
	if rank_index() < 0 or int(q.origin) != int(Game.player.city) or current.has(q.id):
		return false
	var offers := _monthly_offers(int(q.origin), current)
	if not offers.has(q):
		return false
	offers.erase(q)
	q.deadline = int(Game.player.elapsedDays) + int(q.duration)
	current[q.id] = q
	Game.mark_unread("journal")
	Game.record("%s 의뢰를 수락했습니다." % title(q))
	Game.add_activity("guild", "의뢰 수락", title(q))
	return true


func has_notice() -> bool:
	if rank_index() < 0:
		return true
	for q: Dictionary in active().values():
		if int(q.origin) == int(Game.player.city) and can_report(q):
			return true
		if q.type == "letter" and int(q.target) == int(Game.player.city) and q.progress == 0:
			return true
	return false


func deliver_letters() -> int:
	var delivered := 0
	for q: Dictionary in active().values():
		if q.type == "letter" and int(q.target) == int(Game.player.city) and q.progress == 0:
			q.progress = 1
			delivered += 1
	return delivered


func restore_kills(entries: Array[String]) -> void:
	# Older Godot saves kept only the most recent 40 events.
	var state := ledger()
	if state.has("kills"):
		if state.kills.has("elite_spider"):
			state.kills.blade_spider = state.kills.get("blade_spider", 0) + state.kills.elite_spider
			state.kills.erase("elite_spider")
		return
	state.kills = {}
	var by_name := {"거대 정예 거미": "blade_spider"}
	for kind: String in Game.data.monsters:
		by_name[Game.data.monsters[kind].name] = kind
	for entry: String in entries:
		var parts := entry.split(" 처치, 경험치 +", true, 1)
		if parts.size() == 2 and parts[1].is_valid_int() and by_name.has(parts[0]):
			var kind: String = by_name[parts[0]]
			state.kills[kind] = state.kills.get(kind, 0) + 1


func on_kill(kind: String, mission := "", spawn := -1) -> void:
	var kills: Dictionary = ledger().get_or_add("kills", {})
	kills[kind] = kills.get(kind, 0) + 1
	if kills[kind] == 1:
		Game.mark_unread("journal")
	for q: Dictionary in active().values():
		if q.type == "hunt" and q.kind == kind:
			q.progress = mini(q.count, q.progress + 1)
		elif q.type == "camp" and q.id == mission and spawn >= 0 and not q.defeated.has(spawn):
			q.defeated.append(spawn)
			q.progress = q.defeated.size()


func can_report(q: Dictionary) -> bool:
	if q.type == "loot":
		return Game.quantity(q.item) >= int(q.count)
	return q.progress >= q.get("count", 1)


func complete(q: Dictionary) -> bool:
	if not active().has(q.id) or int(Game.player.city) != int(q.origin) or not can_report(q):
		return false
	if q.type == "loot":
		for i in int(q.count):
			Game.consume_type(q.item)
	var state := ledger()
	state.active.erase(q.id)
	state.contribution += q.points
	state.completed += 1
	var city := str(int(q.origin))
	Game.player.cityReputation[city] = mini(99999, int(Game.player.cityReputation.get(city, 0)) + int(q.points))
	Game.player.fame += q.points
	Game.player.gold += q.gold
	Game.gain_experience(q.xp)
	Game.record("%s 완료, %d 실링" % [title(q), q.gold])
	Game.add_activity("guild", "의뢰 완료", title(q), int(q.gold))
	return true


func title(q: Dictionary) -> String:
	match q.type:
		"letter": return "%s 길드에 편지 전달" % Game.city(q.target).name
		"hunt": return "%s %d마리 처치" % [Game.data.monsters[q.kind].name, q.count]
		"loot": return "%s %d개 전달" % [Game.data.items[q.item].name, q.count]
		"camp":
			if q.fort:
				return "도적 요새 토벌"
			return "붉은 두건 도적단 야영지 토벌" if q.kind == "red_hood_bandit" else "도적 야영지 토벌"
	return ""


func progress(q: Dictionary) -> String:
	if q.type == "letter":
		return "전달 완료" if can_report(q) else "미전달"
	return "%d / %d" % [Game.quantity(q.item) if q.type == "loot" else q.progress, q.count]


func expeditions() -> Array:
	var result: Array = []
	for q: Dictionary in active().values():
		if q.type != "camp" or int(q.origin) != int(Game.player.city) or can_report(q):
			continue
		var site := "redcamp" if q.kind == "red_hood_bandit" else ("fort" if q.fort else "camp")
		var monsters: Array = []
		var leader_kind := _camp_leader(q.kind, q.fort)
		var names := [Game.data.monsters[q.kind].name]
		if not leader_kind.is_empty() and not q.defeated.has(int(q.count) - 1):
			names.append(Game.data.monsters[leader_kind].name)
		for i in int(q.count):
			if q.defeated.has(i):
				continue
			var leader := not leader_kind.is_empty() and i == int(q.count) - 1
			var at := Outpost.spawn_at(site, i, leader)
			monsters.append({"kind":leader_kind if leader else q.kind, "x":at.x, "y":at.y, "boss":leader, "spawn":i})
		var floor_data := {"outpost":site, "width":Outpost.SIZE.x, "height":Outpost.SIZE.y,
			"monsters":monsters, "walls":[], "trees":[], "no_respawn":true}
		result.append({"id":"guild/" + str(q.id), "mission":q.id, "city":q.origin, "type":"특수", "name":title(q).trim_suffix(" 토벌"),
			"monsters":names, "maps":1, "stars":q.stars, "floors":[floor_data]})
	return result
