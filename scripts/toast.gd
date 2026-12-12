extends CanvasLayer

var caption := Label.new()
var timer := Timer.new()


func _ready() -> void:
	# Embedded popup windows occupy layer 1024.
	layer = 1025
	process_mode = Node.PROCESS_MODE_ALWAYS
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	margin.offset_top = 24
	margin.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color(0, 0, 0, 0.85)
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		skin.set_content_margin(side, 20)
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		skin.set_content_margin(side, 10)
	panel.add_theme_stylebox_override("panel", skin)
	margin.add_child(panel)
	panel.add_child(caption)
	caption.add_theme_font_override("font", preload("res://assets/fonts/PFStardust3-Bold.ttf"))
	caption.add_theme_color_override("font_color", Color.WHITE)
	caption.add_theme_font_size_override("font_size", 22)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(timer)
	timer.one_shot = true
	timer.timeout.connect(hide)
	hide()


func post(message: String) -> void:
	if message.is_empty():
		return
	caption.text = message
	var font := caption.get_theme_font("font")
	caption.custom_minimum_size.x = minf(font.get_multiline_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, caption.get_theme_font_size("font_size")).x + 1, minf(600, get_viewport().get_visible_rect().size.x - 76))
	show()
	timer.start(3.3)
