extends RefCounted

# Award pets once per journey, before assembling the initial NPC parties.
# Empty lists also record ownership history, including the last pet's death.
static func populate(world: Dictionary) -> void:
	if world.get("npcPetsAssigned", false):
		return
	var owned: Dictionary = world.get_or_add("npcCompanions", {})
	for npc: Dictionary in world.randomNpcs:
		if owned.has(npc.id):
			continue
		var gains: Dictionary = world.get("npcBags", {}).get(npc.id, {}).get("attributeGains", {})
		var charm: int = npc.attributes.cha + gains.get("cha", 0)
		var count := Game.Pets.capacity(charm)
		if count == 0:
			continue
		# Independent rolls make migration reproducible even before the first resave.
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(["npc_pets", npc.id, npc.name, npc.city])
		if count == 1 and rng.randf() >= (0.5 if charm < 15 else 0.75):
			continue
		var level: int = npc.level
		for gain: int in gains.values():
			level += gain
		var city: int = world.get("npcCities", {}).get(npc.id, npc.city)
		var pets := []
		for i in count:
			var kind := first_kind(city, level, rng.randi_range(1, 100)) if i == 0 else "slime"
			var species: Dictionary = Game.data.monsters[kind]
			pets.append({"kind":kind, "name":species.name, "level":int(species.level),
				"captureLevel":int(species.level), "hp":int(species.max), "experience":0, "bond":rng.randi_range(25, 50)})
		owned[npc.id] = pets
		teach(npc)
	Game.Pets.prepare(world)
	world.npcPetsAssigned = true


static func first_kind(city: int, level: int, roll: int) -> String:
	var kind := "slime"
	if roll <= 35:
		kind = "wolf"
	elif city == 6 and roll <= 60:
		kind = "swamp_slime"
	elif city == 10 and roll <= 50:
		kind = "mine_slime"
	return kind if level >= Game.data.monsters[kind].level else "slime"


static func teach(npc: Dictionary) -> void:
	var skills: Array = npc.get_or_add("skills", [])
	for entry in skills:
		if entry is Dictionary and entry.get("id") == "taming":
			if int(entry.get("level", 0)) < 1:
				entry.level = 1
			return
	skills.append({"id":"taming", "level":1})
