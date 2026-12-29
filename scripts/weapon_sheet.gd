extends Node

signal updated

const CSV_URL := "https://docs.google.com/spreadsheets/d/1K_iLuOamkI7cO8f8AjR0Is02aYl6BEZCQu0vZB1whSE/gviz/tq?tqx=out:csv&headers=1&sheet="
const ATTACK_WEAPONS := ["한손검", "양손검", "한손도끼", "양손도끼", "한손둔기", "양손둔기", "창", "폴암", "활", "지팡이"]
const ROOT := "res://resource/Sprites/"
var _packaged_weapons: Dictionary
var weapons: Dictionary = {}
var armor: Dictionary = {}
var helmets: Dictionary = {}
var _images: Dictionary = {}
var _request := HTTPRequest.new()
var _armor_request := HTTPRequest.new()
var _monster_request := HTTPRequest.new()


func _ready() -> void:
	for group in ResourceLoader.list_directory(ROOT + "Weapons/"):
		if not group.ends_with("/"):
			continue
		var family := group.trim_suffix("/")
		for file in ResourceLoader.list_directory(ROOT + "Weapons/" + group):
			if file.ends_with(".png"):
				var id := file.get_basename()
				_images[id] = {} if _images.has(id) else {
					"path": "Weapons/" + group + id, "family": family}
	var packaged: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/creator_equipment.json"))
	_apply_armor(packaged.armor)
	_apply_helmets(packaged.helmets)
	_packaged_weapons = packaged.weapons
	_apply_weapons(_packaged_weapons)
	for request: HTTPRequest in [_request, _armor_request, _monster_request]:
		add_child(request)
		request.timeout = 12
	_request.request_completed.connect(_completed)
	_armor_request.request_completed.connect(_armor_completed)
	_monster_request.request_completed.connect(_monster_completed)


func refresh() -> void:
	_request.cancel_request()
	_armor_request.cancel_request()
	_monster_request.cancel_request()
	_monster_request.request(CSV_URL + "몬스터".uri_encode())
	_armor_request.request(CSV_URL + "장비".uri_encode())
	_request.request(CSV_URL + "무기".uri_encode())


