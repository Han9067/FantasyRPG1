extends Node

signal personal_notice_changed(section: String)
signal activity_changed

const TITLE := "실바렌 모험기"
const MALE := [0, 4, 5, 6, 7, 8, 9, 10, 11, 12]
const FEMALE := [1, 2, 3, 13, 14, 15, 16, 17, 18, 19]
# Saves and creator presets store these indices. Append new colors at the end.
const HAIR_COLORS := ["black", "dark brown", "light brown", "dark gold", "gold", "light gold",
	"red", "blue", "purple", "silver"]
const GRADES := "GFEDCBAS"
const QUEST_TARGET := 3
const NORMAL := "normal"
const IRONMAN := "ironman"
const INITIAL_ATTRIBUTE := 5
const LEVEL_ONE_TOTAL := 50 # Eight base attributes and ten points assigned at creation.
const BAG_SIDE := 8
const STACK_LIMIT := 9999
const BASE_CAPACITY_KG := 100.0
const WEIGHT_LIMIT_MESSAGE := "소지 가능한 무게를 초과했습니다."
const BOOK_PENDING_MESSAGE := "아직 배울 수 없는 기술입니다."
const Potions := preload("res://scripts/party_potions.gd")
const POTION_COOLDOWN := 3.0
const DUAL_INTERVAL_FACTOR := 0.8
const UNARMED := {"kind":"unarmed", "attackInterval":0.6, "spCost":1}
const NPC_JADE_STAFF := {"path":"NPC/JadeStaff", "family":"two_staff", "y":5, "equip_type":2, "draw_size":Vector2(14, 38)}
const COMBAT_RECOVERY_DELAY := 4.0
const COMBAT_PASSIVE_CAP := 20
const AURA_REQUIREMENT := 24
# STR share in tenths. AGI supplies the remaining tenths.
const STRENGTH_SHARE := {
	"one_sword": 7, "two_sword": 8, "one_axe": 8, "two_axe": 8,
	"one_blunt": 9, "two_blunt": 9, "two_spear": 5, "two_polearm": 5,
	"two_staff": 5, "two_bow": 2, "crossbow": 2,
}
const CONSUMABLE_KEYS := ["F1", "F2", "F3", "F4"]
const FOOD_COOLDOWN := 2.0
const CombatStyle := preload("res://scripts/combat_style.gd")
const CombatActivity := preload("res://scripts/combat_activity.gd")
const AdventurerRoster := preload("res://scripts/adventurer_roster.gd")
const NpcParties := preload("res://scripts/npc_parties.gd")
const JourneyStore := preload("res://scripts/journey_store.gd")
const JourneyHoly := preload("res://scripts/journey_holy.gd")
const CaravanTrade := preload("res://scripts/caravan_trade.gd")
const SUPPLY_STOCK_TARGET := 150
const IMPORT_STOCK_MAX := 40
const MONTHLY_SURPLUS_CONSUMPTION := 0.20
const INN_MAX_DAYS := 30
const INN_DAILY_COST := 40
const INN_DAILY_RECOVERY := 20
const ACTION_SECONDS := 24.0
const ACTIONS_PER_DAY := 20
const MAX_SATIETY := 100
const FED := {"name": "정상", "run": 0, "spLoss": 0, "natural": 1}
const HUNGRY := {"name": "허기", "run": 20, "spLoss": 15, "natural": 1}
const STARVING := {"name": "배고픔", "run": 30, "spLoss": 50, "natural": 0}
const ACTIVITY_LIMIT := 100
const MAGIC_ELEMENTS := {"일반": "normal", "화염": "fire", "얼음": "ice", "전기": "electric"}
# Map remaining v318 codes to current sheet codes.
const MONSTER_CODES := {"CorruptedGolem": "CursedGolem"}
const ARMOR_ICONS := "resource/Sprites/Inventory/Armor/"
const SCROLL_ICON := "resource/Sprites/Inventory/Item/Scroll.png"
const INVENTORY_GEAR := {"신발": "Shoes", "장갑": "Gloves", "목걸이": "Accessories", "반지": "Accessories"}

var _requirement_parser := RegEx.create_from_string(r"^(체력|지구력|근력|민첩|기력|지성|매력|행운)\s*(\d+)\s*(?:이상)?$")
var save_path := "user://sylvaren-slots.cfg"
var monster_drop_rows: Dictionary
var weapon_types: Dictionary = {}
var armor_types: Dictionary = {}
var helmet_ids: Dictionary = {}
var weapon_sprites: Dictionary = {}

var combat_passives: Dictionary = {}
var data: Dictionary
var player: Dictionary = {}
# Expedition-only. A recast replaces the entry for that skill, never the equipment totals.
const PhysicalBuff := preload("res://scripts/field_physical_buff.gd")
var physical_buffs: Dictionary[String, PhysicalBuff] = {}
const PetGrowth := preload("res://scripts/pet_growth.gd")
const NpcPets := preload("res://scripts/npc_pets.gd")
const Pets := preload("res://scripts/pet_roster.gd")
var raid := preload("res://scripts/raid.gd").new()
var gear := preload("res://scripts/party_gear.gd").new()
var growth := preload("res://scripts/party_growth.gd").new()
var loot := preload("res://scripts/party_loot.gd").new()
var social := preload("res://scripts/party_social.gd").new()
var log_entries: Array[String] = []
var _textures: Dictionary = {}
var _road_days: Dictionary = {}
var regular_supplies: Dictionary = {}


func _ready() -> void:
	data = JSON.parse_string(FileAccess.get_file_as_string("res://data/sylvaren.json"))
	for skill: Dictionary in data.skills:
		if skill.has("xpBase"):
			combat_passives[skill.id] = skill
	for monster: Dictionary in data.monsters.values():
		var bonus: Dictionary = monster.get("traitBonus", {})
		monster.magicAttack = floori(monster.attributes.int / 4.0) + int(bonus.get("magicAttack", 0))
	sync_monster_resistances(JSON.parse_string(FileAccess.get_file_as_string("res://data/monster_resistances.json")))
	monster_drop_rows = JSON.parse_string(FileAccess.get_file_as_string("res://data/monster_drops.json"))
	var item_ids: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/inventory_item_ids.json"))
	for type: String in data.items:
		var item: Dictionary = data.items[type]
		if item_ids.has(type):
			item.inventoryId = item_ids[type]
		if item.get("itemClass") == "스크롤":
			item.image = SCROLL_ICON
			continue
		if not item.has("inventoryId"):
			continue
		var folder: String = INVENTORY_GEAR.get(item.get("equipmentClass", ""), "Item")
		var icon: String = "SkillBook" if item.has("learnSkill") else item.inventoryId
		item.image = "resource/Sprites/Inventory/%s/%s.png" % [folder, icon]
	assert(data.map.cities.size() == 14 and data.looks.size() == 64)


func texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if not _textures.has(path):
		var resource_path := "res://" + path
		_textures[path] = load(resource_path) if ResourceLoader.exists(resource_path) else null
	return _textures[path]


func portrait(look: int, frame: int = 0) -> AtlasTexture:
	var sprite := AtlasTexture.new()
	sprite.atlas = texture("assets/adventurers.png")
	sprite.region = Rect2(frame * 32, look * 36, 32, 36)
	return sprite


func looks_for(gender: int) -> Array:
	var result := (MALE if gender == 0 else FEMALE).duplicate()
	var first := 20 if gender == 0 else 42
	result.append_array(range(first, first + 22))
	return result


func city(id: int) -> Dictionary:
	for entry: Dictionary in data.map.cities:
		if int(entry.id) == id:
			return entry
	return {}


func sync_monster_resistances(rows: Dictionary) -> void:
	for monster: Dictionary in data.monsters.values():
		var code: String = monster.monsterCode
		var values: Dictionary = rows.get(code, rows.get(MONSTER_CODES.get(code, ""), {}))
		var resistance: Dictionary = monster.get_or_add("magicResistance", {})
		for key: String in MAGIC_ELEMENTS.values():
			resistance[key] = values.get(key, resistance.get(key, 0))


# The sheet still has four required columns. Holy attacks use an independent
# resistance, neutral when absent, without changing that import contract.
func magic_element(school: String) -> String:
	return "holy" if school == "신성 마법" else MAGIC_ELEMENTS.get(school.trim_suffix(" 마법"), "normal")


# Percentage points. Clamp after equipment and accessory bonuses have been added.
func resistance(combat: Dictionary, element: String) -> float:
	return clampf(combat.get("magicResistance", {}).get(element, 0.0), -50.0, 75.0)


func element_multiplier(combat: Dictionary, element: String) -> float:
	return (100.0 - resistance(combat, element)) / 100.0


func sync_inventory_gear(rows: Dictionary) -> void:
	# Keep stable save IDs and slot assignments. Only refresh gear with packaged icons.
	var bonus_keys := {
		"방어력": "defense", "마법방어력": "magicDefense", "마법공격력": "magicAttack",
		"MP": "mpFlat", "최대MP": "mpFlat", "MP재생": "mpRegen", "달리기SP소모": "runSpPercent",
	}
	var bonus_pattern := RegEx.create_from_string(r"^([^+\-\d%]+)([+-]\d+)(%?)$")
	for item: Dictionary in data.items.values():
		var kind: String = item.get("equipmentClass", "")
		var id: String = item.get("inventoryId", "")
		if kind in ["중갑옷", "경갑옷", "투구"]:
			id = str(item.englishName).replace(" ", "")
			var folder := "resource/Sprites/Helmet/" if kind == "투구" else ARMOR_ICONS
			# Some light armors use the first worn frame as their inventory icon.
			if not ResourceLoader.exists("res://" + folder + id + ".png") and (
					kind == "투구" or not ResourceLoader.exists("res://resource/Sprites/Armor/%s/1.png" % id)):
				continue
		elif not INVENTORY_GEAR.has(kind) or id.is_empty():
			continue
		var row: Dictionary = rows.get(id, {})
		if row.get("kind") != kind:
			continue
		if not row.label.is_empty():
			item.name = row.label
		item.merge(row.trade, true)
		if row.has("requirement"):
			item.requirement = row.requirement
		if not row.has("effect"):
			continue
		var bonuses := {}
		for key: String in bonus_keys.values():
			bonuses[key] = 0
		var effects := PackedStringArray()
		for part in str(row.effect).replace("\n", ",").split(",", false):
			var effect := part.strip_edges()
			if effect.is_empty() or effect == "없음":
				continue
			var parsed := bonus_pattern.search(effect.replace(" ", ""))
			var key: String = bonus_keys.get(parsed.get_string(1), "") if parsed else ""
			# Reject the whole effect if a unit is wrong, retaining the last valid bonuses.
			if key.is_empty() or (key == "runSpPercent") != (parsed.get_string(3) == "%"):
				bonuses.clear()
				break
			bonuses[key] += int(parsed.get_string(2))
			effects.append(effect)
		if not bonuses.is_empty():
			item.merge(bonuses, true)
			item.effect = "없음" if effects.is_empty() else ", ".join(effects)


