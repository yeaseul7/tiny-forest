extends RefCounted

# 각 소품의 원점은 바닥 중앙이다. 담장의 사선 방향에 맞춰 접지면도 기울인다.
const FEET := {
	&"house": Vector2(0, 0), &"jars": Vector2(-98, 32),
	&"platform": Vector2(85, 39), &"wall_left": Vector2(-147, 43),
	&"wall_right": Vector2(147, 43),
}
const BASES := {
	&"house": [Vector2(-128,-39), Vector2(128,-39), Vector2(128,-3), Vector2(-128,-3)],
	&"jars": [Vector2(-22,-12), Vector2(20,-12), Vector2(22,-4), Vector2(0,0), Vector2(-22,-3)],
	&"platform": [Vector2(-32,-14), Vector2(32,-14), Vector2(32,-1), Vector2(-32,-1)],
	&"wall_left": [Vector2(-19,-8), Vector2(15,-29), Vector2(19,-25), Vector2(-14,0)],
	&"wall_right": [Vector2(-19,-25), Vector2(-15,-29), Vector2(19,-8), Vector2(14,0)],
}
var lot := Rect2i()
var yard := Rect2()
var world_bounds := Rect2()
var door := Vector2.ZERO
var outlines: Array[PackedVector2Array] = []

func configure(grid: RefCounted, occupied := {}, saved: Variant = null, player_cell := Vector2i(-1,-1)) -> void:
	lot = Rect2i()
	yard = Rect2()
	world_bounds = Rect2()
	outlines.clear()
	var preferred := Vector2i(grid.bed_rect.get_center().x + 2, grid.home.position.y - 3)
	if grid.layout.generation >= 8:
		preferred.x = floori(grid.trail_exit_x)
	var world := Rect2i(Vector2i.ZERO, grid.size)
	# 이전 저장의 채집물·설치물·캐릭터를 보존하고 다음 로드에서도 같은 터를 사용한다.
	var candidates: Array[Vector2i] = []
	for dy in [0, -2, -4]:
		for dx in [0, -2, 2, -4, 4, -7, 7]:
			candidates.append(preferred + Vector2i(dx, dy))
	if saved is Vector2i and candidates.has(saved):
		candidates.erase(saved)
		candidates.push_front(saved)
	for cell in candidates:
		var area := Rect2i(cell - Vector2i(5,4), Vector2i(11,7))
		if not world.encloses(area) or (cell != saved and area.has_point(player_cell)):
			continue
		if not _available(grid, area, occupied):
			continue
		world_bounds = Rect2(Vector2(area.position) * grid.tile_size, Vector2(area.size) * grid.tile_size)
		lot = area
		door = grid.cell_center(cell)
		var pixel: float = grid.tile_size / 32.0
		yard = Rect2(door + Vector2(-157, -5) * pixel, Vector2(314, 80) * pixel)
		for key in FEET:
			var points := PackedVector2Array()
			for point: Vector2 in BASES[key]:
				points.append(door + (FEET[key] + point) * pixel)
			outlines.append(grid._walking_outline(points))
		return

func canopy_covers_yard(foot: Vector2, pixel: float) -> bool:
	if not lot.has_area() or foot.y <= door.y:
		return false
	return yard.intersects(Rect2(foot - Vector2(40,96) * pixel, Vector2(80,99) * pixel))

func _available(grid: RefCounted, area: Rect2i, occupied: Dictionary) -> bool:
	for lot_area: Rect2i in [grid.cabin_lot, grid.woody_lot, grid.headman_lot, grid.couple_home.lot]:
		if lot_area.has_area() and area.intersects(lot_area):
			return false
	var bounds := Rect2(Vector2(area.position) * grid.tile_size, Vector2(area.size) * grid.tile_size)
	if grid.shop_bounds.has_area() and bounds.intersects(grid.shop_bounds):
		return false
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x,y)
			var foot: Vector2 = grid.cell_center(cell)
			if occupied.has(cell) or grid.has_storage_at(cell) or grid.regrown_trees.has(cell) or grid.stumps.has(cell) or grid.boundary.posts.has(cell) or grid.boundary.drops.has(cell) or grid.sprinklers.has(cell) or grid.bench_bounds.has_point(foot) or grid.is_farmland(cell):
				return false
	return true
