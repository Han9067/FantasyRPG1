extends RefCounted


func run(suite: SceneTree) -> void:
	var game: Node = suite.game
	var original: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.player = original.duplicate(true)
	var p: Dictionary = game.player
	p.quickSlots.fill(null)
	p.gold = 100000
	p.cityReputation[str(p.city)] = 200
	var stock: Array = game.stock("bookstore")
	suite.check(stock.has("book_smash") and stock.has("book_rapid_thrust") and stock.has("book_taunt")
		and not stock.has("book_wide_slash") and not stock.has("book_heavy_swing")
		and not stock.has("book_knockback_swing"), "F books at 200 reputation")
	p.cityReputation[str(p.city)] = 201
	stock = game.stock("bookstore")
	suite.check(stock.has("book_wide_slash") and stock.has("book_heavy_swing")
		and stock.has("book_knockback_swing"), "E books at 201 reputation")
	var knockback: Dictionary = game.data.items.book_knockback_swing
	suite.check(knockback.grade == "E" and knockback.price == 8000, "Knockback Swing book grade and price")
	var tooltip = load("res://scripts/item_tooltip.gd").new()
	tooltip.describe({"type":"book_rapid_thrust"}, "bookstore", true)
	suite.check(tooltip.description.has(game.BOOK_PENDING_MESSAGE), "Rapid Thrust still shows the pending warning")
	var old_gold: int = p.gold
	suite.check(game.buy("bookstore", "book_rapid_thrust") and p.gold == old_gold - game.data.items.book_rapid_thrust.price,
		"Rapid Thrust book price")
	var before := p.duplicate(true)
	suite.check(not game.use_item(p.items.back()) and p == before, "pending book is not consumed or assigned")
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
	tooltip.free()
	# Existing swordsmen keep their skill ID, investment and remaining cooldown under the new stance.
	p.activeProgress.opportunistic_thrust = {"level":4, "xp":7}
	p.skillCooldowns.opportunistic_thrust = 3.5
	var copy := p.duplicate(true)
	suite.check(game._prepare_journey(copy, game.log_entries) and copy.items == p.items and copy.activeSkills == p.activeSkills
		and copy.quickSlots.has("skill:opportunistic_thrust") and copy.quickSlots.has("skill:leaping_strike")
		and copy.quickSlots.has("skill:heavy_swing") and copy.quickSlots.has("skill:knockback_swing")
		and copy.quickSlots.has("skill:armor_break") and copy.activeProgress == p.activeProgress
		and copy.skillCooldowns == p.skillCooldowns,
		"book inventory and learned skills survive slot validation")
	game.player = original
	game.log_entries.assign(journal)
