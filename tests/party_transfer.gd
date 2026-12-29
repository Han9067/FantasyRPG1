extends RefCounted

var suite: SceneTree
var game: Node
var ui: Control
var gear: RefCounted


func run(s: SceneTree) -> void:
	suite = s
	game = s.game
	ui = s.adventure
	gear = game.gear
	var old: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	var path: String = game.save_path
	game.save_path = "user://transfer-%d.cfg" % Time.get_ticks_usec()
	game.player = old.duplicate(true)
	for key in ["npcBags", "npcResources", "partyLoot", "lootRecipient", "raid"]:
		game.player.erase(key)
	game.player.party = {"members":["루크", {"name":"실버스텔라"}, {"id":"lia","name":"리아"}]}
	game.player.items = []
	game.player.npcBags = {"luke":{"gold":3100, "items":{"health":2}}}
	_round_trip()
	await _dialog()
	_limits()
	game.player = old
	game.save_path = path
	game.log_entries.assign(journal)
	ui.show_city()


func _round_trip() -> void:
	var p: Dictionary = game.player
	var initial: Dictionary = p.npcAffinity.duplicate(true)
	var gold: int = p.gold
	for i in 6:
		game.add_item("apple")
	var apples: Dictionary = p.items[0]
	apples.importPurchases = {"1":4, "2":2}
	suite.check(not gear.transfer("player", "player", apples, 2) and not gear.transfer("player", "invalid", apples, 2)
		and not gear.transfer("player", "luke", apples.duplicate(true), 1)
		and not gear.transfer("player", "luke", apples, 7) and not gear.transfer("player", "luke", apples, 0),
		"reject forged, excessive and invalid transfers")
	suite.check(gear.transfer("player", "luke", apples, 5) and apples.quantity == 1
		and apples.importPurchases == {"2":1}, "split purchase lots")
	var sent: Dictionary = gear.at("luke", Vector2i(1, 0))
	suite.check(gear.transfer("luke", "lia", sent, 5) and not gear.transfer("luke", "lia", sent, 1),
		"companion to companion only once")
	suite.check(game.save_slot(1) == OK and game.load_slot(1), "reload after NPC transfer")
	p = game.player
	var received: Dictionary = gear.at("lia", Vector2i.ZERO)
	suite.check(received.get("importPurchases") == {"1":4, "2":1}
		and gear.transfer("lia", "player", received, 5) and game.quantity("apple", 1) == 2
		and game.quantity("apple", 2) == 4 and game.quantity("apple") == 6 and p.items.size() == 1,
		"return and merge retain guild purchase city exclusions")
	suite.check(p.gold == gold and game.loot.wallet("luke") == 3100 and p.npcAffinity == initial,
		"private transfer does not pay or gift")
	p.items.clear()


func _dialog() -> void:
	for i in 12:
		game.add_item("health")
	game.add_item("return_scroll")
	ui.show_city("inventory")
	await suite.process_frame
	var popup: PopupPanel = ui.personal_popup
	var grid: Control = popup.find_child("InventoryBag", true, false)
	ui._item_menu(game.bag_item_at(Vector2i.ZERO), grid)
	var buttons := popup.get_node("ItemActions").find_children("*", "Button", true, false)
	suite.check(buttons.map(func(b): return b.text) == ["사용하기", "퀵슬롯", "전달하기", "버리기", "그만두기"],
		"transfer in the normal action list")
	for b: Button in buttons:
		suite.check(b.get_theme_stylebox("normal") == buttons[0].get_theme_stylebox("normal")
			and b.get_theme_color("font_color") == buttons[0].get_theme_color("font_color"), "uniform item menu")
	buttons[2].pressed.emit()
	await suite.process_frame
	await suite.process_frame
	var dialog: PopupPanel = ui._top_modal()
	var confirm := dialog.find_child("ConfirmTransfer", true, false) as Button
	var slider := dialog.find_child("TransferQuantity", true, false) as HSlider
	suite.check(dialog.get_meta("section") == "transfer_item" and dialog.get_meta("scrim").color.a == 0.75
		and not dialog.find_child("TransferTo_player", true, false) and confirm.disabled, "choose other members only")
	dialog.find_child("TransferTo_luke", true, false).pressed.emit()
	slider.value = 5
	var notice := suite.root.get_node("Toast")
	notice.hide()
	confirm.pressed.emit()
	confirm.pressed.emit()
	await suite.process_frame
	await suite.process_frame
	suite.check(game.quantity("health") == 7 and game.loot.inventory("luke").personal.health == 7
		and ui._top_modal() == popup and not notice.visible and popup.get_meta("inventory_owner") == "player",
		"commit once and return silently to the same inventory")
	grid = popup.find_child("InventoryBag", true, false)
	ui._item_menu(game.bag_item_at(Vector2i(1, 0)), grid)
	popup.get_node("ItemActions").find_children("*", "Button", true, false)[1].pressed.emit()
	await suite.process_frame
	await suite.process_frame
	dialog = ui._top_modal()
	suite.check(not dialog.find_child("TransferQuantity", true, false), "one unit needs no slider")
	dialog.hide()
	await suite.process_frame
	suite.check(game.quantity("return_scroll") == 1, "cancel without transfer")
	popup.hide()
	await suite.process_frame


func _limits() -> void:
	var p: Dictionary = game.player
	var potion: Dictionary = game.bag_item_at(Vector2i.ZERO)
	var limit: Dictionary = gear.transfer_limit("luke", potion)
	var arrow: Dictionary = game._new_item("arrow")
	arrow.merge({"x":1, "y":0})
	arrow.quantity = limit.capacity - limit.weight - 6
	gear.items("luke").append(arrow)
	suite.check(gear.transfer_limit("luke", potion).maximum == 3 and not gear.transfer("player", "luke", potion, 4)
		and potion.quantity == 7 and gear.transfer("player", "luke", potion, 3)
		and gear.transfer_limit("luke", potion).maximum == 0, "exact tenths and overweight rejection")
	suite.check(not gear.transfer("luke", "player", gear.equipped("luke", "left"), 1), "protect worn equipment")
	p.npcBags.lia.items.clear()
	var occupied: Array = gear.items("lia")
	for i in 63:
		occupied.append({"type":"arrow", "quantity":1, "x":i % 8, "y":i >> 3})
	p.partyLoot = [{"bags":{"lia":{"health":1}, "player":{}}, "cells":{}, "returned":true}]
	suite.check(not gear.transfer("player", "lia", potion, 1)
		and not gear.transfer("lia", "player", gear.at("lia", Vector2i(7, 7)), 1), "reserve shared cells")
	occupied[0].type = "health"
	suite.check(gear.transfer("player", "lia", potion, 2) and occupied[0].quantity == 3
		and p.partyLoot[0].bags.lia.health == 1 and occupied.size() == 63, "fill private stack in full bag")
	occupied[1].type = "broadsword"
	suite.check(not gear.can_transfer("lia", occupied[1]), "exclude private equipment")
	p.party.members.pop_back()
	suite.check(not gear.transfer("player", "lia", potion, 1) and not gear.transfer("lia", "player", occupied[0], 1),
		"recheck membership at confirmation")
