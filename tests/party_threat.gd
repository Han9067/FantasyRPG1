extends RefCounted

const Threat := preload("res://scripts/field_threat.gd")
const Orders := preload("res://scripts/party_orders.gd")
const START := Vector2(1340, 940)
var f: Control
var luke: Dictionary
var lia: Dictionary
var pet: Dictionary
var other: Dictionary


func run(suite: SceneTree) -> void:
	var game: Node = suite.game
	var original: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.player = original.duplicate(true)
	var p: Dictionary = game.player
	p.party = {"members":["루크", "리아", "실버스텔라"]}
	p.erase("npcResources")
	p.companions = [{"kind":"wolf", "hp":80}]
	p.npcCompanions = {"luke":[{"kind":"wolf", "hp":80}]}
	p.hp = game.stats().hp
	f = load("res://scripts/expedition.gd").new()
	f.size = Vector2(1920, 1080)
	f.region = game.data.regions.filter(func(r): return r.id == "grassland")[0]
	suite.root.add_child(f)
	f.set_process(false)
	f.position_on_map = START
	luke = f.party.actors[0]
	lia = f.party.actors[1]
	pet = f.field_companions[0]
	other = f.field_companions[1]
	_scoring(suite)
	_guard(suite)
	_protection(suite)
	_contacts(suite)
	_transfer(suite)
	f.free()
	game.player = original
	game.log_entries.assign(journal)


func _reset() -> void:
	f.enemies.clear()
	f.shots.clear()
	f.venom_shots.clear()
	f.party.orders = Orders.new()
	f.clock += 12.0
	luke.at = START + Vector2(100, 0)
	lia.at = START + Vector2(0, -120)
	f.party.actors[2].at = START + Vector2(0, 250)
	pet.at = START + Vector2(100, 90)
	other.at = START + Vector2(160, 0)
	for actor: Dictionary in [luke, lia, pet, other]:
		actor.erase("focus")
		actor.order = Orders.State.FOLLOW
		actor.hp = actor.get("max_hp", 80)
	luke.sp = 80.0
	luke.spRecovering = false
	luke.erase("taunt_ready")


func _engage(offset: Vector2, kind := "wolf", weapon := "", boss := false) -> Dictionary:
	var foe: Dictionary = f._spawn(kind, START + offset, weapon, boss)
	foe.hp = 5000
	f.enemies.append(foe)
	f._engage(foe)
	f.party.orders.contact(f, foe, f.party.orders.epoch)
	f.threat.review(f, foe)
	return foe


func _scoring(s: SceneTree) -> void:
	_reset()
	var a := _engage(Vector2(60, 0))
	var b := _engage(Vector2(84, 45))
	var c := _engage(Vector2(144, 20))
	var passive: Dictionary = f._spawn("wolf", START + Vector2(180, 0))
	f._tick_enemy(passive, 0.0)
	s.check(passive.behavior != f.Behavior.CHASE, "NPCs or pets passing nearby do not pull")
	f.npc_weapon_hit(luke, a, luke.combat.attacks[0])
	f._hit(b, 12, false, 1.0, true, -1, pet)
	f._hit(c, 12, false, 1.0, true, -1, other)
	f._deal_damage(b, 100, f.DamageKind.STATUS)
	s.check(b.pursuit.hits.size() == 1, "periodic damage never impersonates a direct attacker")
	for i in 5:
		f.clock += 0.25
		for foe in [a,b,c]:
			f.threat.review(f, foe)
	s.check(Threat.current(a) == "player", "minimum hold of 1.5s")
	f.clock += 0.25
	for foe in [a,b,c]:
		f.threat.review(f, foe)
	s.check(Threat.current(a) == "luke" and Threat.current(b) == "pet:0" and Threat.current(c) == "pet:luke:0",
		"three identical enemies choose the NPC and the two owners' wolves independently")
	f.clock += 4.1
	f.threat.review(f, a)
	s.check(a.pursuit.hits.is_empty() and Threat.current(a) == "luke", "expired damage and nearest alone do not cause oscillation")
	f._hit(a, 40, false)
	for i in 2:
		f.clock += 0.25
		f.threat.review(f, a)
	s.check(Threat.current(a) == "luke", "no change before half-second lead")
	f.clock += 0.25
	f.threat.review(f, a)
	s.check(Threat.current(a) == "player", "sustained threat changes the target")
	pet.hp = 0
	f.threat.review(f, b)
	s.check(Threat.current(b) != "pet:0", "dead target replaced before next scheduled review")
	f._reset_behavior(c)
	s.check(not c.has("pursuit"), "respawn cannot inherit old threat")


