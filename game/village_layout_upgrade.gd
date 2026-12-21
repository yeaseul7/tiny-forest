extends RefCounted

const FarmGrid := preload("res://features/farm/farm_grid.gd")

# 원래 세대에서 검증한 저장을 별도 모델로 이관한다. 배치가 가능한 경우에만 교체한다.
static func apply(previous: FarmGrid, settings: Resource, data: Dictionary, catalog: Dictionary) -> FarmGrid:
	if previous.layout.generation >= settings.world_layout.generation:
		return previous
	var grid := FarmGrid.new(previous.size, previous.tile_size, settings.bed_size,
		settings.inventory_settings, previous.world_seed, settings.world_layout)
	var farm: Dictionary = data.farm.duplicate(true)
	farm.world.generation = grid.layout.generation
	farm.boundary = previous.boundary.snapshot()
	for key in ["headman_door", "woody_door", "couple_origin", "hall_door", "headman_route", "woody_route", "hall_route"]:
		farm.erase(key)
	if not previous.cabin_relocated:
		farm.erase("cabin_origin")
	var player := grid.cell_at(data.position)
	if not grid.restore_snapshot(farm, catalog, {player: true}, player):
		return previous
	if not grid.cabin_lot.has_area() or not grid.headman_lot.has_area() or not grid.woody_lot.has_area() or not grid.couple_home.lot.has_area() or grid.village_paths.hall.is_empty():
		return previous
	if previous.cabin_relocated and previous.cabin_lot != grid.cabin_lot:
		return previous
	# 상점과 기본 수목은 고정 위치다. 경작지나 플레이어 설치물을 덮는 배치는 채택하지 않는다.
	for y in range(grid.home.position.y, grid.home.end.y):
		for x in range(grid.home.position.x, grid.home.end.x):
			var cell := Vector2i(x, y)
			if not (_building_at(grid, cell) or grid.tree_feet.has(cell)):
				continue
			if grid.is_farmland(cell) or grid.has_storage_at(cell) or grid.boundary.posts.has(cell) or grid.boundary.drops.has(cell) or grid.bench_bounds.has_point(grid.cell_center(cell)):
				return previous

	var forage: Dictionary = data.forage.duplicate(true)
	var occupied := {player: true}
	for entry: Dictionary in forage.active + forage.pending:
		occupied[Vector2i(entry.cell[0], entry.cell[1])] = true
	var moved := {}
	for entry: Dictionary in forage.active + forage.pending:
		var cell := Vector2i(entry.cell[0], entry.cell[1])
		if not _new_obstacle(grid, cell) and not grid.village_paths.has_resident_path(cell):
			continue
		if not moved.has(cell):
			var replacement := _nearest_grass(grid, cell, occupied)
			if replacement == Vector2i(-1, -1):
				return previous
			moved[cell] = replacement
			occupied[replacement] = true
		var target: Vector2i = moved[cell]
		entry.cell = [target.x, target.y]
	for drop: Dictionary in forage.shake_drops:
		var cell := Vector2i(drop.cell[0], drop.cell[1])
		if moved.has(cell):
			var target: Vector2i = moved[cell]
			drop.cell = [target.x, target.y]
	if _new_obstacle(grid, player):
		var safe := _nearest_grass(grid, player, occupied)
		if safe == Vector2i(-1, -1):
			return previous
		data.position = grid.cell_center(safe)
	data.farm = farm
	data.forage = forage
	data.erase("npc_positions")
	# 목적지 상태는 보존하고, 옛 좌표로 만든 걸음 경로는 새 집에서 다시 계산한다.
	if data.get("resident_visits") is Dictionary and data.resident_visits.get("Headman") is Dictionary:
		var visit: Dictionary = data.resident_visits.Headman
		data.resident_visits.Headman = {"place": visit.get("place")}
	return grid

static func _building_at(grid: FarmGrid, cell: Vector2i) -> bool:
	return (grid.cabin_lot.has_point(cell) or grid.woody_lot.has_point(cell)
		or grid.headman_lot.has_point(cell) or grid.couple_home.lot.has_point(cell)
		or grid.grandmother_home.contains(cell) or grid.village_hall.lot.has_point(cell) or grid.shop_bounds.intersects(Rect2(Vector2(cell) * grid.tile_size, Vector2.ONE * grid.tile_size)))

static func _new_obstacle(grid: FarmGrid, cell: Vector2i) -> bool:
	return (_building_at(grid, cell) or grid.tree_feet.has(cell) or grid.yard_props.has(cell)
		or grid.wild_weeds.has(cell) or cell == grid.cell_at(grid.woody_foot))

static func _nearest_grass(grid: FarmGrid, origin: Vector2i, occupied: Dictionary) -> Vector2i:
	var best := Vector2i(-1, -1)
	var distance := INF
	for y in range(grid.home.position.y, grid.home.end.y):
		for x in range(grid.home.position.x, grid.home.end.x):
			var cell := Vector2i(x, y)
			var d := origin.distance_squared_to(cell)
			if d >= distance or occupied.has(cell) or grid.cleared_meadow.has(cell) or _new_obstacle(grid, cell):
				continue
			if grid.surface_at(cell) != grid.Surface.GRASS or grid.village_paths.has_resident_path(cell) or not grid.is_clear_village_site(Rect2i(cell, Vector2i.ONE), occupied):
				continue
			best = cell
			distance = d
	return best
