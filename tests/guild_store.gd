extends SceneTree

var failures := 0
var game: Node
var ui: Control


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL ", message)
		failures += 1


func list_item(type: String, days: int) -> String:
	var p: Dictionary = game.player
	p.raidSerial += 1
	var id := "dk-%d" % p.raidSerial
	p.raidStock.append({"id":id, "type":type, "city":int(p.city), "expires":int(p.elapsedDays) + days, "price":int(game.data.items[type].price)})
	return id


func press(button: Button) -> void:
	button.pressed.emit()
	for i in 3:
		await process_frame


func run() -> void:
	game = root.get_node("Game")
	game.save_path = "user://guild-store-%d.cfg" % Time.get_ticks_usec()
	ui = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	var store = load("res://scripts/guild_store.gd")
	var stats := {"vit":10, "str":10, "agi":10, "end":10, "for":10, "int":5, "cha":12, "luk":5}
	game.start({"name":"레온", "age":20, "gender":0, "skin":1, "eye":1, "armor":"Shirt", "hair":1, "color":0,
			"attributes":stats, "weapon":ui.sheet.weapons.TrainingSword}, 1, 3907)
	var p: Dictionary = game.player
	p.adventurerRank = "C"
	p.party = {"members":["루크"]}
	p.raidSerial = 0
	p.raidStock = []
	var sword := "death_knight_longsword"
	var armor := "death_knight_armor"
	var first := list_item(sword, 60)
	var second := list_item(sword, 3)
	var quoted: int = game.data.items[sword].price
	p.gold = quoted - 1
	var count: int = p.items.size()
	check(not store.purchase(first, "player").is_empty() and p.gold == quoted - 1 and p.items.size() == count, "insufficient funds")
	p.gold += 1
	check(not store.purchase(first, "lia").is_empty(), "cannot buy for non-member")
	p.city = 2
	check(not store.purchase(first, "player").is_empty(), "wrong guild")
	p.city = 1
	var kept: Array = p.items
	p.items = []
	for i in 64:
		p.items.append({"type":"apple", "quantity":1, "x":i % 8, "y":i >> 3})
	check(not store.purchase(first, "player").is_empty(), "full bag")
	p.items = [{"type":"iron_ore", "quantity":999, "x":0, "y":0}]
	check(not store.purchase(first, "player").is_empty(), "overweight")
	p.items = kept
	check(p.gold == quoted and game.raid.stock().size() == 2, "rejections leave offers and balance intact")

	game.gear.items("luke")
	p.npcBags.luke.gold = quoted
	ui.show_city("guild")
	await process_frame
	var guild: PopupPanel = ui._top_modal()
	var action: Button = guild.find_children("*", "Button", true, false).filter(func(b): return b.text == "거래").front()
	check(not action.disabled, "guild has goods")
	await press(action)
	var shop: PopupPanel = ui._top_modal()
	check(shop.get_meta("section") == "guild_store" and shop.size == Vector2i(1410, 945), "existing shop dimensions")
	await press(shop.find_child("Offer1", true, false))
	var selected: String = shop.get_meta("listing")
	check(selected == second and shop.find_children("*", "Label", true, false).any(func(l): return l.text == "3일"), "distinct expiry on identical items")
	await press(shop.find_child("TradeMember", true, false))
	await press(shop.find_child("TradeMember_luke", true, false))
	check(shop.get_meta("inventory_owner") == "luke" and shop.get_meta("listing") == selected, "switch buyer without losing selection")
	await press(shop.find_child("GuildBuy", true, false))
	check(game.loot.wallet("luke") == 0 and p.gold == quoted and game.loot.inventory("luke").personal.get(sword) == 1, "companion pays and owns purchase")
	check(not store.purchase(selected, "player").is_empty() and game.raid.stock().size() == 1, "same SKU cannot redeem stale listing")
	await press(shop.find_child("TradeMember", true, false))
	await press(shop.find_child("TradeMember_player", true, false))
	await press(shop.find_child("GuildBuy", true, false))
	check(p.gold == 0 and p.items.back().type == sword and p.items.back().durability == game.data.items[sword].maxDurability, "full durability, player purchase")
	check(game.raid.stock().is_empty() and ui._top_modal() == guild, "close sold-out store")
	check(guild.find_children("*", "Button", true, false).back().disabled, "sold out")
	check(game.save_slot(1) == OK and game.load_slot(1), "purchase save round trip")
	p = game.player
	check(game.raid.stock().is_empty() and p.gold == 0 and game.loot.inventory("luke").personal.get(sword) == 1 and game.quantity(sword) == 1, "both purchases survive reload")
	var more := []
	for i in 17:
		more.append(list_item(armor, 30))
	ui._refresh_service(guild)
	await press(guild.find_children("*", "Button", true, false).back())
	shop = ui._top_modal()
	await press(shop.find_children("*", "Button", true, false).filter(func(b): return b.text == ">").front())
	check(shop.get_meta("listing") == more[16], "reachable 17th sale")
	p.elapsedDays += 30
	p.gold = 1000000
	check(not store.purchase(more[16], "player").is_empty() and p.gold == 1000000, "expiry rechecked during purchase")
	print("Guild store tests, failures = ", failures)
	quit(1 if failures else 0)
