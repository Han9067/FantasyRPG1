extends "res://tests/raid_targeting.gd"

# Run with godot --headless --path . --script res://tests/raid_stability.gd
# Same character, different volunteers. Keep this independent of real save slots.
const ROUNDS := 18
const WATCH_SECONDS := 180
const ATLASES := ["death_flurry", "death_leap", "black_lightning"]
const OUTCOMES := ["victory", "retreat", "defeat"]
var previous := {}
var start_orphans: int
var serial := 0
var switches := PackedInt64Array()
var object_delta := 0
var town_nodes := 0


func cached_atlases() -> int:
	var count := 0
	for effect: String in ATLASES:
		if ResourceLoader.has_cached("res://assets/effects/%s.png" % effect):
			count += 1
	return count


func snapshot(label: String) -> void:
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	print(label, " bytes=", OS.get_static_memory_usage(), " nodes=", get_node_count(),
		" objects=", int(Performance.get_monitor(Performance.OBJECT_COUNT)), " orphans=", orphans,
		" textures=", game._textures.size(), " atlases=", cached_atlases())
	check(orphans == start_orphans, "no new orphan nodes")


func save_reload(label: String) -> void:
	var original: Dictionary = game.player
	check(game.save_slot(1) == OK, "write " + label)
	var store = game.JourneyStore.new(game.save_path, game._prepare_journey)
	print(label, " slot bytes=", FileAccess.get_file_as_bytes(store.path_for(1)).size())
	check(game.load_slot(1), "load " + label)
	for key in ["gold", "npcBags", "raidSerial", "raidStock"]:
		check(original.get(key) == game.player.get(key), label + " preserved " + key)


func watch() -> void:
	# Extend the encounter artificially without suppressing the boss, NPCs,
	# projectiles, area effects or combat log. This is a soak, not a balance run.
	field.enemies[0].hp = 10000000
	field.enemies[0].combat.max = 10000000
	field.raid_score.begin(field)
	for actor: Dictionary in field.party.actors:
		actor.hp = 10000000
		actor.max_hp = 10000000
		actor.combat.hp = 10000000
	field._hurt_player(100000)
	for frame in WATCH_SECONDS * HZ:
		field._process(1.0 / HZ)
		if field.closed:
			check(false, "unexpected end " + str(field.raid_report.outcome))
			return
		if frame % HZ == 0:
			check(field.raid_spectating and game.player.hp == 0 and not field.closed, "watching")
			await process_frame
		if (frame + 1) % (60 * HZ) == 0:
			snapshot("spectator %ds" % roundi((frame + 1.0) / HZ))
			check(field.combat_log.rows.size() <= field.combat_log.LIMIT, "bounded combat history")
	check(field.enemies[0].hp < 10000000, "attacks continue during spectating")


func retreat() -> void:
	field._return_to_city()
	var popup: Window = ui._top_modal()
	for button: Button in popup.find_children("*", "Button", true, false):
		if button.text == "철수하기":
			button.pressed.emit()
			return
	check(false, "withdrawal action")


