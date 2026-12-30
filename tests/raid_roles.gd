extends "res://tests/raid_balance.gd"

# Run this same driver against both imports. The live lineups use the same
# city, world, volunteer and battle seeds as raid_balance.gd --ranged.
const BUILDS := {
	"mace":"warhammer", "sword":"falchion", "axe":"bandit_longaxe", "spear":"partisan",
	"polearm":"poleaxe", "bow":"sniper_longbow", "magic":"silver_decorated_staff", "support":"silver_decorated_staff",
	"guard":"warhammer", "escort":"silver_decorated_staff", "veteran":"silver_decorated_staff"
}
var role: String


func loadout(trial: int) -> Array:
	var stats := {"vit":100,"str":65,"agi":47,"end":52,"for":39,"int":5,"cha":6,"luk":18}
	if role in ["magic","support","escort","veteran"]:
		stats.merge({"str":26,"agi":34,"end":42,"for":48,"int":58}, true)
	if role == "bow":
		stats.merge({"str":47,"agi":65}, true)
	game.start({"name":"레온","age":20,"gender":0,"skin":1,"eye":1,"armor":"Shirt",
		"hair":1,"color":0,"attributes":stats,"weapon":ui.sheet.weapons.TrainingSword},
		CITIES[trial % 4], 3978 if trial < 4 else 716)
	game.player.adventurerRank = "G"
	# Free the main hand. Otherwise the new one-handed weapon goes into
	# the offhand, where the shield subsequently replaces it.
	if not game.unequip(game.item_at_slot("left")):
		return []
	var gear := ARMAMENT.slice(0, 4)
	gear.append(BUILDS[role])
	if role in ["mace","guard","sword"]:
		gear.append("kite_shield")
	if role == "bow":
		gear.append("arrow")
	for item in gear:
		if not game.add_item(item) or not game.equip(game.player.items.back()):
			printerr("Cannot equip ", item)
			return []
	if role in ["mace","guard","sword"] and game.item_at_slot("right").get("type") != "kite_shield":
		return []
	if game.attack_weapon("left").get("type","") != BUILDS[role]:
		printerr("Unusable weapon ", BUILDS[role])
		return []
	if role == "bow":
		game.item_at_slot("right").quantity = 300
		if game.arrow_count() != 300:
			return []
	if role in ["magic","support","escort","veteran"]:
		game.player.activeSkills = ["magic_arrow","heal"]
		game.player.activeProgress = {"magic_arrow":{"level":10,"xp":0},"heal":{"level":10,"xp":0}}
	for skill in ["mace","heavy_armor","shield","sword","axe","spear","polearm","bow","normal_magic"]:
		game.player.skills[skill].level = 20
	for i in 12:
		if not game.add_item("health_superior"):
			return []
	game.player.party = {"members":["실버스텔라","리아"]}
	game.raid.start()
	game.raid.join()
	game.raid.state.seed = 10017 + trial * 13
	while game.raid.recruit(0):
		pass
	return game.raid.state.npcs if game.raid.ready() else []


func command(field: Control, boss: Dictionary, frame: int) -> void:
	if not role in ["magic","bow","support","escort","veteran"]:
		control_hero(field, boss, frame, "health_superior")
		return
	if game.player.hp <= 220 and game.consumable_remaining("health_superior") == 0:
		for item: Dictionary in game.player.items:
			if item.type == "health_superior":
				game.use_item(item)
				break
	var gap: float = field.position_on_map.distance_to(boss.at)
	if field.clock <= 3:
		return
	if frame % 4 == 0 and gap > 340:
		field._set_destination(boss.at + boss.at.direction_to(field.position_on_map) * 305)
	if gap > 400:
		return
	if role == "bow":
		field._basic_attack(true)
		return
	if role == "support" and field.cooldowns.get("heal",0) <= 0:
		var target := {}
		var ratio := 0.75
		for actor: Dictionary in field.party.actors:
			if actor.hp > 0 and actor.hp < ratio * actor.max_hp and field.skills.reachable(actor, game.data.active.heal.castDistance):
				target = actor
				ratio = float(actor.hp) / actor.max_hp
		if not target.is_empty() and field.skills.cast("heal", target.at, target):
			return
	# A support adventurer leaves time and mana for allies.
	if role == "support" and frame % (HZ * 3) != 0:
		return
	if field.cooldowns.get("magic_arrow",0) <= 0 and game.player.mp >= 1:
		field.skills.cast("magic_arrow", field._enemy_bounds(boss).get_center())


func veteran(field: Control) -> Dictionary:
	# Check the entire population at full HP, independently of enlistment.
	var tally := [0,0,0,0]
	var found := {}
	for npc: Dictionary in game.player.randomNpcs:
		var gear: Dictionary = npc.equipment
		if field.Threat.taunt_level(npc) <= 0 or game.data.items.get(gear.get("right",""),{}).get("weaponClass") != "방패":
			continue
		if game.data.items.get(gear.get("left",""),{}).get("hands") != 1:
			continue
		var stats: Dictionary = game.npc_stats(npc)
		var hit: int = field.company.tactics.incoming(field.enemies[0].combat.damage, stats.defense)
		var safe := mini(3, floori(float(stats.hp - 1)/hit))
		tally[safe] += 1
		if safe == 3 and not field.threat.units.has(npc.id):
			found = npc
	print("POPULATION ",tally)
	return found


