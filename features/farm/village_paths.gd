extends RefCounted

var main := PackedVector2Array()
var main_cells: Dictionary[Vector2i, bool] = {}
# 밭 동쪽 출입구에서 큰길까지 잇는 짧은 샛길.
var gate := PackedVector2Array()
var shop := PackedVector2Array()
var cabin_cells: Dictionary[Vector2i, bool] = {}
var shop_cells: Dictionary[Vector2i, bool] = {}
var cabin := PackedVector2Array()
var headman := PackedVector2Array()
var headman_route := PackedVector2Array()
var headman_cells: Dictionary[Vector2i, bool] = {}

var woody := PackedVector2Array()
var woody_route := PackedVector2Array()
var woody_cells: Dictionary[Vector2i, bool] = {}
var couple := PackedVector2Array()
var couple_cells: Dictionary[Vector2i, bool] = {}
var hall := PackedVector2Array()
var hall_route := PackedVector2Array()
var hall_cells: Dictionary[Vector2i, bool] = {}

func configure(grid: RefCounted, occupied: Dictionary, saved_route := PackedVector2Array()) -> void:
	hall.clear()
	hall_route.clear()
	hall_cells.clear()
	woody.clear()
	woody_route.clear()
	woody_cells.clear()
	couple.clear()
	couple_cells.clear()
	main.clear()
	main_cells.clear()
	gate.clear()
	shop.clear()
	shop_cells.clear()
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
	if grid.uses_east_lane():
		var porch_y: int = grid.bed_rect.get_center().y + grid.layout.woody_house_offset.y + 1
		if grid.layout.generation >= 8:
			porch_y += 1
		if grid.layout.generation == 7:
			var start := (porch_y + 0.5) * tile
			var steps := ceili((bottom - start) / (tile * 0.25))
			for i in range(steps + 1):
				var t := float(i) / steps
				var taper := smoothstep(0.0, 0.15, t) * smoothstep(0.0, 0.15, 1.0 - t)
				var bend := (0.52 * sin(TAU * t) + 0.14 * sin(2.0 * TAU * t)) * taper
				main.append(Vector2(exit_x + tile * bend, lerpf(start, bottom, t)))
			for y in range(porch_y, grid.home.end.y):
				main_cells[grid.cell_at(junction_at((y + 0.5) * tile))] = true
		else:
			for y in range(porch_y, grid.home.end.y):
				main.append(Vector2(exit_x, (y + 0.5) * tile))
				main_cells[Vector2i(floori(grid.trail_exit_x), y)] = true
			main.append(Vector2(exit_x, bottom))
		var opening: Vector2i = grid.boundary.gate_cell()
		var y := (opening.y + 0.5) * tile
		var join := junction_at(y)
		if join.is_finite() and opening.x < floori(join.x / tile):
			gate = PackedVector2Array([Vector2(opening.x * tile, y), join])
			for x in range(opening.x, floori(join.x / tile)):
				main_cells[Vector2i(x, opening.y)] = true
	elif grid.farm_meadow.has_area():
		var center := Vector2(grid.bed_rect.get_center())
		var gate := Vector2(gate_x, grid.bed_rect.end.y * tile) / tile
		var common: Vector2 = center + grid.COMMON_OFFSET
		var exit := Vector2(exit_x, bottom) / tile
		for i in range(33):
			var t := i / 32.0
			main.append(gate.bezier_interpolate(gate + Vector2(0.4, 1.1), common - Vector2(1.3, 0.15), common, t) * tile)
		for i in range(1, 33):
			var t := i / 32.0
			main.append(common.bezier_interpolate(common + Vector2(2.1, 0.45), exit + Vector2(0.8, -1.8), exit, t) * tile)
		for i in range(1, main.size()):
			var side := main[i - 1].direction_to(main[i]).orthogonal() * tile * 0.4
			for p in [main[i], main[i] + side, main[i] - side]:
				main_cells[grid.cell_at(p)] = true
	else:
		main.append(Vector2(gate_x, grid.bed_rect.end.y * tile))
		var steps := maxi(2, ceili((bottom - top) / (tile * 0.25)))
		for i in range(steps + 1):
			var t := float(i) / steps
			main.append(Vector2(lerpf(gate_x, exit_x, smoothstep(0.0, 1.0, t)), lerpf(top, bottom, t)))
		if grid.size == grid.home.size:
			main.append(Vector2(exit_x, bottom + tile))
	var fork := village_fork(grid)
	if grid.shop_bounds.has_area() and fork.is_finite():
		var door: Vector2 = grid.shop_door
		shop = PackedVector2Array([door + Vector2.UP * tile * 0.375 * grid.shop_scale, door])
		if grid.uses_village_square():
			var route := route_to(grid, occupied, door)
			shop = _register_route(grid, route, shop_cells)
			shop.reverse()
			if not shop.is_empty():
				shop.insert(0, door + Vector2.UP * tile * 0.375 * grid.shop_scale)
		elif grid.layout.generation >= 2:
			# 진열대와 화분을 지나기 전에는 문턱보다 남쪽으로 걷는다.
			for i in range(1, 16):
				var t := i / 16.0
				var y := lerpf(door.y, fork.y, smoothstep(0.57, 1.0, t))
				shop.append(Vector2(lerpf(door.x, fork.x, t), y + sin(PI * t) * tile * 0.54))
		if not grid.uses_village_square():
			shop.append(fork)
		if grid.layout.generation >= 2:
			for point in shop:
				shop_cells[grid.cell_at(point)] = true
	if grid.headman_lot.has_area():
		headman_route = saved_route if matches_road(grid, saved_route, grid.headman_door) else route_to(grid, occupied, grid.headman_door)
		headman = _register_route(grid, headman_route, headman_cells)

