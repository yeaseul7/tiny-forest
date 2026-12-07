extends RefCounted

var main := PackedVector2Array()
var headman := PackedVector2Array()
var headman_route := PackedVector2Array()
var headman_cells: Dictionary[Vector2i, bool] = {}

func configure(grid: RefCounted, occupied: Dictionary, saved_route := PackedVector2Array()) -> void:
	main.clear()
	headman.clear()
	headman_route.clear()
	headman_cells.clear()
	if grid.bed_rect.end.y >= grid.home.end.y:
		return
	var tile: int = grid.tile_size
	var gate_x: float = grid.cell_center(grid.boundary.gate_cell()).x
	var top: float = grid.fence_rect().end.y
	var bottom: float = grid.home.end.y * tile
	var exit_x: float = grid.trail_exit_x * tile
	main.append(Vector2(gate_x, grid.bed_rect.end.y * tile))
	var steps := maxi(2, ceili((bottom - top) / (tile * 0.25)))
	for i in range(steps + 1):
		var t := float(i) / steps
		main.append(Vector2(lerpf(gate_x, exit_x, smoothstep(0.0, 1.0, t)), lerpf(top, bottom, t)))
	if grid.size == grid.home.size:
		main.append(Vector2(exit_x, bottom + tile))
	if grid.headman_lot.has_area():
		if _matches_road(grid, saved_route):
			_set_headman_route(grid, saved_route)
		else:
			_connect_headman(grid, occupied)

# 설치물 아래의 길도 같은 자리에 복원한다. 옛 저장이나 집이 이전된 경우에는 새로 연결한다.
func _matches_road(grid: RefCounted, route: PackedVector2Array) -> bool:
	if route.size() < 2 or route.size() > grid.home.get_area() + 1 or route[-1] != grid.headman_door:
		return false
	if not route[0].is_finite() or not route[0].is_equal_approx(junction_at(route[0].y)):
		return false
	var previous: Vector2i = grid.cell_at(route[0])
	for i in route.size():
		if not route[i].is_finite():
			return false
		var cell: Vector2i = grid.cell_at(route[i])
		if not grid.home.has_point(cell) or (i > 0 and previous.distance_squared_to(cell) != 1):
			return false
		previous = cell
	return grid.cell_at(route[-2]) == grid.cell_at(grid.headman_door) + Vector2i.DOWN

func _set_headman_route(grid: RefCounted, route: PackedVector2Array) -> void:
	headman_route = route
	for point in route:
		headman_cells[grid.cell_at(point)] = true
	headman = _bevel_turns(route, grid.tile_size * 0.36)

func junction_at(y: float) -> Vector2:
	for i in range(1, main.size()):
		var a := main[i - 1]
		var b := main[i]
		if a.y <= y and y <= b.y and b.y > a.y:
			return a.lerp(b, (y - a.y) / (b.y - a.y))
	return Vector2.INF

func _connect_headman(grid: RefCounted, occupied: Dictionary) -> void:
	var approach: Vector2i = grid.cell_at(grid.headman_door) + Vector2i.DOWN
	var tile: int = grid.tile_size
	var preferred_y: float = grid.shop_door.y if grid.shop_bounds.has_area() else grid.cell_center(approach).y
	var lane := floori(preferred_y / tile)
	var map := AStarGrid2D.new()
	map.region = grid.home
	map.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	map.update()
	for y in range(map.region.position.y, map.region.end.y):
		for x in range(map.region.position.x, map.region.end.x):
			var cell := Vector2i(x, y)
			if not grid.is_clear_village_site(Rect2i(cell, Vector2i.ONE), occupied) or grid.headman_lot.has_point(cell):
				map.set_point_solid(cell)
			elif y != lane and x != approach.x:
				map.set_point_weight_scale(cell, 1.25)
	# 기본은 상점길 맞은편에서 갈라진다. 기존 시설이 가로막으면 본길의 다른 지점도 확인한다.
	var heights: Array[float] = [preferred_y]
	for point in main:
		heights.append(point.y)
	for y in heights:
		var fork := junction_at(y)
		if not fork.is_finite():
			continue
		var start: Vector2i = grid.cell_at(fork)
		if not map.region.has_point(start) or map.is_point_solid(start) or map.is_point_solid(approach):
			continue
		var cells := map.get_id_path(start, approach)
		if cells.is_empty():
			continue
		var points := PackedVector2Array([fork])
		for i in cells.size():
			var cell := cells[i]
			var p: Vector2 = grid.cell_center(cell)
			# 교차로의 첫 가로 구간은 상점길 중심과 같은 높이를 사용한다.
			if cell.y == start.y and (i == 0 or is_equal_approx(points[-1].y, fork.y)):
				p.y = fork.y
			if i > 0 and not points[-1].is_equal_approx(p):
				points.append(p)
		points.append(grid.headman_door)
		_set_headman_route(grid, points)
		return

func _bevel_turns(points: PackedVector2Array, radius: float) -> PackedVector2Array:
	var result := PackedVector2Array([points[0]])
	for i in range(1, points.size() - 1):
		var bend := points[i]
		var incoming := points[i - 1].direction_to(bend)
		var outgoing := bend.direction_to(points[i + 1])
		if incoming.is_equal_approx(outgoing):
			continue
		var cut := minf(radius, minf(bend.distance_to(points[i - 1]), bend.distance_to(points[i + 1])) * 0.45)
		result.append(bend - incoming * cut)
		result.append(bend + outgoing * cut)
	result.append(points[-1])
	return result
