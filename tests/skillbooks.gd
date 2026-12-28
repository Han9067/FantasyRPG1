extends RefCounted


func run(suite: SceneTree) -> void:
	var game: Node = suite.game
	var original: Dictionary = game.player
	var journal: Array = game.log_entries.duplicate()
	game.player = original.duplicate(true)
	var p: Dictionary = game.player
	p.gold = 100000
	p.cityReputation[str(p.city)] = 200
	var stock: Array = game.stock("bookstore")
	suite.check(stock.has("book_smash") and stock.has("book_rapid_thrust") and stock.has("book_taunt")
		and not stock.has("book_wide_slash") and not stock.has("book_heavy_swing"), "F books at 200 reputation")
	p.cityReputation[str(p.city)] = 201
	stock = game.stock("bookstore")
	suite.check(stock.has("book_wide_slash") and stock.has("book_heavy_swing"), "E books at 201 reputation")
	var tooltip = load("res://scripts/item_tooltip.gd").new()
	for id: String in ["book_taunt", "book_heavy_swing", "book_rapid_thrust"]:
		tooltip.describe({"type":id}, "bookstore", true)
		suite.check(tooltip.description.has(game.BOOK_PENDING_MESSAGE), "unavailable skill warning before purchase " + id)
		var old_gold: int = p.gold
		suite.check(game.buy("bookstore", id) and p.gold == old_gold - game.data.items[id].price, "book price " + id)
		var before := p.duplicate(true)
		suite.check(not game.use_item(p.items.back()) and p == before, "pending book is not consumed or assigned " + id)
	tooltip.describe({"type":"book_smash"}, "bookstore", true)
	suite.check(tooltip.rows == [["강타 스킬 획득", ""]] and tooltip.description.is_empty(), "Smash book matches ID and skill")
	tooltip.free()
	suite.check(game.buy("bookstore", "book_smash") and game.use_item(p.items.back())
		and p.activeSkills.has("smash") and p.quickSlots.has("skill:smash") and game.quantity("book_smash") == 0,
		"Smash can be learned once and assigned")
	var copy := p.duplicate(true)
	suite.check(game._prepare_journey(copy, game.log_entries) and copy.items == p.items and copy.activeSkills == p.activeSkills,
		"book inventory and learned skills survive slot validation")
	game.player = original
	game.log_entries.assign(journal)