func trained_guard(field: Control) -> bool:
	# A test-only substitution in slot four. Leave the actual roster intact.
	var rows: Array = game.raid.participants().duplicate(true)
	if role == "veteran":
		var candidate := veteran(field)
		if candidate.is_empty():
			return false
		rows[3].actor = candidate.duplicate(true)
	else:
		var npc: Dictionary = rows[3].actor
		npc.attributes = {"vit":100,"str":65,"agi":47,"end":52,"for":39,"int":5,"cha":6,"luk":18}
		npc.skills = [{"id":"taunt","level":1}]
		npc.equipment = field.party.Profiles.profile().equipment
		npc.equipment.left = "warhammer"
		npc.equipment.right = "kite_shield"
		npc.hp = 400
	field.party.actors.clear()
	field.company = field.RaidCompany.new(field, rows, field.RaidArena.formation(12))
	field.threat.enter(field)
	return true


func simulate(trial: int) -> void:
	game.raid.state.status = "standby"
	game.raid.state.announced = true
	ui._enter_field(ui.Expedition.RAID_TEST)
	var field: Control = ui.field
	field.set_process(false)
	if role in ["guard","escort","veteran"]:
		if not trained_guard(field):
			# Do not substitute an artificial guard if the world has none.
			field.free()
			return
	var boss: Dictionary = field.enemies[0]
	seed(710 + trial * 27)
	field._set_destination(Vector2(1152, 615 if role not in ["magic","bow","escort","veteran"] else 722))
	var timings := []
	var tracked := 0
	var changed := 0
	var previous := ""
	var paths := 0
	var casters := {}
	var active := {}
	var survived := 0
	var interrupted := 0
	var casts := 0
	var heals := 0
	var count := 0
	var candidates := []
	for a: Dictionary in field.party.actors:
		if field.Threat.taunt_level(a)>0 and game.data.items.get(a.equipment.get("right",""),{}).get("weaponClass")=="방패":
			count += 1
			var hit := maxi(1, floori(1.1*boss.combat.damage*boss.combat.damage/(boss.combat.damage+a.combat.defense)))
			candidates.append([a.max_hp,a.combat.defense,floori(float(a.hp-1)/hit)])
	print("GUARDS ",role," ",trial," ",JSON.stringify(candidates))
	for frame in 90 * HZ:
		if field.closed or boss.hp <= 0:
			break
		var ready: bool = field.cooldowns.get("heal",0) <= 0
		command(field, boss, frame)
		if ready and field.cooldowns.get("heal",0) > 0:
			heals += 1
		var start := Time.get_ticks_usec()
		field._process(1.0/HZ)
		var elapsed := Time.get_ticks_usec()-start
		if not field.company.engaged:
			continue
		timings.append(elapsed)
		paths = maxi(paths,field.company._paths)
		var k: String = field.Threat.current(boss)
		tracked += int(k=="player")
		changed += int(not previous.is_empty() and previous!=k)
		previous = k
		if not active.is_empty():
			if active.hp<=0:
				interrupted += 1
				active = {}
			elif not boss.has("taunt_until") or field.clock+0.000001>=boss.taunt_until:
				survived += 1
				active = {}
		if boss.has("taunt_until") and not k=="player" and field.threat.units[k].get("taunt_started",-1)==field.clock:
			active = field.threat.units[k]
			casters[k] = true
			casts += 1
	timings.sort()
	var actors: Array = field.party.actors
	var down := actors.filter(func(a): return a.hp<=0).size()
	print("RUN ",JSON.stringify({"role":role,"trial":trial,"members":actors.size()+1,"level":game.level(),
		"win":boss.hp<=0,"hp":maxf(0,boss.hp),"hero":game.player.hp,"time":field.clock,"down":down,
		"potions":12-game.quantity("health_superior"),"heals":heals,"frames":timings.size(),"player":tracked,
		"paths":paths,"changes":changed,"armed":count,"casts":casts,"full":survived,"failed":interrupted,
		"casters":casters.size(),"alive":actors.filter(func(a):return casters.has(a.id) and a.hp>0).size(),
		"p95":timings[int(timings.size()*0.95)] if timings else 0,"us":timings.reduce(func(s,t):return s+t,0)}))
	field.free()


func run() -> void:
	game = root.get_node("Game")
	ui = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	var selected := OS.get_cmdline_user_args()
	for key: String in BUILDS:
		if key == "veteran" and not selected.has(key):
			continue
		if not selected.is_empty() and not selected.has(key):
			continue
		role = key
		for trial in (1 if selected.has("quick") else 8):
			if loadout(trial).is_empty() or game.raid.count() != 12:
				printerr("Missing roster for ",role)
				quit(1)
				return
			simulate(trial)
	quit()
