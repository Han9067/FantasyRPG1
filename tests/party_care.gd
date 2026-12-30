extends RefCounted

const Care := preload("res://scripts/party_care.gd")


func _enter(s: SceneTree, testing := false) -> Control:
	var f: Control = load("res://scripts/expedition.gd").new()
	f.region = f.BOSS_TEST if testing else s.game.data.regions.filter(func(a): return a.id == "grassland")[0]
	f.size = Vector2(1920, 1080)
	s.root.add_child(f)
	f.set_process(false)
	f.enemies.clear()
	f.position_on_map = Vector2(1200, 800)
	f.party.formation.place(f, f.party.actors, false)
	f._update_camera()
	return f


func run(s: SceneTree) -> void:
	var game: Node = s.game
	var old: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.player = old.duplicate(true)
	var p: Dictionary = game.player
	p.party = {"members":["루크"]}
	p.adventurerRank = "G"
	p.companions = [{"kind":"wolf", "name":"눈", "hp":2}, {"kind":"wolf", "name":"눈", "hp":3}]
	p.npcCompanions = {"luke":[{"kind":"boar", "hp":4}]}
	for key in ["npcResources", "nextPetId", "potionCooldowns", "raid"]:
		p.erase(key)
	game.Pets.prepare(p, true)
	var id: int = p.companions[1].petId
	s.check(p.companions[0].hp == 80 and p.npcCompanions.luke[0].hp == 174 and id != p.companions[0].petId, "separate IDs and legacy capture HP reset once")
	p.companions[1].hp = 47
	game.Pets.prepare(p, true)
	s.check(p.companions[1].hp == 47 and p.companions[1].petId == id, "pet conversion idempotent")
	var f := _enter(s)
	var a: Dictionary = f.party.actors[0]
	var pet: Dictionary = f.field_companions[0]
	var survivor: Dictionary = f.field_companions[1]
	_recovery(s, f, pet)
	_targeting(s, f, a, pet)
	game.raid.start()
	s.check(game.raid.join() and p.raid.allies == ["luke"], "only a human companion registers")
	var log_size: int = f.combat_log.rows.size()
	var xp: int = p.experience
	f._apply_bleed(pet, "test")
	f._hurt_companion(pet, pet.hp - 1)
	f.clock = pet.bleed.next
	f._tick_companions(0)
	f._hurt_companion(pet, 1)
	s.check(p.companions.size() == 1 and p.companions[0].petId == id and pet.hp == 0, "bleed death removes one pet, once")
	s.check(p.raid.allies == ["luke"] and p.experience == xp and f.loot.is_empty(), "no reward or registration substitution")
	s.check(f.combat_log.rows.size() == log_size + 1 and p.activities[0].title.contains("사망"), "single death in both logs")
	p.erase("raid")
	var before: int = survivor.hp
	f._hurt_companion(survivor, 2)
	f._enter_floor(1, false)
	s.check(f.field_companions.size() == 2 and f.field_companions[0].hp == before - 2 and f.field_companions[0].record.petId == id, "reindex survivors without inheriting dead HP")
	f._apply_poison(a, "test")
	f.stun_party_member(a, f.clock + 3)
	f._hurt_companion(a, 10000)
	f._update_hud()
	s.check(a.hp == 0 and a.has("fallen_here") and not a.has("poison") and not a.has("stun_until") and f.party_hud.rows[0].hp == 0, "knockout cancels status and persists on HUD")
	f._hurt_companion(f.field_companions[1], 14)
	f._finish()
	f.free()
	f = _enter(s)
	s.check(f.party.actors.is_empty() and p.npcResources.luke.hp == 0 and p.npcCompanions.luke[0].hp == 160, "injured NPC cannot re-enter, pet HP saved")
	_capture(s, f)
	f._rescue(f.RescueCause.DEFEAT)
	f.free()
	p.gold = 100
	s.check(game.rest(1) and p.npcResources.luke.hp > 0 and p.npcCompanions.luke[0].hp == 174 and p.companions[0].hp == 80 and p.companions[0].petId == id, "inn revives adventurer and restores only surviving pets")
	var before_test: Array = p.companions.duplicate(true)
	f = _enter(s, true)
	if not f.field_companions.is_empty():
		f._hurt_companion(f.field_companions[0], 999)
	f._finish()
	f.free()
	s.check(p.companions == before_test, "test field leaves roster alone")
	game.player = old
	game.log_entries.assign(journal)


