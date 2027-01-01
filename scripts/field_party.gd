extends RefCounted

# The expedition owns this roster. No world coordinates, timers or animation
# state are ever written to the permanent roster or shared NPC templates.
const Preview := preload("res://scripts/adventurer_preview.gd")
const Profiles := preload("res://scripts/companion_profiles.gd")
const Orders := preload("res://scripts/party_orders.gd")
const Formation := preload("res://scripts/party_formation.gd")
const ShieldAI := preload("res://scripts/npc_shield.gd")
const Melee := preload("res://scripts/party_melee.gd")
const Ranged := preload("res://scripts/party_ranged.gd")
const Positions := preload("res://scripts/party_positions.gd")
const PET_STATE := ["hp", "sp", "mp", "cooldown", "stun_until", "poison", "bleed", "safe_until", "regen_at", "retreating"]

var actors: Array[Dictionary] = []
var orders := Orders.new()
var formation := Formation.new()
var column: float:
	get: return formation.column
# Indices count the NPCs deployed alongside the player. Pets never take a slot.
const ENEMY_HP_PERCENT := [100, 105, 110, 115]
const BOSS_HP_PERCENT := [100, 110, 120, 145]
var _deployed_npcs := 0
var _slots := {}
var _next_slot := {}

# Keep transient threat and HP keys stable within a single expedition.
func slot(owner: String, record: Dictionary) -> Variant:
	var id: int = record.petId
	if not _slots.has(id):
		var ordinal: int = _next_slot.get(owner, 0)
		_slots[id] = pet_key(owner, ordinal)
		_next_slot[owner] = ordinal + 1
	return _slots[id]


# Assemble once before spawning the first floor. Placement still needs the enemy list.
func assemble() -> void:
	Game.Pets.prepare(Game.player)
	var seen := {}
	var preview := Preview.new()
	for row in Game.social.member_rows():
		# Name-only saves still resolve through member_rows. An unresolvable
		# person keeps their original slot in town but has no invented loadout.
		if row.npc.is_empty() or seen.has(row.id):
			continue
		seen[row.id] = true
		var npc: Dictionary = row.npc
		if npc.get("dead", false) or not npc.get("alive", true):
			continue
		var stats := Profiles.profile(row)
		if stats.current[0] <= 0:
			continue
		var actor := combatant(preview, stats, actors.size())
		actor.potion_counts = Game.Potions.counts(npc.id)
		actors.append(actor)
	preview.free()
	_deployed_npcs = mini(actors.size(), ENEMY_HP_PERCENT.size() - 1)


func enemy_max_hp(base_hp: int, boss: bool) -> int:
	var percent: int = BOSS_HP_PERCENT[_deployed_npcs] if boss else ENEMY_HP_PERCENT[_deployed_npcs]
	return floori(base_hp * percent / 100.0)


static func combatant(preview: Preview, stats: Dictionary, index: int, shooter_type: GDScript = Ranged) -> Dictionary:
	var npc: Dictionary = stats.npc
	var actor := {"id": npc.id, "name": npc.name, "kind": "party_member",
		"skills": npc.get("skills", []).duplicate(true),
		"motion": float(index % 4), "walking": false,
		"last_attack":-INF, "last_combat":-INF, "next_attack":0.0,
		"hp":stats.current[0], "sp":stats.stamina, "mp":stats.current[2],
		"spRecovering":stats.stamina <= 0}
	_apply_loadout(actor, preview, stats, shooter_type)
	return actor