func cycle(index: int) -> void:
	var raid = game.raid
	if index > 0:
		check(raid.start() and raid.join(), "register")
		raid.state.seed = 17000 + index
		while raid.recruit(0):
			pass
	raid.acknowledge("ready")
	check(raid.depart(), "departure")
	check(not raid.Settlement.settle(raid, previous), "reject stale payout")
	var wallets := {}
	for id: String in ["player"] + raid.state.allies + raid.state.npcs:
		wallets[id] = game.loot.wallet(id)
	var original: Dictionary = game.player
	var hp: int = original.hp
	var items: Array = original.items.duplicate(true)
	var before: Array = raid.stock().duplicate(true)
	ui._enter_field(ui.Expedition.RAID_TEST)
	field = ui.field
	field.set_process(false)
	await process_frame # Flush the outgoing town screen queued for deletion.
	check(cached_atlases() == ATLASES.size(), "all three textures ready at entry")
	var field_ref: WeakRef = weakref(field)
	var receipt := {}
	# A deferred retreat may free the field before the next process frame.
	field.returned.connect(func(_message): receipt.report = field.raid_report)
	check(field.party.actors.size() == 11 and wallets.size() == 12, "full roster")
	seed(711 + index)
	field._set_destination(Vector2(1152, 615))
	for frame in 6 * HZ:
		field._process(1.0 / HZ)
	snapshot("arena %d" % (index + 1))
	if index == ROUNDS - 3:
		await watch()
	var outcome: String = OUTCOMES[index % OUTCOMES.size()]
	match outcome:
		"victory":
			if field.raid_spectating:
				var source: String = field.party.actors[0].id
				field._deal_damage(field.enemies[0], 20000000, field.DamageKind.DIRECT, true, false, "", source)
			else:
				field._deal_damage(field.enemies[0], 20000000)
		"retreat":
			retreat()
			await process_frame
		"defeat":
			field._hurt_player(100000)
			for actor: Dictionary in field.party.actors:
				field._hurt_companion(actor, 100000)
	if outcome != "retreat":
		field._process(1.0 / HZ)
	if not receipt.has("report"):
		check(false, "missing receipt")
		return
	var report: Dictionary = receipt.report
	while ui.fading:
		await process_frame
	await process_frame
	check(field_ref.get_ref() == null, "field freed")
	check(cached_atlases() == 0, "battle atlas release")
	check(ui.path == "city" and is_same(game.player, original), "restored journey")
	check(game.player.hp == hp and game.player.items == items, "no raid losses in town")
	check(report.outcome == outcome and report.rows.size() == 12, "correct result")
	serial += 1
	check(report.id == "dk-%d" % serial and raid.state.is_empty(), "closed registration")
	check(not raid.Settlement.settle(raid, report), "reject duplicate payout")
	var popup: Window = ui._top_modal()
	var result = popup.find_child("RaidResult", true, false)
	var first_panel: int = result.detail_meter.get_instance_id()
	for i in 12:
		var objects := int(Performance.get_monitor(Performance.OBJECT_COUNT))
		var tick := Time.get_ticks_usec()
		result._select(i)
		switches.append(Time.get_ticks_usec() - tick)
		object_delta += int(Performance.get_monitor(Performance.OBJECT_COUNT)) - objects
		var row: Dictionary = report.rows[i]
		check(result.values.name.text == row.name and result.values.rank.text == "%d위" % row.rank, "selected row")
		check(result.values.paid.text == ui._guild_number(row.base + row.extra), "displayed payout")
		check(result.detail_meter.get_instance_id() == first_panel, "retained result controls")
		await process_frame
	popup.find_child("RaidConfirm", true, false).pressed.emit()
	await process_frame
	await process_frame
	check(not is_instance_valid(popup) and ui._top_modal() == null, "results closed")
	var won := outcome == "victory"
	var stock: Array = raid.stock()
	check(stock.size() == before.size() + int(won) and stock.slice(0, before.size()) == before, "city listings")
	if won:
		check(stock.back().id == report.id and stock.back().type == report.type, "one listing per win")
	var paid := 0
	for row: Dictionary in report.rows:
		var delta: int = game.loot.wallet(row.id) - wallets[row.id]
		check(delta == row.base + row.extra, "individual wallet " + row.id)
		paid += delta
	check(paid == (120000 + floori(report.price * 0.6) if won else 0), "conserved payout")
	previous = report
	if index == 0:
		town_nodes = get_node_count()
	check(get_node_count() == town_nodes, "stable city node count")
	snapshot("round %d %s" % [index + 1, outcome])


func run() -> void:
	game = root.get_node("Game")
	ui = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	seed(1257)
	game.save_path = "user://raid-stability-%d.cfg" % Time.get_ticks_usec()
	role = "guard"
	if loadout(0).is_empty():
		quit(1)
		return
	save_reload("before")
	var guild: Node = root.get_node("Guild")
	var points: int = guild.ledger().contribution
	start_orphans = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	Engine.time_scale = 8.0
	for i in ROUNDS:
		if i == 9:
			game.player.city = 4
			game._advance_days(7)
			check(game.raid.stock().is_empty(), "cannot trade abroad")
		await cycle(i)
		if failures:
			quit(1)
			return
	check(guild.ledger().contribution == points, "no guild credit")
	save_reload("both cities")
	check(game.raid.stock().size() == 3 and game.player.raidStock.size() == 6, "city stocks")
	game._advance_days(52)
	check(game.player.raidStock.size() == 6, "day 59")
	game._advance_days(1)
	check(game.player.raidStock.size() == 3 and game.raid.stock().size() == 3, "remote expiry")
	save_reload("one city")
	game.player.city = 1
	game._advance_days(7)
	check(game.player.get("raidStock", []).is_empty(), "all expired")
	save_reload("expired")
	snapshot("end")
	switches.sort()
	print("Switches=", switches.size(), " median_us=", switches[floori(switches.size() / 2.0)],
		" p95_us=", switches[ceili(0.95 * switches.size()) - 1], " net_objects=", object_delta)
	print("Raid stability failures ", failures)
	quit(int(failures > 0))
