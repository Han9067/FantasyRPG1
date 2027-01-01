extends RefCounted

const AXE := "axe_throw"
const WAVE := "swing_wave"
const ORIGIN := Vector2(600, 600)
const AIM := ORIGIN + Vector2.RIGHT * 500
const HP := 10000
var field: Control


func _step(dt: float) -> void:
	field.clock += dt
	field._advance_attack(dt)
	field.skills.advance(dt)


func _dummy(x: float, y := 0.0, boss := false) -> Dictionary:
	var actor: Dictionary = field._spawn("slime_king" if boss else "slime", ORIGIN + Vector2(x, y), "", boss)
	actor.hp = HP
	field.enemies.append(actor)
	return actor


func _equip(p: Dictionary, weapon: String, offhand := false) -> void:
	field.cooldowns.clear()
	field.enemies.clear()
	field.effects.clear()
	p.items = [{"type":weapon, "slot":"right" if offhand else "left"}]
	if offhand:
		p.items.push_front({"type":"sword", "slot":"left"})
	p.mp = 48
	field.refresh_slots()


func _click(slot: int, button: MouseButton) -> void:
	field._use_slot(slot, true)
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = button
	click.position = field.world_view.transform * AIM
	field._gui_input(click)


func _learn(s: SceneTree, id: String, slot: int, inventory_id: String) -> void:
	var game: Node = s.game
	var p: Dictionary = game.player
	var book := "book_" + id
	var item: Dictionary = game.data.items[book]
	var skill: Dictionary = game.data.active[id]
	p.cityReputation[str(p.city)] = 500
	s.check(book not in game.stock("bookstore"), "D reputation gate: " + id)
	p.cityReputation[str(p.city)] = 501
	s.check(item.inventoryId == inventory_id and item.grade == "D" and item.price == 20000
		and item.learnSkill == id and skill.usesAura and game.texture(skill.icon) != null
		and game.stock("bookstore").count(book) == 1 and game.buy("bookstore", book)
		and game.use_item(p.items.back()) and id in p.activeSkills and p.quickSlots[slot] == "skill:" + id,
		"Aura book can be purchased, read and assigned: " + id)


func _cast(s: SceneTree, id: String) -> void:
	var game: Node = s.game
	var p: Dictionary = game.player
	var axe := id == AXE
	var slot := 0 if axe else 1
	var kind := "axe" if axe else "mace"
	var cost := 14 if axe else 18
	var cooldown := 8 if axe else 10
	_equip(p, "warhammer" if axe else "bearded_axe")
	s.check(not field.skills.cast(id, AIM), "weapon restriction: " + id)
	_equip(p, "bearded_axe" if axe else "warhammer", true)
	p.skills.aura = {"level":8, "xp":0}
	p.skills[kind] = {"level":0, "xp":0}
	p.activeProgress[id] = {"level":5, "xp":0}
	p.attributes["for"] = 23
	s.check(not field.skills.cast(id, AIM) and p.mp == 48, "requires base spirit 24: " + id)
	p.attributes["for"] = 24
	p.mp = cost - 1
	s.check(not field.skills.cast(id, AIM) and p.mp == cost - 1, "MP requirement: " + id)
	p.mp = 48
	_click(slot, MOUSE_BUTTON_RIGHT)
	s.check(field.skills.aiming.is_empty() and p.mp == 48 and field.cooldowns.is_empty()
		and p.skills.aura.xp == 0 and p.activeProgress[id].xp == 0, "cancel or failed casts cost nothing: " + id)

	# Match the first physical roll using the actual casting hand and both levels.
	var mult := (1.45 if axe else 1.55) + 5 * 0.02 + 8 * 0.01
	var power: float = game.attack_power(game.stats(), "right") * mult
	var reference := _dummy(160)
	seed(115)
	var expected: int = field._direct_hit(reference, power, false).damage
	field.enemies.clear()
	field.effects.clear()
	# Put the distant enemy first so array order cannot select it early.
	var far := _dummy(280)
	var near := _dummy(160)
	var upper := _dummy(240, -54) if axe else _dummy(210, -14, true)
	var lower := _dummy(250, 58) if axe else _dummy(200, 54)
	var rear := _dummy(-60)
	_click(slot, MOUSE_BUTTON_LEFT)
	s.check(p.mp == 48 - cost and field.cooldowns.get(id) == cooldown and field.skill_swing
		and field.attack_slot == "right", "targeted cast spends MP on the proper hand: " + id)
	_step(0.2)
	s.check(field.effects.is_empty(), "no basic or skill damage during windup: " + id)
	seed(115)
	_step(0.42)
	s.check(HP - near.hp == expected and upper.hp == HP and lower.hp == HP and far.hp == HP,
		"first impact uses offhand power, active level and Aura level: " + id)
	_step(1.1)
	_step(0.3)
	s.check(HP - near.hp == expected and rear.hp == HP and field.effects.size() == 3,
		"one physical hit per valid target: " + id)
	if axe:
		s.check(far.hp == HP and upper.hp < HP and lower.hp < HP, "three independent axes stop at the nearest enemy")
	else:
		s.check(far.hp < HP and upper.hp < HP and lower.hp == HP and near.at.x > near.home.x
			and upper.at == upper.home and not upper.has("status") and not near.has("status"),
			"wave sweeps forward, pushes ordinary enemies only and never stuns")
	s.check(not field.skills.cast(id, AIM) and p.mp == 48 - cost and p.activeProgress[id].xp == 1
		and p.skills.aura.xp == 1 and p.skills[kind].xp == 1, "single practice award and no cooldown bypass: " + id)
	var copy := p.duplicate(true)
	s.check(game._prepare_journey(copy, game.log_entries) and copy.quickSlots[slot] == "skill:" + id
		and copy.activeProgress[id] == p.activeProgress[id] and copy.skillCooldowns[id] == cooldown,
		"slot, progress and cooldown survive save validation: " + id)


