extends SceneTree

const NatureRules := preload("res://config/art/undergrowth_rules.gd")

var failures := 0
var checks := 0
var game
var grid
var stream
var player

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func visit(cell: Vector2i) -> void:
	player.position = grid.cell_center(cell)
	game._follow_player()
	stream.update_focus(player.position, Vector2.ZERO)
	while not stream._queue.is_empty():
		stream._build_rows(stream._queue.front(), stream.chunk_size)

# 월드 전체의 실제 나무를 모아 청크 경계 너머의 이웃까지 검사한다.
func check_forest_layout() -> void:
	var feet: Dictionary[Vector2i, Vector2] = {}
	var nearest := INF
	var grove_nearest := INF
	for y in range(0, grid.size.y, stream.chunk_size):
		for x in range(0, grid.size.x, stream.chunk_size):
			visit(Vector2i(x, y))
			feet.merge(grid.tree_feet, true)
	for clearing: Vector2 in grid.layout.clearings:
		var center := Vector2(grid.size) * clearing
		var radius: Vector2 = Vector2(grid.size) * grid.layout.clearing_radius
		for cell: Vector2i in feet:
			check(((Vector2(cell) + Vector2(0.5, 0.5) - center) / radius).length() > 0.65, "공터 중심 통행 공간")
	for cell: Vector2i in feet:
		for y in range(cell.y - 3, cell.y + 4):
			for x in range(cell.x - 3, cell.x + 4):
				var other := Vector2i(x, y)
				if other > cell and feet.has(other):
					var distance := feet[cell].distance_to(feet[other])
					var both_in_village: bool = grid.home.has_point(cell) and grid.home.has_point(other)
					var village_pair: bool = both_in_village and (grid._grove_trees.has(cell) or grid._grove_trees.has(other))
					if village_pair or stream._east_groves.has(cell) or stream._east_groves.has(other):
						grove_nearest = minf(grove_nearest, distance)
					else:
						nearest = minf(nearest, distance)
	check(is_finite(nearest) and nearest >= grid.tile_size * grid.layout.canopy_spacing, "청크 경계를 포함한 숲 나무의 최소 간격")
	if not grid._grove_trees.is_empty():
		check(is_finite(grove_nearest) and grove_nearest >= grid.tile_size * grid.layout.village_grove_spacing, "마을 군집의 나무줄기 간격")
	check(stream._east_groves.size() >= 16, "이장님 댁 뒤에서 동쪽 숲까지 이어지는 군집")
	check(stream._east_groves.keys().any(func(cell: Vector2i) -> bool: return cell.x >= grid.size.x - 5), "동쪽 숲길 건너 월드 가장자리에도 나무 배치")
	for cell: Vector2i in stream._east_groves:
		check(feet.has(cell) and not grid.near_trail(feet[cell] / grid.tile_size, 1.65), "동쪽 나무가 청크에서 생성되고 숲길 여백 유지")
	var plant_types := {}
	for cell: Vector2i in stream._east_understory:
		var index: int = stream._east_understory[cell]
		check(not grid.home.has_point(cell) and not grid.near_trail(Vector2(cell) + Vector2(0.5, 0.5), 1.65), "동쪽 숲의 식생이 길과 마을 현관 여백을 침범하지 않는다")
		if not feet.has(cell):
			plant_types[index] = cell
	check(plant_types.has(NatureRules.SHORT_GRASS) and plant_types.has(NatureRules.FLOWERS) and plant_types.has(NatureRules.BUSHES), "동쪽 숲에 풀·들꽃·덤불을 함께 배치")
	for index: int in plant_types:
		var cell: Vector2i = plant_types[index]
		visit(cell)
		var chunk = stream.chunks[cell / int(stream.chunk_size)]
		check(chunk.details.get_cell_source_id(cell) == NatureRules.source(index), "동쪽 숲에 계절 식생 타일 표시")
	# 모든 청크를 조사한 뒤 실제 줄기·울타리·건물 충돌을 가진 같은 크기의 모델에서 탐색한다.
	var model := preload("res://features/farm/farm_grid.gd").new(grid.size, grid.tile_size)
	for cell: Vector2i in feet:
		model.register_tree(feet[cell], 0)
	var queue: Array[Vector2i] = [grid.bed_rect.get_center()]
	var reached := {queue[0]: true}
	var cursor := 0
	while cursor < queue.size():
		var here := queue[cursor]
		cursor += 1
		for direction: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			var next := here + direction
			if not reached.has(next) and model.can_move(here, next):
				reached[next] = true
				queue.append(next)
	var hall = model.village_hall
	check(hall.lot.has_area() and hall.outlines.size() == 5, "마을회관 본채와 마당 소품 네 개를 배치")
	var lane: PackedVector2Array = model.village_paths.hall
	check(lane.size() >= 2 and model.village_paths.main.has(lane[0]) and lane[-1] == hall.door, "회관 진입로 양 끝이 큰길과 계단에 접한다")
	for i in range(1, lane.size()):
		check(model.walk_to(lane[i - 1], lane[i]).is_equal_approx(lane[i]), "회관 진입로 중심선을 따라 통행")
	var approach: Vector2 = hall.door + Vector2.DOWN * grid.tile_size * 2
	check(reached.has(grid.cell_at(approach)) and model.walk_to(approach, hall.door).is_equal_approx(hall.door), "농장에서 마당을 지나 회관 계단까지 통행")
	var grandma = model.grandmother_home
	check(grandma.lot.has_area() and not hall.lot.intersects(grandma.lot), "회관 옆에 할머니 댁을 독립된 집터로 배치")
	check(reached.has(model.cell_at(grandma.door + Vector2.DOWN * 16)), "마당 대문에서 강아지를 지나 할머니 댁 현관까지 통행")
	for i in range(1, grandma.path.size()):
		check(model.walk_to(grandma.path[i - 1], grandma.path[i]).is_equal_approx(grandma.path[i]), "할머니 댁과 광장 사이 흙길 통행")
	var missed: Array[Vector2i] = []
	for y in grid.size.y:
		for x in grid.size.x:
			var cell := Vector2i(x, y)
			if reached.has(cell) or feet.has(cell) or model.boundary.posts.has(cell) or model.yard_props.get(cell, "") in ["bench", "timber", "block", "sawbench"]:
				continue
			if model.woody_base.has_point(model.cell_center(cell)) or model.cell_center(cell) == model.woody_foot:
				continue
			var center: Vector2 = model.cell_center(cell)
			if model.village_hall.outlines.any(func(shape): return Geometry2D.is_point_in_polygon(center, shape)):
				continue
			if grandma.outlines.any(func(shape): return Geometry2D.is_point_in_polygon(center, shape)):
				continue
			if model.couple_home.outlines.any(func(shape): return Geometry2D.is_point_in_polygon(center, shape)):
				continue
			if model.overlaps_actor(center, model.couple_home.resident_feet()):
				continue
			if not grid.shop_bounds.has_point(grid.cell_center(cell)) and not Geometry2D.is_point_in_polygon(grid.cell_center(cell), model._house_outline) and not model.cabin_base.has_point(grid.cell_center(cell)):
				missed.append(cell)
	check(missed.is_empty(), "농장에서 실제 장애물 외 전역으로 통행 " + str(missed))
	print("전체 나무 %d그루, 가장 가까운 두 나무 %.2fpx" % [feet.size(), nearest])

