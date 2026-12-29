extends RefCounted

const CHARM_STEP := 12
const MAX_PETS := 3


static func capacity(charm: int) -> int:
	return clampi(int(charm / CHARM_STEP), 0, MAX_PETS)


# Gate new captures only. An older roster can exceed the current allowance.
static func taming_block() -> String:
	var count := Game.social.pets().size()
	if count >= MAX_PETS:
		return "길들인 몬스터의 보유 한도는 최대 %d마리입니다." % MAX_PETS
	if count >= capacity(Game.player.attributes.cha):
		return "매력 %d부터 몬스터를 %d마리까지 길들일 수 있습니다." % [(count + 1) * CHARM_STEP, count + 1]
	return ""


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
