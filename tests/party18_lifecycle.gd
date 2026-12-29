extends SceneTree

# Offline stress run. Never load or replace an adventurer's own save slots.
# godot --headless --path . --script res://tests/party18_lifecycle.gd -- 1000
var game: Node
var checks := 0
var errors := 0
var reloads := 0
var cycles := 0
var ids := ["luke", "silverstella"]
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		errors += 1
		if errors <= 6:
			printerr("FAIL cycle ", cycles, " ", label)
	return ok


func _run() -> void:
	game = root.get_node("Game")
	var ui: Node = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	ui.hide()
	seed(187213)
	rng.seed = 187213
	game.save_path = "user://lifecycle-%d.cfg" % Time.get_ticks_usec()
	game.start({"name":"레온","age":23,"gender":0,"skin":1,"eye":2,"hair":7,"color":2,
		"attributes":{"vit":34,"str":44,"agi":35,"end":37,"for":10,"int":5,"cha":15,"luk":5},
		"armor":"Shirt","weapon":ui.sheet.weapons.TrainingSword,"difficulty":game.NORMAL}, 1)
	var p: Dictionary = game.player
	p.randomNpcs = game.AdventurerRoster.new(game).generate(187213)
	p.npcParties = game.NpcParties.new().generate(p.randomNpcs)
	p.npcBonds = {}
	game.social.Records.prepare(p, game.data.npcs)
	p.adventurerRank = "S"
	p.gold = 50000
	p.items = []
	p.party = {"members":[]}
	var population: Array = game.npc_roster()
	var base: Dictionary = p.duplicate(true)
	for npc: Dictionary in population:
		p.party.members = [{"id":npc.id,"name":npc.name}]
		var weight: int = game.loot.inventory(npc.id).weight
		var stats: Dictionary = game.npc_stats(npc)
		var list: Array = game.gear.items(npc.id)
		var updated: Dictionary = game.social.person(npc.id)
		check(list.size() == npc.equipment.size() and updated.equipment == npc.equipment and game.npc_stats(updated) == stats
			and game.loot.inventory(npc.id).weight == weight and game.loot.wallet(npc.id) == npc.gold, "bag " + npc.id)
		if npc.id.begins_with("adventurer_") and npc.city == 1 and game.npc_is_solo(npc.id):
			ids.append(npc.id)
	check(population.size() == 513 and ids.size() > 3, "population")
	p.party.members.clear()
	_reload()
	game.player = base
	game.add_item("silver_ring")
	game.player.items[0].durability = 17
	game.player.items[0].options = [{"id":"str", "value":3}]
	game.add_item("health")
	for id: String in ids:
		game.player.npcAffinity[id] = {"score":70,"lastTalkDay":0}
	var args := OS.get_cmdline_user_args()
	var rounds := maxi(1, int(args[0])) if args else 1000
	for i in rounds:
		if errors > 0:
			break
		cycles += 1
		_cycle(i)
		if i % 50 == 0:
			print("cycles ", cycles, " checks ", checks)
			await process_frame
	print("RESULT population=", population.size(), " pool=", ids.size(), " cycles=", cycles, " reloads=", reloads,
		" days=", game.player.elapsedDays, " checks=", checks, " failures=", errors)
	quit(int(errors > 0 or cycles != rounds))


func _reload() -> void:
	var before: Dictionary = game.player.duplicate(true)
	var slot := reloads % 3 + 1
	if not check(game.save_slot(slot) == OK and game.load_slot(slot), "save and reload"):
		return
	reloads += 1
	for k in ["items","gold","city","party","npcBags","npcResources","npcExperience","npcAffinity","npcCities",
			"npcCompanions","partyLoot","lootRecipient","randomNpcs","npcParties","elapsedDays"]:
		check(before.get(k) == game.player.get(k), "saved " + k)


func _cycle(i: int) -> void:
	var id: String = ids[i] if i < ids.size() else ids[rng.randi_range(0, ids.size()-1)]
	var social: RefCounted = game.social
	var npc: Dictionary = social.person(id)
	if not check(social.recruit(npc), "join " + id + " " + social.offer(npc).reason):
		return
	var start: int = game.loot.wallet(id)
	var before: int = game.player.gold
	if not game.player.get("npcExperience", {}).has(id):
		var cost: int = game.level_cost(npc.level)
		game.player.get_or_add("npcExperience", {})[id] = cost + 25
		check(game.growth.apply(id, {"vit":1}, npc.level, cost), "train")
		check(social.person(id).level == npc.level + 1, "one level")
	check(game.player.npcExperience[id] == 25, "XP retained")
	var gear: RefCounted = game.gear
	var ring: Dictionary = game.player.items.filter(func(t): return t.type == "silver_ring")[0]
	check(gear.wear_from_player(id, ring), "loan " + id + " " + gear.failure)
	var dose: Dictionary = game.player.items[0]
	check(gear.transfer("player", id, dose, 1), "deliver")
	var actors := [{"id":id,"hp":1,"name":npc.name,"combat":game.npc_stats(social.person(id))}]
	var trip: Dictionary = game.loot.begin("숲", actors)
	game.loot.choose(id)
	check(game.loot.collect(trip, "wolf_skin", actors) == id, "collect")
	game.loot.finish(trip, false)
	check(not social.dismiss(0, game.player.party.members[0], true), "pending settlement")
	if i % 10 == 0:
		_reload()
		trip = game.loot.pending()[0]
	var result: Dictionary = game.loot.settle(trip)
	check(result.error.is_empty() and game.player.gold - before + game.loot.wallet(id) - start == result.total, "conserve gold")
	check(not game.loot.settle(trip).error.is_empty(), "no double payment")
	var bottle: Dictionary = gear.items(id).filter(func(t): return t.type == "health")[0]
	check(gear.transfer(id, "player", bottle, 1), "return")
	if i == 0:
		check(game.travel(2), "travel")
	check(social.dismiss(0, game.player.party.members[0], true) and not gear.has_loans(id), "dismiss")
	if i == 0:
		check(social.person(id).city == 2 and social.recruit(social.person(id)), "rejoin in second city")
		check(game.travel(1) and social.dismiss(0, game.player.party.members[0], true), "home")
	check(game.loot.recipient() == "player" and game.loot.wallet(id) == start + result.owed, "recipient and balance")
	check(game.quantity("health") == 1 and game.quantity("silver_ring") == 1 and game.player.items.size() == 2
		and game.player.items.back().durability == 17 and game.player.items.back().options == [{"id":"str","value":3}], "return once")
	if game.player.elapsedDays < 365:
		game._advance_days(1)
