extends RefCounted

# Shared goods are stored per outing and per carrier. The player's cells are
# saved, while companions project theirs into free cells on demand.
const RATES := {"G":8, "F":10, "E":12, "D":14, "C":16, "B":18, "A":20, "S":22}
const LEADER := "player"
const RANDOM := "random"
var failure := ""


func recipient() -> String:
	return Game.player.get("lootRecipient", LEADER)


func choose(id: String) -> void:
	if id in [LEADER, RANDOM] or (Game.social.joined(id) and not Game.social.person(id).is_empty()):
		Game.player.lootRecipient = id


func pending() -> Array:
	return Game.player.get("partyLoot", []).filter(func(t): return t.returned)


func owes(id: String) -> bool:
	for trip: Dictionary in Game.player.get("partyLoot", []):
		if trip.bags.has(id):
			return true
	return false


func wallet(id: String) -> int:
	if id == LEADER:
		return int(Game.player.gold)
	var bag: Dictionary = Game.player.get("npcBags", {}).get(id, {})
	if bag.has("gold"):
		return int(bag.gold)
	return int(Game.social.person(id).get("gold", 0))


func begin(region: String, actors: Array) -> Dictionary:
	if actors.is_empty():
		return {}
	var leader := {"id":LEADER, "name":Game.player.name, "rank":Game.player.get("adventurerRank", ""), "rate":100}
	var trip := {"region":region, "members":[leader], "bags":{LEADER:{}}, "cells":{}, "returned":false}
	for actor: Dictionary in actors:
		var npc := Game.social.person(actor.id)
		if npc.is_empty() or trip.bags.has(actor.id):
			continue
		var rank: String = npc.get("adventurerRank", "G")
		var rate: int = RATES.get(rank, 8)
		leader.rate -= rate
		trip.members.append({"id":actor.id, "name":npc.name, "rank":rank, "rate":rate})
		trip.bags[actor.id] = {}
	return trip if trip.members.size() > 1 else {}


func cell(at: Vector2i) -> Dictionary:
	for trip: Dictionary in Game.player.get("partyLoot", []):
		if trip.cells.has(at):
			return trip.cells[at]
	return {}


func slot_count() -> int:
	var count := 0
	for trip: Dictionary in Game.player.get("partyLoot", []):
		count += trip.cells.size()
	return count


func shared_weight(id: String, except: Dictionary = {}) -> int:
	var units := 0
	for trip: Dictionary in Game.player.get("partyLoot", []):
		if not is_same(trip, except):
			var bag: Dictionary = trip.bags.get(id, {})
			for type: String in bag:
				units += Game._unit_tenths(type) * bag[type]
	return units


func inventory(id: String) -> Dictionary:
	var personal := {}
	var common := {}
	var slots := 0
	var weight := 0
	if id == LEADER:
		weight = Game._carried_tenths()
		for item: Dictionary in Game.player.items:
			if not item.has("slot"):
				personal[item.type] = personal.get(item.type, 0) + int(item.get("quantity", 1))
				slots += 1
	else:
		var bag: Dictionary = Game.player.get("npcBags", {}).get(id, {})
		if bag.get("items") is Array:
			for item: Dictionary in bag.items:
				weight += Game._unit_tenths(item.type) * int(item.quantity)
				if not item.has("slot"):
					personal[item.type] = personal.get(item.type, 0) + int(item.quantity)
					slots += 1
		else:
			var npc := Game.social.person(id)
			for type: String in npc.get("equipment", {}).values():
				weight += Game._unit_tenths(type)
			personal = bag.get("items", {})
			for type: String in personal:
				weight += Game._unit_tenths(type) * personal[type]
				slots += ceili(float(personal[type]) / _stack(type))
		weight += shared_weight(id)
	for trip: Dictionary in Game.player.get("partyLoot", []):
		var bag: Dictionary = trip.bags.get(id, {})
		for type: String in bag:
			common[type] = common.get(type, 0) + bag[type]
			slots += ceili(float(bag[type]) / _stack(type))
	return {"personal":personal, "common":common, "weight":weight, "slots":slots}


func _stack(type: String) -> int:
	return 1 if Game.data.items[type].category == "equipment" else Game.STACK_LIMIT


