extends Node

const Outpost := preload("res://scripts/guild_outpost.gd")
const THRESHOLDS := [0, 200, 500, 1000, 3000, 8000, 20000, 50000]
const MAX_OFFERS := 12
const OUTPOST_CITIES := [1, 2, 3, 4, 5, 6, 7, 9, 11]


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
	_expire(state)
	return state.active


func on_new_day() -> void:
	# Process each missed deadline on its actual date, including during travel.
	if Game.player.has("guild") and not Game.player.guild.active.is_empty():
		_expire(Game.player.guild)


func _expire(state: Dictionary) -> void:
	for id: String in state.active.keys():
		var q: Dictionary = state.active[id]
		if q.deadline < 0 or Game.player.elapsedDays <= q.deadline or _awaiting_report(q):
			continue
		state.active.erase(id)
		state.failed += 1
		var detail := "%s, %s" % [Game.city(q.origin).name, title(q)]
		Game.add_activity("guild", "의뢰 실패, 기한 만료", detail)
		Game.record("의뢰 기한 만료, " + detail)
		Game.mark_unread("journal")


func _awaiting_report(q: Dictionary) -> bool:
	# Inventory can be sold or discarded. Only a hand-in completes a delivery.
	return q.type != "loot" and can_report(q)


func deadline_label(q: Dictionary) -> String:
	if not q.has("deadline"):
		return "기한 %d일" % q.duration
	if _awaiting_report(q):
		return "보고 대기"
	if q.deadline < 0:
		return "기한 없음"
	var days := int(q.deadline) - int(Game.player.elapsedDays)
	return "오늘 마감" if days == 0 else "%d일 남음" % days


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


# Each monthly board is rolled once. Unlocking a rank reveals its cards without
# rerolling lower ranks, replacing accepted contracts or restoring paid ones.
func _monthly_offers(city: int, current: Dictionary) -> Array:
	var state := ledger()
	var key := str(city)
	var month := Game.date_label().rsplit(" ", true, 1)[0]
	var posted: Dictionary = state.boards.get(key, {})
	if posted.get("month") != month or not posted.has("ranked"):
		posted = {"month":month, "ranked":true, "offers":_offers(city, month)}
		state.boards[key] = posted
	# Contract IDs include the month. Compare actual objectives across months
	# instead, including contracts still waiting for a report.
	var taken := {}
	for q: Dictionary in current.values():
		taken[_objective(q)] = true
	var available: Array = []
	var offers: Array = posted.offers
	for i in range(offers.size() - 1, -1, -1):
		var q: Dictionary = offers[i]
		var target := _objective(q)
		var required := Game.GRADES.find(q.get("rank", "?"))
		if taken.has(target) or required < 0:
			offers.remove_at(i)
			continue
		taken[target] = true
		if required <= rank_index():
			available.push_front(q)
	return available


func _objective(q: Dictionary) -> String:
	match q.type:
		"letter": return "letter/%d" % q.target
		"loot": return "loot/" + str(q.item)
		"hunt": return "hunt/%d/%s" % [q.origin, q.kind]
		"camp": return "camp/%d/%s/%s" % [q.origin, q.kind, q.fort]
	return str(q.id)


func board() -> Array:
	if rank_index() < 0:
		return []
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


func _outposts(city: int, rng: RandomNumberGenerator) -> Array:
	var cards: Array = []
	if city not in OUTPOST_CITIES:
		return cards
	var special := city == 4
	for fort in [false, true]:
		if special and fort:
			continue
		var count := 13 if fort else rng.randi_range(8, 10)
		var reward_factor := 3 if fort or special else 2
		var stars := 4 if fort else reward_factor
		var kind := "red_hood_bandit" if special else "bandit"
		var leader := _camp_leader(kind, fort)
		var xp := (count - 1) * Game.kill_xp(kind) + Game.kill_xp(kind if leader.is_empty() else leader)
		cards.append({"type":"camp", "kind":kind, "fort":fort, "count":count, "defeated":[],
			"rank":Game.GRADES[stars - 1], "stars":stars,
			"points":10 + count * reward_factor, "gold":count * reward_factor * 20, "xp":floori(xp * 0.1)})
	return cards


# Index guaranteed spawns only. A random boss, a dominant-species bonus or a
# quest-only outpost must never be the sole source of an ordinary hunt.
func _local_targets(city: int) -> Dictionary:
	var targets := {}
	for region: Dictionary in Game.data.regions:
		if int(region.city) != city:
			continue
		for floor_data: Dictionary in region.floors:
			for spawn: Dictionary in floor_data.monsters:
				if spawn.get("boss", false) or spawn.get("dominantOnly", false):
					continue
				var kind: String = spawn.kind
				if not targets.has(kind):
					var art: String = Game.data.monster_art.get(kind, "")
					if art.is_empty() or not ResourceLoader.exists("res://" + art):
						continue
				var rank: String = Game.data.monsters.get(kind, {}).get("grade", "")
				var grade := Game.GRADES.find(rank)
				if rank.length() != 1 or grade < 0:
					continue
				var required := maxi(grade, int(region.stars) - 1)
				if required >= Game.GRADES.length():
					continue
				# Prefer the easiest location when the same species occurs twice.
				if not targets.has(kind) or int(targets[kind].required) > required:
					targets[kind] = {"required":required, "region_id":region.id, "region_name":region.name,
						"respawns":region.type == "필드" and not floor_data.no_respawn, "count":0}
				if targets[kind].region_id == region.id:
					targets[kind].count += 1
	return targets


