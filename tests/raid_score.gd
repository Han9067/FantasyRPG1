extends "res://tests/raid_targeting.gd"

# Exercise real hit, missile, status, heal and committed attack hooks. The
# fixture inherits a 12-seat roster with a skilled shield user in seat four.
func rows() -> Dictionary:
	var by_id := {}
	for row: Dictionary in field.raid_score.finish(field):
		by_id[row.id] = row
	return by_id


func adjudication() -> void:
	reset()
	field.raid_score.begin(field)
	archer.at = MID + Vector2.LEFT * 48
	archer.hp = 1
	field.threat.record(field, boss, archer, 20)
	field._tick_enemy(boss, 0.001)
	check(boss.get("swing_key") == archer.id, "initial archer commitment")
	field.company.tactics.protect(field, boss)
	check(field.Threat.current(boss) == guard.id, "shield intervenes")
	field.provoke(boss, 3.0)
	check(field.Threat.current(boss) == guard.id, "overlapping provoke ignored")
	# The first swing misses after its original target walks away. The
	# guard receives credit for the next two swings and only one rescue.
	archer.at = MID + Vector2.UP * 380
	for i in 3:
		if i > 0:
			boss.humanoid.cooldown = 0.0
			field._tick_enemy(boss, 0.001)
			check(boss.get("swing_key") == guard.id, "guard commitment")
		field.clock += 0.5
		field._tick_enemy(boss, 0.9)
	field.raid_score.resolve()
	var scores := rows()
	check(scores[archer.id].guards == 1 and scores[archer.id].defense == 20, "original victim gets miss")
	check(scores[guard.id].guards == 2 and scores[guard.id].protection == 25, "one rescue across two attacks")
	check(scores.player.total == 0, "immune taunt gets no points")


func cancelled() -> void:
	reset()
	field.raid_score.begin(field)
	field.threat.record(field, boss, guard, 20)
	boss.humanoid.cooldown = 0.0
	field._tick_enemy(boss, 0.001)
	check(boss.get("swing_key") == guard.id, "guard targeted")
	field.skills.apply_status(boss, "기절", 0)
	field._tick_enemy(boss, 0.2)
	check(not boss.has("swing_key"), "stun cancels attack")
	field._hit_companion(guard, boss.combat, 0.2)
	var scores := rows()
	check(scores[guard.id].guards == 0, "cancelled attack and area damage excluded")
	check(scores[guard.id].rank == 1 and scores.player.rank == 1, "shared zero rank")
	boss.erase("status")


func caps_and_reset() -> void:
	reset()
	var ledger = field.raid_score
	ledger.begin(field)
	var half := floori(boss.combat.max * 0.5)
	ledger.damage(guard.id, half)
	ledger.damage("player", half)
	for id: String in [guard.id, "player"]:
		for i in 6:
			if i % 2 == 0:
				ledger.taunt(id, true)
			ledger.commit(id, true)
			ledger.resolve()
	var scores := rows()
	check(scores.size() == 12, "all participants")
	check(scores[guard.id].defense == 100 and scores[guard.id].protection == 50, "caps shared proportionally")
	check(scores.player.total == 500 and scores.player.rank == 1 and scores[guard.id].rank == 1, "tied MVPs")
	check(scores[archer.id].rank == 3, "next rank skips tied places")
	ledger.damage("player", 1)
	check(rows().player.damage == half, "final snapshot is frozen")
	ledger.begin(field)
	check(rows().player.total == 0, "new battle starts at zero")


func holy_spring() -> void:
	reset()
	field.skills.reset()
	field.raid_score.begin(field)
	game.player.activeSkills.append("healing_spring")
	game.player.mp = 100
	game.player.hp = game.stats().hp - 1
	field.position_on_map = MID
	for i in field.party.actors.size():
		var actor: Dictionary = field.party.actors[i]
		actor.at = MID + Vector2.RIGHT.rotated(i * TAU / 11.0) * 95.0
		actor.hp = actor.max_hp - 1
	check(field.party.actors.size() == 11 and field.skills.cast("healing_spring", MID), "spring in a full raid")
	field.clock += 1.0
	field.skills.advance(1.0)
	check(game.player.hp == game.stats().hp, "caster inside pool")
	for actor: Dictionary in field.party.actors:
		check(actor.hp == actor.max_hp, "raid ally inside pool")
	field.clock += 1.0
	field.skills.advance(1.0)
	var result: Dictionary = rows().player
	check(result.healing == 11 and result.support == 11 and result.total == 0, "no overheal, self credit or extra points")
	field.skills.reset()