func check_tree_activation() -> void:
	var key := Vector2i(0, 0)
	stream._queue.push_front(key)
	stream._build_rows(key, stream.chunk_size / 2)
	var chunk = stream.chunks[key]
	check(chunk.ground.get_cell_alternative_tile(Vector2i.ZERO) == 0, "월드 모서리에도 원래 밝기의 지형을 표시")
	var tree: Sprite2D = chunk.props.front()
	var cell: Vector2i = grid.cell_at(tree.position)
	var view = game.get_node("Farm/FarmView")
	check(tree.self_modulate.is_equal_approx(view.art.tree_tint * view.art.background_tint), "월드 외곽의 나무도 같은 팔레트를 사용")
	check(not tree.is_inside_tree() and not grid.tree_feet.has(cell) and not view.forest_trees.has(cell), "생성 중인 나무의 충돌과 벌목 대상 비활성")
	stream._build_rows(key, stream.chunk_size / 2)
	check(tree.is_visible_in_tree() and grid.tree_feet.has(cell) and view.forest_trees[cell] == tree, "표시 프레임에 줄기 충돌과 벌목 대상 활성")
	check(stream.y_sort_enabled and chunk.y_sort_enabled and tree.z_index == game.get_node("Farm/Player").z_index, "숲 청크의 나무도 주민·플레이어와 같은 발선 정렬")
	var contact := tree.get_node("GroundShadow") as Sprite2D
	check((contact.transform * contact.get_rect()).has_point(Vector2.ZERO) and contact.position.y == tree.get_node("SunShadow").position.y, "숲의 뿌리와 두 그림자의 접점 일치")
	var foot := tree.position
	var pixel: float = grid.tile_size / 32.0
	var start := foot + Vector2(-18, -6) * pixel
	var end := foot + Vector2(18, -6) * pixel
	check(grid.walk_to(start, end).x < foot.x, "불투명한 밑동에서 이동 정지")
	var shadow := Vector2(0, 9) * pixel
	check(grid.walk_to(start + shadow, end + shadow).is_equal_approx(end + shadow), "밑동 앞 그림자 위로 통행")
	stream._unload(key)
	check(not is_instance_valid(tree) and not grid.tree_feet.has(cell) and not view.forest_trees.has(cell), "언로드 시 충돌과 표시 동시 제거")

