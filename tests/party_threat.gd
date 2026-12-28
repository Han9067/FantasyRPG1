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
	_bosses(suite)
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


func _bosses(s: SceneTree) -> void:
	_reset()
	var p: Dictionary = s.game.player
	var original_hp: int = p.hp
	p.hp = s.game.stats().hp
	var wolf := _engage(Vector2(110, 0), "gray_wolf", "", true)
	var death := _engage(Vector2(100, 0), "death_knight", "", true)
	f.threat.record(f, death, lia, 200)
	f.threat.lock(f, death, "luke", 3.0)
	s.check(not death.has("pursuit") and not death.has("taunt_until"), "exclude the raid boss")
	# The same amount of damage would win at full weight but not at 70%.
	pet.at = START
	f.threat.record(f, wolf, {}, 30)
	f.threat.record(f, wolf, pet, 100)
	for i in 11:
		f.clock += 0.25
		f.threat.review(f, wolf)
	s.check(Threat.current(wolf) == "player" and wolf.pursuit.challenger == "", "pet damage alone is discounted")
	f.threat.record(f, wolf, pet, 200)
	for i in 3:
		f.clock += 0.25
		f.threat.review(f, wolf)
	s.check(Threat.current(wolf) == "player" and wolf.pursuit.challenger == "pet:0", "boss needs a sustained lead")
	f.clock += 0.25
	f.threat.review(f, wolf)
	s.check(Threat.current(wolf) == "pet:0", "a participating pet can draw a boss")
	pet.hp = 32
	luke.order = Orders.State.ENGAGE
	luke.hp = 43
	f.threat.auto_taunt(f)
	s.check(not wolf.has("taunt_until"), "under half HP guard saves his SP")
	luke.hp = 44
	f.clock += 0.25
	f.threat.auto_taunt(f)
	s.check(Threat.current(wolf) == "luke" and wolf.has("taunt_until"), "guard rescues a 40% pet with taunt")
	var until: float = f.clock + 3.0
	f.provoke(wolf, 3.0)
	s.check(Threat.current(wolf) == "luke" and wolf.taunt_until == until, "manual cast cannot overwrite boss lock")
	f.threat.record(f, wolf, lia, 600)
	f.clock = until
	f.threat.review(f, wolf)
	s.check(Threat.current(wolf) == "lia" and not wolf.has("taunt_until") and wolf.pursuit.hits.size() == 2,
		"boss reevaluates the last six seconds on expiry")
	f.clock += 4.999
	f.provoke(wolf, 3.0)
	s.check(not wolf.has("taunt_until"), "shared five second immunity")
	f.clock = until + 5
	f.provoke(wolf, 3.0)
	s.check(Threat.current(wolf) == "player" and wolf.taunt_until == f.clock + 3, "manual cast at immunity boundary")
	_reset()
	var boar := _engage(Vector2(140, 0), "redmane_boar", "", true)
	other.at = START + Vector2(440, 0)
	f.threat.record(f, boar, other, 100)
	for i in 9:
		if i == 6:
			f.threat.record(f, boar, other, 10) # Keep the 2s recent-hit bonus through the hold.
		f.clock += 0.25
		f.threat.review(f, boar)
	s.check(Threat.current(boar) == "player", "minimum boss retention")
	f.clock += 0.25
	f.threat.review(f, boar)
	s.check(Threat.current(boar) == Orders._key(other), "NPC-owned pet individually eligible")
	var rush = boar.animal_skills
	s.check(rush.try_skill(f, boar, 300) and rush.direction.x > 0, "charge aims at the pet")
	f.provoke(boar, 3)
	s.check(rush.direction.x > 0 and f.target_feet(boar) == START, "taunt preserves a committed charge lane")
	_reset()
	var queen := _engage(Vector2(80, 0), "queen_spider", "", true)
	f.threat.lock(f, queen, "luke", 3)
	var at: Vector2 = f.commit_aim(queen)
	luke.hp = 0
	f.clock += 0.1
	f.threat.review(f, queen)
	s.check(not queen.has("taunt_until") and Threat.current(queen) == "player" and f.cast_feet(queen) == at,
		"fallen guard releases pursuit without redirecting the attack")
	_reset()
	var king := _engage(Vector2(100, 0), "slime_king", "", true)
	var maximum: int = luke.hp
	king.king.begin(king.at, luke.at, f.clock, false)
	f.clock += 1.26
	f._tick_enemy(king, 0.01)
	s.check(luke.hp < maximum and lia.hp == lia.max_hp, "slime landing includes nearby NPCs only")
	_reset()
	# A projectile aimed at the player stops on the first ally in its path.
	var volley := _engage(Vector2(450, 0), "slime_king", "", true)
	luke.at = START + Vector2(280, 0)
	other.at = START + Vector2(180, 0)
	var logic = volley.king
	f.clock += 1.0
	s.check(logic.try_skill(volley.at, START, f.clock, false), "volley commits toward the player")
	logic.volley.watch(f)
	var stops: Array = logic.advance_volley(START, f.clock + 2.61, f)
	s.check(stops.size() == 5 and stops.all(func(hit): return is_same(hit.ally, luke)),
		"all five swept shots stop once on the closest NPC")
	_reset()
	var knight := _engage(Vector2(80, 0), "skeleton_knight", "", true)
	lia.at = START + Vector2(350, 0)
	luke.at = START + Vector2(20, 0)
	f.threat.record(f, knight, lia, 100)
	f.clock += 2.0
	f.threat.record(f, knight, lia, 1)
	f.threat.review(f, knight)
	f.clock += 0.8
	f.threat.review(f, knight)
	var blades = knight.technique.blades
	s.check(Threat.current(knight) == "lia" and blades.try_skill(f, knight, 270), "aimed knight volley tracks an archer")
	f.provoke(knight, 3)
	f.clock += 0.8
	blades.advance(f, knight)
	s.check(blades.directions[0].x > 0 and f.target_feet(knight) == START, "blade burst retains original aim")
	p.hp = original_hp
	f.position_on_map = START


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
		s.check(not ignored.has("taunt_until"), "no spillover to healthy boss fights, distant, protected or idle targets")
	f._hit(a, 100, false)
	f.party.orders.toggle(f)
	f.clock += 2.9
	f._tick_companions(0.0)
	f.threat.review(f, a)
	s.check(Threat.current(a) == "luke" and f.party.orders.rally, "F recalls allies without clearing an active lock")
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
	s.check(Threat.current(boss) == "player" and boss.has("taunt_until") and boss.guard_after == f.clock + 8, "player Taunt opens the shared boss immunity window")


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