func set_woody_route(grid: RefCounted, route: PackedVector2Array) -> void:
	woody_route = route
	woody = _register_route(grid, route, woody_cells)

# 큰길에서 마당 입구까지 빈 땅을 따라가고, 마지막 두 칸은 계단 정면으로 들어간다.
func connect_hall(grid: RefCounted, occupied: Dictionary, saved: Variant = null) -> void:
	hall.clear()
	hall_route.clear()
	hall_cells.clear()
	var lot: Rect2i = grid.village_hall.lot
	if not lot.has_area() or main.is_empty():
		return
	var door: Vector2 = grid.village_hall.door
	var entrance := Vector2i(grid.cell_at(door).x, lot.end.y - 1)
	var map := AStarGrid2D.new()
	map.region = grid.home.merge(lot).grow(1).intersection(Rect2i(Vector2i.ZERO, grid.size))
	map.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	map.update()
	for y in range(map.region.position.y, map.region.end.y):
		for x in range(map.region.position.x, map.region.end.x):
			var cell := Vector2i(x, y)
			if cell.y == entrance.y and absi(cell.x - entrance.x) <= 1:
				continue
			var on_house_lot: bool = (grid.cabin_lot.has_point(cell) or grid.headman_lot.has_point(cell)
				or grid.woody_lot.has_point(cell) or grid.couple_home.lot.has_point(cell))
			if on_house_lot or grid.farm_meadow.has_point(cell) or not grid.is_clear_village_site(Rect2i(cell, Vector2i.ONE), occupied):
				map.set_point_solid(cell)
	var anchors: Dictionary[Vector2i, Vector2] = {}
	var junctions := main.duplicate()
	# 옛 지도에서는 집 앞길이 큰길에 바로 닿는다. 같은 구간에 두 번째 갈림길을 만들지 않는다.
	if grid.layout.generation == 2 and cabin.size() > 1:
		for point in cabin:
			if point.distance_to(cabin[-1]) >= grid.tile_size * 1.25:
				junctions.append(point)
	for point in junctions:
		var cell: Vector2i = grid.cell_at(point)
		if map.region.has_point(cell) and not map.is_point_solid(cell):
			if not anchors.has(cell) or point.distance_squared_to(door) < door.distance_squared_to(anchors[cell]):
				anchors[cell] = point
	if saved is PackedVector2Array and _valid_hall_route(grid, map, saved, entrance, door, anchors):
		hall_route = saved
	else:
		var shortest := INF
		for start in anchors:
			var cells := map.get_id_path(start, entrance)
			if cells.is_empty():
				continue
			var route := PackedVector2Array([anchors[start]])
			var length := 0.0
			for i in range(1, cells.size()):
				var next: Vector2 = grid.cell_center(cells[i])
				length += route[-1].distance_to(next)
				route.append(next)
			if length < shortest:
				shortest = length
				route.append(door)
				hall_route = route
	hall = _register_route(grid, hall_route, hall_cells)
	# 대각선 통행에 필요한 양옆 칸도 비워야 채집물 생성 후 같은 길을 복원할 수 있다.
	for i in range(1, hall_route.size() - 1):
		var from: Vector2i = grid.cell_at(hall_route[i - 1])
		var to: Vector2i = grid.cell_at(hall_route[i])
		if (from - to).abs() == Vector2i.ONE:
			hall_cells[Vector2i(from.x, to.y)] = true
			hall_cells[Vector2i(to.x, from.y)] = true
	for i in range(1, hall.size()):
		var a := hall[i - 1]
		var b := hall[i]
		var steps := maxi(1, ceili(a.distance_to(b) / (grid.tile_size * 0.25)))
		for step in range(1, steps + 1):
			hall_cells[grid.cell_at(a.lerp(b, float(step) / steps))] = true

