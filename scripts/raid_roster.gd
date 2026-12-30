extends "res://scripts/town_square.gd"

const Journal := preload("res://scripts/journal.gd")
const RAID_SLOTS := {"neck": "목걸이", "ring1": "반지 1", "ring2": "반지 2"}


func setup(adventure: Control, popup: PopupPanel = null) -> void:
	var body: VBoxContainer = adventure._service_popup_body(popup, "참여 모험가 목록", true)
	name = "RaidRoster"
	body.add_child(self)
	for member: Dictionary in Game.raid.participants():
		matches.append(_member(member))
	_build_roster(adventure)
	_show_matches()
	empty_message.text = "아직 참여한 모험가가 없습니다."
	empty_hint.text = "다른 모험가들은 레이드 발생 다음 날부터 참여할 수 있습니다." if Game.raid.active() else ""


# Adapt each enrollment to a square card without changing the saved character.
# The row index also distinguishes tamed allies of the same species and name.
func _member(member: Dictionary) -> Dictionary:
	var actor: Dictionary = member.actor
	var kind: String = actor.get("kind", "")
	var beast: Dictionary = Game.data.monsters.get(kind, {})
	var gear := {}
	if member.is_player:
		for item: Dictionary in actor.items:
			if item.has("slot"):
				gear[item.slot] = item.type
	else:
		for slot: String in actor.get("equipment", {}):
			var key: String = actor.equipment[slot]
			if Game.data.items.has(key):
				gear[slot] = key
		if actor.get("weapon", "") in Game.data.items:
			gear.left = actor.weapon
	var weapon: String = Game.data.items.get(gear.get("left", ""), {}).get("kind", "")
	var job: String = actor.get("title", "")
	if not beast.is_empty():
		job = "길들인 몬스터"
	elif job.is_empty():
		job = Game.AdventurerRoster.ROLES.get(weapon, "")
	return {
		"id": str(matches.size()), "role": member.role, "party": member.party,
		"is_player": member.is_player, "actor": actor, "kind": kind,
		"combatStyle": actor.get("combatStyle", ""), "preferredWeapon": actor.get("preferredWeapon", ""),
		"name": actor.get("name", beast.get("name", "동료")), "title": job,
		"level": Game.level() if member.is_player else actor.get("level", beast.get("level", 0)),
		"adventurerRank": actor.get("adventurerRank", beast.get("grade", "")),
		"attributes": actor.get("attributes", beast.get("attributes", {})), "equipment": gear,
	}


func _header() -> void:
	var header := _panel(self, 0, 0, 1216, 58, PALE, TRIM)
	ui._texture_rect(header, ui.PLACE_ICONS.guild, Vector2(32, 32)).position = Vector2(18, 13)
	_text(header, 65, 0, 250, 58, Game.raid.TITLE, 26, ui.DARK_BROWN)
	_line(header, 322, 13, 2, 32)
	_style_counts(header)
	_line(header, 833, 13, 2, 32)
	_text(header, 847, 0, 104, 58, "참여 인원", 22, SUB)
	count = _text(header, 948, 0, 84, 58, "", 27,
		PARTY_INK if matches.size() >= Game.raid.capacity() else BRASS, HORIZONTAL_ALIGNMENT_RIGHT)
	_line(header, 1054, 17, 2, 24)
	_text(header, 1076, 0, 125, 58, "기존 명단" if matches.size() > Game.raid.capacity() else "정원 %d명" % Game.raid.capacity(), 22, SUB)


# Count only registered participants, including the player once enrolled.
# Use a second row for legacy, unassigned or future support roles.
func _style_counts(header: Panel) -> void:
	var totals := {"melee":0, "ranged":0, "magic":0}
	for person: Dictionary in matches:
		var key: String = person.combatStyle if Game.CombatStyle.STYLES.has(person.combatStyle) else "unknown"
		totals[key] = totals.get(key, 0) + 1
	var height := 58 if totals.size() <= 3 else 27
	var offset := 342
	var y := 0 if height == 58 else 2
	for key: String in totals:
		var width := 117 if key == "ranged" else 96
		_text(header, offset, y, width, height, Game.CombatStyle.STYLES.get(key, "미정"), 20, SUB)
		_text(header, offset + width, y, 50, height, "%d명" % totals[key], 23, PARTY_INK).name = "RaidStyle_" + key
		offset += width + 62
		if key == "magic":
			offset = 342
			y += height


func _build_details() -> void:
	_profile()
	_stats()
	_equipment(SLOTS.merged(RAID_SLOTS))


func _affiliation(npc: Dictionary, role: Label, link: Button, members: Label) -> void:
	# The roster is read-only. Party names here need no secondary popup.
	link.hide()
	role.text = npc.role
	role.add_theme_color_override("font_color", BRASS if npc.role == "파티장" else PARTY_INK)
	members.text = npc.party
	members.add_theme_color_override("font_color", PARTY_INK)
	members.set_anchors_preset(PRESET_TOP_LEFT)
	if link == party_button:
		members.position.x = 478
		members.size.x = 288
	else:
		members.position.x = 190
		members.size.x = 180


func _portrait(preview: AdventurerPreview, npc: Dictionary) -> void:
	for child in preview.get_children():
		preview.remove_child(child)
		child.queue_free()
	if npc.is_player:
		preview.use_equipped_appearance()
	elif npc.kind in Journal.PORTRAITS:
		preview.appearance = {}
		var pet := Journal.Portrait.new(npc.kind)
		preview.add_child(pet)
		if preview == face:
			pet.scale = Vector2(2, 2)
		pet.size = preview.size / pet.scale
		pet.visibility_changed.connect(func(): pet.set_process(pet.is_visible_in_tree()))
	elif npc.actor.has_all(["appearance", "equipment", "gender", "hideHelmet"]):
		preview.use_npc(npc.actor)
	else:
		# A legacy party member may be just a name.
		preview.appearance = {}
		_text(preview, 0, 0, preview.size.x, preview.size.y, "?", 32, SUB, HORIZONTAL_ALIGNMENT_CENTER)
	preview.queue_redraw()


func _profile_info(npc: Dictionary) -> Array:
	var actor: Dictionary = npc.actor
	var city: String = Game.city(actor.get("city", Game.player.raid.city)).get("name", "-")
	var rank := "%s등급" % npc.adventurerRank if npc.adventurerRank else "-"
	var gender: String = "여" if str(actor.get("gender")) in ["여", "1", "female"] else "남"
	var age := "%d세  ·  %s성" % [actor.age, gender] if actor.has("age") else "-"
	return [city, rank, actor.get("status", "평민" if npc.is_player else "-"),
		actor.get("personality", "-"), age, str(int(actor.fame)) if actor.has("fame") else "-"]
