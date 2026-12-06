extends Node

signal updated

const CSV_URL := "https://docs.google.com/spreadsheets/d/1K_iLuOamkI7cO8f8AjR0Is02aYl6BEZCQu0vZB1whSE/gviz/tq?tqx=out:csv&headers=1&sheet="
const ROOT := "res://resource/sprites/"
var _packaged_weapons: Dictionary
var weapons: Dictionary = {}
var armor: Dictionary = {}
var message := ""
var _images: Dictionary = {}
var _request := HTTPRequest.new()
var _armor_request := HTTPRequest.new()


func _ready() -> void:
	for category in ["Weapons/Melee/", "Weapons/Ranged/"]:
		for group in ResourceLoader.list_directory(ROOT + category):
			if not group.ends_with("/"):
				continue
			for file in ResourceLoader.list_directory(ROOT + category + group):
				if file.ends_with(".png"):
					var id := file.get_basename()
					# Ambiguous filenames cannot identify a unique equipped sprite.
					_images[id] = {} if _images.has(id) else {
						"path": category + group + id, "family": group.trim_suffix("/")}
	var packaged: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/creator_equipment.json"))
	_apply_armor(packaged.armor)
	_packaged_weapons = packaged.weapons
	_apply_weapons(_packaged_weapons)
	for request: HTTPRequest in [_request, _armor_request]:
		add_child(request)
		request.timeout = 12
	_request.request_completed.connect(_completed)
	_armor_request.request_completed.connect(_armor_completed)


func refresh() -> void:
	_request.cancel_request()
	_armor_request.cancel_request()
	message = "무기 시트를 읽는 중…"
	updated.emit()
	_armor_request.request(CSV_URL + "장비".uri_encode())
	if _request.request(CSV_URL + "무기".uri_encode()) != OK:
		unavailable()


func unavailable() -> void:
	message = "무기 시트 연결 지연 · 확인된 무기 %d종" % weapons.size()
	updated.emit()


func _completed(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and status == 200:
		read_table(body.get_string_from_utf8())
	else:
		unavailable()


func _armor_completed(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and status == 200:
		var table := _parse_table(body.get_string_from_utf8())
		if table.has("items"):
			var names := {}
			for id: String in table.items:
				names[id] = table.items[id].label
			_apply_armor(names)
			updated.emit()


func _apply_armor(names: Dictionary) -> void:
	armor.clear()
	for id: String in names:
		if names[id] != "" and not "/" in id and ResourceLoader.exists(ROOT + "Armor/%s/1.png" % id):
			armor[id] = names[id]


func _apply_weapons(rows: Dictionary) -> void:
	weapons.clear()
	for id: String in rows:
		if not _images.has(id) or _images[id].is_empty():
			continue
		var item: Dictionary = _images[id].duplicate()
		var row: Dictionary = rows[id]
		var fallback: Dictionary = _packaged_weapons.get(id, {})
		item.label = id if row.label == "" else row.label
		item.y = int(row.get("y", fallback.get("y", 0)))
		item.equip_type = int(row.get("equip_type", fallback.get("equip_type", _family_type(item.family))))
		weapons[id] = item


func _family_type(family: String) -> int:
	if family == "bow":
		return 3
	if family in ["two_spear", "two_polearm"]:
		return 2
	return 1 if family.begins_with("two_") else 0


func read_table(table: String) -> void:
	_request.cancel_request()
	var parsed := _parse_table(table)
	if parsed.is_empty():
		message = "ID 열을 찾지 못했습니다. ID 제목 행까지 함께 복사하세요."
	else:
		_apply_weapons(parsed.items)
		message = "시트와 이미지가 일치하는 무기 %d종" % weapons.size()
	updated.emit()


func _parse_table(table: String) -> Dictionary:
	var input := FileAccess.create_temp(FileAccess.READ_WRITE)
	if input == null:
		return {}
	input.store_string(table.trim_prefix("\uFEFF"))
	input.seek(0)
	var delimiter := "\t" if "\t" in table.get_slice("\n", 0) else ","
	var id_col := -1
	var label_col := -1
	var y_col := -1
	var type_col := -1
	var items := {}
	while input.get_position() < input.get_length():
		var row := input.get_csv_line(delimiter)
		if id_col < 0:
			label_col = -1
			y_col = -1
			type_col = -1
			for i in row.size():
				match row[i].strip_edges().to_lower():
					"id": id_col = i
					"이름", "이름(한글)", "이름(한국어)", "한글 이름", "무기명", "무기 이름", "name": label_col = i
					"y": y_col = i
					"착용 타입": type_col = i
			continue
		if row.size() <= id_col:
			continue
		var id := row[id_col].strip_edges()
		if id.is_empty():
			continue
		var item := {"label": row[label_col].strip_edges() if label_col >= 0 and label_col < row.size() else ""}
		if y_col >= 0 and y_col < row.size() and row[y_col].strip_edges().is_valid_int():
			item.y = int(row[y_col])
		if type_col >= 0 and type_col < row.size() and row[type_col].strip_edges() in ["0", "1", "2", "3"]:
			item.equip_type = int(row[type_col])
		items[id] = item
	return {"items": items} if id_col >= 0 else {}