func _valid_hall_route(grid: RefCounted, map: AStarGrid2D, route: PackedVector2Array, entrance: Vector2i, door: Vector2, anchors: Dictionary) -> bool:
	if route.size() < 3 or route.size() > map.region.get_area() + 1 or route[-1] != door or route[-2] != grid.cell_center(entrance):
		return false
	if not route[0].is_finite() or anchors.get(grid.cell_at(route[0])) != route[0]:
		return false
	var previous: Vector2i = grid.cell_at(route[0])
	for i in range(1, route.size() - 1):
		if not route[i].is_finite():
			return false
		var cell: Vector2i = grid.cell_at(route[i])
		var delta := (cell - previous).abs()
		if not map.region.has_point(cell) or map.is_point_solid(cell) or route[i] != grid.cell_center(cell) or maxi(delta.x, delta.y) != 1:
			return false
		if delta == Vector2i.ONE and (map.is_point_solid(Vector2i(previous.x, cell.y)) or map.is_point_solid(Vector2i(cell.x, previous.y))):
			return false
		previous = cell
	return true

func connect_couple(grid: RefCounted, occupied: Dictionary) -> void:
	couple.clear()
	couple_cells.clear()
	if not grid.uses_curved_lane() or not grid.couple_home.lot.has_area() or main.is_empty():
		return
	var blocked := occupied.duplicate()
	var lot: Rect2i = grid.couple_home.lot
	var gate_foot: Vector2 = grid.couple_home.gate_foot()
	var approach: Vector2i = grid.cell_at(gate_foot) + Vector2i.DOWN
	for y in range(lot.position.y, lot.end.y):
		for x in range(lot.position.x, lot.end.x):
			var cell := Vector2i(x, y)
			if cell != approach:
				blocked[cell] = true
	blocked[grid.cell_at(grid.woody_foot)] = true
	for cell: Vector2i in grid.yard_props:
		blocked[cell] = true
	var first_row: float = main[0].y if grid.layout.generation >= 8 else main[0].y + grid.tile_size
	var fork_y := maxf(grid.cell_center(approach).y, first_row)
	var route := route_to(grid, blocked, gate_foot, Rect2i(), fork_y)
	couple = _register_route(grid, route, couple_cells)

