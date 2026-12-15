extends RefCounted

# One moving link. The teal flash follows the already-resolved damage in hit order.
const TEAL := [Color("2443aa"), Color("1f97de"), Color("32ecf5"), Color("9affff"), Color.WHITE]
const GOLD := [Color("bb511a"), Color("f99022"), Color("ffd638"), Color("fff998"), Color.WHITE]
const MARGIN := Vector2i(32, 32)

var hop: int
var source: Dictionary
var target: Dictionary
var _frame := -1
var _offset := Vector2i.ZERO
var _image: Image
var _texture: ImageTexture
var _origin: Vector2i


func _init(index: int, from_enemy: Dictionary, to_enemy: Dictionary) -> void:
	hop = index
	source = from_enemy
	target = to_enemy


func endpoints(field: Control) -> PackedVector2Array:
	var start: Vector2 = field._weapon_center() if hop == 0 else field._enemy_bounds(source).get_center()
	return PackedVector2Array([start, field._enemy_bounds(target).get_center()])


func draw(field: Control, progress: float, frame: int) -> void:
	var points := endpoints(field)
	var scale: float = field.OBJECT_SCALE
	var offset := Vector2i(((points[1] - points[0]) / scale).round())
	if _frame != frame or offset != _offset:
		_offset = offset
		_frame = frame
		_origin = MARGIN - offset.min(Vector2i.ZERO)
		# Keep the buffer local to this pair, including room for the contact sparks.
		var size := offset.abs() + MARGIN * 2
		if _image == null or _image.get_width() < size.x or _image.get_height() < size.y:
			# Allow a moving enemy to stretch the link without reallocating every frame.
			if _image != null:
				size = size.max(_image.get_size())
			size += Vector2i(24, 24)
			_image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
		else:
			_image.fill(Color.TRANSPARENT)
		_paint(progress, Vector2(offset))
		if _texture == null:
			_texture = ImageTexture.create_from_image(_image)
		elif _texture.get_size() != Vector2(_image.get_size()):
			_texture.set_image(_image)
		else:
			_texture.update(_image)
	var pos := points[0].round() - Vector2(_origin) * scale
	field.world_view.draw_texture_rect(_texture, Rect2(pos, _texture.get_size() * scale), false)


# Deterministic jitter, independent of combat rolls.
func _noise(index: int) -> float:
	return fposmod(sin(index * 73.214 + hop * 5.78) * 53361.347, 1.0)


func _zigzag(a: Vector2, b: Vector2, bend: float, count: int, key: int) -> PackedVector2Array:
	var step := (b - a) / count
	var normal := step.normalized().orthogonal()
	var nodes := PackedVector2Array([a])
	for i in range(1, count):
		var t := float(i) / count
		var offset := bend * (_noise(key + i * 3) * 1.65 - 0.82) * pow(sin(t * PI), 0.54)
		var mid := a.lerp(b, t) + normal * offset
		if i % 3 == 2:
			nodes.append(mid + step * 0.19)
			nodes.append(mid - step * 0.17 - normal * signf(offset) * bend * 0.78)
		else:
			nodes.append(mid)
	nodes.append(b)
	return nodes


# Rasterize on the character art's pixel grid so angled bolts keep crisp edges.
func _dot(pos: Vector2, radius: int, ink: Color) -> void:
	var center := Vector2i(pos.round()) + _origin
	if radius == 0:
		_image.set_pixelv(center, ink)
		return
	for y in range(-radius, radius + 1):
		var dx := floori(sqrt(radius * radius + floori(radius * 0.5) - y * y))
		_image.fill_rect(Rect2i(center.x - dx, center.y + y, 2 * dx + 1, 1), ink)


func _stroke(a: Vector2, b: Vector2, radius: int, ink: Color) -> void:
	var span := (b - a).abs()
	var count := maxi(1, ceili(maxf(span.x, span.y)))
	for i in range(count + 1):
		_dot(a.lerp(b, float(i) / count), radius, ink)