func _guard(s: SceneTree) -> void:
	_reset()
	var a := _engage(Vector2(64, 8))
	var b := _engage(Vector2(30, -12))
	var boss := _engage(Vector2(118, 5), "hobgoblin", "", true)
	var far := _engage(Vector2(261, 0))
	var protected := _engage(Vector2(75, 0))
	f.party.orders.protect(f, protected)
	var stray: Dictionary = f._spawn("wolf", START + Vector2(83, 0))
	f.enemies.append(stray)
	var skills: Array = luke.skills
	s.check(Threat.taunt_level(luke) == 4, "Luke retains his actual level")
	for invalid: Array in [[], [{"id":"taunt","level":0}], [{"id":"dash","level":4}]]:
		luke.skills = invalid
		f._tick_companions(0.0)
		s.check(luke.sp == 80 and not luke.has("taunt_ready") and not a.has("taunt_until"), "gear alone cannot grant Taunt")
		f.clock += 0.25
	luke.skills = skills
	var shield: String = luke.equipment.right
	luke.equipment.erase("right")
	f._tick_companions(0.0)
	s.check(not a.has("taunt_until"), "no shield")
	luke.equipment.right = shield
	luke.hp = 30
	f.clock += 0.25
	f._tick_companions(0.0)
	s.check(not a.has("taunt_until"), "guard below 40 percent")
	luke.hp = 88
	luke.sp = 1
	f.clock += 0.25
	f._tick_companions(0.0)
	s.check(not a.has("taunt_until"), "insufficient stamina")
	luke.sp = 80
	luke.stun_until = f.clock + 0.4
	f.clock += 0.25
	f._tick_companions(0.0)
	s.check(not a.has("taunt_until"), "stunned guard")
	f.clock += 0.25
	f._tick_companions(0.0)
	s.check(Threat.current(a) == "luke" and Threat.current(b) == "luke" and a.get("taunt_until") == f.clock + 3,
		"one automatic Taunt diverts two active enemies")
	s.check(luke.sp == 80 - f.skills.resource_cost(s.game.data.active.taunt, 4) and luke.get("taunt_ready") == f.clock + 8,
		"only one SP cost and cooldown per cast")
	for ignored in [boss, far, protected, stray]:
		s.check(not ignored.has("taunt_until"), "no boss, distant, protected or idle targets")
	f._hit(a, 100, false)
	f.party.orders.toggle(f)
	f.clock += 2.9
	f._tick_companions(0.0)
	f.threat.review(f, a)
	s.check(Threat.current(a) == "luke" and f.party.orders.rally, "G recalls allies without clearing an active lock")
	f.clock += 0.11
	f.threat.review(f, a)
	f.threat.review(f, b)
	s.check(not a.has("taunt_until") and a.guard_after > f.clock, "two-second guard grace after expiration")
	f.clock += 0.51
	f.threat.review(f, a)
	s.check(Threat.current(a) == "player", "damage during Taunt still counts")
	f.threat.lock(f, b, "luke", 3)
	luke.hp = 0
	f.threat.review(f, b)
	s.check(not b.has("taunt_until") and Threat.current(b) != "luke", "fallen caster releases Taunt immediately")
	f.provoke(boss, 3.0)
	s.check(not boss.has("pursuit") and boss.has("taunt_until"), "manual Taunt keeps existing boss behavior")


func _contacts(s: SceneTree) -> void:
	_reset()
	var wolf := _engage(Vector2(22, 0))
	var start_hp: int = s.game.player.hp
	f._tick_enemy(wolf, 0.0)
	f.threat.lock(f, wolf, "luke", 3.0)
	f.clock += 0.11
	f._tick_enemy(wolf, 0.11)
	s.check(s.game.player.hp < start_hp and luke.hp == 88, "a committed strike does not bend toward a taunter")
	wolf.at = luke.at - Vector2(24,0)
	wolf.cooldown = 0.0
	var after: int = s.game.player.hp
	f.clock += 0.25
	f._tick_enemy(wolf, 0.25)
	f.clock += 0.11
	f._tick_enemy(wolf, 0.11)
	s.check(luke.hp < 88 and s.game.player.hp == after, "next attack hits the guard")
	var goblin := _engage(Vector2(130,0), "goblin", "axe")
	f.threat.lock(f, goblin, "luke", 3)
	var guard_hp: int = luke.hp
	for i in 28:
		f.clock += 1.0 / 60
		f._tick_enemy(goblin, 1.0 / 60)
	s.check(luke.hp < guard_hp and s.game.player.hp == after, "weapon sweep contacts NPC bounds")
	var bow := _engage(Vector2(290,0), "bandit", "bow")
	f.threat.lock(f, bow, "luke", 3)
	other.at = START + Vector2(150, 90)
	for i in 21:
		f.clock += 1.0 / 60
		f._tick_enemy(bow, 1.0 / 60)
	s.check(f.shots.size() == 1 and bow.at == START + Vector2(290,0), "taunted archer stops within range and fires")
	guard_hp = luke.hp
	f._tick_shots(0.7)
	s.check(luke.hp < guard_hp and s.game.player.hp == after and f.shots.is_empty(), "arrow hits first body only")
	other.at = START + Vector2(185,0)
	bow.humanoid.aim = Vector2.LEFT
	f._fire_monster_arrow(bow)
	f._tick_shots(0.7)
	s.check(other.hp < 80 and pet.hp == 80, "NPC pet can intercept a shot")
	other.at.y += 110
	var spider := _engage(Vector2(220,0), "giant_spider")
	f.threat.lock(f, spider, "luke", 3)
	f.clock += 0.5
	f._tick_enemy(spider,0.5)
	s.check(spider.animal_skills.target == luke.at, "spider aims at the current taunter")
	f.clock += 0.81
	f._tick_enemy(spider,0.81)
	f.clock += 0.31
	f._tick_venom()
	s.check(not luke.get("poison", {}).is_empty(), "spit can hit and poison an NPC")
	guard_hp = luke.hp
	f.clock += 1.1
	f._tick_companions(0.01)
	s.check(luke.hp < guard_hp, "NPC periodic damage uses the member's own maximum HP")
	s.game.player.hp = start_hp


