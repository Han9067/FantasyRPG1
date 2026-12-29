extends RefCounted


func run(s: SceneTree) -> void:
	var game: Node = s.game
	var gear: RefCounted = game.gear
	var original: Dictionary = game.player
	var path: String = game.save_path
	var journal: Array = game.log_entries.duplicate()
	game.save_path = "user://gear-%d.cfg" % Time.get_ticks_usec()
	var p := original.duplicate(true)
	for key in ["npcResources", "partyLoot", "lootRecipient", "raid", "guild", "quest"]:
		p.erase(key)
	game.player = p
	p.items = []
	p.party = {"members":["루크", {"name":"실버스텔라"}, {"id":"lia","name":"리아"}]}
	p.npcBags = {"luke":{"gold":3100, "items":{"health":2, "broadsword":1}}}
	p.npcExperience = {"luke":1234}
	var catalog: Array = game.data.npcs.duplicate(true)
	var npc: Dictionary = game.social.person("luke")
	var carried: int = game.loot.inventory("luke").weight
	var sword: Dictionary = gear.items("luke").filter(func(i):return i.type == "broadsword")[0]
	s.check(game.loot.inventory("luke").weight == carried and game.loot.wallet("luke") == 3100
		and game.loot.inventory("luke").personal.health == 2, "upgrade private counts without duplicating gold or weight")
	s.check(gear.move("luke", sword, Vector2i(6, 6)) and not gear.move("lia", sword, Vector2i(5, 5))
		and not game.equip(sword), "bag movement validates instance owner")
	s.check(gear.equip("luke", sword) and gear.equipped("luke","left").type == "broadsword"
		and not gear.equip("luke",sword) and game.loot.inventory("luke").personal.footman_sword == 1,
		"swapping personal gear frees the same cell and rejects stale actions")
	s.check(game.social.person("luke").equipment.right == "buckler" and npc.equipment.left == "footman_sword",
		"preserve catalog loadout and shield")
	var actors := [{"id":"luke", "hp":1, "name":"루크", "combat":game.npc_stats(npc)}]
	var trip: Dictionary = game.loot.begin("초원", actors)
	game.loot.choose("luke")
	game.loot.collect(trip,"wolf_skin",actors)
	game.loot.finish(trip,false)
	var shared: Dictionary = gear.at("luke", Vector2i(7,7))
	s.check(shared.get("shared",false) and not gear.equip("luke", shared)
		and not gear.can_move("luke", gear.at("luke",Vector2i.ZERO), Vector2i(7,7)), "shared stacks stay separate")
	game.add_item("poleaxe")
	s.check(not gear.wear_from_player("luke",p.items[0]) and game.quantity("poleaxe") == 1,
		"companion must meet requirements")
	game.add_item("footman_longsword")
	var loan: Dictionary = p.items.back()
	loan.durability = 22
	s.check(gear.wear_from_player("luke",loan) and game.quantity("footman_longsword") == 0
		and gear.equipped("luke","right").is_empty() and game.loot.inventory("luke").personal.buckler == 1,
		"lending a two-handed weapon displaces both hands")
	game.add_item("silver_ring")
	p.items.back().options = [{"id":"str","value":3}]
	s.check(gear.wear_from_player("luke",p.items.back()) and game.npc_stats(game.social.person("luke")).capacityKg == 118,
		"equipped option affects only the wearer")
	s.check(game.save_slot(1) == OK and game.load_slot(1), "new gear save with pending loot")
	p = game.player
	s.check(gear.equipped("luke","left").get("durability") == 22 and game.loot.inventory("luke").common.wolf_skin == 1
		and game.loot.wallet("luke") == 3100 and p.npcExperience.luke == 1234,
		"condition, purse, XP and settlement survive reload")
	s.check(not game.social.dismiss(0,p.party.members[0],true) and game.loot.settle(game.loot.pending()[0]).error == ""
		and game.loot.wallet("luke") > 3100, "settlement still pays bag with inventory instances")
	var before: Array = p.items.duplicate()
	for i in 63:
		game.add_item("silver_ring")
	s.check(not game.social.dismiss(0,p.party.members[0],true) and game.social.joined("luke")
		and gear.has_loans("luke") and p.items.size()==64, "full leader bag blocks return atomically")
	p.items = before
	s.check(game.social.dismiss(0,p.party.members[0],true) and not gear.has_loans("luke")
		and game.quantity("footman_longsword")==1 and game.quantity("silver_ring")==1,
		"dismissal returns all leader gear exactly once")
	s.check(p.items.any(func(i):return i.get("durability") == 22 and not i.has("leaderGear"))
		and p.items.any(func(i):return i.get("options",[]) == [{"id":"str","value":3}]), "returns preserve item data")
	p.party.members.append("루크")
	s.check(gear.equipped("luke","left").is_empty() and game.loot.inventory("luke").personal.broadsword == 1
		and game.data.npcs == catalog, "no starter gear respawn or catalog mutation on rejoin")
	var bow: Dictionary = gear.equipped("silverstella", "left")
	s.check(gear.unequip("silverstella",bow) and gear.equipped("silverstella","right").is_empty(),
		"archer keeps bow and arrow when unequipping")
	var archer_bow: Dictionary = gear.items("silverstella").filter(func(i):return i.type=="hunting_bow")[0]
	gear.equip("silverstella",archer_bow)
	for i in 3:
		game.add_item("arrow")
	s.check(gear.wear_from_player("silverstella",p.items.back()) and game.quantity("arrow")==2
		and gear.unequip("silverstella", gear.equipped("silverstella","left")) and game.quantity("arrow")==3,
		"loan exactly one arrow and restack it on bow removal")
	var damaged := p.duplicate(true)
	damaged.npcBags.luke.items.append(damaged.npcBags.luke.items.front().duplicate(true))
	s.check(not game.loot.prepare(damaged, {}), "reject duplicate slots")
	_legacy_meters(s)
	game.player = original
	game.save_path = path
	game.log_entries.assign(journal)
	s.root.get_node("Toast").hide()


