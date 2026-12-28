extends RefCounted

const Growth := preload("res://scripts/pet_growth.gd")
const FieldFixture := preload("res://tests/party_care.gd")


func run(s: SceneTree) -> void:
	var game: Node = s.game
	var old: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	var p := old.duplicate(true)
	game.player = p
	p.party = {"members":["루크"]}
	p.companions = [{"kind":"wolf","hp":80,"name":"별"}, {"kind":"wolf","hp":80,"name":"별"}]
	p.npcCompanions = {"luke":[{"kind":"wolf","hp":80,"experience":5000}]}
	p.erase("raid")
	p.erase("npcResources")
	game.Pets.prepare(p)
	game.mark_read("companions")
	var first: Dictionary = p.companions[0]
	var twin: Dictionary = p.companions[1]
	var foreign: Dictionary = p.npcCompanions.luke[0]
	s.check(not Growth.train(foreign,"vit") and not Growth.rename_pet(foreign,"새별",true), "NPC-owned pets remain read-only")
	s.check(not Growth.rename_pet(first,"별",false) and not Growth.rename_pet(first,"  ",true) and not Growth.rename_pet(first,"123456789",true), "only valid town names")
	s.check(Growth.rename_pet(first," 새별 ",true) and first.name == "새별" and twin.name == "별", "name belongs to one pet")
	s.check(Growth.cost(first) == 1360 and not Growth.train(first,"vit"), "level 43 wolf cost, no free growth")
	var f := FieldFixture.new()._enter(s)
	var ally: Dictionary = f.field_companions[0]
	var other: Dictionary = f.field_companions[1]
	var foe: Dictionary = f._spawn("boar", ally.at)
	f.enemies.append(foe)
	first.experience = 1359
	var xp: int = p.experience
	f._hit(foe,10,false,1.0,true,-1,ally)
	s.check(f.combat_log.rows.back().parts[0].begins_with("새별"), "pet name in combat log")
	f._hit(foe,10000,false,1.0,true,-1,ally)
	var gain: int = game.kill_xp("boar")
	s.check(p.experience == xp + gain and first.experience == 1359 + floori(gain / 5.0) and not twin.has("experience"), "one reward per combatant, no XP siphon")
	game.mark_read("companions")
	s.check(game.has_personal_notice("companions") and not Growth.train(first,"luk"), "growth notice remains while affordable")
	s.check(Growth.train(first,"vit") and first.hp == 84 and first.level == 44 and Growth.cost(first) == 1632, "spend once on vitality")
	f.apply_pet_growth(first)
	s.check(ally.hp == 84 and ally.combat.max == 84 and f.skills.heal_limit(ally) == 84 and other.combat.max == 80 and not game.has_personal_notice("companions"), "healing, UI and cloned stats")
	var tanked: Dictionary = f._spawn("slime", other.at)
	f.enemies.append(tanked)
	f._source = tanked
	f._hit_companion(other, tanked.combat, 1)
	f._source = {}
	f._hit(tanked,10000,false)
	s.check(twin.get("experience",0) == floori(game.kill_xp("slime") / 5.0), "surviving a hit earns participation")
	first.bond = 24
	f._finish()
	f.free()
	s.check(first.bond == 25 and twin.bond == 1 and Growth.stage(first) == 1, "bond for safe return")
	var contacts := {}
	contacts[first.petId] = true
	Growth.homecoming(contacts)
	s.check(first.bond == 25, "one per calendar day")
	p.elapsedDays += 1
	f = FieldFixture.new()._enter(s)
	f.pet_participants[first.petId] = true
	f._finish("구조")
	f.free()
	s.check(first.bond == 25, "no bond for rescue")
	first.bond = 99
	Growth.homecoming(contacts)
	p.elapsedDays += 1
	Growth.homecoming(contacts)
	s.check(first.bond == 100 and Growth.stage(first) == 3, "bond cap")
	first.experience = 1000000
	for i in 19:
		s.check(Growth.train(first, "str" if i < 4 else "agi"), "train to cap")
	var stats := Growth.stats(first,"")
	s.check(first.level == 63 and not Growth.train(first,"vit") and not Growth.ready(first), "twenty increases only")
	s.check(stats.damage == 13 and stats.attributes.agi == 35 and game.data.monsters.wolf.attributes.agi == 20 and game.data.monsters.wolf.damage == 12, "no growth of wild species")
	var cloned := first.duplicate(true)
	s.check(game._prepare_pets([cloned]) and cloned == first, "load grown HP above wild max")
	cloned.growth.str = 99
	s.check(not game._prepare_pets([cloned]), "reject corrupted growth")
	first.hp = 42
	game.Pets.restore(first)
	s.check(first.hp == 84, "inn restores increased maximum")
	f = FieldFixture.new()._enter(s,true)
	f._finish()
	f.free()
	s.check(first.hp == 84 and first.bond == 100, "test arena isolation")
	game.player = old
	game.log_entries.assign(journal)
