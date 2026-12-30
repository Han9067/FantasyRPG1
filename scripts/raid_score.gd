extends RefCounted

# One ledger per raid field. Keep only primitive values, so projectiles,
# falling actors and the final results never keep the battlefield alive.
const PLAYER := "player"
const ATTACK_POOL := 700
const DEFENSE_POOL := 200
const PROTECTION_POOL := 100
const DEFENSE_LIMIT := 10
const PROTECTION_LIMIT := 4

var _rows := {}
var _start := 0.0
var _maximum := 1
var _rescuer := ""
var _target := ""
var _protecting := false
var _results: Array[Dictionary] = []


func begin(field: Control) -> void:
	_rows = {}
	_results = []
	_target = ""
	_rescuer = ""
	_protecting = false
	_start = field.clock
	_maximum = maxi(1, int(field.enemies[0].combat.max))
	_add(PLAYER, Game.player.name, Game.player.hp <= 0)
	# Older slots may have anonymous party members with a registration
	# key but no combat actor id. Use the same order as RaidMuster.
	var seats: Array = Game.raid.state.allies + Game.raid.state.npcs
	for actor: Dictionary in field.company.actors:
		_add(seats[actor.ordinal - 1], actor.member.actor.get("name", "동료"), actor.get("hp", 1) <= 0)


func _add(id: String, name: String, down: bool) -> void:
	_rows[id] = {"id":id, "name":name, "damage":0, "guards":0, "rescues":0,
		"healing":0, "support":0, "down":down, "seconds":0}


func damage(id: String, lost: int) -> void:
	# A projectile or a status can land after its caster falls.
	if lost > 0 and _rows.has(id):
		_rows[id].damage += lost


func heal(id: String, restored: int) -> void:
	if restored > 0 and _rows.has(id):
		_rows[id].healing += restored
		_rows[id].support += 1


func fall(id: String, now: float) -> void:
	if _rows.has(id) and not _rows[id].down:
		_rows[id].down = true
		_rows[id].seconds = floori(now - _start)


# Only a successful change of pursuit can start a rescue. Do not touch
# an earlier, already committed attack even when the boss changes target.
func taunt(caster: String, rescued: bool) -> void:
	_rescuer = caster if rescued else ""


func commit(key: String, taunted: bool) -> void:
	_target = key
	_protecting = taunted and _rescuer == key


func resolve() -> void:
	if _rows.has(_target):
		_rows[_target].guards += 1
		if _protecting:
			_rows[_target].rescues += 1
			_rescuer = ""
	_target = ""
	_protecting = false


func finish(field: Control) -> Array[Dictionary]:
	if not _results.is_empty():
		return _results
	var guards := 0
	var rescues := 0
	for row: Dictionary in _rows.values():
		guards += row.guards
		rescues += row.rescues
		_results.append(row)
	_rows = {}
	for row in _results:
		row.attack = floori(float(row.damage * ATTACK_POOL) / _maximum)
		row.defense = floori(float(row.guards * DEFENSE_POOL) / maxi(DEFENSE_LIMIT, guards))
		row.protection = floori(float(row.rescues * PROTECTION_POOL) / maxi(PROTECTION_LIMIT, rescues))
		row.total = row.attack + row.defense + row.protection
		if not row.down:
			row.seconds = floori(field.clock - _start)
	# Stable participant id breaks presentation ties only, not shared ranks.
	_results.sort_custom(func(a, b): return a.total > b.total or (a.total == b.total and a.id < b.id))
	for i in _results.size():
		var row := _results[i]
		row.rank = _results[i - 1].rank if i > 0 and row.total == _results[i - 1].total else i + 1
	return _results