func mass_heal() -> void:
	reset()
	field.raid_score.begin(field)
	game.player.activeSkills.append("mass_heal")
	game.player.mp = 100
	field.position_on_map = Vector2(292, 354)
	guard.at = Vector2(292, 470)
	guard.hp -= 1
	game.player.hp = game.stats().hp
	check(not field.skills.cast("mass_heal", guard.at) and not field.skills.cast("mass_heal", field.position_on_map)
		and game.player.mp == 100, "brazier blocks both initial aim and healing from the center")
	field.position_on_map = MID
	game.player.hp -= 1
	for i in field.party.actors.size():
		var actor: Dictionary = field.party.actors[i]
		actor.at = MID + Vector2.RIGHT.rotated(i * TAU / 11.0) * 95.0
		actor.hp = actor.max_hp - 2
	check(field.skills.cast("mass_heal", MID) and game.player.mp == 52
		and game.player.hp == game.stats().hp and field.skills.holy.gains.size() == 12, "instant recovery for full raid")
	var result: Dictionary = rows().player
	check(result.healing == 22 and result.support == 11 and result.total == 0, "only actual HP restored to other participants counts")
	field.skills.reset()


func divine_ward() -> void:
	reset()
	field.raid_score.begin(field)
	game.player.activeSkills.append("divine_ward")
	game.player.mp = 100
	field.position_on_map = MID
	check(field.party.actors.size() == 11 and field.skills.cast("divine_ward", archer.at, archer), "ward a raid member")
	var hp: int = archer.hp
	field._hurt_companion(archer, 15)
	var result: Dictionary = rows().player
	check(archer.hp == hp and field.skills.holy.ward_remaining(field, archer) > 0 and result.healing == 0,
		"raid shield absorbs damage without claiming HP restoration")
	game.player.activeSkills.append("divine_blessing")
	var initial: Dictionary = archer.combat
	check(field.skills.cast("divine_blessing", archer.at, archer)
		and is_equal_approx(archer.combat.attacks[0].power, initial.attacks[0].power * 1.1)
		and is_equal_approx(archer.combat.defense, initial.defense * 1.15)
		and rows().player.healing == 0, "raid blessing empowers bow and defense without healing points")
	field.skills.reset()
	check(is_same(archer.combat, initial), "raid reset removes temporary bonuses")


func attribution() -> void:
	reset()
	boss.hp = boss.combat.max
	field.raid_score.begin(field)
	field.party.orders._register(boss, field.clock)
	var before := int(boss.hp)
	var target: Vector2 = field._enemy_bounds(boss).get_center()
	var origin := target - Vector2(90, 0)
	field.shots.append({"at":origin, "origin":origin, "direction":Vector2.RIGHT, "left":600.0,
		"companion":true, "owner":archer, "npc_attack":archer.combat.attacks[0],
		"launch_stats":archer.combat, "epoch":field.party.orders.epoch})
	field._tick_shots(0.25)
	var arrow := before - int(boss.hp)
	check(arrow > 0, "arrow connects")
	before = int(boss.hp)
	field.skills.emit(game.data.active.magic_arrow, target, 80, -1, guard)
	field.skills.advance(0.5)
	var spell := before - int(boss.hp)
	check(spell > 0, "magic missile connects")
	field.skills.apply_status(boss, "화상", 80, 0.6, archer.id)
	field.skills.apply_status(boss, "중독", 0, 1.1, guard.id)
	field.skills.apply_status(boss, "기절", 0, 1.0)
	var poison := maxi(1, floori(boss.combat.max * 0.01))
	field.clock += 2.0
	field._hurt_companion(archer, archer.hp)
	field.skills.tick_status(boss)
	guard.hp -= 5
	field.skills._heal(guard, 5)
	game.player.hp -= 8
	field.skills._heal(game.player, 8)
	field.clock += 3.0
	before = int(boss.hp)
	field._hit(boss, 1000000, false)
	var scores := rows()
	check(scores.player.damage == before and scores[guard.id].damage == spell + poison, "spell, independent poison and clipped finishing strike")
	check(scores[archer.id].damage == arrow + 8 and scores[archer.id].down, "status retains fallen owner")
	check(scores[archer.id].seconds == 2 and scores.player.seconds == 5, "participation stops on fall")
	check(scores.player.healing == 5 and scores.player.support == 1 and scores.player.total == scores.player.attack, "ally healing only, unscored")
	var total := 0
	for row: Dictionary in scores.values():
		total += row.damage
	check(total == boss.combat.max, "boss HP conserved across all owners")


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
	check(game.raid.depart(), "depart")
	ui._enter_field(ui.Expedition.RAID_TEST)
	field = ui.field
	field.set_process(false)
	trained_guard(field)
	boss = field.enemies[0]
	guard = field.party.actors[2]
	archer = field.party.actors[0]
	var guild: Node = root.get_node("Guild")
	guild.ledger().contribution = 421
	adjudication()
	cancelled()
	caps_and_reset()
	holy_spring()
	mass_heal()
	divine_ward()
	attribution()
	check(guild.ledger().contribution == 421, "guild progress unaffected")
	print("Raid score failures ", failures)
	quit(1 if failures else 0)
