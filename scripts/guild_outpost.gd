extends RefCounted

# All authored coordinates are in 960 x 540 background pixels. Actors use world pixels.
const SCALE := 2
const SIZE := Vector2i(1920, 1080)
const CELL := 12
const SITES := {
	"camp": {
		"spawns": [
			Vector2(254, 263), Vector2(360, 203), Vector2(441, 324), Vector2(563, 204),
			Vector2(589, 290), Vector2(726, 255), Vector2(717, 388), Vector2(265, 339),
			Vector2(491, 425), Vector2(662, 284),
		],
		# Tall objects block movement, sight and shots.
		"cover": [
			Rect2(0, 0, 960, 93), Rect2(0, 0, 120, 175), Rect2(0, 353, 108, 187), Rect2(405, 128, 36, 29),
			Rect2(852, 0, 108, 540), Rect2(0, 466, 960, 74), Rect2(760, 404, 200, 136),
			Rect2(98, 361, 106, 150), Rect2(806, 96, 65, 110), Rect2(808, 307, 60, 92), Rect2(769, 366, 45, 54),
			# Canvas tents and supply area, leaving gaps between the rows.
			Rect2(219, 96, 170, 62), Rect2(264, 80, 98, 46), Rect2(439, 63, 124, 55),
			Rect2(627, 100, 119, 56), Rect2(651, 76, 61, 48),
			Rect2(255, 388, 116, 41), Rect2(272, 359, 75, 33),
			Rect2(568, 367, 112, 42), Rect2(587, 337, 69, 36),
		],
		# Low objects can be shot over.
		"props": [
			Rect2(453, 241, 66, 28), Rect2(393, 241, 51, 12), Rect2(521, 241, 51, 12),
			Rect2(460, 291, 51, 12), Rect2(123, 172, 69, 37), Rect2(374, 102, 64, 16),
			Rect2(554, 88, 53, 47), Rect2(720, 153, 47, 31), Rect2(366, 346, 68, 37),
			Rect2(274, 423, 25, 30), Rect2(507, 411, 61, 32), Rect2(703, 323, 65, 24),
			Rect2(796, 274, 31, 29), Rect2(220, 210, 11, 18), Rect2(222, 309, 12, 18),
		],
	},
	"fort": {
		"spawns": [
			Vector2(184, 263), Vector2(320, 237), Vector2(355, 328), Vector2(418, 166),
			Vector2(515, 209), Vector2(512, 353), Vector2(596, 148), Vector2(609, 319),
			Vector2(694, 382), Vector2(772, 314), Vector2(796, 194), Vector2(792, 395),
			Vector2(703, 248),
		],
		# Continuous stockade. The only opening is between the two gate towers.
		"cover": [
			Rect2(0, 0, 242, 159), Rect2(0, 377, 242, 163), Rect2(0, 159, 67, 36),
			Rect2(0, 341, 123, 55), Rect2(230, 0, 730, 108), Rect2(841, 0, 119, 540),
			Rect2(232, 407, 728, 133), Rect2(204, 99, 80, 108), Rect2(205, 311, 80, 114),
			Rect2(231, 303, 30, 24), Rect2(634, 94, 150, 58), Rect2(675, 150, 68, 12),
		],
		"props": [
			Rect2(201, 215, 12, 16), Rect2(273, 199, 12, 16), Rect2(195, 341, 12, 18),
			Rect2(278, 360, 12, 18), Rect2(297, 115, 96, 23), Rect2(448, 107, 67, 34),
			Rect2(541, 125, 23, 25), Rect2(643, 160, 12, 18), Rect2(764, 160, 12, 18),
			Rect2(790, 224, 52, 38), Rect2(612, 248, 16, 23), Rect2(302, 373, 32, 24),
			Rect2(377, 371, 32, 24), Rect2(459, 384, 67, 26), Rect2(565, 384, 47, 30),
		],
	},
	"redcamp": {
		"spawns": [
			Vector2(222, 253), Vector2(330, 212), Vector2(311, 331), Vector2(414, 245),
			Vector2(648, 208), Vector2(674, 327), Vector2(778, 277), Vector2(522, 378),
			Vector2(395, 294), Vector2(504, 190),
		],
		"cover": [
			Rect2(0, 0, 960, 84), Rect2(0, 0, 168, 160), Rect2(0, 385, 151, 155),
			Rect2(874, 0, 86, 540), Rect2(0, 464, 960, 76), Rect2(818, 387, 142, 153), Rect2(825, 85, 60, 85),
			Rect2(348, 75, 71, 69), Rect2(419, 75, 171, 69), Rect2(236, 100, 123, 55), Rect2(659, 100, 121, 55),
			Rect2(179, 73, 59, 46), Rect2(749, 73, 76, 75), Rect2(180, 365, 59, 47),
			Rect2(748, 365, 73, 100), Rect2(240, 386, 128, 50), Rect2(264, 355, 74, 35),
			Rect2(652, 383, 125, 47), Rect2(680, 353, 69, 34),
		],
		"props": [
			Rect2(472, 260, 66, 29), Rect2(479, 300, 52, 13), Rect2(334, 142, 65, 23),
			Rect2(389, 153, 29, 20), Rect2(603, 153, 29, 20), Rect2(755, 148, 58, 34),
			Rect2(177, 189, 30, 21), Rect2(817, 189, 30, 21), Rect2(177, 351, 30, 22),
			Rect2(817, 351, 30, 22), Rect2(373, 353, 32, 25), Rect2(411, 369, 32, 25),
			Rect2(538, 342, 69, 23), Rect2(598, 382, 65, 34), Rect2(743, 424, 26, 26),
			Rect2(149, 442, 60, 31),
		],
	},
}

