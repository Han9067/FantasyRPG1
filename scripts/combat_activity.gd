extends RefCounted

# Only the player's active field time enters the window. One chronological
# run per *change of loadout*, even across floors, towns and save boundaries.
const Style := preload("res://scripts/combat_style.gd")
const WINDOW_MS := 5 * 3600 * 1000
const MAX_RUNS := 18000
const IDLE_SECONDS := 30.0

var _weapon := ""
var _left := 0.0
var _fraction_ms := 0.0
var _span := 0
var _by_weapon := {}
var _by_style := {}


static func equipped(player: Dictionary, items: Dictionary) -> String:
	var hands := {}
	for item: Dictionary in player.items:
		var slot: String = item.get("slot", "")
		if slot == "left" or slot == "right":
			hands[slot] = item.type
	return Style.loadout(hands, items)


static func _valid(history: Variant) -> bool:
	if not history is Dictionary or not history.get("lifetimeMs") is Dictionary \
			or not history.get("runs") is Array or history.runs.size() > MAX_RUNS:
		return false
	var remaining: Dictionary = history.lifetimeMs.duplicate()
	for key: Variant in remaining:
		if not key is String or not Style.WEAPONS.has(key) or not remaining[key] is int or remaining[key] < 0:
			return false
	var span := 0
	for run: Variant in history.runs:
		if not run is Array or run.size() != 2 or not run[0] is String or not run[1] is int \
				or run[1] <= 0 or run[1] > WINDOW_MS - span or remaining.get(run[0], 0) < run[1]:
			return false
		span += run[1]
		remaining[run[0]] -= run[1]
	return true


# Old slots have no weapon clock. Start with what is actually equipped;
# never turn elapsed world days or unspent skill XP into combat time.
static func ensure(player: Dictionary, items: Dictionary) -> void:
	if not _valid(player.get("combatActivity")):
		player.combatActivity = {"lifetimeMs":{}, "runs":[]}
	if not Style.WEAPONS.has(player.get("preferredWeapon")):
		player.preferredWeapon = equipped(player, items)
	if not Style.STYLES.has(player.get("combatStyle")):
		player.combatStyle = Style.style(player.preferredWeapon)


func begin(player: Dictionary, items: Dictionary) -> void:
	ensure(player, items)
	_left = 0.0
	_fraction_ms = 0.0
	_span = 0
	_by_style.clear()
	_by_weapon.clear()
	for run: Array in player.combatActivity.runs:
		_adjust(run[0], run[1])
	equip(player, items)


# Inventory modals pause the field and refresh its slots before resuming.
func equip(player: Dictionary, items: Dictionary) -> void:
	_weapon = equipped(player, items)


func notice() -> void:
	_left = IDLE_SECONDS


func _adjust(key: String, ms: int) -> void:
	var style := Style.style(key)
	_span += ms
	_by_weapon[key] = _by_weapon.get(key, 0) + ms
	_by_style[style] = _by_style.get(style, 0) + ms


func _winner(totals: Dictionary, previous: String) -> String:
	var best := previous
	var score: int = totals.get(previous, 0)
	for key: String in totals:
		if totals[key] > score:
			best = key
			score = totals[key]
	# A challenger must lead by at least 5 percentage points of the
	# *played* time. An exact tie always preserves the incumbent.
	return best if (score - totals.get(previous, 0)) * 20 >= _span else previous


# For pathological gear swapping (18,000 changes in the last five hours)
# combine only short runs within each 30s block. Preserve every millisecond
# per weapon. Normal play keeps exact chronological order at the cut point.
static func _compact(runs: Array) -> void:
	var buckets := {}
	var result := []
	var span := 0
	for run: Array in runs:
		var left: int = run[1]
		while left > 0:
			var amount := mini(30000 - span, left)
			buckets[run[0]] = buckets.get(run[0], 0) + amount
			span += amount
			left -= amount
			if span >= 30000:
				for key: String in buckets:
					result.append([key, buckets[key]])
				buckets.clear()
				span = 0
	for key: String in buckets:
		result.append([key, buckets[key]])
	runs.assign(result)


func advance(player: Dictionary, delta: float) -> void:
	if _left <= 0 or delta <= 0 or player.hp <= 0:
		return
	var seconds := minf(_left, delta)
	_left -= seconds
	if _weapon.is_empty():
		return
	_fraction_ms += seconds * 1000.0
	var ms := roundi(_fraction_ms)
	if ms <= 0:
		return
	_fraction_ms -= ms
	var history: Dictionary = player.combatActivity
	var all_time: Dictionary = history.lifetimeMs
	all_time[_weapon] = all_time.get(_weapon, 0) + ms
	var runs: Array = history.runs
	if not runs.is_empty() and runs.back()[0] == _weapon:
		runs.back()[1] += ms
	else:
		runs.append([_weapon, ms])
	_adjust(_weapon, ms)
	while _span > WINDOW_MS:
		var first: Array = runs.front()
		var expired := mini(first[1], _span - WINDOW_MS)
		_adjust(first[0], -expired)
		first[1] -= expired
		if first[1] == 0:
			runs.pop_front()
	if runs.size() > MAX_RUNS:
		_compact(runs)
	if player.preferredWeapon != _weapon:
		player.preferredWeapon = _winner(_by_weapon, player.preferredWeapon)
	if player.combatStyle != Style.style(_weapon):
		player.combatStyle = _winner(_by_style, player.combatStyle)
