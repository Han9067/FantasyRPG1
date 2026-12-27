extends RefCounted

# Keep the original multi-slot file read-only. Each new slot and its previous
# good generation live in separate files on the same user:// filesystem.
const VERSION := 3
# Bound the allocation requested by a compressed slot, even with a valid digest.
const MAX_RAW_BYTES := 16 * 1024 * 1024
# Store only the digests of slots validated and written in this session.
# A new JourneyStore instance is created on each save.
static var _written_digests := {}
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


func _summary(player: Dictionary) -> Dictionary:
	return {"name":player.get("name"), "city":player.get("city")}


func _checksum(size: int, summary: String, payload: String) -> String:
	return ("%d:%s:%s" % [size, summary, payload]).sha256_text()


func _encode(slot: int, record: Dictionary) -> String:
	# Preserve Variant types, floating point precision and dictionary insertion
	# order (including the order of accepted contracts). Never deserialize objects.
	var raw := var_to_bytes({"player":record.player, "journal":record.journal})
	if raw.is_empty() or raw.size() > MAX_RAW_BYTES:
		return ""
	var payload := Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_ZSTD))
	# The slot list needs only these two fields. Cover the header and the
	# compressed data with one checksum so preview and load agree on recovery.
	var summary := Marshalls.variant_to_base64(_summary(record.player))
	var file := ConfigFile.new()
	var section := "slot_%d" % slot
	file.set_value(section, "version", VERSION)
	file.set_value(section, "size", raw.size())
	file.set_value(section, "summary", summary)
	file.set_value(section, "payload", payload)
	file.set_value(section, "checksum", _checksum(raw.size(), summary, payload))
	return file.encode_to_text()


func _decode(slot: int, text: String, legacy: bool, summary_only := false) -> Dictionary:
	var section := "slot_%d" % slot
	var file := ConfigFile.new()
	if text.is_empty() or file.parse(text) != OK or not file.has_section(section):
		return {}
	var version: Variant = file.get_value(section, "version", 0)
	if version is int and version > VERSION:
		return {"read_only":true}
	var record: Dictionary
	var summary: Variant
	if legacy and version == 1:
		record = {"player":file.get_value(section, "player", {}), "journal":file.get_value(section, "journal", [])}
	elif not legacy and version in [2, VERSION]:
		var payload: Variant = file.get_value(section, "payload", "")
		var checksum: Variant = file.get_value(section, "checksum", "")
		if not payload is String or payload.is_empty() or not checksum is String:
			return {}
		var decoded: Variant
		if version == 2:
			if payload.sha256_text() != checksum:
				return {}
			decoded = Marshalls.base64_to_variant(payload, false)
		else:
			var size: Variant = file.get_value(section, "size", 0)
			var header: Variant = file.get_value(section, "summary", "")
			if not size is int or size <= 0 or size > MAX_RAW_BYTES or not header is String:
				return {}
			if _checksum(size, header, payload) != checksum:
				return {}
			summary = Marshalls.base64_to_variant(header, false)
			if not summary is Dictionary or not summary.get("name") is String:
				return {}
			if typeof(summary.get("city")) not in [TYPE_INT, TYPE_FLOAT]:
				return {}
			if summary_only:
				return {"player":summary}
			var raw := Marshalls.base64_to_raw(payload).decompress(size, FileAccess.COMPRESSION_ZSTD)
			if raw.size() != size:
				return {}
			decoded = bytes_to_var(raw)
		if not decoded is Dictionary:
			return {}
		record = decoded
	else:
		return {}
	if not record.get("player") is Dictionary or not record.get("journal") is Array:
		return {}
	if summary != null and _summary(record.player) != summary:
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


func read(slot: int, summary_only := false) -> Dictionary:
	var result := {"state":"empty", "player":{}}
	for source: String in ["primary", "backup", "legacy"]:
		var legacy := source == "legacy"
		var path := legacy_path if legacy else path_for(slot, source == "backup")
		if not FileAccess.file_exists(path):
			continue
		var text := _legacy_section(slot) if legacy else FileAccess.get_file_as_string(path)
		if legacy and text.is_empty():
			continue
		var record := _decode(slot, text, legacy, summary_only)
		if record.get("read_only", false):
			return {"state":"damaged", "player":{}, "read_only":true}
		if not record.is_empty():
			if summary_only:
				record = {"player":_summary(record.player)}
			elif source == "primary":
				record.original_text = text
			record.state = source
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


func _previous_generation(slot: int, primary: String) -> Dictionary:
	# Rotate a known good file without reconstructing the entire roster.
	# Any change on disk (even just to the header) requires full validation.
	if _written_digests.has(primary) and FileAccess.file_exists(primary):
		var text := FileAccess.get_file_as_string(primary)
		if text.sha256_text() == _written_digests[primary]:
			return {"state":"primary", "original_text":text}
	return read(slot)


func write(slot: int, player: Dictionary, journal: Array) -> Error:
	var text := _encode(slot, {"player":player, "journal":journal})
	# Validate a detached round trip before rotating either generation.
	if _decode(slot, text, false).is_empty():
		return ERR_INVALID_DATA
	var primary := path_for(slot)
	var old := _previous_generation(slot, primary)
	if old.get("read_only", false):
		return ERR_UNAVAILABLE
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
			if previous.is_empty():
				return ERR_INVALID_DATA
		error = _replace(backup, previous)
		if error != OK:
			return error
	error = _replace(primary, text)
	if error == OK:
		_written_digests[primary] = text.sha256_text()
	return error
