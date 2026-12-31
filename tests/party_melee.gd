extends RefCounted

const Melee := preload("res://scripts/party_melee.gd")
const Positions := preload("res://scripts/party_positions.gd")
const BASE := Vector2(1330, 900)
const STEP := 1.0 / 60
var f: Control
var team: Array[Dictionary]
var orc: Dictionary


func run(s: SceneTree) -> void:
	var original: Dictionary = s.game.player
	var journal: Array = s.game.log_entries.duplicate()
	s.game.player = original.duplicate(true)
	var p: Dictionary = s.game.player
	p.party = {"members":["루크", "갤런", "엘리안"]}
	p.erase("npcResources")
	p.companions = []
	p.npcCompanions = {}
	p.hp = s.game.stats().hp
	f = load("res://scripts/expedition.gd").new()
	f.size = Vector2(1920,1080)
	f.region = s.game.data.regions.filter(func(r): return r.id == "grassland")[0]
	s.root.add_child(f)
	f.set_process(false)
	f.enemies.clear()
	f.position_on_map = BASE + Vector2(-190,70)
	team = f.party.actors
	orc = _spawn(BASE)
	_tactics(s)
	_positions(s)
	_contacts(s)
	_hands(s)
	f._enter_floor(1, false)
	s.check(team.all(func(a):return not a.has("station") and not a.has("focus") and not a.melee.active), "new floor drops combat reservations and attacks")
	f.free()
	s.game.player = original
	s.game.log_entries = journal


func _spawn(at: Vector2, engage := true) -> Dictionary:
	var e: Dictionary = f._spawn("orc", at)
	e.hp = 99999
	f.enemies.append(e)
	if engage:
		f._engage(e)
		f.party.orders.contact(f, e, f.party.orders.epoch)
	return e


func _tick(count: int) -> void:
	for i in count:
		f.clock += STEP
		f._tick_companions(STEP)


func _tactics(s: SceneTree) -> void:
	const roles = Positions.Tactics.Role
	var preview := Melee.Preview.new()
	var npc: Dictionary = s.game.data.npcs.filter(func(n): return n.id == "luke")[0].duplicate(true)
	var fighter := {"member":{}, "at":BASE + Vector2.UP * 220, "motion":0.0, "walking":false, "id":"probe"}
	for spec in [
		["bronze_decorated_staff", "", roles.NONE], ["boar_spear", "", roles.SPEAR],
		["fauchard", "", roles.POLEARM], ["claymore", "", roles.TWO_HAND],
		["falchion", "", roles.ONE_HAND], ["falchion", "kite_shield", roles.GUARD],
		["falchion", "footman_axe", roles.DUAL],
	]:
		npc.equipment = {"left":spec[0]}
		if spec[1]:
			npc.equipment.right = spec[1]
		var stats: Dictionary = f.party.Profiles.profile({"id":npc.id, "npc":npc})
		f.party._apply_loadout(fighter, preview, stats)
		s.check(fighter.tactic == spec[2], "live gear determines role " + spec[0])
		s.check(fighter.long_reach == (spec[2] in [roles.SPEAR, roles.POLEARM]) and not fighter.renew, "weapon swap resets reach and rest")
	preview.free()
	const positions = Positions.Tactics
	var ray := Vector2.RIGHT
	var costs := []
	for sector in 5:
		costs.append(positions.penalty(fighter, ray, ray.rotated(sector * PI / 4)))
	s.check(costs[3] < costs[2] and costs[2] < costs[4] and costs[4] < costs[1] and costs[1] < costs[0], "dual rear quarter, side, rear, diagonal, front")
	s.check(costs[0] <= fighter.combat.walkSpeed * 0.4, "dual approach budget")
	var prior: Vector2 = f.position_on_map
	f.position_on_map = BASE + Vector2.RIGHT * 225
	var chosen := Positions.find(f, fighter, orc)
	s.check(chosen.index in [5,6], "dual takes an accessible north flank")
	var box: Rect2 = f._enemy_bounds(orc, true)
	box.position -= orc.at
	s.check(fighter.melee.fits(fighter, chosen.offset, box), "both hands reach from the selected station")
	var enemy := {"at":BASE, "pursuit":f.Threat.Pursuit.new()}
	enemy.pursuit.key = fighter.id
	s.check(positions.front(f, fighter, enemy) == Vector2.ZERO, "targeted dual does not orbit")
	fighter.at = BASE + Vector2.RIGHT * 105
	var direct := Positions.find(f, fighter, orc)
	s.check(direct.index in [0,1,7], "no long detour through an enemy")
	var guard := team[0]
	guard.at = BASE + Vector2(190, -50)
	s.check(Positions.find(f, guard, orc).index == 0, "guard claims the approach between target and enemy")
	var archer := {"ranged":true,"hp":50,"at":BASE + Vector2.LEFT * 115}
	f.threat.units["protected"] = archer
	enemy.pursuit.key = "protected"
	s.check(positions.protection(f, guard, enemy) > 0.0, "guard prioritizes a threat to a nearby archer")
	archer.hp = 0
	s.check(positions.protection(f, guard, enemy) == 0.0, "ignore a fallen archer")
	f.threat.units.erase("protected")
	f.position_on_map = prior


