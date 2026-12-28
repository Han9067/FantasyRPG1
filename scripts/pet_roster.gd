extends RefCounted

# IDs survive a removal, sorting, a floor change, dismissal and re-recruitment.
# Old saves contain capture HP, not the last combat HP. Restore it only on migration.
static func prepare(saved: Dictionary, migrate := false) -> void:
	var groups: Array = saved.get("npcCompanions", {}).values()
	groups.append(saved.get("companions", []))
	var next := maxi(1, int(saved.get("nextPetId", 1)))
	for group: Array in groups:
		for pet: Dictionary in group:
			if pet.get("petId") is int:
				next = maxi(next, pet.petId + 1)
	var seen := {}
	for group: Array in groups:
		for pet: Dictionary in group:
			var id: Variant = pet.get("petId")
			if not id is int or id <= 0 or seen.has(id):
				if migrate and not saved.has("nextPetId") and not pet.has("petId"):
					restore(pet)
				pet.petId = next
				next += 1
			seen[pet.petId] = true
	saved.nextPetId = next


static func restore(pet: Dictionary) -> void:
	var kind: String = pet.get("kind", "")
	if Game.data.monsters.has(kind):
		pet.hp = Game.PetGrowth.maximum(pet)


static func capture(record: Dictionary) -> void:
	record.petId = Game.player.get("nextPetId", 1)
	Game.player.nextPetId = record.petId + 1
	Game.player.get_or_add("companions", []).append(record)


static func lose(owner: String, id: int) -> bool:
	var pets := Game.social.pets(owner)
	for i in pets.size():
		if pets[i].get("petId") != id:
			continue
		if owner == "player":
			Game.raid.remove_pet(i)
		pets.remove_at(i)
		if owner == "player":
			Game.personal_notice_changed.emit("companions")
		return true
	return false