func _arc(nodes: PackedVector2Array, weight: int, alpha: float, palette := TEAL) -> void:
	if alpha < 0.04:
		return
	# Paint from the halo to the white core. Dim forks use only the pale line.
	var first := 0 if weight == 2 else (2 if weight == 1 else 3)
	var last := 4 if weight == 0 else 5
	const OPACITY := [0.19, 0.68, 0.97, 1.0, 1.0]
	for layer in range(first, last):
		var ink := Color(palette[layer], OPACITY[layer] * alpha)
		for j in range(1, nodes.size()):
			_stroke(nodes[j - 1], nodes[j], maxi(0, weight + 2 - layer), ink)


func _glint(pos: Vector2, size: float, alpha: float, palette := TEAL) -> void:
	if size < 0.25:
		return
	_dot(pos, roundi(size * 0.5), Color(palette[2], 0.68 * alpha))
	var extent := roundi(size)
	for arm: Vector2 in [Vector2.DOWN * extent, Vector2.RIGHT * roundi(extent * 0.72)]:
		_stroke(pos - arm, pos + arm, 0, Color(palette[3], alpha))
	_dot(pos, roundi(size * 0.22), Color(palette[4], alpha))


func _impact(pos: Vector2, life: float) -> void:
	for i in 7:
		var t := (life - _noise(i + 1) * 0.27) * 1.36
		if t <= 0 or t >= 1:
			continue
		var ray := Vector2.from_angle(TAU * i / 7 + 0.12 * _noise(i + 25)) * Vector2(1, 0.79)
		var reach := 16 * (0.54 + 0.46 * _noise(i + 20))
		var tip := pos + ray * (5 + reach * (1 - pow(1 - t, 2))) - Vector2(0, 10 * sin(t * PI))
		var alpha := 1.0 - smoothstep(0.55, 1, t)
		if i % 4 == 0:
			_glint(tip, 2.6 * sin(t * PI), alpha, GOLD)
		else:
			_stroke(tip - ray * (1 - t) * 4, tip, 0, Color(GOLD[2], alpha * 0.94))
			_dot(tip, 0, Color(Color.WHITE, alpha))
	_glint(pos, 7 * (1 - life), 1 - life * 0.6)


func _paint(t: float, end: Vector2) -> void:
	var phase := floori(t * 10)
	var key := phase * 83 + hop * 71
	var ray := end.normalized()
	var normal := ray.orthogonal()
	var start := ray * 10 if hop == 0 else Vector2.ZERO
	var lead := t * 5.15 - hop
	var power := smoothstep(-0.55, 0.13, lead) * (1 - smoothstep(1, 2.4, lead))
	var alpha := (1 - smoothstep(0.66, 1, t)) * (0.62 + power * 0.38)
	var nodes := _zigzag(start, end, 6 + 2 * power, maxi(6, roundi(end.length() / 9)), key)
	var mid := nodes[nodes.size() >> 1]
	_arc(_zigzag(mid, mid + ray * 15 + normal * (8 if phase % 2 else -8), 4, 5, key + 19), 0, alpha * 0.77)
	if power > 0.38:
		_arc(_zigzag(start, end, 10, maxi(5, roundi(end.length() / 11)), key + 32), 0, alpha * 0.82)
		for i: int in [2, nodes.size() - 3]:
			var pos := nodes[i]
			var fork := pos + normal * (10 if i == 2 else -10) + ray * 6
			_arc(_zigzag(pos, fork, 4, 5, key + i + 21), 0, alpha * 0.83, GOLD)
	_arc(nodes, 2 if power > 0.86 else 1, alpha)
	if hop == 0:
		_glint(start, 4.5 * (1 - t), alpha, GOLD)
	if lead >= 0 and lead < 1:
		var step := lead * (nodes.size() - 1)
		_glint(nodes[floori(step)].lerp(nodes[ceili(step)], fmod(step, 1)), 4.8, 1, GOLD)
	var life := (lead - 0.56) / 2.05
	if life > 0 and life < 1:
		_impact(end, life)
	elif lead < 1:
		_glint(end, 2, alpha)