func sync_equipment(weapons: Dictionary, armors: Dictionary, helmets: Dictionary) -> void:
	var types_by_id := {}
	for type: String in data.items:
		var definition: Dictionary = data.items[type]
		types_by_id[str(definition.get("englishName", type)).replace(" ", "")] = type
	weapon_types.clear()
	for id: String in weapons:
		var row: Dictionary = weapons[id]
		var type: String = types_by_id.get(id, id)
		var definition: Dictionary = data.items.get(type, {"category": "equipment", "weaponSheet": true, "englishName": id})
		definition.name = row.label
		definition.image = "resource/Sprites/%s.png" % row.path
		definition.melee = definition.category != "ammo" and row.family not in ["two_bow", "crossbow"]
		if definition.category != "ammo":
			definition.hands = 1 if row.equip_type == 0 else 2
			definition.slots = ["left", "right"] if definition.hands == 1 else ["left"]
			if row.family == "one_shield" or definition.get("shield", false):
				definition.shield = true
				definition.slots = ["right"]
				definition.melee = false
		for key: String in row.get("trade", {}):
			definition[key] = row.trade[key]
		data.items[type] = definition
		weapon_types[id] = type
		weapon_sprites[type] = row
	armor_types.clear()
	helmet_ids.clear()
	for type: String in data.items:
		var definition: Dictionary = data.items[type]
		if not definition.get("equipmentSheet", false):
			continue
		if INVENTORY_GEAR.has(definition.get("equipmentClass", "")):
			continue
		var id := str(definition.englishName).replace(" ", "")
		if definition.get("equipmentClass") == "투구":
			if helmets.has(id):
				helmet_ids[type] = id
				definition.image = "resource/Sprites/Helmet/%s.png" % id
				if helmets[id] != "":
					definition.name = helmets[id]
			else:
				definition.erase("image")
			continue
		var dedicated_icon := ARMOR_ICONS + id + ".png"
		if ResourceLoader.exists("res://" + dedicated_icon):
			definition.image = dedicated_icon
		var sprite: Variant = id if armors.has(id) else armors.find_key(definition.name)
		if sprite == null:
			continue
		armor_types[sprite] = type
		definition.name = armors[sprite]
		if not definition.has("image"):
			definition.image = "resource/Sprites/Armor/%s/1.png" % sprite
			var art := texture(definition.image)
			if art:
				definition.armorIconRegion = Rect2(art.get_image().get_used_rect())
	_sync_worn_helmet()
	_sync_worn_armor()
	sync_monster_drops({})


func monster_weapons(kind: String) -> Array:
	var monster: Dictionary = data.monsters[kind]
	if monster.has("defaultWeapon"):
		return [monster.defaultWeapon]
	return monster.get("weaponPool", [])


func choose_monster_weapon(kind: String, equipped: String) -> String:
	var options := monster_weapons(kind)
	if options.is_empty():
		return ""
	if equipped in options:
		return equipped
	return options[0] if options.size() == 1 else options.pick_random()


func monster_offhand(kind: String, weapon: String) -> String:
	var monster: Dictionary = data.monsters[kind]
	if data.items.get(weapon, {}).get("kind") == "bow":
		return ""
	return monster.get("offhand", monster.get("defaultShield", ""))


# Each spawn keeps its own totals. Never add bonuses to the shared species data.
func monster_stats(kind: String, weapon: String) -> Dictionary:
	var base: Dictionary = data.monsters[kind]
	var offhand := monster_offhand(kind, weapon)
	if data.items.get(weapon, {}).get("kind") == "bow":
		offhand = "arrow"
	if weapon.is_empty() and offhand.is_empty() and not base.has("armor") and not base.has("helmet") and not base.has("gloves"):
		return base
	var result := base.duplicate()
	var armor: String = armor_types.get(base.get("armor", ""), "")
	var helmet: Variant = helmet_ids.find_key(base.get("helmet", ""))
	for id: Variant in [weapon, offhand, armor, helmet, base.get("gloves", "")]:
		if not id:
			continue
		var item: Dictionary = data.items[id]
		result.damage += int(item.get("attack", 0))
		for key in ["defense", "magicAttack", "magicDefense"]:
			result[key] += int(item.get(key, 0))
	return result


func _sync_worn_armor() -> void:
	if player.has("appearance"):
		var sprite: Variant = armor_types.find_key(item_at_slot("body").get("type", ""))
		player.appearance.armor = sprite if sprite != null else "Shirt"


func _sync_worn_helmet() -> void:
	if player.has("appearance"):
		player.appearance.helmet = helmet_ids.get(item_at_slot("head").get("type", ""), "")


func npc_roster(city_id := 0) -> Array[Dictionary]:
	# Take a local snapshot once when opening the square. Filtering and scrolling
	# work on these references without copying portraits, equipment or stats.
	var residents: Array[Dictionary] = []
	var travelling := social.human_ids() if city_id else []
	var towns: Dictionary = player.get("npcCities", {})
	for group: Array in [data.npcs, player.get("randomNpcs", [])]:
		for npc: Dictionary in group:
			var town := int(player.city) if npc.id in travelling else int(towns.get(npc.id, npc.city))
			if city_id and city_id != town:
				continue
			if town == int(npc.city):
				residents.append(gear.resolve(npc))
			else:
				var moved := gear.resolve(npc).duplicate()
				moved.city = town
				residents.append(moved)
	return residents


# Build this once for the open square, including only the visible city's parties.
func npc_party_index(residents: Array) -> Dictionary:
	var local := {}
	for npc: Dictionary in residents:
		local[npc.id] = npc
	var index := {}
	for ids: Array in player.get("npcParties", []):
		if not local.has_all(ids):
			continue
		var members := []
		for id: String in ids:
			members.append(local[id])
			index[id] = members
	return index


func npc_party_name(party: Array) -> String:
	return "%s 파티" % party[0].name if not party.is_empty() else ""


# Individual invitations never take the leader or a member out of a fixed party.
func can_invite_npc(id: String) -> bool:
	return social.offer({"id":id}).ok


func npc_is_solo(id: String) -> bool:
	for ids: Array in player.get("npcParties", []):
		if id in ids:
			return false
	return true


func start(identity: Dictionary, city_id: int, world_seed := RandomNumberGenerator.new().seed) -> void:
	var weapon_id := str(identity.weapon.get("path", "")).get_file()
	var weapon_type: String = weapon_types.get(weapon_id, "")
	var kind: String = data.items.get(weapon_type, {}).get("kind", "sword")
	var template: Dictionary = data.templates.get(kind, data.templates.sword)
	physical_buffs.clear()
	player = template.duplicate(true)
	player.satiety = MAX_SATIETY
	player.explorationSeconds = 0.0
	player.explorationPoints = 0
	player.difficulty = IRONMAN if identity.get("difficulty") == IRONMAN else NORMAL
	player.potionSlots = {}
	_init_markets()
	player.items = []
	player.appearance = identity.duplicate(true)
	player.appearance.erase("difficulty")
	player.appearance.armor = "Shirt"
	player.name = str(identity.name).strip_edges()
	if player.name.is_empty():
		player.name = "모험가"
	for key: String in ["age", "gender", "attributes"]:
		player[key] = player.appearance[key]
	player.startingWeapon = weapon_type
	for original: Dictionary in template.items:
		var type: String = original.type
		match original.get("slot", ""):
			"left": type = weapon_type
			"body": type = "shirt"
		if type.is_empty():
			continue
		if original.has("slot"):
			var equipped := _new_item(type)
			equipped.slot = original.slot
			equipped.quantity = int(original.get("quantity", 1))
			player.items.append(equipped)
		else:
			add_item(type)
	_sync_worn_helmet()
	CombatActivity.ensure(player, data.items)
	player.city = city_id
	player.start_city = city_id
	_prepare_residents(world_seed)
	player.adventurerRank = ""
	player.visits = [city_id]
	log_entries.clear()
	var maximum := stats()
	for resource: String in ["hp", "sp", "mp", "actionPoints"]:
		player[resource] = maximum[resource]
	record("%s에서 모험을 시작했습니다." % city(city_id).name)
	add_activity("explore", "모험 시작", city(city_id).name)


# v318 uses a movement rating of 100 for 150 world pixels per second.
func field_walk_speed(agility: float, rating_bonus := 0.0) -> float:
	var rating := minf(200, 100 + floorf(maxf(0, agility) / 10) * 5)
	return (rating + rating_bonus) * 1.5


func npc_weapon_sprite(type: String) -> Dictionary:
	# The jade staff is wearable only by NPCs. Don't add it to player shops.
	return weapon_sprites.get(type, NPC_JADE_STAFF if type == "jade_staff" else {})


func _attacking_hand(item: Dictionary, sprite: Dictionary) -> Dictionary:
	if sprite.is_empty() or sprite.family == "one_shield":
		return {}
	var definition: Dictionary = data.items[item.type]
	if definition.get("category") == "ammo" or definition.get("shield", false):
		return {}
	return item


func attack_weapon(slot: String) -> Dictionary:
	var item := item_at_slot(slot)
	return _attacking_hand(item, weapon_sprites.get(item.get("type", ""), {}))


func unarmed() -> bool:
	return attack_weapon("left").is_empty() and attack_weapon("right").is_empty()


func dual_wielding() -> bool:
	return not attack_weapon("right").is_empty() and not attack_weapon("left").is_empty()


func _weapon_power(item: Dictionary, strength: float, agility: float, progress: Dictionary) -> float:
	var share: int = STRENGTH_SHARE.get(npc_weapon_sprite(item.type).family, 5)
	var weapon: Dictionary = data.items[item.type]
	var bonus := passive_percent(weapon.get("kind", ""), progress)
	var base := float(weapon.get("attack", 0)) * (100 + bonus) / 100.0
	return base + (strength * share + agility * (10 - share)) / 40.0


func attack_power(totals: Dictionary, slot: String) -> float:
	return totals.get("offhandAttack", totals.attack) if slot == "right" else totals.attack


# One entry per actual attack. Shields and ammunition contribute only as equipment.
func attack_spec(totals: Dictionary, slot: String, item: Dictionary) -> Dictionary:
	var weapon: Dictionary = UNARMED if item.is_empty() else data.items[item.type]
	var interval := float(weapon.get("attackInterval", 0.42))
	if totals.has("offhandAttack"):
		interval *= DUAL_INTERVAL_FACTOR
	return {"slot":slot, "type":item.get("type", ""), "kind":weapon.get("kind", ""),
		"power":attack_power(totals, slot), "interval":maxf(0.001, interval),
		"spCost":int(weapon.get("spCost", 0)), "stunChance":float(weapon.get("stunChance", 0))}


