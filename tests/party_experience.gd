extends RefCounted

const Fixture := preload("res://tests/party_care.gd")
const Profiles := preload("res://scripts/companion_profiles.gd")


func run(s: SceneTree) -> void:
	var game: Node = s.game
	var old: Dictionary = game.player
	var log_before: Array = game.log_entries.duplicate()
	var p := old.duplicate(true)
	game.player = p
	p.party = {"members":["루크", "리아", "실버스텔라"]}
	p.companions = [{"kind":"wolf", "hp":80}]
	for key in ["npcResources", "npcExperience", "npcCompanions", "raid"]:
		p.erase(key)
	var f := Fixture.new()._enter(s)
	var first: Dictionary = f.party.actors[0]
	var gained := 0
	var start: int = p.experience
	s.check(Profiles.profile(game.social.member_rows()[0]).experience == 0 and not p.has("npcExperience"),
		"opening an old party profile does not write progress")
	f._party_command(f.FieldParty.Orders.Command.STOP)
	f._hurt_companion(f.party.actors[1], 10000)
	for kind: String in ["slime", "goblin", "hobgoblin"]:
		var enemy: Dictionary = f._spawn(kind, f.position_on_map + Vector2.RIGHT * 60, "", kind == "hobgoblin")
		f.enemies.append(enemy)
		if kind == "slime":
			f._hit(enemy, 10000, false, 1.0, true, -1, first)
		elif kind == "goblin":
			f._deal_damage(enemy, 10000, f.DamageKind.STATUS)
		else:
			f._hit(enemy, 10000, false)
		f._deal_damage(enemy, 10000)
		gained += game.kill_xp(kind)
		s.check(p.experience == start + gained and p.npcExperience.size() == 3, "one full party award for " + kind)
		for member in f.party.actors:
			s.check(p.npcExperience[member.id] == gained, "same XP for every expedition member " + member.id)
	s.check(Profiles.profile(game.social.member_rows()[0], first).experience == gained
		and not p.companions[0].has("experience"), "NPC profile and separate pet participation")
	game.gain_experience(150)
	s.check(p.npcExperience.luke == gained, "non-kill rewards stay personal")
	f._finish()
	f.free()
	# A knocked-out member stays in town next trip. Reordering cannot move XP.
	p.party.members.reverse()
	f = Fixture.new()._enter(s)
	var wolf: Dictionary = f._spawn("wolf", f.position_on_map)
	f.enemies.append(wolf)
	f._deal_damage(wolf, 10000)
	s.check(f.party.actors.size() == 2 and p.npcExperience.luke == gained + game.kill_xp("wolf")
		and Profiles.profile(game.social.member_rows()[1]).experience == gained,
		"only deployed party members accrue new kills, linked by NPC ID")
	f._finish()
	f.free()
	var saved: Dictionary = p.npcExperience.duplicate()
	f = Fixture.new()._enter(s, true)
	var test_boss: Dictionary = f._spawn("slime_king", f.position_on_map, "", true)
	f.enemies.append(test_boss)
	f._deal_damage(test_boss, 100000)
	s.check(game.player.npcExperience == saved, "the boss test gives no NPC XP")
	f._finish()
	f.free()
	for invalid: Variant in [-1, 1.2, "10"]:
		p.npcExperience.luke = invalid
		s.check(not game.social.Records.prepare(p, game.data.npcs), "reject malformed NPC XP")
	game.player = old
	game.log_entries.assign(log_before)
