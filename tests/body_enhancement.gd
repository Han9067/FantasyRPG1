extends RefCounted

const ID := "body_enhancement"
const BOOK := "book_body_enhancement"


func _has_buff(field: Control) -> bool:
	field.status_cards.refresh(field, false)
	for card: Dictionary in field.status_cards.cards:
		if card.title == "신체 강화" and card.buff and card.bar > 0:
			return true
	return false


func run(s: SceneTree) -> void:
	var game: Node = s.game
	var original: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	var p := original.duplicate(true)
	game.player = p
	p.quickSlots.fill(null)
	p.activeProgress = {}
	p.skillCooldowns = {}
	p.gold = 20000
	p.cityReputation[str(p.city)] = 501
	var book: Dictionary = game.data.items[BOOK]
	var skill: Dictionary = game.data.active[ID]
	s.check(skill.name == "신체 강화" and skill.usesAura and skill.grade == "D" and game.texture(skill.icon) != null
		and book.inventoryId == "SkillBook_BodyEnhancement" and book.grade == "D" and book.price == 20000
		and game.buy("bookstore", BOOK) and game.use_item(p.items.back()) and ID in p.activeSkills
		and p.quickSlots[0] == "skill:" + ID, "Body Enhancement book teaches and assigns the Aura skill")
	var field: Control = load("res://scripts/expedition.gd").new()
	field.region = game.data.regions.filter(func(r): return r.id == "grassland")[0]
	field.size = Vector2(1920, 1080)
	s.root.add_child(field)
	field.set_process(false)
	p.mp = 48
	p.attributes["for"] = 23
	p.attributes["int"] = 15
	p.items = [{"type":"axe", "slot":"left"}, {"type":"sword", "slot":"right"}, {"type":"shirt", "slot":"body"}]
	p.skills.aura = {"level":0, "xp":0}
	s.check(not field.skills.cast(ID, Vector2.ZERO) and p.mp == 48, "Body Enhancement requires 24 base spirit")
	p.attributes["for"] = 24
	p.mp = 15
	s.check(not field.skills.cast(ID, Vector2.ZERO) and p.mp == 15 and field.cooldowns.is_empty()
		and p.skills.aura.xp == 0 and not _has_buff(field), "insufficient MP gives no buff, cooldown or practice")
	p.mp = 48
	var base: Dictionary = game.stats()
	field._use_slot(0, true)
	var boosted: Dictionary = game.stats()
	s.check(p.mp == 32 and field.cooldowns.get(ID) == 24 and _has_buff(field),
		"Body Enhancement activates immediately without targeting")
	s.check(is_equal_approx(boosted.attack, base.attack * 1.12)
		and is_equal_approx(boosted.offhandAttack, base.offhandAttack * 1.12)
		and is_equal_approx(boosted.defense, base.defense * 1.2)
		and boosted.magicAttack == base.magicAttack and boosted.magicDefense == base.magicDefense,
		"both hands and physical defense receive the bonus without altering magic")
	s.check(not field.skills.cast(ID, Vector2.ZERO) and p.mp == 32 and p.skills.aura.xp == 1
		and p.activeProgress[ID].xp == 1, "one practice award per cast with no cooldown bypass")
	var copy := p.duplicate(true)
	s.check(game._prepare_journey(copy, game.log_entries) and copy.quickSlots[0] == "skill:" + ID
		and copy.activeProgress[ID] == p.activeProgress[ID] and copy.skillCooldowns[ID] == 24
		and not copy.has("physical_buffs"),
		"Body Enhancement slot, progress and cooldown survive save validation")
	# A separate attack-focused modifier wins only the attack comparison.
	var other := preload("res://scripts/field_body_enhancement.gd").new(field, skill, 0, 0)
	other.attack_factor = 1.3
	other.defense_factor = 1.05
	other.duration = 1.0
	game.physical_buffs["test_modifier"] = other
	var mixed: Dictionary = game.stats()
	s.check(is_equal_approx(mixed.attack, base.attack * 1.3)
		and is_equal_approx(mixed.offhandAttack, base.offhandAttack * 1.3)
		and mixed.defense == boosted.defense, "strongest active factor wins separately for attack and defense")
	field.skills.interrupt_motion()
	field.clock += 9.99
	field.skills.advance(9.99)
	s.check(_has_buff(field) and game.stats() == boosted,
		"interruption keeps buffs and the weaker attack factor resumes on expiry")
	game.physical_buffs.erase("test_modifier")
	field.clock += 0.02
	field.skills.advance(0.02)
	s.check(not _has_buff(field) and game.stats() == base, "stats and status card expire together after ten seconds")
	field.cooldowns.clear()
	p.items.pop_at(1)
	p.items.pop_front()
	field.refresh_slots()
	var unarmed: Dictionary = game.stats()
	s.check(field.skills.cast(ID, Vector2.ZERO) and game.stats().attack > unarmed.attack, "no required weapon")
	field.clock += 4.0
	field.cooldowns.erase(ID)
	s.check(field.skills.cast(ID, Vector2.ZERO) and game.physical_buffs.size() == 1
		and is_equal_approx(field.skills.enhancement.remaining(), 10.0)
		and is_equal_approx(game.stats().attack, unarmed.attack * 1.12), "recast refreshes without compounding")
	field.skills.reset()
	s.check(game.physical_buffs.is_empty() and not _has_buff(field) and game.stats() == unarmed,
		"changing maps clears the bonus without stat drift")
	# Recast at high levels, then change equipment without permanently altering either loadout.
	field.cooldowns.clear()
	p.mp = 48
	p.activeProgress[ID].level = 25
	p.skills.aura.level = 20
	p.items = [{"type":"red_brigandine", "slot":"body"}, {"type":"sword", "slot":"left"}]
	base = game.stats()
	s.check(field.skills.cast(ID, Vector2.ZERO), "a new cast after resetting the field")
	boosted = game.stats()
	s.check(is_equal_approx(boosted.attack, base.attack * 1.2) and is_equal_approx(boosted.defense, base.defense * 1.28),
		"the active and Aura bonuses each stop growing at level 20")
	var monster := {"name":"오크", "damage":60}
	p.hp = 200
	seed(114)
	var expected: int = field._monster_damage(monster, boosted, 1.0, false, "normal")
	seed(114)
	field._take_monster_hit(monster)
	s.check(200 - p.hp == expected, "physical hits use enhanced defense")
	p.items.pop_back()
	s.check(is_equal_approx(game.stats().attack, unarmed.attack * 1.2), "the new loadout inherits the buff once")
	field.free()
	s.check(is_equal_approx(game.stats().attack, unarmed.attack), "leaving the field clears a live enhancement")
	game.player = original
	game.log_entries.assign(journal)
