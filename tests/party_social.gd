extends RefCounted

var suite: SceneTree
var game: Node
var ui: Control
var social: RefCounted


func run(smoke: SceneTree) -> void:
	suite = smoke
	game = suite.game
	ui = suite.adventure
	social = game.social
	var original: Dictionary = game.player
	var log_before: Array = game.log_entries.duplicate()
	var path: String = game.save_path
	game.save_path = "user://social-%d.cfg" % Time.get_ticks_usec()
	var stats := {"vit":18, "str":26, "agi":23, "end":18, "for":10, "int":5, "cha":10, "luk":5}
	game.start({"name":"레온", "age":20, "gender":0, "skin":1, "eye":1, "armor":"Shirt",
			"hair":1, "color":0, "attributes":stats, "weapon":ui.sheet.weapons.TrainingSword}, 1)
	_initial_bonds()
	await _gifts()
	_talk_and_save()
	_pet_ownership()
	await _recruit_from_square()
	await _party_management()
	await _referral_fixture()
	game.player = original
	game.log_entries.assign(log_before)
	game.save_path = path
	ui.show_city()


func _initial_bonds() -> void:
	var p: Dictionary = game.player
	var total := 0
	for row: Dictionary in p.npcBonds.values():
		total += row.size()
	suite.check(total == 206 and p.npcAffinity.is_empty(), "one bond per fixed party pair, no personal progress")
	var old := p.duplicate(true)
	old.erase("npcBonds")
	old.erase("npcAffinity")
	suite.check(social.Records.prepare(old, game.data.npcs) and old.npcBonds == p.npcBonds,
		"old adventures receive the same starting bonds on every load")
	var team: Array = p.npcParties[0]
	var a: String = team[0]
	var b: String = team[1]
	var value: int = social.Records.bond(p, a, b)
	suite.check(value >= 20 and value <= 50 and social.Records.bond(p, b, a) == value,
		"one symmetric relationship per pair")
	suite.check(social.contacts(a).size() == team.size() - 1 and social.contacts("luke").is_empty(),
		"initial contacts are confined to one's own fixed party")
	old.npcBonds[a] = {a:10}
	suite.check(not social.Records.prepare(old, game.data.npcs), "invalid self relationship rejected")
	var member: Dictionary = social.person(a)
	p.city = member.city
	suite.check(social.can_talk(member) and "파티" in social.offer(member).reason, "fixed party can talk but cannot join")
	p.city = 1


func _gifts() -> void:
	var gifts = load("res://scripts/npc_gifts.gd")
	var before: Dictionary = game.player.duplicate(true)
	var luke: Dictionary = social.person("luke")
	var resident: Dictionary = game.npc_roster(1).filter(func(n): return n.id.begins_with("adventurer_"))[0]
	var tastes: Array = gifts.taste(resident)
	for person: Dictionary in game.data.npcs + game.player.randomNpcs:
		var likes: Array = gifts.taste(person)
		suite.check(likes[0] != likes[1] and gifts.rating(likes[0], likes) == 3 and gifts.rating(likes[1], likes) == 3,
			"two valid favourites for " + person.id)
	for key in ["honey", "honey", "apple", "cheese", "water", "cherry", "milk", "potato", "pear", "grapes", "carrot"]:
		suite.check(game.add_item(key), "put gift in leader bag")
	suite.check(not gifts.give("luke", "honey").ok and not gifts.give("missing", "honey").ok, "greet before giving")
	social.talk(luke)
	var preference: Array = gifts.taste(luke)
	suite.check(gifts.rating("water", preference) == 0 and gifts.rating("cheese", preference) == 1
		and gifts.rating("apple", preference) == 2 and gifts.rating("honey", preference) == 3, "gift preference tiers")
	suite.check(not gifts.give("luke", "health").ok and not gifts.give("luke", "saffron").ok
		and not gifts.give("theoreon", "honey").ok and game.quantity("honey") == 2, "blocked gifts do not consume")
	game.player.npcAffinity.luke.score = 28
	ui.show_city("square")
	await suite.process_frame
	var window: PopupPanel = ui._top_modal()
	var square: Control = window.find_child("Roster", true, false).get_parent().get_parent()
	square._select(luke)
	square.relations_tab.pressed.emit()
	square.gift_button.pressed.emit()
	await suite.process_frame
	var popup: PopupPanel = ui._top_modal()
	suite.check(popup.get_meta("section") == "npc_gift" and popup.get_meta("scrim").color.a == 0.75, "gift modal")
	await _choose(popup, ">")
	await _choose(popup, "<")
	await _choose(popup, "취소")
	suite.check(game.quantity("honey") == 2 and not square.gift_button.disabled, "cancelling keeps daily allowance")
	square.gift_button.pressed.emit()
	await suite.process_frame
	popup = ui._top_modal()
	await _press(popup, "Gift_honey")
	await _choose(popup, "선물하기")
	var receipt: PopupPanel = ui._top_modal()
	suite.check(receipt.get_meta("section") == "npc_gift_result" and social.score("luke") == 31
		and game.quantity("honey") == 1 and social.label(31) == "친근함", "gift crosses friendship stage")
	await _choose(receipt, "확인")
	suite.check(square.gift_button.disabled and square.relations.score_text.text == "31 / 100", "refresh same square")
	window.hide()
	await suite.process_frame
	social.talk(resident)
	suite.check(gifts.give(resident.id, "apple").ok, "each resident has a separate allowance")
	suite.check(game.save_slot(1) == OK and game.load_slot(1) and not gifts.give("luke", "honey").ok
		and game.quantity("honey") == 1 and gifts.taste(social.person(resident.id)) == tastes, "gift save and reload")
	game.player.elapsedDays += 1
	game.player.npcAffinity.luke.score = 49
	suite.check(gifts.give("luke", "honey").gain == 1 and game.quantity("honey") == 0, "next day and gift cap")
	game.player.elapsedDays += 1
	suite.check(not gifts.give("luke", "cheese").ok and social.score("luke") == 50, "no waste after cap")
	game.player = before


