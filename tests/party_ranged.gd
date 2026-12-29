extends RefCounted

const BASE := Vector2(1344, 896)
const STEP := 1.0 / 60
var field: Control
var archer: Dictionary
var mage: Dictionary
var foe: Dictionary


func run(s: SceneTree) -> void:
	var original: Dictionary = s.game.player
	var journal: Array = s.game.log_entries.duplicate()
	s.game.player = original.duplicate(true)
	var p: Dictionary = s.game.player
	p.party = {"members":["실버스텔라", "리아", "루크"]}
	p.erase("npcResources")
	p.companions = [{"kind":"wolf", "hp":80}]
	p.npcCompanions = {}
	p.hp = s.game.stats().hp
	field = load("res://scripts/expedition.gd").new()
	field.size = Vector2(1920,1080)
	field.region = s.game.data.regions.filter(func(r): return r.id == "grassland")[0]
	s.root.add_child(field)
	field.set_process(false)
	field.enemies.clear()
	field.position_on_map = BASE + Vector2(-150,120)
	archer = field.party.actors[0]
	mage = field.party.actors[1]
	foe = field._spawn("orc", BASE)
	foe.hp = 10000
	field.enemies.append(foe)
	field._engage(foe)
	_fire(s)
	_walls(s)
	_spacing(s)
	_retreat(s)
	_commands(s)
	field._enter_floor(1, false)
	s.check(field.shots.is_empty() and field.skills.missiles.is_empty() and not archer.has("focus") and not mage.shooter.aiming, "floor change discards targets, casts and shots")
	field.free()
	s.game.player = original
	s.game.log_entries = journal


func _advance(frames: int) -> void:
	for i in frames:
		field.clock += STEP
		field._tick_shots(STEP)
		field.skills.advance(STEP)
		field._tick_companions(STEP)


func _key(code: Key) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = code
	key.pressed = true
	field._unhandled_key_input(key)


func _engage() -> void:
	field.party.orders.contact(field, foe, field.party.orders.epoch)
	archer.next_attack = 0.0
	mage.next_attack = 0.0


func _fire(s: SceneTree) -> void:
	archer.at = BASE + Vector2(-270, -35)
	mage.at = BASE + Vector2(-270, 40)
	field.party.actors[2].at = BASE + Vector2(-132, 48)
	var sp: float = archer.sp
	var mp: int = mage.mp
	var ammo: int = s.game.quantity("arrow")
	var player_xp: Dictionary = s.game.player.skills.duplicate(true)
	var idle: Dictionary = field._spawn("wolf", BASE + Vector2(-120,0))
	field.enemies.append(idle)
	var hp: int = idle.hp
	_engage()
	_advance(10)
	s.check(archer.shooter.charge > 0 and mage.shooter.charge > 0 and archer.sp == sp and mage.mp == mp, "no cost before release")
	_advance(10)
	s.check(field.shots.size() == 1 and field.skills.missiles.size() == 1, "one arrow and one magic arrow")
	s.check(archer.sp == sp - 6 and mage.mp == mp - 4 and s.game.quantity("arrow") == ammo, "spend own resources only")
	s.check(archer.next_attack - field.clock > 1.69 and mage.next_attack - field.clock > 0.94, "independent weapon intervals")
	if not field.skills.missiles.is_empty():
		var power: float = field.skills.magic_power(s.game.data.active.magic_arrow, mage.combat.magicAttack, 4)
		s.check(is_equal_approx(field.skills.missiles[0].damage, power), "Lia's magic attack and learned level")
	_advance(40)
	for unit: Dictionary in [archer, mage]:
		s.check(foe.pursuit.hits.any(func(h):return h.key == unit.id), unit.id + " earns individual threat")
	s.check(idle.hp == hp and s.game.player.skills == player_xp, "no neutral damage or borrowed practice")
	field.enemies.erase(idle)
	mage.skills = []
	archer.equipment.erase("right")
	_engage()
	_advance(24)
	s.check(field.skills.missiles.is_empty() and field.shots.is_empty(), "no implicit skill or ammunition")
	mage.skills = [{"id":"magic_arrow","level":4}]
	archer.equipment.right = "arrow"
	mage.mp = 3
	archer.sp = 0
	archer.last_attack = field.clock
	_advance(22)
	s.check(field.skills.missiles.is_empty() and field.shots.is_empty(), "insufficient SP and MP")
	mage.mp = mp
	archer.sp = sp
	archer.spRecovering = false
	_advance(10)
	mage.stun_until = field.clock + 0.3
	archer.stun_until = mage.stun_until
	_advance(12)
	s.check(archer.shooter.charge == 0 and mage.shooter.charge == 0 and mage.mp == mp, "stun cancels draws without payment")
	mage.stun_until = 0
	archer.stun_until = 0
	_advance(20)
	var prior: int = foe.hp
	field.party.orders.protect(field, foe)
	_advance(82)
	s.check(foe.hp == prior, "taming protects against both airborne shots")


