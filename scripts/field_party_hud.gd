extends Control

signal command_requested(command: int)

const Orders := preload("res://scripts/party_orders.gd")
const KEYS := ["F", "G", "H"]
const COMMAND_HEIGHT := 40
var commands: Array[TextureButton] = []
var _command := -1

const Preview := preload("res://scripts/adventurer_preview.gd")
const Weapon := preload("res://scripts/field_weapon.gd")
const FONT := preload("res://assets/fonts/game_font.tres")
const STEP := 65
const BOTTLE_X := 251
const BOTTLE_SIZE := 30
const GAP := 12
const FACE := Rect2(4, 4, 24, 24)
const INK := Color("#291b15")

var rows: Array[Dictionary] = []
var members := 0
var scroll := VScrollBar.new()
var _pet_count := -1
var _available := -1


func _ready() -> void:
	name = "PartyHealth"
	position = Vector2(16, 82)
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	scroll.focus_mode = FOCUS_NONE
	scroll.mouse_force_pass_scroll_events = false
	scroll.step = 1
	scroll.value_changed.connect(func(_value): queue_redraw())
	add_child(scroll)
	for i in KEYS.size():
		var button := TextureButton.new()
		button.focus_mode = FOCUS_NONE
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		button.size = Vector2(76, 32)
		button.tooltip_text = ["공격을 멈추고 플레이어에게 복귀", "현재 위치에서만 전투", "이동과 전투 중단"][i]
		button.draw.connect(_draw_command.bind(i))
		button.pressed.connect(command_requested.emit.bind(i + 1))
		button.mouse_entered.connect(button.queue_redraw)
		button.mouse_exited.connect(button.queue_redraw)
		add_child(button)
		commands.append(button)
	scroll.hide()
	hide()


# Bind to the live expedition actors. Floor changes replace even same-species
# pets, so identity and owner matter more than the displayed name.
func rebuild(field: Control) -> void:
	rows.clear()
	for actor: Dictionary in field.party.actors:
		var layers: Array[Texture2D] = []
		for path in Preview._body_layers(actor.look, 1):
			layers.append(Game.texture(Preview.ROOT + path + ".png"))
		_append(actor, actor.name, actor.max_hp, layers, FACE)
	members = rows.size()
	for pet: Dictionary in field.field_companions:
		if pet.get("owner_id", "") == "player":
			_append_pet(field, pet)
	_pet_count = field.field_companions.size()
	_available = -1
	visible = not rows.is_empty()
	queue_redraw()


func _draw_command(index: int) -> void:
	var b := commands[index]
	var selected := _command == index + 1
	var fill := Color("#8a5727") if selected else Color("#533322")
	var rim := Color("#ffd26b") if selected or b.is_hovered() else Color("#bc8d59")
	b.draw_rect(Rect2(0, 2, 76, 28), INK)
	b.draw_rect(Rect2(2, 0, 72, 32), INK)
	b.draw_rect(Rect2(2, 2, 72, 28), rim)
	b.draw_rect(Rect2(4, 4, 68, 24), fill)
	b.draw_rect(Rect2(5, 5, 21, 22), INK)
	b.draw_string(FONT, Vector2(5, 22), KEYS[index], HORIZONTAL_ALIGNMENT_CENTER, 21, 16, Color("#ffd26b"))
	b.draw_string(FONT, Vector2(27, 22), Orders.TITLES[index + 1], HORIZONTAL_ALIGNMENT_CENTER, 44, 17, Color("#fff2d4"))


func _append_pet(field: Control, pet: Dictionary) -> void:
	var layers: Array[Texture2D] = []
	var crop := FACE
	if pet.has("humanoid"):
		var rig = pet.humanoid
		layers.append(rig.frames[0])
		# Smaller bodies (e.g. the 20×22 goblin) use a different sprite origin.
		crop.position = ((layers[0].get_size() - FACE.size) * 0.5).floor()
		if pet.kind == "orc":
			crop.position.y = 1
		if rig.look.has("head") and rig.look.has("helmet"):
			layers.append(Game.texture(Preview.ROOT + "Helmet/" + rig.look.helmet + ".png"))
	else:
		var art: Texture2D = pet.animal.frames[0] if pet.has("animal") else field._enemy_texture(pet, true)
		if art:
			layers.append(art)
			var bounds := Weapon.visible_rect(art)
			# Side-facing animals look left. Center the eyes for frontal sprites.
			var origin := (bounds.get_center() - FACE.size * 0.5).floor()
			if pet.kind in ["wolf", "gray_wolf", "boar", "redmane_boar"]:
				origin.x = bounds.position.x
			elif pet.kind.ends_with("_spider"):
				origin += Vector2(-4, 3)
			crop = Rect2(origin, FACE.size)
	var caption: String = pet.get("name", "")
	_append(pet, caption if caption else pet.combat.name, pet.combat.max, layers, crop)


