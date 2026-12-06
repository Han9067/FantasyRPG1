extends Node

signal updated

const URL := "https://docs.google.com/spreadsheets/d/1K_iLuOamkI7cO8f8AjR0Is02aYl6BEZCQu0vZB1whSE/export?format=csv&gid=1631180263"
const ROOT := "res://resource/sprites/"
# Pixel distance from the center of each sprite to its grip, when the sheet omits Y.
const GRIP_Y := {"TrainingSword": 8, "WoodenClub": 6, "HandAxe": 5, "LoggingAxe": 8, "OutdatedLongsword": 10}

var weapons: Dictionary = {}
var message := ""
var _images: Dictionary = {}
var _request := HTTPRequest.new()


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
	add_child(_request)
	_request.timeout = 12
	_request.request_completed.connect(_completed)


func refresh() -> void:
	_request.cancel_request()
	weapons.clear()
	message = "무기 시트를 읽는 중…"
	updated.emit()
	if _request.request(URL) != OK:
		unavailable()


func unavailable() -> void:
	weapons.clear()
	message = "무기 시트를 열 수 없습니다. 시트의 행을 복사해 붙여넣을 수 있습니다."
	updated.emit()


func _completed(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and status == 200:
		read_table(body.get_string_from_utf8())
	else:
		unavailable()


func read_table(table: String) -> void:
	_request.cancel_request()
	weapons.clear()
	# Godot's CSV reader handles quoted commas, embedded newlines and escaped quotes.
	var input := FileAccess.create_temp(FileAccess.READ_WRITE)
	if input == null:
		unavailable()
		return
	input.store_string(table.trim_prefix("\uFEFF"))
	input.seek(0)
	var delimiter := "\t" if "\t" in table.get_slice("\n", 0) else ","
	var id_col := -1
	var label_col := -1
	var y_col := -1
	while input.get_position() < input.get_length():
		var row := input.get_csv_line(delimiter)
		if id_col < 0:
			for i in row.size():
				match row[i].strip_edges().to_lower():
					"id": id_col = i
					"이름", "이름(한글)", "이름(한국어)", "한글 이름", "무기명", "무기 이름", "name": label_col = i
					"y": y_col = i
			if id_col < 0:
				label_col = -1
				y_col = -1
			continue
		if row.size() <= id_col:
			continue
		var id := row[id_col].strip_edges()
		if not _images.has(id) or _images[id].is_empty():
			continue
		var item: Dictionary = _images[id].duplicate()
		item.label = row[label_col].strip_edges() if label_col >= 0 and label_col < row.size() else id
		if item.label.is_empty():
			item.label = id
		item.y = GRIP_Y.get(id, 0)
		if y_col >= 0 and y_col < row.size() and row[y_col].strip_edges().is_valid_int():
			item.y = int(row[y_col])
		weapons[id] = item
	if id_col < 0:
		message = "ID 열을 찾지 못했습니다. ID 제목 행까지 함께 복사하세요."
	else:
		message = "시트와 이미지가 일치하는 무기 %d종" % weapons.size()
	updated.emit()