func npc_stats(npc: Dictionary) -> Dictionary:
	var items := []
	var hands := {}
	for slot: String in npc.equipment:
		var type: String = npc.equipment[slot]
		if not data.items.has(type):
			continue
		var item := {"slot":slot, "type":type}
		if npc.get("equipmentOptions", {}).has(slot):
			item.options = npc.equipmentOptions[slot]
		items.append(item)
		if slot in ["left", "right"]:
			hands[slot] = _attacking_hand(item, npc_weapon_sprite(type))
	var left: Dictionary = hands.get("left", {})
	var right: Dictionary = hands.get("right", {})
	# NPC passives use the player's level schema but never the player's levels or hunger.
	var progress: Dictionary = npc.get("passives", {})
	var totals := _stats_for(npc.attributes, items, left, right, progress, FED)
	totals.attacks = []
	if not left.is_empty() or right.is_empty():
		totals.attacks.append(attack_spec(totals, "left", left))
	if not right.is_empty():
		totals.attacks.append(attack_spec(totals, "right", right))
	totals.passives = progress.duplicate(true)
	if aura_unlocked(npc.attributes):
		totals.passives.get_or_add("aura", {"level": 0, "xp": 0})
	else:
		totals.passives.erase("aura")
	return totals


func attack_text(totals: Dictionary) -> String:
	var text := str(floori(totals.attack))
	if totals.has("offhandAttack"):
		text += " / " + str(floori(totals.offhandAttack))
	return text


func defense_passive(item: Dictionary) -> String:
	if item.get("shield", false):
		return "shield"
	match item.get("equipmentClass"):
		"경갑옷": return "light_armor"
		"중갑옷": return "heavy_armor"
	return ""


func _accessory_bonuses(items: Array = player.get("items", [])) -> Dictionary:
	var bonuses := {"str": 0.0, "agi": 0.0, "int": 0.0, "attack": 0.0, "defense": 0.0,
		"magicAttack": 0.0, "magicDefense": 0.0, "movementSpeed": 0.0, "runCost": 0.0,
		"end": 0.0, "spRegen": 0.0, "luk": 0.0, "criticalChance": 0.0,
		"criticalRate": 0.0, "discovery": 0.0}
	for item: Dictionary in items:
		if not item.has("slot") or not item.has("options"):
			continue
		var definition: Dictionary = data.items[item.type]
		if definition.get("equipmentClass") in ["목걸이", "반지"]:
			for option: Dictionary in item.get("options", []):
				bonuses[option.id] = bonuses.get(option.id, 0.0) + float(option.value)
	return bonuses


# The sheet's drop rates are the baseline at 5 LUK (10 discovery).
func luck_stats(bonuses: Dictionary = _accessory_bonuses(), attributes: Dictionary = player.get("attributes", {})) -> Dictionary:
	var luck := float(attributes.get("luk", 5)) + float(bonuses.luk)
	var agility := float(attributes.get("agi", 5)) + float(bonuses.agi)
	var discovery := maxf(0, luck * 2 + bonuses.discovery)
	return {
		"criticalChance": clampf(5 + (luck - 5) * 0.5 + bonuses.criticalChance, 0, 30),
		"criticalRate": clampf(150 + floorf(agility / 4) + bonuses.criticalRate, 100, 250),
		"discovery": discovery,
		"dropBonus": discovery_bonus(discovery),
	}


func stats(attributes: Dictionary = player.attributes) -> Dictionary:
	var totals := _stats_for(attributes, player.items, attack_weapon("left"), attack_weapon("right"), player.get("skills", {}), satiety_status())
	if not physical_buffs.is_empty():
		PhysicalBuff.apply_strongest(totals, physical_buffs)
	return totals


# Preview the starting loadout without changing an existing save or rolling city stock.
func creator_stats(attributes: Dictionary, weapon: Dictionary) -> Dictionary:
	var type: String = weapon_types.get(str(weapon.get("path", "")).get_file(), "")
	var left := {} if type.is_empty() else {"type": type, "slot": "left"}
	var items := [{"type": "shirt", "slot": "body"}]
	if not left.is_empty():
		items.append(left)
		if data.items[type].get("kind") == "bow":
			items.append({"type": "arrow", "slot": "right"})
	return _stats_for(attributes, items, left, {}, {}, FED)


func satiety_status() -> Dictionary:
	var value := int(player.get("satiety", MAX_SATIETY))
	return STARVING if value <= 0 else (HUNGRY if value <= 30 else FED)


func _stats_for(a: Dictionary, items: Array, left: Dictionary, right: Dictionary, progress: Dictionary, condition: Dictionary) -> Dictionary:
	var dual := not left.is_empty() and not right.is_empty()
	var bonuses := _accessory_bonuses(items)
	var result := {
		"hp": int(a.vit) * 4, "sp": int(a.end) * 4, "mp": int(a["for"]) * 4,
		"actionPoints": 100 + floori(float(a.vit) / 10),
		"runSpPercent": -float(bonuses.runCost), "mpRegen": 0, "mpFlat": 0,
		"magicResistance": {},
		"attack": 0.0, "defense": 0.0, "magicAttack": 0.0, "magicDefense": 0,
	}
	for item: Dictionary in items:
		if not item.has("slot"):
			continue
		var definition: Dictionary = data.items[item.type]
		for element: String in definition.get("magicResistance", {}):
			result.magicResistance[element] = result.magicResistance.get(element, 0.0) + definition.magicResistance[element]
		# Split only attacking hands. Ammo and other equipment still grant their usual bonuses.
		if (item.slot != "left" or left.is_empty()) and (item.slot != "right" or right.is_empty()):
			result.attack += int(definition.get("attack", 0))
		var percent := passive_percent(defense_passive(definition), progress)
		result.defense += float(definition.get("defense", 0)) * (100 + percent) / 100.0
		if item.slot == "body":
			result.runSpPercent += int(definition.get("runSpPercent", 0))
		for key: String in ["magicAttack", "magicDefense", "mpRegen", "mpFlat"]:
			result[key] += int(definition.get(key, 0))
		for pair: Array in [["hp", "hpFlat"], ["sp", "spFlat"]]:
			result[pair[0]] += int(definition.get(pair[1], 0))
	var strength: float = a.str + bonuses.str
	# The starting 5 STR already accounts for the base allowance.
	result.capacityKg = capacity_kg(strength)
	var agility: float = a.agi + bonuses.agi
	for element: String in MAGIC_ELEMENTS.values():
		result.magicResistance[element] = result.magicResistance.get(element, 0.0) + bonuses.get(element + "Resistance", 0.0)
	result.accessoryBonuses = bonuses
	result.merge(luck_stats(bonuses, a))
	result.defense += bonuses.defense
	result.magicDefense += bonuses.magicDefense
	result.magicAttack += bonuses.magicAttack + maxf(0, a["int"] + bonuses["int"] - 5) / 4.0
	result.attack += bonuses.attack
	if dual:
		result.offhandAttack = result.attack + _weapon_power(right, strength, agility, progress)
	if left.is_empty() and right.is_empty():
		result.attack = 1 + floori(strength / 10) + bonuses.attack
	else:
		result.attack += _weapon_power(right if left.is_empty() else left, strength, agility, progress)
	result.walkSpeed = field_walk_speed(agility, bonuses.movementSpeed)
	# Round the final per-second rate once. The field integrates it over elapsed time.
	result.runSpCost = maxi(0, roundi(12.0 * (100.0 + result.runSpPercent) * (100 + condition.run) / 10000.0))
	result.naturalRegen = condition.natural
	result.mp += result.mpFlat
	result.mpRegen = clampi(result.mpRegen, 0, 3) if condition.natural else 0
	result.sp += int(bonuses.end * 4)
	result.spRecoveryPerSecond = maxf(0, 7 + 0.2 * (a.end + bonuses.end) + bonuses.spRegen)
	result.spRecoveryPerSecond *= (100 - condition.spLoss) / 100.0
	result.spExhaustionThreshold = minf(result.sp * 0.5, 12)
	return result


func item_at_slot(slot: String) -> Dictionary:
	for item: Dictionary in player.items:
		if item.get("slot") == slot:
			return item
	return {}


# Local hand-ins must bring new stock to the town. Older stacks and loot
# have no purchases from the requesting market to exclude.
func _available_units(item: Dictionary, exclude_city: int) -> int:
	var count := int(item.get("quantity", 1))
	if exclude_city > 0 and item.has("importPurchases"):
		count -= int(item.importPurchases.get(str(exclude_city), 0))
	return count


func quantity(type: String, exclude_city := 0) -> int:
	var total := 0
	for item: Dictionary in player.items:
		if item.type == type and not item.has("slot"):
			total += _available_units(item, exclude_city)
	return total


func is_potion(type: String) -> bool:
	return data.items.get(type, {}).get("itemClass") == "물약"


func take_health_potion(type: String) -> int:
	if not is_potion(type) or data.items[type].heal != "hp" or consumable_remaining(type) > 0:
		return 0
	for item: Dictionary in player.items:
		if item.type == type and not item.has("slot") and int(item.get("quantity", 1)) > 0:
			player.get_or_add("potionCooldowns", {})["hp"] = POTION_COOLDOWN
			_consume_one(item)
			return int(data.items[type].amount)
	return 0


func is_quick_consumable(type: String) -> bool:
	var definition: Dictionary = data.items.get(type, {})
	return is_potion(type) or (definition.get("category") == "consumable" and definition.has("satiety"))


# Preserve the existing save keys. Food shares one timer, independent of HP and MP.
func consumable_remaining(type: String) -> float:
	var definition: Dictionary = data.items.get(type, {})
	var group: String = "food" if definition.has("satiety") else definition.get("heal", "")
	return player.get("potionCooldowns", {}).get(group, 0.0)


func tick_consumables(delta: float) -> void:
	if not player.has("potionCooldowns"):
		return
	var timers: Dictionary = player.potionCooldowns
	for resource: String in timers:
		var left := float(timers[resource]) - delta
		timers[resource] = 0.0 if left <= 0.000001 else left


func assign_consumable(key: String, type: String) -> bool:
	if key not in CONSUMABLE_KEYS or not is_quick_consumable(type) or quantity(type) == 0:
		return false
	player.potionSlots[key] = type
	return true


func _restore_consumable_slots() -> void:
	var saved: Variant = player.get("potionSlots", {})
	player.potionSlots = {}
	if not saved is Dictionary:
		return
	for index in CONSUMABLE_KEYS.size():
		var key: String = CONSUMABLE_KEYS[index]
		var type: Variant = saved.get(key)
		if index < 2 and not saved.has(key):
			# Q/E overrides the older explicit HP/MP record. Never auto-equip by resource.
			var old: Variant = saved.get(["hp", "mp"][index])
			type = saved.get(["Q", "E"][index], old.get("type", "") if old is Dictionary and not old.get("auto", false) else "")
		if type is String and is_quick_consumable(type):
			player.potionSlots[key] = type


