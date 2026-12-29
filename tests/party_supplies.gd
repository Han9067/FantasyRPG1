extends RefCounted

const Bag := preload("res://scripts/bag_grid.gd")


func run(s: SceneTree) -> void:
	var g: Node = s.game
	var old: Dictionary = g.player
	var journal: Array = g.log_entries.duplicate()
	var path: String = g.save_path
	g.player = old.duplicate(true)
	var p: Dictionary = g.player
	for key in ["npcResources", "npcExperience", "partyLoot", "lootRecipient", "raid", "potionCooldowns"]:
		p.erase(key)
	p.party = {"members":["루크", "실버스텔라", "리아"]}
	p.companions = []
	p.npcCompanions = {}
	p.npcBags = {"luke":{"gold":2500, "items":{"health":2, "health_lesser":1}},
			"lia":{"gold":200, "items":{"magic":2}}, "silverstella":{"gold":0, "items":{}}}
	p.city = 1
	p.cityReputation["1"] = 7800
	var coins: int = p.gold
	var pack: Array = p.items.duplicate(true)
	s.check(g.Potions.counts("luke").hp == 3, "legacy private stacks count all tiers")
	await _menus(s)
	s.check(g.loot.wallet("luke") == 2400 and g.Potions.counts("luke").hp == 4, "personal purchase from selected purse")
	# A 0.1.68 save could explicitly disable both kinds of automatic recovery.
	p.npcBags.luke.autoPotions = {"hp":false}
	p.npcBags.lia.autoPotions = {"mp":false}
	g.save_path = "user://supplies-%d.cfg" % Time.get_ticks_usec()
	s.check(g.save_slot(1) == OK and g.load_slot(1), "reload personal supplies")
	s.check(not g.player.npcBags.luke.has("autoPotions") and not g.player.npcBags.lia.has("autoPotions"),
			"discard old opt-outs for both HP and MP")
	s.check(g.Potions.counts("luke").hp == 4 and g.loot.wallet("luke") == 2400 and g.Potions.counts("lia").mp == 2,
			"retiring switches preserves private inventory and money")
	_trade(s)
	_combat(s)
	s.check(g.player.gold == coins and g.player.items == pack, "companion actions leave leader inventory intact")
	g.player = old
	g.log_entries.assign(journal)
	g.save_path = path
	s.adventure.show_city()
	s.root.get_node("Toast").hide()


func _menus(s: SceneTree) -> void:
	var ui: Control = s.adventure
	ui.show_city("inventory")
	await s.process_frame
	var popup: PopupPanel = ui.personal_popup
	s.check(not popup.find_child("AutoPotion_hp", true, false), "player retains manual slots")
	popup.find_child("InventoryMember_luke", true, false).pressed.emit()
	await s.process_frame
	await s.process_frame
	var gear: Control = popup.find_child("InventoryGear", true, false)
	s.check(gear.holder == "luke" and gear.get_parent().get_child_count() == 1,
			"companion equipment has no potion controls underneath")
	popup.hide()
	await s.process_frame
	ui._open_shop("merchant")
	await s.process_frame
	popup = ui._top_modal()
	popup.find_child("TradeMember", true, false).pressed.emit()
	await s.process_frame
	popup.get_node("TradeMembers").find_child("TradeMember_luke", true, false).pressed.emit()
	await s.process_frame
	await s.process_frame
	s.check(popup.get_meta("inventory_owner") == "luke" and popup.size.y == 945, "shop selects companion")
	for grid: Control in popup.find_children("*", "Control", true, false):
		if grid.get_script() == Bag and grid.layout == Bag.Layout.STOCK:
			grid.item_selected.emit({"type":"health"})
			break
	await s.process_frame
	await s.process_frame
	popup.get_node("ItemActions").find_children("*", "Button", true, false)[0].pressed.emit()
	await s.process_frame
	await s.process_frame
	popup.hide()
	await s.process_frame
	ui.show_city()
	await s.process_frame