func _positions(s: SceneTree) -> void:
	var start := [Vector2(-265,0),Vector2(-329,-90),Vector2(-329,90)]
	for i in 3:
		team[i].at = BASE + start[i]
	f.threat.lock(f, orc, "luke", 3.0)
	_tick(1)
	s.check(team.map(func(a):return a.station.index) == [4,6,2], "reserve west, north and south before melee arrival")
	s.check(team[1].station.offset.length() > team[0].station.offset.length(), "spear stands farther from the same target")
	var lancer := team[1]
	var stayed_level := false
	for step in 180:
		_tick(1)
		if not lancer.melee.active and lancer.next_attack > f.clock and lancer.sp > 10:
			stayed_level = true
			s.check(lancer.melee.spear_carry.upright == 0.0, "lancer keeps level between thrusts")
	s.check(stayed_level, "observed lancer's actual cooldown")
	for a in team:
		s.check(orc.pursuit.hits.any(func(h):return h.key == a.id), a.id + " connects and earns individual threat")
	f.position_on_map = Positions.destination(team[1])
	_tick(70)
	s.check(team.map(func(a):return a.station.index) == [4,7,2], "only displaced spear moves northeast")
	var prior: Vector2 = team[1].at
	orc.at.x += 55
	_tick(75)
	s.check(team[1].at.x > prior.x + 25 and team[1].station.index == 7, "move with target while retaining the sector")
	var pet: Dictionary = f.add_field_companion({"kind":"wolf","hp":60}, BASE + Vector2(125,0))
	f.party.orders.contact(f, orc, f.party.orders.epoch)
	_tick(1)
	s.check(pet.has("station") and pet.station.index not in [4,7,2], "tamed melee attacker respects NPC positions")
	f.party.orders.toggle(f)
	s.check(team.all(func(a):return not a.has("station") and not a.melee.active) and not pet.has("station"), "immediate recall clears every claim")
	_tick(17)
	s.check(lancer.melee.aiming(lancer, f.clock) and lancer.melee.spear_carry.upright == 1.0 and lancer.melee.facing == -lancer.facing,
		"recalled lancer carries the spear in the travel direction")
	f.party.orders.toggle(f)
	f.field_companions.clear()
	team[1].hp = 0
	team[2].hp = 0
	f.position_on_map = BASE - Vector2(196,0)
	orc.at = BASE


func _prime(a: Dictionary) -> void:
	a.melee.cancel()
	a.at = BASE - Vector2(64,0)
	a.motion = 0.0
	a.sp = 60.0
	a.spRecovering = false
	a.next_attack = 0.0
	a.taunt_ready = INF
	a.stun_until = 0.0
	f.party.orders.contact(f, orc, f.party.orders.epoch)
	_tick(1)


func _contacts(s: SceneTree) -> void:
	var a := team[0]
	var hp: float = orc.hp
	_prime(a)
	s.check(a.melee.active != null and a.sp == 57 and orc.hp == hp, "attack spends stamina before contact")
	orc.at += Vector2(110,0)
	_tick(12)
	s.check(orc.hp == hp, "a moving enemy can evade a committed swing")
	orc.at = BASE
	_prime(a)
	f.stun_party_member(a, f.clock + 1)
	_tick(15)
	s.check(not a.melee.active and not a.has("station") and orc.hp == hp, "stun immediately cancels before contact")
	_prime(a)
	f.party.orders.protect(f, orc)
	_tick(15)
	s.check(orc.hp == hp and not a.melee.active, "taming protection interrupts the targeted windup")
	var second := _spawn(BASE + Vector2(1,0))
	var neutral := _spawn(BASE, false)
	var protected := _spawn(BASE)
	f.party.orders.protect(f, protected)
	_prime(a)
	_tick(15)
	s.check(a.melee.victims.size() == 2 and orc.hp < hp and second.hp < 99999, "one swing cleaves both registered enemies once")
	s.check(neutral.hp == 99999 and protected.hp == 99999, "neutral and protected bodies are excluded even on overlap")
	_prime(a)
	hp = orc.hp
	f.party.orders.toggle(f)
	_tick(15)
	s.check(orc.hp == hp and not a.melee.active, "G cancels pending sword damage")
	f.party.orders.toggle(f)
	f.floor_data.trees.append({"x":BASE.x-33,"y":BASE.y})
	_prime(a)
	s.check(a.station.index != 4 and not a.melee.active, "tree blocks a straight approach")
	f.floor_data.trees.pop_back()
	f.party.orders.toggle(f)
	f.party.orders.toggle(f)


func _hands(s: SceneTree) -> void:
	var a := team[0]
	var npc: Dictionary = s.game.data.npcs.filter(func(n):return n.id == "luke")[0].duplicate(true)
	npc.equipment.right = "axe"
	a.combat = s.game.npc_stats(npc)
	a.melee = Melee.new(a.combat.attacks)
	a.hand = 0
	_prime(a)
	s.check(a.melee.attack.slot == "left" and is_equal_approx(a.next_attack - a.last_attack, 0.336), "dual sword starts at 80 percent interval")
	var hp: float = orc.hp
	_tick(24)
	s.check(a.melee.attack.get("slot") == "right" and orc.hp < hp, "next attack uses the other weapon")
	f._hurt_companion(a, a.max_hp)
	s.check(not a.melee.active and not a.has("station"), "knockout cancels pending offhand hit")