func bag_item_at(at: Vector2i) -> Dictionary:
	for item: Dictionary in player.items:
		if not item.has("slot") and int(item.x) == at.x and int(item.y) == at.y:
			return item
	return loot.cell(at)


func can_place(item: Dictionary, at: Vector2i) -> bool:
	if not Rect2i(0, 0, BAG_SIDE, BAG_SIDE).has_point(at):
		return false
	var other := bag_item_at(at)
	return other.is_empty() or is_same(other, item)


func first_fit(item: Dictionary) -> Vector2i:
	for y in range(BAG_SIDE):
		for x in range(BAG_SIDE):
			var at := Vector2i(x, y)
			if can_place(item, at):
				return at
	return Vector2i(-1, -1)


func can_move(item: Dictionary, at: Vector2i) -> bool:
	if not _owns(item) or item.has("slot"):
		return false
	if can_place(item, at):
		return true
	var target := bag_item_at(at)
	return not target.has("shared") and target.get("type") == item.type and data.items[item.type].category != "equipment" and int(target.get("quantity", 1)) < STACK_LIMIT


func move_item(item: Dictionary, at: Vector2i) -> bool:
	if not can_move(item, at):
		return false
	var target := bag_item_at(at)
	if not target.is_empty() and not is_same(target, item):
		var amount := mini(int(item.get("quantity", 1)), STACK_LIMIT - int(target.get("quantity", 1)))
		_transfer_purchases(item, amount, target)
		target.quantity = int(target.get("quantity", 1)) + amount
		item.quantity = int(item.get("quantity", 1)) - amount
		if item.quantity == 0:
			remove_item(item)
	else:
		item.x = at.x
		item.y = at.y
	return true


func _new_item(type: String) -> Dictionary:
	var item := {"type": type, "quantity": 1}
	var durability := int(data.items[type].get("maxDurability", 0))
	if durability > 0:
		item.durability = durability
	return item


# Unread events belong to the current save. Character growth is a live condition.
func has_personal_notice(section: String) -> bool:
	if section == "companions" and (PetGrowth.available() or not loot.pending().is_empty()):
		return true
	if section == "character":
		return not growth.ready_members().is_empty()
	return player.get("unread", {}).has(section)


func mark_unread(section: String) -> void:
	if not player.get("unread", {}).has(section) and section != "character":
		player.get_or_add("unread", {})[section] = true
		personal_notice_changed.emit(section)


func mark_read(section: String) -> void:
	if player.get("unread", {}).erase(section):
		personal_notice_changed.emit(section)


func add_item(type: String) -> bool:
	if not data.items.has(type) or weight_capacity(type) < 1:
		return false
	if data.items[type].category != "equipment":
		for existing: Dictionary in player.items:
			if existing.type == type and not existing.has("slot") and int(existing.get("quantity", 1)) < STACK_LIMIT:
				existing.quantity = int(existing.get("quantity", 1)) + 1
				return true
	var item := _new_item(type)
	var at := first_fit(item)
	if at.x < 0:
		return false
	item.x = at.x
	item.y = at.y
	player.items.append(item)
	return true


# Apply the limit to the finished inventory. A failed craft cannot spend ingredients.
func craft_item(product: String, materials: Dictionary) -> String:
	var before: Array = player.items.duplicate(true)
	for type: String in materials:
		for unit in range(materials[type]):
			if not consume_type(type):
				player.items = before
				return "제작 재료가 부족합니다."
	if add_item(product):
		return ""
	var reason := bag_failure(product)
	player.items = before
	return reason


func _owns(item: Dictionary) -> bool:
	return player.items.any(func(existing): return is_same(existing, item))


func _consume_one(item: Dictionary, exclude_city := 0) -> void:
	if int(item.get("quantity", 1)) > 1:
		_transfer_purchases(item, 1, {}, exclude_city)
		item.quantity -= 1
	else:
		remove_item(item)


func discard(item: Dictionary, whole_stack: bool) -> bool:
	if not _owns(item) or item.has("slot"):
		return false
	if whole_stack:
		remove_item(item)
	else:
		_consume_one(item)
	return true


func remove_item(item: Dictionary) -> void:
	for index in range(player.items.size()):
		if is_same(player.items[index], item):
			player.items.remove_at(index)
			return


func consume_type(type: String, exclude_city := 0) -> bool:
	for item: Dictionary in player.items:
		if item.type == type and not item.has("slot") and _available_units(item, exclude_city) > 0:
			_consume_one(item, exclude_city)
			return true
	return false


# Books may appear on the item sheet before their combat skills are available.
func is_pending_skillbook(definition: Dictionary) -> bool:
	return definition.has("learnSkill") and not data.active.has(definition.learnSkill)


func use_item(item: Dictionary) -> bool:
	if not _owns(item):
		return false
	var definition: Dictionary = data.items[item.type]
	var learned: String = definition.get("learnSkill", "")
	if not learned.is_empty():
		if item.has("slot") or is_pending_skillbook(definition) or player.activeSkills.has(learned):
			return false
		player.activeSkills.append(learned)
		var free_slot: int = player.quickSlots.find(null)
		if learned != "dash" and free_slot >= 0:
			player.quickSlots[free_slot] = "skill:" + learned
		_consume_one(item)
		practice("reading", 1)
		record("%s 기술을 배웠습니다." % data.active[learned].name)
		return true
	if definition.has("satiety") and not item.has("slot"):
		var max_ap := int(stats().actionPoints)
		var ap := mini(max_ap, int(player.actionPoints) + int(definition.get("amount", 0)))
		var food := mini(MAX_SATIETY, int(player.satiety) + int(definition.satiety))
		if (ap == player.actionPoints and food == player.satiety) or consumable_remaining(item.type) > 0:
			return false
		player.actionPoints = ap
		player.satiety = food
		player.get_or_add("potionCooldowns", {})["food"] = FOOD_COOLDOWN
		_consume_one(item)
		return true
	var resource: String = definition.get("heal", "")
	if resource in ["action", "ap"]:
		resource = "actionPoints"
	if not resource in ["hp", "sp", "mp", "actionPoints"] or item.has("slot"):
		return false
	var maximum: int = stats()[resource]
	if player[resource] >= maximum or consumable_remaining(item.type) > 0:
		return false
	if is_potion(item.type):
		player.get_or_add("potionCooldowns", {})[resource] = POTION_COOLDOWN
	player[resource] = mini(maximum, int(player[resource]) + int(definition.get("amount", 0)))
	_consume_one(item)
	return true


func meets_requirements(definition: Dictionary, attributes: Dictionary) -> bool:
	var requirement: String = str(definition.get("requirement", "없음"))
	if requirement not in ["없음", "0", ""]:
		for part in requirement.replace("，", ",").split(","):
			var parsed := _requirement_parser.search(part.strip_edges())
			if parsed == null:
				return false
			for attribute: Array in data.attributes:
				if attribute[1] == parsed.get_string(1) and int(attributes[attribute[0]]) < int(parsed.get_string(2)):
					return false
	return true


func equip(item: Dictionary) -> bool:
	if not _owns(item):
		return false
	var definition: Dictionary = data.items[item.type]
	if definition.get("equipmentClass") == "투구" and not helmet_ids.has(item.type):
		return false
	var slot := gear.target_slot(player.items, definition, player.attributes)
	if slot.is_empty() or item.has("slot"):
		return false
	var previous := item_at_slot(slot)
	var old_position := Vector2i(int(item.x), int(item.y))
	item.slot = slot
	var offhand := item_at_slot("right")
	if not gear.releases_offhand(slot, definition, offhand):
		offhand = {}
	var displaced: Array[Dictionary] = []
	for old: Dictionary in [previous, offhand]:
		if old.is_empty():
			continue
		var at := first_fit(old)
		if at.x < 0:
			for moved: Dictionary in displaced:
				moved.slot = moved.get("_return_slot")
				moved.erase("_return_slot")
			item.erase("slot")
			item.x = old_position.x
			item.y = old_position.y
			return false
		old["_return_slot"] = old.slot
		old.erase("slot")
		old.x = at.x
		old.y = at.y
		displaced.append(old)
	for moved: Dictionary in displaced:
		moved.erase("_return_slot")
	clamp_resources()
	return true


func arrow_count() -> int:
	return int(item_at_slot("right").get("quantity", 0)) if item_at_slot("right").get("type") == "arrow" else 0


func consume_arrow() -> bool:
	var arrows := item_at_slot("right")
	if arrows.get("type") != "arrow" or int(arrows.get("quantity", 0)) < 1:
		return false
	arrows.quantity -= 1
	if int(arrows.quantity) == 0:
		remove_item(arrows)
	return true


func unequip(item: Dictionary) -> bool:
	if not _owns(item) or not item.has("slot"):
		return false
	var at := first_fit(item)
	if at.x < 0:
		return false
	var prior_slot: String = item.slot
	item.erase("slot")
	item.x = at.x
	item.y = at.y
	var offhand := item_at_slot("right")
	if prior_slot == "left" and offhand.get("type") == "arrow":
		var arrow_position := first_fit(offhand)
		if arrow_position.x < 0:
			item.slot = prior_slot
			return false
		offhand.erase("slot")
		offhand.x = arrow_position.x
		offhand.y = arrow_position.y
	clamp_resources()
	return true


func clamp_resources() -> void:
	_sync_worn_helmet()
	if player.has("appearance"):
		player.appearance.weapon = weapon_sprites.get(item_at_slot("left").get("type", ""), {})
		_sync_worn_armor()
	var maximum := stats()
	for resource: String in maximum:
		if resource in ["hp", "sp", "mp", "actionPoints"]:
			player[resource] = clampi(int(player[resource]), 0, maximum[resource])


func city_reputation(city_id: int) -> Dictionary:
	var value := clampi(int(player.cityReputation.get(str(city_id), 0)), 0, 99999)
	for tier: Dictionary in data.reputation:
		if value >= int(tier.min) and value <= int(tier.max):
			return {"value": value, "stage": int(tier.stage), "grades": tier.grades}
	return {"value": value, "stage": 1, "grades": data.reputation[0].grades}


func stock(merchant: String) -> Array[String]:
	if not data.merchants.has(merchant):
		return []
	var place: String = data.merchants[merchant]
	var reputation := city_reputation(int(player.city))
	var result: Array[String] = []
	var imports: Array[String] = []
	for id: String in data.items:
		var definition: Dictionary = data.items[id]
		if INVENTORY_GEAR.has(definition.get("equipmentClass", "")) and not definition.has("inventoryId"):
			continue
		if definition.get("equipmentClass") == "투구" and not helmet_ids.has(id):
			continue
		if definition.get("weaponSheet", false) and not weapon_types.values().has(id):
			continue
		if not definition.has("price") or str(definition.get("saleLocation", "")) != place:
			continue
		if merchant == "market":
			# City supplies stay available at every rank. A specialty may be
			# ordinary stock elsewhere (e.g. olive oil in Tyrone and Elcar).
			var required := int(definition.get("marketReputation", {}).get(str(player.city), 0))
			if reputation.value < required:
				continue
		elif not reputation.grades.has(definition.get("grade")):
			continue
		if definition.get("pricePending", false) or definition.get("saleCityPending", false):
			continue
		if not _city_sells(definition, int(player.city)):
			if merchant == "market" and id in player.marketImports[str(player.city)] and market_count(id) > 0:
				imports.append(id)
			continue
		if merchant != "market" or market_count(id) > 0:
			result.append(id)
	result.append_array(imports)
	return result


