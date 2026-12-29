extends RefCounted

# The NPC catalog is shared across saves. Only a companion whose bag has been
# opened or edited needs individual instances of its original equipment.
const SIDE := Game.BAG_SIDE
const CELLS := SIDE * SIDE
const SHOPS := ["merchant", "smith", "tailor", "inn"]
const FULL := "동료 가방에 빈 공간이 부족합니다."
const RETURN_FULL := "대여 장비를 돌려받을 파티장 가방 공간이나 무게가 부족합니다."
var failure := ""


func _bag(id: String) -> Dictionary:
	return Game.player.get("npcBags", {}).get(id, {})


func _worn(list: Array, slot: String) -> Dictionary:
	for item: Dictionary in list:
		if item.get("slot") == slot:
			return item
	return {}


func resolve(npc: Dictionary) -> Dictionary:
	# A unique NPC's catalog is shared by all journeys. Derive the extra
	# skill from ownership without changing the sheet or another save slot.
	if not npc.id.begins_with("adventurer_") and not Game.social.pets(npc.id).is_empty():
		npc = npc.duplicate()
		npc.skills = npc.get("skills", []).duplicate(true)
		Game.NpcPets.teach(npc)
	var bag := _bag(npc.id)
	if not bag.get("items") is Array:
		return npc
	var result := npc.duplicate()
	result.equipment = {}
	result.equipmentOptions = {}
	for item: Dictionary in bag.items:
		if item.has("slot"):
			result.equipment[item.slot] = item.type
			if item.has("options"):
				result.equipmentOptions[item.slot] = item.options
	# The unique's original helmet may be hidden by design. A replacement
	# selected by the party leader should be visible on the new outfit.
	if result.equipment.get("head", "") != npc.equipment.get("head", ""):
		result.hideHelmet = false
	if npc.id.begins_with("adventurer_") and result.equipment.get("left", "") != npc.equipment.get("left", ""):
		var main: String = result.equipment.get("left", result.equipment.get("right", ""))
		var kind: String = Game.data.items.get(main, {}).get("kind", "")
		result.role = kind if Game.AdventurerRoster.ROLES.has(kind) else "unarmed"
		result.title = Game.AdventurerRoster.ROLES.get(result.role, "맨손")
	var gains: Dictionary = bag.get("attributeGains", {})
	if not gains.is_empty():
		result.attributes = npc.attributes.duplicate()
		for key: String in gains:
			result.attributes[key] += gains[key]
			result.level += gains[key]
	return result


func _stack(type: String) -> int:
	return 1 if Game.data.items[type].category == "equipment" else Game.STACK_LIMIT


func _place(item: Dictionary, cell: Vector2i) -> void:
	item.erase("slot")
	item.x = cell.x
	item.y = cell.y


func items(id: String) -> Array:
	var bag := _bag(id)
	if bag.get("items") is Array:
		return bag.items
	if not Game.social.joined(id):
		return []
	var npc := Game.social.person(id)
	if npc.is_empty():
		return []
	var result := []
	for slot: String in npc.equipment:
		var type: String = npc.equipment[slot]
		var equipped_item := Game._new_item(type)
		equipped_item.slot = slot
		if npc.get("equipmentOptions", {}).has(slot):
			equipped_item.options = npc.equipmentOptions[slot].duplicate(true)
		result.append(equipped_item)
	# In 0.1.63 private bag entries held counts, separate from worn items.
	var index := 0
	for type: String in bag.get("items", {}):
		var remaining: int = bag.items[type]
		while remaining > 0:
			var item := Game._new_item(type)
			item.quantity = mini(remaining, _stack(type))
			remaining -= item.quantity
			_place(item, Vector2i(index % SIDE, floori(float(index) / SIDE)))
			result.append(item)
			index += 1
	bag.get_or_add("gold", int(npc.get("gold", 0)))
	bag.items = result
	bag.get_or_add("attributeGains", {})
	Game.player.get_or_add("npcBags", {})[id] = bag
	return result


func equipped(id: String, slot: String) -> Dictionary:
	return _worn(items(id), slot)


func _owns(list: Array, item: Dictionary) -> bool:
	return list.any(func(entry): return is_same(entry, item))