func check_regrowth(key: Vector2i, cut: Vector2i, replacement: Vector2i, survivor: Vector2i, population: int) -> void:
	var opposite: Vector2i = grid.size - Vector2i.ONE
	var regrowth_time := maxf(grid.tree_at(replacement).regrowth_seconds, grid.tree_at(survivor).regrowth_seconds)
	check(grid.fell_tree(replacement, player.position) and grid.fell_tree(survivor, player.position), "재생한 나무를 포함해 연속 두 그루 벌목")
	check(not grid.fell_tree(survivor, player.position) and grid.pending_tree_regrowth.size() == 2, "중복 완료로 예약 추가 방지")
	var camera := game.get_node("Farm/Camera2D") as Camera2D
	var zoom := camera.zoom
	camera.zoom = Vector2.ONE * 0.05
	game._process(regrowth_time)
	check(grid.regrown_trees.is_empty() and grid.pending_tree_regrowth.size() == 2, "후보 수관이 모두 화면 안이면 두 건 모두 보류")
	camera.zoom = zoom
	visit(opposite)
	var occupied: Array[Vector2i] = []
	for y in stream.chunk_size:
		for x in stream.chunk_size:
			var cell := key * int(stream.chunk_size) + Vector2i(x, y)
			if not grid.forage.has(cell):
				grid.forage[cell] = game.inventory.catalog.twig
				occupied.append(cell)
	game._process(2.0)
	check(grid.regrown_trees.is_empty() and grid.pending_tree_regrowth.size() == 2, "빈 잔디 부족 시 예약 두 건 유지")
	for cell in occupied:
		grid.forage.erase(cell)
	var screen: Rect2 = stream.get_global_transform_with_canvas().affine_inverse() * game.get_viewport_rect()
	game._process(1.0)
	check(grid.regrown_trees.size() == 2 and grid.pending_tree_regrowth.is_empty(), "빈자리 확보 후 두 그루만 재생성")
	var sites: Array = grid.regrown_trees.keys()
	for revisit in 2:
		visit(cut)
		check(stream.chunks[key].tree_cells.size() == population, "재방문 후 총 나무 수 보존")
		for cell: Vector2i in sites:
			var at: Vector2 = grid.cell_center(cell)
			check(cell / int(stream.chunk_size) == key and not grid.felled_cells.has(cell) and grid.tree_feet.has(cell) and stream._view.forest_trees.has(cell), "대체 나무 좌표·표시·충돌 일치")
			check(not screen.intersects(stream._tree_bounds(at)) and grid.surface_at(cell) == grid.Surface.GRASS and not grid.forage.has(cell), "수관까지 화면 밖인 빈 잔디에 생성")
			for other: Vector2i in grid.tree_feet:
				if other != cell:
					check(at.distance_to(grid.tree_feet[other]) >= grid.tile_size * grid.layout.canopy_spacing, "인접 청크 포함 줄기 3칸 간격")
		visit(opposite)
		game._process(120.0)
	check(grid.regrown_trees.size() == 2 and grid.pending_tree_regrowth.is_empty(), "시간 경과·두 번 재진입 후 중복 재생성 없음")