func _block(trip: Dictionary, type: String, id: String, actors: Array) -> String:
	var needs_cell: bool = int(trip.bags[id].get(type, 0)) % _stack(type) == 0
	if id == LEADER:
		if Game.weight_capacity(type) == 0 or (needs_cell and Game.first_fit({}).x < 0):
			return Game.bag_failure(type)
		return ""
	for actor: Dictionary in actors:
		if actor.id != id or actor.hp <= 0:
			continue
		var bag := inventory(id)
		if bag.weight + Game._unit_tenths(type) > roundi(actor.combat.capacityKg * 10):
			return "%s의 소지 무게를 초과했습니다." % actor.name
		if needs_cell and bag.slots >= Game.BAG_SIDE * Game.BAG_SIDE:
			return "%s의 가방이 가득 찼습니다." % actor.name
		return ""
	return "지정한 동료가 물품을 받을 수 없습니다. 동료 탭에서 변경하세요."


func collect(trip: Dictionary, type: String, actors: Array) -> String:
	failure = ""
	if trip.is_empty():
		if Game.add_item(type):
			return LEADER
		failure = Game.bag_failure(type)
		return ""
	if trip.returned or not Game.data.items.has(type):
		failure = "물품을 획득할 수 없습니다."
		return ""
	var id := recipient()
	if id == RANDOM:
		var eligible := []
		for who: String in trip.bags:
			if _block(trip, type, who, actors).is_empty():
				eligible.append(who)
		if eligible.is_empty():
			failure = "물품을 받을 수 있는 파티원이 없습니다."
			return ""
		id = eligible.pick_random()
	elif not trip.bags.has(id):
		failure = "지정한 동료가 탐험에 참여하지 않았습니다. 동료 탭에서 변경하세요."
		return ""
	else:
		failure = _block(trip, type, id, actors)
		if not failure.is_empty():
			return ""
	var book: Array = Game.player.get_or_add("partyLoot", [])
	if not book.any(func(t): return is_same(t, trip)):
		book.append(trip)
	var bag: Dictionary = trip.bags[id]
	var previous: int = bag.get(type, 0)
	if id == LEADER:
		if previous % _stack(type) == 0:
			var item := Game._new_item(type)
			item.shared = true
			trip.cells[Game.first_fit({})] = item
		else:
			for item: Dictionary in trip.cells.values():
				if item.type == type and item.quantity < _stack(type):
					item.quantity += 1
					break
	bag[type] = previous + 1
	return id


func _index(trip: Dictionary) -> int:
	var book: Array = Game.player.get("partyLoot", [])
	for i in book.size():
		if is_same(book[i], trip):
			return i
	return -1


func _counts(trip: Dictionary) -> Dictionary:
	var counts := {}
	for bag: Dictionary in trip.bags.values():
		for type: String in bag:
			counts[type] = counts.get(type, 0) + bag[type]
	return counts


func finish(trip: Dictionary, lost: bool) -> void:
	if trip.is_empty() or trip.returned:
		return
	trip.returned = true
	var idx := _index(trip)
	if idx < 0:
		return
	if lost:
		Game.player.partyLoot.remove_at(idx)
		Game.add_activity("failure", "공동 전리품 소실", trip.region)
	else:
		var counts := _counts(trip)
		var total := 0
		for n: int in counts.values():
			total += n
		Game.add_activity("delivery", "전리품 정산 대기", "%s · %d종 %d개" % [trip.region, counts.size(), total])
	Game.personal_notice_changed.emit("companions")


# A delivery is optional. The common units cover the order first, then private
# units. Their reimbursement and the contract premium both belong to the leader.
func _row(type: String, count: int, action: String, jobs: Array) -> Dictionary:
	var item := Game._new_item(type)
	item.quantity = count
	var merchant := ""
	var value := -1
	for shop: String in Game.data.merchants:
		if (shop == "market") != Game.is_trade_good(type):
			continue
		var price := Game.sale_price(shop, item)
		if price > value:
			value = price
			merchant = Game.data.merchants[shop]
	var row := {"type":type, "quantity":count, "action":action, "value":value,
		"merchant":merchant, "delivery":0, "personal":0, "bonus":0, "job":{}, "credit":0}
	for job: Dictionary in jobs:
		if job.type != "loot" or job.item != type or int(job.origin) != int(Game.player.city):
			continue
		var units := mini(count, int(job.count))
		var topup := int(job.count) - units
		if topup > Game.quantity(type):
			continue
		var credit := floori(float(value) / count) * units
		if int(job.gold) < credit:
			continue
		row.merge({"delivery":units, "personal":topup, "credit":credit, "job":job,
			"bonus":int(job.gold) - credit}, true)
		break
	return row