func _private_cells(list: Array) -> Dictionary:
	var cells := {}
	for item: Dictionary in list:
		if not item.has("slot"):
			cells[Vector2i(item.x, item.y)] = item
	return cells


# The outing ledger is authoritative. Project common stacks into unoccupied
# cells from the end so moving a personal item cannot overwrite a reservation.
func cells(id: String) -> Dictionary:
	var result := _private_cells(items(id))
	var j := CELLS
	for trip: Dictionary in Game.player.get("partyLoot", []):
		var shared: Dictionary = trip.bags.get(id, {})
		for type: String in shared:
			var n: int = shared[type]
			while n > 0 and j > 0:
				j -= 1
				var cell := Vector2i(j % SIDE, floori(float(j) / SIDE))
				if not result.has(cell):
					var size := mini(n, _stack(type))
					result[cell] = {"type":type, "quantity":size, "shared":true}
					n -= size
	return result


func at(id: String, cell: Vector2i) -> Dictionary:
	return cells(id).get(cell, {})


func can_move(id: String, item: Dictionary, cell: Vector2i) -> bool:
	if not Game.social.joined(id) or not Rect2i(0, 0, SIDE, SIDE).has_point(cell):
		return false
	if item.has("slot") or not _owns(items(id), item):
		return false
	var target := at(id, cell)
	return target.is_empty() or is_same(target, item) or (not target.has("shared")
		and target.type == item.type and int(target.quantity) < _stack(item.type))


func move(id: String, item: Dictionary, cell: Vector2i) -> bool:
	if not can_move(id, item, cell):
		return false
	var target := at(id, cell)
	if target.is_empty() or is_same(target, item):
		_place(item, cell)
	else:
		var n := mini(item.quantity, _stack(item.type) - int(target.quantity))
		Game._transfer_purchases(item, n, target)
		target.quantity += n
		item.quantity -= n
		if item.quantity == 0:
			items(id).erase(item)
	return true


# Use exactly the same weapon, offhand and ring choices for both inventories.
func target_slot(list: Array, definition: Dictionary, attributes: Dictionary) -> String:
	var allowed: Array = definition.get("slots", [])
	if allowed.is_empty() or not Game.meets_requirements(definition, attributes):
		return ""
	var slot: String = allowed[0]
	var left := _worn(list, "left")
	var main: Dictionary = Game.data.items.get(left.get("type", ""), {})
	if definition.get("category") == "ammo":
		return slot if main.get("kind") == "bow" else ""
	if allowed.has("right") and int(definition.get("hands", 1)) < 2:
		if int(main.get("hands", 1)) == 2 and slot == "right":
			return ""
		if not left.is_empty() and _worn(list, "right").is_empty() and int(main.get("hands", 1)) < 2:
			return "right"
	if slot == "ring1" and not _worn(list, slot).is_empty() and allowed.has("ring2") and _worn(list, "ring2").is_empty():
		return "ring2"
	return slot


func releases_offhand(slot: String, definition: Dictionary, other: Dictionary) -> bool:
	if slot != "left" or other.is_empty():
		return false
	if other.type == "arrow":
		return definition.get("kind") != "bow"
	return int(definition.get("hands", 1)) == 2


func equip(id: String, item: Dictionary) -> bool:
	return _change(id, item, false, false)


func wear_from_player(id: String, item: Dictionary) -> bool:
	return _change(id, item, true, false)


func unequip(id: String, item: Dictionary) -> bool:
	return _change(id, item, false, true)


func _fail(why: String) -> bool:
	failure = why
	return false


func _change(id: String, item: Dictionary, lending: bool, removing: bool) -> bool:
	failure = ""
	if not Game.social.joined(id) or item.is_empty() or item.has("shared") or item.has("slot") != removing:
		return _fail("선택한 동료와 물품을 확인하세요.")
	var list := items(id)
	if not _owns(Game.player.items if lending else list, item):
		return _fail("소유한 장비를 확인하세요.")
	var npc := Game.social.person(id)
	var definition: Dictionary = Game.data.items[item.type]
	var slot: String = item.slot if removing else target_slot(list, definition, npc.attributes)
	if slot.is_empty():
		return _fail("착용 조건과 주 무기, 보조 장비 조합을 확인하세요.")
	var take_off := [slot]
	if releases_offhand(slot, {} if removing else definition, _worn(list, "right")):
		take_off.append("right")
	return _apply(id, take_off, {} if removing else item, lending)


