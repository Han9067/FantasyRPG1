extends "res://tests/party17_balance.gd"

# Offline driver. Use the same movement, pickup and player potion policy as PARTY 17.
# godot --headless --path . --script res://tests/party18_balance.gd -- 10 ABCDEF
# stdout lines beginning with TRIP contain the per-adventurer ledger as JSON.
const SITES := ["grassland", "woodland", "orc_forest", "camp", "fort", "spider_cave"]
const TEAMS := {"A":[], "B":["luke"], "C":["luke","silverstella"], "D":["luke","silverstella","lia"],
	"E":["luke","ellian","gallon"], "F":["lia","serafina"]}
const ROSTER_SEED := 187214
const HP_STOCK := 4
const MP_STOCK := 6
var mage := ""
var team: Array = []
var stock := {}
var policy := {}
var site: String
var group: String
var equip := true
var sparse_rest := false


func run() -> void:
	game = root.get_node("Game")
	guild = root.get_node("Guild")
	var ui: Node = load("res://scenes/adventure.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	ui.hide()
	field_scene = load("res://scripts/expedition.gd")
	seed(ROSTER_SEED)
	game.start({"name":"레온","age":23,"gender":0,"skin":1,"eye":2,"hair":7,"color":2,
		"attributes":{"vit":34,"str":44,"agi":35,"end":37,"for":10,"int":5,"cha":15,"luk":5},
		"armor":"Shirt","weapon":ui.sheet.weapons.TrainingSword,"difficulty":game.NORMAL}, 1)
	var p: Dictionary = game.player
	p.randomNpcs = game.AdventurerRoster.new(game).generate(ROSTER_SEED)
	p.npcParties = game.NpcParties.new().generate(p.randomNpcs)
	for n in p.randomNpcs:
		if n.role == "staff" and n.level >= 100 and n.level <= 160 and game.npc_is_solo(n.id):
			mage = n.id
			break
	if mage.is_empty():
		printerr("Missing staff companion")
		quit(1)
		return
	p.gold = 50000
	p.adventurerRank = "D"
	p.items = []
	for spec in [["left","footman_longsword_new"], ["body","red_brigandine"]]:
		var item: Dictionary = game._new_item(spec[1])
		item.slot = spec[0]
		p.items.append(item)
	for n in HP_STOCK:
		game.add_item("health")
	game.clamp_resources()
	for stat in ["hp","sp","mp","actionPoints"]:
		p[stat] = game.stats()[stat]
	base = p.duplicate(true)
	for n in range(1, 5):
		samples[n] = {"sale":[]}
	var args := OS.get_cmdline_user_args()
	var rounds := maxi(1, int(args[0])) if args else 10
	var groups := args[1] if args.size() > 1 else "ABCDEF"
	equip = not args.has("no-upgrade")
	sparse_rest = args.has("sparse")
	var filter := args[2] if args.size() > 2 else ""
	for label: String in TEAMS:
		if not groups.contains(label):
			continue
		group = label
		team = TEAMS[group].duplicate()
		if group == "F":
			team.append(mage)
		for id: String in SITES:
			if filter in SITES and id != filter:
				continue
			if args.has("outposts") and id not in ["camp","fort"]:
				continue
			site = id
			_setup()
			for i in rounds:
				_outing(i)
				await process_frame
				if failures:
					quit(1)
					return
	print("DONE ", groups, " failures=", failures)
	quit(failures)


func _check(value: bool, why: String) -> void:
	if not value:
		failures += 1
		printerr("FAIL ",group," ",site," ",why)


func _setup() -> void:
	game.player = base.duplicate(true)
	game.log_entries.clear()
	var p: Dictionary = game.player
	p.party = {"members":[]}
	p.npcBags = {}
	stock = {"player":{"health":HP_STOCK}}
	policy = {"player":["str","vit","agi","end"]}
	if site not in ["camp","fort"]:
		region = game.data.regions.filter(func(r): return r.id == site)[0]
		p.city = int(region.city)
	p.cityReputation[str(p.city)] = 201
	for id: String in team:
		var npc: Dictionary = game.social.person(id)
		p.party.members.append({"id":id,"name":npc.name})
		stock[id] = {"health":HP_STOCK}
		policy[id] = ["str","vit","end"]
		if id == "luke":
			policy[id] = ["vit","end","str"]
		elif id == "silverstella":
			policy[id] = ["agi","vit","end"]
		elif id in ["lia","serafina",mage]:
			policy[id] = ["int","vit","int","end"]
			stock[id].magic = MP_STOCK
		p.npcBags[id] = {"items":stock[id].duplicate(),"gold":int(npc.gold)}
		game.gear.items(id)


func _enter_site(i: int) -> Control:
	if site in ["camp","fort"]:
		var random := RandomNumberGenerator.new()
		random.seed = TRIAL_SEED + i
		var job: Dictionary = guild._outposts(1, random)[int(site == "fort")]
		job.merge({"origin":1,"id":"test", "progress":0,"deadline":-1})
		guild.active()["test"] = job
		region = guild.expeditions()[0]
	seed(TRIAL_SEED + i)
	var f := field_scene.new() as Control
	f.region = region
	f.size = Vector2(1920,1080)
	root.add_child(f)
	f.set_process(false)
	_check(f.party.actors.size() == team.size(), "missing member")
	return f


func _level(id: String) -> int:
	return game.level() if id == "player" else int(game.social.person(id).level)


func _xp(id: String) -> int:
	return game.player.experience if id == "player" else game.player.get("npcExperience",{}).get(id,0)


func _invest(id: String, row: Dictionary) -> void:
	var initial: Dictionary = game.growth.quote(id,{})
	var gains := {}
	var keys: Array = policy[id]
	for i in initial.available:
		var key: String = keys[(initial.level + i) % keys.size()]
		gains[key] = gains.get(key, 0) + 1
	if not gains.is_empty():
		var offer: Dictionary = game.growth.quote(id,gains)
		_check(game.growth.apply(id,gains,initial.level,offer.spent), "ability investment")
	row.level = _level(id)
	row.stats = gains
	row.left_xp = _xp(id)


func _supply(id: String, row: Dictionary) -> void:
	var owned: Dictionary = game.loot.inventory(id).personal
	for type: String in stock[id]:
		var used: int = stock[id][type] - owned.get(type,0)
		_check(used >= 0, "unexpected potion drop")
		row[type] = used
		var price := int(game.data.items[type].price)
		row.cost += used * price
		for n in used:
			if id == "player":
				_check(game.buy("merchant",type), "player refill")
			elif game.loot.wallet(id) >= price:
				_check(game.gear.trade(id,"merchant",{"type":type},true), "NPC refill")
			else:
				_check(game.buy("merchant",type), "sponsor purchase")
				var bottle: Dictionary = game.player.items.filter(func(item): return item.type == type)[0]
				_check(game.gear.transfer("player",id,bottle,1), "sponsor transfer")
				row.support += price


func _upgrade(id: String, row: Dictionary) -> void:
	if id == "player" or not equip:
		return
	var npc: Dictionary = game.social.person(id)
	var boots: Dictionary = game.data.items.chain_boots
	if npc.equipment.get("feet") != "footman_boots" or not game.meets_requirements(boots,npc.attributes):
		return
	if game.loot.wallet(id) < boots.price + 4 * game.data.items.health.price or not game.stock("smith").has("chain_boots"):
		return
	_check(game.gear.trade(id,"smith",{"type":"chain_boots"},true), "boots purchase")
	var pair: Dictionary = game.gear.items(id).filter(func(item):return item.type == "chain_boots")[0]
	_check(game.gear.equip(id,pair), "boots equip")
	row.gear = int(boots.price)


func _kills() -> int:
	var n := 0
	for amount in guild.ledger().get("kills",{}).values():
		n += int(amount)
	return n


func _outing(i: int) -> void:
	var log := {"group":group,"area":site,"trip":i+1,"seed":TRIAL_SEED+i,"members":{}}
	for id: String in stock:
		log.members[id] = {"start":game.loot.wallet(id),"xp":-_xp(id),"before":_level(id),
			"health":0,"magic":0,"cost":0,"gear":0,"support":0,"down":0}
	var kills := _kills()
	var f := _enter_site(i)
	var safe := false
	for tick in (HUNT + EXIT_LIMIT) * HZ:
		if f.closed:
			break
		if tick >= HUNT * HZ and f._is_exit():
			f._return_to_city()
			safe = true
			break
		if tick % 3 == 0:
			if not f.loot_panel.pouch.is_empty():
				f._pickup()
			orders(f, tick >= HUNT * HZ)
		f._process(1.0 / HZ)
	log.timed_out = not f.closed
	_check(not log.timed_out, "failed to exit in time")
	if log.timed_out:
		f.free()
		return
	log.safe = safe
	log.time = snappedf(f.clock,0.01)
	log.members.player.down = int(not safe and not log.timed_out)
	for actor: Dictionary in f.party.actors:
		log.members[actor.id].down = int(actor.hp <= 0)
	log.kills = _kills() - kills
	log.floor = f.floor_index
	f.free()
	var sale := cash_out(stock.size())
	log.total = sale.gross
	log.units = sale.units
	var income := 0
	for id: String in stock:
		var row: Dictionary = log.members[id]
		row.share = game.loot.wallet(id) - row.start
		income += row.share
		row.xp += _xp(id)
		_check(row.xp == log.members.player.xp, "XP mismatch")
		_invest(id,row)
		_supply(id,row)
		if i >= 4:
			_upgrade(id,row)
	_check(income == sale.gross, "settlement mismatch")
	log.inn = 0
	if not sparse_rest or (i + 1) % 5 == 0 or not safe or log.members.values().any(func(v): return v.down):
		_check(game.rest(1), "inn")
		log.inn = game.INN_DAILY_COST
	var change := 0
	var net: int = sale.gross - log.inn
	for id: String in stock:
		var row: Dictionary = log.members[id]
		row.end = game.loot.wallet(id)
		change += row.end - row.start
		net -= row.cost + row.gear
	_check(change == net,"ledger mismatch")
	print("TRIP ",JSON.stringify(log))