func _recovery(s: SceneTree, f: Control, pet: Dictionary) -> void:
	f._hurt_companion(pet, 56)
	s.check(pet.hp == 24 and pet.retreating, "30 percent inclusive")
	pet.at = f.position_on_map + Vector2(230,0)
	var pos: Vector2 = pet.at
	f._party_command(f.FieldParty.Orders.Command.STOP)
	f._tick_companions(0.1)
	s.check(pet.at == pos, "stop overrides emergency retreat")
	f._party_command(f.FieldParty.Orders.Command.STOP)
	f.clock = 7.99
	f._tick_companions(0.1)
	s.check(pet.hp == 24 and pet.at.x < pos.x, "retreat before first recovery tick")
	f.clock = 8
	f._tick_companions(0)
	s.check(pet.hp == 28 and pet.record.hp == 28, "5 percent recovery and HP persistence")
	f.skills._heal(pet, 19)
	s.check(pet.retreating, "below 60 percent still retreats")
	f.skills._heal(pet, 1)
	s.check(not pet.has("retreating"), "60 percent rejoins")
	f._apply_poison(pet, "test")
	pet.regen_at = f.clock
	Care.regenerate(f, pet)
	s.check(pet.hp == 48, "poison prevents recovery")
	pet.erase("poison")


func _targeting(s: SceneTree, f: Control, a: Dictionary, pet: Dictionary) -> void:
	var p: Dictionary = s.game.player
	p.potionSlots = {"F1":"health"}
	p.items.append({"type":"health","quantity":3})
	var qty: int = s.game.quantity("health")
	var event := InputEventKey.new()
	event.pressed = true
	event.physical_keycode = KEY_F1
	event.shift_pressed = true
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = f.party_hud.position + Vector2(20, 95)
	pet.at = f.position_on_map + Vector2(150, 0)
	f._unhandled_key_input(event)
	var cancel := InputEventMouseButton.new()
	cancel.button_index = MOUSE_BUTTON_RIGHT
	cancel.pressed = true
	f._gui_input(cancel)
	s.check(f.skills.aiming.is_empty() and s.game.quantity("health") == qty, "cancel does not consume potion")
	f._unhandled_key_input(event)
	f._gui_input(click)
	s.check(s.game.quantity("health") == qty and pet.hp == 48, "no potion wasted outside two tiles")
	pet.at = f.position_on_map + Vector2(128, 0)
	f._unhandled_key_input(event)
	f._gui_input(click)
	s.check(pet.hp == 68 and s.game.quantity("health") == qty - 1 and s.game.consumable_remaining("health_lesser") == 3, "Shift+F1 portrait and shared cooldown")
	s.check(not Care.give(f, "F1", pet), "blocked by shared cooldown")
	s.game.tick_consumables(3)
	f.skills._heal(pet, 12)
	s.check(not Care.give(f, "F1", pet) and s.game.quantity("health") == qty - 1, "full HP costs nothing")
	f._hurt_companion(pet, 12)
	if not p.activeSkills.has("heal"):
		p.activeSkills.append("heal")
	p.mp = 60
	f.cooldowns.heal = 0
	f._hurt_companion(a, 5)
	a.at = pet.at
	click.position = f.party_hud.position + Vector2(19, 17)
	f.skills.select("heal", true)
	f._gui_input(click)
	s.check(pet.hp == 68 and a.hp == a.max_hp and p.mp == 40, "portrait disambiguates overlapping bodies")


func _capture(s: SceneTree, f: Control) -> void:
	s.game.player.attributes.cha = 200
	var enemy: Dictionary = f._spawn("wolf", f.position_on_map + Vector2(35, 0))
	f.enemies.append(enemy)
	enemy.hp = 1
	f.skills.tame(enemy, 0)
	var pet: Dictionary = f.field_companions.back()
	f._hurt_companion(pet, 40)
	f._apply_poison(pet, "test")
	f.stun_party_member(pet, f.clock + 4)
	s.check(pet.hp == 40 and not pet.has("poison") and not pet.has("stun_until"), "capture HP floor and safe period")
	f._enter_floor(1, false)
	pet = f.field_companions.back()
	f._hurt_companion(pet, 40)
	s.check(pet.hp == 40, "floor change keeps protection")
	f.clock += 3
	f._hurt_companion(pet, 40)
	s.check(pet.hp == 0 and s.game.player.companions.size() == 1, "protection expires exactly once")