func _local_cards(city: int, limit: int, rng: RandomNumberGenerator) -> Array:
	var targets := _local_targets(city)
	var cards: Array = []
	var supplies := {}
	for kind: String in targets:
		var target: Dictionary = targets[kind]
		var stars := int(target.required) + 1
		var count := rng.randi_range(10, 40)
		# A dungeon without respawns should be completable in one visit.
		if not target.respawns:
			count = mini(count, target.count)
		cards.append({"type":"hunt", "kind":kind, "region_id":target.region_id, "region_name":target.region_name,
			"rank":Game.GRADES[stars - 1], "stars":stars, "count":count, "points":10 + count * stars,
			"gold":count * stars * 20, "xp":floori(Game.kill_xp(kind) * count * 0.1)})
		# Use active drops, not equipment, trade goods or placeholder sheet rows.
		for drop: Dictionary in Game.data.drops.get(kind, []):
			var item: String = drop.type
			var definition: Dictionary = Game.data.items.get(item, {})
			if drop.percent <= 0 or definition.get("category") not in ["loot", "material"]:
				continue
			if definition.get("saleLocation") == "시장" or not definition.has("inventoryId") or Game.quantity(item) < 1:
				continue
			var required := maxi(target.required, Game.GRADES.find(definition.grade))
			if not supplies.has(item) or supplies[item].required > required:
				supplies[item] = {"kind":kind, "required":required}
	# Leave one delivery accessible at the lowest eligible rank. Higher-rank
	# inventory should not crowd out every delivery for a new adventurer.
	if cards.size() > limit:
		cards.sort_custom(func(a, b): return a.stars < b.stars)
		cards.resize(limit)
	var items := supplies.keys()
	var slots := mini(2, limit - cards.size())
	for i in mini(items.size(), slots):
		var pool := items
		if i == 0:
			var lowest: int = items.map(func(key): return supplies[key].required).min()
			pool = items.filter(func(key): return supplies[key].required == lowest)
		var item: String = pool[rng.randi_range(0, pool.size() - 1)]
		items.erase(item)
		var kind: String = supplies[item].kind
		var count := rng.randi_range(1, mini(16, Game.quantity(item)))
		var stars := int(supplies[item].required) + 1
		cards.append({"type":"loot", "kind":kind, "item":item, "rank":Game.GRADES[stars - 1],
			"stars":stars, "count":count, "points":10 + count * stars,
			"gold":floori(Game.data.items[item].price * count * 1.5), "xp":floori(Game.kill_xp(kind) * count * 0.1)})
	return cards


func _letters(city: int, limit: int, rng: RandomNumberGenerator) -> Array:
	var targets: Array[Dictionary] = []
	for place: Dictionary in Game.data.map.cities:
		var days := Game.route_days(city, int(place.id))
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
	var cards: Array = []
	if targets.is_empty():
		return cards
	var nearest: int = targets[0].days
	for i in mini(limit, targets.size()):
		var target: Dictionary = targets.pop_at(0 if i == 0 else rng.randi_range(0, targets.size() - 1))
		cards.append({"type":"letter", "rank":"G", "stars":1, "target":target.id,
			"duration":maxi(int(hops.get(target.id, 1)) * 30, int(target.days) * 2),
			"gold":maxi(60, roundi(60.0 * target.days / nearest)), "points":18, "xp":0})
	return cards


func _offers(city: int, month: String) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([month, city])
	var sites := _outposts(city, rng)
	var local := _local_cards(city, MAX_OFFERS - sites.size() - 1, rng)
	var cards := _letters(city, mini(4, MAX_OFFERS - sites.size() - local.size()), rng)
	cards.append_array(local)
	cards.append_array(sites)
	for q: Dictionary in cards:
		q.merge({"origin":city, "progress":0, "duration":60})
		q.id = "%s/%d/%s" % [month, city, _objective(q)]
	return cards


func accept(q: Dictionary) -> bool:
	var current := active()
	if rank_index() < 0 or int(q.origin) != int(Game.player.city) or current.has(q.id):
		return false
	var offers := _monthly_offers(int(q.origin), current)
	if not offers.has(q):
		return false
	ledger().boards[str(int(q.origin))].offers.erase(q)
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


func on_kill(kind: String, mission := "", spawn := -1, region_id := "") -> void:
	var kills: Dictionary = ledger().get_or_add("kills", {})
	kills[kind] = kills.get(kind, 0) + 1
	if kills[kind] == 1:
		Game.mark_unread("journal")
	var legacy: Dictionary = {}
	for q: Dictionary in active().values():
		if q.type == "camp" and q.id == mission and spawn >= 0 and not q.defeated.has(spawn):
			q.defeated.append(spawn)
			q.progress = q.defeated.size()
			return
		if q.type != "hunt" or q.kind != kind or can_report(q):
			continue
		if not q.has("region_id"):
			# Pre-0.1.26 contracts had no location. Preserve all progress but
			# award each new kill to at most one outstanding objective.
			if legacy.is_empty():
				legacy = q
		elif q.region_id == region_id and int(q.origin) == int(Game.player.city):
			q.progress += 1
			return
	if not legacy.is_empty():
		legacy.progress += 1


func can_report(q: Dictionary) -> bool:
	if q.type == "loot":
		return Game.quantity(q.item) >= int(q.count)
	return q.progress >= q.get("count", 1)


func complete(q: Dictionary) -> bool:
	if active().get(q.id) != q or int(Game.player.city) != int(q.origin) or not can_report(q):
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
