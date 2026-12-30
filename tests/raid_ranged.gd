extends SceneTree

# Use a real 12-person raid and its projectiles. Freeze the knight and
# isolate the two shooters for the distance and obstruction checks.
const DT := 1.0 / 30.0
const MID := Vector2(1152, 630)
var failures := 0
var field: Control
var boss: Dictionary
var archer: Dictionary
var mage: Dictionary
var rows: Array


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		if failures < 15:
			printerr("FAIL ", message)


func _place(center: Vector2, bow_at: Vector2, staff_at: Vector2) -> void:
	field._release_targets()
	field.shots.clear()
	field.skills.missiles.clear()
	field.party.actors.clear()
	field.company = field.RaidCompany.new(field, rows, field.RaidArena.formation(rows.size()))
	field.threat.enter(field)
	field.clock = 4.0
	field.position_on_map = Vector2(616, 814)
	boss.at = center
	boss.hp = 100000
	boss.pursuit = field.Threat.Pursuit.new()
	field._engage(boss)
	for i in range(2, field.party.actors.size()):
		field.party.actors[i].hp = 0
	archer = field.party.actors[0]
	mage = field.party.actors[1]
	archer.at = bow_at
	mage.at = staff_at


func _tick(frames: int) -> void:
	for i in frames:
		field.clock += DT
		field._tick_shots(DT)
		field.skills.advance(DT)
		var player: Vector2 = field.position_on_map
		field.company.advance(field, DT)
		check(player == field.position_on_map, "player displaced")
		check(field.company._paths <= 2, "raid path budget")
		for a: Dictionary in field.party.actors:
			if a.hp > 0:
				check(field._passable(a.at), "walkable position")


func _hit(actor: Dictionary) -> bool:
	return boss.pursuit.hits.any(func(h): return h.key == actor.id)


func _pursuit() -> void:
	_place(MID, MID + Vector2(185, 0), MID + Vector2(0, -209))
	_tick(4)
	var sp: float = archer.sp
	var mp: float = mage.mp
	check(archer.shooter.charge > 0 and mage.shooter.charge > 0, "both prepare")
	boss.pursuit.key = archer.id
	archer.at.x -= 1.0
	_tick(1)
	check(archer.shooter.retreating and archer.shooter.charge == 0 and archer.sp == sp, "184 px cancels draw without SP")
	check(not mage.shooter.retreating and mage.shooter.charge > 0 and mage.mp == mp, "unmarked mage continues")
	_tick(9)
	boss.pursuit.key = "player"
	_tick(43)
	check(archer.at.distance_to(MID) >= 240 and _hit(archer) and _hit(mage), "recover at 240 and both connect")
	print("Centre, archer gap ", archer.at.distance_to(MID), "  individual hits ", _hit(archer), " ", _hit(mage))

	_place(MID, MID + Vector2(145, 0), MID + Vector2(0, -177))
	_tick(3)
	check(not archer.shooter.retreating and not mage.shooter.retreating, "unmarked ordinary distances")
	archer.at.x -= 1
	mage.at.y += 1
	_tick(1)
	check(archer.shooter.retreating and mage.shooter.retreating, "144 and 176 inclusive")
	_tick(31)
	check(archer.at.distance_to(MID) >= 240 and mage.at.distance_to(MID) >= 272, "different safe distances")


func _wall() -> void:
	var north := Vector2(1152, 294)
	_place(north + Vector2(0, 208), Vector2(924, 650), north)
	boss.pursuit.key = mage.id
	var mp: float = mage.mp
	_tick(5)
	check(mage.shooter.retreating and absf(mage.at.x - north.x) > 10 and mage.mp == mp, "208 px marked mage moves along wall")
	boss.pursuit.key = "player"
	_tick(85)
	check(mage.at.distance_to(boss.at) >= 272 and _hit(mage), "reacquire after lateral escape")
	print("Wall, mage gap ", mage.at.distance_to(boss.at), "  sideways ", absf(mage.at.x - north.x), "  hit ", _hit(mage))

	_place(Vector2(1152, 267), Vector2(1080, 541), Vector2(1224, 542))
	_tick(56)
	check(_hit(archer) and _hit(mage), "visible lower body at the edge of the dais")

	_place(Vector2(292, 510), Vector2(271, 346), Vector2(320, 313))
	check(not field._clear_line(archer.at, boss.at) and not field._clear_line(mage.at, boss.at), "brazier blocks both")
	_tick(4)
	check(field.shots.is_empty() and field.skills.missiles.is_empty(), "no shot through brazier")
	_tick(94)
	check(_hit(archer) and _hit(mage), "both find clear firing lines")


