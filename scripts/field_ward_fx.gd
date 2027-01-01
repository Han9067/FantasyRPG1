extends "res://scripts/field_holy_fx.gd"

const RADIUS := 19.0
const HALF_TEXTURE := 22
const IMPACT_TIME := 0.44
const BREAK_TIME := 0.85
static var _lens: ImageTexture


# Bake the transparent center, golden rim and light falloff just once.
static func _glass() -> ImageTexture:
	if _lens:
		return _lens
	var size := HALF_TEXTURE * 2
	var image := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var pixel := Vector2(x, y) - Vector2.ONE * (HALF_TEXTURE - 0.5)
			var d := (pixel.length() - RADIUS) * 1.85
			var light := 0.5 + 0.5 * cos(2.0 * (pixel.angle() + 2.19))
			var color: Color
			if d > 1.35:
				color = Color(AMBER, 0.32 * (1.0 - smoothstep(1.35, 5.85, d)))
			elif d > 0.1:
				color = Color(ORANGE.lerp(AMBER, 0.47), 0.90)
			elif d > -1.1:
				color = GOLD.lerp(IVORY, 0.39 + light * 0.61)
			elif d > -2.45:
				color = Color(AMBER.lerp(PALE, light * 0.68), 0.63 + 0.28 * light)
			else:
				var fresnel := pow(maxf(0.0, 1.0 + d / (RADIUS * 1.85)), 6.0)
				color = Color(AMBER.lerp(GOLD, 0.57 + 0.38 * light), 0.061 + fresnel * (0.41 + 0.29 * light))
			image.set_pixel(x, y, color)
	_lens = ImageTexture.create_from_image(image)
	return _lens


static func _visibility(ward: Dictionary, clock: float) -> float:
	var remaining: float = ward.until - clock
	var alpha := smoothstep(0, 0.16, clock - ward.start) * smoothstep(0, 0.48, remaining)
	if ward.get("broken", false):
		alpha *= 1.0 - smoothstep(0.016, 0.115, clock - ward.hit)
	return alpha


static func ground(v: Node2D, feet: Vector2, ward: Dictionary, clock: float) -> void:
	if ward.is_empty():
		return
	var alpha := _visibility(ward, clock)
	if alpha < 0.001:
		return
	_prepare()
	var age: float = clock - ward.start
	var spawn := _fade(age, 0.13, 0.24, 0.70)
	var center := feet + Vector2.UP * RADIUS
	_glow(v, feet + Vector2.UP * 4, Vector2(29, 10), Color(AMBER, alpha * (0.50 + spawn * 0.44)))
	_glow(v, center, Vector2.ONE * 34, Color(AMBER, alpha * (0.36 + spawn * 0.61)))
	if age < 0.69:
		for i in 10:
			var t := clampf((age - 0.017 * (i % 6)) / 0.51, 0, 1)
			var ray := Vector2.from_angle(i * TAU / 10 - 0.27 + 0.24 * t)
			var point := center + ray * (RADIUS + 15 * pow(1.0 - t, 2))
			var power := sin(t * PI)
			_glow(v, point, Vector2.ONE * 7, Color(AMBER, power * 0.8))
			_bar(v, point, 2.2, 2.2, Color(IVORY, power))
			v.draw_line(point.round(), (point + ray * power * 4).round(), Color(GOLD, power * 0.88), 1.1)


static func front(v: Node2D, feet: Vector2, ward: Dictionary, clock: float) -> void:
	if ward.is_empty() or clock < ward.start:
		return
	var broken: bool = ward.get("broken", false)
	var since_hit: float = clock - ward.get("hit", -INF)
	if (broken and since_hit >= BREAK_TIME) or (not broken and clock >= ward.until):
		return
	_prepare()
	var center := (feet + Vector2.UP * RADIUS).round()
	# A weakened ward dims at half strength. Only the hit that uses it up shatters it.
	var stage := 2 if broken else (1 if ward.amount * 2 <= ward.max else 0)
	var alpha := _visibility(ward, clock)
	if alpha >= 0.001:
		var strength: float = [0.94, 0.78, 0.96][stage] if ward.amount < ward.max else 1.0
		_shell(v, center, clock - ward.start, alpha * strength, since_hit)
	if since_hit >= 0 and since_hit < IMPACT_TIME:
		var direction: Vector2 = ward.get("direction", Vector2.RIGHT)
		_impact(v, center, since_hit, stage, direction.angle())
	if broken and since_hit >= 0:
		_burst(v, center, since_hit)


