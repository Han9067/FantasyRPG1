extends SceneTree

# Offline. godot --headless --path . --script res://tests/party17_balance.gd -- 30
const TRIAL_SEED := 170630
const MEMBERS := ["루크", "실버스텔라", "리아"]
const HZ := 30
const ROLLS := 50000
const HUNT := 45
const EXIT_LIMIT := 30

var game: Node
var guild: Node
var field_scene: GDScript
var region: Dictionary
var base: Dictionary
var samples := {}
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	game = root.get_node("Game")
	guild = root.get_node("Guild")
	var ui: Node = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	ui.hide()
	field_scene = load("res://scripts/expedition.gd")
	region = game.data.regions.filter(func(r): return r.id == "woodland")[0]
	game.start({"name":"레온", "age":23, "gender":0, "skin":1, "eye":2, "hair":7, "color":2,
		"attributes":{"vit":34, "str":44, "agi":35, "end":37, "for":10, "int":5, "cha":15, "luk":5},
		"armor":"Shirt", "weapon":ui.sheet.weapons.TrainingSword, "difficulty":game.NORMAL}, 1)
	var p: Dictionary = game.player
	p.adventurerRank = "D"
	p.items = []
	for spec in [["left","footman_longsword_new"], ["body","red_brigandine"]]:
		var item: Dictionary = game._new_item(spec[1])
		item.slot = spec[0]
		p.items.append(item)
	for n in 4:
		game.add_item("health")
	game.clamp_resources()
	for stat in ["hp", "sp", "mp", "actionPoints"]:
		p[stat] = game.stats()[stat]
	base = p.duplicate(true)
	print("version ", ProjectSettings.get_setting("application/config/version"), " level ", game.level(),
		" drops ", game.data.drops.get("wolf"), " ", game.data.drops.get("boar"))
	var args := OS.get_cmdline_user_args()
	var rounds := maxi(1, int(args[0])) if args else 30
	for n in range(1, 5):
		samples[n] = {"tick":PackedInt32Array(), "pickup":PackedInt32Array(), "sale":PackedInt32Array()}
	for i in rounds:
		for n in range(1, 5):
			trial(n, i)
			await process_frame
	check_discovery()
	for n in samples:
		var summary := {"size":n}
		for method: String in samples[n]:
			var times: PackedInt32Array = samples[n][method]
			times.sort()
			var total := 0
			for duration in times:
				total += duration
			summary[method] = {"count":times.size(), "mean_us":float(total) / maxi(1, times.size()),
				"p95_us":times[ceili(0.95 * times.size()) - 1] if times.size() else 0}
		print("PERF ", JSON.stringify(summary))
	quit(int(failures > 0))


func orders(f: Control, returning: bool) -> void:
	if game.player.hp <= 0.6 * game.stats().hp:
		for item in game.player.items:
			if item.type == "health":
				game.use_item(item)
				break
	if returning:
		f._set_destination(f._city_exit_area().get_center())
		return
	var enemy: Dictionary = f._nearest(f.position_on_map, 4000.0)
	var gap: float = INF if enemy.is_empty() else f.position_on_map.distance_to(enemy.at)
	if gap < 92:
		f._basic_attack(true)
	var reach := 260.0
	var target := Vector2(-1, -1)
	for bag in f.loot:
		var separation: float = f.position_on_map.distance_to(bag.at)
		if separation < reach:
			reach = separation
			target = bag.at
	if target.x < 0 and gap > 63 and not enemy.is_empty():
		target = enemy.at
	if target.x < 0 or f.position_on_map.distance_to(target) < 60:
		f.waypoints.clear()
		f.walk_target = Vector2(-1, -1)
	else:
		f._set_destination(target)


func enter(n: int, trial_seed: int) -> Control:
	game.player = base.duplicate(true)
	game.log_entries.clear()
	game.player.party = {"members":MEMBERS.slice(0, n - 1)}
	seed(trial_seed)
	var f: Control = field_scene.new()
	f.region = region
	f.size = Vector2(1920,1080)
	root.add_child(f)
	f.set_process(false)
	return f


