extends RefCounted

# The settings belong to the bag. Quantities, cooldowns and effects live only
# on the expedition actor. Recount on entry or when the inventory is closed.
const TRIGGER := {"hp":50, "mp":20}
const TARGET := {"hp":60, "mp":50}
const FONT := preload("res://assets/fonts/game_font.tres")


static func enabled(id: String, key: String) -> bool:
	return Game.player.get("npcBags", {}).get(id, {}).get("autoPotions", {}).get(key, true)


static func configure(id: String, key: String, active: bool) -> void:
	if key not in TRIGGER or not Game.social.joined(id):
		return
	Game.gear.items(id)
	Game.player.npcBags[id].get_or_add("autoPotions", {})[key] = active


static func counts(id: String) -> Dictionary:
	var result := {"hp":0, "mp":0}
	if not Game.player.get("npcBags", {}).has(id):
		return result
	for item: Dictionary in Game.gear.items(id):
		if not item.has("slot") and Game.is_potion(item.type):
			var key: String = Game.data.items[item.type].heal
			if result.has(key):
				result[key] += int(item.quantity)
	return result


# Pick the smallest dose that reaches the target, or the largest available
# smaller dose. Keep very expensive over-heals for emergencies.
static func _choose(id: String, key: String, current: int, maximum: int, emergency: bool) -> Dictionary:
	var best := {}
	var dose := 0
	var need := ceili(maximum * int(TARGET[key]) / 100.0) - current
	for item: Dictionary in Game.gear.items(id):
		if item.has("slot") or not Game.is_potion(item.type):
			continue
		var def: Dictionary = Game.data.items[item.type]
		if def.heal != key or (not emergency and def.amount > 2 * (maximum - current)):
			continue
		if (dose < need and def.amount > dose) or (def.amount >= need and def.amount < dose):
			best = item
			dose = def.amount
	return best


static func try_drink(field: Control, actor: Dictionary, key: String, spell_cost := 0) -> void:
	if not actor.has("potion_counts") or actor.potion_counts[key] <= 0 or actor.hp <= 0:
		return
	var now: float = field.clock
	var current: int = actor[key]
	var maximum: int = actor.combat[key]
	if maximum <= 0 or current * 100 > maximum * int(TRIGGER[key]) or now < actor.get("stun_until", 0.0):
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
	if not enabled(actor.id, key) or not Game.social.joined(actor.id):
		return
	var emergency := current * 5 <= maximum if key == "hp" else current < spell_cost
	var item := _choose(actor.id, key, current, maximum, emergency)
	if item.is_empty():
		return
	var def: Dictionary = Game.data.items[item.type]
	var gain := mini(maximum - current, int(def.amount))
	if gain <= 0:
		return
	if item.quantity == 1:
		Game.gear.items(actor.id).erase(item)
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