func _walls(s: SceneTree) -> void:
	# Insert a wall after launch so LOS at release alone cannot pass the test.
	archer.at = BASE + Vector2(-270, -35)
	mage.at = BASE + Vector2(-270, 40)
	_engage()
	_advance(20)
	s.check(not field.shots.is_empty() and not field.skills.missiles.is_empty(), "shots launched before wall")
	var hp: int = foe.hp
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, 64, 64)
	grid.cell_size = Vector2.ONE * field.TILE
	grid.update()
	for y in 64:
		grid.set_point_solid(Vector2i(19, y))
	field.navigation = grid
	for i in 50:
		field.clock += STEP
		field._tick_shots(STEP)
		field.skills.advance(STEP)
	s.check(foe.hp == hp and field.shots.is_empty() and field.skills.missiles.is_empty(), "wall blocks both released projectiles")
	field.navigation = null


func _spacing(s: SceneTree) -> void:
	# A slowly crossing teammate nudges the bow by 1 px on each draw frame.
	archer.at = BASE + Vector2(-265, 0)
	mage.at = BASE + Vector2(-265, 136)
	archer.sp = archer.combat.sp
	_engage()
	for i in 20:
		field.position_on_map = archer.at + Vector2.DOWN * 53
		_advance(1)
	s.check(field.shots.size() == 1, "small formation corrections do not starve bow attacks")
	_key(KEY_F)
	_key(KEY_G)
	_key(KEY_H)
	var origin: Vector2 = archer.at
	var hp: int = foe.hp
	_advance(90)
	s.check(archer.at == origin and foe.hp == hp and not archer.has("focus") and not archer.shooter.aiming,
		"rapid F G H cancels attacks and stops movement even with a shot in flight")
	_key(KEY_H)
	# At maximum range a small correction would put the archer outside
	# its preferred range on every other frame. Keep the clear position.
	archer.at = BASE + Vector2.LEFT * 320
	field.position_on_map = archer.at + Vector2.RIGHT * 50
	_engage()
	_advance(20)
	s.check(archer.at == BASE + Vector2.LEFT * 320 and field.shots.size() == 1,
		"spacing cannot repeatedly push a shooter out of range")
	_key(KEY_F)
	_advance(90)
	_key(KEY_F)


func _retreat(s: SceneTree) -> void:
	field.position_on_map = BASE + Vector2(-70, 64)
	archer.at = BASE + Vector2(-128, 0)
	mage.at = BASE + Vector2(-20, -156)
	field.party.actors[2].at = BASE + Vector2(160, 140)
	field.field_companions[0].at = BASE + Vector2(-110, 190)
	var floor_copy: Dictionary = field.floor_data.duplicate(true)
	field.floor_data = floor_copy
	floor_copy.trees = [{"x":BASE.x - 27, "y":BASE.y - 222}]
	_engage()
	_advance(5)
	s.check(archer.shooter.retreating and archer.at.x < BASE.x - 128 and archer.at.y == BASE.y, "archer retreats directly")
	s.check(mage.shooter.retreating and absf(mage.at.x - BASE.x + 20) > 2 and field._passable(mage.at), "mage skirts a trunk")
	s.check(field.skills.missiles.is_empty() and field.shots.is_empty(), "no firing while moving")
	_advance(53)
	s.check(not archer.shooter.retreating and archer.at.distance_to(BASE) >= 224, "archer stops at safe range")
	s.check(not mage.shooter.retreating and mage.at.distance_to(BASE) >= 256, "mage stops at safe range")
	_advance(25)
	s.check(field.clock - archer.last_attack < 1.0 and field.clock - mage.last_attack < 1.0, "resume after movement")
	floor_copy.trees = []


func _commands(s: SceneTree) -> void:
	var guard: Dictionary = field.party.actors[2]
	var pet: Dictionary = field.field_companions[0]
	_key(KEY_G)
	archer.at = BASE + Vector2(-100, 0)
	mage.at = BASE + Vector2(-160, -20)
	guard.at = BASE + Vector2(48,0)
	pet.at = BASE + Vector2(0, 42)
	var hp: int = foe.hp
	_engage()
	_advance(46)
	s.check(archer.at == BASE + Vector2(-100,0) and mage.at == BASE + Vector2(-160,-20) and guard.at == BASE + Vector2(48,0) and pet.at == BASE + Vector2(0,42), "G fixes all four positions")
	s.check(foe.hp < hp and field.party.orders.stationary() and guard.last_attack > 0, "G supports melee and ranged attacks in place")
	field.party_hud.commands[2].pressed.emit()
	hp = foe.hp
	field.party.orders.offensive_input(field.clock)
	_engage()
	_advance(120)
	s.check(foe.hp == hp and field.party.orders.threats.is_empty() and mage.at == BASE + Vector2(-160,-20) and pet.at == BASE + Vector2(0,42), "H blocks all autonomous combat and movement")
	_key(KEY_H)
	s.check(not field.party.orders.stationary(), "repeat to release")
	_engage()
	_advance(5)
	_key(KEY_F)
	s.check(field.party.orders.rally and not mage.has("focus") and mage.shooter.charge == 0, "F cancels aim")
