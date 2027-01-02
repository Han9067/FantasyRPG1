extends RefCounted

# Prices of the seven retired books at their last release. Only actual copies
# in a detached save are reimbursed, never learned spells or purchase records.
const BOOKS := {
	"book_holy_heal": 10000, "book_hemostasis": 8000, "book_regeneration": 12000,
	"book_healing_spring": 36000, "book_mass_heal": 30000,
	"book_divine_ward": 24000, "book_divine_blessing": 28000,
}


static func _refund(owner: Dictionary) -> bool:
	var items: Variant = owner.get("items")
	if items is Array:
		for i in range(items.size() - 1, -1, -1):
			var item: Variant = items[i]
			if not item is Dictionary or not BOOKS.has(item.get("type")):
				continue
			var n: Variant = item.get("quantity", item.get("count", 1))
			if not n is int or n <= 0 or n > Game.STACK_LIMIT or item.has("slot") or item.has("shared"):
				return false
			owner.gold += n * BOOKS[item.type]
			items.remove_at(i)
	elif items is Dictionary:
		# Legacy companion bags used a dictionary of quantities.
		for key: String in BOOKS:
			if items.has(key):
				var n: Variant = items[key]
				if not n is int or n <= 0 or n > Game.BAG_SIDE * Game.BAG_SIDE * Game.STACK_LIMIT:
					return false
				owner.gold += n * BOOKS[key]
				items.erase(key)
	return true


# Pending loot records each player stack twice. Split its value by the
# original contract, counting only the ledger and removing the mirrored cells.
static func _shared(saved: Dictionary, trip: Dictionary) -> bool:
	var share := {"gold":0}
	var mirror := {}
	for at: Variant in trip.cells.keys():
		var item: Variant = trip.cells[at]
		if item is Dictionary and BOOKS.has(item.get("type")):
			if not at is Vector2i or not Rect2i(0, 0, Game.BAG_SIDE, Game.BAG_SIDE).has_point(at):
				return false
			if item.get("shared") != true or not item.get("quantity") is int or item.quantity < 1 or item.quantity > Game.STACK_LIMIT:
				return false
			mirror[item.type] = mirror.get(item.type, 0) + item.quantity
			trip.cells.erase(at)
	if not trip.bags.get("player") is Dictionary:
		return false
	for key: String in BOOKS:
		if trip.bags.player.get(key, 0) != mirror.get(key, 0):
			return false
	for counts: Variant in trip.bags.values():
		if not counts is Dictionary:
			return false
		share.items = counts
		if not _refund(share):
			return false
	if share.gold == 0:
		return true
	var purses: Dictionary = saved.get_or_add("npcBags", {})
	var remainder: int = share.gold
	for member: Variant in trip.members:
		if not member is Dictionary or not member.get("id") is String or not member.get("rate") is int:
			return false
		if member.id == "player":
			continue
		if not purses.has(member.id):
			var people: Array = saved.get("randomNpcs", []) if member.id.begins_with("adventurer_") else Game.data.npcs
			var index := people.find_custom(func(n): return n.id == member.id)
			if index < 0:
				return false
			purses[member.id] = {"gold":int(people[index].get("gold", 0))}
		if member.rate < 1 or member.rate > 100:
			return false
		var amount := floori(share.gold * member.rate / 100.0)
		purses[member.id].gold += amount
		remainder -= amount
	saved.gold += remainder
	return true


# The ordinary retired-ID pass handles a single skill. When both were
# trained, credit the casts spent on Hemostasis on the same active XP curve.
static func _merge_progress(saved: Dictionary) -> bool:
	var levels: Dictionary = saved.get("activeProgress", {})
	if levels.has_all(["hemostasis", "holy_heal"]):
		var skills = load("res://scripts/field_skills.gd")
		for progress: Variant in [levels.hemostasis, levels.holy_heal]:
			if not progress is Dictionary or not progress.get("level") is int or not progress.get("xp") is int:
				return false
			if progress.level < 0 or progress.xp < 0 or progress.xp >= skills.xp_needed(progress.level):
				return false
		var heal: Dictionary = levels.holy_heal
		heal.xp += levels.hemostasis.xp
		for level in levels.hemostasis.level:
			heal.xp += skills.xp_needed(level)
		while heal.xp >= skills.xp_needed(heal.level):
			heal.xp -= skills.xp_needed(heal.level)
			heal.level += 1
	var timers: Dictionary = saved.get("skillCooldowns", {})
	if timers.has_all(["hemostasis", "holy_heal"]):
		if not Game._number(timers.hemostasis) or not Game._number(timers.holy_heal):
			return false
		timers.holy_heal = maxf(timers.hemostasis, timers.holy_heal)
	return true


static func prepare(saved: Dictionary) -> bool:
	if not _refund(saved) or not _merge_progress(saved):
		return false
	if not saved.get("npcBags", {}) is Dictionary or not saved.get("partyLoot", []) is Array:
		return false
	for bag: Variant in saved.get("npcBags", {}).values():
		if not bag is Dictionary or not bag.get("gold") is int or bag.gold < 0 or not _refund(bag):
			return false
	for trip: Variant in saved.get("partyLoot", []):
		if not trip is Dictionary or not trip.get("bags") is Dictionary or not trip.get("cells") is Dictionary or not trip.get("members") is Array:
			return false
		if not _shared(saved, trip):
			return false
	for stock: Dictionary in saved.get("marketStock", {}).values():
		for key: String in BOOKS:
			stock.erase(key)
	for listings: Array in saved.get("marketImports", {}).values():
		for i in range(listings.size() - 1, -1, -1):
			if BOOKS.has(listings[i]):
				listings.remove_at(i)
	for shipment: Variant in saved.get("caravans", []):
		if shipment is Dictionary and shipment.get("cargo") is Dictionary:
			for key: String in BOOKS:
				shipment.cargo.erase(key)
	if saved.get("activities") is Array:
		for entry: Variant in saved.activities:
			if entry is Dictionary and BOOKS.has(entry.get("item")):
				entry.item = ""
	return true