func check_passage() -> void:
	var fence: Rect2 = grid.fence_rect()
	var near := Vector2(fence.get_center().x, fence.end.y + grid.tile_size)
	check(not grid.tree_has_passage(near), "울타리와 줄기 사이 한 칸 미만이면 제외")
	var foot: Vector2 = near + Vector2.DOWN * grid.tile_size
	check(grid.tree_has_passage(foot), "줄기 충돌 경계 기준 한 칸 이상 확보")
	grid.register_tree(foot, 0)
	var start := Vector2(foot.x - grid.tile_size, fence.end.y + grid.tile_size * 0.6)
	var end: Vector2 = start + Vector2.RIGHT * grid.tile_size * 2
	check(grid.walk_to(start, end).is_equal_approx(end), "울타리와 새 줄기 사이 실제 이동 경로")
	grid.unload_tree(grid.cell_at(foot))
	var bench_cell := Vector2i(7, 6)
	var worker := bench_cell + Vector2i.DOWN
	var inventory = game.inventory
	inventory.assign_slot(0, grid.BENCH_ITEM)
	check(grid.place_workbench(bench_cell, worker, inventory), "통로 검증용 실제 제작대 설치")
	var bench: Rect2 = grid.bench_bounds
	var beside := Vector2(bench.end.x + grid.tile_size, bench.get_center().y)
	check(not grid.tree_has_passage(beside), "제작대와 줄기의 실제 경계 사이 한 칸 미만이면 제외")
	beside.x += grid.tile_size
	check(grid.tree_has_passage(beside), "제작대 옆 한 칸 통로 확보 후 허용")
	grid.register_tree(beside, 0)
	start = Vector2(bench.end.x + grid.tile_size * 0.6, bench.position.y - grid.tile_size)
	end = Vector2(start.x, bench.end.y + grid.tile_size)
	check(grid.walk_to(start, end).is_equal_approx(end), "새 줄기와 제작대 사이를 실제 이동 충돌로 통과")
	grid.unload_tree(grid.cell_at(beside))
	var path: Line2D = game.get_node("Farm/FarmView/ShopPath")
	check(path.points.size() > 3 and path.points[1] == grid.shop_door, "상점길은 계단과 문 앞에 연결")
	for i in range(1, path.points.size()):
		check(grid.walk_to(path.points[i - 1], path.points[i]).is_equal_approx(path.points[i]), "세로길 분기에서 상점까지 통행")
func check_headman_walk(model: RefCounted) -> void:
	var points: PackedVector2Array = model.village_paths.headman
	check(points.size() >= 2 and points[-1] == model.headman_door, "이장님 댁 문턱까지 이어지는 길")
	for i in range(1, points.size()):
		check(model.walk_to(points[i - 1], points[i]).is_equal_approx(points[i]), "실제 충돌로 길의 다음 구간 통과")

func check_old_headman_road() -> void:
	var model := preload("res://features/farm/farm_grid.gd").new(grid.size, grid.tile_size)
	var preferred: PackedVector2Array = model.village_paths.headman
	var cell: Vector2i = model.cell_at(preferred[0].lerp(preferred[1], 0.5))
	var saved := model.snapshot()
	saved.erase("headman_route")
	saved.bench = {"present": true, "cell": [cell.x, cell.y], "size": [2, 1], "facing": 0}
	check(model.restore_snapshot(saved, game.inventory.catalog), "새 길 자리에 제작대가 있는 저장 복구")
	check(model.bench_bounds.has_point(model.cell_center(cell)) and not model.village_paths.headman_cells.has(cell), "기존 제작대를 보존하고 길을 우회")
	check_headman_walk(model)

