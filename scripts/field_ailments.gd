extends RefCounted

# These states live on one combatant, never in the shared monster definition.
# Order also breaks ties when multiple periodic hits land on the same frame.
const SECONDS := {"출혈":4.0, "중독":5.0, "화상":5.0, "동상":3.0, "감전":6.0, "기절":2.0}
const PERIODIC := ["출혈", "중독", "화상"]
const DISPLAY := ["기절", "동상", "감전", "출혈", "중독", "화상"]
const COLORS := {"기절":Color("#ffe78a"), "동상":Color("#8bcfff"), "감전":Color("#ffe78a"),
	"출혈":Color("#ff978b"), "중독":Color("#bcf57c"), "화상":Color("#ffad75")}
const FONT := preload("res://assets/fonts/game_font.tres")


static func interval(kind: String) -> float:
	return 1.0 if kind == "중독" else 0.5


static func periodic_damage(kind: String, maximum: float, hit: int = 0) -> int:
	if kind == "화상":
		return maxi(1, floori(hit * 0.1))
	return maxi(1, floori(maximum * 0.01)) if kind in ["출혈", "중독"] else 0


static func active(actor: Dictionary, kind: String, now: float) -> bool:
	return actor.has("status") and actor.status.has(kind) and actor.status[kind].until > now


static func apply(field: Control, enemy: Dictionary, kind: String, hit: int, duration: float, source: String) -> void:
	if not SECONDS.has(kind) or enemy.hp <= 0:
		return
	# If a projectile hits before this enemy's turn, settle its old ticks first.
	if enemy.has("status"):
		advance(field, enemy)
		if enemy.hp <= 0:
			return
	var states: Dictionary = enemy.get_or_add("status", {})
	var amount := periodic_damage(kind, enemy.combat.max, hit)
	var until: float = field.clock + (duration if duration > 0 else SECONDS[kind])
	if states.has(kind):
		var current: Dictionary = states[kind]
		current.until = maxf(current.until, until)
		# Preserve cadence. Burn still derives from the latest non-critical hit.
		current.damage = amount
		current.source = source
		return
	states[kind] = {"until":until, "next":field.clock + interval(kind), "damage":amount, "source":source}
	if amount > 0:
		var target: String = "거미알" if enemy.has("egg") else Game.data.monsters[enemy.kind].name
		field.combat_log.inflict(target, kind)


static func advance(field: Control, enemy: Dictionary) -> void:
	if not enemy.has("status"):
		return
	var states: Dictionary = enemy.status
	var now: float = field.clock
	# Catch up in combat-time order, so a slow frame cannot change kill credit.
	while enemy.hp > 0:
		var first := INF
		var due := ""
		for kind: String in PERIODIC:
			if not states.has(kind):
				continue
			var state: Dictionary = states[kind]
			if state.next <= now and state.next <= state.until and state.next < first:
				due = kind
				first = state.next
		if due.is_empty():
			break
		var tick: Dictionary = states[due]
		tick.next += interval(due)
		field._deal_damage(enemy, tick.damage, field.DamageKind.STATUS, false, false, "", tick.source)
	if enemy.hp <= 0:
		enemy.erase("status")
		return
	for kind: String in DISPLAY:
		if states.has(kind) and states[kind].until <= now:
			states.erase(kind)
	if states.is_empty():
		enemy.erase("status")


static func tint(enemy: Dictionary, now: float) -> Color:
	if enemy.has("status"):
		for kind: String in DISPLAY:
			if kind != "출혈" and active(enemy, kind, now):
				return COLORS[kind]
	return Color.WHITE


static func draw_labels(view: Node2D, enemy: Dictionary, now: float) -> void:
	# Readable groups of at most three below the bar; never displace the HP bar.
	var count: int = enemy.status.size()
	var per_row := 3 if count != 4 else 2
	var index := 0
	for kind: String in DISPLAY:
		if not active(enemy, kind, now):
			continue
		var col := index % per_row
		var row_size := mini(per_row, count - index + col)
		var x := (2 * col - row_size + 1) * 18
		var center := Vector2(x - 18, 23 if index < per_row else 43)
		view.draw_string_outline(FONT, center, kind, HORIZONTAL_ALIGNMENT_CENTER, 36, 16, 4, Color("#311a1a"))
		view.draw_string(FONT, center, kind, HORIZONTAL_ALIGNMENT_CENTER, 36, 16, COLORS[kind])
		index += 1
