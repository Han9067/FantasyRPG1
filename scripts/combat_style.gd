extends RefCounted

# A preference belongs to a person. The combat AI reads the actual loadout.
# Support and healing are catalog values for future schools, not auto-casts.
const STYLES := {"melee":"근접 무기", "ranged":"원거리 무기", "magic":"마법 공격",
	"support":"마법 보조", "healer":"힐러"}
const WEAPONS := {
	"sword":"검", "axe":"도끼", "mace":"둔기", "spear":"창", "polearm":"폴암",
	"sword_shield":"검/방패", "axe_shield":"도끼/방패", "mace_shield":"둔기/방패",
	"dual":"쌍수 무기", "bow":"활", "staff":"지팡이",
}
const ONE_HAND := ["sword", "axe", "mace"]


# Both fields describe the person, even if loaned gear changes the current role.
static func style_name(person: Dictionary) -> String:
	return STYLES.get(person.get("combatStyle", ""), "미정")


static func weapon_name(person: Dictionary) -> String:
	return WEAPONS.get(person.get("preferredWeapon", ""), "미정")


static func style(preference: String) -> String:
	match preference:
		"bow": return "ranged"
		"staff": return "magic"
	return "melee" if WEAPONS.has(preference) else ""


static func _weapon(item: Dictionary) -> String:
	var kind: String = item.get("kind", "")
	return kind if kind in ONE_HAND or kind in ["spear", "polearm", "bow", "staff"] else ""


static func loadout(equipment: Dictionary, items: Dictionary) -> String:
	var main: Dictionary = items.get(equipment.get("left", ""), {})
	var off: Dictionary = items.get(equipment.get("right", ""), {})
	var kind := _weapon(main)
	if kind.is_empty():
		return _weapon(off)
	if kind in ONE_HAND and main.get("hands") == 1:
		if off.get("shield", false) or off.get("weaponClass") == "방패":
			return kind + "_shield"
		if _weapon(off) in ONE_HAND and off.get("hands") == 1:
			return "dual"
	return kind


# Internal only. Re-evaluate when gear changes without touching preference.
static func behavior(equipment: Dictionary, items: Dictionary, affinity: String) -> String:
	var worn := loadout(equipment, items)
	if worn.ends_with("_shield"):
		return "melee_defense"
	if worn == "staff" and affinity in ["support", "healer"]:
		return affinity
	if worn.is_empty() or style(worn) == "melee":
		return "melee_attack"
	return style(worn)


# Migrate from the original resident snapshot, never from loaned gear.
static func ensure_npc(npc: Dictionary, items: Dictionary) -> void:
	var preference: Variant = npc.get("preferredWeapon")
	if not preference is String or not WEAPONS.has(preference):
		preference = loadout(npc.equipment, items)
		npc.preferredWeapon = preference
	if preference == "staff" and npc.get("combatStyle") in ["support", "healer"]:
		return
	npc.combatStyle = style(preference)