func _talk_and_save() -> void:
	var luke: Dictionary = social.person("luke")
	var other: Dictionary = social.person("theoreon")
	suite.check(not social.talk({"id":other.id, "city":1}).ok and social.score(other.id) == 0, "no remote greetings")
	suite.check("길드" in social.offer(luke).reason and social.talk(luke).gain == 5, "talk before guild registration")
	suite.check(game.save_slot(1) == OK and game.load_slot(1) and social.talk(luke).gain == 0,
		"first greeting is not repeated through reloading")
	var p: Dictionary = game.player
	for cha in [9, 10, 14, 15]:
		p.attributes.cha = cha
		p.elapsedDays += 1
		var expected := 3 if cha < 10 else (4 if cha < 15 else 5)
		suite.check(social.talk(luke).gain == expected and social.talk(luke).gain == 0, "daily bonus CHA %d" % cha)
	for i in 3:
		p.elapsedDays += 1
		social.talk(luke)
	suite.check(social.score("luke") == 30, "daily greetings stop at 30")
	p.npcAffinity.luke.score = 62
	p.elapsedDays += 1
	suite.check(social.talk(luke).gain == 0 and social.score("luke") == 62, "do not lower stronger relationships")
	p.attributes.cha = 10
	p.adventurerRank = "G"
	suite.check(not social.recruit(luke), "rank still required at high affinity")
	var str_before: int = p.attributes.str
	for gap in [10, 11, 20, 21]:
		p.attributes.str += luke.level - game.level() - gap
		var need := 15 if gap == 10 else (20 if gap <= 20 else 30)
		suite.check(social.offer(luke).base == need, "unique bonus and gap %d" % gap)
	p.attributes.str = str_before


func _pet_ownership() -> void:
	var original: Dictionary = game.player
	game.player = original.duplicate(true)
	var p: Dictionary = game.player
	var fixed: String = p.npcParties[0][0]
	p.adventurerRank = "C"
	p.attributes.cha = 12
	p.party = {"members":[{"id":"luke", "name":"루크"}]}
	p.companions = []
	for i in 4:
		p.companions.append({"kind":"wolf", "hp":40 + i})
	p.npcCompanions = {"luke":p.companions.slice(0, 2, 1, true), fixed:p.companions.slice(0, 2, 1, true)}
	suite.check(game.save_slot(3) == OK and game.load_slot(3) and social.joined("luke")
		and game.player.npcParties == p.npcParties and social.pets("luke").size() == 2
		and social.pets(fixed).size() == 2 and social.pets().size() == 4,
		"grandfather over-cap pets, a recruited trainer and an existing NPC group")
	var luke: Dictionary = social.person("luke")
	suite.check(social.dismiss(0, game.player.party.members[0], true) and social.can_talk(luke)
		and not social.recruit(luke) and "단독" in social.offer(luke).reason, "two pets prevent rejoining even at high affinity")
	suite.check(game.Pets.lose("luke", social.pets("luke")[0].petId) and social.recruit(luke),
		"one pet allows rejoining even if the player has four")
	game.player.attributes.cha = 36
	suite.check(social.release_pet(0, social.pets()[0], true) and not game.Pets.taming_block().is_empty()
		and social.release_pet(0, social.pets()[0], true) and game.Pets.taming_block().is_empty(),
		"new capture only below the personal limit, independently of NPC pets")
	game.player = original