static func _apply_loadout(actor: Dictionary, preview: Preview, stats: Dictionary, shooter_type: GDScript = Ranged) -> void:
	preview.use_npc(stats.npc)
	actor.look = preview.appearance
	actor.second = preview.offhand_weapon
	actor.equipment = stats.equipment
	actor.combat = stats.combat
	actor.max_hp = stats.maxima[0]
	actor.combatBehavior = Game.CombatStyle.behavior(stats.equipment, Game.data.items, stats.npc.get("combatStyle", ""))
	actor.ranged = actor.combatBehavior in ["ranged", "magic", "support", "healer"]
	actor.tactic = Positions.Tactics.role(actor.combatBehavior, actor.combat.attacks)
	actor.long_reach = actor.tactic in [Positions.Tactics.Role.SPEAR, Positions.Tactics.Role.POLEARM]
	ShieldAI.setup(actor)
	actor.renew = false
	actor.review_at = 0.0
	if actor.has("member"):
		actor.erase("retry_at")
		actor.erase("bench")
	actor.hand = 0
	if actor.ranged:
		actor.erase("melee")
		actor.shooter = shooter_type.new(actor)
	else:
		actor.erase("shooter")
		actor.melee = Melee.new(actor.combat.attacks)


func member(id: String) -> Dictionary:
	for actor in actors:
		if actor.id == id:
			return actor
	return {}


func refresh_growth(field: Control, id: String) -> void:
	if id == "player":
		# The hero reads Game.stats() directly. Refresh caps even while paused.
		field._update_hud()
	else:
		_refresh_member(field, id, false)


func refresh_equipment(field: Control, id: String) -> void:
	_refresh_member(field, id, true)


# Keep the live actor's identity for threat, formation, effects and targeting.
func _refresh_member(field: Control, id: String, gear_changed: bool) -> void:
	var actor := member(id)
	if actor.is_empty():
		return
	var npc := Game.social.person(id)
	if npc.is_empty():
		return
	if gear_changed:
		# A gear change cancels wind-up and the old position claim, not paid cooldowns.
		var preview := Preview.new()
		Positions.clear(actor)
		_apply_loadout(actor, preview, Profiles.profile({"id":id, "npc":npc}), field.company.Rear if field.company else Ranged)
		preview.free()
		actor.route.clear()
		actor.repath_at = 0.0
		orders.reconsider()
	else:
		# Growth changes numbers only. Keep the attack, next hand, charge and route.
		actor.combat = Game.npc_stats(npc)
		actor.max_hp = actor.combat.hp
	field.skills.holy.sync_blessing()
	actor.hp = mini(actor.hp, actor.max_hp)
	actor.sp = minf(actor.sp, actor.combat.sp)
	actor.mp = mini(actor.mp, actor.combat.mp)
	Game.store_npc_resources(actor.id, actor)
	if field.party_hud:
		field.party_hud.rebuild(field)
		field.party_hud.refresh(field)
	field.world_view.queue_redraw()


# Player indices must stay numeric for old journeys and the companion window.
# Pet names and species are not unique, even within a single owner's group.
static func pet_key(owner: String, index: int) -> Variant:
	return index if owner == "player" else "%s:%d" % [owner, index]


func enter(field: Control, right: bool) -> void:
	var previous := {}
	for pet in field.field_companions:
		if pet.has("roster_index"):
			previous[pet.roster_index] = pet
	field.field_companions.clear()
	_add_pets(field, "player", previous)
	for actor in actors:
		_add_pets(field, actor.id, previous)
		actor.erase("fallen_here")
		if actor.has("shield_ai"):
			actor.shield_ai.reset()
	orders.enter(actors)
	formation.place(field, actors, right)


func _add_pets(field: Control, owner: String, previous: Dictionary) -> void:
	var pets := Game.social.pets(owner)
	for index in pets.size():
		var record: Dictionary = pets[index]
		var key: Variant = pet_key(owner, index) if field.testing else slot(owner, record)
		if not Game.data.monsters.has(record.kind) or field.companion_hp.get(key, record.hp) <= 0:
			continue
		var ally: Dictionary = field.add_field_companion(record, field.position_on_map, key, owner)
		# Recreate only map-bound components. Status deadlines use the same
		# expedition clock. Old targets, swings and projectiles stay behind.
		var old: Dictionary = previous.get(key, {})
		if owner == "player" and not field.testing and field.clock < 0.1 and Game.PetGrowth.stage(record) >= 1:
			ally.welcome_until = field.clock + 1.0
		for prop: String in PET_STATE:
			if old.has(prop):
				ally[prop] = old[prop]


