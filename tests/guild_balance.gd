extends SceneTree
# godot --headless --path . --script res://tests/guild_balance.gd
# Offline, no saves. Compare JSON output from identical seeds in different builds.
# Offers show the posted values. Progression totals include paid reports only.
# Each combat objective assumes a victory. Movement, gear costs and survival vary.

const SEED := 32011
const MONTHS := 24
const TRIALS := 5000
var game: Node
var guild: Node
var initial: Dictionary
var areas := {}
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		if failures <= 5:
			printerr("FAIL ", message)


func add(row: Dictionary, key: String, n := 1) -> void:
	row[key] = int(row.get(key, 0)) + n


func run() -> void:
	game = root.get_node("Game")
	guild = root.get_node("Guild")
	var sheet: Node = load("res://scripts/weapon_sheet.gd").new()
	root.add_child(sheet)
	game.sync_equipment(sheet.weapons, sheet.armor, sheet.helmets)
	for region: Dictionary in game.data.regions:
		areas[region.id] = region
	game.start({"name":"길드 조사", "age":20, "gender":0, "skin":1, "eye":1, "hair":1,
		"color":0, "armor":"Shirt", "weapon":sheet.weapons.TrainingSword, "difficulty":"normal",
		"attributes":{"vit":8, "end":7, "str":10, "agi":5, "for":5, "int":5, "cha":5, "luk":5}}, 1)
	# Replay the opening stock bands with a fixed seed. The live game randomizes them.
	seed(SEED)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var goods: Array = game._index_regular_supplies()
	game.player.caravanRng = rng.state
	for id: String in game.regular_supplies:
		var pool := goods.duplicate()
		pool.shuffle()
		var imports: Array = game._valid_imports(pool, int(id)).slice(0, rng.randi_range(4, 6))
		game.player.marketImports[id] = imports
		for item: String in game.player.marketStock[id]:
			var local: bool = game._city_sells(game.data.items[item], int(id))
			var limit: int = game.IMPORT_STOCK_MAX if item in imports else 20
			game.player.marketStock[id][item] = rng.randi_range(100, 200) if local else rng.randi_range(1, limit)
	initial = game.player.duplicate(true)
	var report := {"version":ProjectSettings.get_setting("application/config/version"), "seed":SEED,
		"months":MONTHS, "opening_gold":initial.gold, "census":census(), "slime":slime_costs(),
		"local":career(false), "letters":career(true)}
	if "--routes" in OS.get_cmdline_user_args():
		report.routes = {}
		for other in [5, 2]:
			report.routes[game.city(other).name] = career(false, other)
	report.failures = failures
	print(JSON.stringify(report))
	quit(int(failures > 0))


func next_month() -> void:
	var days := 1
	while game._calendar_date(days).day != 1:
		days += 1
	game._advance_days(days)


func resale(item: String, units: int) -> int:
	var best := 0
	for merchant: String in game.data.merchants:
		if merchant != "market":
			best = maxi(best, game.sale_price(merchant, {"type":item, "quantity":units}))
	return best


# Read every board on day one. Ordinary stock and shipments evolve without
# player trades. Each supply run branches from that day's independent snapshot.
func census() -> Dictionary:
	var out := {"city":{}, "rank":{}, "types":{}, "trade":{}, "core_20":{}}
	for month in MONTHS:
		if month > 0:
			next_month()
		for town: Dictionary in game.data.map.cities:
			game.player.city = int(town.id)
			var row: Dictionary = out.city.get_or_add(town.name, {})
			for rank in game.GRADES:
				game.player.adventurerRank = rank
				var tier: Dictionary = out.rank.get_or_add(rank, {})
				var cards: Array = guild.board()
				check(cards.size() <= 12, "monthly cap")
				for q: Dictionary in cards:
					for t: Dictionary in [tier, row] if rank == "S" else [tier]:
						add(t, "offers")
						add(t, "points", q.points)
						add(t, "gold", q.gold)
					if rank != "S":
						continue
					var totals: Dictionary = out.types.get_or_add(q.type, {})
					add(totals, "n")
					for k in ["gold", "xp", "points"]:
						add(totals, k, q[k])
					if q.type == "loot":
						add(totals, "forgone_sale", resale(q.item, q.count))
						if q.item == "slime_core" and q.count == 20:
							out.core_20 = {"gold":q.gold, "points":q.points, "xp":q.xp}
					elif q.type == "supply":
						compare_trade(q, out.trade)
			local_month(row)
	return out


