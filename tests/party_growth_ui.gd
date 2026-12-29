extends RefCounted

var suite: SceneTree
var popup: PopupPanel
var info: Control


func _click(key: String) -> void:
	var button := popup.find_child(key, true, false) as Button
	suite.check(is_instance_valid(button) and not button.disabled, "growth action available " + key)
	if button:
		await suite.click_window(Vector2(popup.position) + button.get_global_rect().get_center())


func _open() -> void:
	suite.adventure._service_popup("character")
	await suite.process_frame
	await suite.process_frame
	popup = suite.adventure.personal_popup
	info = popup.find_child("CharacterInfo", true, false)


func run(s: SceneTree) -> void:
	suite = s
	var game: Node = s.game
	var original: Dictionary = game.player
	var p := original.duplicate(true)
	game.player = p
	p.party = {"members":["루크", "실버스텔라", "리아"]}
	p.npcExperience = {"luke":60000, "lia":1000000}
	p.npcBags = {}
	p.npcResources = {"luke":{"hp":21, "mp":4, "sp":7.5}}
	p.experience = game.level_cost()
	var slots: Array = p.quickSlots.duplicate()
	s.adventure.show_city()
	await s.process_frame
	await _open()
	s.check(info.selected_id == "player" and info.members.get_child_count() == 5, "four adventurers and party heading")
	await _click("CharacterMember_luke")
	await _click("Add_vit")
	await _click("Add_end")
	s.check(info.proposal.remaining == 1510 and info.proposal.combat.hp == 92 and info.proposal.combat.sp == 84
			and info.page.find_child("Add_cha", true, false).disabled and p.npcBags.is_empty(), "preview without spending or mutating an NPC")
	await _click("Remove_end")
	await _click("CharacterMember_lia")
	await _click("Add_cha")
	info.show_tab(2)
	await s.process_frame
	var names: Array = info.page.find_children("*", "Label", true, false).map(func(l): return l.text)
	s.check("회복" in names and "마법 화살" in names, "selected mage's own skill list")
	info._pick_slot("magic_arrow")
	s.check(p.quickSlots == slots and popup.find_children("*", "PopupPanel", true, false).is_empty(), "NPC skills cannot change leader slots")
	info.show_tab(0)
	await s.process_frame
	await _click("ResetSelection")
	s.check(info.proposal.spent == 0 and p.npcExperience.lia == 1000000, "reset only the selected adventurer")
	await _click("CharacterMember_luke")
	s.check(info.proposal.spent == 28850 and info.proposal.attributes.vit == 23, "restore a different member's draft")
	await _click("Add_cha")
	await _click("ConfirmInvestment")
	var luke: Dictionary = game.social.person("luke")
	s.check(luke.attributes.cha == 17 and luke.level == 75 and p.npcExperience.luke == 1510
			and p.npcResources.luke.hp == 21 and p.npcResources.luke.sp == 7.5
			and p.experience == game.level_cost() and info.page.find_child("ConfirmInvestment", true, false).disabled,
			"confirm charisma once, preserve a wound and isolate party experience")
	await _click("CharacterMember_player")
	await _click("Add_vit")
	popup.hide()
	await s.process_frame
	await s.process_frame
	await _open()
	s.check(info.selected_id == "player" and info.drafts.is_empty() and p.experience == game.level_cost(),
			"closing discards unconfirmed choices")
	await _click("CharacterMember_luke")
	s.check(info.profile.level == 75 and info.profile.current[0] == 21 and info.proposal.available == 0,
			"reopened profile shows actual level, resources and remaining budget")
	popup.hide()
	await s.process_frame
	await s.process_frame
	game.player = original
	s.adventure.show_city()