var movement := AStarGrid2D.new()
var sight := AStarGrid2D.new()


static func spawn_at(site: String, index: int, leader: bool) -> Vector2:
	# The leader's quest index depends on the rolled population, but its location is fixed.
	var spawns: Array = SITES[site].spawns
	return spawns.back() * SCALE if leader else spawns[index] * SCALE


func _init(site: String) -> void:
	for grid: AStarGrid2D in [movement, sight]:
		grid.region = Rect2i(Vector2i.ZERO, SIZE / CELL)
		grid.cell_size = Vector2.ONE * CELL
		grid.offset = grid.cell_size / 2
		grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		grid.update()
	for rect: Rect2 in SITES[site].cover:
		_block(sight, rect)
	for rect: Rect2 in SITES[site].cover + SITES[site].props:
		# Allow for the actor's feet when planning routes as well as when moving.
		_block(movement, rect.grow(5))
	# Match the 24 px clamp at the west exit.
	movement.fill_solid_region(Rect2i(0, 0, 24 / CELL, movement.region.size.y), true)


func _block(grid: AStarGrid2D, rect: Rect2) -> void:
	var start := Vector2i((rect.position * SCALE / CELL).floor())
	var end := Vector2i((rect.end * SCALE / CELL).ceil())
	grid.fill_solid_region(Rect2i(start, end - start).intersection(grid.region), true)


# Sample at half-cell intervals, rejecting diagonal shortcuts at blocked corners.
func clear_segment(grid: AStarGrid2D, from: Vector2, to: Vector2) -> bool:
	var previous := Vector2i((from / CELL).floor())
	if not grid.is_in_boundsv(previous) or grid.is_point_solid(previous):
		return false
	var steps := maxi(1, ceili(from.distance_to(to) / (CELL * 0.5)))
	for i in range(1, steps + 1):
		var cell := Vector2i((from.lerp(to, float(i) / steps) / CELL).floor())
		if cell == previous:
			continue
		if not grid.is_in_boundsv(cell) or grid.is_point_solid(cell):
			return false
		if cell.x != previous.x and cell.y != previous.y:
			if grid.is_point_solid(Vector2i(previous.x, cell.y)) or grid.is_point_solid(Vector2i(cell.x, previous.y)):
				return false
		previous = cell
	return true