# Legacy saves stored injuries on the member row instead of in npcResources.
func _legacy_meters(s: SceneTree) -> void:
	var game: Node = s.game
	var p: Dictionary = game.player
	p.city = 1
	p.adventurerRank = "S"
	p.items.clear()
	p.npcBags.clear()
	p.erase("npcResources")
	p.party = {"members":[{"id":"luke", "name":"루크", "hp":0, "sp":3.5, "mp":2},
		{"name":"실버스텔라", "hp":3, "sp":2.25, "mp":1}]}
	p.npcAffinity["silverstella"] = {"score":50, "lastTalkDay":0}
	var active: float = game.group_discovery()
	p.party.members[1].hp = 0
	s.check(game.group_discovery() == game.luck_stats().discovery and active >= game.group_discovery(),
		"legacy knockout excludes the archer from discovery")
	p.party.members[1].hp = 3
	game.add_item("footman_longsword")
	s.check(game.gear.wear_from_player("luke",p.items.back())
		and p.npcResources.luke == {"hp":0, "sp":3.5, "mp":2}, "gear cannot revive a legacy companion")
	var entry: Dictionary = p.party.members[1]
	s.check(game.social.dismiss(1, entry, true) and game.save_slot(1) == OK and game.load_slot(1)
		and game.social.recruit(game.social.person("silverstella")), "rejoin after saving while apart")
	p = game.player
	s.check(p.npcResources.silverstella == {"hp":3,"sp":2.25,"mp":1}
		and not game.social.dismiss(1,entry,true), "retain wounds and reject stale dismissal")
	s.check(game.rest(1) and game.social.dismiss(0,p.party.members[0],true)
		and p.npcResources.luke.hp > 0 and p.npcResources.luke.sp > 3.5, "inn recovery supersedes legacy wounds")
