extends RefCounted

const Humanoid := preload("res://scripts/field_humanoid.gd")
const Preview := preload("res://scripts/adventurer_preview.gd")
const Weapon := preload("res://scripts/field_weapon.gd")
const Circle := preload("res://scripts/field_bandit_spin_fx.gd")
const GROUND := preload("res://resource/Sprites/VFX/monster/knight_smash.png")
const FLASH := preload("res://resource/Sprites/VFX/monster/knight_smash_flash.png")
const TRAIL := [Color("ce87377e"), Color("ffd889e6"), Color("fff7d8")]
const WIDTHS := [17.0, 10.0, 4.0]


static func _frame(canvas: Node2D, sheet: Texture2D, at: Vector2, t: float, cols: int, count: int) -> void:
	var index := roundi(t * 60)
	if t < 0 or index >= count:
		return
	var cell := Vector2.ONE * (sheet.get_width() / float(cols))
	var src := Rect2(Vector2(index % cols, floori(index / float(cols))) * cell, cell)
	canvas.draw_texture_rect_region(sheet, Rect2(at.round() - cell, cell * 2), src)


static func ground(canvas: Node2D, at: Vector2, t: float, radius: float, windup: float) -> void:
	# Fade the warning quickly as the shockwave expands over it.
	Circle.warning(canvas, at, radius, t + windup + maxf(t, 0) * 1.2, windup)
	_frame(canvas, GROUND, at, t, 9, 70)


static func flash(canvas: Node2D, at: Vector2, t: float) -> void:
	_frame(canvas, FLASH, at, t, 3, 9)


# Local left-facing pose. The blade, both hands and trail share this transform.
static func _pose(t: float, rest: Vector2, trail := false) -> Transform2D:
	var up := smoothstep(-1.46, -0.66, t)
	var back := smoothstep(-0.62, -0.185, t)
	var down := pow(clampf((t + 0.2) / 0.2, 0, 1), 1.78)
	var settle := sin(PI * clampf(t / 0.17, 0, 1))
	var recover := smoothstep(0.62, 1.21, t)
	var hand := rest.lerp(Vector2(-11, -48), up)
	hand += Vector2(-8, -3) * sin(up * PI) + Vector2(8, -3) * back
	hand = hand.lerp(Vector2(-21, -14), down) + Vector2(-18, -2) * sin(PI * down) + Vector2(0, -3) * settle
	hand = hand.lerp(rest, recover) + Vector2(-10, 1) * sin(PI * recover)
	var angle := lerpf(0.24 * up + 0.39 * back, -1.94, down) + 0.045 * settle
	return Transform2D(angle * (1 - recover), Vector2.ONE * Weapon.SCALE, 0, hand if trail else hand.round())


static func _trail(canvas: Node2D, t: float, rest: Vector2) -> void:
	var start := maxf(-0.173, t - 0.1)
	var stop := minf(0, t)
	if t < -0.14 or start + 0.002 >= stop:
		return
	for j in TRAIL.size():
		var poly := PackedVector2Array()
		for i in range(41):
			var f := (i if i <= 20 else 41 - i) / 20.0
			var step := _pose(lerpf(start, stop, f), rest, true)
			var reach := 32 - j * 0.7
			if i > 20:
				reach -= WIDTHS[j] * f
			poly.append(step * Vector2(0, -reach))
		canvas.draw_colored_polygon(poly, TRAIL[j])


static func swing(canvas: Node2D, body: Humanoid, feet: Vector2, t: float, tint: Color) -> void:
	var item := body.sprite()
	var art := Game.texture(Preview.ROOT + item.path + ".png")
	var rest := (Preview.preview_weapon_center(item) + Preview.palm_offset(item) - Preview.FEET) * Weapon.SCALE
	var mirror := Transform2D(0, Vector2(-body.facing, 1), 0, feet.round())
	var pose := mirror * _pose(t, rest)
	var grip := body.grip_hand(item)
	var lean := smoothstep(-0.13, 0.01, t) - smoothstep(0.46, 1.07, t)
	canvas.draw_set_transform_matrix(mirror.scaled_local(Vector2.ONE * Weapon.SCALE))
	body._draw_body(canvas, tint, Vector2(-roundf(2 * lean), roundf(lean)))
	canvas.draw_set_transform_matrix(mirror)
	_trail(canvas, t, rest)
	canvas.draw_set_transform_matrix(pose)
	canvas.draw_texture_rect(art, Weapon.held_rect(art, item), false, tint)
	Preview.draw_centered(canvas, grip, Vector2.ZERO, false, tint)
	Preview.draw_centered(canvas, grip, Preview.support_offset(item), false, tint)
	canvas.draw_set_transform(Vector2.ZERO)
	if t > -0.52 and t < -0.185:
		var tip := (pose * Vector2(0, -33)).round()
		var w := roundf(14 * sin(PI * (t + 0.52) / 0.335))
		canvas.draw_rect(Rect2(tip - Vector2(w, 1), Vector2(2 * w, 2)), Color("ffe296"))
		canvas.draw_rect(Rect2(tip - Vector2(1, w), Vector2(2, 2 * w)), Color("fffce0"))
		canvas.draw_rect(Rect2(tip - Vector2(3, 3), Vector2(6, 6)), Color("fffde7"))