func _trade(s: SceneTree) -> void:
	var g: Node = s.game
	var item: Dictionary = g.gear.at("luke", Vector2i.ZERO)
	s.check(not g.gear.trade("luke", "market", item, false) and not g.gear.trade("lia", "merchant", item, false)
			and not g.gear.trade("luke", "merchant", item.duplicate(), false), "no stale, foreign or market trade")
	s.check(not g.gear.trade("silverstella", "merchant", {"type":"health"}, true), "personal funds only")
	var bag: Dictionary = g.player.npcBags.silverstella
	bag.gold = 1000
	var original: Array = bag.items
	bag.items = original.duplicate(true)
	for i in g.gear.CELLS:
		bag.items.append({"type":"magic", "quantity":1, "x":i % g.gear.SIDE, "y":floori(float(i) / g.gear.SIDE)})
	s.check(not g.gear.trade("silverstella", "merchant", {"type":"health"}, true) and bag.gold == 1000, "full bag")
	bag.items = original.duplicate(true)
	bag.items.append({"type":"health", "quantity":10000, "x":0, "y":0})
	s.check(not g.gear.trade("silverstella", "merchant", {"type":"health"}, true) and bag.gold == 1000, "overweight")
	bag.items = original
	for key in ["shared", "slot", "leaderGear"]:
		item[key] = true
		s.check(not g.gear.trade("luke", "merchant", item, false), "protected " + key)
		item.erase(key)
	var mana: Dictionary = g.gear.at("lia", Vector2i.ZERO)
	var income: int = g.sale_price("merchant", mana)
	s.check(g.gear.trade("lia", "merchant", mana, false) and g.loot.wallet("lia") == 200 + income
			and not g.gear.trade("lia", "merchant", mana, false), "private stack sells exactly once")
	s.check(g.gear.trade("lia", "merchant", {"type":"magic"}, true), "restock caster")


func _combat(s: SceneTree) -> void:
	var g: Node = s.game
	var f: Control = load("res://tests/party_care.gd").new()._enter(s)
	f.clock = 10.0
	var a: Dictionary = f.party.member("luke")
	a.hp = 44
	a.last_combat = -INF
	g.Potions.try_drink(f, a, "hp")
	s.check(a.hp == 44, "idle companion saves HP potions")
	a.last_combat = f.clock
	a.stun_until = f.clock + 0.5
	g.Potions.try_drink(f, a, "hp")
	s.check(a.hp == 44 and a.potion_counts.hp == 4, "stunned companions cannot drink")
	f.clock += 0.6
	g.Potions.try_drink(f, a, "hp")
	s.check(a.hp == 64 and a.potion_counts.hp == 3, "50 percent uses smallest sufficient dose")
	a.hp = 24
	a.at = f.position_on_map + Vector2(36, 0)
	g.player.potionSlots = {"F1":"health"}
	g.player.items.append({"type":"health", "quantity":1})
	var supply: int = g.quantity("health")
	s.check(not f.Care.give(f, "F1", a) and g.quantity("health") == supply, "no delivery during NPC cooldown")
	g.player.items.pop_back()
	f.clock += 2.99
	g.Potions.try_drink(f, a, "hp")
	s.check(a.hp == 24, "no second dose within three seconds")
	f.clock += 0.01
	g.Potions.try_drink(f, a, "hp")
	s.check(a.hp == 24 + g.data.items.health_lesser.amount and g.Potions.counts("luke").hp == 2, "higher dose after cooldown")
	var mage: Dictionary = f.party.member("lia")
	g.loot.choose("lia")
	s.check(g.loot.collect(f.trip, "magic", f.party.actors) == "lia" and g.Potions.counts("lia").mp == 1,
			"unsettled loot is not a personal supply")
	mage.mp = 40
	g.Potions.try_drink(f, mage, "mp")
	s.check(mage.mp == 40, "no MP spent without an attack")
	var enemy: Dictionary = f._spawn("orc", Vector2(1344, 896))
	f.enemies.append(enemy)
	f._engage(enemy)
	f.party.orders.contact(f, enemy, f.party.orders.epoch)
	mage.at = enemy.at + Vector2(-270, 40)
	mage.focus = enemy
	mage.next_attack = 0.0
	mage.shooter.advance(f, mage, 1.0 / 60)
	s.check(mage.mp == 60 and mage.potion_counts.mp == 0 and g.Potions.counts("lia").mp == 0, "last MP potion removed")
	s.check(f.trip.bags.lia.magic == 1, "shared MP potion stays in the settlement")
	f.clock += 4
	a.last_combat = f.clock
	a.hp = 0
	g.Potions.try_drink(f, a, "hp")
	s.check(a.hp == 0 and a.potion_counts.hp == 2, "no automatic revival")
	f.free()
