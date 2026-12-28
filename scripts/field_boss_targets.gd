extends Node2D

# Kept outside the translucent party CanvasGroup so both meters show the same
# colors. This overlay has no input surface and holds no references to actors.
const Threat := preload("res://scripts/field_threat.gd")
const ART := [
	".......kkk.......",
	".......kyk.......",
	".....kkkykkk.....",
	"...kkhhkrkrrkk...",
	"...khhkkrkkrrk...",
	"..khhk.kkk.krrk..",
	"..khk..kkk..krk..",
	"kkkkkkkrrrkkkkkkk",
	"kyyrrkkryrkkrryyk",
	"kkkkkkkrrrkkkkkkk",
	"..krk..kkk..krk..",
	"..krrk.kkk.krrk..",
	"...krrkkrkkrrk...",
	"...kkrrkrkrrkk...",
	".....kkkykkk.....",
	".......kyk.......",
	".......kkk.......",
]
const INK := {"k":Color("241516"), "r":Color("ff453e"), "h":Color("ffb085"), "y":Color("fff0b5")}
var centers := PackedVector2Array()
var _icon: ImageTexture


func refresh(field: Control) -> void:
	var next := PackedVector2Array()
	for enemy: Dictionary in field.enemies:
		if enemy.hp <= 0 or enemy.get("behavior") != field.Behavior.CHASE or not Threat.boss(field, enemy):
			continue
		# Follow pursuit, never a candidate, an old swing or a projectile in flight.
		var key := Threat.current(enemy)
		if not field.threat.alive(key):
			continue
		var point := Vector2.ZERO
		if key == Threat.PLAYER:
			var hp: Control = field.resources.hp.meter
			point = to_local(hp.global_position) + Vector2(-24, hp.size.y * 0.5)
		elif field.party_hud:
			point = field.party_hud.target_center(field.threat.units[key])
		if point != Vector2.ZERO and not next.has(point.round()):
			next.append(point.round())
	if centers != next:
		centers = next
		queue_redraw()


func _draw() -> void:
	if centers.is_empty():
		return
	if not _icon:
		var pixels := Image.create_empty(17, 17, false, Image.FORMAT_RGBA8)
		for y in ART.size():
			for x in ART[y].length():
				var color: String = ART[y][x]
				if color != ".":
					pixels.set_pixel(x, y, INK[color])
		_icon = ImageTexture.create_from_image(pixels)
	for center in centers:
		draw_texture_rect(_icon, Rect2(center - Vector2(17, 17), Vector2(34, 34)), false)
