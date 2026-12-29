extends RefCounted

# Uses the isolated journey and storage of smoke.test_raid().
func run(s: SceneTree) -> void:
	var game: Node = s.game
	var raid = game.raid
	var stats := {"vit":10, "str":10, "agi":10, "end":10, "for":10, "int":5, "cha":36, "luk":5}
	game.start({"name":"레온", "age":20, "gender":0, "skin":1, "eye":1, "armor":"Shirt",
		"hair":1, "color":0, "attributes":stats, "weapon":s.adventure.sheet.weapons.TrainingSword}, 1, 3978)
	game.player.adventurerRank = "G"
	var locals: Array = game.npc_roster(1)
	var teams: Dictionary = game.npc_party_index(locals)
	var singles := locals.filter(func(npc): return not teams.has(npc.id))
	var team: Array = teams.values()[0].map(func(npc): return npc.id)
	var companion: Dictionary = singles[0]
	var guest: String = singles[1].id
	var volunteer: String = singles[2].id
	game.player.party = {"members":[{"id":companion.id, "name":companion.name}]}
	var owned: Dictionary = game.player.npcCompanions
	var pet := {"kind":"slime", "hp":8}
	owned[companion.id] = [pet.duplicate(), pet.duplicate(), pet.duplicate()]
	owned[guest] = [pet.duplicate(), pet.duplicate()]
	owned[volunteer] = [pet.duplicate()]
	owned[team[-1]] = [pet.duplicate(), pet.duplicate()]
	s.check(raid.start() and raid.join() and raid.state.allies == [companion.id],
		"three pets do not disqualify an existing player companion")
	# Leave only the two solos, the player's ally and one NPC team in the draw.
	var reserved := locals.map(func(npc): return npc.id).filter(func(id):
		return id not in [companion.id, guest, volunteer] and id not in team)
	var rng := RandomNumberGenerator.new()
	s.check(raid.Muster.recruit(reserved, rng) == [volunteer], "one pet allowed and two pets block a guest")
	reserved.append(volunteer)
	s.check(raid.Muster.recruit(reserved, rng).is_empty(), "ineligible member blocks the whole external party")
	owned[team[-1]].pop_back()
	s.check(raid.Muster.recruit(reserved, rng) == team, "external party returns together after pet loss")
	owned[team[-1]].append(pet.duplicate())

	# Simulate a registration from before the restriction. Keep identities,
	# arrival order, the deadline, and a previously earned departure.
	raid.state.npcs = [guest, volunteer] + team
	var partial: Dictionary = raid.state.duplicate(true)
	raid.restore_enrollment()
	s.check(raid.state.npcs == [volunteer] and raid.count() == 3, "partial raids resume normal recruitment")
	game.player.raid = partial.duplicate(true)
	while raid.recruit():
		pass
	raid.acknowledge("ready")
	s.check(raid.depart(), "legacy departure snapshot")
	var deadline: int = raid.state.deadline
	s.check(game.save_slot(3) == OK and game.load_slot(3), "legacy raid loads with blocked volunteers")
	var first: Array = raid.state.npcs.duplicate()
	s.check(raid.can_enter() and raid.valid(game.player) and raid.state.deadline == deadline
		and raid.state.allies == [companion.id] and first[0] == volunteer and guest not in first
		and not team.any(func(id): return id in first), "eligible substitutes preserve standby and player party")
	s.check(game.load_slot(3) and raid.state.npcs == first, "reloading an old roster yields the same substitutes")
	s.check(game.save_slot(3) == OK and game.load_slot(3) and raid.state.npcs == first, "migration is idempotent")
	game.player.raid = partial.duplicate(true)
	raid.shorten(0)
	var archived: Array = raid.state.npcs.duplicate()
	raid.restore_enrollment()
	s.check(raid.state.status == "expired" and raid.state.npcs == archived and guest in archived, "expired rosters preserve their original history")