func quote(trip: Dictionary, choices: Dictionary = {}) -> Dictionary:
	if _index(trip) < 0 or not trip.returned:
		return {"error":"이미 정산했거나 진행 중인 탐험입니다."}
	var result := {"rows":[], "balances":[], "shares":[], "total":0, "owed":0,
		"sold":0, "kept":0, "delivered":0, "bonus":0, "gain":0, "error":""}
	var counts := _counts(trip)
	var jobs := Guild.active().values()
	for type: String in counts:
		var row := _row(type, counts[type], choices.get(type, "sell"), jobs)
		result.rows.append(row)
		result.total += row.value
		match row.action:
			"keep": result.kept += row.value
			"sell": result.sold += row.value
			"guild":
				if not row.delivery:
					result.error = "현재 도시에서 납품 조건을 충족하지 못했습니다."
				result.delivered += row.credit
				result.bonus += row.bonus
				result.sold += row.value - row.credit
			_: result.error = "물품 처리 방법을 선택하세요."
	var total: int = result.total
	for member: Dictionary in trip.members:
		result.balances.append(wallet(member.id))
		var part := floori(total * int(member.rate) / 100.0)
		result.shares.append(part)
		if member.id != LEADER:
			result.owed += part
	result.shares[0] = total - result.owed
	result.gain = result.sold + result.delivered + result.bonus - result.owed
	var remaining := int(Game.player.gold) + int(result.gain)
	if remaining < 0:
		result.error = "%s 실링 부족" % str(-remaining)
	if result.error.is_empty() and result.kept:
		result.error = _check_capacity(trip, result.rows)
	return result


# Reserve cells for the other outings, remove personal hand-ins, then pack
# retained goods. Project capacity without changing the player's item instances.
func _check_capacity(trip: Dictionary, rows: Array) -> String:
	var slots: int = slot_count() - trip.cells.size()
	var weight := Game._carried_tenths() - shared_weight(LEADER) + shared_weight(LEADER, trip)
	var free := {}
	var consume := {}
	for row: Dictionary in rows:
		if row.action == "guild":
			consume[row.type] = row.personal
	for item: Dictionary in Game.player.items:
		if item.has("slot"):
			continue
		var type: String = item.type
		var n := int(item.get("quantity", 1))
		var removed := mini(n, consume.get(type, 0))
		consume[type] = consume.get(type, 0) - removed
		weight -= removed * Game._unit_tenths(type)
		if n > removed:
			slots += 1
			free[type] = free.get(type, 0) + _stack(type) - n + removed
	for row: Dictionary in rows:
		if row.action == "keep":
			weight += Game._unit_tenths(row.type) * row.quantity
			slots += ceili(float(maxi(0, row.quantity - free.get(row.type, 0))) / _stack(row.type))
	if weight > roundi(Game.stats().capacityKg * 10):
		return Game.WEIGHT_LIMIT_MESSAGE
	return "가방에 빈 공간이 부족합니다." if slots > Game.BAG_SIDE * Game.BAG_SIDE else ""