func run() -> void:
	game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	grid = game.grid
	stream = game.get_node("Farm/WorldStream")
	player = game.get_node("Farm/Player")
	var view = game.get_node("Farm/FarmView")
	var bed: Vector2i = grid.bed_rect.get_center()
	var hall_yard: Rect2 = grid.village_hall.yard
	var plaza: Vector4 = stream._ground_material.get_shader_parameter("hall_yard")
	var rendered_yard := Rect2(Vector2(plaza.x, plaza.y) * grid.tile_size, Vector2(plaza.z, plaza.w) * grid.tile_size)
	check(rendered_yard.is_equal_approx(hall_yard) and rendered_yard.size.x > view._hall_path.width * 4.0, "회관 진입로보다 넓은 흙광장을 마당 전체에 표시")
	check(grid.size == Vector2i(64, 64) and grid.bed_rect.size == Vector2i(3, 3), "월드와 농지 크기")
	check(grid.home.size == Vector2i(28, 16), "주민 집 두 열 사이에 한 칸 더 확보한 마을 구역")
	check(grid.at_shop_door(grid.shop_door), "상점 문턱에서 입장 가능")
	check(grid.farm_meadow.size == Vector2i(9, 7) and grid.cabin_lot.end.y == grid.bed_rect.position.y - 1 and grid.cabin_lot.end.x < grid.bed_rect.position.x, "시작 텐트는 확장 평지 위쪽의 밭 북서편에 놓인다")
	for cells in [grid.village_paths.main_cells, grid.village_paths.headman_cells, grid.village_paths.shop_cells, grid.village_paths.woody_cells, grid.village_paths.couple_cells]:
		check(not cells.keys().any(func(c: Vector2i): return grid.farm_meadow.has_point(c)), "확장 평지를 가로지르는 마을길이 없다")
	var meadow: Vector2i = bed + Vector2i(-7, -4)
	var west: Vector2 = grid.cell_center(meadow + Vector2i.LEFT * 2)
	var east: Vector2 = grid.cell_center(meadow + Vector2i.RIGHT * 2)
	check(grid.walk_to(west, east).is_equal_approx(east), "옛 연못의 양쪽 가장자리와 중앙을 걸어서 통과")
	# 채집물이 없는 같은 지형에서 설치 판정을 독립적으로 확인한다.
	var model := preload("res://features/farm/farm_grid.gd").new(grid.size, grid.tile_size, grid.bed_rect.size, game.settings.inventory_settings, grid.world_seed, grid.layout)
	check(model.surface_at(meadow) == model.Surface.GRASS and model.can_place_chest(meadow, meadow + Vector2i.DOWN), "북서쪽 평지의 빈 잔디에 상자 설치 가능")
	check(is_equal_approx(view.get_node("WoodyHouse").scale.x, 1.25) and grid.yard_props.values().has("sawbench"), "목공소 외관 배율 1.25와 야외 작업대")
	var house := view.get_node("HeadmanHouse") as Sprite2D
	var entrance: Vector2i = grid.cell_at(grid.headman_door)
	var approach := entrance + Vector2i.DOWN
	var doors := [grid.cell_at(grid.woody_door), entrance, grid.cell_at(grid.shop_door)]
	for door: Vector2i in doors:
		check(door.x > bed.x and door.distance_to(doors[0]) <= 9.0 and door.distance_to(doors[-1]) <= 9.0, "세 주민 건물은 밭 동쪽 한 마당에 모인다")
	check(grid.cabin_lot.end.x < grid.bed_rect.position.x and grid.couple_home.lot.position.x >= grid.woody_lot.end.x, "왼쪽은 플레이어 집, 오른쪽은 주민 네 건물")
	var square: Vector2i = grid.cell_at(grid.village_paths.square_center(grid))
	check(grid.village_paths.shop_cells.has(square) and grid.village_paths.headman_cells.has(square), "상점과 이장님 댁은 밭 앞 분기 한 곳을 공유한다")
	var lane = grid.village_paths
	check(lane.main[0].is_equal_approx(lane.woody[0]) and lane.main[-1].is_equal_approx(grid.trail_point(0, grid.home.end.y) * grid.tile_size), "목공소 문 앞에서 남쪽 숲길까지 잇는다")
	for point: Vector2 in lane.main:
		check(is_equal_approx(point.x, grid.village_hall.door.x), "큰길의 중심선과 회관 계단 정렬")
	check(is_equal_approx(grid.woody_door.x, grid.shop_door.x) and is_equal_approx(grid.couple_home.gate_foot().x - grid.woody_door.x, 7 * grid.tile_size), "목공소는 상점 열을 유지하고 부부 집 대문은 동쪽으로 일곱 칸")
	check(lane.couple[0].is_equal_approx(lane.woody[0]) and lane.headman[0].is_equal_approx(lane.shop[-1]), "각 줄의 두 건물이 같은 앞길 사용")
	var opening: Vector2i = grid.boundary.gate_cell()
	for y in range(grid.bed_rect.position.y, grid.bed_rect.end.y):
		var verge := Vector2i(grid.bed_rect.end.x, y)
		check(lane.main_cells.has(verge + Vector2i.RIGHT), "시작 밭 동쪽에 한 칸을 두고 중심길이 이어짐 · %s" % verge)
		var surface = grid.Surface.SOIL if verge == opening else grid.Surface.GRASS
		check(grid.surface_at(verge) == surface, "밭과 큰길 사이는 출입구만 흙길이고 양옆은 잔디 · %s" % verge)
	var junction: Vector2 = lane.junction_at(grid.cell_center(opening).y)
	check(grid.walk_to(grid.cell_center(opening + Vector2i.LEFT), junction).is_equal_approx(junction), "밭에서 동쪽 출입구를 거쳐 중심길까지 통행")
	check(view._footpath.width_curve == null and is_equal_approx(view._footpath.width / grid.tile_size, 1.65) and is_equal_approx(view._shop_path.width / grid.tile_size, 0.95) and view._hall_path.width == view._footpath.width, "본길 폭은 일정하고 진입길은 더 좁다")
	check(lane.shop_cells.size() <= 5 and lane.woody_cells.size() <= 6, "상점과 목공소는 큰길에서 짧게 이어진다")
	var couple_path: PackedVector2Array = view.get_node("CouplePath").points
	check(couple_path.size() >= 2 and couple_path[-1] == grid.couple_home.gate_foot() and couple_path[0].is_equal_approx(lane.junction_at(couple_path[0].y)), "큰길에서 농부 부부 집 대문까지 연결")
	for i in range(1, couple_path.size()):
		check(grid.walk_to(couple_path[i - 1], couple_path[i]).is_equal_approx(couple_path[i]), "농부 부부 집 진입로를 따라 통행")
	var flag := view.get_node("HeadmanFlag") as Sprite2D
	check(house.position == grid.headman_door and (house.transform * house.get_rect()).size.is_equal_approx(Vector2(96, 86) * (4.0 / 3.0)) and is_equal_approx(grid.shop_bounds.size.x, 115.2) and house.offset == Vector2(-48, -86), "이장님 댁 너비 4칸, 상점 너비 3.6칸과 정면 문턱 접지점")
	check(flag.position.y > house.position.y and flag.position.x < house.position.x and flag.texture == view.art.headman_flag, "현관 왼쪽 지면에 별도 깃발")
	check(view._headman_path.points == grid.village_paths.headman and view._headman_path.points[0].is_equal_approx(view._shop_path.points[-1]), "같은 마을길 교차로에서 집으로 연결")
	var woody_path: PackedVector2Array = view.get_node("WoodyPath").points
	check(grid.woody_lot.has_area() and view.get_node("WoodyHouse").position == grid.woody_door and view.get_node("Woody").position == grid.woody_foot, "우디와 집의 발 위치")
	check(woody_path.size() >= 2 and woody_path[-1] == grid.woody_door and woody_path[0].is_equal_approx(grid.village_paths.junction_at(woody_path[0].y)), "본길에서 우디 집 문턱까지 연결")
	for i in range(1, woody_path.size()):
		check(grid.walk_to(woody_path[i - 1], woody_path[i]).is_equal_approx(woody_path[i]), "우디 집 진입로를 따라 통행")
	var saved: Dictionary = grid.snapshot()
	check(grid.woody_lot.end.y <= grid.bed_rect.position.y and not saved.has("woody_roof_color"), "우디 집 북쪽 배치와 고정 지붕")
	for color: String in grid.CABIN_COLORS:
		saved.woody_roof_color = color
		check(model.restore_snapshot(saved, game.inventory.catalog) and not model.snapshot().has("woody_roof_color") and model.woody_lot == grid.woody_lot, "이전 지붕색 저장의 우디 집 위치 보존 " + color)
	saved.erase("woody_roof_color")
	check(model.restore_snapshot(saved, game.inventory.catalog) and model.woody_lot == grid.woody_lot and model.village_paths.woody == woody_path, "저장된 우디 집과 길 복원")
	saved.erase("woody_door")
	saved.erase("woody_route")
	var used: Vector2i = grid.cell_at(grid.woody_door)
	check(model.restore_snapshot(saved, game.inventory.catalog, {used: true}) and model.woody_lot.has_area() and not model.is_woody_site(used) and model.village_paths.woody.size() >= 2, "기존 저장의 점유 칸을 보존하며 우디 집과 길 배치")
	check_headman_walk(grid)
	var weeds: Array = grid.wild_weeds.keys()
	check(not weeds.is_empty(), "확장 부지에 뽑을 수 있는 잡초가 자란다")
	if not weeds.is_empty():
		var weed: Vector2i = weeds[0]
		check(grid.collect_weed(weed, game.inventory) and not grid.has_weed(weed), "야생 잡초를 한 번 뽑아 빈 땅을 확보")
		check(model.restore_snapshot(grid.snapshot(), game.inventory.catalog) and model.cleared_meadow.has(weed) and not model.has_weed(weed), "저장 후에도 정리한 잔디 유지")
	check_old_headman_road()
	check(grid.can_move(approach, entrance) and not grid.can_move(entrance, entrance + Vector2i.UP), "정면 문턱까지 통행하고 벽에서 정지")
	check(not grid.can_place_chest(approach, approach + Vector2i.DOWN) and not grid.at_shop_door(grid.headman_door), "현관 앞을 비워 두고 상점과 구분")
	check(stream.chunks.size() == 9, "시작 시 인접한 3×3청크만 로드")
	var home_ground: TileMapLayer = stream.chunks[bed / stream.chunk_size].ground
	check(home_ground.get_used_cells().size() == 256 and stream.chunk_size == 16, "청크마다 실제 TileMapLayer 16×16칸")
	check_tree_activation()
	check_forest_layout()
	visit(bed)
	check(view.get_node("HeadmanHouse").position == grid.headman_door, "농장 재방문 시 같은 자리에 표시")
	var door: Vector2 = grid.shop_door
	grid.till(bed)
	grid.plant(bed, "lettuce_seed")
	grid.water(bed)
	visit(Vector2i(3, 3))
	var key := Vector2i.ZERO
	var chunk = stream.chunks[key]
	check(not view.visible and view.ground_details.get_child_count() == 0 and not stream.chunks.has(bed / stream.chunk_size), "원거리 농장 청크·장식 해제")
	var original: Array = chunk.tree_cells.duplicate()
	check(original.size() > 1, "숲 청크에 벌목 가능한 나무 군집")
	if original.is_empty():
		quit(1)
		return
	var cut: Vector2i = original[0]
	var regrowth_time: float = grid.tree_at(cut).regrowth_seconds
	var survivor: Vector2i = original[-1]
	var foot: Vector2 = grid.tree_feet[survivor]
	var ground: PackedByteArray = chunk.ground.tile_map_data
	var original_details := {}
	for cell in chunk.details.get_used_cells():
		original_details[cell] = [chunk.details.get_cell_source_id(cell), chunk.details.get_cell_atlas_coords(cell)]
	check(grid.fell_tree(cut, player.position), "탐험 중 벌목")
	visit(grid.size - Vector2i.ONE)
	check(not stream.chunks.has(key) and not grid.tree_feet.has(survivor), "먼 청크의 줄기 충돌도 해제")
	check(not stream.chunks.has(grid.size / stream.chunk_size), "월드 밖 청크 제외")
	game._process(regrowth_time - 1.0)
	check(grid.regrown_trees.is_empty() and grid.pending_tree_regrowth.size() == 1, "재생성 1초 전에는 벌목 예약 유지")
	game._process(1.0)
	check(grid.regrown_trees.size() == 1 and grid.pending_tree_regrowth.is_empty(), "미로드 청크도 수종별 재생 시간이 끝나면 한 그루 복원")
	var replacement: Vector2i = grid.regrown_trees.keys()[0]
	check(replacement != cut and replacement / stream.chunk_size == key and not grid.tree_feet.has(replacement), "같은 숲 청크의 다른 좌표에 기록하고 미로드 충돌은 비활성")
	game._process(10.0)
	check(grid.can_harvest(bed) and view._ripe_glints.is_empty(), "농장 밖에서도 성장, 미로드 작물 효과 생략")
	visit(Vector2i(3, 3))
	chunk = stream.chunks[key]
	check(grid.tree_feet[survivor] == foot and not grid.tree_feet.has(cut), "재진입 시 줄기 위치·벌목 이력 보존")
	check(not view.forest_trees.has(cut) and chunk.tree_cells.size() == original.size() and grid.tree_feet.has(replacement), "원래 총수 복원, 새 위치에서만 나무 활성")
	check(not chunk.props.any(func(prop: Sprite2D): return prop.position == grid.felled_cells[cut]), "재방문해도 벤 자리에 그루터기 없음")
	original_details.erase(replacement)
	var reloaded_details := {}
	for cell in chunk.details.get_used_cells():
		reloaded_details[cell] = [chunk.details.get_cell_source_id(cell), chunk.details.get_cell_atlas_coords(cell)]
	check(chunk.details.get_cell_source_id(replacement) == -1, "재생한 나무의 밑동은 기존 초지 장식 대신 뿌리 원화를 사용한다")
	check(ground == chunk.ground.tile_map_data and original_details == reloaded_details, "재생 위치 외에는 재방문 뒤 지형·장식 위치와 종류가 같다")
	check_regrowth(key, cut, replacement, survivor, original.size())
	var near_edge := Vector2i(stream.chunk_size - 2, 3)
	player.position = grid.cell_center(near_edge)
	for frame in 100:
		stream.update_focus(player.position, Vector2.RIGHT)
	check(stream.chunks.has(Vector2i(2, 0)) and stream.chunks[Vector2i(2, 0)].is_inside_tree(), "경계 진입 전에 이동 방향 앞 청크 완성")
	visit(bed)
	check(view.visible and view._ripe_glints.has(bed) and grid.can_harvest(bed) and grid.shop_door == door, "돌아오면 작물 단계와 상점 복원")
	check_passage()
	if "--bench" in OS.get_cmdline_user_args():
		await benchmark()
	if "--soak" in OS.get_cmdline_user_args():
		await soak(300.0)
	elif "--soak-hour" in OS.get_cmdline_user_args():
		await soak(3600.0)
	print("월드 검증 %d개, 실패 %d개" % [checks, failures])
	game.free()
	quit(int(failures > 0))