# A separate S-rank branch per town/month. Clear visible local combat orders
# then submit only trophies earned there. No travel, pre-existing stock or
# special farming. Inventory and reports do not leak into the next snapshot.
func local_month(row: Dictionary) -> void:
	var original: Dictionary = game.player
	game.player = original.duplicate(true)
	var cards: Array = guild.board()
	var work := cards.filter(func(t): return t.type in ["hunt", "camp", "boss", "dungeon"])
	work.append_array(cards.filter(func(t): return t.type == "loot"))
	for q: Dictionary in work:
		if q.type == "loot" and not guild.can_report(q):
			continue
		check(guild.accept(q), "accept monthly work")
		finish_local(q)
		check(guild.complete(q), "complete monthly work")
	add(row, "local_count", guild.ledger().completed)
	add(row, "local_gold", int(game.player.gold - original.gold))
	add(row, "local_points", guild.ledger().contribution)
	game.player = original


# Compare actual delivery to ordinary resale on arrival, including incoming
# caravans. Give each test enough working capital and separately count how many
# full lots are affordable with a fresh character's purse.
func compare_trade(offer: Dictionary, out: Dictionary) -> void:
	var original: Dictionary = game.player
	game.player = original.duplicate(true)
	var q := offer.duplicate(true)
	game.player.gold = 1000000
	var started: int = game.player.elapsedDays
	var quoted := int(game.sale_price("market", {"type":q.item, "quantity":q.count}))
	if game.market_count(q.item) >= q.count:
		var branch: Dictionary = game.player.duplicate(true)
		check(game.trade_market({"type":q.item}, true, q.count) > 0, "buy the whole order locally")
		check(not guild.can_report(q), "a local purchase cannot masquerade as a shipment")
		add(out, "local_loops_blocked")
		game.player = branch
	check(guild.accept(q) and game.travel(q.source), "purchase route")
	var cost: int = game.trade_market({"type":q.item}, true, q.count)
	check(game.travel(q.origin), "return route")
	if cost > 0:
		var stack: Dictionary = game.player.items.filter(func(i): return i.type == q.item)[0]
		var arrival: Dictionary = game.player.duplicate(true)
		var price: int = game.trade_market(stack, false, q.count)
		game.player = arrival
		q = guild.active()[q.id]
		var gold: int = game.player.gold
		var before: int = game.market_count(q.item)
		check(guild.complete(q), "supply hand-in before deadline")
		var paid: int = game.player.gold - gold
		check(game.market_count(q.item) == before + q.count and game.quantity(q.item) == 0, "stock credited once")
		add(out, "delivered")
		add(out, "affordable", int(cost <= initial.gold))
		add(out, "days", int(game.player.elapsedDays) - started)
		add(out, "cost", cost)
		add(out, "free_profit", price - cost)
		add(out, "contract_profit", paid - cost)
		add(out, "below_resale", int(paid < price))
		check(paid == q.gold and price > 0, "contract payment and ordinary sale")
		add(out, "unchanged_quote", int(quoted == price))
	else:
		add(out, "unavailable")
	game.player = original


