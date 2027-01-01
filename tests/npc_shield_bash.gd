extends RefCounted

const Bash := preload("res://scripts/npc_shield_bash.gd")
const BASE := Vector2(1330, 900)
const HEALTH := 10000
var field: Control
var guard: Dictionary
var bash := Bash.new()


func run(s: SceneTree) -> void:
	var original: Dictionary = s.game.player
	var journal: Array = s.game.log_entries.duplicate()
	s.game.player = original.duplicate(true)
	var p: Dictionary = s.game.player
	p.party = {"members":["루크"]}
	p.erase("npcResources")
	p.companions = []
	p.npcCompanions = {}
	p.hp = s.game.stats().hp
	field = load("res://scripts/expedition.gd").new()
	field.size = Vector2(1920,1080)
	field.region = s.game.data.regions.filter(func(r): return r.id == "grassland")[0]
	s.root.add_child(field)
	field.set_process(false)
	field.enemies.clear()
	field.position_on_map = BASE + Vector2(40, -220)
	guard = field.party.actors[0]
	guard.at = BASE
	guard.hp = guard.max_hp
	var data: Dictionary = s.game.data.active.shield_bash
	s.game.data.active.shield_bash = data.duplicate()
	s.game.data.active.shield_bash.statusChance = 1.0
	_protection(s)
	_bosses(s)
	s.game.data.active.shield_bash = data
	field.free()
	s.game.player = original
	s.game.log_entries.assign(journal)


func _target(kind: String, offset: Vector2, boss := false) -> Dictionary:
	var enemy: Dictionary = field._spawn(kind, BASE + offset, "", boss)
	enemy.hp = HEALTH
	field.enemies.append(enemy)
	field._engage(enemy)
	field.party.orders.contact(field, enemy, field.party.orders.epoch)
	return enemy


func _advance(time: float) -> void:
	field.clock += time
	bash.advance(field, guard)
	field.skills.advance(time)


func _protection(s: SceneTree) -> void:
	var first := _target("slime", Vector2(50, 0))
	s.check(bash.choose(field, guard).is_zero_approx(), "conserve SP on an isolated slime")
	var archer := {"id":"archer", "hp":100, "max_hp":100, "at":BASE + Vector2(0, 15), "ranged":true}
	field.threat.units[archer.id] = archer
	s.check(not bash.choose(field, guard).is_zero_approx(), "peel a close melee attacker off an archer")
	archer.at = BASE + Vector2(122, 0)
	guard.hp = 1
	s.check(bash.choose(field, guard).is_zero_approx(), "never push an enemy into the archer")
	archer.at = BASE + Vector2(60, 0)
	s.check(bash.choose(field, guard).is_zero_approx(), "do not push through the archer")
	archer.at = BASE + Vector2(-190, 0)
	s.check(not bash.choose(field, guard).is_zero_approx(), "low health justifies clearing a single attacker")
	field.threat.units.erase(archer.id)
	guard.hp = guard.max_hp
	var second := _target("slime", Vector2(50, 25))
	first.status = {"type":"기절", "until":100}
	second.status = first.status.duplicate()
	s.check(bash.choose(field, guard).is_zero_approx(), "do not waste control on stunned enemies")
	first.erase("status")
	second.erase("status")
	field.skills.scheduled.append({"point":BASE + Vector2(-55,10), "id":"firestorm", "due":field.clock + 0.8})
	s.check(bash.choose(field, guard).is_zero_approx(), "preserve an ally's planned area attack")
	field.skills.scheduled.clear()
	field.skills.shield.bash_started = field.clock
	field.skills.shield.direction = Vector2.RIGHT
	var player: Vector2 = field.position_on_map
	field.position_on_map = BASE
	s.check(bash.choose(field, guard).is_zero_approx(), "avoid wasting a second bash on the same pair")
	field.skills.shield.interrupt_bash()
	field.position_on_map = player
	var ray := bash.choose(field, guard)
	s.check(not ray.is_zero_approx(), "a pair inside the same fan is a valid target")
	bash.start(field, guard, ray)
	_advance(0.29)
	s.check(first.hp == HEALTH and second.hp == HEALTH and bash.active(), "no early bash contact")
	field.party.orders.protect(field, second)
	_advance(0.02)
	s.check(first.hp < HEALTH and first.get("status", {}).get("type") == "기절" and first.status.source == guard.id,
		"NPC credit and independent stun roll")
	s.check(second.hp == HEALTH and not second.has("knockback"), "taming protection respected at contact")
	var hp: int = first.hp
	_advance(0.4)
	s.check(not bash.active() and first.hp == hp and first.at.is_equal_approx(first.home + Vector2(64, 0)),
		"single hit and knockback from NPC, not player")
	field.party.orders.threats.clear()
	field.enemies.clear()


func _bosses(s: SceneTree) -> void:
	for kind in field.TEST_BOSSES:
		_target(kind, Vector2(54, 0), true)
	guard.hp = 1
	s.check(bash.choose(field, guard).is_zero_approx(), "no automatic bash against bosses alone")
	var add := _target("slime", Vector2(54, 10))
	var ray := bash.choose(field, guard)
	s.check(not ray.is_zero_approx(), "a normal add near a boss can still be controlled")
	bash.start(field, guard, ray)
	_advance(0.31)
	s.check(add.has("knockback") and add.get("status", {}).get("type") == "기절", "forced proc on normal add")
	for enemy: Dictionary in field.enemies:
		if enemy.boss:
			s.check(enemy.hp < HEALTH and not enemy.has("knockback") and not enemy.has("status"),
				"NPC shield bash deals damage only to " + enemy.kind)
			s.check(not Bash.Shield.Push.can_push(field, {"kind":enemy.kind}),
				"boss type also immune without map boss flag " + enemy.kind)
	s.check(not Bash.Shield.Push.can_push(field, {"kind":"slime","boss":true}), "boss flag covers future bosses")
