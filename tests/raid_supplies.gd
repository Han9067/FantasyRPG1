extends "res://tests/raid_roles.gd"

# godot --headless --path . --script res://tests/raid_supplies.gd
var failures := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func run() -> void:
	game = root.get_node("Game")
	ui = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	role = "guard"
	var volunteers := loadout(0).filter(func(id): return id.begins_with("adventurer_"))
	game.raid.acknowledge("ready")
	if volunteers.size() < 5 or not game.raid.depart():
		printerr("Missing raid roster")
		quit(1)
		return

	# Keep the two joined allies and the generated volunteers from a real signup.
	# Set only the two test casters' weapon, skill and meters before field entry.
	for i in 2:
		var caster: Dictionary = game.social.person(volunteers[i])
		caster.equipment = {"left":"silver_decorated_staff"}
		caster.skills = [{"id":"magic_arrow", "level":1}] if i == 0 else []
		caster.attributes.vit = 90
		caster.attributes["for"] = 40
	var bags := {
		"silverstella":{"gold":7, "items":{"health":1}},
		"lia":{"gold":5, "items":{}},
		volunteers[2]:{"gold":5, "items":[]},
		volunteers[3]:{"gold":6, "items":{"health_lesser":1, "bread":3}},
		volunteers[4]:{"gold":8, "items":[{"type":"health", "quantity":2, "x":0, "y":0}]},
	}
	game.player.npcBags = bags
	var original: Dictionary = game.player
	var snapshot: Dictionary = original.duplicate(true)
	var field: Control = ui.Expedition.new()
	field.region = ui.Expedition.RAID_TEST
	root.add_child(field)
	field.set_process(false)
	if field.party.actors.size() == 11 and field.party.actors.all(func(a): return a.has("potion_counts")):
		_exercise(field, volunteers)
	else:
		check(false, "all eleven participants start with personal counts")
	check(game.player.items == snapshot.items, "no potion borrowed from hero")
	field.free()
	check(is_same(original, game.player) and original == snapshot, "raid exit restores original journey")
	print("Raid supplies failures ", failures)
	quit(1 if failures else 0)


func _exercise(field: Control, ids: Array) -> void:
	var ally: Dictionary = field.party.member("silverstella")
	var caster: Dictionary = field.party.member(ids[0])
	var other: Dictionary = field.party.member(ids[1])
	var empty: Dictionary = field.party.member(ids[2])
	var legacy: Dictionary = field.party.member(ids[3])
	var stocked: Dictionary = field.party.member(ids[4])
	check(ally.potion_counts.hp == 1 and field.party.member("lia").potion_counts.hp == 0, "joined bags only")
	check(caster.potion_counts == {"hp":3, "mp":2}, "unbagged trained volunteer receives finite kit")
	check(other.potion_counts == {"hp":3, "mp":0}, "staff alone does not grant mana supplies")
	check(empty.potion_counts == {"hp":0, "mp":0}, "empty volunteer bag is not replenished")
	check(legacy.potion_counts.hp == 1 and stocked.potion_counts.hp == 2, "old and current bag formats")
	for actor in [ally, caster, empty, legacy, stocked]:
		actor.hp = 1
	caster.mp = 0
	field.company.advance(field, 1.0 / HZ)
	check(caster.hp == 1 and caster.mp == 0, "no supplies spent before combat")
	field.clock = 4.0
	var boss: Dictionary = field.enemies[0]
	boss.at = Vector2(1152, 640)
	caster.at = boss.at + Vector2.RIGHT * 300
	field.threat.record(field, boss, ally, 1)
	field.company.advance(field, 1.0 / HZ)
	check(ally.hp == 21 and game.Potions.counts(ally.id).hp == 0, "ally spent one personal dose")
	check(empty.hp == 1 and legacy.hp == 51 and stocked.hp == 21, "independent volunteer bags")
	check(caster.hp == 101 and caster.mp == 50, "real raid tick and spell warm-up restore both meters")
	field.refresh_slots()
	check(caster.potion_counts == {"hp":2, "mp":1} and other.potion_counts.hp == 3, "refresh preserves kits")
	check(legacy.potion_counts.hp == 0 and stocked.potion_counts.hp == 1, "refresh preserves private consumption")
	check(not game.player.npcBags.has(caster.id), "test kit never becomes a private bag")

	caster.hp = 1
	caster.mp = 0
	field.clock = 6.99
	_drink(field, caster)
	check(caster.hp == 1 and caster.mp == 0, "three-second cooldowns")
	field.clock = 7.0
	caster.stun_until = 7.2
	_drink(field, caster)
	check(caster.hp == 1 and caster.mp == 0, "cannot drink while stunned")
	field.clock = 7.2
	_drink(field, caster)
	check(caster.hp == 101 and caster.mp == 50, "personal cooldowns expire independently")
	caster.hp = 0
	field.clock = 11.0
	_drink(field, caster)
	check(caster.hp == 0 and caster.potion_counts.hp == 1, "cannot revive from supplies")
	caster.hp = 1
	caster.mp = 0
	_drink(field, caster)
	field.refresh_slots()
	check(caster.hp == 101 and caster.mp == 0 and caster.potion_counts == {"hp":0, "mp":0}, "finite supplies")
	caster.hp = 1
	field.clock = 15.0
	_drink(field, caster)
	check(caster.hp == 1 and caster.mp == 0, "no refills after depletion")


func _drink(field: Control, actor: Dictionary) -> void:
	game.Potions.try_drink(field, actor, "hp")
	game.Potions.try_drink(field, actor, "mp", 5)
