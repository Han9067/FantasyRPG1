extends RefCounted

# Keep the original multi-slot file read-only. Each new slot and its previous
# good generation live in separate files on the same user:// filesystem.
const VERSION := 2
var legacy_path: String
var directory: String
var prepare: Callable


func _init(path: String, prepare_journey: Callable) -> void:
	legacy_path = path
	directory = path.trim_suffix(".cfg") if path.ends_with(".cfg") else path + ".d"
	prepare = prepare_journey


func path_for(slot: int, backup := false) -> String:
	var folder := directory.path_join("backup") if backup else directory
	return folder.path_join("slot_%d.cfg" % slot)


func _encode(slot: int, record: Dictionary) -> String:
	# Preserve Variant types, floating point precision and dictionary insertion
	# order (including the order of accepted contracts). Never deserialize objects.
	var payload := Marshalls.variant_to_base64({"player":record.player, "journal":record.journal})
	var file := ConfigFile.new()
	var section := "slot_%d" % slot
	file.set_value(section, "version", VERSION)
	file.set_value(section, "payload", payload)
	file.set_value(section, "checksum", payload.sha256_text())
	return file.encode_to_text()


func _decode(slot: int, text: String, legacy: bool) -> Dictionary:
	var section := "slot_%d" % slot
	var file := ConfigFile.new()
	if text.is_empty() or file.parse(text) != OK or not file.has_section(section):
		return {}
	var version: Variant = file.get_value(section, "version", 0)
	if version is int and version > VERSION:
		return {"read_only":true}
	var record: Dictionary
	if legacy and version == 1:
		record = {"player":file.get_value(section, "player", {}), "journal":file.get_value(section, "journal", [])}
	elif not legacy and version == VERSION:
		var payload: Variant = file.get_value(section, "payload", "")
		if not payload is String or payload.is_empty() or payload.sha256_text() != file.get_value(section, "checksum", ""):
			return {}
		var decoded: Variant = Marshalls.base64_to_variant(payload, false)
		if not decoded is Dictionary:
			return {}
		record = decoded
	else:
		return {}
	if not record.get("player") is Dictionary or not record.get("journal") is Array:
		return {}
	if not prepare.call(record.player, record.journal):
		return {}
	return record


func _legacy_section(slot: int) -> String:
	# Parse just the requested section. A syntax error in slot 2 must not
	# prevent recovery of slot 3 from the old Godot ConfigFile.
	var text := "\n" + FileAccess.get_file_as_string(legacy_path).replace("\r\n", "\n")
	var start := text.find("\n[slot_%d]" % slot)
	if start < 0:
		return ""
	var end := text.find("\n[slot_", start + 1)
	return text.substr(start + 1, -1 if end < 0 else end - start - 1)


func read(slot: int) -> Dictionary:
	var result := {"state":"empty", "player":{}}
	for source: String in ["primary", "backup", "legacy"]:
		var legacy := source == "legacy"
		var path := legacy_path if legacy else path_for(slot, source == "backup")
		if not FileAccess.file_exists(path):
			continue
		var text := _legacy_section(slot) if legacy else FileAccess.get_file_as_string(path)
		if legacy and text.is_empty():
			continue
		var record := _decode(slot, text, legacy)
		if record.get("read_only", false):
			return {"state":"damaged", "player":{}, "read_only":true}
		if not record.is_empty():
			record.state = source
			if source == "primary":
				record.original_text = text
			record.recovered = source == "backup" or result.state == "damaged"
			return record
		result.state = "damaged"
	return result


func _replace(path: String, text: String) -> Error:
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(text)
	file.flush()
	var error := file.get_error()
	file.close()
	if error == OK and FileAccess.get_file_as_string(temp) != text:
		error = ERR_FILE_CORRUPT
	if error == OK:
		error = DirAccess.rename_absolute(temp, path)
	if error != OK:
		DirAccess.remove_absolute(temp)
	return error


func write(slot: int, player: Dictionary, journal: Array) -> Error:
	var text := _encode(slot, {"player":player, "journal":journal})
	# Validate a detached round trip before rotating either generation.
	if _decode(slot, text, false).is_empty():
		return ERR_INVALID_DATA
	var old := read(slot)
	if old.get("read_only", false):
		return ERR_UNAVAILABLE
	var primary := path_for(slot)
	var backup := path_for(slot, true)
	var error := DirAccess.make_dir_recursive_absolute(backup.get_base_dir())
	if error != OK:
		return error
	if old.state != "primary" and FileAccess.file_exists(primary):
		var damaged := primary + ".damaged"
		if not FileAccess.file_exists(damaged):
			error = DirAccess.copy_absolute(primary, damaged)
			if error != OK:
				return error
	# Never replace a usable backup with a corrupt primary.
	if old.state != "backup":
		var previous := text
		if old.state == "primary":
			previous = old.original_text
		elif old.state == "legacy":
			previous = _encode(slot, old)
		error = _replace(backup, previous)
		if error != OK:
			return error
	return _replace(primary, text)