static func _shell(v: Node2D, center: Vector2, age: float, alpha: float, since_hit: float) -> void:
	var pulse := _fade(age, 0.13, 0.25, 0.65)
	var scale := 1.0 - 0.43 * pow(1.0 - minf(1.0, age / 0.23), 3.0) + 0.09 * _fade(age, 0.23, 0.23, 0.43)
	if since_hit >= 0 and since_hit < 0.30:
		scale += -0.063 * _fade(since_hit, 0.038, 0.04, 0.112) + 0.041 * _fade(since_hit, 0.13, 0.13, 0.29)
	var radius := RADIUS * scale
	var half := Vector2.ONE * roundf(HALF_TEXTURE * scale)
	v.draw_texture_rect(_glass(), Rect2(center - half, half * 2), false, Color(Color.WHITE, alpha))
	if pulse > 0.01:
		_glow(v, center, Vector2.ONE * radius * 1.45, Color(PALE, pulse * 0.28))
		var sweep := PI * smoothstep(0.0, 0.29, age)
		_rim(v, center, Vector2.ONE * radius, -PI * 0.5 - sweep, 2 * sweep, Color(IVORY, pulse), 1.95)
	var drift := 0.14 * sin(age * 2.4)
	for side in 2:
		var angle := -2.21 + PI * side + drift
		var intensity := alpha * (0.82 + 0.16 * sin(3.2 * age + 3 * side))
		_rim(v, center, Vector2.ONE * (radius - 1.9), angle - 0.37, 0.51, Color(PALE, intensity * 0.67), 1.25)
		_rim(v, center, Vector2.ONE * (radius - 2.5), angle - 0.29, 0.32, Color(IVORY, intensity * 0.92), 1.1)
		_rim(v, center, Vector2.ONE * (radius - 2.5), angle + 0.21, 0.08, Color(IVORY, intensity), 1.7)
		var point := center + Vector2.from_angle(angle - 0.10) * radius
		_glow(v, point, Vector2.ONE * 8, Color(GOLD, 0.47 * intensity))
		var glint := pow(0.50 + 0.50 * cos(4.3 * age + side * 3.2 - 1.35), 4)
		_star(v, point, 1.1 + glint * 1.7 + pulse * 1.6, intensity)
	for i in 6:
		var t := fposmod(age * 0.61 + i * 0.618, 1.0)
		var point := center + Vector2.from_angle(i * 2.41 + 0.92 * t) * (radius - 1 + sin(PI * t) * 5)
		_gem(v, point, 1.12 * sin(t * PI), Color(IVORY, alpha * sin(PI * t)))


static func _impact(v: Node2D, center: Vector2, age: float, stage: int, angle: float) -> void:
	var power := 1.0 - age / IMPACT_TIME
	var flash := 1.0 - smoothstep(0.028, 0.22, age)
	var edge := center + Vector2(RADIUS - 1, -2).rotated(angle)
	_glow(v, edge, Vector2.ONE * 18, Color(AMBER, 0.89 * flash))
	_glow(v, edge, Vector2.ONE * 10, Color(PALE, 0.95 * flash))
	_star(v, edge, 4.4 * flash, flash, 1.23)
	# The shock wave travels from the impact point across the near face of the sphere.
	var phase := 2.99 * (1.0 - power * power)
	var wave := sin(phase) * RADIUS
	var inset := center + Vector2.from_angle(angle) * (RADIUS * cos(phase))
	var alpha := _fade(age, 0.045, 0.085, 0.435) * (0.35 if stage == 2 else 1.0)
	if wave > 2.0 and alpha > 0.003:
		var radii := Vector2(maxf(1.0, wave * 0.29 * cos(phase)), wave)
		_rim(v, inset, radii, 0.5 * PI, PI, Color(AMBER, alpha * 0.48), 2.8, angle)
		_rim(v, inset, radii, 0.5 * PI, PI, Color(PALE, alpha * 0.82), 1.1, angle)
		for side: int in [-1, 1]:
			var edge_phase := angle + side * phase
			_rim(v, center, Vector2.ONE * RADIUS, edge_phase - side * 0.77, side * 0.77, Color(GOLD, alpha * 0.82), 3)
			_rim(v, center, Vector2.ONE * RADIUS, edge_phase - side * 0.53, side * 0.53, Color(IVORY, alpha), 1.45)
			_star(v, center + Vector2.from_angle(edge_phase) * RADIUS, 3.1 * alpha, alpha)
	for i in 6:
		var ray := Vector2.from_angle(angle + (i / 5.0 - 0.5) * 2.64 + (0.14 if i % 2 else -0.14))
		var distance := 2.0 + (1.0 - power * power) * (14 + (i * 7 + stage * 3) % 16)
		var point := edge + ray * distance + Vector2.DOWN * age * age * 53.0
		v.draw_line((point - ray * power * 6).round(), point.round(), Color(GOLD, power), 1.35)
		_gem(v, point, power * 1.65, Color(IVORY, power))


