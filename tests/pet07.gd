extends RefCounted

const Orders := preload("res://scripts/party_orders.gd")
const Positions := preload("res://scripts/party_positions.gd")
const Pets := preload("res://scripts/pet_approach.gd")
const CENTER := Vector2(1280, 900)


func run(s: SceneTree) -> void:
	var original: Dictionary = s.game.player
	var history: Array = s.game.log_entries.duplicate()
	s.game.player = original.duplicate(true)
	var p: Dictionary = s.game.player
	p.party = {"members":[]}
	p.companions = [{"kind":"boar","hp":174}, {"kind":"wolf","hp":80}]
	p.npcCompanions = {}
	p.hp = s.game.stats().hp
	var f: Control = load("res://scripts/expedition.gd").new()
	f.size = Vector2(1920,1080)
	f.region = s.game.data.regions.filter(func(r): return r.id == "grassland")[0]
	s.root.add_child(f)
	f.set_process(false)
	f.enemies.clear()
	f.position_on_map = CENTER
	f.party.formation.place(f, f.party.actors, false)
	var foe: Dictionary = f._spawn("boar", CENTER + Vector2(190, 0))
	var other: Dictionary = f._spawn("wolf", CENTER + Vector2(0, 130))
	var neutral: Dictionary = f._spawn("slime", CENTER + Vector2(0, 30))
	f.enemies.assign([foe, other, neutral])
	var boar: Dictionary = f.field_companions[0]
	var wolf: Dictionary = f.field_companions[1]
	var orders = f.party.orders
	f._tick_companions(0.0)
	f._tick_companions(0.0)
	s.check(f.party.formation._flanks and not wolf.has("focus"), "flanks do not initiate a fight")
	orders.contact(f, foe, orders.epoch)
	Orders._assign(boar, Orders.State.ENGAGE, foe)
	boar.at = foe.at + Vector2(Pets.radius(boar, foe, Vector2.RIGHT), 0)
	Positions._reserve(f, boar)
	var hp: int = foe.hp
	f._pet_melee(boar, foe, 0.0)
	s.check(boar.has("strike") and boar.at.distance_to(foe.at) > 36, "two broad bodies can touch horizontally")
	f.clock += 0.11
	f._advance_strike(boar, 0.11)
	s.check(foe.hp < hp, "body contact uses the same geometry on impact")
	boar.erase("strike")
	boar.cooldown = 0.0
	f._pet_melee(boar, foe, 0.0)
	hp = foe.hp
	boar.at.x += 30
	f.clock += 0.11
	f._advance_strike(boar, 0.11)
	s.check(foe.hp == hp, "a real escape still avoids impact")
	Orders._assign(boar, Orders.State.FOLLOW)
	var boss: Dictionary = f._spawn("gray_wolf", foe.at, "", true)
	var bite = boss.animal_skills
	bite.phase = Pets.Wolf.Phase.BITE
	bite.impact = f.clock + 0.5
	bite.target = boss.at
	Orders._assign(boar, Orders.State.ENGAGE, boss)
	boar.at = boss.at + Vector2(0, bite.BITE_RADIUS + 1)
	s.check(Pets.wait_at_edge(boar, f.clock, 3.0) and not Pets.wait_at_edge(boar, f.clock + 0.6, 3.0), "no new approach across a bite warning until impact")
	Orders._assign(boar, Orders.State.FOLLOW)
	Orders._assign(wolf, Orders.State.ENGAGE, foe)
	wolf.at = CENTER + Vector2(-32, 90)
	var start: float = wolf.at.distance_to(foe.at)
	Pets.stage(f, wolf)
	Positions.approach(f, wolf, 165, 0.1)
	s.check(not wolf.has("station") and wolf.at.distance_to(foe.at) < start, "advance before a space opens")
	s.check(orders.split_claim(f, wolf).is_empty(), "do not target uninvolved or closer neutral enemies")
	orders.contact(f, other, orders.epoch)
	# Force all eight directions to be reserved to isolate the wait timer.
	for i in 8:
		f.field_companions.append({"hp":1,"focus":foe,"contact_half_size":Vector2(5,5),
			"contact_offset":Vector2.ZERO,"station":{"index":i,"offset":Vector2.RIGHT.rotated(i*TAU/8)*185}})
	f.clock += 0.26
	Positions._reserve(f, wolf)
	s.check(is_same(wolf.focus,foe) and not wolf.has("station"), "do not switch on the first review")
	f.clock += 0.26
	Positions._reserve(f, wolf)
	s.check(is_same(wolf.focus,other) and wolf.has("station"), "move to an available position on a closer engaged foe")
	f.field_companions.resize(2)
	orders.protect(f, other)
	s.check(not wolf.has("station") and not wolf.has("focus"), "taming overrides committed alternate target")
	Orders._assign(wolf, Orders.State.ENGAGE, foe)
	Positions._reserve(f, wolf)
	var pos: Vector2 = wolf.at
	wolf.station.review = f.clock
	Positions.plan(f)
	f.clock += 0.8
	Positions.plan(f)
	s.check(not wolf.has("station") and wolf.has("station_retry"), "stalled pet yields a reservation")
	orders.toggle(f, Orders.Command.HOLD)
	f._tick_companions(0.1)
	s.check(not wolf.has("staging") and wolf.at == pos, "hold cancels waiting movement")
	orders.toggle(f, Orders.Command.RALLY)
	s.check(not wolf.has("focus") and not wolf.has("waiting_since"), "rally clears the waiting queue")
	orders.toggle(f, Orders.Command.STOP)
	f._tick_companions(0.1)
	s.check(wolf.at == pos and not wolf.has("strike"), "stop prevents a delayed strike")
	s.check(not p.companions[1].has("station") and not p.companions[1].has("staging"), "no transient reservation in save data")
	f.free()
	s.game.player = original
	s.game.log_entries.assign(history)
