extends RefCounted

const Orders := preload("res://scripts/party_orders.gd")
const Formation := preload("res://scripts/party_formation.gd")
const STEP := 1.0 / 60.0


func _command(field: Control) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.physical_keycode = KEY_F
	field._unhandled_key_input(event)


func _walk(field: Control, direction: Vector2, ticks: int, firing := false) -> void:
	for i in ticks:
		var previous: Vector2 = field.position_on_map
		field.clock += STEP
		field.position_on_map += direction * 3.5
		if firing and i % 30 == 0:
			field.party.orders.offensive_input(field.clock)
		field.party.orders.moved(field, previous, STEP, false)
		field._tick_companions(STEP, 150)


func run(suite: SceneTree) -> void:
	var game: Node = suite.game
	var original: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.player = original.duplicate(true)
	var p: Dictionary = game.player
	p.party = {"members":["루크","리아","실버스텔라"]}
	p.companions = [{"kind":"wolf","hp":72}]
	p.npcCompanions = {"luke":[{"kind":"boar","hp":128}]}
	p.erase("npcResources")
	p.hp = game.stats().hp
	p.sp = game.stats().sp
	p.mp = game.stats().mp
	for id in ["heal","taunt"]:
		if id not in p.activeSkills:
			p.activeSkills.append(id)
	var f: Control = load("res://scripts/expedition.gd").new()
	f.region = game.data.regions.filter(func(r): return r.id == "grassland")[0]
	f.size = Vector2(1920,1080)
	suite.root.add_child(f)
	f.set_process(false)
	f.enemies.clear()
	var start := Vector2(1250,900)
	f.position_on_map = start
	f.party.formation.place(f, f.party.actors, false)
	var orders: RefCounted = f.party.orders
	var luke: Dictionary = f.party.actors[0]
	var lia: Dictionary = f.party.actors[1]
	var wolf: Dictionary = f.field_companions[0]
	var foe: Dictionary = f._spawn("slime", start + Vector2(90,0))
	var neutral: Dictionary = f._spawn("slime", start + Vector2(28,0))
	foe.hp = 20000
	f.enemies.assign([foe, neutral])
	f._engage(foe)
	f._tick_companions(0.0)
	suite.check(luke.order == Orders.State.WATCH and not wolf.has("focus"), "notice and pursuit alone never provoke the party")
	f._deal_damage(foe, 1, f.DamageKind.STATUS)
	suite.check(orders.threats.is_empty(), "ongoing damage is not an offensive command")
	foe.at = start + Vector2(25,0)
	foe.strike = f.MonsterAttack.new(foe, start, start, f.clock)
	f.clock += 0.13
	f._tick_enemy(foe, 0.13)
	_walk(f, Vector2.ZERO, 24)
	suite.check(orders.threats.is_empty(), "pause to judge direction after direct damage")
	_walk(f, Vector2.ZERO, 14)
	suite.check(is_same(luke.get("focus"),foe) and is_same(wolf.get("focus"),foe), "react to the actual attacker after half a second")
	suite.check(is_same(f.field_companions[1].get("focus"),foe) and neutral.hp == neutral.combat.max, "NPC pets share contacts and ignore nearby neutral monsters")
	_command(f)
	suite.check(orders.rally and f.status_cards.cards[0].title == "집결 중" and not wolf.has("strike"), "F orders immediate recall with its blue card")
	orders.incoming(f,foe,wolf)
	_walk(f, Vector2.ZERO, 40)
	suite.check(orders.threats.is_empty() and not luke.has("focus"), "no retaliation during manual recall")
	p.hp -= 4
	suite.check(f.skills.cast("heal", f._player_body_bounds().get_center()) and orders.rally, "healing preserves recall")
	suite.check(f.skills.cast("taunt", start) and not orders.rally and orders.threats.size() == 2, "successful taunt engages every affected enemy")
	_command(f)
	_command(f)
	suite.check(not orders.rally and orders.threats.is_empty(), "second F does not restore stale targets")
	neutral.at = start + Vector2(730,0)
	foe.at = start + Vector2(122,0)
	f.skills.emit(game.data.active.magic_arrow, f._enemy_bounds(foe).get_center(), 5)
	var old: int = orders.epoch
	_command(f)
	suite.check(f._start_swing("left", false) and not orders.rally, "fresh attack releases manual order")
	var prev_hp: float = foe.hp
	f.skills.advance(0.4)
	suite.check(foe.hp < prev_hp and orders.threats.is_empty(), "launched spell lands without countermanding G")
	f._hit(foe, 5, false, 1.0, false, old)
	suite.check(orders.threats.is_empty(), "pre-rally projectile cannot start combat after release")
	f._hit(foe, 5, false)
	f._tick_companions(STEP)
	suite.check(luke.order == Orders.State.ENGAGE, "valid hit sets a live target")
	orders.moved(f, start + Vector2(192,0), 0.2, true)
	suite.check(orders._away_length == 0, "dash displacement is excluded")
	_walk(f, Vector2.LEFT, 70, true)
	suite.check(orders.threats.size() == 1 and lia.order == Orders.State.ENGAGE, "backpedal attacks keep the party involved")
	_walk(f, Vector2.LEFT, 36)
	suite.check(orders.threats.size() == 1, "allow short pauses between ranged attacks")
	foe.at = f.position_on_map + Vector2(100,0)
	_walk(f, Vector2.LEFT, 56)
	suite.check(orders.threats.is_empty() and is_finite(orders._withdraw_until) and not wolf.has("focus"), "sustained retreat clears targets")
	for i in 4:
		orders.incoming(f, foe, {})
		_walk(f, Vector2.LEFT, 60)
	suite.check(orders.threats.is_empty() and is_finite(orders._withdraw_until), "moving away keeps retaliation locked beyond three seconds")
	_walk(f, Vector2.ZERO, 30)
	suite.check(not is_finite(orders._withdraw_until), "release when the party stops after lockout")
	f.position_on_map = start
	f.party.formation.place(f, f.party.actors, false)
	foe.at = start + Vector2(64,0)
	orders.incoming(f,foe,{})
	_walk(f, Vector2.LEFT, 42)
	suite.check(orders.threats.is_empty(), "no counterattack against an enemy being passed")
	f.position_on_map = start
	f.party.formation.place(f, f.party.actors, false)
	orders.incoming(f,foe,luke)
	_walk(f, Vector2.ZERO, 42)
	suite.check(luke.order == Orders.State.ENGAGE, "stationary party member gets support")
	foe.at = wolf.at + Vector2(13,0)
	f._tick_companions(STEP)
	suite.check(wolf.has("strike"), "pet starts a real attack")
	var before_tame: int = orders.epoch
	p.attributes.cha = 24
	seed(14) # Fail the roll with a free pet slot.
	f.skills.tame(foe, 0)
	suite.check(not wolf.has("strike") and not luke.has("focus") and orders.threats.is_empty(), "failed tame interrupts pet windup")
	f._hit(foe, 4, false, 1.0, false, before_tame)
	orders.incoming(f,foe,{})
	_walk(f, Vector2.ZERO, 45)
	suite.check(not orders.can_hit(foe, f.clock) and not Orders._valid(foe, f.clock), "failed tame protects for three seconds")
	f._hit(foe, 2, false)
	suite.check(orders.can_hit(foe, f.clock), "deliberate direct hit removes protection")
	p.attributes.cha = 200
	f.skills.tame(foe, 0)
	suite.check(orders.threats.is_empty() and not f.enemies.has(foe) and f.field_companions.size() == 3, "successful tame removes hostile references")
	neutral.at = start + Vector2(302,0)
	f.provoke(neutral,3.0)
	f._tick_companions(STEP)
	suite.check(not luke.has("focus") and is_same(lia.get("focus"),neutral), "separate close and ranged support zones")
	lia.at = start - Vector2(520,0)
	var at: Vector2 = lia.at
	f._tick_companions(0.1, 150)
	suite.check(lia.order == Orders.State.WITHDRAW and absf(at.distance_to(lia.at) - 24.0) < 0.1, "forced return uses 1.6x at 512px")
	for pair: Array in [[160,1.0],[161,1.15],[257,1.3],[385,1.45],[512,1.6]]:
		suite.check(Formation.return_factor(pair[0]) == pair[1], "return speed %s" % pair[0])
	_command(f)
	f._enter_floor(1, false)
	suite.check(orders.rally and orders.threats.is_empty() and not lia.has("focus"), "rally survives floor travel without stale targets")
	f._finish()
	suite.check(not p.has("orders") and p.npcResources.luke.size() == 3, "temporary commands stay out of saves")
	f.free()
	game.player = original
	game.log_entries.assign(journal)