func _city_sells(definition: Dictionary, city_id: int, as_import := false) -> bool:
	var raw: String = str(definition.get("saleCity", "0")).replace("、", ",").replace(" ", ",")
	if raw == "없음":
		return false
	var includes_city := false
	var all_cities := false
	var has_positive := false
	var excluded := false
	for entry in raw.split(",", false):
		if not entry.is_valid_int():
			continue
		var id_in_rule := int(entry)
		includes_city = includes_city or id_in_rule == city_id
		all_cities = all_cities or id_in_rule == 0
		has_positive = has_positive or id_in_rule > 0
		excluded = excluded or id_in_rule == -city_id
	return not excluded and (as_import or includes_city or all_cities or not has_positive)


func is_trade_good(type: String) -> bool:
	var info: Dictionary = data.items.get(type, {})
	return (info.get("saleLocation") == "시장" and info.get("saleCity") != "없음"
			and info.has("price") and not info.get("pricePending", false)
			and not info.get("saleCityPending", false))


# Only ordinary supplies can travel. Local specialties retain their reputation gates.
func _index_regular_supplies() -> Array[String]:
	var supplies: Array[String] = []
	for town: Dictionary in data.map.cities:
		regular_supplies[str(int(town.id))] = []
	for type: String in data.items:
		if not is_trade_good(type):
			continue
		var item: Dictionary = data.items[type]
		for town: Dictionary in data.map.cities:
			var id := int(town.id)
			if _city_sells(item, id) and int(item.get("marketReputation", {}).get(str(id), 0)) == 0:
				regular_supplies[str(id)].append(type)
				if type not in supplies:
					supplies.append(type)
	return supplies


# Save the opening stock for every city, including goods still locked by reputation.
# Loading an older save or adding goods only populates missing entries, never sold-out ones.
func _init_markets() -> void:
	var markets: Dictionary = player.get_or_add("marketStock", {})
	var imports: Dictionary = player.get_or_add("marketImports", {})
	var supplies := _index_regular_supplies()
	var rng := RandomNumberGenerator.new()
	player.get_or_add("caravans", [])
	player.get_or_add("caravanLast", {})
	player.get_or_add("caravanRng", rng.state)
	for town: Dictionary in data.map.cities:
		var city_id := int(town.id)
		var key := str(city_id)
		var quantities: Dictionary = markets.get_or_add(key, {})
		if not imports.has(key):
			var pool: Array[String] = []
			for type in supplies:
				# For pre-import saves, offer existing small lots without changing their stock.
				var available := int(quantities.get(type, 1))
				if available > 0 and available <= IMPORT_STOCK_MAX:
					pool.append(type)
			pool.shuffle()
			var limit := rng.randi_range(4, 6)
			imports[key] = _valid_imports(pool, city_id).slice(0, limit)
		else:
			imports[key] = _valid_imports(imports[key], city_id)
		for type: String in data.items:
			if quantities.has(type) or not is_trade_good(type):
				continue
			var local := _city_sells(data.items[type], city_id)
			if local:
				quantities[type] = rng.randi_range(100, 200)
			else:
				quantities[type] = rng.randi_range(1, IMPORT_STOCK_MAX if type in imports[key] else 20)


# Import listings may override a production list, never an explicit city ban.
func _valid_imports(listings: Array, city_id: int) -> Array[String]:
	var valid: Array[String] = []
	for type: String in listings:
		if not is_trade_good(type):
			continue
		var item: Dictionary = data.items[type]
		if _city_sells(item, city_id) or int(item.get("marketReputation", {}).get(str(city_id), 0)) > 0:
			continue
		if _city_sells(item, city_id, true):
			valid.append(type)
	return valid


func _update_monthly_markets(observer: int) -> void:
	for town: Dictionary in data.map.cities:
		var id := str(int(town.id))
		var quantities: Dictionary = player.marketStock[id]
		var arrivals: Array[String] = []
		var first_item := ""
		for type: String in quantities:
			var count := int(quantities[type])
			if not is_trade_good(type):
				continue
			if type in player.marketImports[id]:
				# Listed imports have their own demand, including above the local target.
				quantities[type] = maxi(0, count - maxi(5, roundi(count * 0.10)))
				continue
			if count > SUPPLY_STOCK_TARGET:
				var surplus := count - SUPPLY_STOCK_TARGET
				quantities[type] = count - maxi(1, roundi(surplus * MONTHLY_SURPLUS_CONSUMPTION))
				continue
			if count == SUPPLY_STOCK_TARGET or type not in regular_supplies[id]:
				continue
			var delivery := 60 if count < 50 else (40 if count < 100 else 20)
			quantities[type] = mini(SUPPLY_STOCK_TARGET, count + delivery)
			if observer == int(town.id):
				if first_item.is_empty():
					first_item = type
				arrivals.append("%s %d개" % [data.items[type].name, quantities[type] - count])
		if not arrivals.is_empty():
			add_activity("delivery", "정기 물자 보충", "%s 시장에 %s 입고" % [town.name, ", ".join(arrivals)], 0, first_item)


func market_count(type: String) -> int:
	return int(player.marketStock[str(player.city)].get(type, 0))


# Buying and selling across the same stock levels must quote identical whole shillings.
func market_unit_price(type: String, buying: bool, offset := 0) -> int:
	if not is_trade_good(type):
		return 0
	return price_at_stock(type, market_count(type), buying, offset)


func price_at_stock(type: String, count: int, buying: bool, offset: int) -> int:
	var midpoint := maxf(0.0, count + (-1 if buying else 1) * (offset + 0.5))
	var value := float(data.items[type].price) * (0.40 + 70.5 / (30.0 + midpoint))
	return maxi(1, floori(value))


func capacity_kg(strength: float) -> float:
	return BASE_CAPACITY_KG + maxf(0.0, strength - 5.0)


# Quantize each unit once. Compare whole tenths so exactly filling a bag is legal.
func _unit_tenths(type: String) -> int:
	return roundi(float(data.items.get(type, {}).get("weight", 0.0)) * 10)


func _carried_tenths() -> int:
	var tenths := loot.shared_weight("player")
	for item: Dictionary in player.items:
		tenths += _unit_tenths(item.type) * int(item.get("quantity", 1))
	return tenths


func carried_weight_kg() -> float:
	return _carried_tenths() / 10.0


func weight_capacity(type: String) -> int:
	var limit := capacity_kg(player.attributes.str + _accessory_bonuses().str)
	var remaining := roundi(limit * 10) - _carried_tenths()
	var unit := _unit_tenths(type)
	if remaining < 0:
		return 0
	@warning_ignore("integer_division")
	return remaining / unit if unit > 0 else STACK_LIMIT


func bag_failure(type: String) -> String:
	return WEIGHT_LIMIT_MESSAGE if weight_capacity(type) == 0 else "가방에 빈 공간이 부족합니다."


func _bag_capacity(type: String) -> int:
	var space := (BAG_SIDE * BAG_SIDE - loot.slot_count()) * STACK_LIMIT
	for item: Dictionary in player.items:
		if not item.has("slot"):
			space -= int(item.get("quantity", 1)) if item.type == type else STACK_LIMIT
	return space


# Entry i is the total for i+1 units. The slider and settlement share the same quote.
func market_totals(item: Dictionary, buying: bool, limit := STACK_LIMIT) -> Array[int]:
	var totals: Array[int] = []
	var type: String = item.get("type", "")
	if not is_trade_good(type) or limit < 1:
		return totals
	if buying:
		if type not in stock("market"):
			return totals
		limit = mini(limit, mini(market_count(type), _bag_capacity(type)))
		limit = mini(limit, weight_capacity(type))
	else:
		if item.has("slot") or not _owns(item):
			return totals
		limit = mini(limit, int(item.get("quantity", 1)))
	var total := 0
	for i in limit:
		total += market_unit_price(type, buying, i)
		if buying and total > player.gold:
			break
		totals.append(total)
	return totals


# Only listed imports can be requested locally. Preserve their purchase city
# when different purchases and existing goods share one stack.
func _valid_purchases(item: Dictionary) -> bool:
	if item.has("importPurchases"):
		if not item.importPurchases is Dictionary or not _number(item.get("quantity")):
			return false
		var units := 0
		for key: Variant in item.importPurchases:
			var lot: Variant = item.importPurchases[key]
			if not key is String or not key.is_valid_int() or not _number(lot) or lot <= 0 or lot != int(lot):
				return false
			units += int(lot)
		if units > int(item.quantity):
			return false
	return true


func _record_import(stack: Dictionary, city_id: String, amount: int) -> void:
	var lots: Dictionary = stack.get_or_add("importPurchases", {})
	lots[city_id] = int(lots.get(city_id, 0)) + amount


func _transfer_purchases(stack: Dictionary, count: int, target := {}, exclude_city := 0) -> void:
	if not stack.has("importPurchases"):
		return
	var lots: Dictionary = stack.importPurchases
	for key: String in lots.keys():
		if int(key) == exclude_city:
			continue
		var amount := mini(count, int(lots[key]))
		if not target.is_empty():
			_record_import(target, key, amount)
		lots[key] -= amount
		if lots[key] == 0:
			lots.erase(key)
		count -= amount
		if count == 0:
			break
	if lots.is_empty():
		stack.erase("importPurchases")


func trade_market(item: Dictionary, buying: bool, count: int) -> int:
	var totals := market_totals(item, buying, count)
	if count <= 0 or totals.size() != count:
		return 0
	var type: String = item.type
	var total: int = totals.back()
	if buying:
		var city_id := str(player.city)
		var imported: bool = type in player.marketImports[city_id]
		var remaining := count
		for stack: Dictionary in player.items:
			if stack.type == type and not stack.has("slot"):
				var current := int(stack.get("quantity", 1))
				var amount := mini(remaining, maxi(0, STACK_LIMIT - current))
				if imported and amount > 0:
					_record_import(stack, city_id, amount)
				stack.quantity = current + amount
				remaining -= amount
				if remaining == 0:
					break
		# The capacity check above reserves enough cells for all overflow.
		while remaining > 0:
			var extra := _new_item(type)
			var at := first_fit(extra)
			extra.x = at.x
			extra.y = at.y
			extra.quantity = mini(remaining, STACK_LIMIT)
			if imported:
				_record_import(extra, city_id, extra.quantity)
			player.items.append(extra)
			remaining -= int(extra.quantity)
	elif count == int(item.get("quantity", 1)):
		remove_item(item)
	else:
		_transfer_purchases(item, count)
		item.quantity -= count
	player.marketStock[str(player.city)][type] += -count if buying else count
	player.gold += -total if buying else total
	record("%s %d개 %s, %d 실링" % [data.items[type].name, count, "구매" if buying else "판매", total])
	_trade_activity("market", type, count, buying, total)
	return total