func _append(actor: Dictionary, title: String, maximum: int, layers: Array[Texture2D], crop: Rect2) -> void:
	var px := 19
	var hp_px := 16 if maximum < 1000 else 14
	var hp_width := FONT.get_string_size("%d / %d" % [maximum, maximum], HORIZONTAL_ALIGNMENT_LEFT, -1, hp_px).x
	var width := mini(90, 236 - 69 - 7 - ceili(hp_width))
	while px > 12 and FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	rows.append({"actor":actor, "title":title, "px":px, "width":width, "hp_px":hp_px, "layers":layers, "crop":crop,
		"maximum":maxi(1, maximum), "hp":-1, "ward":0, "ward_max":0})


func refresh(field: Control) -> void:
	if _pet_count != field.field_companions.size():
		rebuild(field)
	if rows.is_empty():
		return
	if _command != field.party.orders.command:
		_command = field.party.orders.command
		for button in commands:
			button.queue_redraw()
	# Keep the NPCs pinned. Only long pet lists need a scrollbar. Reserve
	# enough room above the combat log for the current stack of status cards.
	var cards = field.status_cards
	var bottom: int = int(field.combat_log.position.y) - 12 - COMMAND_HEIGHT - cards.cards.size() * (cards.HEIGHT + cards.GAP)
	var offset := members * STEP + (GAP if members else 0)
	var available := maxi(1, floori((bottom - position.y - offset) / STEP))
	if available != _available:
		_available = available
		var count := rows.size() - members
		# CanvasGroup uses the Control rect to composite the custom drawing.
		var height := (members + mini(count, available)) * STEP
		size = Vector2(BOTTLE_X + BOTTLE_SIZE, height + (GAP if members and count else 0) + COMMAND_HEIGHT)
		for i in commands.size():
			commands[i].position = Vector2(i * 81, size.y - 32)
		scroll.position = Vector2(250, offset)
		scroll.size = Vector2(12, available * STEP - 5)
		scroll.max_value = count
		scroll.page = mini(available, count)
		scroll.visible = available < count
		scroll.value = minf(scroll.value, maxf(0, count - available))
		queue_redraw()
	for row in rows:
		var empty: bool = row.actor.has("potion_counts") and row.actor.potion_counts.hp == 0
		if empty != row.get("empty_hp", false):
			row.empty_hp = empty
			queue_redraw()
		# A hit can spend the ward without changing HP.
		var ward: int = field.skills.holy.ward_remaining(field, row.actor)
		var ward_max: int = field.skills.holy.ward_max(field, row.actor) if ward > 0 else 0
		if row.ward != ward or row.ward_max != ward_max:
			row.ward = ward
			row.ward_max = ward_max
			queue_redraw()
		var current := clampi(floori(row.actor.hp), 0, row.maximum)
		var retreating: bool = row.actor.get("retreating", false)
		if row.hp != current or row.get("retreating", false) != retreating:
			if current == 0 and row.hp != 0:
				for i in row.layers.size():
					if row.layers[i]:
						row.layers[i] = field.shortcuts._gray(row.layers[i])
			row.retreating = retreating
			row.hp = current
			queue_redraw()


# Only visible portraits get a marker. Pets can have identical names and
# creatures owned by other adventurers never have a row in this HUD.
func target_center(actor: Dictionary) -> Vector2:
	if not visible:
		return Vector2.ZERO
	for i in rows.size():
		if not is_same(rows[i].actor, actor):
			continue
		if i < members:
			return position + Vector2(302 if rows[i].get("empty_hp", false) else 270, i * STEP + 30)
		var index := i - members - int(scroll.value)
		if index < 0 or index >= _available:
			return Vector2.ZERO
		var x := 286 if scroll.visible else 270
		return position + Vector2(x, (members + index) * STEP + (GAP if members else 0) + 30)
	return Vector2.ZERO


# Accept a targeting click only on the visible row, never the scrollbar or command buttons.
func actor_at(point: Vector2) -> Dictionary:
	var p := point - position
	if not visible or p.x < 0 or p.x >= 246 or p.y < 0:
		return {}
	var offset := members * STEP
	var i := floori(p.y / STEP)
	if i >= members:
		p.y -= offset + (GAP if members > 0 else 0)
		if p.y < 0 or p.y >= _available * STEP:
			return {}
		i = members + int(scroll.value) + floori(p.y / STEP)
	if i >= rows.size() or int(p.y) % STEP >= 60:
		return {}
	return rows[i].actor


func _slab(x: int, y: int, w: int, h: int, color: Color) -> void:
	draw_rect(Rect2(x + 3, y, w - 6, h), color)
	draw_rect(Rect2(x, y + 3, w, h - 6), color)


