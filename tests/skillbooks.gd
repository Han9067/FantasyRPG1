extends RefCounted


func run(suite: SceneTree) -> void:
	var game: Node = suite.game
	var original: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.player = original.duplicate(true)
	var p: Dictionary = game.player
	p.quickSlots.fill(null)
	p.gold = 150000
	p.cityReputation[str(p.city)] = 0
	var spear_book: Dictionary = game.data.items.book_piercing_thrust
	suite.check(game.stock("bookstore").count("book_piercing_thrust") == 1 and not game.data.items.has("book_rapid_thrust")
		and spear_book.inventoryId == "SkillBook_PiercingThrust" and spear_book.learnSkill == "piercing_thrust"
		and spear_book.grade == "F" and spear_book.price == 3000 and spear_book.weight == 0.5,
		"Piercing Thrust replaces Rapid Thrust in the starting bookstore")
	p.cityReputation[str(p.city)] = 200
	var stock: Array = game.stock("bookstore")
	suite.check(stock.count("book_shield_block") == 1 and not stock.has("book_defensive_stance")
		and not stock.has("book_shield_bash"), "only Shield Block is available at 200 reputation")
	suite.check(stock.has("book_smash") and stock.has("book_piercing_thrust") and stock.has("book_taunt")
		and not stock.has("book_wide_slash") and not stock.has("book_heavy_swing")
		and not stock.has("book_knockback_swing") and not stock.has("book_charge"), "F books at 200 reputation")
	p.cityReputation[str(p.city)] = 201
	stock = game.stock("bookstore")
	suite.check(stock.count("book_shield_block") == 1 and stock.count("book_defensive_stance") == 1
		and stock.count("book_shield_bash") == 1, "all three shield books available at 201 reputation")
	suite.check(stock.has("book_wide_slash") and stock.has("book_heavy_swing")
		and stock.has("book_knockback_swing") and stock.count("book_charge") == 1, "E books at 201 reputation")
	var charge_book: Dictionary = game.data.items.book_charge
	suite.check(charge_book.inventoryId == "SkillBook_Charge" and charge_book.learnSkill == "charge"
		and charge_book.grade == "E" and charge_book.price == 8000 and charge_book.weight == 0.5,
		"Charge book matches the item sheet")
	var knockback: Dictionary = game.data.items.book_knockback_swing
	suite.check(knockback.grade == "E" and knockback.price == 8000, "Knockback Swing book grade and price")
	var tooltip = load("res://scripts/item_tooltip.gd").new()
	tooltip.describe({"type":"book_piercing_thrust"}, "bookstore", true)
	suite.check(tooltip.title == "스킬북 : 관통 찌르기" and tooltip.rows == [["관통 찌르기 스킬 획득", ""]]
		and tooltip.description.is_empty(), "Piercing Thrust book is available")
	var old_gold: int = p.gold
	suite.check(game.buy("bookstore", "book_piercing_thrust") and p.gold == old_gold - spear_book.price,
		"Piercing Thrust book price")
	var before := p.duplicate(true)
	suite.check(game.use_item(p.items.back()) and game.quantity("book_piercing_thrust") == 0
		and p.activeSkills.has("piercing_thrust") and p.quickSlots[0] == "skill:piercing_thrust",
		"Piercing Thrust book teaches the skill and populates the first empty slot")
	suite.check(game.buy("bookstore", "book_piercing_thrust") and not game.use_item(p.items.back())
		and game.quantity("book_piercing_thrust") == 1, "duplicate Piercing Thrust book is preserved")
	var legacy := before.duplicate(true)
	legacy.items.back().type = "book_rapid_thrust"
	suite.check(game._prepare_journey(legacy, game.log_entries) and legacy.items == before.items
		and legacy.activeSkills == before.activeSkills and legacy.quickSlots == before.quickSlots,
		"existing spear book keeps its position and quantity without granting a skill")
	tooltip.describe({"type":"book_charge"}, "bookstore", true)
	suite.check(tooltip.title == "스킬북 : 돌진" and tooltip.rows == [["돌진 스킬 획득", ""]]
		and tooltip.description.is_empty(), "Charge book is available")
	old_gold = p.gold
	suite.check(game.buy("bookstore", "book_charge") and p.gold == old_gold - charge_book.price
		and game.use_item(p.items.back()) and game.quantity("book_charge") == 0
		and p.activeSkills.has("charge") and p.quickSlots[1] == "skill:charge"
		and p.quickSlots[0] == "skill:piercing_thrust", "Charge uses the next available quick slot")
	suite.check(game.buy("bookstore", "book_charge") and not game.use_item(p.items.back())
		and game.quantity("book_charge") == 1, "duplicate Charge book is preserved")
	p.cityReputation[str(p.city)] = 500
	stock = game.stock("bookstore")
	suite.check(not stock.has("book_opportunistic_thrust") and not stock.has("book_leaping_strike")
		and not stock.has("book_armor_break"),
		"D books locked at 500 reputation")
	p.cityReputation[str(p.city)] = 501
	suite.check(game.stock("bookstore").has("book_leaping_strike") and game.data.items.book_leaping_strike.price == 20000,
		"Leaping Strike D stock")
	suite.check(game.stock("bookstore").has("book_opportunistic_thrust") and game.data.items.book_opportunistic_thrust.price == 20000,
		"Opportunistic Thrust D stock")
	var armor_book: Dictionary = game.data.items.book_armor_break
	suite.check(game.stock("bookstore").has("book_armor_break") and armor_book.inventoryId == "SkillBook_ArmorBreak"
		and armor_book.grade == "D" and armor_book.price == 20000 and armor_book.weight == 0.5
		and armor_book.learnSkill == "armor_break", "Armor Break D stock and sheet ID")
	for id: String in ["heavy_swing", "knockback_swing", "smash", "leaping_strike", "opportunistic_thrust", "armor_break"]:
		var book := "book_" + id
		tooltip.describe({"type":book}, "bookstore", true)
		suite.check(game.data.active.has(id) and tooltip.rows == [[game.data.active[id].name + " 스킬 획득", ""]]
			and tooltip.description.is_empty(),
			"available book matches skill without a pending warning: " + id)
		old_gold = p.gold
		suite.check(game.buy("bookstore", book) and p.gold == old_gold - game.data.items[book].price
			and game.use_item(p.items.back()) and p.activeSkills.has(id) and p.quickSlots.has("skill:" + id)
			and game.quantity(book) == 0, "book can be learned and assigned: " + id)
	# Revalidate skill investment and remaining cooldowns for both weapon families.
	p.activeProgress.opportunistic_thrust = {"level":4, "xp":7}
	p.skillCooldowns.opportunistic_thrust = 3.5
	p.activeProgress.charge = {"level":2, "xp":3}
	p.skillCooldowns.charge = 4.25
	var copy := p.duplicate(true)
	suite.check(game._prepare_journey(copy, game.log_entries) and copy.items == p.items and copy.activeSkills == p.activeSkills
		and copy.quickSlots.has("skill:opportunistic_thrust") and copy.quickSlots.has("skill:leaping_strike")
		and copy.quickSlots.has("skill:heavy_swing") and copy.quickSlots.has("skill:knockback_swing")
		and copy.quickSlots.has("skill:piercing_thrust") and copy.quickSlots.has("skill:armor_break") and copy.activeProgress == p.activeProgress
		and copy.quickSlots[1] == "skill:charge" and copy.skillCooldowns == p.skillCooldowns,
		"book inventory and learned skills survive slot validation")
	# An existing adventurer can learn the three skills with only two slots left.
	var shield_ids := {"shield_block":"SkillBook_ShieldBlock", "defensive_stance":"SkillBook_DefensiveStance",
		"shield_bash":"SkillBook_ShieldBash"}
	for id: String in shield_ids:
		var book := "book_" + id
		var item: Dictionary = game.data.items[book]
		var skill: Dictionary = game.data.active[id]
		var grade := "F" if id == "shield_block" else "E"
		var price := 3000 if grade == "F" else 8000
		tooltip.describe({"type":book}, "bookstore", true)
		suite.check(item.inventoryId == shield_ids[id] and item.learnSkill == id and item.grade == grade
			and item.price == price and item.weight == 0.5 and skill.grade == grade and skill.school == "방패"
			and tooltip.rows == [[skill.name + " 스킬 획득", ""]] and tooltip.description.is_empty()
			and game.texture(skill.icon) != null, "shield book matches skill and icon: " + id)
		old_gold = p.gold
		var slots: Array = p.quickSlots.duplicate()
		var free_slot := slots.find(null)
		if free_slot >= 0:
			slots[free_slot] = "skill:" + id
		suite.check(game.buy("bookstore", book) and p.gold == old_gold - price and game.use_item(p.items.back())
			and p.activeSkills.count(id) == 1 and game.quantity(book) == 0 and p.quickSlots == slots,
			"learn without replacing an existing quick slot: " + id)
		suite.check(game.buy("bookstore", book) and not game.use_item(p.items.back())
			and game.quantity(book) == 1, "duplicate shield book retained: " + id)
	tooltip.free()
	p.skillCooldowns.shield_block = 5.5
	p.activeProgress.shield_bash = {"level":2, "xp":3}
	copy = p.duplicate(true)
	suite.check(game._prepare_journey(copy, game.log_entries) and copy.items == p.items and copy.activeSkills == p.activeSkills
		and copy.quickSlots == p.quickSlots and copy.activeProgress == p.activeProgress and copy.skillCooldowns == p.skillCooldowns,
		"shield books, learned skills, full quick bar and cooldowns survive save validation")
	game.player = original
	game.log_entries.assign(journal)
