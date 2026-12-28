extends RefCounted

const Formation := preload("res://scripts/party_formation.gd")


func run(suite: SceneTree) -> void:
	var game: Node = suite.game
	var original: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.player = original.duplicate(true)
	var p: Dictionary = game.player
	p.party = {"members":["루크", {"id":"theoreon", "name":"디오렌"}, {"id":"silverstella", "name":"실버스텔라"}]}
	p.companions = [{"kind":"wolf", "hp":67}]
	p.npcCompanions = {"luke":[{"kind":"wolf", "hp":55}]}
	var members: Dictionary = p.party.duplicate(true)
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions.filter(func(r): return r.id == "grassland")[0]
	field.size = Vector2(1920, 1080)
	suite.root.add_child(field)
	field.set_process(false)
	field.enemies.clear()
	var actors: Array = field.party.actors
	var pets: Array = field.field_companions
	suite.check(actors.size() == 3 and actors[0].id == "luke" and pets.size() == 2, "old and new party IDs plus pets")
	var occupied := PackedVector2Array([field.position_on_map])
	for actor: Dictionary in actors + pets:
		suite.check(field._passable(actor.at) and not occupied.has(actor.at), "party has separate walkable entry points")
		occupied.append(actor.at)
	for i in 240:
		field.position_on_map.x += 2.5
		field.clock += 1.0 / 60
		field._tick_companions(1.0 / 60, 150)
	for i in 3:
		var back: Vector2 = Formation.DIAMOND[i]
		var target: Vector2 = field.position_on_map + Vector2(-back.x, back.y)
		suite.check(actors[i].at.distance_to(target) <= 15, "diamond slot %d" % i)
	occupied.clear()
	for actor: Dictionary in actors + pets:
		occupied.append(actor.at)
	for i in 60:
		field.clock += 1.0 / 60
		field._track_aim(Vector2(0 if i % 2 == 0 else 1800, 430))
		field._tick_companions(1.0 / 60, 150)
	for i in occupied.size():
		suite.check(occupied[i].is_equal_approx((actors + pets)[i].at), "aim alone does not rotate formation")
	for step: Array in [[80,1.0], [81,1.2], [160,1.2], [161,1.4], [300,1.4], [301,1.6]]:
		suite.check(Formation.speed_factor(step[0]) == step[1], "catch-up distance %d" % step[0])
	_transfer(suite, field)
	field._finish()
	field.free()
	suite.check(p.party == members and p.companions.is_empty() and p.npcCompanions.luke.is_empty(), "fallen pets are gone from both rosters, human members stay")
	game.player = original
	game.log_entries.assign(journal)


func _transfer(suite: SceneTree, field: Control) -> void:
	var leader: Dictionary = field.party.actors[0]
	var wolf: Dictionary = field.field_companions[1]
	leader.hp = 2
	leader.mp = 1
	leader.sp = 3
	field._hurt_companion(field.field_companions[0], 100)
	field._hurt_companion(wolf, 7)
	field._apply_poison(wolf, "test")
	field._apply_bleed({}, "test")
	field.stun_party_member(wolf, field.clock + 1)
	field.skills.dodge_until = field.clock + 0.5
	var poison: Dictionary = wolf.poison.duplicate()
	for index in [1, 0]:
		field._enter_floor(index, index == 0)
		suite.check(field.field_companions.size() == 1 and field.companion_hp[0] == 0, "fallen pet stays down")
		wolf = field.field_companions[0]
		suite.check(wolf.roster_index == "luke:0" and wolf.hp == 48 and wolf.poison == poison
			and wolf.stun_until == field.clock + 1, "same species retains per-owner damage and status")
		suite.check(not field.player_bleed.is_empty() and field.skills.dodge_until == field.clock + 0.5,
			"transfer preserves timed player effects")
		suite.check(is_same(leader, field.party.actors[0]) and [leader.hp, leader.sp, leader.mp] == [2, 3, 1],
			"transfer retains the same NPC and resources")
	field._hurt_companion(wolf, 100)
	field._enter_floor(1, false)
	suite.check(field.field_companions.is_empty(), "fallen NPC pet stays down")