func connect_cabin(grid: RefCounted) -> void:
	cabin.clear()
	cabin_cells.clear()
	if grid.layout.generation < 2 or not grid.cabin_lot.has_area() or main.is_empty():
		return
	var blocked := {grid.cell_at(grid.woody_foot): true}
	var door: Vector2 = Vector2(grid.cabin_lot.position + Vector2i(1, 2)) * grid.tile_size - Vector2.DOWN
	if grid.uses_village_square():
		if grid.layout.generation >= 8:
			var route := _cabin_to_lane(grid, door, grid.bed_rect.grow_individual(1, 0, 1, 1))
			if route.is_empty():
				route = _cabin_to_lane(grid, door, grid.bed_rect)
			if route.is_empty():
				route = PackedVector2Array([door, door + Vector2.DOWN * grid.tile_size * 0.5])
			cabin = _register_route(grid, route, cabin_cells)
		else:
			cabin = _register_route(grid, _cabin_to_field(grid, door), cabin_cells)
		return
	var route := route_to(grid, blocked, door, grid.cabin_lot)
	cabin = _register_route(grid, route, cabin_cells)

# 텐트에서 가까운 밭 바깥쪽으로 우회하고, 서쪽 확장 평지를 가르는 길은 피한다.
func _cabin_to_lane(grid: RefCounted, door: Vector2, clearance: Rect2i) -> PackedVector2Array:
	var front: Vector2i = grid.cell_at(door) + Vector2i.DOWN
	if not grid.home.has_point(front) or grid.is_farmland(front):
		return PackedVector2Array()
	var preferred_y: int = front.y
	if front.x < clearance.end.x and front.y >= clearance.position.y and front.y < clearance.end.y:
		preferred_y = clearance.position.y - 1 if front.y <= clearance.get_center().y else clearance.end.y
	var queue: Array[Vector2i] = [front]
	var previous: Dictionary[Vector2i, Vector2i] = {front: front}
	var index := 0
	var best_distance := INF
	var junction := Vector2.INF
	var last := front
	while index < queue.size():
		var cell := queue[index]
		index += 1
		var lane := junction_at(grid.cell_center(cell).y)
		if lane.is_finite() and grid.cell_at(lane) == cell:
			var distance := absi(cell.y - preferred_y)
			if distance < best_distance:
				best_distance = distance
				junction = lane
				last = cell
				if distance == 0:
					break
			continue
		for direction: Vector2i in [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.UP, Vector2i.LEFT]:
			var next := cell + direction
			if previous.has(next) or not grid.home.has_point(next) or clearance.has_point(next) or grid.is_farmland(next):
				continue
			if grid.cabin_lot.has_point(next) or grid.has_ground_object(next) or not grid.can_move(cell, next):
				continue
			previous[next] = cell
			queue.append(next)
	if not junction.is_finite():
		return PackedVector2Array()
	var route := PackedVector2Array([junction])
	while last != front:
		last = previous[last]
		route.append(grid.cell_center(last))
	route.append(door)
	route.reverse()
	return route

# 문 앞에서 실제로 걸어 들어갈 수 있는 가장 가까운 밭 가장자리를 찾는다.
func _cabin_to_field(grid: RefCounted, door: Vector2) -> PackedVector2Array:
	var front: Vector2i = grid.cell_at(door) + Vector2i.DOWN
	var queue: Array[Vector2i] = [front]
	var previous := {front: front}
	var index := 0
	while index < queue.size():
		var cell := queue[index]
		index += 1
		for direction: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			var next := cell + direction
			if previous.has(next) or not grid.home.has_point(next) or not grid.can_move(cell, next):
				continue
			if grid.is_farmland(next):
				var edge: Vector2 = grid.cell_center(cell).lerp(grid.cell_center(next), 0.5)
				var points := PackedVector2Array([edge, grid.cell_center(cell)])
				while cell != front:
					cell = previous[cell]
					points.append(grid.cell_center(cell))
				points.append(door)
				points.reverse()
				return points
			if grid.cabin_lot.has_point(next) or grid.is_headman_site(next) or grid.is_woody_site(next) or grid.has_ground_object(next):
				continue
			previous[next] = cell
			queue.append(next)
	return PackedVector2Array()