func _obstacles(s: SceneTree) -> void:
	var wall := AStarGrid2D.new()
	wall.region = Rect2i(0, 0, 38, 29)
	wall.update()
	wall.set_point_solid(Vector2i(12, 9))
	field.navigation = wall
	for id: String in [AXE, WAVE]:
		_equip(s.game.player, "bandit_longaxe" if id == AXE else "large_wooden_mallet")
		var behind := _dummy(270)
		var visible := _dummy(260, -55) if id == AXE else _dummy(120)
		s.check(field.skills.cast(id, AIM), "two-handed strike toward cover: " + id)
		_step(1.6)
		s.check(behind.hp == HP and visible.hp < HP, "wall clips only obstructed paths: " + id)
	field.navigation = null


func _reach(s: SceneTree) -> void:
	for heavy in [false, true]:
		_equip(s.game.player, "bandit_longaxe" if heavy else "bearded_axe")
		var edge := _dummy(352)
		var flank := _dummy(244, 92)
		s.check(field.skills.cast(AXE, AIM), "aim past the maximum throw distance")
		_step(1.6)
		s.check(edge.hp < HP and flank.hp == HP, "axe reaches exactly 5.5 tiles without hitting beyond the fan")
		_equip(s.game.player, "large_wooden_mallet" if heavy else "warhammer")
		var close := _dummy(30)
		var wide := _dummy(110, 46)
		edge = _dummy(320)
		var beyond := _dummy(321)
		s.check(field.skills.cast(WAVE, AIM), "aim past the maximum shockwave distance")
		_step(1.6)
		s.check(close.hp < HP and (wide.hp < HP) == heavy and edge.hp < HP and beyond.hp == HP,
			"wave includes the slam and scales width only, never length")


func _interruptions(s: SceneTree) -> void:
	_equip(s.game.player, "warhammer")
	var untouched := _dummy(145)
	s.check(field.skills.cast(WAVE, AIM), "start a slam before changing equipment")
	s.game.player.items[0].type = "sword"
	field.refresh_slots()
	_step(1.2)
	s.check(untouched.hp == HP and not field.skills.heavy_swing, "changing weapon before contact cancels the wave")
	_equip(s.game.player, "warhammer")
	var far := _dummy(0, 250)
	var down := ORIGIN + Vector2.DOWN * 500
	s.check(field.skills.cast(WAVE, down), "begin interrupted slam")
	_step(0.2)
	field.stun_party_member({}, field.clock + 0.2)
	_step(1.2)
	s.check(far.hp == HP and far.at == far.home, "stun before impact cancels the entire wave")
	_equip(s.game.player, "bearded_axe")
	var behind := _dummy(0, 310)
	far = _dummy(0, 250)
	s.check(field.skills.cast(AXE, down), "begin vertical throw")
	_step(0.43)
	s.check(far.hp == HP, "axes travel before dealing damage")
	field.stun_party_member({}, field.clock + 0.2)
	_step(1.2)
	s.check(far.hp < HP and behind.hp == HP, "a launched axe survives stun and stops at the nearest target across a long frame")
	field.cooldowns.clear()
	s.check(field.skills.cast(AXE, down), "begin another throw before floor transition")
	_step(0.43)
	field.skills.reset()
	field.enemies.clear()
	var newcomer := _dummy(0, 250)
	_step(1.2)
	s.check(newcomer.hp == HP, "changing floors removes a launched axe")


func run(s: SceneTree) -> void:
	var game: Node = s.game
	var original: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	var p := original.duplicate(true)
	game.player = p
	p.quickSlots.fill(null)
	p.activeProgress = {}
	p.skillCooldowns = {}
	p.gold = 40000
	_learn(s, AXE, 0, "SkillBook_AxeThrow")
	_learn(s, WAVE, 1, "SkillBook_SwingWave")
	field = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions.filter(func(r): return r.id == "grassland")[0]
	field.size = Vector2(1920, 1080)
	s.root.add_child(field)
	field.set_process(false)
	field.position_on_map = ORIGIN
	_cast(s, AXE)
	_cast(s, WAVE)
	_obstacles(s)
	_reach(s)
	_interruptions(s)
	field.free()
	game.player = original
	game.log_entries.assign(journal)
