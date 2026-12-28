extends RefCounted

const Preview := preload("res://scripts/adventurer_preview.gd")


# A missing NPC in an old slot is still a party member. Never borrow the
# player's stats, gear or appearance for a name-only entry.
static func profile(row: Dictionary = {}, live: Dictionary = {}) -> Dictionary:
	var me := row.is_empty()
	var actor: Dictionary = Game.player if me else row.npc
	var gear := {}
	var stats := {}
	if me:
		for item: Dictionary in actor.items:
			if item.has("slot"):
				gear[item.slot] = item.type
		stats = Game.stats()
	elif not actor.is_empty():
		stats = live.combat if not live.is_empty() else Game.npc_stats(actor)
		for slot: String in actor.equipment:
			if Game.data.items.has(actor.equipment[slot]):
				gear[slot] = actor.equipment[slot]
	var maxima: Array[int] = []
	var current: Array[int] = []
	var stamina := 0.0
	var entry: Dictionary = row.entry if row.get("entry") is Dictionary else {}
	var meters: Dictionary = {} if me else Game.player.get("npcResources", {}).get(row.id, {})
	if not live.is_empty():
		meters = live
	for resource: String in ["hp", "sp", "mp"]:
		var maximum := maxi(0, int(stats.get(resource, 0)))
		maxima.append(maximum)
		var amount: Variant = meters.get(resource, entry.get(resource, actor.get(resource, maximum)))
		var value := clampf(float(amount), 0, maximum) if amount is float or amount is int else float(maximum)
		if resource == "sp":
			stamina = value
		current.append(floori(value))
	return {
		"id":"player" if me else row.id, "me":me, "known":not actor.is_empty(),
		"name":actor.get("name", row.get("name", "동료")), "npc":row.get("npc", {}),
		"level":Game.level() if me else int(actor.get("level", 0)), "age":int(actor.get("age", 0)),
		"personality":actor.get("personality", ""), "adventurerRank":actor.get("adventurerRank", ""),
		"experience":int(actor.experience) if me else int(Game.player.get("npcExperience", {}).get(row.id, 0)),
		"combat":stats, "stamina":stamina, "equipment":gear, "current":current, "maxima":maxima,
	}


static func avatar(parent: Control, data: Dictionary, x: int, y: int, w: int, h: int, zoom: int) -> void:
	var face := Preview.new()
	face.fixed_zoom = zoom
	parent.add_child(face)
	face.position = Vector2(x, y)
	face.size = Vector2(w, h)
	if data.me:
		face.use_equipped_appearance()
	elif data.known:
		face.use_npc(data.npc)
	else:
		var missing := Label.new()
		face.add_child(missing)
		missing.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		missing.text = "?"
		missing.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		missing.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		missing.add_theme_font_size_override("font_size", 32)
		missing.add_theme_color_override("font_color", Color("#755034"))
	face.set_process(false)


static func show_detail(ui: Control, parent: PopupPanel, data: Dictionary) -> void:
	if data.me or not data.known:
		return
	var popup: PopupPanel = ui._skill_popup(parent, "npc_party")
	var body: VBoxContainer = ui._service_popup_body(popup, "동료 상세 정보", true)
	var detail := MemberDetail.new()
	body.add_child(detail)
	detail.show_member(ui, data.npc)
	ui._fit_service(popup)


# Reuse the square's portrait, attributes and six NPC gear slots. There is
# no second resident list, conversation, or recruitment flow in this child.
class MemberDetail extends "res://scripts/town_square.gd":
	func show_member(adventure: Control, npc: Dictionary) -> void:
		ui = adventure
		custom_minimum_size = Vector2(790, 575)
		texture_filter = TEXTURE_FILTER_NEAREST
		# TownSquare creates its list controls up front. Keep their lifetime
		# tied to this dialog while leaving the list empty.
		add_child(scroll)
		scroll.add_child(roster)
		scroll.hide()
		details = _panel(self, 0, 0, 790, 575, ui.IVORY, ui.DARK_BROWN)
		stats_box = details
		_profile()
		_stats()
		_equipment()
		_select(npc)


	func _profile_info(npc: Dictionary) -> Array:
		return [Game.city(Game.player.city).name, "모험가 %s등급" % npc.adventurerRank,
			npc.status, npc.personality, "%d세  ·  %s성" % [npc.age, npc.gender], str(int(npc.fame))]
