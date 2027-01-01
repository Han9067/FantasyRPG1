extends RefCounted

const AI := preload("res://scripts/npc_shield.gd")
const Death := AI.Forecast.Death
const Orders := AI.Orders
const BASE := Vector2(1300, 900)
var field: Control
var actor: Dictionary


func run(s: SceneTree) -> void:
	var original: Dictionary = s.game.player
	var journal: Array = s.game.log_entries.duplicate()
	s.game.player = original.duplicate(true)
	var p: Dictionary = s.game.player
	p.party = {"members":["루크"]}
	p.erase("npcResources")
	p.companions = []
	p.npcCompanions = {}
	field = load("res://scripts/expedition.gd").new()
	field.size = Vector2(1920,1080)
	field.region = s.game.data.regions.filter(func(r): return r.id == "grassland")[0]
	s.root.add_child(field)
	field.set_process(false)
	field.enemies.clear()
	field.position_on_map = BASE + Vector2(0, 220)
	actor = field.party.actors[0]
	actor.at = BASE
	actor.order = Orders.State.ENGAGE
	s.check(AI.level(actor, AI.BLOCK) == 4 and AI.level(actor, AI.STANCE) == 0, "Luke's sheet grants only block")
	actor.skills.append({"id":AI.STANCE, "level":2})
	var boss: Dictionary = field._spawn("death_knight", BASE - Vector2(40, 0), "", true)
	field.enemies.append(boss)
	field._engage(boss)
	field.party.orders.contact(field, boss, field.party.orders.epoch)
	actor.focus = boss
	var cast: Death = boss.technique
	cast.started = 1.0
	cast.origin = boss.at
	cast.direction = Vector2.RIGHT
	actor.hp = 1000
	actor.sp = 60
	actor.taunt_ready = 100.0
	field.clock = 1.2
	var ai: AI = actor.shield_ai
	ai.advance(field, actor, 0.03)
	s.check(ai.defense == "" and actor.sp == 60, "do not waste block at announcement")
	field.clock = cast.started + Death.Visuals.CONTACT - 0.32
	actor.stun_until = field.clock + 0.04
	ai.advance(field, actor, 0.03)
	s.check(actor.sp == 60, "stun prevents a guard")
	field.clock += 0.05
	ai.advance(field, actor, 0.03)
	s.check(ai.defense == AI.BLOCK and actor.sp == 52 and ai.ready[AI.BLOCK] == field.clock + 8.0,
		"block an unavoidable blow independently of taunt")
	var hp: int = actor.hp
	field._hit_companion(actor, boss.combat, 1.0, true)
	s.check(actor.hp < hp and ai.defense == AI.BLOCK, "magic does not consume the guard")
	field._hurt_companion(actor, 2)
	s.check(ai.defense == AI.BLOCK, "periodic damage bypasses the guard")
	s.check(ai.reduce_hit(field.clock, 50) == 20 and ai.reduce_hit(field.clock, 50) == 50,
		"buckler removes 60 percent once")
	actor.combatBehavior = "melee_attack"
	AI.setup(actor)
	actor.combatBehavior = "melee_defense"
	AI.setup(actor)
	s.check(ai.ready[AI.BLOCK] > field.clock and ai.defense == "", "gear swapping cannot refund cooldowns")
	_raid(s, boss, cast)
	_pressure(s, boss)
	field.free()
	s.game.player = original
	s.game.log_entries.assign(journal)


func _raid(s: SceneTree, boss: Dictionary, cast: Death) -> void:
	var ai: AI = actor.shield_ai
	cast.flurry = Death.Flurry.new()
	cast.started = 12.0
	field.clock = cast.started + Death.Flurry.CONTACT - 0.3
	actor.ordinal = 1
	actor.hp = 1000
	field.company = field.RaidCompany.new(field, [], PackedVector2Array([field.position_on_map]))
	actor.order = Orders.State.ENGAGE
	actor.focus = boss
	var evasion = field.company.front.evasion
	actor.at = cast.origin + Vector2(Death.Flurry.REACH - 1, 0)
	evasion.retreat(field, actor, cast, 0.0)
	ai.advance(field, actor, 0.03)
	s.check(ai.defense == "" and actor.sp == 52, "spare SP while a safe exit remains reachable")
	actor.at = BASE
	actor.raid_hold = true
	ai.review_at = field.clock
	ai.advance(field, actor, 0.03)
	s.check(ai.defense == AI.STANCE and actor.sp == 38 and ai.ready[AI.STANCE] == field.clock + 15.0,
		"six unavoidable cuts favor stance")
	s.check(ai.reduce_hit(field.clock, 50) == 40, "stance mitigates first hit")
	field.clock += 0.35
	cast.cuts = 5
	ai.advance(field, actor, 0.03)
	s.check(ai.defense == AI.STANCE and actor.sp == 38, "cannot block during stance")
	s.check(ai.reduce_hit(ai.expires - 0.01, 50) == 40, "stance lasts for multiple hits")
	s.check(ai.reduce_hit(ai.expires, 50) == 50, "stance expires exactly at six seconds")
	cast.started += 20
	field.clock = cast.started + Death.Flurry.CONTACT + 5 * Death.Flurry.INTERVAL - 0.25
	ai.advance(field, actor, 0.03)
	s.check(ai.defense == AI.BLOCK and actor.sp == 30, "one remaining cut favors block")
	field.company = null


func _pressure(s: SceneTree, boss: Dictionary) -> void:
	var ai: AI = actor.shield_ai
	ai.reset()
	actor.sp = 30
	actor.hp = actor.max_hp
	field.clock = 60
	field.party.orders.threats.clear()
	field.enemies.clear()
	actor.erase("focus")
	for i in 3:
		var enemy: Dictionary = field._spawn("slime", BASE + Vector2(22, i), "", false)
		field.enemies.append(enemy)
		field._engage(enemy)
		field.party.orders.contact(field, enemy, field.party.orders.epoch)
		field.threat.lock(field, enemy, actor.id, 3.0)
		actor.focus = enemy
	ai.advance(field, actor, 0.03)
	s.check(ai.defense == AI.STANCE and actor.sp == 16, "multiple actual attackers after taunt")
	ai.reset()
	actor.skills = [{"id":AI.BLOCK,"level":0}]
	field.clock = 80
	actor.hp = 1
	ai.advance(field, actor, 0.03)
	s.check(ai.defense == "" and actor.sp == 16, "cannot cast an unlearned skill")
	actor.skills[0].level = 1
	actor.order = Orders.State.WITHDRAW
	field.clock += 0.25
	ai.advance(field, actor, 0.03)
	s.check(ai.defense == "", "respect recall and retreat")
	actor.order = Orders.State.ENGAGE
	ai.advance(field, actor, 0.03)
	s.check(ai.defense == AI.BLOCK and actor.sp == 8, "low HP never prevents an emergency block")
	actor.erase("focus")
	boss.erase("pursuit")
