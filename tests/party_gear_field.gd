extends RefCounted

const Fixture := preload("res://tests/party_care.gd")
const Orders := preload("res://scripts/party_orders.gd")
const STEP := 1.0 / 60
var game: Node
var field: Control


func run(s: SceneTree) -> void:
	game = s.game
	var old: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.player = old.duplicate(true)
	var p: Dictionary = game.player
	for key in ["npcResources", "npcBags", "partyLoot", "npcCompanions", "raid"]:
		p.erase(key)
	p.party = {"members":["루크", "실버스텔라", "리아"]}
	p.companions = []
	p.items.clear()
	p.hp = game.stats().hp
	field = Fixture.new()._enter(s)
	_melee(s, field.party.actors[0])
	_caster(s, field.party.actors[2])
	_ranged(s, field.party.actors[1], field.party.actors[0])
	field.free()
	game.player = old
	game.log_entries.assign(journal)
	s.root.get_node("Toast").hide()


func _remove(s: SceneTree, actor: Dictionary, slot: String) -> void:
	var ok: bool = game.gear.unequip(actor.id, game.gear.equipped(actor.id, slot))
	s.check(ok, "unequip " + slot + " " + game.gear.failure)
	field.party.refresh_equipment(field, actor.id)


func _lend(s: SceneTree, actor: Dictionary, type: String) -> void:
	s.check(game.add_item(type), "obtain " + type)
	var ok: bool = game.gear.wear_from_player(actor.id, game.player.items.back())
	s.check(ok, "lend " + type + " " + game.gear.failure)
	field.party.refresh_equipment(field, actor.id)


func _melee(s: SceneTree, actor: Dictionary) -> void:
	actor.hp = 44
	actor.sp = 25.5
	actor.order = Orders.State.ENGAGE
	var initial: Vector2 = actor.at
	var defense: int = actor.combat.defense
	s.check(field.threat._eligible(actor, field.clock), "shield permits taunt")
	_remove(s, actor, "right")
	s.check(not field.threat._eligible(actor, field.clock) and field.threat.taunt_level(actor) == 4, "shield required, taunt retained")
	s.check(actor.combat.defense < defense and actor.second.is_empty(), "loss of shield affects protection and sprite")
	s.check(actor.hp == 44 and actor.sp == 25.5 and actor.at == initial and is_same(field.threat.units[actor.id], actor), "no heal, displacement or lost target")
	_lend(s, actor, "axe")
	s.check(actor.melee.hands.size() == 2 and not actor.second.is_empty(), "second hand joins the cycle")
	field.party.begin_attack(actor, field.clock)
	var due: float = actor.next_attack
	s.check(actor.hand == 1, "next strike would use the offhand")
	_lend(s, actor, "footman_longsword")
	s.check(actor.hand == 0 and actor.melee.hands.size() == 1 and actor.second.is_empty() and actor.next_attack == due, "two-handed replacement preserves cooldown")
	_remove(s, actor, "left")
	s.check(actor.look.weapon.is_empty() and actor.combat.attacks[0].kind == "unarmed" and actor.melee.hands.size() == 1, "bare hand fallback")
	_lend(s, actor, "staff")
	s.check(actor.ranged and actor.has("shooter") and not actor.has("melee"), "swap to staff changes combat role")


func _caster(s: SceneTree, actor: Dictionary) -> void:
	var layers: Array = field.party_hud.rows[2].layers
	var before: int = actor.combat.mp
	_remove(s, actor, "body")
	var reduced: int = actor.mp
	s.check(reduced == actor.combat.mp and reduced < before and actor.look.armor == "Shirt", "removing tunic clamps current MP")
	s.check(layers != field.party_hud.rows[2].layers, "HUD appearance rebuilt")
	actor.hp = 0
	var tunic: Dictionary = game.gear.items(actor.id).filter(func(i): return i.type == "blue_mage_tunic")[0]
	s.check(game.gear.equip(actor.id, tunic), "recover original tunic")
	field.party.refresh_equipment(field, actor.id)
	s.check(actor.combat.mp == before and actor.mp == reduced and actor.hp == 0 and field.party_hud.rows[2].hp == 0, "no refill or revival after re-equipping")
	s.check(game.player.npcResources[actor.id].hp == 0 and game.player.npcResources[actor.id].mp == reduced, "stored meters match live actor")


func _ranged(s: SceneTree, archer: Dictionary, novice: Dictionary) -> void:
	var target: Dictionary = field._spawn("orc", Vector2(1344,896))
	target.hp = 10000
	field.enemies.append(target)
	field._engage(target)
	field.party.orders.toggle(field, Orders.Command.HOLD)
	field.party.orders.contact(field, target, field.party.orders.epoch)
	archer.focus = target
	novice.focus = target
	archer.at = target.at + Vector2(-270,-35)
	novice.at = target.at + Vector2(-270,40)
	for i in 10:
		field.clock += STEP
		archer.shooter.advance(field, archer, STEP)
	var windup: RefCounted = archer.shooter
	s.check(windup.charge > 0, "archer winding up")
	_remove(s, archer, "right")
	s.check(windup.charge == 0 and archer.shooter.charge == 0, "ammo removal cancels shot")
	for i in 60:
		field.clock += STEP
		archer.shooter.advance(field, archer, STEP)
		novice.shooter.advance(field, novice, STEP)
	s.check(field.shots.is_empty() and field.skills.missiles.is_empty(), "no shooting without ammo or learned magic")
	var arrow: Dictionary = game.gear.items(archer.id).filter(func(i): return i.type == "arrow")[0]
	s.check(game.gear.equip(archer.id, arrow), "re-equip arrow")
	field.party.refresh_equipment(field, archer.id)
	for i in 20:
		field.clock += STEP
		archer.shooter.advance(field, archer, STEP)
	var launched: Dictionary = archer.combat
	_lend(s, archer, "sword")
	s.check(field.shots.size() == 1 and is_same(field.shots[0].launch_stats, launched), "released arrow retains launch stats")
	s.check(archer.has("melee") and not archer.has("shooter") and not archer.equipment.has("right"), "archer switches to melee and stows arrows")
	for i in 40:
		field.clock += STEP
		field._tick_shots(STEP)
	s.check(target.hp < 10000 and target.pursuit.hits.any(func(h): return h.key == archer.id), "arrow still lands with original attribution")
	_lend(s, archer, "axe")
	_remove(s, archer, "left")
	s.check(archer.melee.hands.size() == 1 and archer.melee.hands[0].second and archer.combat.attacks[0].type == "axe", "only remaining offhand attacks")
