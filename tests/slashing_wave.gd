extends RefCounted

const ID := "slashing_wave"
const BOOK := "book_slashing_wave"
const ORIGIN := Vector2(600, 600)
const AIM := ORIGIN + Vector2(500, 0)
const HP := 10000
var field: Control


func _step(seconds: float) -> void:
	field.clock += seconds
	field._advance_attack(seconds)
	field.skills.advance(seconds)


func _dummy(x: float, y := 0.0) -> Dictionary:
	var enemy: Dictionary = field._spawn("slime", ORIGIN + Vector2(x, y))
	enemy.hp = HP
	field.enemies.append(enemy)
	return enemy


func _flight(s: SceneTree, heavy: bool) -> void:
	var game: Node = s.game
	var p: Dictionary = game.player
	var half_width := 48 if heavy else 40
	var level := 5 if heavy else 0
	var aura := 8 if heavy else 0
	p.items = [{"type":"claymore" if heavy else "sword", "slot":"left"}]
	p.activeProgress[ID] = {"level":level, "xp":0}
	p.skills.aura = {"level":aura, "xp":0}
	p.mp = 36
	field.cooldowns.clear()
	field.enemies.clear()
	# Use the same physical damage roll for the first target and a reference hit.
	var power: float = game.attack_power(game.stats(), "left") * (1.30 + level * 0.02 + aura * 0.01)
	var reference := _dummy(96)
	seed(113)
	var expected: int = field._direct_hit(reference, power, false).damage
	field.enemies.clear()
	field.effects.clear()
	var far := _dummy(383.9)
	var near := _dummy(96)
	var edge := _dummy(220, half_width - 0.1)
	var outside := _dummy(220, -half_width - 0.1)
	var beyond := _dummy(384.1)
	var rear := _dummy(-50)
	field._use_slot(0, true)
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = field.world_view.transform * AIM
	field._gui_input(click)
	s.check(p.mp == 24 and field.cooldowns.get(ID) == 6 and field.skill_swing,
		"Slashing Wave starts a sword swing for 12 MP and six seconds of cooldown")
	_step(0.15 if heavy else 0.07)
	s.check(field.effects.is_empty(), "no wave damage during windup")
	seed(113)
	_step(0.16)
	s.check(HP - near.hp == expected and far.hp == HP and edge.hp == HP,
		"wave reaches the near target first using physical, active and Aura power")
	_step(0.75)
	_step(0.4)
	s.check(far.hp < HP and edge.hp < HP and outside.hp == HP and beyond.hp == HP
		and rear.hp == HP and field.effects.size() == 3 and HP - near.hp == expected,
		"each target hit once across long frames, 384px reach and width %d" % (half_width * 2))
	s.check(not field.skills.cast(ID, AIM) and p.mp == 24 and p.skills.aura.xp == 1
		and p.activeProgress[ID].xp == 1, "wave practice once per cast, no cooldown bypass")


func run(s: SceneTree) -> void:
	var game: Node = s.game
	var original: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.player = original.duplicate(true)
	var p: Dictionary = game.player
	p.quickSlots.fill(null)
	p.activeProgress = {}
	p.skillCooldowns = {}
	p.gold = 20000
	p.cityReputation[str(p.city)] = 501
	var book: Dictionary = game.data.items[BOOK]
	var skill: Dictionary = game.data.active[ID]
	s.check(skill.name == "참격파" and skill.grade == "D" and skill.usesAura and game.texture(skill.icon) != null
		and book.inventoryId == "SkillBook_SlashingWave" and book.grade == "D" and book.price == 20000
		and game.buy("bookstore", BOOK) and game.use_item(p.items.back()) and ID in p.activeSkills
		and p.quickSlots[0] == "skill:" + ID, "Slashing Wave D book teaches and assigns the Aura skill")
	field = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions.filter(func(r): return r.id == "grassland")[0]
	field.size = Vector2(1920, 1080)
	s.root.add_child(field)
	field.set_process(false)
	field.position_on_map = ORIGIN
	p.mp = 36
	p.attributes["for"] = 23
	p.items = [{"type":"sword", "slot":"left"}]
	s.check(not field.skills.cast(ID, AIM), "wave requires 24 base spirit")
	p.attributes["for"] = 24
	p.items[0].type = "axe"
	s.check(not field.skills.cast(ID, AIM) and p.mp == 36, "wave requires a sword")
	p.items[0].type = "sword"
	p.mp = 11
	s.check(not field.skills.cast(ID, AIM) and p.mp == 11 and field.cooldowns.is_empty()
		and p.skills.aura.xp == 0, "failed casts charge neither MP nor cooldown and give no Aura XP")
	_flight(s, false)
	_flight(s, true)
	var copy := p.duplicate(true)
	s.check(game._prepare_journey(copy, game.log_entries) and copy.quickSlots[0] == "skill:" + ID
		and copy.activeProgress[ID] == p.activeProgress[ID] and copy.skillCooldowns[ID] == 6,
		"wave slot, progress and cooldown survive save validation")
	field.cooldowns.clear()
	field.enemies.clear()
	# A strike from the second hand uses that sword, even when a different weapon leads.
	p.items = [{"type":"axe","slot":"left"}, {"type":"sword","slot":"right"}]
	p.mp = 36
	var moving := _dummy(200)
	s.check(field.skills.cast(ID, AIM) and field.attack_slot == "right", "wave uses the equipped offhand sword")
	_step(0.04)
	p.items.pop_back()
	field.refresh_slots()
	_step(0.85)
	s.check(moving.hp == HP and field.skills.wave == null, "unequipping before release cancels the wave")
	p.items = [{"type":"sword","slot":"left"}]
	field.cooldowns.clear()
	s.check(field.skills.cast(ID, AIM), "wave launches again after cooldown")
	_step(0.25)
	moving.at = ORIGIN + Vector2(90, 0)
	field.skills.interrupt_motion()
	_step(0.05)
	s.check(moving.hp < HP, "released wave survives interruption and hits a crossing enemy")
	field.skills.reset()
	s.check(field.skills.wave == null, "map changes clear the airborne wave")
	field.cooldowns.clear()
	field.enemies.clear()
	var wall := AStarGrid2D.new()
	wall.region = Rect2i(0, 0, 38, 29)
	wall.update()
	wall.set_point_solid(Vector2i(12, 9))
	field.navigation = wall
	var before := _dummy(100)
	var behind := _dummy(280)
	s.check(field.skills.cast(ID, AIM), "wave can launch toward a wall")
	_step(1.3)
	s.check(before.hp < HP and behind.hp == HP, "wave cannot pierce dungeon walls")
	field.free()
	game.player = original
	game.log_entries.assign(journal)
