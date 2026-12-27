extends RefCounted

const MAX_ACTIVE := 8
const DEPARTURE_INTERVAL := 5
const SOURCE_RESERVE := 75
const DESTINATION_TARGET := 80
const MIN_LOT := 5
const CAPACITY := 50
const MIN_PROFIT := 0.15
const MAX_CACHED_STOCK := 200

# One price table per base price, shared across trips. Never store player data here.
static var _price_totals := {}

var game: Node
var player: Dictionary
var rng := RandomNumberGenerator.new()
# Destination listings and roads are fixed throughout a single journey or rest.
var _routes := {}


func _init(state: Node) -> void:
	game = state
	player = game.player
	rng.state = player.caravanRng


func advance(observer: int) -> void:
	var day := int(player.elapsedDays)
	for shipment: Dictionary in player.caravans.duplicate():
		var dest: String = shipment.destination
		if shipment.due <= day:
			player.caravans.erase(shipment)
			for type: String in shipment.cargo:
				player.marketStock[dest][type] += shipment.cargo[type]
			if int(dest) == observer:
				game.add_activity("incoming", "%s 상단 도착" % game.city(int(shipment.origin)).name,
						_description(shipment.cargo) + " 입고")
	if player.caravans.size() < MAX_ACTIVE and rng.randf() < 0.5:
		_dispatch(day, observer)
	player.caravanRng = rng.state


func _description(cargo: Dictionary) -> String:
	var parts: Array[String] = []
	for type: String in cargo:
		parts.append("%s %d개" % [game.data.items[type].name, cargo[type]])
	return ", ".join(parts)


func _dispatch(day: int, observer: int) -> void:
	var pending := {}
	for shipment: Dictionary in player.caravans:
		var reserved: Dictionary = pending.get_or_add(shipment.destination, {})
		for type: String in shipment.cargo:
			reserved[type] = reserved.get(type, 0) + shipment.cargo[type]
	var routes: Array[Dictionary] = []
	var weights := PackedFloat32Array()
	for origin: String in game.regular_supplies:
		if day - int(player.caravanLast.get(origin, -DEPARTURE_INTERVAL)) < DEPARTURE_INTERVAL:
			continue
		var destinations := _routes_from(origin)
		for dest: String in destinations:
			var route: Dictionary = destinations[dest]
			route.lots = _offers(origin, dest, route.days, pending.get(dest, {}))
			if route.lots.is_empty():
				continue
			var best := 0.0
			for lot: Dictionary in route.lots:
				best = maxf(best, lot.score)
			weights.append(best)
			routes.append(route)
	if routes.is_empty():
		return
	var route: Dictionary = routes[rng.rand_weighted(weights)]
	var scores := PackedFloat32Array()
	for lot: Dictionary in route.lots:
		scores.append(lot.score)
	var cargo := {}
	var free := CAPACITY
	for i in mini(route.lots.size(), rng.randi_range(1, 3)):
		if free < MIN_LOT:
			break
		var index := rng.rand_weighted(scores)
		var lot: Dictionary = route.lots.pop_at(index)
		scores.remove_at(index)
		var units := mini(lot.count, free)
		player.marketStock[route.origin][lot.type] -= units
		cargo[lot.type] = units
		free -= units
	player.caravanLast[route.origin] = day
	player.caravans.append({"origin": route.origin, "destination": route.destination,
			"departed": day, "due": day + route.days, "cargo": cargo})
	if int(route.origin) == observer:
		var date: Dictionary = game._calendar_date(route.days)
		game.add_activity("outgoing", "%s행 상단 출발" % game.city(int(route.destination)).name,
				"%s 적재\n%d월 %d일 도착 예정" % [_description(cargo), date.month, date.day])


# Keep original city and item order so stock changes consume exactly the same RNG draws.
func _routes_from(origin: String) -> Dictionary:
	if origin in _routes:
		return _routes[origin]
	var routes := {}
	var supplies: Dictionary = game.regular_supplies
	for dest: String in supplies:
		if origin == dest:
			continue
		var days: int = game.route_days(int(origin), int(dest))
		if days < 1:
			continue
		var goods: Array[String] = []
		var local: Array = supplies[dest]
		var imports: Array = player.marketImports[dest]
		for type: String in supplies[origin]:
			if type in local or type in imports:
				goods.append(type)
		if not goods.is_empty():
			routes[dest] = {"origin": origin, "destination": dest, "days": days, "goods": goods}
	_routes[origin] = routes
	return routes


func _offers(origin: String, dest: String, days: int, pending: Dictionary) -> Array[Dictionary]:
	var lots: Array[Dictionary] = []
	var destinations := _routes_from(origin)
	if dest not in destinations:
		return lots
	var origin_stock: Dictionary = player.marketStock[origin]
	var dest_stock: Dictionary = player.marketStock[dest]
	for type: String in destinations[dest].goods:
		var source: int = origin_stock[type]
		var expected: int = dest_stock[type] + pending.get(type, 0)
		var limit := mini(source - SOURCE_RESERVE, DESTINATION_TARGET - expected)
		if limit < MIN_LOT:
			continue
		var low := 5 if source < 100 else (10 if source < 150 else (15 if source < 200 else 20))
		var units := mini(limit, rng.randi_range(low, low + 5))
		var profit := _profit(type, source, expected, units)
		if profit < MIN_PROFIT:
			continue
		var score := (0.4 * minf(profit, 1.0) + 0.3 * (1.0 - float(expected) / DESTINATION_TARGET)
				+ 0.2 * minf(1.0, (source - SOURCE_RESERVE) / 125.0) + 0.1 * minf(1.0, 4.0 / days))
		lots.append({"type": type, "count": units, "score": score})
	return lots


# Buying from n to n-1 and selling from n-1 to n have the same integer quote.
# Prefix sums preserve the per-unit floor, even for lots crossing many price steps.
func _totals(type: String) -> PackedInt64Array:
	var price := float(game.data.items[type].price)
	if price not in _price_totals:
		var table := PackedInt64Array([0])
		for i in MAX_CACHED_STOCK:
			table.append(table[i] + game.price_at_stock(type, i, false, 0))
		_price_totals[price] = table
	return _price_totals[price]


func _profit(type: String, source: int, expected: int, units: int) -> float:
	var cost := 0
	var revenue := 0
	if (source <= MAX_CACHED_STOCK and source >= units
			and expected >= 0 and expected + units <= MAX_CACHED_STOCK):
		var totals := _totals(type)
		cost = totals[source] - totals[source - units]
		revenue = totals[expected + units] - totals[expected]
	else:
		# Player sales can push stocks above the ordinary range. Keep the table bounded.
		for offset in units:
			cost += game.price_at_stock(type, source, true, offset)
			revenue += game.price_at_stock(type, expected, false, offset)
	return float(revenue - cost) / cost