# Roll again with the same seed, holding monster species and kill count fixed.
# The extra caster has less discovery than the archer, so the two outcomes must match.
func check_discovery() -> void:
	var previous := {}
	for n in range(1, 5):
		var f := enter(n, TRIAL_SEED)
		var result := {"wolf_teeth":0, "wolf_skin":0}
		seed(TRIAL_SEED)
		for i in ROLLS:
			for type: String in game.roll_monster_drops("wolf", "", f.party.actors):
				result[type] = result.get(type, 0) + 1
		if n == 4 and previous != result:
			failures += 1
			printerr("Adding a member below the party maximum changed the drop distribution")
		print("ROLL ", n, " ", ROLLS, " ", JSON.stringify(result))
		previous = result
		f.free()


func trial(n: int, i: int) -> void:
	var f := enter(n, TRIAL_SEED + i)
	var safe := false
	var ticks := 0
	var collected := 0
	var discovery: float = game.party_discovery(f.party.actors)
	if f.party.actors.size() != n - 1 or discovery != [10, 20, 36, 36][n-1]:
		failures += 1
		printerr("Unexpected party or discovery ", n, " ", discovery)
	for tick in (HUNT + EXIT_LIMIT) * HZ:
		if f.closed:
			break
		if tick >= HUNT * HZ and f._is_exit():
			f._return_to_city()
			safe = true
			break
		if tick % 3 == 0:
			if not f.loot_panel.pouch.is_empty():
				var pouch: Dictionary = f.loot_panel.pouch
				var units := count_units(pouch.items)
				var t := Time.get_ticks_usec()
				f._pickup()
				samples[n].pickup.append(Time.get_ticks_usec() - t)
				collected += units - count_units(pouch.items)
			orders(f, tick >= HUNT * HZ)
		var start := Time.get_ticks_usec()
		f._process(1.0 / HZ)
		samples[n].tick.append(Time.get_ticks_usec() - start)
		ticks += 1
	if not f.closed or f.floor_index != 0:
		failures += 1
		printerr("Trial failed to stay on floor 1 and return to town ", n, " ", i)
	var kills: Dictionary = guild.ledger().get("kills", {})
	var used: int = 4 - game.quantity("health")
	var row := {"size":n, "seed":TRIAL_SEED + i, "discovery":discovery, "ticks":ticks, "safe":safe,
		"down":f.party.actors.filter(func(a): return a.hp <= 0).size(), "hp_used":used,
		"wolf":kills.get("wolf", 0), "boar":kills.get("boar", 0), "picked":collected}
	f.free()
	var sale := cash_out(n)
	row.merge(sale)
	row.net = sale.gain - used * game.data.items.health.price
	if row.picked != sale.units or sale.gross != sale.gain + sale.owed:
		failures += 1
		printerr("Unaccounted loot ", row)
	print("TRIAL ", JSON.stringify(row))


func count_units(items: Dictionary) -> int:
	var total := 0
	for amount in items.values():
		total += amount
	return total


# No personal hunting stock at the start. Keep worn gear and unused potions.
func cash_out(n: int) -> Dictionary:
	var before: int = game.player.gold
	var units := 0
	var owed := 0
	var total := 0
	if n == 1:
		var t := Time.get_ticks_usec()
		for item: Dictionary in game.player.items.duplicate():
			if item.has("slot") or item.type == "health":
				continue
			var best := 0
			var merchant := ""
			for shop: String in game.data.merchants:
				var price: int = game.sale_price(shop, item)
				if price > best:
					best = price
					merchant = shop
			units += int(item.get("quantity", 1))
			total += best
			if not game.sell(merchant, item):
				failures += 1
		if units:
			samples[n].sale.append(Time.get_ticks_usec() - t)
	else:
		for trip in game.loot.pending().duplicate():
			var preview: Dictionary = game.loot.quote(trip, {})
			for row: Dictionary in preview.rows:
				units += row.quantity
			var t := Time.get_ticks_usec()
			var result: Dictionary = game.loot.settle(trip, {})
			samples[n].sale.append(Time.get_ticks_usec() - t)
			if result.error != "":
				failures += 1
				printerr(result.error)
			total += result.total
			owed += result.owed
	return {"units":units, "gross":total, "owed":owed, "gain":game.player.gold - before}
