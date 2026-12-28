extends Node

const Outpost := preload("res://scripts/guild_outpost.gd")
# Indexed by Game.GRADES (G, F, E, D, C, B, A, S). Only the earned rank
# and lifetime contribution are saved. A balance change never auto-promotes.
const THRESHOLDS := [0, 200, 500, 1000, 2000, 6000, 16000, 40000]
const ACTIVE_LIMITS := [6, 6, 6, 7, 7, 8, 9, 10]
const UNLOCK_EXAMPLES := [
	"초급 사냥, 편지 전달", "일반 도적 야영지", "초원 보스, 초급 던전", "숲 보스, 도적 요새",
	"늪지 초입 보스", "거대 거미 동굴", "", "",
]
const MAX_OFFERS := 12
const SUPPLY_THRESHOLD := 10
const SUPPLY_PREMIUM := 80
const NO_QUEST := {}
const SMALL_PERCENT := 60
const AMOUNTS := {
	"hunt": {"small":Vector2i(5, 10), "large":Vector2i(11, 30)},
	"loot": {"small":Vector2i(4, 10), "large":Vector2i(11, 20)},
}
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


func active_count() -> int:
	var count := 0
	for q: Dictionary in active().values():
		if not is_pending(q):
			count += 1
	return count


# Keep only the ID in the save. The HUD reads the live progress, never a copy.
func tracked() -> Dictionary:
	if not Game.player.has("guild") or not Game.player.guild.has("tracked"):
		return NO_QUEST
	var state: Dictionary = Game.player.guild
	return state.active.get(state.tracked, NO_QUEST)


func toggle_track(q: Dictionary) -> bool:
	if active().get(q.get("id")) != q:
		return false
	var state := ledger()
	if state.get("tracked") == q.id:
		state.erase("tracked")
	else:
		state.tracked = q.id
	return true


func _remove(state: Dictionary, id: String) -> void:
	state.active.erase(id)
	if state.get("tracked") == id:
		state.erase("tracked")


func abandon(q: Dictionary) -> bool:
	if active().get(q.get("id")) != q:
		return false
	var state := ledger()
	_remove(state, q.id)
	# A carried-over contract might be abandoned before this month's board
	# is opened. Suppress its objective even on boards not yet generated.
	var month := _month()
	if state.get("abandoned", {}).get("month") != month:
		state.abandoned = {"month":month, "objectives":{}}
	state.abandoned.objectives[_objective(q)] = true
	var detail := "%s, %s" % [Game.city(q.origin).name, title(q)]
	Game.add_activity("guild", "의뢰 포기", detail)
	Game.record("의뢰 포기, " + detail)
	return true


func on_new_day() -> void:
	# Process each missed deadline on its actual date, including during travel.
	if Game.player.has("guild") and not Game.player.guild.active.is_empty():
		_expire(Game.player.guild)


func _expire(state: Dictionary) -> void:
	for id: String in state.active.keys():
		var q: Dictionary = state.active[id]
		if q.deadline < 0 or Game.player.elapsedDays <= q.deadline or is_pending(q):
			continue
		_remove(state, id)
		state.failed += 1
		var detail := "%s, %s" % [Game.city(q.origin).name, title(q)]
		Game.add_activity("guild", "의뢰 실패, 기한 만료", detail)
		Game.record("의뢰 기한 만료, " + detail)
		Game.mark_unread("journal")


func is_pending(q: Dictionary) -> bool:
	# Inventory can be sold or discarded. Only a hand-in completes a delivery.
	return q.has("deadline") and q.type not in ["loot", "supply"] and can_report(q)


func deadline_label(q: Dictionary) -> String:
	if not q.has("deadline"):
		return "기한 %d일" % q.duration
	if is_pending(q):
		return "보고 대기"
	if q.deadline < 0:
		return "기한 없음"
	var days := int(q.deadline) - int(Game.player.elapsedDays)
	return "오늘 마감" if days == 0 else "%d일 남음" % days


func rank_index() -> int:
	var rank := str(Game.player.get("adventurerRank", ""))
	return Game.GRADES.find(rank) if rank.length() == 1 else -1


