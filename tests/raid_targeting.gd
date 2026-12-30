extends "res://tests/raid_roles.gd"

const MID := Vector2(1152,640)
var field: Control
var boss: Dictionary
var guard: Dictionary
var archer: Dictionary
var failures := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ",label)


func reset() -> void:
	field.clock = 4.0
	field.Threat.clear(boss)
	boss.at = MID
	boss.behavior = field.Behavior.IDLE
	boss.humanoid.stop_attack()
	field.company.tactics = field.company.tactics.get_script().new()
	field.company.engaged = true
	game.player.hp = 400
	field.position_on_map = MID + Vector2.DOWN * 320
	for actor: Dictionary in field.party.actors:
		actor.hp = 0
		actor.at = MID + Vector2.LEFT * 410
	guard.at = MID + Vector2.RIGHT * 55
	guard.hp = guard.max_hp
	guard.sp = guard.combat.sp
	guard.spRecovering = false
	guard.order = field.party.orders.State.ENGAGE
	guard.erase("cover_until")
	guard.erase("taunt_started")
	guard.erase("taunt_ready")
	guard.erase("stun_until")
	archer.hp = archer.max_hp
	archer.at = MID + Vector2.DOWN * 125


func review(t: float) -> void:
	field.clock = t
	field.threat.review(field, boss)


func targeting() -> void:
	reset()
	field.clock = 2.95
	field._advance_enemy(boss,0.01)
	check(boss.behavior == field.Behavior.IDLE,"three second truce")
	field.clock = 4.0
	field.company.tactics.acquire(field,boss)
	check(field.Threat.current(boss)==guard.id, "nearest NPC starts combat")
	reset()
	field.threat.record(field,boss,archer,50)
	check(field.Threat.current(boss)==archer.id, "first hit beats proximity")
	field.threat.record(field,boss,guard,100)
	review(4.0)
	review(6.25)
	check(field.Threat.current(boss)==archer.id, "minimum hold")
	review(6.5)
	check(field.Threat.current(boss)==guard.id, "sustained lead")
	guard.hp = 0
	review(6.51)
	check(field.Threat.current(boss)==archer.id, "immediate replacement on fall")
	field.position_on_map = MID + Vector2.RIGHT * 40
	field.threat.record(field,boss,{},200)
	review(9.0)
	review(9.5)
	check(field.Threat.current(boss)==archer.id,"challenger cannot switch in half a second")
	review(9.75)
	check(field.Threat.current(boss)=="player","challenger qualifies after 0.75s")
	reset()
	# Same range. A 35% damage advantage puts the switch below the
	# 15-point margin until effective healing supplies ten more points.
	guard.at = MID + Vector2.LEFT * 125
	field.threat.record(field,boss,guard,65)
	field.threat.record(field,boss,archer,100)
	review(4.0)
	check(boss.pursuit.challenger=="","retention before healing")
	field.company.tactics.healing(field,archer.id,0)
	field.company.tactics.healing(field,archer.id,28)
	review(4.3)
	check(boss.pursuit.challenger==archer.id,"restored HP changes the lead")
	review(10.35)
	check(boss.pursuit.challenger=="" and field.company.tactics._heals.is_empty(),"six second window")


func obstructions() -> void:
	reset()
	boss.at = Vector2(292,330)
	archer.at = Vector2(292,515)
	guard.at = Vector2(355,350)
	field.threat.record(field,boss,archer,200)
	review(4.0)
	review(5.75)
	check(field.Threat.current(boss)==archer.id,"brief obstruction")
	review(6.0)
	check(field.Threat.current(boss)==guard.id,"stuck at brazier")
	reset()
	field.threat.record(field,boss,archer,200)
	archer.at = MID + Vector2.DOWN * 510
	review(4.0)
	review(7.0)
	check(field.Threat.current(boss)==archer.id,"open retreat does not break pursuit")


