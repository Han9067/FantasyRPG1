extends SceneTree

const Activity := preload("res://scripts/combat_activity.gd")
var failures := 0
var game: Node


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		failures += 1


func gear(p: Dictionary, left: String, right := "") -> void:
	p.items = []
	for hand: String in ["left", "right"]:
		var item := left if hand == "left" else right
		if not item.is_empty():
			p.items.append({"type":item, "slot":hand})


func play(activity: RefCounted, p: Dictionary, seconds: float, left: String, right := "") -> void:
	gear(p, left, right)
	activity.equip(p, game.data.items)
	while seconds > 0:
		activity.notice()
		activity.advance(p, minf(seconds, 30))
		seconds -= 30


func timing() -> void:
	var p := {"hp":100}
	gear(p, "sword", "shield")
	var clock := Activity.new()
	clock.begin(p, game.data.items)
	check(p.preferredWeapon == "sword_shield" and p.combatStyle == "melee", "old slot with shield")
	clock.advance(p, 60)
	check(p.combatActivity.runs.is_empty(), "idle arrival")
	clock.notice()
	for i in 2000:
		clock.advance(p, 1.0 / 60)
	check(p.combatActivity.runs == [["sword_shield",30000]], "frame independence and idle cutoff")
	play(clock, p, 5, "", "")
	play(clock, p, 10, "axe", "sword")
	play(clock, p, 20, "mace", "mace")
	check(p.combatActivity.lifetimeMs == {"sword_shield":30000, "dual":30000}, "no unarmed or double counting")
	check(p.preferredWeapon == "sword_shield", "tie keeps current preference")
	play(clock, p, 1, "sword", "axe")
	check(p.preferredWeapon == "sword_shield", "hysteresis")
	play(clock, p, 3, "sword", "axe")
	check(p.preferredWeapon == "dual", "cross threshold")
	play(clock, p, 50, "bow", "arrow")
	check(p.preferredWeapon == "bow" and p.combatStyle == "melee", "independent weapon and style")
	p.hp = 0
	play(clock, p, 60, "staff")
	check(not p.combatActivity.lifetimeMs.has("staff"), "dead players gain no time")


func rolling() -> void:
	var p := {"hp":100,"items":[]}
	var clock := Activity.new()
	clock.begin(p, game.data.items)
	play(clock, p, 18000, "sword")
	play(clock, p, 9449, "staff")
	check(p.preferredWeapon == "sword" and p.combatStyle == "melee", "below five percentage points")
	var restored: Dictionary = bytes_to_var(var_to_bytes(p))
	clock = Activity.new()
	clock.begin(restored, game.data.items)
	check(restored == p, "save roundtrip preserves history")
	play(clock, restored, 1, "staff")
	check(restored.preferredWeapon == "staff" and restored.combatStyle == "magic", "five point boundary")
	check(restored.combatActivity.runs == [["sword",8550000],["staff",9450000]], "partial cutoff")
	play(clock, restored, 18001, "bow", "arrow")
	check(restored.combatActivity.runs == [["bow",18000000]], "old entries evicted")
	check(restored.combatActivity.lifetimeMs == {"sword":18000000,"staff":9450000,"bow":18001000}, "lifetime totals")
	restored.combatActivity.runs = [["corrupt",100]]
	Activity.ensure(restored, game.data.items)
	check(restored.combatActivity.runs.is_empty() and restored.hp == 100, "recover damaged optional clock")


func rapid_swaps() -> void:
	var p := {"hp":100,"items":[]}
	var clock := Activity.new()
	clock.begin(p, game.data.items)
	for i in Activity.MAX_RUNS:
		play(clock, p, 1, "sword" if i % 2 == 0 else "staff")
	play(clock, p, 0.001, "bow", "arrow")
	check(p.combatActivity.runs.size() < Activity.MAX_RUNS, "bounded size under extreme swapping")
	clock.begin(p, game.data.items)
	check(clock._by_weapon == {"sword":8999999,"staff":9000000,"bow":1}, "compaction preserves weapon totals")
	check(clock._span == Activity.WINDOW_MS, "exact window after compaction")
	play(clock, p, 18000, "bow", "arrow")
	check(p.combatActivity.runs == [["bow",18000000]], "compacted history expires normally")


func expedition(ui: Control) -> void:
	game.start({"name":"루나","age":20,"gender":0,"skin":1,"eye":1,"armor":"Shirt",
		"hair":1,"color":0,"attributes":{"vit":10,"str":10,"agi":10,"end":10,"for":10,"int":10,"cha":10,"luk":10},
		"weapon":ui.sheet.weapons.TrainingSword}, 1, 3978)
	var p: Dictionary = game.player
	check(p.get("preferredWeapon") == "sword" and p.get("combatStyle") == "melee", "starting loadout")
	ui._enter_field(game.data.regions.filter(func(r): return r.id == "grassland")[0])
	var field: Control = ui.field
	field.set_process(false)
	field._process(0.1)
	check(p.combatActivity.runs.is_empty(), "idle field")
	field._basic_attack()
	field._process(0.1)
	check(p.combatActivity.runs == [["sword",100]], "basic attack")
	var store = game.JourneyStore.new(game.save_path, game._prepare_journey)
	var encoded: String = store._encode(1, {"player":p, "journal":game.log_entries})
	var slot: Dictionary = store._decode(1, encoded, false).get("player", {})
	check(slot.get("combatActivity") == p.combatActivity and slot.get("preferredWeapon") == "sword", "journey slot codec")
	var legacy := p.duplicate(true)
	for key in ["combatActivity", "preferredWeapon", "combatStyle"]:
		legacy.erase(key)
	encoded = store._encode(1, {"player":legacy, "journal":game.log_entries})
	slot = store._decode(1, encoded, false).get("player", {})
	check(slot.get("combatActivity") == {"runs":[], "lifetimeMs":{}} and slot.get("preferredWeapon") == "sword"
		and slot.get("combatStyle") == "melee", "old journey gains equipped preference without synthetic history")
	field.combat_activity.advance(p, 30)
	p.activeSkills = ["magic_arrow"]
	p.activeProgress = {"magic_arrow":{"level":1,"xp":0}}
	var aim: Vector2 = field.position_on_map + Vector2.RIGHT * 100
	p.mp = 0
	check(not field.skills.cast("magic_arrow", aim), "out of mana")
	field._process(0.1)
	check(p.combatActivity.runs == [["sword",30000]], "failed cast cannot reset inactivity")
	p.mp = 40
	check(field.skills.cast("magic_arrow", aim), "cast")
	field._process(0.1)
	check(p.combatActivity.runs == [["sword",30100]], "successful cast")
	check(game.add_item("axe") and game.equip(p.items.back()), "offhand")
	field.refresh_slots()
	field._process(0.1)
	check(p.combatActivity.runs.back() == ["dual",100], "recheck weapons on inventory close")
	field.combat_activity.advance(p, 30)
	field.walk_target = field.position_on_map + Vector2.RIGHT * 100
	field._process(0.1)
	check(p.combatActivity.runs.back() == ["dual",30000], "movement wakes clock")
	var before: Dictionary = p.combatActivity.duplicate(true)
	ui._enter_field(ui.Expedition.BOSS_TEST)
	field = ui.field
	field.set_process(false)
	field._basic_attack()
	field._process(0.1)
	check(before == game.player.combatActivity, "test map ignores combat")


func run() -> void:
	game = root.get_node("Game")
	var ui: Control = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	timing()
	rolling()
	rapid_swaps()
	expedition(ui)
	print("Combat activity failures ", failures)
	quit(1 if failures else 0)