func _transfer(s: SceneTree) -> void:
	_reset()
	var foe := _engage(Vector2(55,0))
	f.threat.lock(f, foe, "luke", 3.0)
	f._enter_floor(1, false)
	s.check(not foe.has("pursuit") and not foe.has("taunt_until") and not foe.has("guard_after"),
		"leaving a floor discards hostile targets and locks")
	s.check(is_same(f.threat.units["pet:0"], f.field_companions[0]) and not is_same(pet, f.threat.units["pet:0"]),
		"current floor binds fresh pet dictionaries")


func _protection(s: SceneTree) -> void:
	_reset()
	var lone := _engage(Vector2(80,0))
	var skills: Array = luke.skills
	luke.skills = []
	f.threat.lock(f, lone, luke.id, 3.0)
	s.check(not lone.has("taunt_until"), "even a direct guard request requires the actual skill")
	luke.skills = skills
	f.threat.record(f, lone, lia, 30)
	for i in 6:
		f.clock += 0.25
		f.threat.review(f, lone)
	f._tick_companions(0.0)
	s.check(Threat.current(lone) == "luke" and lone.has("taunt_until"), "protect ranged companion from a single melee attacker")
	var deadline: float = lone.taunt_until
	luke.erase("taunt_ready")
	f.clock += 0.25
	f._tick_companions(0.0)
	s.check(lone.taunt_until == deadline and not luke.has("taunt_ready"), "no refreshing an active lock")
	var cast_hp: int = s.game.player.hp
	s.game.player.hp = 1
	f.threat.record(f, lone, {}, 200)
	f.clock = deadline
	f.threat.review(f, lone)
	f.clock += 0.6
	f.threat.review(f, lone)
	f._tick_companions(0.0)
	s.check(Threat.current(lone) == "player" and not lone.has("taunt_until"), "grace blocks another guard even when a victim is in danger")
	f.clock = deadline + 2.01
	f._tick_companions(0.0)
	s.check(Threat.current(lone) == "luke", "one attacker can trigger Taunt against a wounded player after grace")
	s.game.player.hp = cast_hp
	_reset()
	var a := _engage(Vector2(60, 0))
	var b := _engage(Vector2(85, 0))
	var prior_gear: Dictionary = lia.equipment
	var prior_skills: Array = lia.skills
	lia.equipment = luke.equipment.duplicate()
	lia.skills = skills.duplicate(true)
	lia.at = START + Vector2(40, 0)
	luke.hp = 65
	f._tick_companions(0.0)
	s.check(Threat.current(a) == "lia" and Threat.current(b) == "lia" and not luke.has("taunt_ready"),
		"healthier guard casts alone and the other guard retains SP")
	lia.equipment = prior_gear
	lia.skills = prior_skills
	_reset()
	a = _engage(Vector2(60, 0))
	b = _engage(Vector2(85, 0))
	f.party.orders.toggle(f)
	f._tick_companions(0.0)
	s.check(not a.has("taunt_until") and not b.has("taunt_until"), "no new casts after G")
	f.party.orders.toggle(f)
	f.party.orders.contact(f, a, f.party.orders.epoch)
	f.party.orders.contact(f, b, f.party.orders.epoch)
	f.party.orders._withdraw_until = f.clock + 3.0
	f._tick_companions(0.0)
	s.check(not a.has("taunt_until") and not b.has("taunt_until"), "no new casts during flight")