func rescue() -> void:
	reset()
	var tactics = field.company.tactics
	field.threat.record(field,boss,archer,100)
	var before: float = guard.sp
	var learnt: Array = guard.skills
	guard.skills = []
	tactics.protect(field,boss)
	check(guard.sp==before and not boss.has("taunt_until"),"shield without skill")
	guard.skills = learnt
	guard.hp = guard.max_hp * 0.59
	field.clock += 0.25
	tactics.protect(field,boss)
	check(guard.sp==before,"below sixty percent")
	guard.hp = guard.max_hp
	guard.stun_until = field.clock+0.4
	field.clock += 0.25
	tactics.protect(field,boss)
	check(guard.sp==before,"stun")
	field.clock += 0.25
	var fixed: Vector2 = field.commit_aim(boss)
	archer.at.x += 15
	tactics.protect(field,boss)
	check(guard.sp==before and field.cast_feet(boss)==fixed,"committed warning")
	field.release_aim(boss)
	boss.swing_key = archer.id
	field.clock += 0.25
	tactics.protect(field,boss)
	var cast: float = field.clock
	check(field.Threat.current(boss)==guard.id and boss.swing_key==archer.id,"next pursuit only")
	check(guard.sp==before-field.skills.resource_cost(game.data.active.taunt,1) and guard.taunt_ready==cast+8.0,"one payment at skill level")
	field.provoke(boss,3.0)
	check(field.Threat.current(boss)==guard.id,"no overlap with player")
	review(cast+2.99)
	check(field.Threat.current(boss)==guard.id,"lock lasts three seconds")
	review(cast+3.0)
	check(field.Threat.current(boss)==archer.id and not field.Threat.can_provoke(field,boss),"resume threat and immunity")
	field.clock = cast+8.0
	var marker: Vector2 = field.commit_aim(boss)
	field.provoke(boss,3.0)
	check(field.Threat.current(boss)=="player" and field.cast_feet(boss)==marker,"manual taunt after immunity preserves aim")
	reset()
	tactics = field.company.tactics
	field.threat.record(field,boss,archer,100)
	var hit: int = tactics.incoming(boss.combat.damage,guard.combat.defense)
	guard.max_hp = 2*hit
	guard.hp = guard.max_hp
	tactics.protect(field,boss)
	check(not boss.has("taunt_until"),"full HP but cannot survive two hits")
	guard.max_hp += 1
	guard.hp = guard.max_hp
	archer.hp = 1
	field.clock += 0.25
	tactics.protect(field,boss)
	check(boss.has("taunt_until"),"two-hit emergency rescue")
	guard.hp = 0
	review(field.clock+0.01)
	check(not boss.has("taunt_until") and boss.guard_after==field.clock+5,"early fall starts immunity")


func cover_after_swing() -> void:
	reset()
	var tactics = field.company.tactics
	field.threat.record(field, boss, archer, 100)
	guard.melee.active = guard.melee.hands[0]
	guard.melee.elapsed = guard.melee.active.duration - 0.04
	var sp: float = guard.sp
	tactics.protect(field, boss)
	check(not boss.has("taunt_until") and guard.sp == sp, "a rescue cannot cancel a paid swing")
	check(is_equal_approx(guard.get("cover_until", 0.0), field.clock + 0.2), "hold the next swing for one review only")
	guard.melee.cancel()
	field.clock += 0.21
	tactics.protect(field, boss)
	check(field.Threat.current(boss) == guard.id and guard.sp < sp, "recheck after the swing at the normal guard interval")


func shield_pressure() -> void:
	reset()
	var tactics = field.company.tactics
	var hit: int = tactics.incoming(boss.combat.damage, guard.combat.defense)
	# A newly equipped guard has not yet used taunt. Shield handoff should
	# depend on the current equipment and the next two hits, not cast history.
	var second: Dictionary = field.party.actors[3]
	var other := guard.duplicate(false)
	other.id = second.id
	other.at = MID + Vector2.LEFT * 55
	field.party.actors[3] = other
	field.threat.register(other)
	field.threat.record(field, boss, guard, 100)
	guard.hp = 2 * hit + 1
	check(tactics.at_risk(field, boss, guard), "focused guard cannot survive three high rolls")
	other.hp = guard.hp
	check(not tactics.at_risk(field, boss, other), "unfocused guard keeps normal potion threshold")
	other.hp = other.max_hp
	tactics.protect(field, boss)
	check(not boss.has("taunt_until"), "no early swap with two hits in reserve")
	guard.hp = 2 * hit
	field.clock += 0.21
	tactics.protect(field, boss)
	check(field.Threat.current(boss) == other.id and boss.has("taunt_until"), "swap before a second lethal hit")
	field.party.actors[3] = second
	field.threat.register(second)


func rotation() -> void:
	reset()
	var second: Dictionary = field.party.actors[3]
	var old_id: String = second.id
	# Give a second volunteer the same measured defensive loadout.
	var other := guard.duplicate(false)
	other.id = old_id
	other.at = MID + Vector2.LEFT * 55
	other.hp = 400
	other.max_hp = 400
	guard.hp = 400
	guard.max_hp = 400
	field.party.actors[3] = other
	field.threat.register(other)
	guard.taunt_started = -8.0
	field.threat.record(field,boss,archer,100)
	var tactics = field.company.tactics
	var sp: float = guard.sp
	tactics.protect(field,boss)
	check(field.Threat.current(boss)==old_id and guard.sp==sp and other.sp<sp,"one volunteer, oldest cast wins tie")
	review(7.0)
	other.hp = 0
	tactics.protect(field,boss)
	check(guard.sp==sp,"no second cast while immune")
	review(12.0)
	boss.pursuit.key = archer.id
	tactics.protect(field,boss)
	check(guard.sp<sp and field.Threat.current(boss)==guard.id,"available guard takes over")


func run() -> void:
	game = root.get_node("Game")
	ui = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	role = "guard"
	if loadout(0).is_empty():
		quit(1)
		return
	game.raid.acknowledge("ready")
	check(game.raid.depart(),"depart")
	ui._enter_field(ui.Expedition.RAID_TEST)
	field = ui.field
	field.set_process(false)
	trained_guard(field)
	boss = field.enemies[0]
	guard = field.party.actors[2]
	archer = field.party.actors[0]
	targeting()
	obstructions()
	cover_after_swing()
	shield_pressure()
	rescue()
	rotation()
	print("Raid targeting failures ",failures)
	quit(1 if failures else 0)