func _completed(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and status == 200:
		read_table(body.get_string_from_utf8())


func _monster_completed(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and status == 200:
		var table := _parse_monsters(body.get_string_from_utf8())
		if not table.is_empty():
			Game.sync_monster_resistances(table.resistances)
			Game.sync_monster_drops(table.drops)


func _parse_monsters(table: String) -> Dictionary:
	var input := FileAccess.create_temp(FileAccess.READ_WRITE)
	if input == null or table.is_empty():
		return {}
	input.store_string(table.trim_prefix("\uFEFF"))
	input.seek(0)
	var headers := input.get_csv_line()
	var columns := {}
	var code_col := -1
	var drop_col := -1
	var drops := {}
	for i in headers.size():
		var label := headers[i].strip_edges().trim_prefix("[").trim_suffix("]")
		if label == "몬스터 코드":
			code_col = i
		elif label == "드랍아이템":
			drop_col = i
		elif Game.MAGIC_ELEMENTS.has(label):
			columns[Game.MAGIC_ELEMENTS[label]] = i
	if code_col < 0 or columns.size() != Game.MAGIC_ELEMENTS.size():
		return {}
	var rows := {}
	while input.get_position() < input.get_length():
		var row := input.get_csv_line()
		if code_col >= row.size() or row[code_col].strip_edges().is_empty():
			continue
		if drop_col >= 0 and drop_col < row.size():
			drops[row[code_col].strip_edges()] = row[drop_col].strip_edges()
		var values := {}
		for key: String in columns:
			var index: int = columns[key]
			if index >= row.size():
				continue
			var value := row[index].strip_edges().trim_suffix("%").strip_edges()
			if value.is_valid_float() and is_finite(value.to_float()):
				values[key] = value.to_float()
		if not values.is_empty():
			rows[row[code_col].strip_edges()] = values
	return {"resistances":rows, "drops":drops}


func _armor_completed(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and status == 200:
		var table := _parse_table(body.get_string_from_utf8())
		if table.has("items"):
			var names := {}
			var helmet_names := {}
			for id: String in table.items:
				names[id] = table.items[id].label
				if table.items[id].get("kind", "") == "투구":
					helmet_names[id] = names[id]
			_apply_armor(names)
			if table.has_kind:
				_apply_helmets(helmet_names)
				Game.sync_inventory_gear(table.items)
			updated.emit()


func _apply_armor(names: Dictionary) -> void:
	armor.clear()
	for id: String in names:
		if names[id] != "" and not "/" in id and ResourceLoader.exists(ROOT + "Armor/%s/1.png" % id):
			armor[id] = names[id]


func _apply_helmets(names: Dictionary) -> void:
	helmets.clear()
	for id: String in names:
		if id.is_valid_filename() and ResourceLoader.exists(ROOT + "Helmet/%s.png" % id):
			helmets[id] = names[id]


func _apply_weapons(rows: Dictionary) -> void:
	weapons.clear()
	for id: String in rows:
		if not _images.has(id) or _images[id].is_empty():
			continue
		var item: Dictionary = _images[id].duplicate()
		var row: Dictionary = rows[id]
		var fallback: Dictionary = _packaged_weapons.get(id, {})
		item.trade = row.get("trade", {})
		item.label = id if row.label == "" else row.label
		item.y = int(row.get("y", fallback.get("y", 0)))
		item.equip_type = int(row.get("equip_type", fallback.get("equip_type", _family_type(item.family))))
		weapons[id] = item


func _family_type(family: String) -> int:
	if family == "two_bow":
		return 3
	if family in ["two_spear", "two_polearm"]:
		return 2
	return 1 if family.begins_with("two_") else 0


func read_table(table: String) -> void:
	_request.cancel_request()
	var parsed := _parse_table(table)
	if not parsed.is_empty():
		_apply_weapons(parsed.items)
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
	var kind_col := -1
	var interval_col := -1
	var trade_columns := {}
	var gear_columns := {}
	var trade_fields := {"가격": "price", "무게": "weight", "등급": "grade", "판매 장소": "saleLocation", "판매 도시": "saleCity", "선호 장소": "preferredLocation", "내구도": "maxDurability"}
	var items := {}
	while input.get_position() < input.get_length():
		var row := input.get_csv_line(delimiter)
		if id_col < 0:
			label_col = -1
			y_col = -1
			type_col = -1
			for i in row.size():
				var header := row[i].strip_edges()
				if header.replace(" ", "").begins_with("공격속도"):
					interval_col = i
				if trade_fields.has(header):
					trade_columns[trade_fields[header]] = i
				match header.to_lower():
					"착용 조건": gear_columns.requirement = i
					"효과": gear_columns.effect = i
					"id": id_col = i
					"이름", "이름(한글)", "이름(한국어)", "한글 이름", "무기명", "무기 이름", "name": label_col = i
					"y": y_col = i
					"착용 타입": type_col = i
					"종류": kind_col = i
			continue
		if row.size() <= id_col:
			continue
		var id := row[id_col].strip_edges()
		if id.is_empty():
			continue
		var item := {"label": Game.comma_separated(row[label_col].strip_edges()) if label_col >= 0 and label_col < row.size() else ""}
		if kind_col >= 0 and kind_col < row.size():
			item.kind = row[kind_col].strip_edges()
			if item.kind == "도끼창":
				item.kind = "폴암"
			if Game.INVENTORY_GEAR.has(item.kind) or item.kind in ATTACK_WEAPONS or item.kind in ["방패", "중갑옷", "경갑옷", "투구", "화살"]:
				for key: String in gear_columns:
					var col: int = gear_columns[key]
					if col < row.size() and not row[col].strip_edges().is_empty():
						item[key] = row[col].strip_edges()
		if y_col >= 0 and y_col < row.size() and row[y_col].strip_edges().is_valid_int():
			item.y = int(row[y_col])
		if type_col >= 0 and type_col < row.size() and row[type_col].strip_edges() in ["0", "1", "2", "3"]:
			item.equip_type = int(row[type_col])
		var trade := {}
		for key: String in trade_columns:
			var col: int = trade_columns[key]
			if col < row.size():
				var value := row[col].strip_edges()
				if value.is_empty():
					continue
				if key == "weight":
					if value.is_valid_float() and is_finite(value.to_float()) and value.to_float() >= 0:
						trade[key] = snappedf(value.to_float(), 0.1)
				elif key in ["price", "maxDurability"]:
					if value.is_valid_int():
						trade[key] = int(value)
				else:
					trade[key] = value
		if interval_col >= 0 and interval_col < row.size():
			var seconds: String = row[interval_col].strip_edges()
			if seconds.is_valid_float() and seconds.to_float() > 0 and is_finite(seconds.to_float()):
				trade.attackInterval = seconds.to_float()
		var kind: String = item.get("kind", "")
		if (kind in ATTACK_WEAPONS or kind in ["방패", "화살"]) and item.has("requirement"):
			trade.requirement = item.requirement
		if kind in ["창", "폴암"]:
			trade.weaponClass = kind
			trade.kind = "spear" if kind == "창" else "polearm"
		if kind in ATTACK_WEAPONS:
			_read_attack_effect(trade, item.get("effect", ""), kind)
		elif kind in ["방패", "화살"]:
			var effect: String = item.get("effect", "")
			var prefix := "방어력+" if kind == "방패" else "공격력+"
			var compact := effect.replace(" ", "")
			var bonus := compact.trim_prefix(prefix)
			if compact.begins_with(prefix) and bonus.is_valid_int():
				trade["defense" if kind == "방패" else "attack"] = int(bonus)
				trade.effect = effect
		item.trade = trade
		items[id] = item
	return {"items": items, "has_kind": kind_col >= 0} if id_col >= 0 else {}


func _read_attack_effect(trade: Dictionary, effect: String, kind: String) -> void:
	var fields := {"공격력": "attack", "SP소모": "spCost"}
	if kind == "지팡이":
		fields["마법공격력"] = "magicAttack"
	elif kind in ["한손둔기", "양손둔기"]:
		fields["기절"] = "stunChance"
	var values := {}
	var parts := PackedStringArray()
	for line in effect.split(","):
		var part := line.strip_edges()
		var compact := part.replace(" ", "")
		if fields.has("기절") and compact.begins_with("기절") and compact.ends_with("%"):
			var percent := compact.trim_prefix("기절").trim_suffix("%")
			if values.has("stunChance") or not percent.is_valid_int() or int(percent) < 0 or int(percent) > 100:
				return
			values.stunChance = int(percent) / 100.0
			parts.append(part)
			continue
		var pair := compact.split("+")
		if pair.size() != 2 or pair[0] == "기절" or not fields.has(pair[0]) or not pair[1].is_valid_int():
			return
		var key: String = fields[pair[0]]
		if values.has(key):
			return
		values[key] = int(pair[1])
		parts.append(part)
	if values.size() == fields.size():
		trade.merge(values)
		trade.effect = ", ".join(parts)
