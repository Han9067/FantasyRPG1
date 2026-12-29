extends RefCounted

var suite: SceneTree


func _press(parent: Node, key: String) -> void:
	var button := parent.find_child(key, true, false) as Button
	suite.check(button != null and not button.disabled, "inventory button " + key)
	if button:
		button.pressed.emit()
	await suite.process_frame
	await suite.process_frame


func _slot_action(popup: PopupPanel, grid: String, cell: Vector2i, action: String) -> void:
	var slots: Control = popup.find_child(grid, true, false)
	slots.item_selected.emit(slots._item_at(cell))
	await suite.process_frame
	await suite.process_frame
	var menu := popup.get_node_or_null("ItemActions")
	if menu:
		for button: Button in menu.find_children("*", "Button", true, false):
			if button.text == action:
				await _press(menu, button.name)
				return
	suite.check(false, "inventory slot action " + action)


func run(s: SceneTree) -> void:
	suite = s
	var game: Node = s.game
	var ui: Control = s.adventure
	var old: Dictionary = game.player
	game.player = old.duplicate(true)
	var journal: Array = game.log_entries.duplicate()
	for key in ["npcResources", "npcBags", "partyLoot", "raid"]:
		game.player.erase(key)
	game.player.party = {"members":["루크", "실버스텔라", "리아"]}
	game.player.items.clear()
	game.add_item("broadsword")
	ui.show_city("inventory")
	await s.process_frame
	var popup: PopupPanel = ui.personal_popup
	var members := popup.find_child("InventoryMembers", true, false)
	s.check(members.get_child_count() == 4 and popup.get_meta("inventory_owner") == "player",
			"one inventory selector per human, player selected first")
	var gear: Control = popup.find_child("InventoryGear", true, false)
	s.check(gear.get_parent().get_child_count() == 1 and gear.size == Vector2(231, 231), "empty space below equipment")
	await _press(popup, "InventoryMember_silverstella")
	gear = popup.find_child("InventoryGear", true, false)
	s.check(gear.holder == "silverstella" and gear._item_at(Vector2i.ZERO).type == "hunting_bow",
			"equipment grid follows selected archer")
	s.check(popup.find_children("*", "Label", true, false).any(func(l): return l.text == "소지금 : 30000"),
			"selected companion purse")
	await _press(popup, "InventoryMember_player")
	await _slot_action(popup, "InventoryBag", Vector2i.ZERO, "동료 착용")
	var picker: PopupPanel = ui._top_modal()
	s.check(picker.get_meta("section") == "equip_companion" and popup.get_meta("scrim").color.a == 0.75,
			"pick equipment recipient with dim")
	await _press(picker, "EquipOn_luke")
	var bag: Control = popup.find_child("InventoryBag", true, false)
	gear = popup.find_child("InventoryGear", true, false)
	s.check(bag.holder == "luke" and gear._item_at(Vector2i.ZERO).get("leaderGear", false)
			and bag._item_at(Vector2i.ZERO).type == "footman_sword", "new equipment and original weapon stay distinct")
	var payload := {"holder":"luke", "bag_item":bag._item_at(Vector2i.ZERO)}
	bag._drop_data(Vector2(80, 2), payload)
	await _slot_action(popup, "InventoryBag", Vector2i(1, 0), "착용하기")
	s.check(game.quantity("broadsword") == 1 and game.social.person("luke").equipment.left == "footman_sword",
			"replacing a loan returns it to the leader")
	await _slot_action(popup, "InventoryGear", Vector2i.ZERO, "착용 해제")
	s.check(popup.get_meta("inventory_owner") == "luke" and game.gear.equipped("luke", "left").is_empty(),
			"selection survives equipment changes")
	ui._service_popup("character")
	ui._service_popup("inventory")
	await s.process_frame
	s.check(popup.get_meta("inventory_owner") == "player", "reopening inventory resets selection")
	popup.hide()
	await s.process_frame
	await s.process_frame
	game.player = old
	game.log_entries.assign(journal)
	s.root.get_node("Toast").hide()