func has_loans(id: String) -> bool:
	var bag := _bag(id)
	return bag.get("items") is Array and bag.items.any(func(i): return i.get("leaderGear", false))


func return_loans(id: String) -> bool:
	failure = ""
	if not has_loans(id):
		return true
	var slots := []
	for item: Dictionary in items(id):
		if item.has("leaderGear"):
			slots.append(item.slot)
	if "left" in slots and equipped(id, "right").get("type") == "arrow":
		slots.append("right")
	return _apply(id, slots, {}, false)


func _fits(list: Array, id: String, strength: float) -> bool:
	var weight := Game.loot.shared_weight(id)
	for item: Dictionary in list:
		weight += Game._unit_tenths(item.type) * int(item.get("quantity", 1))
	var bonus: float = Game._accessory_bonuses(list).str
	return weight <= roundi(Game.capacity_kg(strength + bonus) * 10)


func _pack(list: Array, item: Dictionary, leader: bool) -> bool:
	if leader and item.type == "arrow":
		for i in list.size():
			var stack: Dictionary = list[i]
			if stack.type == "arrow" and not stack.has("slot") and int(stack.get("quantity", 1)) < Game.STACK_LIMIT:
				list[i] = stack.duplicate(true)
				list[i].quantity = int(stack.get("quantity", 1)) + 1
				return true
	return _place_new_stack(list, item, leader)


func _place_new_stack(list: Array, item: Dictionary, leader: bool) -> bool:
	var occupied := _private_cells(list)
	for i in CELLS:
		var cell := Vector2i(i % SIDE, floori(float(i) / SIDE))
		if not occupied.has(cell) and (not leader or Game.loot.cell(cell).is_empty()):
			_place(item, cell)
			list.append(item)
			return true
	return false


# Stage the two owners' item lists. Only touched items are copied. A rejected
# two-handed swap or return must leave all instances, slots and balances intact.
func _apply(id: String, slots: Array, source: Dictionary, lending: bool) -> bool:
	var npc := Game.social.person(id)
	var original := items(id)
	var after := original.duplicate()
	var leader: Array = Game.player.items.duplicate()
	var returns := []
	var displaced := []
	for item: Dictionary in original:
		if not is_same(source, item) and item.get("slot", "") not in slots:
			continue
		after.erase(item)
		if item.has("slot"):
			var removed := item.duplicate(true)
			if removed.erase("leaderGear"):
				returns.append(removed)
			else:
				displaced.append(removed)
	if not source.is_empty():
		var worn := source.duplicate(true)
		worn.quantity = int(source.get("quantity", 1))
		worn.slot = slots[0]
		worn.erase("x")
		worn.erase("y")
		if lending:
			worn.leaderGear = true
			var index := leader.find(source)
			# NPCs need one equipped arrow and do not draw from the leader's supply.
			if source.type == "arrow" and worn.quantity > 1:
				leader[index] = source.duplicate(true)
				leader[index].quantity -= 1
				worn.quantity = 1
			else:
				leader.remove_at(index)
		after.append(worn)
	for item: Dictionary in displaced:
		if not _pack(after, item, false):
			return _fail(FULL)
	var shared_count := cells(id).size() - _private_cells(original).size()
	if _private_cells(after).size() + shared_count > CELLS:
		return _fail(FULL)
	for item: Dictionary in returns:
		if not _pack(leader, item, true):
			return _fail(RETURN_FULL)
	if not returns.is_empty() and not _fits(leader, "player", Game.player.attributes.str):
		return _fail(RETURN_FULL)
	# Only a loan adds to the companion's load. Losing a strength bonus
	# cannot prevent the return of that same item.
	if lending and not _fits(after, id, npc.attributes.str):
		return _fail("동료의 소지 가능한 무게를 초과했습니다.")
	var previous := Game.npc_stats(npc)
	_bag(id).items = after
	if lending or not returns.is_empty():
		Game.player.items = leader
	var maximum := Game.npc_stats(Game.social.person(id))
	var current := Game.social.meters(id, previous)
	var clamped := {}
	for key in ["hp", "sp", "mp"]:
		clamped[key] = minf(maximum[key], current.get(key, previous[key]))
	Game.store_npc_resources(id, clamped)
	return true