func _trade_activity(merchant: String, type: String, amount: int, buying: bool, total: int) -> void:
	var title := "%s %d개 %s" % [data.items[type].name, amount, "구매" if buying else "판매"]
	add_activity(merchant, title, "%s %s" % [city(player.city).name, data.merchants[merchant]], -total if buying else total)


func buy(merchant: String, type: String) -> bool:
	if merchant == "market":
		return trade_market({"type": type}, true, 1) > 0
	if not stock(merchant).has(type):
		return false
	var price := int(data.items[type].price)
	if player.gold < price or not add_item(type):
		return false
	player.gold -= price
	record("%s 구입, %d 실링" % [data.items[type].name, price])
	_trade_activity(merchant, type, 1, true, price)
	return true


func sale_price(merchant: String, item: Dictionary) -> int:
	if not data.merchants.has(merchant):
		return 0
	if merchant == "market" and is_trade_good(item.type):
		var total := 0
		for i in int(item.get("quantity", 1)):
			total += market_unit_price(item.type, false, i)
		return total
	var definition: Dictionary = data.items[item.type]
	var place: String = data.merchants[merchant]
	var preferred: String = str(definition.get("preferredLocation", definition.get("saleLocation", "0")))
	var rate := 0.6 if preferred == "0" or preferred.contains(place) else 0.4
	var condition := float(item.get("durability", 1)) / maxf(1.0, float(definition.get("maxDurability", 1)))
	return floori(float(definition.get("price", 0)) * rate * condition * int(item.get("quantity", 1)))


func sell(merchant: String, item: Dictionary) -> bool:
	if merchant == "market" and is_trade_good(item.type):
		return trade_market(item, false, int(item.get("quantity", 1))) > 0
	if not _owns(item) or item.has("slot") or not data.merchants.has(merchant):
		return false
	var price := sale_price(merchant, item)
	remove_item(item)
	player.gold += price
	record("%s 판매, %d 실링" % [data.items[item.type].name, price])
	_trade_activity(merchant, item.type, int(item.get("quantity", 1)), false, price)
	return true


# A second of natural recovery is independent of equipment MP regeneration.
static func recover_second(actor: Dictionary, maximum: Dictionary, since_combat: float) -> void:
	if actor.hp <= 0:
		return
	var natural := int(maximum.naturalRegen) if since_combat > COMBAT_RECOVERY_DELAY else 0
	if natural > 0:
		actor.hp = mini(maximum.hp, int(actor.hp) + natural)
	actor.mp = mini(maximum.mp, int(actor.mp) + maximum.mpRegen + natural)


static func recover_stamina(actor: Dictionary, maximum: Dictionary, since_attack: float, delta: float) -> void:
	var time := clampf(since_attack - 0.7, 0.0, delta)
	actor.sp = minf(maximum.sp, float(actor.sp) + maximum.spRecoveryPerSecond * time)
	if actor.sp >= maximum.spExhaustionThreshold:
		actor.spRecovering = false


# Only current meters belong in a journey. NPC definitions and combat totals are shared or derived.
func store_npc_resources(id: String, current: Dictionary) -> void:
	player.get_or_add("npcResources", {})[id] = {"hp":int(current.hp), "sp":current.sp, "mp":int(current.mp)}


func rest(days: int) -> bool:
	if days < 1 or days > INN_MAX_DAYS or int(player.gold) < days * INN_DAILY_COST:
		return false
	player.gold -= days * INN_DAILY_COST
	var before := int(player.actionPoints)
	_advance_days(days)
	player.satiety = MAX_SATIETY
	var maximum := stats()
	player.actionPoints = mini(maximum.actionPoints, int(player.actionPoints) + days * INN_DAILY_RECOVERY)
	for meter in ["hp", "sp", "mp"]:
		player[meter] = maximum[meter]
	player.spRecovering = false
	for row in social.member_rows():
		if not row.npc.is_empty() and not row.npc.get("dead", false) and row.npc.get("alive", true):
			store_npc_resources(row.id, npc_stats(row.npc))
			for pet: Dictionary in social.pets(row.id):
				Pets.restore(pet)
	for pet: Dictionary in social.pets():
		Pets.restore(pet)
	record("여관에서 %d일 쉬었습니다." % days)
	add_activity("inn", "여관에서 %d일 휴식" % days, "행동력 %d 회복" % (player.actionPoints - before), -days * INN_DAILY_COST)
	return true


func _calendar_date(offset := 0) -> Dictionary:
	var epoch := Time.get_unix_time_from_datetime_string("0526-03-01T00:00:00")
	return Time.get_date_dict_from_unix_time(epoch + (int(player.elapsedDays) + offset) * 86400)


# Only active field time advances these counters. Meals never undo elapsed time.
func tick_exploration(delta: float) -> int:
	var before := float(player.explorationSeconds)
	var elapsed := minf(before + delta, int(player.actionPoints) * ACTION_SECONDS)
	var half := ACTION_SECONDS / 2.0
	var hunger_ticks := floori(elapsed / half) - floori(before / half)
	if hunger_ticks > 0:
		player.satiety = maxi(0, int(player.satiety) - hunger_ticks)
	var spent := floori(elapsed / ACTION_SECONDS)
	player.explorationSeconds = elapsed - spent * ACTION_SECONDS
	if spent > 0:
		player.actionPoints -= spent
		player.explorationPoints += spent
		while player.explorationPoints >= ACTIONS_PER_DAY:
			player.explorationPoints -= ACTIONS_PER_DAY
			_advance_days(1, false, true)
	return spent


func _advance_days(days: int, travelling := false, exploring := false) -> void:
	var trade := CaravanTrade.new(self)
	for day in days:
		player.elapsedDays += 1
		Guild.on_new_day()
		# On the road only the day of arrival is spent in the destination city.
		var observer := int(player.city) if not exploring and (not travelling or day == days - 1) else 0
		raid.advance_day(observer)
		if _calendar_date().day == 1:
			_update_monthly_markets(observer)
		trade.advance(observer)


func date_label() -> String:
	var date := _calendar_date()
	return "%d년 %d월 %d일" % [date.year, date.month, date.day]


func travel_days(destination: int) -> int:
	return route_days(int(player.city), destination)


func route_days(origin: int, destination: int) -> int:
	if _road_days.is_empty():
		_index_road_days()
	return _road_days.get(origin, {}).get(destination, 0)


# Both the player and caravans move one tile per day on the same road network.
func _index_road_days() -> void:
	var edges: Dictionary = {}
	var origins: Dictionary = {}
	for route: Dictionary in data.routes:
		var cells: Array = route.cells
		if cells.size() < 2:
			continue
		origins[int(route.from)] = Vector2i(int(cells.front().x), int(cells.front().y))
		origins[int(route.to)] = Vector2i(int(cells.back().x), int(cells.back().y))
		for index in range(1, cells.size()):
			var first := Vector2i(int(cells[index - 1].x), int(cells[index - 1].y))
			var next := Vector2i(int(cells[index].x), int(cells[index].y))
			if not edges.has(first):
				edges[first] = []
			if not edges.has(next):
				edges[next] = []
			edges[first].append(next)
			edges[next].append(first)
	for origin: int in origins:
		var queue: Array[Vector2i] = [origins[origin]]
		var distances := {queue[0]: 0}
		while not queue.is_empty():
			var tile: Vector2i = queue.pop_front()
			for next: Vector2i in edges.get(tile, []):
				if not distances.has(next):
					distances[next] = distances[tile] + 1
					queue.append(next)
		_road_days[origin] = {}
		for destination: int in origins:
			_road_days[origin][destination] = distances.get(origins[destination], 0)


func travel(destination: int) -> bool:
	var days := travel_days(destination)
	if days < 1:
		return false
	var origin: String = city(player.city).name
	player.city = destination
	_advance_days(days, true)
	if not player.visits.has(destination):
		player.visits.append(destination)
	record("%s에 도착했습니다. 여정 %d일." % [city(destination).name, days])
	add_activity("travel", "%s 도착" % city(destination).name, "%s에서 %d일간 이동" % [origin, days])
	return true


func attribute_total(attributes: Dictionary) -> int:
	var total := 0
	for entry: Array in data.attributes:
		total += int(attributes[entry[0]])
	return total


func level(pending_points := 0) -> int:
	# Older journeys could start before all ten points were assigned.
	return maxi(1, attribute_total(player.attributes) + pending_points - LEVEL_ONE_TOTAL + 1)


func level_cost(at_level: int = level()) -> int:
	return roundi(100.0 * pow((at_level + 30.0) / 31.0, 2.8)) * 10


func advance_attribute(key: String) -> bool:
	return growth.apply("player", {key: 1}, level(), level_cost())


func gain_experience(amount: int) -> void:
	player.experience += amount
	personal_notice_changed.emit("character")


func kill_xp(type: String) -> int:
	var monster: Dictionary = data.monsters[type]
	var attributes: Dictionary = monster.attributes
	var sum := 0
	for value in attributes.values():
		sum += int(value)
	return int((float(monster.max) + float(attributes.end) * 4 + float(attributes["for"]) * 4 + sum * 0.6) * 4)


# Resolve sheet labels against the same enabled inventory and equipment IDs as the UI.
# Keep repeated entries separate because each percentage is an independent roll.
const EQUIPPED_DROP := "@equipped"


func sync_monster_drops(rows: Dictionary) -> void:
	monster_drop_rows.merge(rows, true)
	var available := {}
	var armor_ids := armor_types.values()
	for type: String in data.items:
		var item: Dictionary = data.items[type]
		if item.has("inventoryId") or weapon_sprites.has(type) or helmet_ids.has(type) or armor_ids.has(type):
			available[item.name.replace(" ", "")] = type
	data.drops.clear()
	for kind: String in data.monsters:
		var monster: Dictionary = data.monsters[kind]
		var code: String = MONSTER_CODES.get(monster.monsterCode, monster.monsterCode)
		var cell: String = monster_drop_rows.get(code, "")
		for entry in cell.split(",", false):
			var parts := entry.strip_edges().rsplit(" ", false, 1)
			if parts.size() != 2 or not parts[1].ends_with("%"):
				continue
			var rate := parts[1].trim_suffix("%")
			if not rate.is_valid_float() or rate.to_float() <= 0 or rate.to_float() > 100:
				continue
			var name := parts[0].replace(" ", "").trim_prefix("투구는")
			var type: String = available.get(name, "")
			if name in ["자신이착용한무기", "착용한무기"] and kind in ["bandit", "red_hood_bandit", "goblin", "skeleton", "skeleton_elite", "orc"]:
				type = EQUIPPED_DROP
			if not type.is_empty():
				data.drops.get_or_add(kind, []).append({"type":type, "percent":rate.to_float()})