# A fixed beginner hunt, then the distribution of kills needed to get one
# large delivery from ordinary slimes only. Extra bosses and stock are excluded.
func slime_costs() -> Dictionary:
	game.player = initial.duplicate(true)
	game.player.adventurerRank = "G"
	var hunt: Dictionary = guild.board().filter(func(q): return q.type == "hunt" and q.kind == "slime")[0]
	check(guild.accept(hunt), "starter hunt")
	var xp: int = game.player.experience
	for i in hunt.count:
		game.defeat(hunt.kind, "", -1, "", hunt.region_id)
	var natural: int = game.player.experience - xp
	check(guild.complete(hunt), "starter hunt payment")
	var base := 0.0
	var expected := 0.0
	for drop: Dictionary in game.data.drops.slime:
		var p: float = game.drop_percent(drop.percent, game.luck_stats().dropBonus) / 100.0
		expected += p * resale(drop.type, 1)
		if drop.type == "slime_core":
			base = p
	check(base > 0, "slime core must drop")
	if base <= 0:
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var kills: Array[int] = []
	var total := 0
	for sample in TRIALS:
		var remaining := 20
		var n := 0
		while remaining > 0:
			n += 1
			if rng.randf() < base:
				remaining -= 1
		total += n
		kills.append(n)
	kills.sort()
	return {"count":hunt.count, "free_xp":natural, "extra_xp":game.player.experience - xp - natural,
		"expected_drop_sale":expected * hunt.count, "extra_gold":game.player.gold - initial.gold,
		"core_chance":base, "resale_20":resale("slime_core", 20), "trials":TRIALS,
		"mean":float(total) / TRIALS, "p50":kills[TRIALS / 2], "p90":kills[TRIALS * 9 / 10]}


# One local contract per simulated workday, report and promote immediately.
# Keep up to 20 of each trophy. Only wait when all towns on the route are idle.
# The courier instead takes one round trip at a time using actual travel days.
func career(courier: bool, other_city := 0) -> Dictionary:
	game.player = initial.duplicate(true)
	game.player.adventurerRank = "G"
	seed(SEED)
	var results := {"milestones":{}, "paid":{}}
	var goal := "D" if courier else "S"
	var tried_both := false
	for attempt in 5000:
		var chosen := {}
		for q: Dictionary in guild.board():
			if courier:
				if q.type == "letter" and (chosen.is_empty() or guild.letter_days(q) < guild.letter_days(chosen)):
					chosen = q
			elif q.type in ["camp", "hunt", "boss", "dungeon"] or (q.type == "loot" and guild.can_report(q)):
				chosen = q
				break
		if chosen.is_empty():
			if other_city > 0 and not tried_both:
				check(game.travel(other_city if game.player.city == 1 else 1), "travel between guilds")
				tried_both = true
			else:
				next_month()
				tried_both = false
			continue
		tried_both = false
		check(guild.accept(chosen), "accept career contract")
		if courier:
			check(game.travel(chosen.target) and guild.deliver_letters() == 1 and game.travel(1), "deliver and return")
		else:
			finish_local(chosen)
			game._advance_days(1)
		if not guild.complete(chosen):
			check(false, "career hand-in " + str(chosen))
			break
		add(results.paid, chosen.type)
		if guild.promote():
			results.milestones[game.player.adventurerRank] = {"contracts":guild.ledger().completed,
				"points":guild.ledger().contribution, "days":game.player.elapsedDays,
				"gold":game.player.gold - initial.gold}
			if game.player.adventurerRank == goal:
				return results
	check(false, "career stalled")
	return results


func take_drops(drops: Array) -> void:
	for item: String in drops:
		if game.data.items[item].category in ["loot", "material"] and game.quantity(item) < 20:
			game.add_item(item)


# Credit actual kills and drops without simulating movement, damage, incidental
# enemies, consumables, deaths, dungeon re-entry time or summoned reinforcements.
func finish_local(q: Dictionary) -> void:
	match q.type:
		"hunt", "camp":
			var mission: String = q.id if q.type == "camp" else ""
			for i in int(q.count):
				var kind: String = q.kind
				if q.get("fort", false) and i == q.count - 1:
					kind = guild._camp_leader(kind, true)
				take_drops(game.defeat(kind, mission, i, "", q.get("region_id", "")))
		"boss":
			var kind: String = q.bosses.pick_random()
			take_drops(game.defeat(kind, "", -1, "", q.region_id))
			guild.on_boss_kill(q.region_id, kind)
		"dungeon":
			for level: Dictionary in areas[q.region_id].floors:
				for spawn: Dictionary in level.monsters:
					take_drops(game.defeat(spawn.kind, "", -1, "", q.region_id))
			guild.on_dungeon_clear(q.region_id)