func _choose(popup: PopupPanel, text: String) -> void:
	for button: Button in popup.find_children("*", "Button", true, false):
		if button.text == text:
			button.pressed.emit()
			break
	await suite.process_frame
	await suite.process_frame


func _recruit_from_square() -> void:
	var p: Dictionary = game.player
	var solo: Dictionary = game.npc_roster(1).filter(func(n): return n.adventurerRank == "G" and game.npc_is_solo(n.id))[0]
	suite.check(not game.can_invite_npc(solo.id) and social.contacts(solo.id).is_empty(), "solo resident starts without ties")
	ui.show_city()
	ui._service_popup("square")
	await suite.process_frame
	var window: PopupPanel = ui._top_modal()
	var square: Control = window.find_child("Roster", true, false).get_parent().get_parent()
	square._select(solo)
	square.relations_tab.pressed.emit()
	suite.check(square.relations.visible and not square.stats_box.visible and square.relations.count.text == "0명",
		"empty relationships in a dedicated tab")
	square.talk_button.pressed.emit()
	await suite.process_frame
	var dialog: PopupPanel = ui._top_modal()
	suite.check(dialog.get_meta("section") == "npc_talk" and dialog.get_meta("scrim").color.a == 0.75, "talk popup")
	await _choose(dialog, "확인")
	suite.check(square.relations.score_text.text == "5 / 100" and not square.invite_button.disabled,
		"talking refreshes score and eligibility")
	p.get_or_add("npcCompanions", {})[solo.id] = [{"kind":"wolf","hp":40},{"kind":"wolf","hp":35}]
	square.refresh_social()
	suite.check(square.invite_button.disabled and square.party_role.text == "단독 선호"
		and not square.talk_button.disabled and not social.recruit(solo), "solo preference visible and enforced at confirmation")
	square.party_filter.select(4)
	square.party_filter.item_selected.emit(4)
	suite.check(square.matches.is_empty(), "trainer with two pets is absent from the eligible list")
	p.npcCompanions.erase(solo.id)
	square.refresh_social()
	suite.check(square.matches == [solo], "recruitable filter includes only eligible residents")
	square.invite_button.pressed.emit()
	await suite.process_frame
	await _choose(ui._top_modal(), "아니오")
	suite.check(not social.joined(solo.id) and square.selected_id == solo.id, "declining keeps the selection")
	square.invite_button.pressed.emit()
	await suite.process_frame
	await _choose(ui._top_modal(), "예")
	suite.check(social.joined(solo.id) and not social.recruit(solo) and square.matches.is_empty()
		and game.has_personal_notice("companions"), "confirmed once, disappears from eligible filter")
	window.hide()
	await suite.process_frame
	p.city = 2
	suite.check(game.npc_roster(2).any(func(n): return n.id == solo.id and n.city == 2)
		and not game.npc_roster(1).any(func(n): return n.id == solo.id) and solo.city == 1,
		"companion travels without modifying original spawn")
	suite.check(game.raid.start() and game.raid.join() and game.raid.state.allies == [solo.id], "recruited member registers for raid")
	suite.check(game.save_slot(2) == OK and game.load_slot(2) and social.joined(solo.id)
		and game.raid.state.allies == [solo.id], "saved membership and raid roster survive reload")
	var entry: Dictionary = game.player.party.members[0]
	suite.check(not social.dismiss(0, entry, true) and social.joined(solo.id), "registered raid keeps its party")
	game.raid.reset()
	suite.check(social.dismiss(0, entry, true) and game.save_slot(2) == OK and game.load_slot(2)
		and game.npc_roster(2).any(func(n): return n.id == solo.id) and not social.joined(solo.id)
		and social.recruit(solo), "generated adventurer remains in the town of dismissal and can rejoin after reload")
	suite.check(game.load_slot(1) and not social.joined(solo.id) and social.score(solo.id) == 0, "no data leaks to earlier slot")


