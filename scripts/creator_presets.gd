extends RefCounted

const AdventurerPreview := preload("res://scripts/adventurer_preview.gd")
const SLOT_COUNT := 3
const PATH := "user://creator-preset-%d.cfg"


static func capture(identity: Dictionary) -> Dictionary:
	var preset := identity.duplicate(true)
	preset.name = str(preset.name).strip_edges()
	preset.weapon = str(identity.weapon.get("path", "")).get_file()
	return preset if valid(preset) else {}


static func _in_range(value: Variant, low: int, high: int) -> bool:
	return value is int and value >= low and value <= high


static func valid(preset: Variant) -> bool:
	if not preset is Dictionary or not preset.get("name") is String:
		return false
	if preset.name.strip_edges().is_empty() or preset.name.length() > 12:
		return false
	if not _in_range(preset.get("age"), 14, 40) or not _in_range(preset.get("gender"), 0, 1):
		return false
	if not _in_range(preset.get("skin"), 1, 7) or not _in_range(preset.get("eye"), 1, 8):
		return false
	if not _in_range(preset.get("hair"), 0, AdventurerPreview.HAIR_STYLE_COUNTS[preset.gender]):
		return false
	if not _in_range(preset.get("color"), 0, AdventurerPreview.COLORS.size() - 1):
		return false
	for key in ["armor", "weapon"]:
		if not preset.get(key) is String or preset[key].is_empty():
			return false
	if not preset.get("attributes") is Dictionary or preset.attributes.size() != Game.data.attributes.size():
		return false
	var spent := 0
	for attribute: Array in Game.data.attributes:
		var points: Variant = preset.attributes.get(attribute[0])
		if not _in_range(points, 5, 15):
			return false
		spent += int(points) - 5
	return spent <= 10


# Commit synchronously in the browser so a reload immediately after saving is safe.
static func _web_key(slot: int) -> String:
	return "sylvaren-godot-creator-preset-v1-%d" % slot


static func read(slot: int) -> Dictionary:
	var file := ConfigFile.new()
	if OS.has_feature("web"):
		var encoded: Variant = JavaScriptBridge.eval(
			"try { localStorage.getItem(%s) } catch { null }" % JSON.stringify(_web_key(slot)), true)
		if not encoded is String or file.parse(encoded) != OK:
			return {}
	else:
		var path := PATH % slot
		if not FileAccess.file_exists(path) or file.load(path) != OK:
			return {}
	var preset: Variant = file.get_value("creator", "preset", {})
	return preset if valid(preset) else {}


static func write(slot: int, preset: Dictionary) -> Error:
	if slot < 1 or slot > SLOT_COUNT or not valid(preset):
		return ERR_INVALID_PARAMETER
	var file := ConfigFile.new()
	file.set_value("creator", "preset", preset)
	if OS.has_feature("web"):
		var args := [JSON.stringify(_web_key(slot)), JSON.stringify(file.encode_to_text())]
		var saved: Variant = JavaScriptBridge.eval(
			"try { localStorage.setItem(%s, %s); true } catch { false }" % args, true)
		if saved != true:
			return ERR_CANT_CREATE
		return OK
	return file.save(PATH % slot)