func active_limit(rank := -1) -> int:
	if rank == -1:
		rank = rank_index()
	return ACTIVE_LIMITS[rank] if rank >= 0 and rank < ACTIVE_LIMITS.size() else 0


func rank_unlock(rank: int) -> String:
	return UNLOCK_EXAMPLES[rank] if rank >= 0 and rank < UNLOCK_EXAMPLES.size() else ""


func rank_progress() -> Dictionary:
	var current := rank_index()
	if current < 0:
		return {}
	var points := int(ledger().contribution)
	var maximum := current == THRESHOLDS.size() - 1
	var next := -1 if maximum else current + 1
	var base := int(THRESHOLDS[current])
	var goal := base if maximum else int(THRESHOLDS[next])
	return {
		"current":current, "next":next, "maximum":maximum, "points":points,
		"floor":base, "goal":goal, "required":goal - base,
		"earned":clampi(points - base, 0, goal - base),
		"remaining":0 if maximum else maxi(0, goal - points),
	}


func can_promote() -> bool:
	var next := rank_index() + 1
	return next > 0 and next < THRESHOLDS.size() and ledger().contribution >= THRESHOLDS[next]


func promote() -> bool:
	if not can_promote():
		return false
	Game.player.adventurerRank = Game.GRADES[rank_index() + 1]
	Game.add_activity("guild", "모험가 승급", "%s등급 달성" % Game.player.adventurerRank)
	return true


func _month() -> String:
	return Game.date_label().rsplit(" ", true, 1)[0]


# Each monthly board is rolled once. Unlocking a rank reveals its cards without
# rerolling lower ranks, replacing accepted contracts or restoring paid ones.
func _monthly_offers(city: int, current: Dictionary) -> Array:
	var state := ledger()
	var key := str(city)
	var month := _month()
	var posted: Dictionary = state.boards.get(key, {})
	if posted.get("month") != month:
		posted = {"month":month, "sized":true, "distance_priced":true, "offers":_offers(city, month)}
		state.boards[key] = posted
	elif not posted.get("sized", false):
		_upgrade_offers(posted, city)
	if not posted.get("distance_priced", false):
		# Retain already rolled destinations and leave signed letters untouched.
		for offer: Dictionary in posted.offers:
			if offer.type == "letter":
				_set_letter_terms(offer, letter_days(offer))
		posted.distance_priced = true
	# Contract IDs include the month. Compare actual objectives across months
	# instead, including contracts still waiting for a report.
	var taken := {}
	if state.get("abandoned", {}).get("month") == month:
		taken.merge(state.abandoned.objectives)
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
		"supply": return "supply/%d/%s" % [q.origin, q.item]
		"boss", "dungeon": return "%s/%s" % [q.type, q.region_id]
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
					targets[kind] = {"required":required, "region_id":region.id, "region_name":region.name}
	return targets


# A single catalog for fresh boards and upgrades. The inventory is checked
# only at hand-in. A drop available from several species is one objective.
func _local_pool(city: int) -> Dictionary:
	var targets := _local_targets(city)
	var hunts := {}
	var supplies := {}
	for kind: String in targets:
		var target: Dictionary = targets[kind]
		var required: int = target.required
		hunts[kind] = {"type":"hunt", "kind":kind, "region_id":target.region_id,
			"region_name":target.region_name, "rank":Game.GRADES[required], "stars":required + 1}
		for drop: Dictionary in Game.data.drops.get(kind, []):
			var item: String = drop.type
			var definition: Dictionary = Game.data.items.get(item, {})
			if drop.percent <= 0 or definition.get("category") not in ["loot", "material"]:
				continue
			if definition.get("saleLocation") == "시장" or not definition.has("inventoryId"):
				continue
			var stars := maxi(required, Game.GRADES.find(definition.grade)) + 1
			if not supplies.has(item) or supplies[item].stars > stars:
				supplies[item] = {"type":"loot", "kind":kind, "item":item, "rank":Game.GRADES[stars-1], "stars":stars}
	return {"hunt":hunts, "loot":supplies}


