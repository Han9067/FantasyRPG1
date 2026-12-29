extends RefCounted

const Care := preload("res://scripts/party_care.gd")
const Safety := preload("res://scripts/pet_safety.gd")
const Orders := preload("res://scripts/party_orders.gd")
const CENTER := Vector2(1280, 900)


func run(s: SceneTree) -> void:
	var health := {"combat":{"max":80}, "hp":40}
	Care.update_retreat(health, 39)
	s.check(not health.has("retreating"), "a survivable hit at half HP is not a retreat")
	Care.update_retreat(health, 40)
	s.check(health.has("retreating"), "retreat before an identical lethal hit")
	health.hp = 47
	Care.update_retreat(health)
	s.check(health.has("retreating"), "partial recovery does not break retreat")
	health.hp = 48
	Care.update_retreat(health)
	s.check(not health.has("retreating"), "return at exactly 60 percent")
	health.hp = 24
	Care.update_retreat(health)
	s.check(health.has("retreating"), "low HP still overrides small damage")
	var zones := Safety.new()
	zones._lane(CENTER, Vector2.RIGHT, 420, 49, 1.0, 824, 61)
	var lane := zones.warnings[0]
	s.check(Safety._exit(lane, CENTER + Vector2(40, 10), 0.99, 200, 3).y > 0, "avoid moving charge perpendicular to its nose")
	s.check(Safety._exit(lane, CENTER + Vector2(40, 10), 1.2, 200, 3).is_zero_approx(), "passed charge no longer blocks")
	zones._area(CENTER, 160, 2.0, Vector2.RIGHT, PI / 3)
	var fan := zones.warnings[1]
	s.check(Safety._exit(fan, CENTER + Vector2(50, 55), 1.9, 200, 3).y > 0, "leave by nearby side of fan")
	s.check(Safety._exit(fan, CENTER + Vector2(-60, 0), 1.9, 200, 3).is_zero_approx(), "rear of fan remains safe")

	var original: Dictionary = s.game.player
	var history: Array = s.game.log_entries.duplicate()
	s.game.player = original.duplicate(true)
	var p: Dictionary = s.game.player
	p.party = {"members":[]}
	p.companions = [{"kind":"wolf","hp":80}]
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
	var pet: Dictionary = f.field_companions[0]
	var foe: Dictionary = f._spawn("gray_wolf", CENTER + Vector2(160,0), "", true)
	f.enemies.append(foe)
	var orders = f.party.orders
	orders.contact(f, foe, orders.epoch)
	Orders._assign(pet, Orders.State.ENGAGE, foe)
	pet.at = foe.at + Vector2(32,0)
	f._pet_melee(pet, foe, 0.0)
	s.check(pet.has("strike") and not pet.has("station"), "real contact can precede reservation")
	var bite = foe.animal_skills
	bite.phase = Safety.Wolf.Phase.BITE
	bite.target = pet.at - Vector2(100,0)
	bite.impact = f.clock + 0.24
	var start: Vector2 = pet.at
	f._tick_companions(0.05, 200)
	s.check(pet.at.x > start.x and pet.at.distance_to(start) <= 13.01 and pet.has("evading"), "walk out of danger even mid-strike")
	s.check(not pet.has("strike") and not pet.has("station") and not p.companions[0].has("evading"), "release attack and keep escape transient")
	start = pet.at
	pet.stun_until = f.clock + 0.1
	f._tick_companions(0.05, 200)
	s.check(pet.at == start, "stun prevents escape")
	pet.erase("stun_until")
	orders.toggle(f, Orders.Command.STOP)
	f._tick_companions(0.05, 200)
	s.check(pet.at == start and f.pet_safety.warnings.is_empty(), "stop overrides danger")
	orders.toggle(f, Orders.Command.STOP)
	bite.hits = 1
	f.clock += 0.3
	f._tick_companions(0.05, 200)
	s.check(not pet.has("evading") and f.pet_safety.warnings.is_empty(), "clear escape after impact")
	# Re-engage after STOP cleared the original enemy list.
	orders.contact(f, foe, orders.epoch)
	pet.owner_id = "test_owner"
	var owner := {"at":CENTER + Vector2(320,0),"hp":70}
	f.threat.units[pet.owner_id] = owner
	pet.at = owner.at
	Care.retreat_to_owner(f, pet, 200, 0.1)
	s.check(pet.at.x > owner.at.x, "shelter on side of NPC opposite active enemy")
	owner.hp = 0
	pet.at = CENTER + Vector2(240,0)
	Care.retreat_to_owner(f, pet, 200, 0.1)
	s.check(pet.at.x < CENTER.x + 240 and pet.at.y != CENTER.y, "skirt enemy on way back to player if owner falls")
	var queen: Dictionary = f._spawn("queen_spider", CENTER, "", true)
	f.enemies.assign([queen])
	Orders._assign(pet, Orders.State.ENGAGE, queen)
	queen.animal_skills.action = Safety.Queen.Action.MASS
	queen.animal_skills.impact = f.clock - 0.3
	queen.animal_skills.origin = CENTER
	f.pet_safety.read(f)
	pet.at = CENTER + Vector2(80,0)
	s.check(f.pet_safety.evade(f, pet, 200, 0.05) and pet.at.x > CENTER.x + 80, "make space during a visible radial volley")
	var previous: Vector2 = pet.at
	f.pet_safety.evade(f, pet, 200, 1.0 / 240)
	s.check(pet.at.x > previous.x and pet.at.x < previous.x + 1, "allow subpixel evasion on high refresh displays")
	queen.animal_skills.action = Safety.Queen.Action.IDLE
	f.pet_safety.read(f)
	s.check(f.pet_safety.warnings.is_empty(), "end standoff once the volley finishes")
	f.free()
	s.game.player = original
	s.game.log_entries.assign(history)
