extends RefCounted


func run(s: SceneTree) -> void:
	var game: Node = s.game
	var growth: RefCounted = game.growth
	var original: Dictionary = game.player
	var path: String = game.save_path
	var journal: Array = game.log_entries.duplicate()
	var catalog: Array = game.data.npcs.duplicate(true)
	game.save_path = "user://party-growth-%d.cfg" % Time.get_ticks_usec()
	var p := original.duplicate(true)
	for key in ["raid", "partyLoot", "lootRecipient", "guild", "quest", "npcResources", "npcCities"]:
		p.erase(key)
	game.player = p
	var recruit: Dictionary = p.randomNpcs.filter(func(n): return game.npc_is_solo(n.id))[0]
	var id: String = recruit.id
	p.party = {"members":["루크", {"name":"리아", "hp":0, "sp":3.5, "mp":7}, {"id":id, "name":recruit.name}]}
	p.npcBags = {"luke":{"items":{"health":3}, "gold":4200}}
	p.npcExperience = {"luke":60000, "lia":1000000, id:1000000}
	p.experience = 1000
	p.adventurerRank = "S"
	var initial := p.duplicate(true)
	var base: Dictionary = growth.quote("luke", {})
	var gains := {"vit":1, "str":1}
	var draft: Dictionary = growth.quote("luke", gains)
	s.check(base.level == 73 and base.available == 2 and base.next_cost == 28850
		and draft.level == 75 and draft.spent == 58490 and draft.remaining == 1510
		and draft.available == 0 and draft.next_cost == 30450, "companion cost per successive level")
	s.check(draft.combat.hp == 92 and draft.combat.capacityKg == 116 and draft.attributes.vit == 23
		and draft.attributes.str == 21, "preview uses equipped NPC and its own attributes")
	draft.attributes.vit = 500
	for invalid in [{"vit":-1}, {"vit":0.9}, {"vit":true}, {"unknown":1}, {"vit":3}, {"str":9223372036854775807}]:
		s.check(growth.quote("luke", invalid).is_empty() and not growth.apply("luke", invalid, 73, 28850),
			"reject invalid or unaffordable distribution " + str(invalid))
	s.check(not growth.apply("luke", {}, 73, 0) and not growth.apply("luke", gains, 74, 58490)
		and not growth.apply("luke", gains, 73, 28850) and growth.quote("silverstella", {}).is_empty()
		and p == initial, "stale requests and detached previews have no side effects")
	s.check(growth.apply("luke", gains, 73, 58490) and not growth.apply("luke", gains, 73, 58490),
		"confirm once and recheck membership and cost")
	var luke: Dictionary = game.social.person("luke")
	s.check(luke.level == 75 and luke.attributes.vit == 23 and game.npc_stats(luke) == draft.combat
		and p.npcResources.luke.hp == 88 and p.npcExperience.luke == 1510 and p.experience == 1000
		and game.loot.wallet("luke") == 4200 and game.loot.inventory("luke").personal.health == 3,
		"legacy inventory and prior maximum preserved without a free heal")
	var all := {"vit":1, "end":1, "str":1, "agi":1, "for":1, "int":1, "cha":1, "luk":1}
	var mage: Dictionary = growth.quote("lia", all)
	s.check(growth.apply("lia", all, mage.base_level, mage.spent) and p.npcBags.lia.attributeGains == all
		and p.npcResources.lia == {"hp":0, "sp":3.5, "mp":7}, "all eight stats including charisma, no resurrection")
	p.npcResources[id] = {"hp":6, "sp":2.25, "mp":0}
	var cost: int = game.level_cost(recruit.level)
	p.npcExperience[id] = cost
	p.npcExperience.lia = mage.next_cost - 1
	s.check(not growth.ready_members().has("lia"), "after eight investments the original level no longer sets the threshold")
	p.npcExperience.lia += 1
	s.check(growth.ready_members().has(id) and growth.ready_members().has("lia"),
			"generated and knocked-out party members use the same cost test")
	s.check(growth.apply(id, {"cha":1}, recruit.level, cost) and game.social.person(id).attributes.cha == recruit.attributes.cha + 1
		and p.npcExperience[id] == 0 and p.npcResources[id].hp == 6 and p.npcResources[id].sp == 2.25
		and p.randomNpcs == initial.randomNpcs and game.data.npcs == catalog, "exact budget and isolated generated growth")
	s.check(game.save_slot(1) == OK and game.load_slot(1), "save and restore party growth")
	p = game.player
	s.check(not growth.ready_members().has(id) and not growth.ready_members().has("luke")
		and growth.ready_members().has("lia"), "derive growth notices from restored members and XP")
	s.check(game.social.person(id).level == recruit.level + 1 and game.social.person("lia").level == mage.level
		and game.social.person("luke").attributes.str == 21 and p.npcExperience.luke == 1510
		and p.npcResources.lia.hp == 0, "no duplicate gains or lost wounds after load")
	p.npcAffinity.luke = {"score":100, "lastTalkDay":-1}
	p.npcExperience.luke += 30450
	s.check(game.social.dismiss(0, p.party.members[0], true) and growth.quote("luke", {}).is_empty()
		and not growth.apply("luke", {"vit":1}, 75, 30450), "dismissed companion cannot be trained")
	s.check(game.social.recruit(luke) and growth.apply("luke", {"vit":1}, 75, 30450)
		and game.social.person("luke").attributes.vit == 24 and p.npcExperience.luke == 1510,
		"returning companion keeps progress by id even in a new slot")
	p.party.members[0] = {"id":"unknown", "name":"루크"}
	p.npcExperience.unknown = 1000000
	s.check(not growth.ready_members().has("unknown") and growth.quote("unknown", {}).is_empty(), "unresolved members never use leader or namesake attributes")
	_player(s, p)
	game.player = original
	game.save_path = path
	game.log_entries.assign(journal)
	s.root.get_node("Toast").hide()


