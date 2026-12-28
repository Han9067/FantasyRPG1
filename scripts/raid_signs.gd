extends RefCounted

# One soft red pool for the knight, with pixel embers above it.
static var glow: GradientTexture2D


static func draw_aura(canvas: CanvasItem, at: Vector2, clock: float) -> void:
	if not glow:
		glow = GradientTexture2D.new()
		glow.width = 128
		glow.height = 108
		glow.fill = GradientTexture2D.FILL_RADIAL
		glow.fill_from = Vector2(0.5, 0.5)
		glow.fill_to = Vector2(1, 0.5)
		glow.gradient = Gradient.new()
		glow.gradient.colors = PackedColorArray([Color("#ff2e2770"), Color("#ff171a00")])
	canvas.draw_texture_rect(glow, Rect2(at - Vector2(128, 126), Vector2(256, 216)), false)
	for i in 14:
		var rise := fmod(clock * 0.5 + i * 0.37, 1.0)
		var offset := Vector2((26 + (i * 13) % 47) * (1 if i % 2 else -1), -rise * 64).round()
		var w := 2 if i % 3 else 4
		canvas.draw_rect(Rect2(at + offset, Vector2(w, w)), Color(1, 0.42, 0.31, 1.0 - rise))


static func draw_player(canvas: CanvasItem, feet: Vector2) -> void:
	var top := feet - Vector2(0, 72)
	for row in 5:
		var w := 11 - 2 * row
		canvas.draw_rect(Rect2(top + Vector2(-w, 2 * row), Vector2(w * 2, 4)), Color("#26170f"))
	for row in 4:
		var w := 9 - 2 * row
		canvas.draw_rect(Rect2(top + Vector2(-w, 2 * row + 2), Vector2(w * 2, 2)), Color("#fff5ab") if row == 0 else Color("#ffbe3a"))
