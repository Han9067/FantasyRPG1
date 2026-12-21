extends RefCounted

const MAX_ACTIVE := 8
const DEPARTURE_INTERVAL := 5
const SOURCE_RESERVE := 75
const DESTINATION_TARGET := 80
const MIN_LOT := 5
const CAPACITY := 50
const MIN_PROFIT := 0.15

var game: Node
var player: Dictionary
var rng := RandomNumberGenerator.new()


func _init(state: Node) -> void:
	game = state
	player = game.player
	rng.state = player.caravanRng


func advance(observer: int) -> void:
	var day := int(player.elapsedDays)
	var pending := {}
	for shipment: Dictionary in player.caravans.duplicate():
		var dest: String = shipment.destination
		if shipment.due <= day:
			player.caravans.erase(shipment)
			for type: String in shipment.cargo:
				player.marketStock[dest][type] += shipment.cargo[type]
			if int(dest) == observer:
				game.add_activity("incoming", "%s 상단 도착" % game.city(int(shipment.origin)).name,
						_description(shipment.cargo) + " 입고")
		else:
			var reserved: Dictionary = pending.get_or_add(dest, {})
			for type: String in shipment.cargo:
				reserved[type] = reserved.get(type, 0) + shipment.cargo[type]
	if player.caravans.size() < MAX_ACTIVE and rng.randf() < 0.5:
		_dispatch(day, observer, pending)
	player.caravanRng = rng.state


func _description(cargo: Dictionary) -> String:
	var parts: Array[String] = []
	for type: String in cargo:
		parts.append("%s %d개" % [game.data.items[type].name, cargo[type]])
	return ", ".join(parts)


func _dispatch(day: int, observer: int, pending: Dictionary) -> void:
	var routes: Array[Dictionary] = []
	var weights := PackedFloat32Array()
	for origin: String in game.regular_supplies:
		if day - int(player.caravanLast.get(origin, -DEPARTURE_INTERVAL)) < DEPARTURE_INTERVAL:
			continue
		for dest: String in game.regular_supplies:
			if origin == dest:
				continue
			var days: int = game.route_days(int(origin), int(dest))
			if days < 1:
				continue
			var lots := _offers(origin, dest, days, pending.get(dest, {}))
			if lots.is_empty():
				continue
			var scores := PackedFloat32Array()
			var best := 0.0
			for lot: Dictionary in lots:
				scores.append(lot.score)
				best = maxf(best, lot.score)
			weights.append(best)
			routes.append({"origin": origin, "destination": dest, "days": days, "lots": lots, "scores": scores})
	if routes.is_empty():
		return
	var route: Dictionary = routes[rng.rand_weighted(weights)]
	var cargo := {}
	var free := CAPACITY
	for i in mini(route.lots.size(), rng.randi_range(1, 3)):
		if free < MIN_LOT:
			break
		var index := rng.rand_weighted(route.scores)
		var lot: Dictionary = route.lots.pop_at(index)
		route.scores.remove_at(index)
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


func _offers(origin: String, dest: String, days: int, pending: Dictionary) -> Array[Dictionary]:
	var lots: Array[Dictionary] = []
	for type: String in game.regular_supplies[origin]:
		if type not in game.regular_supplies[dest] and type not in player.marketImports[dest]:
			continue
		var source: int = player.marketStock[origin][type]
		var expected: int = player.marketStock[dest][type] + pending.get(type, 0)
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


# Price every unit along the same curve as a player's market order.
func _profit(type: String, source: int, expected: int, units: int) -> float:
	var cost := 0
	var revenue := 0
	for offset in units:
		cost += game.price_at_stock(type, source, true, offset)
		revenue += game.price_at_stock(type, expected, false, offset)
	return float(revenue - cost) / cost