func has_resident_path(cell: Vector2i) -> bool:
	return headman_cells.has(cell) or woody_cells.has(cell) or couple_cells.has(cell) or hall_cells.has(cell)

# 설치물 아래의 길도 같은 자리에 복원한다. 옛 저장이나 집이 이전된 경우에는 새로 연결한다.
func matches_road(grid: RefCounted, route: PackedVector2Array, door: Vector2) -> bool:
	if route.size() < 2 or route.size() > grid.home.get_area() + 1 or route[-1] != door:
		return false
	if not route[0].is_finite() or not route[0].is_equal_approx(junction_at(route[0].y)):
		return false
	var previous: Vector2i = grid.cell_at(route[0])
	for i in route.size():
		if not route[i].is_finite():
			return false
		var cell: Vector2i = grid.cell_at(route[i])
		if i < route.size() - 1 and grid.headman_lot.has_point(cell):
			return false
		if not grid.home.has_point(cell) or (i > 0 and previous.distance_squared_to(cell) != 1):
			return false
		previous = cell
	return grid.cell_at(route[-2]) == grid.cell_at(door) + Vector2i.DOWN

func _register_route(grid: RefCounted, route: PackedVector2Array, cells: Dictionary[Vector2i, bool]) -> PackedVector2Array:
	for point in route:
		cells[grid.cell_at(point)] = true
	if route.is_empty():
		return PackedVector2Array()
	if grid.layout.generation >= 8:
		return _bevel_turns(route, grid.tile_size * 0.25)
	if grid.uses_east_lane() and not grid.uses_curved_lane():
		return _bevel_turns(route, grid.tile_size * 0.15)
	var lane := _bevel_turns(route, grid.tile_size * (0.25 if grid.uses_curved_lane() else 0.36))
	if grid.layout.generation < 2:
		return lane
	var path := PackedVector2Array([lane[0]])
	for i in range(1, lane.size()):
		var a := lane[i - 1]
		var b := lane[i]
		var distance := a.distance_to(b) / float(grid.tile_size)
		var steps := ceili(distance * 3.0)
		for j in range(1, steps + 1):
			var t := float(j) / steps
			var sway: float = smoothstep(1.0, 4.0, distance) * 0.34 * grid.tile_size
			path.append(a.lerp(b, t) + a.direction_to(b).orthogonal() * sin(PI * t) * sway)
	# 격자 중심선을 부드럽게 잇되 집터나 밭을 가로지르지 않도록 작은 폭으로만 다듬는다.
	for pass_index in 3:
		var previous := path.duplicate()
		for i in range(1, path.size() - 1):
			path[i] = (previous[i - 1] + 2.0 * previous[i] + previous[i + 1]) * 0.25
	return path

func junction_at(y: float) -> Vector2:
	for i in range(1, main.size()):
		var a := main[i - 1]
		var b := main[i]
		if a.y <= y and y <= b.y and b.y > a.y:
			return a.lerp(b, (y - a.y) / (b.y - a.y))
	return Vector2.INF

func square_center(grid: RefCounted) -> Vector2:
	if grid.uses_east_lane():
		if grid.uses_curved_lane():
			return junction_at(grid.shop_door.y + grid.tile_size)
		return Vector2(grid.trail_exit_x * grid.tile_size, grid.shop_door.y + grid.tile_size)
	if grid.farm_meadow.has_area():
		return (Vector2(grid.bed_rect.get_center()) + grid.COMMON_OFFSET) * grid.tile_size
	return grid.headman_door + Vector2(-1, 3) * grid.tile_size

