extends RefCounted


func _can_train(npc: Dictionary) -> bool:
	return npc.has_all(["attributes", "level"]) and not npc.get("dead", false) and npc.get("alive", true)


# Notices use the next point's cost, never an unconfirmed draft or a stored flag.
# Avoid building combat previews or opening bags on every XP award.
func ready_members() -> Dictionary[String, String]:
	var ready: Dictionary[String, String] = {}
	var p := Game.player
	if p.has_all(["experience", "attributes"]) and int(p.experience) >= Game.level_cost():
		ready["player"] = p.get("name", "파티장")
	var earned: Dictionary = p.get("npcExperience", {})
	if earned.is_empty():
		return ready
	for id: String in Game.social.human_ids():
		var xp := int(earned.get(id, 0))
		if xp <= 0:
			continue
		var npc := Game.social.person(id)
		if _can_train(npc) and xp >= Game.level_cost(int(npc.level)):
			ready[id] = npc.name
	return ready


# An offer is a detached preview. Looking at a companion must not create a
# personal inventory, spend experience or edit a shared sheet/roster record.
func quote(id: String, gains: Dictionary) -> Dictionary:
	var leader := id == "player"
	var actor: Dictionary = Game.player
	if not leader:
		if id.is_empty() or not Game.social.joined(id):
			return {}
		actor = Game.social.person(id)
		if not _can_train(actor):
			return {}
	if not actor.has("attributes"):
		return {}
	var experience: int = int(actor.get("experience", 0)) if leader else Game.player.get("npcExperience", {}).get(id, 0)
	if experience < 0:
		return {}
	var attributes: Dictionary = actor.attributes.duplicate()
	var points := 0
	for key: Variant in gains:
		var amount: Variant = gains[key]
		if not key is String or not attributes.has(key) or not amount is int or amount < 0:
			return {}
		if not Game.data.attributes.any(func(row): return row[0] == key):
			return {}
		# No point can cost less than level one's price. Bound untrusted
		# counts before adding them or passing them to the cost loop.
		if amount > floori(float(experience) / Game.level_cost(1)):
			return {}
		points += amount
		attributes[key] += amount
	var initial: int = Game.level() if leader else int(actor.level)
	var level := initial
	var remaining := experience
	var cost := Game.level_cost(level)
	for i in points:
		if cost <= 0 or cost > remaining:
			return {}
		remaining -= cost
		level = Game.level(i + 1) if leader else level + 1
		cost = Game.level_cost(level)
	var available := 0
	var budget := remaining
	var price := cost
	while price > 0 and budget >= price:
		budget -= price
		available += 1
		price = Game.level_cost(Game.level(points + available) if leader else level + available)

	var combat: Dictionary
	if leader:
		combat = Game.stats(attributes)
	else:
		var preview := actor.duplicate()
		preview.attributes = attributes
		combat = Game.npc_stats(preview)
	return {"base_level":initial, "level":level, "experience":experience, "spent":experience - remaining,
		"remaining":remaining, "next_cost":cost, "available":available, "attributes":attributes, "combat":combat}


# Confirm the whole distribution against the current member and balance.
# Neither the caller's preview nor the original NPC definition is writable.
func apply(id: String, gains: Dictionary, expected_level: int, expected_cost: int) -> bool:
	var offer := quote(id, gains)
	if offer.is_empty() or offer.base_level != expected_level or offer.spent != expected_cost or offer.spent <= 0:
		return false
	var p := Game.player
	if id == "player":
		# Keep the existing reference shared with the adventurer's appearance.
		p.attributes.merge(offer.attributes, true)
		p.experience = offer.remaining
	else:
		# Before the very first increase, freeze any implicitly full meters
		# at their old maxima. Legacy name-only members may have saved wounds.
		var before := Game.npc_stats(Game.social.person(id))
		var current: Dictionary = p.get("npcResources", {}).get(id, {})
		var entry: Dictionary = {}
		for row in Game.social.member_rows():
			if row.id == id and row.entry is Dictionary:
				entry = row.entry
				break
		var meters := {}
		for key in ["hp", "sp", "mp"]:
			var value: Variant = current.get(key, entry.get(key, before[key]))
			meters[key] = clampf(value, 0.0, before[key]) if Game._number(value) else before[key]
		Game.gear.items(id)
		var invested: Dictionary = p.npcBags[id].get_or_add("attributeGains", {})
		for key: String in gains:
			if gains[key] > 0:
				invested[key] = invested.get(key, 0) + gains[key]
		p.npcExperience[id] = offer.remaining
		Game.store_npc_resources(id, meters)
	Game.personal_notice_changed.emit("character")
	return true