# Called on the detached save before loading or rotating backups. Older count
# dictionaries are still handled by PartyLoot until first inventory access.
func validate(bag: Dictionary, id: String, saved: Dictionary, slots: Dictionary) -> bool:
	if id in ["player", "random", ""] or bag.items.size() > CELLS + Game.data.slots.size():
		return false
	var raw: Dictionary = {}
	var roster: Array = saved.get("randomNpcs", []) if id.begins_with("adventurer_") else Game.data.npcs
	for npc: Dictionary in roster:
		if npc.id == id:
			raw = npc
			break
	if raw.is_empty() or not bag.get("attributeGains", {}) is Dictionary:
		return false
	for key: Variant in bag.get("attributeGains", {}):
		if not raw.attributes.has(key) or not bag.attributeGains[key] is int or bag.attributeGains[key] < 0:
			return false
	var used := {}
	var worn := {}
	for item: Variant in bag.items:
		if not item is Dictionary or not item.get("type") is String or not Game.data.items.has(item.type):
			return false
		if item.has("shared") or not item.get("quantity") is int or item.quantity < 1 or item.quantity > _stack(item.type):
			return false
		if not Game._valid_purchases(item):
			return false
		if not item.get("options", []) is Array or not Game._number(item.get("durability", 0)):
			return false
		for option: Variant in item.get("options", []):
			if not option is Dictionary or not option.get("id") is String or not Game._number(option.get("value")):
				return false
		if item.has("leaderGear"):
			if item.leaderGear != true or not item.has("slot") or item.quantity != 1:
				return false
			var member := false
			for entry: Variant in saved.get("party", {}).get("members", []):
				var key: String = entry.get("id", "") if entry is Dictionary else ""
				var label: String = entry.get("name", "") if entry is Dictionary else str(entry)
				if key == id or (key.is_empty() and label == raw.name):
					member = true
					break
			if not member:
				return false
		if item.has("slot"):
			if worn.has(item.slot) or not Game.data.items[item.type].get("slots", []).has(item.slot):
				return false
			worn[item.slot] = item.type
		else:
			if not item.get("x") is int or not item.get("y") is int:
				return false
			var cell := Vector2i(item.x, item.y)
			if used.has(cell) or not Rect2i(0, 0, SIDE, SIDE).has_point(cell):
				return false
			used[cell] = true
	var left: Dictionary = Game.data.items.get(worn.get("left", ""), {})
	var other: Dictionary = Game.data.items.get(worn.get("right", ""), {})
	if other.get("category") == "ammo":
		if left.get("kind") != "bow":
			return false
	elif int(left.get("hands", 1)) == 2 and not other.is_empty():
		return false
	slots[id] = used.size()
	return true


# Only unreserved items in the selected adventurer's personal bag can change hands.
func can_transfer(id: String, item: Dictionary) -> bool:
	if item.has("slot") or item.has("shared") or item.has("leaderGear"):
		return false
	if Game.data.items.get(item.get("type", ""), {}).get("category") not in ["material", "loot", "consumable", "ammo"]:
		return false
	if id != "player" and not Game.social.joined(id):
		return false
	var list: Variant = Game.player.items if id == "player" else _bag(id).get("items")
	return list is Array and _owns(list, item) and int(item.get("quantity", 1)) > 0


# Use tenths of a kg for both the slider and the commit. Previewing candidates
# must not convert legacy bags or create equipment for unselected companions.
func transfer_limit(id: String, item: Dictionary) -> Dictionary:
	var inventory := Game.loot.inventory(id)
	var stats := Game.stats() if id == "player" else Game.npc_stats(Game.social.person(id))
	var capacity := roundi(stats.capacityKg * 10)
	var unit := Game._unit_tenths(item.type)
	var count := mini(Game.STACK_LIMIT, int(item.get("quantity", 1)))
	var owned := int(inventory.personal.get(item.type, 0))
	var space := count
	if inventory.slots >= CELLS:
		# A full bag can still accept units into any incomplete private stack.
		var list: Variant = Game.player.items if id == "player" else _bag(id).get("items")
		if list is Array:
			space = 0
			for stack: Dictionary in list:
				if not stack.has("slot") and stack.type == item.type:
					space += maxi(0, Game.STACK_LIMIT - int(stack.get("quantity", 1)))
		else:
			space = posmod(-owned, Game.STACK_LIMIT)
	@warning_ignore("integer_division")
	var by_weight: int = maxi(0, capacity - inventory.weight) / unit if unit else count
	var maximum := mini(count, mini(space, by_weight))
	var reason := ""
	if maximum < count:
		reason = "가방 공간 제한" if space < by_weight else "무게 제한"
	return {"maximum":maximum, "owned":owned, "weight":inventory.weight, "unit":unit,
			"capacity":capacity, "reason":reason}


