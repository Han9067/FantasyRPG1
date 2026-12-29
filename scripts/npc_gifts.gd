extends RefCounted

const LIMIT := 50
const CLASSES := ["음식", "과일", "채소", "음료", "유제품", "조미료", "향신료", "곡물", "주류"]
const TASTES := ["관심 없음", "보통", "선호 종류", "좋아함"]
# Two favourite items and one preferred category. Keep independent of the NPC equipment sheet.
const UNIQUE := {
	"luke": ["honey", "bread", "과일"],
	"theoreon": ["roast_beef", "grape_wine", "유제품"],
	"ellian": ["apple", "cheese", "음식"],
	"silverstella": ["blueberry", "raspberry", "음료"],
	"lia": ["cherry", "milk", "과일"],
	"gallon": ["smoked_pork", "beer", "음식"],
	"serafina": ["saffron", "orange", "과일"],
	"russ": ["roast_chicken", "butter", "채소"],
	"dohyun": ["fried_egg", "rice", "음식"],
	"elena": ["pear", "honey", "유제품"],
	"hobun": ["potato", "carrot", "곡물"],
	"madeline": ["grapes", "cheese", "과일"],
	"renwood": ["apple_cider", "smoked_beef", "채소"],
}
const FAVOURITES := ["bread", "apple", "honey", "blueberry", "cheese", "orange", "milk",
	"fried_egg", "cherry", "carrot", "pear", "grapes", "raspberry", "roast_pork", "smoked_chicken"]
const GROUPS := ["음식", "과일", "채소", "유제품", "곡물"]


# Derive once per dialog from permanent identity, independent of city, stats and global RNG.
static func taste(npc: Dictionary) -> Array:
	if UNIQUE.has(npc.id):
		return UNIQUE[npc.id]
	var value := hash([npc.id, npc.name])
	var first := value % FAVOURITES.size()
	var offset := 1 + (value >> 8) % (FAVOURITES.size() - 1)
	return [FAVOURITES[first], FAVOURITES[(first + offset) % FAVOURITES.size()], GROUPS[(value >> 16) % GROUPS.size()]]


static func rating(key: String, preferences: Array) -> int:
	var kind: String = Game.data.items.get(key, {}).get("itemClass", "")
	if kind not in CLASSES:
		return -1
	if key == "water":
		return 0
	if key == preferences[0] or key == preferences[1]:
		return 3
	return 2 if kind == preferences[2] else 1


static func choices() -> Dictionary:
	# Only the leader's private inventory. Pending expedition loot lives in partyLoot.
	var counts := {}
	for item: Dictionary in Game.player.items:
		if not item.has("slot") and Game.data.items[item.type].get("itemClass") in CLASSES:
			counts[item.type] = counts.get(item.type, 0) + int(item.get("quantity", 1))
	return counts


static func blocked(npc: Dictionary) -> String:
	if not Game.social.can_talk(npc):
		return "지금은 선물을 건넬 수 없습니다."
	var record: Dictionary = Game.player.npcAffinity.get(npc.id, {})
	if record.get("lastTalkDay", -1) < 0:
		return "먼저 대화를 나눠 보세요."
	if record.get("lastGiftDay", -1) >= Game.player.elapsedDays:
		return "오늘은 이미 선물을 건넸습니다."
	if record.score >= LIMIT:
		return "선물로 올릴 수 있는 호감도는 %d점까지입니다." % LIMIT
	return ""


static func give(id: String, key: String) -> Dictionary:
	var npc: Dictionary = Game.social.person(id)
	var reason := blocked(npc)
	if not reason.is_empty():
		return {"ok":false, "reason":reason}
	var value := rating(key, taste(npc))
	if value < 0 or not Game.consume_type(key):
		return {"ok":false, "reason":"가방에서 선물할 물품을 찾을 수 없습니다."}
	var record: Dictionary = Game.player.npcAffinity[id]
	var before := int(record.score)
	record.score = mini(LIMIT, before + value)
	record.lastGiftDay = Game.player.elapsedDays
	return {"ok":true, "before":before, "score":record.score, "gain":record.score - before, "rating":value}
