extends ScrollContainer

const FONT := preload("res://assets/fonts/game_font.tres")
const COIN := preload("res://resource/UI/silver_coin.png")
const SCROLL := preload("res://resource/Sprites/Inventory/Item/ScrollofReturn.png")
const SKULL := preload("res://resource/Sprites/Monster/Skeleton/Head.png")
const WAGON := preload("res://resource/UI/caravan.png")
const COLORS := {
	"outgoing": "#255880", "incoming": "#266737",
	"explore": "#294c66", "travel": "#294c66", "delivery": "#714119",
	"return": "#285f40", "failure": "#a43629", "dungeon_failure": "#a43629",
}

var content := Control.new()
var icons: Dictionary
var rows: Array[Dictionary] = []
var pending_position := {}
var refresh_pending := false


func setup(place_icons: Dictionary, position_to_restore: Dictionary) -> void:
	icons = place_icons
	name = "ActivityLog"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	horizontal_scroll_mode = SCROLL_MODE_DISABLED
	vertical_scroll_mode = SCROLL_MODE_RESERVE
	var paper := _style("#fff3d8")
	paper.border_width_bottom = 2
	paper.border_color = Color("#946039")
	paper.content_margin_right = 4
	add_theme_stylebox_override("panel", paper)
	var bar := get_v_scroll_bar()
	var track := _style("#e8d1aa")
	track.set_content_margin_all(3.5)
	bar.add_theme_stylebox_override("scroll", track)
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		bar.add_theme_stylebox_override(state, _style("#9c6b46" if state == "grabber" else "#70472f"))
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)
	content.draw.connect(_draw_entries)
	bar.value_changed.connect(func(_value): content.queue_redraw())
	resized.connect(_request_refresh)
	Game.activity_changed.connect(_request_refresh)
	pending_position = position_to_restore
	_request_refresh()


func _style(color: String) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(color)
	return style


# Keep the entry under the top edge in place, including across city screen rebuilds.
func reading_position() -> Dictionary:
	if not pending_position.is_empty():
		return pending_position
	if scroll_vertical > 0:
		for row in rows:
			if row.bottom > scroll_vertical:
				return {"entry": row.entry, "offset": scroll_vertical - row.top}
	return {}


func _request_refresh() -> void:
	if not refresh_pending:
		refresh_pending = true
		_refresh.call_deferred()


func _refresh() -> void:
	refresh_pending = false
	if not is_inside_tree() or size.x <= 0:
		return
	pending_position = reading_position()
	rows.clear()
	var y := 8
	var last_date := ""
	var entries: Array = Game.player.get("activities", [])
	for entry: Dictionary in entries:
		var day: bool = last_date != entry.date
		if day:
			last_date = entry.date
			y += 40
		var amount := int(entry.money)
		var price := "%+d" % amount if amount != 0 else ""
		var right := size.x - 20
		var text_width := right - 56
		var title_width := text_width
		if not price.is_empty():
			title_width -= 39 + ceilf(FONT.get_string_size(price, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x)
		var title_height := _height(entry.title, title_width, 22, 30)
		var detail_height := _height(entry.detail, text_width, 19, 28)
		var bottom := y + 26 + title_height + detail_height
		rows.append({"entry": entry, "top": y, "bottom": bottom, "day": day, "price": price,
			"title_width": title_width, "title_height": title_height, "detail_height": detail_height})
		y = bottom
	content.custom_minimum_size.y = y + 8
	content.queue_redraw()
	if not pending_position.is_empty():
		# ScrollContainer needs to update the range before it can restore the offset.
		queue_sort()
		_restore_position.call_deferred()


func _restore_position() -> void:
	if not is_inside_tree() or pending_position.is_empty():
		return
	for row in rows:
		if is_same(row.entry, pending_position.entry):
			scroll_vertical = int(row.top + pending_position.offset)
			break
	pending_position = {}


func _height(text: String, width: float, px: int, minimum: int) -> int:
	return maxi(minimum, ceili(FONT.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, px).y))


func _text(text: String, x: float, y: float, width: float, height: float, px: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var measured := FONT.get_multiline_string_size(text, align, width, px)
	var baseline := y + (height - measured.y) / 2.0 + FONT.get_ascent(px)
	content.draw_multiline_string(FONT, Vector2(x, roundf(baseline)), text, align, width, px, -1, color)


func _icon(entry: Dictionary) -> Texture2D:
	match entry.kind:
		"outgoing", "incoming": return WAGON
		"return": return SCROLL
		"dungeon_failure": return SKULL
		"delivery":
			var art := Game.texture(Game.data.items.get(entry.item, {}).get("image", ""))
			return art if art else icons.market
	return icons.get(entry.kind, icons.explore)


func _draw_entries() -> void:
	var right := size.x - 20
	if rows.is_empty():
		_text("아직 활동 기록이 없습니다.", 0, 22, size.x - 10, 32, 19, Color("#59402c"), HORIZONTAL_ALIGNMENT_CENTER)
		return
	for row in rows:
		if row.bottom < scroll_vertical:
			continue
		if row.top - 40 > scroll_vertical + size.y:
			break
		var entry: Dictionary = row.entry
		var y: int = row.top
		if row.day:
			var center := roundf((size.x - 9) / 2)
			for edge in [14, center + 88]:
				content.draw_rect(Rect2(edge, y - 21, center - 102, 2), Color("#bc905b"))
			_text(entry.date, center - 87, y - 40, 174, 40, 20, Color("#734324"), HORIZONTAL_ALIGNMENT_CENTER)
		else:
			content.draw_rect(Rect2(16, y - 2, right - 19, 1), Color("#dcc49b"))
		var icon := _icon(entry)
		var icon_rect := Rect2(-3, y + 2, 64, 64) if icon == SKULL else Rect2(13, y + 22, 32, 32)
		content.draw_texture_rect(icon, icon_rect, false)
		_text(entry.title, 56, y + 9, row.title_width, row.title_height, 22, Color(COLORS.get(entry.kind, "#302319")))
		_text(entry.detail, 56, y + 12 + row.title_height, right - 56, row.detail_height, 19, Color("#59402c"))
		if not row.price.is_empty():
			var ink := Color("#28602e") if entry.money > 0 else Color("#9b3923")
			_text(row.price, 56, y + 9, right - 85, 30, 21, ink, HORIZONTAL_ALIGNMENT_RIGHT)
			content.draw_texture_rect(COIN, Rect2(right - 24, y + 12, 24, 24), false)
