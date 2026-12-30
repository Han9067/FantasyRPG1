extends RefCounted

# The expedition runs against a temporary player. Only this receipt crosses
# back into the original journey, after the arena has been removed.
const BASE := 10000
const BUY_PERCENT := 60
const SALE_DAYS := 60
const EQUIPMENT := ["death_knight_longsword", "death_knight_armor", "death_knight_greave", "death_knight_gauntlet"]


static func valid(saved: Dictionary) -> bool:
	var serial: Variant = saved.get("raidSerial", 0)
	if not serial is int or (saved.has("raidSerial") and serial < 1) or not saved.get("raidStock", []) is Array:
		return false
	var seen := {}
	for listing: Variant in saved.get("raidStock", []):
		if not listing is Dictionary or not listing.get("id") is String or listing.get("type") not in EQUIPMENT:
			return false
		var number := int(listing.id.trim_prefix("dk-"))
		if number <= 0 or number > serial or listing.id != "dk-%d" % number or seen.has(listing.id):
			return false
		if not listing.get("city") is int or Game.city(listing.city).is_empty() or not listing.get("price") is int or listing.price < 1:
			return false
		if not saved.has("elapsedDays") or not listing.get("expires") is int or listing.expires <= saved.elapsedDays or listing.expires > saved.elapsedDays + SALE_DAYS:
			return false
		seen[listing.id] = true
	return true


# Allocate whole shillings without leaking rounding remainders. Equal
# fractions retain the stable ranking order. No privileged last-hit share.
static func split(rows: Array, pool: int) -> void:
	var total := 0
	for row: Dictionary in rows:
		total += row.total
	var denominator := total if total > 0 else rows.size()
	var remainder := pool
	var fractions := []
	for row: Dictionary in rows:
		var numerator: int = pool * (row.total if total > 0 else 1)
		row.base = BASE
		@warning_ignore("integer_division")
		row.extra = numerator / denominator
		remainder -= row.extra
		fractions.append(numerator % denominator)
	for i in remainder:
		var winner := fractions.find(fractions.max())
		rows[winner].extra += 1
		fractions[winner] = -1


static func _pay(id: String, amount: int) -> void:
	if id == "player":
		Game.player.gold += amount
	elif id.begins_with("member:"):
		# A legacy companion with no resident ID cannot own a world NPC's
		# purse. Keep their own balance on the entry, not a reusable slot.
		var i := int(id.trim_prefix("member:"))
		var members: Array = Game.player.party.members
		if not members[i] is Dictionary:
			members[i] = {"name":str(members[i])}
		members[i].gold = int(members[i].get("gold", 0)) + amount
	else:
		var gold := Game.loot.wallet(id)
		var bags: Dictionary = Game.player.get_or_add("npcBags", {})
		# A volunteer who has never owned a bag still takes a field kit
		# to the next raid. An explicitly emptied bag stays empty.
		var bag: Dictionary = bags.get_or_add(id, {})
		bag.gold = gold + amount


static func settle(raid, report: Dictionary) -> bool:
	if not raid.can_enter() or report.get("id") != raid.battle_id() or report.get("city") != raid.state.city:
		return false
	if report.get("outcome") not in ["victory", "defeat", "retreat"] or not report.get("rows") is Array:
		return false
	var expected := {"player":true}
	for id: String in raid.state.allies + raid.state.npcs:
		expected[id] = true
	var hero := {}
	for row: Variant in report.rows:
		if not row is Dictionary or not row.get("total") is int or row.total < 0 or not expected.erase(row.get("id")):
			return false
		if row.id == "player":
			hero = row
	if not expected.is_empty():
		return false
	var city: String = raid.city_name()
	var won: bool = report.outcome == "victory"
	report.merge({"type":"", "price":0, "pool":0}, true)
	if won:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([raid.state.seed, "raid_loot"])
		report.type = EQUIPMENT[rng.randi_range(0, EQUIPMENT.size() - 1)]
		report.price = int(Game.data.items[report.type].price)
		report.pool = floori(report.price * BUY_PERCENT / 100.0)
		split(report.rows, report.pool)
	else:
		for row: Dictionary in report.rows:
			row.base = 0
			row.extra = 0
	# Consume the registered contract before any world signals can fire.
	# No deferred claim and no separate payment when the stock is sold.
	raid.reset()
	if won:
		for row: Dictionary in report.rows:
			_pay(row.id, row.base + row.extra)
		var stock: Array = Game.player.get_or_add("raidStock", [])
		stock.append({"id":report.id, "type":report.type, "price":report.price, "city":report.city,
			"expires":int(Game.player.elapsedDays) + SALE_DAYS})
		Game.add_activity("guild", "죽음의 기사 토벌 성공", "레이드 공헌도 %d점 · 기본 %d + 정산 %d" % [hero.total, hero.base, hero.extra], hero.base + hero.extra)
		Game.add_activity("guild", "길드 판매 등록", "%s · %s · %d일간" % [city, Game.data.items[report.type].name, SALE_DAYS])
	else:
		var reason := "전멸" if report.outcome == "defeat" else "철수"
		Game.add_activity("failure", "죽음의 기사 토벌 " + reason, "%s · 보상 없음" % city)
	return true