func _roll_work(q: Dictionary, rng: RandomNumberGenerator) -> void:
	# The size affects the offer only. The card and journal show the actual count.
	var small := rng.randi_range(1, 100) <= SMALL_PERCENT
	q.size_class = "small" if small else "large"
	var limits: Vector2i = AMOUNTS[q.type][q.size_class]
	var count := rng.randi_range(limits.x, limits.y)
	var stars := int(q.stars)
	q.count = count
	q.points = 10 + count * stars
	q.xp = floori(Game.kill_xp(q.kind) * count / 10.0)
	if q.type == "hunt":
		q.gold = count * stars * 20
	else:
		var unit := 0
		for merchant: String in Game.data.merchants:
			if merchant == "market":
				continue
			unit = maxi(unit, Game.sale_price(merchant, {"type":q.item}))
		q.gold = count * unit + stars * (80 if small else 160)


func _local_cards(city: int, rng: RandomNumberGenerator) -> Array:
	var pool := _local_pool(city)
	var cards: Array = pool.hunt.values()
	var supplies: Dictionary = pool.loot
	var items := supplies.keys()
	var slots := mini(2, items.size())
	for i in slots:
		var choices := items
		# Reserve one delivery for the lowest eligible rank.
		if i == 0:
			var lowest: int = items.map(func(key): return supplies[key].stars).min()
			choices = items.filter(func(key): return supplies[key].stars == lowest)
		var item: String = choices[rng.randi_range(0, choices.size() - 1)]
		items.erase(item)
		cards.append(supplies[item])
	for q: Dictionary in cards:
		_roll_work(q, rng)
	return cards


func _upgrade_offers(posted: Dictionary, city: int) -> void:
	# Never draw a fresh board mid-month. Preserve IDs, active terms, paid
	# vacancies and destinations, including boards from before ranked offers.
	var pool := _local_pool(city)
	var remaining: Array = []
	var rng := RandomNumberGenerator.new()
	for q: Dictionary in posted.get("offers", []):
		if not q.has_all(["id", "origin", "type"]) or int(q.origin) != city:
			continue
		if q.type in AMOUNTS:
			var key: String = q.item if q.type == "loot" else q.kind
			if not pool[q.type].has(key):
				continue
			q.merge(pool[q.type][key], true)
			rng.seed = hash([posted.month, city, _objective(q)])
			_roll_work(q, rng)
		elif q.type == "letter":
			q.rank = "G"
		elif q.type == "camp" and city in OUTPOST_CITIES:
			q.stars = 4 if q.fort else (3 if q.kind == "red_hood_bandit" else 2)
			q.rank = Game.GRADES[q.stars - 1]
		elif q.type not in ["supply", "boss", "dungeon"]:
			continue
		remaining.append(q)
	posted.offers = remaining
	posted.sized = true


func letter_days(q: Dictionary) -> int:
	return Game.route_days(int(q.origin), int(q.target))


func _set_letter_terms(q: Dictionary, days: int) -> void:
	q.duration = days + maxi(7, ceili(days / 2.0))
	q.gold = maxi(60, days * 11)
	q.points = 10 + floori(days * 0.6)
	q.xp = 0


func _letters(city: int, limit: int, rng: RandomNumberGenerator) -> Array:
	var targets: Array[Dictionary] = []
	for place: Dictionary in Game.data.map.cities:
		var days := Game.route_days(city, int(place.id))
		if days > 0:
			targets.append({"id":int(place.id), "days":days})
	targets.sort_custom(func(a,b): return a.days < b.days)
	var cards: Array = []
	for i in mini(limit, targets.size()):
		var index := 0
		if i > 0:
			index = rng.randi_range(0, targets.size() - 1)
		var dest: Dictionary = targets.pop_at(index)
		var card := {"type":"letter", "rank":"G", "stars":1, "target":dest.id}
		_set_letter_terms(card, dest.days)
		cards.append(card)
	return cards


