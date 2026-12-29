extends RefCounted

const Fixture := preload("res://tests/party_care.gd")
const Orders := preload("res://scripts/party_orders.gd")
const STEP := 1.0 / 60


func _invest(s: SceneTree, field: Control, id: String, gains: Dictionary) -> void:
	var game: Node = s.game
	var plan: Dictionary = game.growth.quote(id, gains)
	if plan.is_empty() or not game.growth.apply(id, gains, plan.base_level, plan.spent):
		s.check(false, "apply field growth for " + id)
		return
	field.party.refresh_growth(field, id)


func run(s: SceneTree) -> void:
	var game: Node = s.game
	var old: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	var p := old.duplicate(true)
	game.player = p
	for key in ["npcResources", "npcBags", "partyLoot", "npcCompanions", "raid"]:
		p.erase(key)
	p.party = {"members":["루크", "실버스텔라", "리아"]}
	p.companions = []
	p.npcExperience = {"luke":5000000, "silverstella":5000000, "lia":5000000}
	p.experience = 5000000
	p.hp = 9
	p.sp = 3.5
	p.mp = 7
	var f := Fixture.new()._enter(s)
	_invest(s, f, "player", {"vit":1, "end":1, "for":1})
	s.check(p.hp == 9 and p.sp == 3.5 and p.mp == 7, "hero gains no resources on field level-up")
	for key in ["hp", "sp", "mp"]:
		s.check(f.resources[key].meter.max_value == game.stats()[key], "paused hero meter reflects new " + key)
	var enemy: Dictionary = f._spawn("orc", Vector2(1344, 896))
	enemy.hp = 10000
	f.enemies.append(enemy)
	f._engage(enemy)
	f.party.orders.toggle(f, Orders.Command.HOLD)
	f.party.orders.contact(f, enemy, f.party.orders.epoch)
	_melee(s, f, enemy)
	_ranged(s, f, enemy)
	var down: Dictionary = f.party.member("lia")
	f._hurt_companion(down, 10000)
	_invest(s, f, down.id, {"vit":1})
	s.check(down.hp == 0 and p.npcResources.lia.hp == 0 and f.party_hud.rows[2].hp == 0, "downed ally remains down")
	f.free()
	game.player = old
	game.log_entries.assign(journal)
	s.root.get_node("Toast").hide()


func _melee(s: SceneTree, f: Control, enemy: Dictionary) -> void:
	var actor: Dictionary = f.party.member("luke")
	var before: Dictionary = actor.combat
	actor.at = enemy.at - Vector2(64, 0)
	actor.hp = 36
	actor.sp = 40.5
	actor.mp = 7
	actor.taunt_ready = 5.0
	actor.focus = enemy
	actor.melee.advance(f, actor, STEP)
	var due: float = actor.next_attack
	var stamina: float = actor.sp
	var swing: RefCounted = actor.melee
	_invest(s, f, actor.id, {"vit":1, "end":1, "for":1, "luk":1, "str":4})
	s.check(is_same(f.threat.units[actor.id], actor) and is_same(actor.focus, enemy), "target and threat identity preserved")
	s.check(actor.hp == 36 and actor.sp == stamina and actor.mp == 7 and s.game.player.npcResources.luke.sp == stamina, "live meters override stale stored values")
	s.check(actor.max_hp == before.hp + 4 and actor.combat.sp == before.sp + 4 and actor.combat.mp == before.mp + 4, "NPC caps grow in place")
	s.check(f.party_hud.rows[0].maximum == actor.max_hp and f.party_hud.rows[0].hp == 36, "paused portrait reflects current HP and cap")
	s.check(actor.melee == swing and swing.active != null and is_same(swing.strike_stats, before), "existing swing keeps original combat values")
	s.check(actor.next_attack == due and due > 0 and actor.taunt_ready == 5.0 and actor.combat.attacks[0].power > swing.attack.power, "only subsequent attacks benefit, no cooldown reset")
	for i in 14:
		f.clock += STEP
		swing.advance(f, actor, STEP)
	s.check(enemy.hp < 10000 and actor.sp == stamina, "interrupted UI does not cancel or double-charge a swing")


func _ranged(s: SceneTree, f: Control, enemy: Dictionary) -> void:
	var actor: Dictionary = f.party.member("silverstella")
	actor.at = enemy.at - Vector2(270, 35)
	actor.focus = enemy
	for i in 10:
		f.clock += STEP
		actor.shooter.advance(f, actor, STEP)
	var draw: RefCounted = actor.shooter
	var charge: float = draw.charge
	var power: float = actor.combat.attacks[0].power
	_invest(s, f, actor.id, {"agi":4})
	s.check(actor.shooter == draw and draw.charge == charge and charge > 0, "archer retains draw progress")
	for i in 10:
		f.clock += STEP
		draw.advance(f, actor, STEP)
	s.check(f.shots.size() == 1 and f.shots[0].npc_attack.power > power, "one arrow released with new archery stats")