func _press(parent: Node, button_name: String) -> void:
	var button: Button = parent.find_child(button_name, true, false)
	suite.check(button != null and not button.disabled, "enabled companion action " + button_name)
	if button and not button.disabled:
		button.pressed.emit()
	await suite.process_frame
	await suite.process_frame


func _party_management() -> void:
	var p: Dictionary = game.player
	p.adventurerRank = "C"
	p.party = {"members":["루크", {"id":"ellian", "name":"엘리안"}]}
	p.companions = [{"kind":"wolf", "name":"늑대", "hp":31}, {"kind":"wolf", "name":"늑대", "hp":32}]
	p.npcCompanions = {"luke":[{"kind":"boar", "name":"멧돼지", "hp":71}]}
	for id in ["luke", "silverstella", "dohyun"]:
		p.npcAffinity[id] = {"score":62, "lastTalkDay":p.elapsedDays}
	suite.check(social.recruit(social.person("silverstella")) and social.pets().size() == 2,
		"third human joins without displacing pets")
	var spare: Dictionary = social.person("dohyun")
	suite.check(social.offer(spare).count == 4 and not social.recruit(spare), "no fifth human or reserves")
	p.city = 2
	suite.check(game.save_slot(3) == OK and game.load_slot(3) and social.human_ids() == ["luke", "ellian", "silverstella"]
		and social.pets("luke").size() == 1 and social.pets("luke")[0].hp == 71,
		"mixed legacy member formats, order and per-owner pets survive reload")
	p = game.player
	suite.check(not social.dismiss(0, p.party.members[0], false) and not social.release_pet(1, p.companions[1], false),
		"roster changes require a town")
	suite.check(not social.release_pet(0, p.companions[0].duplicate(), true) and not social.release_pet(1, social.pets("luke")[0], true),
		"stale confirmations and NPC-owned pets cannot remove a player pet")
	ui.show_city("companions")
	await suite.process_frame
	var window: PopupPanel = ui._top_modal()
	var panel: Control = window.find_child("CompanionPanel", true, false)
	suite.check(panel != null and panel.members.size() == 4 and not panel.monster_tab, "four adventurer cards")
	if panel:
		await _press(panel, "Member1")
		suite.check(panel.find_child("MemberStyle", true, false).text == "근접 무기"
			and panel.find_child("MemberPreference", true, false).text == "검/방패", "companion shield preference")
		await _press(panel, "MemberDetail")
		var detail: PopupPanel = ui._top_modal()
		suite.check(detail != window and detail.find_children("*", "Label", true, false).any(
			func(l): return l.text == "루크"), "detail for a known legacy name")
		if detail != window:
			detail.hide()
			await suite.process_frame
		await _press(panel, "MemberPets")
		suite.check(panel.monster_tab and panel.selected == 1 and not panel.find_children("*", "Button", true, false).any(
			func(b): return b.text in ["출전 동료", "대기 동료"]), "direct link to NPC pets without a reserve filter")
		suite.check(not panel.find_child("ReleasePet", true, false), "NPC-owned monster is read-only")
		await _press(panel, "PartyTab")
		await _press(panel, "MonsterTab")
		suite.check(panel.selected == 0, "monster tab starts with the player's own pets")
		suite.check(panel.find_child("PetCapacity", true, false).text == "보유 2마리 · 한도 0마리", "legacy pets remain visible above charm limit")
		panel.show_pet(0, 1)
		await suite.process_frame
		await _press(panel, "ReleasePet")
		var prompt: PopupPanel = ui._top_modal()
		suite.check(prompt.get_meta("section") == "companion_confirm" and p.companions.size() == 2,
			"release is never immediate")
		await _press(prompt, "ConfirmRemoval")
		suite.check(p.companions.size() == 1 and p.companions[0].hp == 31 and social.pets("luke")[0].hp == 71,
			"release only the selected duplicate, never a different owner's pet")
		await _press(panel, "PartyTab")
		await _press(panel, "Member1")
		await _press(panel, "DismissMember")
		suite.check(social.joined("luke"), "member remains until dismissal is confirmed")
		await _press(ui._top_modal(), "ConfirmRemoval")
	window.hide()
	await suite.process_frame
	suite.check(game.save_slot(3) == OK and game.load_slot(3) and social.human_ids() == ["ellian", "silverstella"]
		and social.score("luke") == 62 and social.pets().size() == 1 and social.pets()[0].hp == 31
		and social.offer(social.person("luke")).ok, "separation persists, affinity and local rehire stay intact")
	suite.check(game.raid.start() and game.raid.join() and game.raid.state.allies == ["ellian", "silverstella"]
		and not social.release_pet(0, social.pets()[0], true) and not social.recruit(social.person("luke"))
		and game.raid.valid(game.player), "raid locks party changes and excludes pets")
	game.raid.shorten(0)
	var lineup: Array = game.raid.state.allies.duplicate()
	suite.check(social.release_pet(0, social.pets()[0], true) and game.save_slot(3) == OK and game.load_slot(3)
		and social.pets().is_empty() and game.raid.state.allies == lineup and game.raid.valid(game.player)
		and game.raid.participants().size() == 3,
		"expired raid snapshot and post-expiry pet release survive reload")
	suite.check(social.recruit(social.person("luke")) and social.pets("luke").size() == 1,
		"after expiry the returning NPC retains their own monster")
	suite.check(game.load_slot(1) and social.person("luke").city == 1 and social.pets("luke").is_empty(),
		"old slot keeps original town and no invented pets")


