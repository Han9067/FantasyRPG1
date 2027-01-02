extends RefCounted


func run(suite: SceneTree) -> void:
	var game: Node = suite.game
	var saved: Dictionary = game.data.templates.sword.duplicate(true)
	saved.city = 7
	saved.gold = 30
	saved.activeSkills = ["heal", "hemostasis", "holy_heal"]
	saved.activeProgress = {"hemostasis":{"level":2, "xp":9}, "holy_heal":{"level":2, "xp":3}}
	saved.skillCooldowns = {"hemostasis":4.25, "holy_heal":1.5}
	saved.quickSlots[1] = "skill:hemostasis"
	saved.items = [{"type":"book_hemostasis", "quantity":2, "x":0, "y":0}, {"type":"health", "x":1, "y":1}]
	saved.npcBags = {"luke":{"gold":100, "items":{"book_healing_spring":1}},
		"lia":{"gold":200, "items":[{"type":"book_divine_ward", "quantity":1, "x":0, "y":0}]}}
	saved.partyLoot = [{"region":"셀덴 초원",
		"members":[{"id":"player", "name":"A", "rank":"G", "rate":90}, {"id":"luke", "name":"루크", "rank":"G", "rate":10}],
		"bags":{"player":{"book_mass_heal":1, "health":2}, "luke":{"book_divine_blessing":1}},
		"cells":{Vector2i(0, 3):{"shared":true, "type":"book_mass_heal", "quantity":1},
			Vector2i(0, 4):{"shared":true, "type":"health", "quantity":2}}}]
	saved.activities = [{"item":"book_holy_heal", "title":"구매"}]
	saved.marketStock = {"7":{"book_regeneration":3}}
	saved.marketImports = {"7":["book_divine_ward"]}
	saved.guild = {"boards":{"7":{"offers":[{"region_name":"셀덴 남쪽 숲"}]}}}
	var store = game.JourneyStore.new(game.save_path, game._prepare_journey)
	var raw: String = store._encode(1, {"player":saved, "journal":[]})
	var copy: Dictionary = store._decode(1, raw, false).get("player", {})
	suite.check(not copy.is_empty(), "0.1.120 personal and pending holy books load")
	if copy.is_empty():
		return
	suite.check(copy.gold == 68230 and copy.npcBags.luke.gold == 41900 and copy.npcBags.lia.gold == 24200
		and copy.items == [saved.items[1]] and copy.npcBags.lia.items.is_empty() and copy.npcBags.luke.items.is_empty(),
		"refund only owned copies, split the pending ledger once")
	var trip: Dictionary = copy.partyLoot.front()
	suite.check(trip.bags == {"player":{"health":2}, "luke":{}} and trip.cells.keys() == [Vector2i(0, 4)]
		and copy.activities[0].item == "" and copy.marketStock["7"].is_empty() and copy.marketImports["7"].is_empty(),
		"preserve other pending goods and clear obsolete shop and activity references")
	suite.check(trip.region == game.city(7).name + " 초원"
		and copy.guild.boards["7"].offers[0].region_name == game.city(7).name + " 남쪽 숲", "refresh old town labels")
	suite.check(copy.activeSkills == ["heal","holy_heal"] and copy.activeProgress == {"holy_heal":{"level":3,"xp":2}}
		and copy.quickSlots[1] == "skill:holy_heal" and copy.skillCooldowns == {"holy_heal":4.25},
		"combine 39 and 33 casts without resetting the longer cooldown")
	var again := copy.duplicate(true)
	suite.check(game._prepare_journey(again, []) and again == copy and saved.gold == 30, "one-time detached holy migration")
	var novice: Dictionary = game.data.templates.sword.duplicate(true)
	novice.city = 7
	novice.items = []
	novice.activeSkills = ["hemostasis"]
	novice.activeProgress = {"hemostasis":{"level":1,"xp":7}}
	novice.quickSlots[0] = "hemostasis"
	suite.check(game._prepare_journey(novice, []) and novice.activeSkills == ["holy_heal"]
		and novice.activeProgress == {"holy_heal":{"level":1,"xp":7}} and novice.quickSlots[0] == "skill:holy_heal",
		"players who learned Hemostasis alone retain progress and binding")
	var npc_save := {"randomNpcs":[{"skills":[{"id":"holy_heal", "level":1},{"id":"hemostasis", "level":5}]}]}
	game._migrate_weapon_skills(npc_save)
	suite.check(npc_save.randomNpcs[0].skills == [{"id":"holy_heal", "level":5}], "one NPC heal at the higher skill rank")
	var retired := saved.duplicate(true)
	retired.partyLoot[0].bags.player.erase("health")
	retired.partyLoot[0].cells.erase(Vector2i(0, 4))
	suite.check(game._prepare_journey(retired, []) and retired.partyLoot.is_empty(), "no empty settlements after refund")
	var mixed := novice.duplicate(true)
	mixed.items = [{"type":"book_holy_heal","count":2}, {"type":"book_regeneration"}, {"type":"book_heal","x":1,"y":1}]
	suite.check(game._prepare_journey(mixed, []) and mixed.gold == novice.gold + 32000
		and mixed.items == [{"type":"book_heal","x":1,"y":1}], "older count stacks and the unrelated Heal book")
	saved.partyLoot[0].bags.player.book_mass_heal = 2
	suite.check(not game._prepare_journey(saved, []), "unmatched ledger cells cannot create an extra refund")
