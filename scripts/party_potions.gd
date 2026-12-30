extends RefCounted

# All companions use the same combat rules. Recount private supplies on
# expedition entry and after inventory changes, not on every combat tick.
const TRIGGER := {"hp":50, "mp":20}
const TARGET := {"hp":60, "mp":50}
const FONT := preload("res://assets/fonts/game_font.tres")


static func counts(id: String) -> Dictionary:
	return _counts(Game.gear.items(id)) if Game.player.get("npcBags", {}).has(id) else {"hp":0, "mp":0}


static func _counts(items: Array) -> Dictionary:
	var result := {"hp":0, "mp":0}
	for item: Dictionary in items:
		if not item.has("slot") and Game.is_potion(item.type):
			var key: String = Game.data.items[item.type].heal
			if result.has(key):
				result[key] += int(item.quantity)
	return result


# Volunteers have no party trading UI. Only those with no private inventory
# bring a field kit. An empty bag is a real choice, and remains empty.
static func prepare_raid(actor: Dictionary) -> void:
	if not actor.member.is_ally:
		var bag: Dictionary = Game.player.get("npcBags", {}).get(actor.id, {})
		var supplies := []
		if bag.get("items") is Array:
			supplies = bag.items
		elif bag.get("items") is Dictionary:
			# Legacy stacks cannot be migrated by gear.items until recruitment.
			for type: String in bag.items:
				if Game.is_potion(type) and int(bag.items[type]) > 0:
					supplies.append({"type":type, "quantity":int(bag.items[type])})
		else:
			supplies.append({"type":"health_greater", "quantity":3})
			for skill in actor.skills:
				if skill is Dictionary and skill.get("id") == "magic_arrow" and skill.get("level", 0) > 0:
					supplies.append({"type":"magic_lesser", "quantity":2})
					break
		actor.raid_supplies = supplies
	refresh(actor)


static func refresh(actor: Dictionary) -> void:
	actor.potion_counts = _counts(actor.raid_supplies) if actor.has("raid_supplies") else counts(actor.id)


# Pick the smallest dose that reaches the target, or the largest available
# smaller dose. Keep very expensive over-heals for emergencies.
static func _choose(items: Array, key: String, current: int, maximum: int, emergency: bool, target: int) -> Dictionary:
	var best := {}
	var dose := 0
	var need := ceili(maximum * target / 100.0) - current
	for item: Dictionary in items:
		if item.has("slot") or not Game.is_potion(item.type):
			continue
		var def: Dictionary = Game.data.items[item.type]
		if def.heal != key or (not emergency and def.amount > 2 * (maximum - current)):
			continue
		if (dose < need and def.amount > dose) or (def.amount >= need and def.amount < dose):
			best = item
			dose = def.amount
	return best


static func try_drink(field: Control, actor: Dictionary, key: String, spell_cost := 0, early_guard := false) -> void:
	if not actor.has("potion_counts") or actor.potion_counts[key] <= 0 or actor.hp <= 0:
		return
	var now: float = field.clock
	var current: int = actor[key]
	var maximum: int = actor.combat[key]
	var early := early_guard and key == "hp"
	var threshold: int = 80 if early else TRIGGER[key]
	if maximum <= 0 or current * 100 > maximum * threshold or now < actor.get("stun_until", 0.0):
		return
	var timer := key + "_potion_until"
	if now < actor.get(timer, 0.0) or now < actor.get(key + "_check_at", 0.0):
		return
	if key == "hp":
		if now - actor.last_combat > Game.COMBAT_RECOVERY_DELAY and actor.get("focus", {}).get("hp", 0) <= 0:
			return
	elif spell_cost <= 0:
		return
	actor[key + "_check_at"] = now + 0.2
	if not actor.has("raid_supplies") and not Game.social.joined(actor.id):
		return
	var items: Array = actor.raid_supplies if actor.has("raid_supplies") else Game.gear.items(actor.id)
	var emergency := current * 5 <= maximum if key == "hp" else current < spell_cost
	var item := _choose(items, key, current, maximum, emergency, 90 if early else TARGET[key])
	if item.is_empty():
		return
	var def: Dictionary = Game.data.items[item.type]
	var gain := mini(maximum - current, int(def.amount))
	if gain <= 0:
		return
	if item.quantity == 1:
		items.erase(item)
	else:
		item.quantity -= 1
	actor.potion_counts[key] -= 1
	actor[key] = current + gain
	actor[timer] = now + Game.POTION_COOLDOWN
	actor.get_or_add("potion_fx", {})[key] = {"start":now, "value":gain}
	field.combat_log.drink(actor.name, def.name, key, gain, actor.potion_counts[key] == 0)


# Local to the drinking companion. Casting the player's heal here would turn
# the player toward the NPC and cancel the current attack.
static func draw(view: Node2D, actor: Dictionary, now: float) -> void:
	if not actor.has("potion_fx") or actor.hp <= 0:
		return
	var effects: Dictionary = actor.potion_fx
	var line := 0
	for key: String in effects.keys():
		var t: float = (now - effects[key].start) / 1.15
		if t >= 1:
			effects.erase(key)
			continue
		var tint := Color("#85ff9c") if key == "hp" else Color("#89daff")
		var alpha := 1.0 - smoothstep(0.72, 1.0, t)
		var at: Vector2 = actor.at.round()
		for i in 5:
			var angle := i * TAU / 5 + t * 2.5
			var p := (at + Vector2(38 * cos(angle), -8 + 10 * sin(angle) - 56 * t)).round()
			var radius := 2 + roundi(5 * sin(PI * t))
			view.draw_rect(Rect2(p - Vector2(2, radius), Vector2(4, 2 * radius)), Color(tint, alpha))
			view.draw_rect(Rect2(p - Vector2(radius, 2), Vector2(2 * radius, 4)), Color(tint, alpha))
			view.draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color(Color.WHITE, alpha))
		var pos := at + Vector2(-74, -76 - roundi(34 * t) - line * 29)
		var text := "%s +%d" % [key.to_upper(), effects[key].value]
		view.draw_string_outline(FONT, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 148, 24, 6, Color(Color("#1f1720"), alpha))
		view.draw_string(FONT, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 148, 24, Color(tint, alpha))
		line += 1
	if effects.is_empty():
		actor.erase("potion_fx")