func defeat(type: String, mission := "", spawn := -1, equipped := "", region_id := "",
		adventurers: Array[Dictionary] = []) -> Array[String]:
	var xp := kill_xp(type)
	# FieldParty assembles one actor per participant. Orders, distance, knockout
	# and the final blow do not change anyone's share of this kill.
	if not adventurers.is_empty():
		var earned: Dictionary = player.get_or_add("npcExperience", {})
		for actor in adventurers:
			earned[actor.id] = int(earned.get(actor.id, 0)) + xp
	gain_experience(xp)
	Guild.on_kill(type, mission, spawn, region_id)
	record("%s 처치, 경험치 +%d" % [data.monsters[type].name, xp])
	return roll_monster_drops(type, equipped, adventurers)


func drop_percent(base: float, bonus: float) -> float:
	if base >= 100:
		return 100.0
	return clampf(base * (100.0 + bonus) / 100.0, 0, 95)


# One roll per rule uses the best expedition participant, independent of
# the final hit, pickup destination, pets and party size.
func party_discovery(adventurers: Array) -> float:
	var highest: float = luck_stats().discovery
	for actor: Dictionary in adventurers:
		highest = maxf(highest, actor.get("combat", {}).get("discovery", 0))
	return highest


func group_discovery(field: Control = null) -> float:
	if is_instance_valid(field):
		return party_discovery(field.party.actors)
	var highest: float = luck_stats().discovery
	for row: Dictionary in social.member_rows():
		if row.npc.is_empty():
			continue
		var combat := npc_stats(row.npc)
		if social.meters(row.id, combat, row.entry).hp > 0:
			highest = maxf(highest, combat.discovery)
	return highest


func discovery_bonus(discovery: float) -> float:
	return minf(50, (discovery - 10) * 0.5)


func roll_monster_drops(type: String, equipped := "", adventurers: Array = []) -> Array[String]:
	var result: Array[String] = []
	var bonus := discovery_bonus(party_discovery(adventurers))
	for rule: Dictionary in data.drops.get(type, []):
		var item: String = rule.type
		if item == EQUIPPED_DROP:
			if not weapon_sprites.has(equipped):
				continue
			item = equipped
		if rule.percent >= 100 or randf() * 100 < drop_percent(rule.percent, bonus):
			result.append(item)
	return result


# Normalize imported labels and old journal separators before displaying or parsing them.
func comma_separated(text: String) -> String:
	var separator := String.chr(0xB7)
	if not text.contains(separator):
		return text
	var parts := text.split(separator)
	for i in parts.size():
		parts[i] = parts[i].strip_edges()
	return ", ".join(parts)


# Keep world activities in the save slot, separate from the kill journal used by Guild.
func add_activity(kind: String, title: String, detail: String, money := 0, item := "", date := "") -> void:
	var entries: Array = player.get_or_add("activities", [])
	entries.push_front({"kind": kind, "title": title, "detail": detail, "money": money,
			"item": item, "date": date_label() if date.is_empty() else date})
	if entries.size() > ACTIVITY_LIMIT:
		entries.resize(ACTIVITY_LIMIT)
	activity_changed.emit()


func record(message: String) -> void:
	log_entries.push_front(comma_separated(message))
	if log_entries.size() > 40:
		log_entries.pop_back()


func slot_info(slot: int, summary_only := false) -> Dictionary:
	if slot not in [1, 2, 3]:
		return {"state":"empty", "player":{}}
	return JourneyStore.new(save_path, _prepare_journey).read(slot, summary_only)


func save_slot(slot: int) -> Error:
	if slot not in [1, 2, 3] or player.is_empty():
		return ERR_INVALID_PARAMETER
	return JourneyStore.new(save_path, _prepare_journey).write(slot, player, log_entries)


# These retired IDs are only read from detached saves. New and existing
# journeys use the same catalog after this pass, including unclaimed loot.
const RETIRED_SKILLS := {"head_splitter": "chop", "double_slash": "double_attack", "hemostasis": "holy_heal"}
const RETIRED_BOOKS := {
	"book_head_splitter": "book_chop",
	"book_double_slash": "book_double_attack",
	"book_rapid_thrust": "book_piercing_thrust",
}


func _migrate_weapon_skills(saved: Dictionary) -> void:
	var learned: Array = saved.get("activeSkills", [])
	var progress: Dictionary = saved.get("activeProgress", {})
	var cooldowns: Dictionary = saved.get("skillCooldowns", {})
	for old: String in RETIRED_SKILLS:
		var current: String = RETIRED_SKILLS[old]
		for i in range(learned.size() - 1, -1, -1):
			if learned[i] == old:
				if current in learned:
					learned.remove_at(i)
				else:
					learned[i] = current
		if progress.has(old):
			progress.get_or_add(current, progress[old])
			progress.erase(old)
		if cooldowns.has(old):
			cooldowns.get_or_add(current, cooldowns[old])
			cooldowns.erase(old)
	var quick: Array = saved.get("quickSlots", [])
	for i in quick.size():
		if not quick[i] is String:
			continue
		var id: String = quick[i].trim_prefix("skill:")
		if id == "dash":
			quick[i] = null
		elif RETIRED_SKILLS.has(id):
			quick[i] = "skill:" + RETIRED_SKILLS[id]
	for npc: Dictionary in saved.get("randomNpcs", []):
		var skills: Array = npc.get("skills", [])
		for i in range(skills.size() - 1, -1, -1):
			var entry: Variant = skills[i]
			if not entry is Dictionary or not RETIRED_SKILLS.has(entry.get("id")):
				continue
			entry.id = RETIRED_SKILLS[entry.id]
			var index := skills.find_custom(func(other):
				return other is Dictionary and not is_same(other, entry) and other.get("id") == entry.id)
			if index >= 0:
				skills[index].level = maxi(skills[index].get("level", 1), entry.get("level", 1))
				skills.remove_at(i)


func _migrate_book_counts(counts: Variant) -> void:
	if not counts is Dictionary:
		return
	for old: String in RETIRED_BOOKS:
		if not counts.has(old):
			continue
		var current: String = RETIRED_BOOKS[old]
		# Leave malformed counts to the inventory validator.
		if counts[old] is int and counts[old] > 0 and counts.get(current, 0) is int:
			counts[current] = counts.get(current, 0) + counts[old]
			counts.erase(old)


func _migrate_books(saved: Dictionary) -> void:
	_migrate_book_stacks(saved.get("items"))
	if saved.get("npcBags") is Dictionary:
		for bag: Variant in saved.npcBags.values():
			if bag is Dictionary:
				if bag.get("items") is Array:
					_migrate_book_stacks(bag.items)
				else:
					_migrate_book_counts(bag.get("items"))
	if saved.get("partyLoot") is Array:
		for trip: Variant in saved.partyLoot:
			if not trip is Dictionary:
				continue
			if trip.get("bags") is Dictionary:
				for counts: Variant in trip.bags.values():
					_migrate_book_counts(counts)
			if trip.get("cells") is Dictionary:
				_migrate_book_stacks(trip.cells.values())
	if saved.get("activities") is Array:
		for entry: Variant in saved.activities:
			if entry is Dictionary and RETIRED_BOOKS.has(entry.get("item")):
				entry.item = RETIRED_BOOKS[entry.item]


func _migrate_book_stacks(stacks: Array) -> void:
	for item: Variant in stacks:
		if item is Dictionary and RETIRED_BOOKS.has(item.get("type")):
			item.type = RETIRED_BOOKS[item.type]


# Validate and upgrade a detached copy. Opening a slot list or rejecting a
# damaged save must never alter the current player, guild or activity log.
func _prepare_journey(saved: Dictionary, journal: Array) -> bool:
	if not saved.has_all(["name", "city", "gold", "items", "attributes"]):
		return false
	if not saved.name is String or not _number(saved.city) or not _number(saved.gold):
		return false
	if journal.any(func(line): return not line is String):
		return false
	for key in ["skills", "activeProgress", "skillCooldowns", "unread", "cityReputation",
			"guild", "quest", "marketStock", "marketImports", "caravanLast", "potionCooldowns"]:
		if saved.has(key) and not saved[key] is Dictionary:
			return false
	for key in ["activeSkills", "quickSlots", "companions", "caravans"]:
		if saved.has(key) and not saved[key] is Array:
			return false
	for key in ["age", "hp", "mp", "sp", "actionPoints", "experience", "elapsedDays",
			"satiety", "explorationSeconds", "explorationPoints", "skillSchema"]:
		if saved.has(key) and not _number(saved[key]):
			return false
	if not _valid_world_data(saved):
		return false
	if city(int(saved.city)).is_empty() or not saved.attributes is Dictionary or not saved.items is Array:
		return false
	for attribute: Array in data.attributes:
		if not _number(saved.attributes.get(attribute[0])):
			return false
	var used := {}
	var displaced: Array[Dictionary] = []
	if not JourneyHoly.prepare(saved):
		return false
	_migrate_books(saved)
	for item: Variant in saved.items:
		if item is Dictionary and item.get("type") == "nasal_helmet":
			item.type = "bandit_leader_spangenhelm"
		if not item is Dictionary or not data.items.has(item.get("type", "")):
			return false
		if not _valid_purchases(item):
			return false
		if item.has("slot"):
			if not item.slot is String:
				return false
			continue
		if not _number(item.get("x", -1)) or not _number(item.get("y", -1)):
			return false
		var at := Vector2i(int(item.get("x", -1)), int(item.get("y", -1)))
		if Rect2i(0, 0, BAG_SIDE, BAG_SIDE).has_point(at) and not used.has(at):
			used[at] = true
		else:
			displaced.append(item)
	# Earlier bags used a 10 × 10 grid. Preserve valid positions, then rehome overflow.
	for index in BAG_SIDE * BAG_SIDE:
		if displaced.is_empty():
			break
		var at := Vector2i(index % BAG_SIDE, floori(float(index) / BAG_SIDE))
		if not used.has(at):
			var item: Dictionary = displaced.pop_front()
			item.x = at.x
			item.y = at.y
			used[at] = true
	if not displaced.is_empty():
		return false
	var old_curve := int(saved.get("skillSchema", 0)) < 3
	saved.merge(data.templates.sword.duplicate(true))
	# Old saves only tracked axes. Keep earned XP and initialize missing skills separately.
	if not saved.skills is Dictionary:
		return false
	saved.skills.merge(data.templates.sword.skills.duplicate(true))
	for id: String in combat_passives:
		if not saved.skills[id] is Dictionary or not saved.skills[id].has_all(["level", "xp"]):
			return false
		var progress: Dictionary = saved.skills[id]
		if not _number(progress.level) or not _number(progress.xp):
			return false
		if old_curve:
			# Old costs were 100, 100, 200, 300, ... Recover all spent XP once.
			var level := int(progress.level)
			if level > 0:
				progress.xp += 100 + 50 * level * (level - 1)
			progress.level = 0
		_resolve_practice(id, progress)
	saved.skillSchema = 3
	_migrate_weapon_skills(saved)
	if not _prepare_pets(saved.companions):
		return false
	for pets: Variant in saved.get("npcCompanions", {}).values():
		if not pets is Array or not _prepare_pets(pets):
			return false
	CombatActivity.ensure(saved, data.items)
	# Old residents keep their original heads. Only correct incompatible eye layers.
	for npc: Dictionary in saved.get("randomNpcs", []):
		CombatStyle.ensure_npc(npc, data.items)
		AdventurerRoster.apply_eye_rule(npc.appearance)
		AdventurerRoster.grant_starting_skill(npc, data.items)
		if not saved.get("npcCompanions", {}).get(npc.id, []).is_empty():
			NpcPets.teach(npc)
	if saved.has("nextPetId") and not saved.nextPetId is int:
		return false
	Pets.prepare(saved, true)
	saved.get("unread", {}).erase("inventory")  # Legacy 0.0.104 pickup notice.
	if saved.has("appearance"):
		if not saved.appearance is Dictionary:
			return false
		saved.appearance.merge(_default_appearance(saved))
		for key in ["gender", "skin", "hair", "eye"]:
			if not _number(saved.appearance[key]):
				return false
		if not saved.appearance.weapon is Dictionary or not saved.appearance.color is int:
			return false
		if saved.appearance.color < 0 or saved.appearance.color >= HAIR_COLORS.size():
			return false
	# Early journeys kept only 'visited'. Include both the old starting town
	# and the current city even when neither was explicitly recorded.
	var visits: Array = []
	for history: Variant in [saved.get("visits", []), saved.get("visited", []),
			[saved.get("start_city", 0), saved.city]]:
		if history is Array:
			for id: Variant in history:
				if _number(id) and not city(int(id)).is_empty() and not visits.has(int(id)):
					visits.append(int(id))
	saved.visits = visits
	saved.get_or_add("start_city", visits[0])
	if not loot.prepare(saved, used):
		return false
	# A trip made up solely of refunded books has nothing left to settle.
	var trips: Array = saved.get("partyLoot", [])
	for i in range(trips.size() - 1, -1, -1):
		if trips[i].bags.values().all(func(items): return items.is_empty()):
			trips.remove_at(i)
	_refresh_sainbury_labels(saved)
	return true