# 일반 게임 씬에서 카메라와 렌더링을 켜고 동서 오솔길을 왕복한다.
func benchmark() -> void:
	var samples: Array[float] = []
	var crossing: Array[float] = []
	var low := INF
	var high := 0.0
	var peak_chunks := 0
	var boundaries := 0
	var missing := 0
	var frames_since_border := 100
	var margin := 2
	var distance: int = grid.size.x - 2 * margin
	var first: Vector2 = grid.trail_point(1, margin)
	visit(Vector2i(first))
	for i in 40:
		await process_frame
	player.set_physics_process(false)
	var previous_chunk: Vector2i = player.occupied_cell() / stream.chunk_size
	var before := Time.get_ticks_usec()
	var start := before
	for i in range(4 * distance + 1):
		var x := margin + distance - absf(distance - i * 0.5)
		var forward := i <= 2 * distance
		if i == 0 or i == 2 * distance + 1:
			Input.action_release("move_right")
			Input.action_press("move_right" if forward else "move_left")
		player.position = grid.trail_point(1, x) * grid.tile_size
		await process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - before) / 1000.0
		samples.append(ms)
		before = now
		var coord: Vector2i = player.occupied_cell() / stream.chunk_size
		if coord != previous_chunk:
			boundaries += 1
			frames_since_border = 0
			previous_chunk = coord
		if frames_since_border <= 3:
			crossing.append(ms)
		frames_since_border += 1
		peak_chunks = maxi(peak_chunks, stream.chunks.size())
		var visible_area: Rect2 = game.get_viewport_rect()
		var transform: Transform2D = game.get_node("Farm").get_global_transform_with_canvas().affine_inverse()
		for corner: Vector2 in [visible_area.position, visible_area.end, Vector2(visible_area.end.x, 0), Vector2(0, visible_area.end.y)]:
			var cell: Vector2i = grid.cell_at(transform * corner)
			if grid.contains(cell):
				var key: Vector2i = cell / stream.chunk_size
				if not stream.chunks.has(key) or not stream.chunks[key].is_inside_tree() or stream.chunks[key].ground.get_cell_source_id(cell) < 0:
					missing += 1
		var mib := OS.get_static_memory_usage() / 1048576.0
		low = minf(low, mib)
		high = maxf(high, mib)
	Input.action_release("move_left")
	samples.sort()
	crossing.sort()
	check(missing == 0 and boundaries >= 2 * (grid.size.x / stream.chunk_size - 1), "왕복 경계에서 화면에 미로드 타일 없음")
	print("프레임 %d, 경계 %d회, 평균 %.1f FPS, 전체 p95/p99/최대 %.2f/%.2f/%.2f ms, 경계 p95/최대 %.2f/%.2f ms, 엔진 정적 메모리 %.1f~%.1f MiB, 최대 청크 %d, 빈 모서리 %d" % [
		samples.size(), boundaries, samples.size() * 1000000.0 / (before - start),
		samples[floori(samples.size() * 0.95)], samples[floori(samples.size() * 0.99)], samples.back(),
		crossing[floori(crossing.size() * 0.95)], crossing.back(), low, high, peak_chunks, missing])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			var folder := arg.trim_prefix("--capture-dir=")
			for entry in [["farm", grid.bed_rect.get_center()], ["trail", Vector2i(grid.trail_point(1, grid.size.x * 0.7))], ["forest", Vector2i(14, 12)]]:
				visit(entry[1])
				await process_frame
				await RenderingServer.frame_post_draw
				check(root.get_texture().get_image().save_png(folder.path_join(entry[0] + ".png")) == OK, "월드 실행 화면 저장")