# Quote a shortage once when the monthly board is made. Unlisted market stock,
# local specialties and stock already on the road cannot create a shortage.
func _supply(city: int, rng: RandomNumberGenerator) -> Dictionary:
	var key := str(city)
	var stock: Dictionary = Game.player.get("marketStock", {}).get(key, {})
	var inbound := {}
	for shipment: Dictionary in Game.player.get("caravans", []):
		if str(shipment.destination) == key:
			for item: String in shipment.cargo:
				inbound[item] = int(inbound.get(item, 0)) + int(shipment.cargo[item])
	var lowest := SUPPLY_THRESHOLD
	var shortages: Array[Dictionary] = []
	for item: String in Game.player.get("marketImports", {}).get(key, []):
		if not stock.has(item) or not Game.is_trade_good(item) or not Game.data.items[item].has("inventoryId"):
			continue
		var actual := int(stock[item])
		var expected := actual + int(inbound.get(item, 0))
		if expected > lowest:
			continue
		var count := clampi(15 - expected, 5, 10)
		var source := 0
		var days := 0
		for town: String in Game.regular_supplies:
			if int(town) == city or item not in Game.regular_supplies[town]:
				continue
			if Game.player.marketStock[town].get(item, 0) < count:
				continue
			var travel := Game.route_days(city, int(town))
			if travel > 0 and (source == 0 or travel < days):
				source = int(town)
				days = travel
		if source == 0:
			continue
		if expected < lowest:
			lowest = expected
			shortages.clear()
		var gold := SUPPLY_PREMIUM
		for offset in count:
			gold += Game.price_at_stock(item, actual, false, offset)
		shortages.append({"type":"supply", "item":item, "count":count, "source":source,
			"duration":maxi(30, 2 * days + 7), "stars":1, "rank":"G",
			"points":10 + count, "gold":gold, "xp":0})
	return {} if shortages.is_empty() else shortages[rng.randi_range(0, shortages.size() - 1)]


func _region_contract(region: Dictionary) -> Dictionary:
	var dungeon: bool = region.type == "던전"
	var bosses: Array = region.get("bossPool", []).duplicate()
	var stars := maxi(3, int(region.stars))
	var xp := 0
	for floor_data: Dictionary in region.floors:
		for spawn: Dictionary in floor_data.monsters:
			if dungeon:
				stars = maxi(stars, Game.GRADES.find(Game.data.monsters[spawn.kind].grade) + 1)
				xp += Game.kill_xp(spawn.kind)
			elif spawn.get("boss", false) and not region.has("bossPool"):
				bosses.append(spawn.kind)
	if not dungeon:
		if bosses.is_empty():
			return {}
		for kind: String in bosses:
			var art: String = Game.data.monster_art.get(kind, "")
			if art.is_empty() or not ResourceLoader.exists("res://" + art):
				return {}
			stars = maxi(stars, Game.GRADES.find(Game.data.monsters[kind].grade) + 1)
			xp += Game.kill_xp(kind)
		xp = floori(float(xp) / bosses.size())
	var effort := 20 if dungeon else 12
	var card := {"type":"dungeon" if dungeon else "boss", "region_id":region.id,
		"region_name":region.name, "count":1, "stars":stars, "rank":Game.GRADES[stars - 1],
		"gold":20 * effort * stars, "points":10 + effort * stars, "xp":floori(xp / 10.0)}
	if not dungeon:
		card.bosses = bosses
	return card


func _special_orders(city: int, rng: RandomNumberGenerator) -> Array:
	var cards := []
	var regions := {"boss":[], "dungeon":[]}
	for region: Dictionary in Game.data.regions:
		if int(region.city) != city or region.type not in ["필드", "던전"]:
			continue
		var card := _region_contract(region)
		if not card.is_empty():
			regions[card.type].append(card)
	for options: Array in regions.values():
		if not options.is_empty():
			cards.append(options[rng.randi_range(0, options.size() - 1)])
	var supply := _supply(city, rng)
	if not supply.is_empty():
		cards.push_front(supply)
	return cards