# Travel and reputation already use city 7. Only live quest and settlement
# snapshots carry old display names. Historical activity text stays as written.
func _refresh_sainbury_labels(saved: Dictionary) -> void:
	const OLD_REGIONS := {"grassland_7":"셀덴 초원", "woodland_7":"셀덴 남쪽 숲"}
	var names := {}
	for region: Dictionary in data.regions:
		if OLD_REGIONS.has(region.id):
			names[OLD_REGIONS[region.id]] = region.name
	var guild: Dictionary = saved.get("guild", {})
	var quests: Array = guild.get("active", {}).values()
	for board: Dictionary in guild.get("boards", {}).values():
		quests.append_array(board.get("offers", []))
	for quest: Variant in quests:
		if quest is Dictionary and names.has(quest.get("region_name")):
			quest.region_name = names[quest.region_name]
	for trip: Dictionary in saved.get("partyLoot", []):
		if names.has(trip.region):
			trip.region = names[trip.region]


# Player and NPC pets have the same record format. Migrate in place on the
# detached journey so duplicate pets and raid slot indexes retain their order.
func _prepare_pets(pets: Array) -> bool:
	for pet: Variant in pets:
		if not pet is Dictionary or not pet.get("kind", "") is String or not pet.get("name", "") is String:
			return false
		if not _number(pet.get("hp", 0)) or not _number(pet.get("level", 0)) or not pet.get("weapon", "") is String:
			return false
		var kind: String = pet.get_or_add("kind", "")
		if kind == "elite_spider":
			kind = "blade_spider"
			pet.kind = kind
			if pet.get("name") == "거대 정예 거미":
				pet.name = data.monsters[kind].name
		if data.monsters.has(kind):
			if not PetGrowth.valid_save(pet):
				return false
			var maximum: float = PetGrowth.maximum(pet)
			pet.hp = floori(clampf(pet.get("hp", maximum), 0.0, maximum))
	return true


func _number(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value))


func _default_appearance(saved: Dictionary) -> Dictionary:
	return {"gender":saved.get("gender", 0), "skin":1, "hair":1, "eye":1,
		"color":0, "armor":"Shirt", "weapon":{}}


func _valid_world_data(saved: Dictionary) -> bool:
	var meters: Variant = saved.get("npcResources", {})
	if not meters is Dictionary:
		return false
	for id in meters:
		if not id is String or not meters[id] is Dictionary:
			return false
		for key in ["hp", "sp", "mp"]:
			var amount: Variant = meters[id].get(key)
			if not _number(amount) or amount < 0:
				return false
	if not saved.get("npcPetsAssigned", false) is bool:
		return false
	if saved.has("randomNpcs") and not AdventurerRoster.valid(saved.randomNpcs, data.items):
		return false
	if saved.has("npcParties") and not NpcParties.valid(saved.npcParties, saved.get("randomNpcs", [])):
		return false
	if not social.Records.prepare(saved, data.npcs) or not raid.valid(saved):
		return false
	for market: Variant in saved.get("marketStock", {}).values():
		if not market is Dictionary or market.values().any(func(n): return not _number(n)):
			return false
	for listings: Variant in saved.get("marketImports", {}).values():
		if not listings is Array or listings.any(func(id): return not id is String):
			return false
	var guild: Dictionary = saved.get("guild", {})
	for key in ["active", "boards", "kills", "abandoned"]:
		if guild.has(key) and not guild[key] is Dictionary:
			return false
	if guild.has("tracked") and (not guild.tracked is String or not guild.get("active", {}).has(guild.tracked)):
		return false
	if guild.has("abandoned") and (not guild.abandoned.get("month") is String or not guild.abandoned.get("objectives") is Dictionary):
		return false
	for q: Variant in guild.get("active", {}).values():
		if not q is Dictionary or not q.has_all(["id", "origin", "type", "deadline", "progress"]):
			return false
		if not _number(q.deadline) or not _number(q.progress):
			return false
	for board: Variant in guild.get("boards", {}).values():
		if not board is Dictionary or not board.get("offers", []) is Array:
			return false
	return true


# Extend old rosters only on load. Reopening an unmigrated slot must give
# the same residents, pets and parties without consuming the combat RNG.
func _prepare_residents(world_seed: int) -> void:
	var residents: Array = player.get("randomNpcs", [])
	if residents.size() < AdventurerRoster.TOTAL:
		player.randomNpcs = AdventurerRoster.new(self).generate(world_seed, residents)
	NpcPets.populate(player)
	if not player.has("npcParties"):
		player.npcParties = NpcParties.new().generate(player.randomNpcs, player.get("npcCompanions", {}))
		social.Records.prepare(player, data.npcs)


func load_slot(slot: int) -> bool:
	var record := slot_info(slot)
	if record.player.is_empty():
		return false
	var saved: Dictionary = record.player
	var journal: Array = record.journal
	var legacy_appearance := not saved.has("appearance")
	if legacy_appearance:
		saved.appearance = _default_appearance(saved)
	saved.appearance.attributes = saved.attributes
	physical_buffs.clear()
	player = saved
	_prepare_residents(hash([slot, player.name, player.start_city, player.get("caravanRng", 0)]))
	raid.restore_enrollment()
	if loot.recipient() not in ["player", "random"] and not social.joined(loot.recipient()):
		loot.choose("player")
	player.satiety = clampi(int(saved.get("satiety", MAX_SATIETY)), 0, MAX_SATIETY)
	player.explorationPoints = clampi(int(saved.get("explorationPoints", 0)), 0, ACTIONS_PER_DAY - 1)
	player.explorationSeconds = fposmod(maxf(0.0, float(saved.get("explorationSeconds", 0.0))), ACTION_SECONDS)
	# Existing journeys used the ironman bag-loss rule.
	player.difficulty = IRONMAN if saved.get("difficulty", IRONMAN) == IRONMAN else NORMAL
	_restore_consumable_slots()
	if not player.get("activities") is Array:
		player.activities = []
	if player.activities.size() > ACTIVITY_LIMIT:
		player.activities.resize(ACTIVITY_LIMIT)
	_init_markets()
	if legacy_appearance:
		clamp_resources()
	else:
		_sync_worn_helmet()
		_sync_worn_armor()
		player.appearance.weapon = weapon_sprites.get(item_at_slot("left").get("type", ""), {})
	log_entries.assign(journal.map(comma_separated))
	if record.state == "legacy":
		# The source is never edited. Even with read-only storage this session
		# can proceed from the legacy record and a later load can retry.
		if save_slot(slot) != OK:
			push_warning("이전 저장본을 불러왔으나 슬롯별 파일을 만들지 못했습니다.")
	Guild.restore_kills(log_entries)
	Guild.on_new_day()
	record("저장된 여정을 불러왔습니다.")
	return true


func passive_percent(id: String, progress: Dictionary = player.get("skills", {})) -> int:
	if not combat_passives.has(id):
		return 0
	var level := int(progress.get(id, {}).get("level", 0))
	return clampi(level, 0, COMBAT_PASSIVE_CAP) * int(combat_passives[id].bonusPercent)


func passive_xp_needed(id: String, level: int) -> int:
	if not combat_passives.has(id):
		return maxi(100, level * 100)
	if level >= COMBAT_PASSIVE_CAP:
		return 0
	return int(combat_passives[id].xpBase) * (level + 1)


# Derive the unlock from committed base stats, including on older saves.
func aura_unlocked(attributes: Dictionary = player.attributes) -> bool:
	return int(attributes.get("for", 0)) >= AURA_REQUIREMENT


func practice(id: String, amount: int) -> void:
	if not player.skills.has(id) or amount <= 0 or (id == "aura" and not aura_unlocked()):
		return
	var progress: Dictionary = player.skills[id]
	progress.xp += amount
	_resolve_practice(id, progress)


func _resolve_practice(id: String, progress: Dictionary) -> void:
	var goal := passive_xp_needed(id, progress.level)
	while goal > 0 and progress.xp >= goal:
		progress.xp -= goal
		progress.level += 1
		goal = passive_xp_needed(id, progress.level)
	if goal == 0:
		progress.level = COMBAT_PASSIVE_CAP
		progress.xp = 0