# 동일한 출발점으로 돌아온 뒤에만 수치를 비교한다. 공유 아틀라스는 월드 수명이 끝날 때까지 유지한다.
func soak(duration: float) -> void:
	var start_cell := Vector2i(grid.trail_point(1, 2))
	visit(start_cell)
	player.set_physics_process(false)
	var start_ms := Time.get_ticks_msec()
	var simulated := 0.0
	var trips := 0
	var previous_report := -1
	while simulated < duration:
		var home_chunk: Node = stream.chunks[start_cell / stream.chunk_size]
		var old_chunk: WeakRef = weakref(home_chunk)
		var old_ground: WeakRef = weakref(home_chunk.ground)
		var distance: int = grid.size.x - 4
		for step in range(1, 4 * distance + 1):
			var x := 2.0 + distance - absf(distance - step * 0.5)
			player.position = grid.trail_point(1, x) * grid.tile_size
			await process_frame
			simulated += game.get_process_delta_time()
			if step == 2 * distance:
				check(old_chunk.get_ref() == null and old_ground.get_ref() == null, "반대편 도착 후 이전 청크와 지면 노드 해제")
		visit(start_cell)
		for frame in 8:
			await process_frame
			simulated += game.get_process_delta_time()
		trips += 1
		var seconds := (Time.get_ticks_msec() - start_ms) / 1000.0
		var report := floori(simulated / 30)
		if report != previous_report or simulated >= duration:
			previous_report = report
			print("복귀 게임 %.1f초 · 실제 %.1f초 · %d회 · 노드 %d · 리소스 %d · 고아 노드 %d · 정적 메모리 %.2f MiB" % [
				simulated, seconds, trips, get_node_count(), int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
				int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), OS.get_static_memory_usage() / 1048576.0])