func _player(s: SceneTree, p: Dictionary) -> void:
	var game: Node = s.game
	var xp: Dictionary = p.npcExperience.duplicate(true)
	p.attributes = {"vit":15, "end":5, "str":5, "agi":5, "for":5, "int":5, "cha":5, "luk":5}
	p.appearance.attributes = p.attributes
	p.satiety = 0
	p.experience = 1000
	var draft: Dictionary = game.growth.quote("player", {"vit":1})
	s.check(game.growth.apply("player", {"vit":1}, 1, 1000) and p.experience == 0 and game.level() == 2
		and p.appearance.attributes.vit == 16 and draft.combat == game.stats() and p.npcExperience == xp,
		"leader uses own experience, equipment and satiety")
	p.attributes.vit = 14
	p.experience = 2000
	draft = game.growth.quote("player", {"cha":2})
	s.check(draft.spent == 2000 and draft.level == 2 and draft.available == 0
		and game.advance_attribute("cha") and game.advance_attribute("cha")
		and game.level() == draft.level and p.experience == draft.remaining,
		"older journeys below 50 base points follow the existing level floor")
	# Award the unlock on a confirmed threshold crossing, including a multi-point investment.
	var toast := s.root.get_node("Toast")
	toast.hide()
	p.attributes["for"] = 23
	p.experience = 100000
	draft = game.growth.quote("player", {"for": 2})
	s.check(not toast.visible and not game.aura_unlocked() and game.aura_unlocked(draft.attributes),
		"preview does not unlock Aura")
	s.check(not game.growth.apply("player", {"for": 2}, draft.base_level, draft.spent - 1) and not toast.visible,
		"stale investment does not announce Aura")
	s.check(game.growth.apply("player", {"for": 2}, draft.base_level, draft.spent)
		and toast.visible and toast.caption.text == "오러 스킬이 해금되었습니다." and game.aura_unlocked(),
		"confirmed investment past 24 announces Aura")
	toast.hide()
	s.check(game.advance_attribute("for") and not toast.visible, "later investments do not repeat the Aura toast")