# Synthetic relationships exercise future contacts without granting them in live worlds.
func _referral_fixture() -> void:
	var p: Dictionary = game.player
	p.adventurerRank = "E"
	p.city = 2
	var target: Dictionary = social.person("theoreon")
	# Keep the referral scenario in the 11–20 level gap bracket.
	p.attributes.str += int(target.level) - 16 - game.level()
	p.party = {"members":["루크", {"id":"lia", "name":"리아"}]}
	p.npcAffinity[target.id] = {"score":12, "lastTalkDay":p.elapsedDays}
	for value in [29, 30, 50, 70, 90]:
		social.Records.set_bond(p, "luke", target.id, value)
		suite.check(social.offer(target).discount == {29:0, 30:2, 50:5, 70:8, 90:10}[value], "discount threshold %d" % value)
	var ties := {"luke":75, "lia":61, "dohyun":45, "ellian":60, "elena":14, "russ":37, "renwood":24, "gallon":18}
	for id: String in ties:
		social.Records.set_bond(p, id, target.id, ties[id])
	var offer: Dictionary = social.offer(target)
	suite.check(offer.ok and offer.friend.id == "luke" and offer.base == 20 and offer.required == 12, "apply best referral once")
	p.companions = [{"kind":"wolf", "hp":1}]
	suite.check(social.offer(target).ok and social.offer(target).count == 3, "pets do not consume a human slot")
	p.companions.clear()
	game.raid.start()
	p.raid.npcs.append(target.id)
	suite.check(not social.recruit(target), "cannot duplicate a raid recruit")
	p.raid.npcs.clear()
	ui.show_city()
	ui._service_popup("square")
	await suite.process_frame
	var window: PopupPanel = ui._top_modal()
	var square: Control = window.find_child("Roster", true, false).get_parent().get_parent()
	square._select(target)
	square.relations_tab.pressed.emit()
	var tab: Control = square.relations
	suite.check(tab.count.text == "8명" and tab.contacts[0].npc.id == "luke" and tab.contacts[0].label == "신뢰", "closest first")
	tab.next.pressed.emit()
	await suite.process_frame
	tab.next.pressed.emit()
	await suite.process_frame
	suite.check(tab.page_text.text == "3 / 3" and tab.next.disabled and not tab.cards[2].visible, "paged contacts")
	square.invite_button.pressed.emit()
	await suite.process_frame
	var dialog: PopupPanel = ui._top_modal()
	suite.check(dialog.get_meta("section") == "npc_invite" and dialog.find_children("*", "Label", true, false).any(
		func(l): return l.text == "필요 호감도 8 감소"), "show the reduction on the confirmation")
	p.raid.npcs.append(target.id)
	await _choose(dialog, "예")
	suite.check(not social.joined(target.id) and square.invite_button.disabled and tab.page == 2,
		"recheck eligibility before commitment, retain relationship page")
	window.hide()
	await suite.process_frame
