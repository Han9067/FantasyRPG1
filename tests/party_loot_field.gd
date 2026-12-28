extends RefCounted

const Field := preload("res://scripts/expedition.gd")
const Fixture := preload("res://tests/party_care.gd")


func run(s: SceneTree) -> void:
	var game: Node = s.game
	var old: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	var p := old.duplicate(true)
	game.player = p
	for key in ["npcResources", "npcBags", "partyLoot", "lootRecipient", "guild", "quest", "raid"]:
		p.erase(key)
	p.party = {"members":["루크", "리아"]}
	p.companions = [{"kind":"wolf", "hp":80}]
	p.npcCompanions = {"lia":[{"kind":"boar", "hp":174}]}
	p.difficulty = game.NORMAL
	p.attributes.luk = 5
	p.items.clear()
	var field := Fixture.new()._enter(s)
	var rules: Array = game.data.drops.slime
	_discovery(s, field)
	_kills(s, field)
	game.data.drops.slime = rules
	game.loot.choose("luke")
	var luke: Dictionary = field.party.actors[0]
	luke.combat.capacityKg = (game.loot.inventory("luke").weight + game._unit_tenths("slime_gel")) / 10.0
	_drop(field, ["slime_gel", "slime_gel"])
	s.check(field.receipt.visible and field.receipt.rows[0].carrier == "루크" and field.trip.bags.luke.slime_gel == 1
		and field.loot_panel.pouch.items.slime_gel == 1, "carrier weight limits leave the remainder on the ground")
	luke.combat.capacityKg = 150
	field._hurt_companion(luke, 10000)
	field._pickup()
	s.check(field.loot_panel.pouch.items.slime_gel == 1, "a fallen carrier cannot receive new goods")
	game.loot.choose("random")
	field._pickup()
	s.check(field.loot.is_empty() and field.trip.bags.luke.slime_gel == 1 and game.quantity("slime_gel") == 0,
		"random uses another carrier and does not mix shared and personal goods")
	var trip: Dictionary = field.trip
	field._enter_floor(1, false)
	game.loot.choose("player")
	_drop(field, ["wolf_skin"])
	s.check(is_same(field.trip, trip) and trip.bags.player.wolf_skin == 1 and game.loot.pending().is_empty(),
		"one ledger across floors, no settlement during exploration")
	field._rescue(field.RescueCause.DEFEAT)
	field._finish()
	field.free()
	s.check(game.loot.pending() == [trip] and trip.members.size() == 3, "normal rescue preserves all shares once")
	for cause in [Field.RescueCause.EXHAUSTION, Field.RescueCause.DEFEAT]:
		p.difficulty = game.NORMAL if cause == Field.RescueCause.EXHAUSTION else game.IRONMAN
		field = Fixture.new()._enter(s)
		game.loot.choose("lia")
		_drop(field, ["boar_skin"])
		s.check(field.trip.bags.lia.boar_skin == 1, "NPC bag holds this outing's item")
		field._rescue(cause)
		field.free()
		s.check(game.loot.pending() == [trip] and p.partyLoot.size() == 1,
			"exhaustion and ironman losses affect only this outing, including NPC-held loot")
	field = Fixture.new()._enter(s, true)
	_drop(field, ["slime_core"])
	field._finish()
	field.free()
	s.check(game.loot.pending() == [trip] and game.quantity("slime_core") == 0, "arena items never cross into real bags")
	game.player = old
	game.log_entries.assign(journal)
	s.root.get_node("Toast").hide()


func _drop(field: Control, items: Array[String]) -> void:
	field.loot.append(field.FieldLoot.drop(field.position_on_map, items, field.clock - 1))
	field._pickup()


func _discovery(s: SceneTree, field: Control) -> void:
	var game: Node = s.game
	var actors: Array = field.party.actors
	actors[0].combat.discovery = 60
	actors[1].combat.discovery = 50
	s.check(game.party_discovery(actors) == 60 and game.party_discovery([]) == 10, "highest deployed discovery, not sum")
	game.player.attributes.luk = 90
	s.check(game.party_discovery(actors) == 180 and game.discovery_bonus(180) == 50 and game.drop_percent(80, 50) == 95
		and game.drop_percent(100, 50) == 100, "leader discovery and drop caps")
	game.player.attributes.luk = 5
	# Same rolls must pass the NPC's 50% threshold (40% base, +25%), once per rule.
	game.data.drops.slime = [{"type":"slime_gel", "percent":40}]
	seed(1701)
	var expected := []
	for i in 48:
		expected.append(randf() < 0.5)
	seed(1701)
	for hit: bool in expected:
		s.check(game.roll_monster_drops("slime", "", actors).size() == int(hit), "single shared drop roll")
	randomize()


func _kills(s: SceneTree, field: Control) -> void:
	var game: Node = s.game
	var q := {"type":"hunt", "kind":"slime", "count":5, "progress":0, "origin":game.player.city,
		"region_id":field.region.id, "deadline":-1}
	s.root.get_node("Guild").active().test_hunt = q
	game.data.drops.slime = [{"type":"slime_gel", "percent":100}]
	for source in [field.party.actors[0], field.field_companions[0], field.field_companions[1]]:
		var enemy: Dictionary = field._spawn("slime", field.position_on_map)
		field.enemies.append(enemy)
		field._hit(enemy, 100000, false, 1, true, -1, source)
		field._deal_damage(enemy, 100000)
	s.check(q.progress == 3 and field.loot.size() == 3, "one guild credit and one drop for NPC and both pet owners")
	field.loot.clear()