func store_resources() -> void:
	for actor in actors:
		Game.store_npc_resources(actor.id, actor)


func recover_second(now: float) -> void:
	for actor in actors:
		Game.recover_second(actor, actor.combat, now - actor.last_combat)


# An attack consumes only the acting NPC's stamina. The action controller
# chooses when to call this, and retains the returned hand until contact.
static func begin_attack(actor: Dictionary, now: float) -> Dictionary:
	if actor.hp <= 0 or now < actor.next_attack or now < actor.get("stun_until", 0.0):
		return {}
	var attack: Dictionary = actor.combat.attacks[actor.hand]
	if actor.sp <= 0 or actor.spRecovering or actor.sp < attack.spCost:
		return {}
	if actor.has("shield_ai") and actor.sp - attack.spCost < actor.shield_ai.reserve:
		return {}
	actor.sp -= attack.spCost
	actor.spRecovering = actor.sp <= 0
	actor.last_combat = now
	actor.last_attack = now
	actor.next_attack = now + attack.interval
	actor.hand = (actor.hand + 1) % actor.combat.attacks.size()
	return attack


func advance(field: Control, delta: float, speed: float) -> void:
	if actors.is_empty() and field.field_companions.is_empty():
		return
	formation.advance(field, actors, delta)
	orders.advance(field)
	for actor in actors:
		if actor.hp > 0:
			Game.recover_stamina(actor, actor.combat, field.clock - actor.last_attack, delta)
			Game.Potions.try_drink(field, actor, "hp")
	field.threat.auto_taunt(field)
	Positions.plan(field)
	for actor in actors:
		if actor.hp <= 0:
			if actor.ranged:
				actor.shooter.cancel()
			continue
		var before: Vector2 = actor.at
		var bashing: bool = actor.has("shield_ai") and actor.shield_ai.advance(field, actor, delta)
		if not bashing and field.clock >= actor.get("stun_until", 0.0):
			if actor.has("focus"):
				if actor.focus.hp <= 0:
					Positions.clear(actor)
				elif actor.ranged:
					actor.shooter.advance(field, actor, delta)
				else:
					actor.melee.advance(field, actor, delta)
			elif not orders.stationary():
				var fighting: bool = actor.order not in [Orders.State.WITHDRAW, Orders.State.REGROUP] and field.clock - actor.last_combat <= Game.COMBAT_RECOVERY_DELAY
				formation.follow(field, actor, actor.combat.walkSpeed if fighting else speed, delta, fighting)
		elif actor.ranged:
			actor.shooter.cancel()
		var moved: Vector2 = actor.at - before
		actor.walking = moved.length_squared() > 0.01
		if absf(moved.x) > 0.1:
			actor.facing = -1 if moved.x > 0 else 1
		actor.motion = fmod(actor.motion + (moved.length() / 12.5 if actor.walking else delta * 6), 4.0)
		if actor.has("melee") and actor.melee.spear_carry:
			actor.melee.advance_spear(actor, moved, delta)


func visible_members(order: Array[Dictionary], view: Rect2) -> void:
	for actor in actors:
		if (actor.hp > 0 or actor.has("fallen_here")) and view.has_point(actor.at):
			order.append(actor)


static func draw_health(view: Node2D, actor: Dictionary) -> void:
	var start: Vector2 = actor.at.round() + Vector2(-24, 6)
	view.draw_rect(Rect2(start, Vector2(48, 5)), Color("#15251f"))
	view.draw_rect(Rect2(start + Vector2.ONE, Vector2(floorf(46.0 * actor.hp / actor.max_hp), 3)), Color("#90dffa"))