func _pair() -> void:
	_place(MID, MID + Vector2(135, 33), MID + Vector2(135, -33))
	boss.pursuit.key = mage.id
	_tick(5)
	check(archer.at.y > MID.y + 40 and mage.at.y < MID.y - 40, "split around a shared threat")
	check(archer.shooter.reserved.distance_to(mage.shooter.reserved) >= 64, "distinct retreat reservations")
	boss.pursuit.key = "player"
	_tick(75)
	check(_hit(archer) and _hit(mage), "split pair resumes fire")
	print("Pair gap ", archer.at.distance_to(mage.at), "  hits ", _hit(archer), " ", _hit(mage))

	_place(MID, MID + Vector2(150, 0), MID - Vector2(310, 0))
	boss.pursuit.key = archer.id
	var start: Vector2 = archer.at
	for i in 120:
		boss.at = archer.at - Vector2(150, 0)
		_tick(1)
		if not archer.shooter.retreating:
			break
	var moved := start.distance_to(archer.at)
	check(moved >= 319 and moved <= 320.1, "320 px pursuit limit")
	_tick(11)
	check(is_finite(archer.last_attack), "recovery window allows a counterattack")


func _orders() -> void:
	_place(MID, MID + Vector2(130, 0), MID + Vector2(-230, 0))
	var here: Vector2 = archer.at
	field._party_command(field.party.orders.Command.HOLD)
	_tick(30)
	check(here == archer.at and _hit(archer), "hold position still shoots")
	field._party_command(field.party.orders.Command.STOP)
	_tick(40)
	check(here == archer.at and not archer.shooter.aiming, "stop holds fire")
	field._party_command(field.party.orders.Command.RALLY)
	_tick(8)
	check(not archer.has("focus") and here != archer.at, "rally overrides retreat")
	_place(MID, MID + Vector2(275, 0), MID - Vector2(280, 0))
	_tick(5)
	archer.stun_until = field.clock + 1.0
	_tick(3)
	check(archer.shooter.charge == 0 and not archer.shooter.aiming, "stun interrupts")
	boss.hp = 0
	_tick(2)
	check(not mage.shooter.aiming and not mage.has("focus"), "clear when combat ends")


func _company() -> void:
	# All eleven NPCs are active. Luke taking the target should end Lia's
	# flight only once she has enough room to cast, not at the instant of taunt.
	_place(MID, MID + Vector2(310, 0), MID + Vector2(0, -204))
	for actor: Dictionary in field.party.actors:
		actor.hp = actor.max_hp
	var guard: Dictionary = field.party.actors[2]
	guard.at = MID - Vector2(72, 0)
	boss.pursuit.key = mage.id
	_tick(4)
	check(mage.shooter.retreating and archer.shooter.charge > 0, "protect only the marked shooter")
	field.threat.lock(field, boss, guard.id, 3.0)
	_tick(2)
	check(boss.pursuit.key == guard.id and mage.shooter.retreating, "taunt does not cut retreat short")
	_tick(58)
	check(mage.at.distance_to(boss.at) >= 272 and _hit(mage) and _hit(archer), "full roster fires behind the guard")
	field._party_command(field.party.orders.Command.STOP)
	_tick(2)
	check(not mage.has("focus") and field.party.actors[3].has("focus"), "orders exclude volunteers")


func run() -> void:
	var game := root.get_node("Game")
	var ui: Control = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	game.start({"name":"레온","age":20,"gender":0,"skin":1,"eye":1,"armor":"Shirt","hair":1,"color":0,
		"attributes":{"vit":18,"str":26,"agi":23,"end":18,"for":10,"int":5,"cha":12,"luk":5},
		"weapon":ui.sheet.weapons.TrainingSword}, 1, 3978)
	game.player.adventurerRank = "G"
	game.player.party = {"members":["실버스텔라", "리아", "루크"]}
	game.raid.start()
	game.raid.state.seed = 3978
	game.raid.join()
	while game.raid.recruit(0):
		pass
	game.raid.acknowledge("ready")
	check(game.raid.depart(), "depart")
	rows = game.raid.participants()
	check(rows.size() == 12, "twelve human adventurers")
	ui._enter_field(ui.Expedition.RAID_TEST)
	field = ui.field
	field.set_process(false)
	boss = field.enemies[0]
	_pursuit()
	_wall()
	_pair()
	_orders()
	_company()
	print("Raid ranged failures ", failures)
	quit(1 if failures else 0)
