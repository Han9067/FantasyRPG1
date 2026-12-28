extends RefCounted

const Hero := preload("res://scripts/adventurer_preview.gd")
const SCALE := Hero.FieldWeapon.SCALE
const SPACING := 54.0
const SPEED := 220.0

var actors: Array[Dictionary] = []
var _extent := Vector2.ZERO
var _leader: Vector2
var _boss: Vector2


func _init(field, participants: Array, slots: PackedVector2Array) -> void:
	_leader = slots[0]
	_boss = field.enemies[0].at
	# Resolve the same equipment and cosmetic overrides as the town square once.
	var preview := Hero.new()
	for i in range(1, participants.size()):
		var person: Dictionary = participants[i].actor
		var at := slots[i]
		var actor := {"kind":"raid_member", "member":participants[i], "at":at,
			"offset":at - _leader, "goal":at, "route":PackedVector2Array(),
			"route_goal":at, "repath_at":0.0, "facing":-1 if at.x < _boss.x else 1,
			"motion":float(i % 4), "walking":false}
		_extent = _extent.max((at - _leader).abs())
		if Game.data.monsters.has(person.get("kind", "")):
			# Only enrolled pets enter. Do not append them to the combat AI list.
			var pet: Dictionary = field._spawn(person.kind, at, person.get("weapon", ""))
			if pet.has("animal"):
				actor.beast = pet.animal
			elif pet.has("humanoid"):
				actor.rig = pet.humanoid
			elif person.kind == "slime":
				actor.frames = field.SLIME_FRAMES
			else:
				actor.frames = [field._enemy_texture(pet)]
		elif person.has_all(["appearance", "equipment", "gender", "hideHelmet"]):
			preview.use_npc(person)
			actor.look = preview.appearance
			actor.second = preview.offhand_weapon
		else:
			# Early save slots may have only the companion's name.
			actor.look = {"gender":0, "armor":"Shirt", "skin":1, "eye":1, "hair":1, "color":0, "weapon":{}}
			actor.second = {}
		actors.append(actor)
	preview.free()


func _available(field, point: Vector2, reserved: PackedVector2Array) -> bool:
	if not field._passable(point):
		return false
	for other in reserved:
		if point.distance_squared_to(other) < SPACING * SPACING:
			return false
	return true


func _targets(field, player: Vector2, boss: Vector2) -> void:
	_leader = player
	_boss = boss
	# Keep the wings together along the walls. Reserve individual standing
	# positions instead of sending everyone to the player's nearest open cell.
	var anchor := player.clamp(Vector2(220 + _extent.x, 300), field.world_size - _extent - Vector2(220, 160))
	var reserved := PackedVector2Array([player, boss])
	for actor in actors:
		var target: Vector2 = anchor + actor.offset
		if not _available(field, target, reserved):
			for i in 48:
				var candidate := target + Vector2.RIGHT.rotated(i * TAU / 8.0) * (SPACING + 2) * (1 + floori(i / 8.0))
				if _available(field, candidate, reserved):
					target = candidate
					break
			if not _available(field, target, reserved):
				target = actor.at
		actor.goal = target
		reserved.append(target)


func advance(field, delta: float) -> void:
	var player: Vector2 = field.position_on_map
	var boss: Vector2 = field.enemies[0].at
	if player.distance_squared_to(_leader) >= 36 or boss.distance_squared_to(_boss) >= 144:
		_targets(field, player, boss)
	var occupied := PackedVector2Array([player, boss])
	for actor in actors:
		var before: Vector2 = actor.at
		if before.distance_squared_to(actor.goal) > 1:
			field._pursue_point(actor, actor.goal, SPEED * delta)
		# Keep separation pushes on the same collision path as ordinary steps.
		for other in occupied:
			var separation: Vector2 = actor.at - other
			if separation.length_squared() >= 40 * 40:
				continue
			var away := separation.normalized() if not separation.is_zero_approx() else Vector2.RIGHT
			var push := away * (40.0 - separation.length())
			# Without a lateral step a complete row can queue forever behind
			# the knight when walking exactly along his horizontal axis.
			var course: Vector2 = actor.goal - actor.at
			if course.dot(away) < 0.0:
				var side := away.orthogonal()
				push += side * minf(SPEED * delta, 10) * (-1 if side.dot(course) < 0 else 1)
			var next: Vector2 = field._move(actor.at, push)
			if field._open_segment(before, next):
				actor.at = next
		occupied.append(actor.at)
		var moved: Vector2 = actor.at - before
		if actor.has("beast"):
			actor.beast.advance(moved, delta)
		elif actor.has("rig"):
			actor.rig.advance(before, actor.at, Rect2(), false, delta)
		else:
			actor.walking = moved.length_squared() > 0.01
			if absf(moved.x) > 0.1:
				actor.facing = -1 if moved.x > 0 else 1
			actor.motion = fmod(actor.motion + delta * (12 if actor.walking else 6), 4.0)


static func draw_shadow(canvas: CanvasItem, actor: Dictionary) -> void:
	var at: Vector2 = actor.at.round()
	if actor.has("beast"):
		actor.beast.draw_shadow(canvas, at, SCALE)
	elif actor.has("rig") and actor.rig.ground_shadow:
		actor.rig.draw_ground_shadow(canvas, at)
	elif actor.has("look") or (actor.has("rig") and not actor.rig.look.is_empty()):
		Hero.draw_ground_shadow(canvas, at + Vector2.DOWN * SCALE, SCALE)


static func draw_fallen(canvas: CanvasItem, actor: Dictionary) -> void:
	var at: Vector2 = actor.at.round() + Vector2(-24 * actor.facing, -4)
	var pose := Transform2D(PI * actor.facing / 2, Vector2(actor.facing, 1) * SCALE, 0, at)
	canvas.draw_set_transform_matrix(pose.translated_local(-Hero.FEET))
	Hero.draw_body(canvas, actor.look, 0, false, Color("#aa9c92cc"), Vector2.ZERO)
	canvas.draw_set_transform(Vector2.ZERO)


static func draw_body(canvas: CanvasItem, actor: Dictionary, clock: float) -> void:
	var at: Vector2 = actor.at.round()
	if actor.has("beast"):
		actor.beast.draw(canvas, at, SCALE, Color.WHITE)
	elif actor.has("rig"):
		actor.rig.draw(canvas, at, Color.WHITE)
	elif actor.has("frames"):
		var frame: Texture2D = actor.frames[int(clock * 4.0) % actor.frames.size()]
		if frame:
			var size := frame.get_size() * SCALE
			canvas.draw_texture_rect(frame, Rect2(at - size * Vector2(0.5, 1), size), false)
	else:
		var pose := Transform2D(0, Vector2(actor.facing, 1) * SCALE, 0, at)
		canvas.draw_set_transform_matrix(pose.translated_local(-Hero.FEET))
		var age: float = clock - actor.get("taunt_started", -INF)
		var lift := smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(0.22, 0.47, age)) if age < 0.47 else 0.0
		Hero.draw_body(canvas, actor.look, int(actor.motion), actor.walking, Color.WHITE, -Vector2.ONE * lift)
		if lift > 0:
			canvas.draw_set_transform_matrix(pose.translated_local(-Hero.FEET + Vector2(1, -4) * lift))
		Hero.draw_resting_equipment(canvas, actor.look, actor.second, int(actor.motion), actor.walking)
	canvas.draw_set_transform(Vector2.ZERO)