func village_fork(grid: RefCounted) -> Vector2:
	if grid.farm_meadow.has_area():
		return square_center(grid)
	if grid.uses_village_square():
		return junction_at((grid.bed_rect.end.y + 0.75) * grid.tile_size)
	var height: float = grid.shop_door.y
	if grid.layout.generation >= 2:
		height = minf(height, (grid.bed_rect.end.y + 2.5) * grid.tile_size)
	return junction_at(height)

func route_to(grid: RefCounted, occupied: Dictionary, door: Vector2, reserved := Rect2i(), branch_y := INF) -> PackedVector2Array:
	var approach: Vector2i = grid.cell_at(door) + Vector2i.DOWN
	var tile: int = grid.tile_size
	var preferred_fork := village_fork(grid)
	var preferred_y: float = preferred_fork.y if preferred_fork.is_finite() else grid.cell_center(approach).y
	var straight_lane: bool = grid.uses_east_lane()
	if straight_lane:
		var target_y: float = branch_y if is_finite(branch_y) else grid.cell_center(approach).y
		preferred_y = clampf(target_y, main[0].y, main[-1].y)
	var lane := floori(preferred_y / tile)
	var fork_point := junction_at(preferred_y)
	var map := AStarGrid2D.new()
	map.region = grid.home
	map.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	map.update()
	for y in range(map.region.position.y, map.region.end.y):
		for x in range(map.region.position.x, map.region.end.x):
			var cell := Vector2i(x, y)
			if grid.farm_meadow.has_point(cell) or not grid.is_clear_village_site(Rect2i(cell, Vector2i.ONE), occupied) or grid.headman_lot.has_point(cell) or reserved.has_point(cell) or grid.woody_lot.has_point(cell):
				map.set_point_solid(cell)
			elif not straight_lane and grid.layout.generation >= 2 and fork_point.is_finite():
				var p: Vector2 = grid.cell_center(cell)
				var target: Vector2 = square_center(grid) if grid.uses_village_square() else grid.cell_center(approach)
				var nearest := Geometry2D.get_closest_point_to_segment(p, fork_point, target)
				var cost := 1.0 + 0.22 * p.distance_to(nearest) / tile
				if grid.bed_rect.grow(2).has_point(cell):
					cost += 3.0
				map.set_point_weight_scale(cell, cost)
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
		var cells: Array[Vector2i] = []
		var porch := approach + Vector2i.DOWN
		if not straight_lane and grid.layout.generation >= 2 and map.region.has_point(porch) and not map.is_point_solid(porch):
			cells = map.get_id_path(start, porch)
			if cells.has(approach):
				cells.clear()
			elif not cells.is_empty():
				cells.append(approach)
		if cells.is_empty():
			cells = map.get_id_path(start, approach)
		if cells.is_empty():
			continue
		if not straight_lane and grid.uses_village_square() and grid.headman_lot.has_area():
			var square: Vector2i = grid.cell_at(square_center(grid))
			if map.region.has_point(square) and not map.is_point_solid(square):
				var shared := map.get_id_path(start, square)
				if not shared.is_empty():
					shared.pop_back()
					for cell in shared:
						map.set_point_solid(cell)
					var branch := map.get_id_path(square, approach) if not map.is_point_solid(approach) else []
					for cell in shared:
						map.set_point_solid(cell, false)
					if not branch.is_empty():
						shared.append_array(branch)
						cells = shared
		var points := PackedVector2Array([fork])
		for i in cells.size():
			var cell := cells[i]
			var p: Vector2 = grid.cell_center(cell)
			# 교차로의 첫 가로 구간은 상점길 중심과 같은 높이를 사용한다.
			if cell.y == start.y and (i == 0 or is_equal_approx(points[-1].y, fork.y)):
				p.y = fork.y
			if i > 0 and not points[-1].is_equal_approx(p):
				points.append(p)
		points.append(door)
		return points
	return PackedVector2Array()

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
