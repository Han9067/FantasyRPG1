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


func _check_profile(style: String, weapon: String) -> void:
	var band: Node = info.page.find_child("CombatProfile", true, false)
	suite.check(band != null and band.find_children("*", "Label", true, false).map(
		func(label): return label.text) == ["전투 성향", style, "선호하는 무기", weapon], "selected adventurer combat preferences")


func run(s: SceneTree) -> void:
	suite = s
	var game: Node = s.game
	var original: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	var p := original.duplicate(true)
	game.player = p
	# Style and preferred weapon have independent activity totals.
	p.combatStyle = "melee"
	p.preferredWeapon = "bow"
	p.party = {"members":["루크", "실버스텔라", "리아"]}
	p.npcExperience = {"luke":60000, "lia":1000000}
	p.npcBags = {}
	p.npcResources = {"luke":{"hp":21, "mp":4, "sp":7.5}}
	p.experience = game.level_cost()
	var slots: Array = p.quickSlots.duplicate()
	s.adventure.show_city()
	await s.process_frame
	await _open()
	_check_profile("근접 무기", "활")
	s.check(info.selected_id == "player" and info.members.get_child_count() == 5, "four adventurers and party heading")
	var menu: TextureRect = s.adventure.personal_notices.character
	s.check(menu.visible and info.growth_dots.player.visible and info.growth_dots.luke.visible
			and info.growth_dots.lia.visible and not info.growth_dots.silverstella.visible,
			"only eligible cards flagged at popup open")
	for dot: TextureRect in info.growth_dots.values():
		s.check(dot.size == Vector2(18, 18) and dot.mouse_filter == Control.MOUSE_FILTER_IGNORE
				and dot.get_parent().get_global_rect().encloses(dot.get_global_rect()), "native dots fit inside cards")
	await suite.click_window(Vector2(popup.position) + info.growth_dots.luke.get_global_rect().get_center())
	s.check(info.selected_id == "luke", "growth notice does not intercept a card click")
	_check_profile("근접 무기", "검/방패")
	await _click("Add_vit")
	await _click("Add_end")
	s.check(info.proposal.remaining == 1510 and info.proposal.combat.hp == 92 and info.proposal.combat.sp == 84
			and info.page.find_child("Add_cha", true, false).disabled and p.npcBags.is_empty(), "preview without spending or mutating an NPC")
	s.check(info.growth_dots.luke.visible, "a fully allocated preview is still unspent")
	await _click("Remove_end")
	await _click("CharacterMember_lia")
	_check_profile("마법 공격", "지팡이")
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
	s.check(not info.growth_dots.luke.visible and info.growth_dots.lia.visible and menu.visible
			and "루크" not in menu.get_parent().tooltip_text and "리아" in menu.get_parent().tooltip_text,
			"confirming one member keeps the other notices and names")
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
	await _npc_only(s, p)
	game.player = original
	game.log_entries.assign(journal)
	s.adventure.show_city()


func _npc_only(s: SceneTree, p: Dictionary) -> void:
	var game: Node = s.game
	p.experience = 0
	p.npcExperience.lia = 0
	var cost: int = game.level_cost(75)
	p.npcExperience.luke = cost - 1
	s.adventure.show_city()
	var menu: TextureRect = s.adventure.personal_notices.character
	s.check(not menu.visible and not game.has_personal_notice("character"), "companion one XP short")
	p.npcExperience.luke = cost
	game.gain_experience(0)
	s.check(menu.visible and game.has_personal_notice("character"), "companion alone qualifies at exact cost")
	p.adventurerRank = "S"
	p.npcAffinity.luke = {"score":100, "lastTalkDay":-1}
	var luke: Dictionary = game.social.person("luke")
	s.check(game.social.dismiss(0, p.party.members[0], true) and not menu.visible,
			"a former party member's XP is no longer flagged")
	s.check(game.social.recruit(luke) and menu.visible, "recruiting restores eligibility in the new slot")
	p.npcExperience.luke -= game.kill_xp("goblin")
	s.adventure._enter_field(game.data.regions[0])
	await s.process_frame
	menu = s.adventure.personal_notices.character
	s.check(not menu.visible, "no stale notice on field entry")
	game.defeat("goblin", "", -1, "", "", s.adventure.field.party.actors)
	s.check(menu.visible and game.growth.ready_members().keys() == ["luke"], "party kill sets NPC-only field dot")
	await _open()
	await _click("CharacterMember_luke")
	await _click("Add_str")
	s.check(menu.visible and info.growth_dots.luke.visible, "field preview does not clear notices")
	await _click("ConfirmInvestment")
	s.check(not menu.visible and menu.get_parent().tooltip_text.is_empty() and not info.growth_dots.luke.visible,
			"final investment clears card, field menu and tooltip while paused")
	popup.hide()
	await s.process_frame
	await s.process_frame