func _label(at: Vector2, text: String, align: HorizontalAlignment, width: int, px: int, color: Color) -> void:
	draw_string_outline(FONT, at, text, align, width, px, 4, Color("#211510"))
	draw_string(FONT, at, text, align, width, px, color)


func _draw() -> void:
	for i in members:
		_row(rows[i], i * STEP, false)
	var first := members + int(scroll.value)
	for i in mini(_available, rows.size() - first):
		_row(rows[first + i], (members + i) * STEP + (GAP if members else 0), true)


func _row(row: Dictionary, y: int, pet: bool) -> void:
	_slab(43, y + 6, 203, 50, Color("#211810cf"))
	draw_rect(Rect2(57, y + 7, 185, 1), Color("#996b45"))
	draw_rect(Rect2(57, y + 54, 185, 1), Color("#664632"))
	_slab(0, y + 2, 60, 60, Color("#221611a0"))
	_slab(0, y, 60, 60, INK)
	var trim := Color("#b6c69a") if pet else Color("#e5b978")
	if row.hp == 0:
		trim = Color("#9e9792")
	elif pet and row.hp * 2 <= row.maximum:
		trim = Color("#ff644e") if row.hp * 10 <= row.maximum * 3 else Color("#ffba49")
	_slab(2, y + 2, 56, 56, trim)
	_slab(4, y + 4, 52, 52, Color("#583d2c"))
	var frame := Rect2(6, y + 6, 48, 48)
	draw_rect(frame, Color("#817d79") if row.hp == 0 else (Color("#ccceaa") if pet else Color("#edd3a4")))
	draw_rect(Rect2(6, y + 6, 48, 4), Color("#b2b887") if pet else Color("#d0b284"))
	draw_rect(Rect2(6, y + 46, 48, 8), Color("#b6bf97") if pet else Color("#dec092"))
	for tex: Texture2D in row.layers:
		if tex:
			draw_texture_rect_region(tex, frame, row.crop)
	if row.layers.is_empty():
		_label(Vector2(6, y + 39), "?", HORIZONTAL_ALIGNMENT_CENTER, 48, 25, Color.WHITE)
	_label(Vector2(69, y + 27), row.title, HORIZONTAL_ALIGNMENT_LEFT, row.width, row.px,
		Color("#e2f0c9") if pet else Color("#fff1cf"))
	_label(Vector2(142, y + 27), "%d / %d" % [row.hp, row.maximum], HORIZONTAL_ALIGNMENT_RIGHT,
		94, row.hp_px, Color("#fff4de"))
	draw_rect(Rect2(68, y + 33, 168, 15), Color("#150f0e"))
	draw_rect(Rect2(69, y + 34, 166, 13), Color("#ccaa70"))
	draw_rect(Rect2(70, y + 35, 164, 11), Color("#402322"))
	if row.hp == 0:
		_label(Vector2(69, y + 47), "사망" if pet else "전투 불능", HORIZONTAL_ALIGNMENT_CENTER, 164, 16, Color("#ffcebd"))
		return
	if row.get("empty_hp", false):
		_empty_bottle(y)
	if row.get("retreating", false):
		_label(Vector2(3, y + 57), "위험", HORIZONTAL_ALIGNMENT_CENTER, 54, 16, Color("#ffce8e"))
	var filled := maxi(1, floori(162.0 * row.hp / row.maximum))
	draw_rect(Rect2(71, y + 36, filled, 9), Color("#a12f2c"))
	draw_rect(Rect2(71, y + 36, filled, 7), Color("#d94a40"))
	draw_rect(Rect2(71, y + 36, filled, 2), Color("#fb8a65"))
	draw_rect(Rect2(70 + filled, y + 36, 1, 9), Color("#ffc187"))
	if row.ward > 0 and row.ward_max > 0:
		var shield := clampi(roundi(162.0 * row.ward / row.ward_max), 1, 162)
		draw_rect(Rect2(70, y + 49, 164, 5), Color("#251926"))
		draw_rect(Rect2(71, y + 50, shield, 3), Color("#ffc047"))
		draw_rect(Rect2(71, y + 50, shield, 1), Color("#fffce1"))


# Leave the portrait and HP bar clear for manual healing. The boss target
# indicator moves one icon farther right while this warning is visible.
func _empty_bottle(y: int) -> void:
	var x := BOTTLE_X
	_slab(x, y + 15, BOTTLE_SIZE, BOTTLE_SIZE, INK)
	_slab(x + 2, y + 17, 26, 26, Color("#612425"))
	var red := Color("#ff8366")
	draw_rect(Rect2(x + 10, y + 20, 10, 3), red)
	draw_rect(Rect2(x + 12, y + 23, 6, 5), red)
	draw_rect(Rect2(x + 8, y + 27, 14, 12), red, false, 2)
	draw_line(Vector2(x + 6, y + 40), Vector2(x + 24, y + 21), Color("#fff2cb"), 3)
