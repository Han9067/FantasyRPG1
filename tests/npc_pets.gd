extends RefCounted


func run(s) -> void:
	var g = s.game
	var original: Dictionary = g.player
	var journal: Array = g.log_entries.duplicate()
	var path: String = g.save_path
	g.save_path += ".npc-pets"
	var cities := []
	var special := 0
	var ids := {}
	for npc: Dictionary in original.randomNpcs:
		var pets: Array = g.social.pets(npc.id)
		if npc.get("trainer", false):
			s.check(npc.city not in cities and npc.adventurerRank in ["D", "C", "B"], "trainer location and rank")
			cities.append(npc.city)
			if npc.attributes.cha >= 36:
				special += 1
				s.check(npc.attributes.cha <= 40 and npc.adventurerRank in ["C", "B"], "rare trainer")
			else:
				s.check(npc.attributes.cha in range(24, 31), "normal trainer")
		var cap: int = g.Pets.capacity(npc.attributes.cha)
		s.check(pets.size() <= cap and (cap < 2 or pets.size() == cap and g.npc_is_solo(npc.id)), "pet count and party restriction")
		for i in pets.size():
			var pet: Dictionary = pets[i]
			s.check(pet.petId not in ids and pet.hp == g.PetGrowth.maximum(pet) and pet.experience == 0
				and pet.bond in range(25, 51) and pet.level <= npc.level, "pet starting state")
			ids[pet.petId] = true
			s.check(pet.kind == "slime" or i == 0 and (pet.kind == "wolf" or pet.kind == "swamp_slime" and npc.city == 6
				or pet.kind == "mine_slime" and npc.city == 10), "local weak pet species")
	s.check(cities.size() in [2, 3] and special <= 1, "trainer population")
	for city in [1, 6, 10]:
		var counts := {"slime":0, "wolf":0, "swamp_slime":0, "mine_slime":0}
		for roll in range(1, 101):
			counts[g.NpcPets.first_kind(city, 300, roll)] += 1
			s.check(g.NpcPets.first_kind(city, 10, roll) == "slime", "no overlevel pet")
		s.check(counts.wolf == 35 and counts.swamp_slime == (25 if city == 6 else 0)
			and counts.mine_slime == (15 if city == 10 else 0), "local pet odds")

	# Model an old save with a trained owner, an explicitly empty group and
	# a multi-pet candidate already in a party. Never rewrite a fixed party.
	g.player = original.duplicate(true)
	var p: Dictionary = g.player
	p.erase("npcPetsAssigned")
	var team: Array = p.npcParties[0]
	var a: Dictionary = g.social.person(team[0])
	var b: Dictionary = g.social.person(team[1])
	a.attributes.cha = 36
	b.attributes.cha = 24
	a.skills = a.skills.filter(func(skill): return skill.id != "taming")
	a.skills.append({"id":"taming","level":5})
	var c: Dictionary = p.randomNpcs.filter(func(n): return n.id != a.id and n.id != b.id)[0]
	c.attributes.cha = 36
	c.skills = []
	var pet := {"kind":"slime", "petId":9000, "hp":3, "name":"방울", "experience":31}
	p.npcCompanions = {a.id:[pet], b.id:[], "luke":[{"kind":"wolf", "hp":10, "name":"은빛"}]}
	var sheet: Array = g.data.npcs.duplicate(true)
	s.check(g.save_slot(1) == OK and g.load_slot(1), "load pre-assignment slot")
	s.check(g.player.npcParties == original.npcParties, "old parties retained")
	s.check(g.social.pets(a.id) == [pet] and g.social.pets(b.id).is_empty(), "old pets and empty group preserved")
	s.check(g.social.person(a.id).skills == a.skills, "old trained skill and equipment skills retained")
	s.check(g.social.person("luke").skills.has({"id":"taming","level":1}) and g.data.npcs == sheet, "unique pet owner learns without changing catalog")
	var assigned: Dictionary = g.player.npcCompanions.duplicate(true)
	s.check(g.social.pets(c.id).size() == 3 and g.social.person(c.id).skills.has({"id":"taming","level":1})
		and g.load_slot(1) and g.player.npcCompanions == assigned, "repeatable migration with new owner skill")
	for lost: Dictionary in assigned[c.id]:
		s.check(g.Pets.lose(c.id, lost.petId), "lost NPC pet")
	g.player.npcCompanions.erase(c.id)
	s.check(g.save_slot(1) == OK and g.load_slot(1) and g.social.pets(c.id).is_empty()
		and g.social.person(c.id).skills.count({"id":"taming","level":1}) == 1, "no refill or duplicate training after loss")
	s.clear_test_saves()
	g.save_path = path
	g.player = original
	g.log_entries.assign(journal)