static func _burst(v: Node2D, center: Vector2, age: float) -> void:
	var flash := 1 - smoothstep(0.01, 0.145, age)
	_glow(v, center, Vector2.ONE * 37, Color(GOLD, 0.67 * flash))
	for i in 15:
		var t := (age - 0.009 * (i % 5)) / (0.46 + 0.033 * ((i * 11) % 8))
		if t < 0 or t >= 1:
			continue
		var ray := Vector2.from_angle(i * TAU / 15 + 0.06 * sin(11.0 * i))
		var distance := (1.0 - pow(1.0 - t, 2.3)) * (8 + (i * 23) % 15)
		var point := center + ray * (RADIUS + distance) + Vector2.DOWN * (32 * t * t - 16 * t)
		var alpha := 1.0 - smoothstep(0.32, 1.0, t)
		var tangent := ray.orthogonal().rotated(t * (2.5 if i % 2 else -2.5))
		var scale := (0.75 + 0.38 * sin(i * 3.48)) * (1.0 - 0.86 * t)
		_glow(v, point, Vector2.ONE * 8, Color(AMBER, 0.78 * alpha))
		if scale > 0.37:
			var tip := tangent * 3.8 * scale
			var triangle := PackedVector2Array([point - tip, point + tip, point + tangent.orthogonal() * 2.45 * scale])
			v.draw_colored_polygon(triangle, Color(GOLD if i % 3 else AMBER, 0.86 * alpha))
			v.draw_line(triangle[0], triangle[1], Color(IVORY, alpha), 1.26)
		else:
			_gem(v, point, 1.5 * alpha, Color(PALE, alpha))
		if i % 3 == 0:
			_star(v, point, 3.65 * sin(PI * t), alpha)
		var mote := center + ray.rotated(0.12) * (RADIUS + distance * 0.6) + Vector2.DOWN * 12 * t
		_bar(v, mote, 1.35, 2.0, Color(IVORY, alpha))


# Rotate the impact ellipse before snapping vertices to the field's pixel grid.
static func _rim(v: Node2D, at: Vector2, radii: Vector2, start: float, span: float,
		color: Color, width: float, angle := 0.0) -> void:
	if color.a <= 0.01:
		return
	var steps := clampi(ceili(radii.x * absf(span) * 0.58), 10, 186)
	var points := PackedVector2Array()
	for i in steps + 1:
		var offset := radii * Vector2.from_angle(start + span * i / steps)
		var point := (at + offset.rotated(angle)).round()
		if i == 0 or point != points[-1]:
			points.append(point)
	if points.size() >= 2:
		v.draw_polyline(points, color, width)


static func _gem(v: Node2D, at: Vector2, radius: float, color: Color) -> void:
	if radius >= 0.5:
		_diamond(v, at - Vector2.ONE * 0.5, roundi(radius), color)
	elif radius >= 0.35:
		_bar(v, at, 1, 1, color)


static func _star(v: Node2D, at: Vector2, size: float, alpha: float, stretch := 1.0) -> void:
	if size < 0.8 or alpha < 0.01:
		return
	_glow(v, at, Vector2.ONE * size * 2.7, Color(AMBER, alpha * 0.72))
	_bar(v, at, 1, 2.65 * size * stretch, Color(PALE, alpha))
	_bar(v, at, 1.9 * size, 1, Color(PALE, alpha))
	_gem(v, at, maxf(1, size * 0.41), Color(PALE, alpha))
	_bar(v, at, 1, size * 1.4 * stretch, Color(IVORY, alpha))
	_bar(v, at, size, 1, Color(IVORY, alpha))
	_gem(v, at, maxf(1, size * 0.21), Color(IVORY, alpha))