func _offers(city: int, month: String) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([month, city])
	var sites := _outposts(city, rng)
	# Draw local work before looking at the market so changing stock cannot
	# reroll existing hunt quantities, loot targets or boss destinations.
	var local := _local_cards(city, rng)
	var cards := _letters(city, clampi(MAX_OFFERS - sites.size() - local.size(), 2, 4), rng)
	var orders := _special_orders(city, rng)
	var room := MAX_OFFERS - sites.size() - orders.size()
	# Reserve a nearby letter and a second route before rotating advanced hunts.
	while cards.size() + local.size() > room:
		if cards.size() > 2:
			cards.pop_back()
			continue
		var choices := local.filter(func(q): return q.type == "hunt" and q.rank != "G")
		if choices.is_empty():
			choices = local.filter(func(q): return q.type == "hunt")
		local.erase(choices[rng.randi_range(0, choices.size() - 1)])
	cards.append_array(local)
	cards.append_array(sites)
	cards.append_array(orders)
	for q: Dictionary in cards:
		q.merge({"origin":city, "progress":0, "duration":60})
		q.id = "%s/%d/%s" % [month, city, _objective(q)]
	return cards


func accept(q: Dictionary) -> bool:
	if active_count() >= active_limit():
		return false
	var current: Dictionary = ledger().active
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
	return rank_index() < 0 or has_quest_notice() or can_promote() or Game.raid.departure_due()


func has_quest_notice() -> bool:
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


func on_boss_kill(region_id: String, kind: String) -> void:
	_finish_region("boss", region_id, kind)


func on_dungeon_clear(region_id: String) -> void:
	_finish_region("dungeon", region_id, "")


func _finish_region(type: String, region_id: String, kind: String) -> void:
	for q: Dictionary in active().values():
		if q.type != type or q.region_id != region_id or int(q.origin) != int(Game.player.city):
			continue
		if can_report(q) or (type == "boss" and kind not in q.bosses):
			continue
		q.progress = 1
		Game.mark_unread("journal")
		Game.add_activity("guild", "의뢰 목표 달성", title(q))
		return


func delivery_count(q: Dictionary) -> int:
	return Game.quantity(q.item, int(q.origin) if q.type == "supply" else 0)


func can_report(q: Dictionary) -> bool:
	if q.type in ["loot", "supply"]:
		return delivery_count(q) >= int(q.count)
	return q.progress >= q.get("count", 1)


func complete(q: Dictionary) -> bool:
	if active().get(q.id) != q or int(Game.player.city) != int(q.origin) or not can_report(q):
		return false
	if q.type in ["loot", "supply"]:
		for i in int(q.count):
			Game.consume_type(q.item, int(q.origin) if q.type == "supply" else 0)
		if q.type == "supply":
			Game.player.marketStock[str(int(q.origin))][q.item] += int(q.count)
	reward_delivery(q, int(q.gold))
	return true


# Party settlement has already credited the shared portion of a hand-in.
# All reporting paths use the same non-cash rewards and quest removal.
func reward_delivery(q: Dictionary, payment: int) -> void:
	var state := ledger()
	_remove(state, q.id)
	state.contribution += q.points
	state.completed += 1
	var city := str(int(q.origin))
	Game.player.cityReputation[city] = mini(99999, int(Game.player.cityReputation.get(city, 0)) + int(q.points))
	Game.player.fame += q.points
	Game.player.gold += payment
	Game.gain_experience(q.xp)
	Game.record("%s 완료, %d 실링" % [title(q), payment])
	Game.add_activity("guild", "의뢰 완료" if payment == int(q.gold) else "납품 개인 보상", title(q), payment)


func title(q: Dictionary) -> String:
	match q.type:
		"letter": return "%s 길드에 편지 전달" % Game.city(q.target).name
		"hunt": return "%s %d마리 처치" % [Game.data.monsters[q.kind].name, q.count]
		"loot": return "%s %d개 납품" % [Game.data.items[q.item].name, q.count]
		"supply": return "%s %d개 긴급 조달" % [Game.data.items[q.item].name, q.count]
		"boss": return "%s 보스 토벌" % q.region_name
		"dungeon": return "%s 공략" % q.region_name
		"camp":
			if q.fort:
				return "도적 요새 토벌"
			return "붉은 두건 도적단 야영지 토벌" if q.kind == "red_hood_bandit" else "도적 야영지 토벌"
	return ""


func progress(q: Dictionary) -> String:
	if q.type == "letter":
		return "전달 완료" if can_report(q) else "미전달"
	if q.type == "dungeon":
		return "공략 완료" if can_report(q) else "공략 중"
	return "%d / %d" % [delivery_count(q) if q.type in ["loot", "supply"] else q.progress, q.count]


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
