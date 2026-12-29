extends RefCounted

const IDLE := 6.0
const PERIOD := 2.0
const FADE := 0.6
const GIVE_RANGE := 128.0

static func protected(actor: Dictionary, now: float) -> bool:
	return actor.hp <= 0 or now < actor.get("safe_until", -INF)


static func update_retreat(pet: Dictionary) -> void:
	if pet.hp * 10 <= pet.combat.max * 3:
		pet.retreating = true
	elif pet.hp * 10 >= pet.combat.max * 6:
		pet.erase("retreating")


static func sync(field: Control, pet: Dictionary) -> void:
	var key: Variant = pet.get("roster_index", -1)
	if key is String or key >= 0:
		field.companion_hp[key] = pet.hp
	if pet.has("record") and not field.testing and pet.hp > 0:
		pet.record.hp = pet.hp
	if pet.hp > 0:
		update_retreat(pet)


static func engaged(pet: Dictionary, now: float) -> void:
	pet.regen_at = now + IDLE + PERIOD


static func regenerate(field: Control, pet: Dictionary) -> void:
	if pet.hp >= pet.combat.max or field.clock < pet.get("regen_at", INF):
		return
	if not pet.get("bleed", {}).is_empty() or not pet.get("poison", {}).is_empty():
		engaged(pet, field.clock)
		return
	pet.hp = mini(pet.combat.max, int(pet.hp) + maxi(1, floori(pet.combat.max * 0.05)))
	pet.regen_at = field.clock + PERIOD
	sync(field, pet)


# Take shelter within potion range, using the same obstacle routing as combat.
static func retreat_to_owner(field: Control, pet: Dictionary, speed: float, delta: float) -> void:
	var owner: Dictionary = field.threat.units.get(pet.get("owner_id", "player"), {})
	var anchor: Vector2 = owner.at if owner.get("hp", 0) > 0 else field.position_on_map
	var back: Vector2 = anchor.direction_to(pet.goal)
	var point := anchor + back * 72.0
	if not field._passable(point) or not field._open_segment(anchor, point):
		point = anchor
	if pet.at.distance_to(point) > 12.0:
		field._pursue_point(pet, point, delta * speed * 1.3)
	field.party.formation.yield_space(field, pet)


static func fall(field: Control, actor: Dictionary) -> void:
	for key in ["poison", "bleed", "stun_until", "strike", "focus", "taunt_started"]:
		actor.erase(key)
	if actor.has("humanoid"):
		actor.humanoid.stop_attack()
	if actor.kind == "party_member":
		if actor.has("shooter"):
			actor.shooter.cancel()
		if actor.has("melee"):
			actor.melee.cancel()
		actor.walking = false
		actor.fallen_here = true
		field.combat_log.fallen(actor.name, false)
		return
	actor.fades_at = field.clock + FADE
	var caption: String = actor.get("name", "")
	if caption.is_empty():
		caption = Game.data.monsters[actor.kind].name
	field.combat_log.fallen(caption, true)
	if field.testing or not actor.has("record"):
		return
	if Game.Pets.lose(actor.owner_id, actor.record.petId):
		var owner: Dictionary = field.threat.units.get(actor.owner_id, {})
		var prefix: String = owner.get("name", "동료") + "의 " if actor.owner_id != "player" else ""
		Game.add_activity("failure", prefix + caption + " 사망", field.region.get("name", "탐험") + " · 길들인 몬스터")


# A physical item is consumed only after the selected ally and slot pass all checks.
static func give(field: Control, key: String, ally: Dictionary) -> bool:
	if field.closed or field.clock < field.player_stun_until or Game.player.hp <= 0:
		return false
	if not field.skills.reachable(ally, GIVE_RANGE) or is_same(ally, Game.player):
		Toast.post("두 타일 안에 있는 동료를 선택하세요.")
		return false
	if field.clock < ally.get("hp_potion_until", 0.0):
		Toast.post("동료의 체력 물약 재사용 대기 중입니다.")
		return false
	var missing: int = field.skills.heal_limit(ally) - int(ally.hp)
	if missing <= 0:
		Toast.post("이미 HP가 가득 찼습니다.")
		return false
	var type: String = Game.player.potionSlots.get(key, "")
	var amount := Game.take_health_potion(type)
	if amount <= 0:
		return false
	if ally.get("kind", "") == "party_member":
		ally.hp_potion_until = field.clock + Game.POTION_COOLDOWN
	field.skills._heal(ally, mini(missing, amount))
	field.shortcuts.flashes[key] = field.shortcuts.FLASH_TIME
	field.shortcuts.refresh_consumables()
	return true