func transfer(sender: String, id: String, item: Dictionary, count: int) -> bool:
	if count < 1 or sender == id or not can_transfer(sender, item):
		return false
	if id != "player" and (not Game.social.joined(id) or Game.social.person(id).is_empty()):
		return false
	if count > transfer_limit(id, item).maximum:
		return false
	var source: Array = Game.player.items if sender == "player" else items(sender)
	var dest: Array = Game.player.items if id == "player" else items(id)
	# Plan all placements before changing either bag. A selected stack needs
	# at most one additional cell after topping up matching stacks.
	var remaining := count
	var moves := []
	for stack: Dictionary in dest:
		if stack.has("slot") or stack.type != item.type:
			continue
		var n := mini(remaining, Game.STACK_LIMIT - int(stack.get("quantity", 1)))
		if n > 0:
			moves.append([stack, n])
			remaining -= n
		if remaining == 0:
			break
	if remaining:
		var extra := Game._new_item(item.type)
		extra.quantity = 0
		# NPC common stacks are projected into the remaining cells by cells().
		# Player common stacks have fixed coordinates that _place_new_stack must skip.
		if not _place_new_stack(dest, extra, id == "player"):
			return false
		moves.append([extra, remaining])
	for move: Array in moves:
		Game._transfer_purchases(item, move[1], move[0])
		move[0].quantity = int(move[0].get("quantity", 1)) + move[1]
	item.quantity = int(item.get("quantity", 1)) - count
	if item.quantity == 0:
		source.erase(item)
	return true


# Only private inventory is traded. A reserved loot cell can move when the
# private grid changes, but the ledger itself must never be sold or displaced.
func trade(id: String, shop: String, item: Dictionary, buying: bool) -> bool:
	failure = ""
	if shop not in SHOPS or not Game.social.joined(id) or item.has("slot") or item.has("leaderGear") or item.has("shared"):
		return _fail("거래할 동료와 개인 물품을 확인하세요.")
	var npc := Game.social.person(id)
	var type: String = item.get("type", "")
	if npc.is_empty() or not Game.data.items.has(type):
		return _fail("거래할 동료와 물품을 확인하세요.")
	var list := items(id)
	var purse := _bag(id)
	var price: int
	if buying:
		if not Game.stock(shop).has(type):
			return _fail("판매하지 않는 물품입니다.")
		price = int(Game.data.items[type].price)
		if purse.gold < price:
			return _fail(npc.name + "의 소지금이 부족합니다.")
		var inventory := Game.loot.inventory(id)
		if inventory.weight + Game._unit_tenths(type) > roundi(Game.npc_stats(npc).capacityKg * 10):
			return _fail(npc.name + "의 소지 가능한 무게를 초과했습니다.")
		var stack := {}
		for entry: Dictionary in list:
			if not entry.has("slot") and entry.type == type and entry.quantity < _stack(type):
				stack = entry
				break
		if not stack.is_empty():
			stack.quantity += 1
		elif inventory.slots >= CELLS or not _pack(list, Game._new_item(type), false):
			return _fail(FULL)
		purse.gold -= price
	else:
		if not _owns(list, item):
			return _fail("해당 동료가 소유한 물품만 판매할 수 있습니다.")
		price = Game.sale_price(shop, item)
		list.erase(item)
		purse.gold += price
	var receipt := "%s · %s %d개 %s" % [npc.name, Game.data.items[type].name, 1 if buying else item.quantity, "구매" if buying else "판매"]
	Game.record("%s, %d 실링" % [receipt, price])
	Game.add_activity(shop, receipt, "%s %s" % [Game.city(Game.player.city).name, Game.data.merchants[shop]], -price if buying else price)
	return true