func settle(trip: Dictionary, choices: Dictionary = {}) -> Dictionary:
	var result := quote(trip, choices)
	if not result.error.is_empty():
		return result
	var book: Array = Game.player.partyLoot
	var index := _index(trip)
	book.remove_at(index)
	# Stage the private inventory before any payments or guild side effects.
	var original: Array = Game.player.items
	Game.player.items = original.duplicate(true)
	for row: Dictionary in result.rows:
		if row.action == "guild":
			for i in row.personal:
				if not Game.consume_type(row.type):
					result.error = "개인 납품 수량이 부족합니다."
	for row: Dictionary in result.rows:
		if row.action == "keep":
			for i in row.quantity:
				if not Game.add_item(row.type):
					result.error = Game.bag_failure(row.type)
					break
	if not result.error.is_empty():
		Game.player.items = original
		book.insert(index, trip)
		return result
	var bags: Dictionary = Game.player.get_or_add("npcBags", {})
	for i in range(1, trip.members.size()):
		var id: String = trip.members[i].id
		var bag: Dictionary = bags.get_or_add(id, {"items":{}})
		bag.gold = int(result.balances[i]) + int(result.shares[i])
	Game.player.gold += result.gain - result.bonus
	for row: Dictionary in result.rows:
		if row.action == "guild":
			Guild.reward_delivery(row.job, row.bonus)
		elif row.action == "keep":
			Game.add_activity("return", "물품 인수", "%s ×%d" % [Game.data.items[row.type].name, row.quantity])
		elif Game.is_trade_good(row.type):
			Game.player.marketStock[str(Game.player.city)][row.type] += row.quantity
	Game.add_activity("delivery", "전리품 정산 완료", trip.region, result.gain - result.bonus)
	Game.record("%s 정산 완료, 동료 지급 %d 실링" % [trip.region, result.owed])
	Game.personal_notice_changed.emit("companions")
	return result


# Older journeys have no shared ledger. New journeys must preserve participant
# snapshots and the exact placement of reserved cells without duplicating goods.
func prepare(saved: Dictionary, occupied: Dictionary) -> bool:
	if not saved.get("lootRecipient", LEADER) is String or not saved.get("partyLoot", []) is Array:
		return false
	var purses: Variant = saved.get("npcBags", {})
	if not purses is Dictionary:
		return false
	var slots := {}
	for id: Variant in purses:
		var purse: Variant = purses[id]
		if not id is String or not purse is Dictionary or not purse.get("gold") is int or purse.gold < 0:
			return false
		# Retire the 0.1.68 per-companion switches on the detached save only.
		purse.erase("autoPotions")
		# An outside raid participant can have a wallet before owning a bag.
		if purse.size() == 1 and purse.has("gold"):
			continue
		if purse.get("items") is Array:
			if not Game.gear.validate(purse, id, saved, slots):
				return false
		elif not _valid_contents(id, purse.get("items"), slots):
			return false
	for trip: Variant in saved.get("partyLoot", []):
		if not trip is Dictionary or not trip.get("region") is String or not trip.get("members") is Array:
			return false
		if not trip.get("bags") is Dictionary or not trip.get("cells") is Dictionary:
			return false
		if trip.members.size() < 2 or trip.members.size() > 4 or trip.bags.size() != trip.members.size():
			return false
		var seen := {}
		var total := 0
		for member: Variant in trip.members:
			if not member is Dictionary or not member.get("id") is String or not member.get("name") is String:
				return false
			if not member.get("rank") is String or not member.get("rate") is int or member.rate <= 0:
				return false
			if (member.id == LEADER) != seen.is_empty() or seen.has(member.id):
				return false
			if not _valid_contents(member.id, trip.bags.get(member.id), slots):
				return false
			seen[member.id] = true
			total += member.rate
		if total != 100:
			return false
		var amounts := {}
		for at: Variant in trip.cells:
			if not at is Vector2i or occupied.has(at) or not Rect2i(0, 0, Game.BAG_SIDE, Game.BAG_SIDE).has_point(at):
				return false
			var item: Variant = trip.cells[at]
			if not item is Dictionary or item.get("shared") != true or not trip.bags.player.has(item.get("type")):
				return false
			if not item.get("quantity") is int or item.quantity < 1 or item.quantity > _stack(item.type):
				return false
			occupied[at] = true
			amounts[item.type] = amounts.get(item.type, 0) + item.quantity
		if amounts != trip.bags.player:
			return false
		# Journeys resume in town even when saved during exploration.
		trip.returned = true
	return true


func _valid_contents(id: String, contents: Variant, slots: Dictionary) -> bool:
	if not contents is Dictionary:
		return false
	for type: Variant in contents:
		if not type is String or not Game.data.items.has(type):
			return false
		var n: Variant = contents[type]
		if not n is int or n <= 0 or n > Game.BAG_SIDE * Game.BAG_SIDE * _stack(type):
			return false
		slots[id] = slots.get(id, 0) + ceili(float(n) / _stack(type))
	return slots.get(id, 0) <= Game.BAG_SIDE * Game.BAG_SIDE
