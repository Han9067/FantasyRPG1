extends RefCounted


func run(s: SceneTree) -> void:
	var game: Node = s.game
	var guild: Node = s.root.get_node("Guild")
	var old: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	var path: String = game.save_path
	game.save_path = "user://party-settle-%d.cfg" % Time.get_ticks_usec()
	var p := old.duplicate(true)
	game.player = p
	for key in ["npcResources", "npcBags", "partyLoot", "lootRecipient", "guild", "quest", "raid"]:
		p.erase(key)
	p.party = {"members":["루크", "실버스텔라", "리아"]}
	p.city = 1
	p.gold = 0
	p.items.clear()
	var actors := []
	for row in game.social.member_rows():
		actors.append({"id":row.id, "name":row.name, "combat":game.npc_stats(row.npc), "hp":1})
	var loot: RefCounted = game.loot
	var wallet: int = loot.wallet("luke")
	var trip: Dictionary = loot.begin("숲", actors)
	var other: Dictionary = loot.begin("초원", [actors[0]])
	s.check(loot.recipient() == "player" and loot.pending().is_empty(), "old saves default to the leader")
	for i in 2:
		game.add_item("wolf_teeth")
	for i in 6:
		loot.choose("player" if i < 4 else "luke")
		loot.collect(trip, "wolf_teeth", actors)
	loot.collect(trip, "gray_wolf_teeth", actors)
	s.check(loot.settle(trip).error != "", "unfinished expedition cannot settle")
	loot.finish(trip, false)
	loot.collect(other, "wolf_skin", actors)
	loot.finish(other, false)
	var at: Vector2i = trip.cells.keys()[0]
	var reserved: Dictionary = game.bag_item_at(at)
	s.check(game.quantity("wolf_teeth") == 2 and reserved.quantity == 4 and not game.sell("inn", reserved)
		and not game.can_move(p.items[0], at), "personal stacks cannot be moved onto or sold as shared items")
	s.check(loot.pending().size() == 2 and not game.social.dismiss(0, p.party.members[0], true), "unpaid member stays")
	var blocked: Dictionary = loot.settle(trip, {"gray_wolf_teeth":"keep"})
	s.check(blocked.error != "" and loot.wallet("luke") == wallet and p.gold == 0 and loot.pending().size() == 2,
		"insufficient gold retains all goods and balances")
	var damaged := p.duplicate(true)
	damaged.partyLoot[0].cells[at].quantity += 1
	s.check(not loot.prepare(damaged, {}), "reject mismatched reservations")
	p.gold = 1000
	s.check(game.save_slot(1) == OK and game.load_slot(1), "reload mixed pending loot")
	p = game.player
	s.check(loot.pending().size() == 2 and loot.recipient() == "luke" and game.bag_item_at(at) == reserved,
		"restore selected carrier, reserved stack and both ledgers")
	if loot.pending().size() == 2:
		var live: Dictionary = loot.pending()[0]
		var q := {"type":"loot", "item":"wolf_teeth", "id":"check", "origin":1, "count":8, "gold":416,
			"points":26, "xp":100, "deadline":-1, "progress":0, "kind":"wolf", "rank":"F"}
		guild.active()["check"] = q
		var choices := {"wolf_teeth":"guild", "gray_wolf_teeth":"keep"}
		var result: Dictionary = loot.settle(live, choices)
		s.check(result.error == "" and result.total == 1232 and result.delivered == 192 and result.bonus == 224
			and result.shares == [765,123,172,172] and result.gain == -51, "one guild premium and floor per NPC")
		s.check(loot.wallet("luke") == wallet + 123 and p.gold == 949 and not guild.active().has("check")
			and game.quantity("gray_wolf_teeth") == 1 and game.quantity("wolf_teeth") == 0,
			"personal top-up, retained item and cash paid once")
		s.check(loot.settle(live).error != "" and loot.settle(other).error != "" and loot.pending().size() == 1,
			"stale references cannot claim another ledger")
		if loot.pending().size() == 1:
			var sale: Dictionary = loot.settle(loot.pending()[0])
			s.check(sale.shares == [303,33] and p.gold == 1252 and loot.wallet("luke") == wallet + 156,
				"earlier two-person departure pays only those two")
			s.check(game.social.dismiss(0, p.party.members[0], true) and loot.recipient() == "player"
				and game.save_slot(1) == OK and game.load_slot(1) and loot.wallet("luke") == wallet + 156
				and loot.pending().is_empty(), "dismissal resets carrier and preserves individual purse")
	game.player = old
	game.log_entries.assign(journal)
	game.save_path = path
	s.root.get_node("Toast").hide()
