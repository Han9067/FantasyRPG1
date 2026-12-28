extends RefCounted

# Store additions on a single companion. A wild monster and its species sheet
# never receive the ownership, growth or daily relationship fields.
const LIMIT := 20
const ATTRIBUTES := ["vit", "str", "agi"]
const STAGES := ["낯섦", "친숙", "신뢰", "유대"]
const THRESHOLDS := [0, 25, 50, 90]


static func valid_save(pet: Dictionary) -> bool:
	for key in ["experience", "bond", "bondDay", "captureLevel"]:
		if pet.has(key) and (not Game._number(pet[key]) or pet[key] < 0 or pet[key] != floorf(pet[key])):
			return false
	if pet.get("bond", 0) > 100 or not pet.get("growth", {}) is Dictionary:
		return false
	for key: Variant in pet.get("growth", {}):
		var value: Variant = pet.growth[key]
		if key not in ATTRIBUTES or not Game._number(value) or value < 0 or value > LIMIT or value != floorf(value):
			return false
	return spent(pet) <= LIMIT


static func spent(pet: Dictionary) -> int:
	var g: Dictionary = pet.get("growth", {})
	return int(g.get("vit", 0)) + int(g.get("str", 0)) + int(g.get("agi", 0))


static func original_level(pet: Dictionary) -> int:
	var species: Dictionary = Game.data.monsters.get(pet.get("kind", ""), {})
	return maxi(1, int(pet.get("captureLevel", int(pet.get("level", species.get("level", 1))) - spent(pet))))


static func cost(pet: Dictionary) -> int:
	# (500 + 20 * capture level) * (1 + 0.2 * invested points), exactly.
	return (100 + 4 * original_level(pet)) * (5 + spent(pet))


static func ready(pet: Dictionary) -> bool:
	return pet.get("hp", 0) > 0 and Game.data.monsters.has(pet.get("kind", "")) and spent(pet) < LIMIT and int(pet.get("experience", 0)) >= cost(pet)


static func available() -> bool:
	for pet: Dictionary in Game.social.pets():
		if ready(pet):
			return true
	return false


static func maximum(pet: Dictionary) -> int:
	return int(Game.data.monsters[pet.kind].max) + int(pet.get("growth", {}).get("vit", 0)) * 4


static func stats(pet: Dictionary, weapon: String) -> Dictionary:
	var base := Game.monster_stats(pet.kind, weapon)
	if not pet.has("growth"):
		return base
	var result := base.duplicate()
	var a: Dictionary = base.attributes.duplicate()
	result.attributes = a
	for key: String in ATTRIBUTES:
		a[key] += int(pet.growth.get(key, 0))
	# Apply only the crossed strength thresholds. The base already includes
	# innate traits, the weapon and all other worn equipment.
	result.damage += floori(a.str / 4.0) - floori(base.attributes.str / 4.0)
	result.max = maximum(pet)
	result.level = original_level(pet) + spent(pet)
	return result


static func owned(pet: Dictionary) -> bool:
	for entry: Dictionary in Game.social.pets():
		if is_same(pet, entry):
			return true
	return false


static func rename_pet(pet: Dictionary, proposed: String, in_city: bool) -> bool:
	var title := proposed.strip_edges()
	if not in_city or title.is_empty() or title.length() > 8 or not owned(pet):
		return false
	for i in title.length():
		if title.unicode_at(i) < 32 or title[i] in ["[", "]"]:
			return false
	Game.raid.keep_expired_roster()
	pet.name = title
	return true


static func train(pet: Dictionary, key: String) -> bool:
	if key not in ATTRIBUTES or not owned(pet) or not ready(pet):
		return false
	Game.raid.keep_expired_roster()
	var initial := original_level(pet)
	pet.experience = int(pet.experience) - cost(pet)
	pet.captureLevel = initial
	var g: Dictionary = pet.get_or_add("growth", {})
	g[key] = int(g.get(key, 0)) + 1
	pet.level = initial + spent(pet)
	if key == "vit":
		pet.hp = mini(maximum(pet), int(pet.hp) + 4)
	if spent(pet) >= LIMIT:
		pet.experience = 0
	Game.personal_notice_changed.emit("companions")
	return true


static func stage(pet: Dictionary) -> int:
	var bond: int = pet.get("bond", 0)
	return 3 if bond >= 90 else (2 if bond >= 50 else (1 if bond >= 25 else 0))


# A contact belongs to this enemy life only. Multiple attacks and damage
# received from the same foe count once, regardless of who lands the kill.
static func contact(field: Control, enemy: Dictionary, pet: Dictionary) -> void:
	if field.testing or enemy.is_empty() or not pet.has("record") or pet.owner_id != "player" or pet.hp <= 0:
		return
	var id: int = pet.record.petId
	enemy.get_or_add("pet_contacts", {})[id] = true
	field.pet_participants[id] = true


static func reward(enemy: Dictionary, xp: int) -> void:
	if not enemy.has("pet_contacts"):
		return
	var ids: Dictionary = enemy.pet_contacts
	enemy.erase("pet_contacts")
	if xp <= 0:
		return
	var changed := false
	for pet: Dictionary in Game.social.pets():
		if ids.has(pet.petId) and pet.hp > 0 and spent(pet) < LIMIT:
			var before := ready(pet)
			pet.experience = int(pet.get("experience", 0)) + floori(xp / 5.0)
			if not before and ready(pet):
				changed = true
	if changed:
		Game.personal_notice_changed.emit("companions")


static func homecoming(participants: Dictionary) -> String:
	var day := int(Game.player.elapsedDays)
	var messages := PackedStringArray()
	var greet := ""
	for pet: Dictionary in Game.social.pets():
		if not participants.has(pet.get("petId", 0)) or pet.hp <= 0:
			continue
		var caption: String = pet.get("name", Game.data.monsters[pet.kind].name)
		if pet.get("bondDay", -1) != day and pet.get("bond", 0) < 100:
			pet.bondDay = day
			pet.bond = int(pet.get("bond", 0)) + 1
			messages.append("%s +1 (%s)" % [caption, STAGES[stage(pet)]])
		if stage(pet) >= 2 and greet.is_empty():
			greet = caption
	if not messages.is_empty():
		Game.add_activity("return", "몬스터 친밀도", ", ".join(messages))
	return greet
