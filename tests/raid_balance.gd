extends SceneTree

# Headless paired trials. Retain whole NPC teams at both cut points. The
# 16-person comparison changes the simulated roster, never the saved limit.
const HZ := 30
const CITIES := [1, 4, 6, 9]
const ARMAMENT := ["plate_armor", "gauntlet", "greave", "bascinet", "warhammer", "kite_shield"]
var game: Node
var ui: Control
var ranged_trial := false


func _initialize() -> void:
	call_deferred("run")


func lineup(trial: int, mastery: int, potion: String) -> Array:
	var world := 3978 if trial < 4 else 716
	var stats := {"vit":100, "str":65, "agi":47, "end":52, "for":39, "int":5, "cha":6, "luk":18}
	game.start({"name":"레온", "age":20, "gender":0, "skin":1, "eye":1, "armor":"Shirt",
		"hair":1, "color":0, "attributes":stats, "weapon":ui.sheet.weapons.TrainingSword}, CITIES[trial % 4], world)
	game.player.adventurerRank = "G"
	# Free the main hand. Otherwise the new one-handed weapon goes into
	# the offhand, where the shield subsequently replaces it.
	if not game.unequip(game.item_at_slot("left")):
		return []
	for key in ARMAMENT:
		if not game.add_item(key) or not game.equip(game.player.items[-1]):
			return []
	if game.attack_weapon("left").get("type") != "warhammer" or game.item_at_slot("right").get("type") != "kite_shield":
		return []
	for skill in ["mace", "heavy_armor", "shield"]:
		game.player.skills[skill].level = mastery
	for i in 12:
		if not game.add_item(potion):
			return []
	if ranged_trial:
		game.player.party = {"members":["실버스텔라", "리아"]}
	game.raid.start()
	game.raid.join()
	if ranged_trial:
		game.raid.state.seed = 10017 + trial * 13
		while game.raid.recruit(0):
			pass
		return game.raid.state.npcs if game.raid.ready() else []
	var rng := RandomNumberGenerator.new()
	rng.seed = world + trial * 397
	for attempt in 150:
		var group := []
		var split := false
		while group.size() < 15:
			var ids: Array = game.raid.Muster.recruit(group, rng, 15 - group.size())
			if ids.is_empty():
				break
			group.append_array(ids)
			if group.size() == 11:
				split = true
		if split and group.size() == 15:
			return group
	return []


func control_hero(field: Control, boss: Dictionary, frame: int, potion: String) -> void:
	if game.player.hp <= 220 and game.consumable_remaining(potion) == 0:
		for item: Dictionary in game.player.items:
			if item.type == potion:
				game.use_item(item)
				break
	var gap: float = field.position_on_map.distance_to(boss.at)
	if field.clock > 3 and frame % 4 == 0 and gap > 56:
		field._set_destination(boss.at + boss.at.direction_to(field.position_on_map) * 51)
	if gap <= 65:
		field._basic_attack(true)


func battle(group: Array, trial: int, mastery: int, potion: String) -> void:
	var raid = game.raid
	raid.state.npcs = group
	raid.state.status = "standby"
	raid.state.announced = true
	ui._enter_field(ui.Expedition.RAID_TEST)
	var field: Control = ui.field
	field.set_process(false)
	var boss: Dictionary = field.enemies[0]
	seed(710 + trial * 27)
	field._set_destination(Vector2(1152, 615))
	var timings := []
	var strikes := {}
	var close_frames := 0
	var alive_frames := 0
	var max_paths := 0
	var changes := 0
	var target := "player"
	var stock: int = game.quantity(potion)
	for i in 90 * HZ:
		if field.closed or boss.hp <= 0:
			break
		control_hero(field, boss, i, potion)
		var start := Time.get_ticks_usec()
		field._process(1.0 / HZ)
		if field.company.engaged:
			timings.append(Time.get_ticks_usec() - start)
			if ranged_trial:
				max_paths = maxi(max_paths, field.company._paths)
				for actor: Dictionary in field.party.actors:
					if actor.ranged and actor.hp > 0:
						alive_frames += 1
						if actor.at.distance_to(boss.at) <= 100:
							close_frames += 1
		if boss.has("pursuit"):
			for hit: Dictionary in boss.pursuit.hits:
				strikes[hit.key] = true
			if boss.pursuit.key != target:
				target = boss.pursuit.key
				changes += 1
	timings.sort()
	strikes.erase("player")
	var actors: Array = field.party.actors
	if ranged_trial:
		var shooters := actors.filter(func(a): return a.ranged)
		print("RANGED ", JSON.stringify({"trial":trial, "shooters":shooters.size(),
			"ranged_hits":shooters.filter(func(a): return strikes.has(a.id)).size(),
			"survive":shooters.filter(func(a): return a.hp > 0).size(), "paths":max_paths,
			"close":close_frames, "total":alive_frames}))
	print("RESULT ", JSON.stringify({"trial":trial, "mastery":mastery, "size":raid.count(),
		"potion":potion, "count":stock - game.quantity(potion), "changed":changes,
		"hitters":strikes.size(), "win":boss.hp <= 0, "hp":maxf(0, boss.hp),
		"fallen":actors.filter(func(a): return a.hp <= 0).size(), "hero":game.player.hp,
		"elapsed":field.clock, "us95":timings[int(timings.size()*0.95)] if timings else 0}))
	field.free()


func run() -> void:
	game = root.get_node("Game")
	ui = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	# --ranged exercises the live 12-seat team. The default keeps the legacy
	# 12 versus 16 comparison available for earlier balance reports.
	ranged_trial = "--ranged" in OS.get_cmdline_user_args()
	var scenarios := [[20, "health_superior"]]
	if not ranged_trial:
		scenarios.append_array([[0, "health_superior"], [0, "health_supreme"]])
	for scenario in scenarios:
		for trial in 8:
			var group := lineup(trial, scenario[0], scenario[1])
			if group.is_empty():
				printerr("Missing loadout or matched team ", trial)
				quit(1)
				return
			if not ranged_trial:
				battle(group.slice(0, 11), trial, scenario[0], scenario[1])
			battle(group, trial, scenario[0], scenario[1])
	quit()
