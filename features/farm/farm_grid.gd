extends RefCounted

const Chest = preload("res://features/storage/wooden_chest.gd")
signal chests_changed
var chests: Dictionary[Vector2i, Chest] = {}
const BUNDLE_ITEM := "twig_bundle"
const SPRINKLER_ITEM := "sprinkler"
# 네 칸이 공유하는 꼭짓점. 월드 위치는 vertex * tile_size다.
const SPRINKLER_CELLS := [Vector2i(-1, -1), Vector2i.UP, Vector2i.LEFT, Vector2i.ZERO]
var sprinklers: Dictionary[Vector2i, bool] = {}
signal sprinklers_changed
var bundles: Dictionary[Vector2i, bool] = {}
# 장작 받침대는 상자처럼 한 칸을 차지하고, 도끼를 든 채 옆에서 목재를 장작으로 쪼갠다.
const BLOCK_ITEM := "chopping_block"
const SPLIT_PRODUCT := "split_firewood"
const SPLIT_YIELD := 6
var blocks: Dictionary[Vector2i, bool] = {}
var _next_chest_id := 1
var _chest_slots: int
var _stack_limit: int
var _item_stack_limits: Dictionary = {}

signal tile_updated(cell: Vector2i)
signal forage_gathered(cell: Vector2i, item: Resource)
var forage: Dictionary[Vector2i, Resource] = {}
var picked_bush_cells: Dictionary[Vector2i, bool] = {}

signal tree_collisions_changed
signal tree_felled(cell: Vector2i, direction: float)
enum WeedState { PENDING, CLEAR, GROWING }
var weed_states: Dictionary[Vector2i, int] = {}
var weed_rules: Resource = preload("res://config/farm_weeds.tres")
var weed_rng := RandomNumberGenerator.new()
var weed_draw: Callable = weed_rng.randi_range.bind(1, 100)
var events := preload("res://features/farm/crop_events.gd").new()

enum Surface { GRASS, SOIL, TILLED }

const Fertilizer := preload("res://config/fertilizer_definition.gd")
const COW_MANURE := preload("res://config/items/fertilizer.tres")

const WorldLayout := preload("res://config/world_layout.gd")
var layout: WorldLayout
var woodland_noise := FastNoiseLite.new()
var world_seed: int
var season_id := "spring"
var trail_exit_x: float
var home: Rect2i
var felled_cells: Dictionary[Vector2i, Vector2] = {}
var regrown_trees: Dictionary[Vector2i, int] = {}
var pending_tree_regrowth: Dictionary[Vector2i, float] = {}
var size: Vector2i
var tile_size: int
var bed_rect: Rect2i
const Boundary := preload("res://features/farm/farm_boundary.gd")
const FENCE_ITEM := "wooden_fence"
signal boundary_changed
signal fences_recovered(stored: int, dropped: int)
var boundary: Boundary
var _post_walls: Dictionary[Vector2i, Array] = {}
var shop_bounds := Rect2()
var _shop_base := Rect2()
# 상점 PNG의 논리 픽셀 기준 본채, 왼쪽 덤불, 오른쪽 상품 진열대와 통, 화분 밑면.
# 각 부분을 따로 두어 가운데 나무 계단에는 걸어 올라갈 수 있다.
const SHOP_FOOTPRINTS := [
	[Vector2(26, 37), Vector2(73, 14), Vector2(81, 14), Vector2(125, 37), Vector2(125, 113), Vector2(26, 113)],
	[Vector2(2, 113), Vector2(9, 103), Vector2(24, 104), Vector2(28, 115), Vector2(25, 124), Vector2(4, 124)],
	[Vector2(71, 108), Vector2(122, 105), Vector2(125, 115), Vector2(122, 125), Vector2(72, 125)],
	[Vector2(126, 104), Vector2(142, 104), Vector2(139, 118), Vector2(129, 118)]]
var _shop_outlines: Array[PackedVector2Array] = []
var village_paths := preload("res://features/farm/village_paths.gd").new()
const CABIN_COLORS := ["red", "yellow", "green", "blue"]
var cabin_color: String = CABIN_COLORS.pick_random()
var cabin_lot := Rect2i()
var cabin_base := Rect2()
var _cabin_outline := PackedVector2Array()

var headman_lot := Rect2i()
var headman_base := Rect2()
var _house_outline := PackedVector2Array()
var headman_door := Vector2.ZERO
const BENCH := preload("res://config/items/workbench.tres")
const CRATE := preload("res://config/items/wooden_chest.tres")
const BENCH_ITEM := "workbench"
signal workbench_changed
signal workbench_placed
signal structure_placed
enum BenchFacing { SOUTH, WEST, NORTH, EAST }
var bench_facing := BenchFacing.SOUTH
var _bench_outline := PackedVector2Array()
var _actor_outline := PackedVector2Array()
var bench_bounds := Rect2():
	set(value):
		bench_bounds = value
		_bench_outline.clear()
		if value.has_area():
			_bench_outline = _rect_walking_outline(value)
var shop_door := Vector2.ZERO
const TREE_FEET := [Vector2i(559, 104), Vector2i(68, 109), Vector2i(204, 159), Vector2i(507, 232)]
# 96×112 원화의 발 기준점 (48, 102). 그림자와 가느다란 옆뿌리는 통행할 수 있다.
const TRUNK_OUTLINE := [
	Vector2(-7, -10), Vector2(7, -10), Vector2(7, -7), Vector2(9, -7),
	Vector2(9, -4), Vector2(2, -4), Vector2(2, -2), Vector2(0, -2),
	Vector2(0, 2), Vector2(-2, 2), Vector2(-2, -4), Vector2(-9, -4),
	Vector2(-9, -7), Vector2(-7, -7)]
var tree_definition := preload("res://config/default_tree.tres")
## 원화 열(tree_variants)로 칸의 나무 종류를 정한다. 저장에는 열만 남으므로 종류를 바꿔도 호환된다.
var tree_kinds: Array[Resource] = [tree_definition, preload("res://config/big_tree.tres")]
var tree_feet: Dictionary[Vector2i, Vector2] = {}
var _shake_cooldowns: Dictionary[Vector2i, float] = {}
var tree_variants: Dictionary[Vector2i, int] = {}
var _trunk_walls: Dictionary[Vector2i, PackedVector2Array] = {}
var _tilled_cells: Dictionary[Vector2i, bool] = {}
var _watered_cells: Dictionary[Vector2i, bool] = {}
var _crops_by_seed: Dictionary[String, Resource] = {}
var _planted_cells: Dictionary[Vector2i, String] = {}
var _growth_elapsed: Dictionary[Vector2i, float] = {}
var _harvest_counts: Dictionary[Vector2i, int] = {}
var _fertilized_cells: Dictionary[Vector2i, Fertilizer] = {}
var _rare_cells: Dictionary[Vector2i, bool] = {}
var rarity_rules: Resource
var rarity_rng := RandomNumberGenerator.new()

func _init(dimensions: Vector2i, cell_size: int, bed_size: Vector2i = Vector2i(3, 3), inventory_settings: Resource = preload("res://config/initial_inventory.tres"), seed_value: int = 57319, world_layout: WorldLayout = preload("res://config/default_world_layout.tres")) -> void:
	assert(dimensions.x > 0 and dimensions.y > 0 and cell_size > 0)
	assert(bed_size.x > 0 and bed_size.y > 0)
	_chest_slots = inventory_settings.chest_slots
	_stack_limit = inventory_settings.stack_limit
	rarity_rules = inventory_settings.rarity
	for item in inventory_settings.items:
		_item_stack_limits[item.id] = item.max_stack(_stack_limit)
		if item.crop != null:
			_crops_by_seed[item.id] = item.crop
	size = dimensions
	tile_size = cell_size
	# 두 사람의 접지 폭을 합친 윤곽. 각진 모서리에 걸리지 않도록 장화 양옆을 좁힌다.
	for point: Vector2 in [Vector2(-10, -9), Vector2(10, -9), Vector2(16, -4), Vector2(16, 4),
			Vector2(10, 9), Vector2(-10, 9), Vector2(-16, 4), Vector2(-16, -4), Vector2(-10, -9)]:
		_actor_outline.append(point * tile_size / 32.0)
	var actual_bed := bed_size.min(size)
	var center: Vector2i = size / 2
	bed_rect = Rect2i(center - actual_bed / 2, actual_bed)
	layout = world_layout
	var home_size := size.min(layout.home_size)
	home = Rect2i(center - home_size / 2, home_size)
	boundary = Boundary.new(bed_rect, home)
	_update_boundary()
	world_seed = seed_value
	woodland_noise.seed = seed_value
	woodland_noise.frequency = layout.grove_frequency
	woodland_noise.fractal_octaves = 2
	var south := home.end.y - 1 - bed_rect.end.y
	trail_exit_x = bed_rect.get_center().x - mini(3, (south + 1) / 2) + (0.5 if south == 0 else 1.0)
	var pixel := cell_size / 32.0
	var world := Rect2(Vector2(home.position) * cell_size, Vector2(home.size) * cell_size)
	var site := Rect2(Vector2(world.position.x + 26 * pixel, world.end.y - 166 * pixel), Vector2(144, 130) * pixel)
	site.position.x -= mini(layout.shop_west_tiles, home.position.x) * cell_size
	var world_bounds := Rect2(Vector2.ZERO, Vector2(size) * tile_size)
	if world_bounds.encloses(site.grow(12 * pixel)) and not site.grow(cell_size).intersects(fence_rect()):
		shop_bounds = site
		shop_door = site.position + Vector2(50, 127) * pixel
		_shop_base = Rect2(site.position + Vector2(24, 78) * pixel, Vector2(110, 35) * pixel)
		for part: Array in SHOP_FOOTPRINTS:
			var outline := PackedVector2Array()
			for point: Vector2 in part:
				outline.append(site.position + point * pixel)
			_shop_outlines.append(_walking_outline(outline))
	set_home_trees_loaded(true)
	_site_headman_house(bed_rect.get_center() + layout.headman_house_offset)

	_site_starter_cabin(bed_rect.get_center() + layout.starter_cabin_offset, {})

func _site_starter_cabin(preferred: Vector2i, occupied: Dictionary) -> void:
	cabin_lot = Rect2i()
	cabin_base = Rect2()
	_cabin_outline.clear()
	var best := INF
	# 밭 북쪽의 빈 풀밭을 고른다. 구버전 저장에 있던 시설과 채집물은 피한다.
	for y in range(home.position.y, bed_rect.position.y - 1):
		for x in range(home.position.x, home.end.x - 1):
			var origin := Vector2i(x, y)
			var lot := Rect2i(origin, Vector2i(2, 2))
			var distance := float(origin.distance_squared_to(preferred))
			if distance >= best or lot.intersects(bed_rect.grow(1)) or lot.intersects(headman_lot) or not is_clear_village_site(lot, occupied):
				continue
			var clear := true
			for dy in 2:
				for dx in 2:
					var cell := origin + Vector2i(dx, dy)
					if sprinklers.has(cell) or surface_at(cell) != Surface.GRASS or picked_bush_cells.has(cell) or village_paths.headman_cells.has(cell):
						clear = false
			if clear:
				cabin_lot = lot
				best = distance
	if cabin_lot.has_area():
		var foot := Vector2(cabin_lot.position + Vector2i(1, 2)) * tile_size
		cabin_base = Rect2(foot + Vector2(-28, -39) * tile_size / 32.0, Vector2(56, 39) * tile_size / 32.0)
		_cabin_outline = _rect_walking_outline(cabin_base)

func is_headman_site(cell: Vector2i) -> bool:
	return headman_lot.has_area() and (headman_lot.has_point(cell) or cell == cell_at(headman_door) + Vector2i.DOWN)

# 예전 저장에서 이 자리를 이미 사용한다면 밭 동쪽의 가장 가까운 빈자리로 옮긴다.
func _site_headman_house(preferred: Vector2i, occupied := {}, saved_route := PackedVector2Array()) -> void:
	headman_lot = Rect2i()
	headman_base = Rect2()
	_house_outline.clear()
	headman_door = Vector2.ZERO
	var best_distance := INF
	for y in range(home.position.y + 2, home.end.y - 1):
		for x in range(bed_rect.end.x + 2, home.end.x - 1):
			var door := Vector2i(x, y)
			var distance := float(door.distance_squared_to(preferred))
			if distance >= best_distance:
				continue
			var lot := Rect2i(door - Vector2i.ONE, Vector2i(3, 2))
			var approach := door + Vector2i.DOWN
			if not is_clear_village_site(lot, occupied) or not is_clear_village_site(Rect2i(approach, Vector2i.ONE), occupied):
				continue
			best_distance = distance
			headman_lot = lot
			headman_door = cell_center(door)
	if headman_lot.has_area():
		var pixel := tile_size / 32.0
		# 96×71px 원화의 벽돌 기단. 장화 앞쪽 여유까지 합치면 정면 경계가 문턱에 닿는다.
		headman_base = Rect2(headman_door - Vector2(42, 48) * pixel, Vector2(84, 47.5) * pixel)
		_house_outline = _rect_walking_outline(headman_base)
	village_paths.configure(self, occupied, saved_route)

func is_clear_village_site(area: Rect2i, occupied: Dictionary) -> bool:
	var bounds := Rect2(Vector2(area.position) * tile_size, Vector2(area.size) * tile_size)
	if bounds.intersects(bench_bounds) or bounds.intersects(shop_bounds):
		return false
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			if occupied.has(cell) or is_farmland(cell) or has_ground_object(cell) or tree_feet.has(cell) or regrown_trees.has(cell) or felled_cells.has(cell):
				return false
	return true

func set_home_trees_loaded(loaded: bool) -> void:
	var pixel := tile_size / 32.0
	var world := Rect2(Vector2(home.position) * tile_size, Vector2(home.size) * tile_size)
	var bed := Rect2(Vector2(bed_rect.position) * tile_size, Vector2(bed_rect.size) * tile_size)
	for i in TREE_FEET.size():
		var foot := world.position + (Vector2(TREE_FEET[i]) * world.size / Vector2(640, 384)).round()
		var bounds := Rect2(foot - Vector2(48, 102) * pixel, Vector2(96, 112) * pixel)
		if bounds.intersects(bed) or bounds.intersects(shop_bounds) or not world.encloses(bounds):
			continue
		if loaded:
			register_tree(foot, i % 2)
		elif tree_feet.has(cell_at(foot)):
			unload_tree(cell_at(foot))

func register_tree(foot: Vector2, variant: int) -> bool:
	var cell := cell_at(foot)
	if felled_cells.has(cell):
		return false
	tree_feet[cell] = foot
	tree_variants[cell] = variant
	block_trunk(cell, foot)
	return true

func block_trunk(cell: Vector2i, foot: Vector2) -> void:
	var outline := PackedVector2Array()
	for vertex: Vector2 in TRUNK_OUTLINE:
		outline.append(foot + vertex * tile_size / 32.0)
	_trunk_walls[cell] = _walking_outline(outline)
	tree_collisions_changed.emit()

# 발 기준점 주위 두 장화의 접지 폭을 반영한다. 수관과 앞쪽 그림자는 계속 통행할 수 있다.
func _walking_outline(outline: PackedVector2Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for point in outline:
		for offset: Vector2 in [Vector2(-5, -2), Vector2(5, -2), Vector2(5, 0.5), Vector2(-5, 0.5)]:
			points.append(point + offset * tile_size / 32.0)
	return Geometry2D.convex_hull(points)

func _rect_walking_outline(box: Rect2) -> PackedVector2Array:
	return _walking_outline(PackedVector2Array([box.position, Vector2(box.end.x, box.position.y),
		box.end, Vector2(box.position.x, box.end.y)]))

func unload_tree(cell: Vector2i) -> void:
	tree_feet.erase(cell)
	tree_variants.erase(cell)
	if _trunk_walls.erase(cell):
		tree_collisions_changed.emit()

func tree_at(cell: Vector2i) -> Resource:
	var variant: int = tree_variants.get(cell, -1)
	for kind: Resource in tree_kinds:
		if kind.art_variant == variant:
			return kind
	return tree_definition

func shake_seconds_left(cell: Vector2i) -> int:
	return ceili(_shake_cooldowns.get(cell, 0.0))

func try_start_twig_drop_cooldown(cell: Vector2i) -> bool:
	if not tree_feet.has(cell) or _shake_cooldowns.has(cell):
		return false
	_shake_cooldowns[cell] = tree_at(cell).shake_cooldown_seconds
	return true

func advance_tree_cooldowns(delta: float) -> void:
	if _shake_cooldowns.is_empty() or delta <= 0.0:
		return
	for cell: Vector2i in _shake_cooldowns.keys():
		_shake_cooldowns[cell] -= delta
		if _shake_cooldowns[cell] <= 0.0:
			_shake_cooldowns.erase(cell)

func fell_tree(cell: Vector2i, player_foot: Vector2) -> bool:
	if not tree_feet.has(cell):
		return false
	var direction := 1.0 if tree_feet[cell].x >= player_foot.x else -1.0
	felled_cells[cell] = tree_feet[cell]
	regrown_trees.erase(cell)
	pending_tree_regrowth[cell] = tree_at(cell).regrowth_seconds
	_shake_cooldowns.erase(cell)
	unload_tree(cell)
	tree_felled.emit(cell, direction)
	return true

# 줄기 충돌 외곽과 시설 사이에 캐릭터 한 칸 너비의 통로를 남긴다.
func tree_has_passage(foot: Vector2) -> bool:
	var trunk := Rect2(foot, Vector2.ZERO)
	for vertex: Vector2 in TRUNK_OUTLINE:
		trunk = trunk.expand(foot + vertex * tile_size / 32.0)
	var passage := trunk.grow(tile_size)
	for segment in _fence_walls_in(passage):
		if passage.intersects(Rect2(segment[0], Vector2.ZERO).expand(segment[1]).grow(0.01)):
			return false
	for obstacle: Rect2 in [fence_rect(), _shop_base, headman_base, cabin_base, bench_bounds]:
		if obstacle.has_area() and passage.intersects(obstacle):
			return false
	for cell: Vector2i in chests.keys() + bundles.keys() + blocks.keys():
		if passage.intersects(Rect2(Vector2(cell) * tile_size, Vector2.ONE * tile_size)):
			return false
	return true

func gather(cell: Vector2i, inventory: RefCounted) -> bool:
	var item: Resource = forage.get(cell)
	if item == null or not item.can_gather(inventory.progression) or not inventory.can_store(item.id, 1):
		return false
	forage.erase(cell)
	if not inventory.add_item(item.id):
		forage[cell] = item
		return false
	forage_gathered.emit(cell, item)
	inventory.progression.record_action("gather", item.id)
	return true

func _add_structure_walls(box: Rect2, walls: Array[PackedVector2Array]) -> void:
	var corners := [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
	for i in 4:
		walls.append(PackedVector2Array([corners[i - 1], corners[i]]))

func is_shop_clearing(cell: Vector2i) -> bool:
	if not shop_bounds.has_area():
		return false
	var clearing := shop_bounds.expand(Vector2(home.position.x * tile_size, shop_door.y))
	return clearing.grow(tile_size).has_point(cell_center(cell))

# 첫 칸에서 긴 축을 따라 전방 또는 캐릭터의 오른쪽으로 한 칸 뻗는다.
func workbench_footprint(cell: Vector2i, standing: Vector2i, facing: BenchFacing) -> Rect2i:
	return BENCH.placement.area(cell, standing, facing)

# 줄기의 충돌 다각형은 발이 속한 타일의 경계를 넘을 수 있다.
func _trunk_overlaps_tile(cell: Vector2i) -> bool:
	var box := Rect2(Vector2(cell) * tile_size, Vector2.ONE * tile_size)
	for y in range(cell.y - 1, cell.y + 2):
		for x in range(cell.x - 1, cell.x + 2):
			var key := Vector2i(x, y)
			if not tree_feet.has(key):
				continue
			if key == cell:
				return true
			var polygon := PackedVector2Array()
			for vertex: Vector2 in TRUNK_OUTLINE:
				polygon.append(tree_feet[key] + vertex * tile_size / 32.0)
			var corners := PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)])
			if not Geometry2D.intersect_polygons(polygon, corners).is_empty():
				return true
	return false

func _cell_obstacle_reason(cell: Vector2i, allow_cleared_stump := false, vacated := Rect2i()) -> String:
	if cabin_lot.has_point(cell):
		return tr("시설과 겹칩니다.")
	if is_headman_site(cell):
		return tr("이장님 댁과 출입구는 비워 두세요.")
	if _trunk_overlaps_tile(cell):
		return tr("나무줄기와 겹칩니다.")
	if felled_cells.has(cell) and (not allow_cleared_stump or _trunk_walls.has(cell)):
		return tr("그루터기와 겹칩니다.")
	if forage.has(cell):
		return tr("채집물이 있습니다 · %s") % tr(forage[cell].display_name)
	if picked_bush_cells.has(cell):
		return tr("덤불과 겹칩니다.")
	if chests.has(cell) and not vacated.has_point(cell):
		return tr("보관 상자와 겹칩니다.")
	if bundles.has(cell) and not vacated.has_point(cell):
		return tr("나뭇가지 더미와 겹칩니다.")
	if blocks.has(cell) and not vacated.has_point(cell):
		return tr("장작 받침대와 겹칩니다.")
	return ""

func has_ground_object(cell: Vector2i) -> bool:
	return has_storage_at(cell) or boundary.posts.has(cell) or boundary.drops.has(cell)

func installation_at(foot: Vector2) -> bool:
	var cell := cell_at(foot)
	if bench_bounds.has_point(foot) or has_storage_at(cell) or boundary.posts.has(cell):
		return true
	var vertex := Vector2i((foot / tile_size).round())
	return sprinklers.has(vertex) and foot.distance_to(Vector2(vertex) * tile_size) <= tile_size * 0.25

func resident_can_stand(cell: Vector2i) -> bool:
	if cabin_lot.has_point(cell) or not contains(cell) or not planted_seed(cell).is_empty() or cell == boundary.gate_cell() or village_paths.headman_cells.has(cell):
		return false
	var foot := cell_center(cell)
	return not _shop_base.has_point(foot) and not installation_at(foot) and not workbench_cell_occupied(cell)

func workbench_cell_occupied(cell: Vector2i) -> bool:
	return has_ground_object(cell) or not _cell_obstacle_reason(cell).is_empty()

func footprint_obstacle_reason(area: Rect2i, vacated := Rect2i()) -> String:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if boundary.posts.has(Vector2i(x, y)) or boundary.drops.has(Vector2i(x, y)):
				return tr("울타리와 겹칩니다.")
			var reason := _cell_obstacle_reason(Vector2i(x, y), false, vacated)
			if not reason.is_empty():
				return reason
	return ""

func _shape_placement_error(shape: Resource, target: Vector2i, standing: Vector2i, rotation: int, vacated := Rect2i(), area := Rect2i()) -> String:
	if not contains(standing):
		return tr("지도 경계를 벗어납니다.")
	if shape.placement_radius > 0 and standing.distance_squared_to(target) > shape.placement_radius * shape.placement_radius:
		return tr("캐릭터 주변 %d칸 이내에 설치하세요.") % shape.placement_radius
	if not area.has_area():
		area = shape.area(target, standing, rotation)
	if area.has_point(standing):
		return tr("캐릭터가 서 있는 칸은 비워 두세요.")
	if not Rect2i(Vector2i.ZERO, size).encloses(area):
		return tr("지도 경계를 벗어납니다.")
	if shape.home_only and not home.encloses(area):
		return tr("농장 구역 밖입니다.")
	var bounds := Rect2(Vector2(area.position) * tile_size, Vector2(area.size) * tile_size)
	for cell: Vector2i in boundary.extra:
		if area.has_point(cell):
			return tr("농지와 겹칩니다.")
	if area.intersects(bed_rect):
		return tr("농지와 겹칩니다.")
	if area.has_point(boundary.gate_cell()):
		return tr("남쪽 출입구는 비워 두세요.")
	if bounds.intersects(_shop_base) or (shop_bounds.has_area() and area.has_point(cell_at(shop_door))):
		return tr("상점 건물과 겹칩니다.")
	if bounds.intersects(bench_bounds) and not vacated.has_point(cell_at(bench_bounds.position)):
		return tr("제작대와 겹칩니다.")
	var obstacle := footprint_obstacle_reason(area, vacated)
	if not obstacle.is_empty():
		return obstacle
	if home.intersects(area) and not _keeps_access(area, standing, vacated):
		return tr("설치하면 통로가 막힙니다.")
	return ""

func can_place_shape(shape: Resource, target: Vector2i, standing: Vector2i, rotation := 0) -> bool:
	return _shape_placement_error(shape, target, standing, rotation).is_empty()

func workbench_placement_error(cell: Vector2i, standing: Vector2i, facing := BenchFacing.SOUTH) -> String:
	if bench_bounds.has_area():
		return tr("이미 제작대가 설치되어 있습니다.")
	return _shape_placement_error(BENCH.placement, cell, standing, facing)

func can_place_workbench(cell: Vector2i, standing: Vector2i, facing := BenchFacing.SOUTH) -> bool:
	return workbench_placement_error(cell, standing, facing).is_empty()

func place_workbench(cell: Vector2i, standing: Vector2i, inventory: RefCounted, facing := BenchFacing.SOUTH) -> bool:
	if inventory.selected_id() != BENCH_ITEM or not can_place_workbench(cell, standing, facing):
		return false
	if not inventory.consume(BENCH_ITEM):
		return false
	var footprint := workbench_footprint(cell, standing, facing)
	bench_facing = facing
	bench_bounds = Rect2(Vector2(footprint.position) * tile_size, Vector2(footprint.size) * tile_size)
	inventory.progression.record_action("place", BENCH_ITEM)
	workbench_changed.emit()
	workbench_placed.emit()
	structure_placed.emit()
	return true

func at_workbench(foot: Vector2) -> bool:
	var nearest := foot.clamp(bench_bounds.position, bench_bounds.end)
	return bench_bounds.has_area() and foot.distance_to(nearest) <= tile_size * 0.6 and not crosses_fence(foot, nearest)

func at_shop_door(foot: Vector2) -> bool:
	var nearest := foot.clamp(_shop_base.position, _shop_base.end)
	return _shop_base.has_area() and foot.distance_to(nearest) <= tile_size * 2.0

func at_shop_threshold(foot: Vector2) -> bool:
	var offset := (foot - shop_door) / tile_size
	return shop_bounds.has_area() and absf(offset.x) <= 0.33 and offset.y >= -0.4 and offset.y <= 0.10

func is_farmland(cell: Vector2i) -> bool:
	return contains(cell) and boundary.has_cell(cell)

func expansion_error(cell: Vector2i, standing: Vector2i) -> String:
	if standing.distance_squared_to(cell) != 1 or not is_farmland(standing):
		return tr("밭 안에서 바로 옆 잔디를 향하세요.")
	if not home.has_point(cell) or surface_at(cell) != Surface.GRASS or village_paths.headman_cells.has(cell):
		return tr("농장 안 빈 잔디만 개간할 수 있어요.")
	var tile := Rect2(Vector2(cell) * tile_size, Vector2.ONE * tile_size)
	if bench_bounds.intersects(tile) or shop_bounds.intersects(tile):
		return tr("시설과 겹칩니다.")
	return _cell_obstacle_reason(cell, true)

func expand_field(cell: Vector2i, standing: Vector2i, inventory: RefCounted) -> bool:
	if inventory.selected_id() != "mattock" or not expansion_error(cell, standing).is_empty():
		return false
	var had_post := boundary.add_cell(cell)
	if had_post:
		_recover_post(cell, inventory)
	_update_boundary()
	tile_updated.emit(cell)
	return true

func _recover_post(cell: Vector2i, inventory: RefCounted) -> void:
	if inventory.add_item(FENCE_ITEM):
		fences_recovered.emit(1, 0)
	else:
		boundary.drops[cell] = boundary.drops.get(cell, 0) + 1
		fences_recovered.emit(0, 1)

func fence_placement_error(standing: Vector2i, cell: Vector2i, original := Vector2i(-1, -1)) -> String:
	if not contains(standing) or not contains(cell):
		return tr("지도 경계를 벗어납니다.")
	if not home.has_point(cell):
		return tr("농장 구역 밖입니다.")
	if standing == cell:
		return tr("캐릭터가 서 있는 칸은 비워 두세요.")
	if cell == boundary.gate_cell():
		return tr("남쪽 출입구는 비워 두세요.")
	if cell == _trail_exit_cell():
		return tr("설치하면 통로가 막힙니다.")
	if boundary.posts.has(cell) and cell != original:
		return tr("이미 울타리가 있어요.")
	if is_farmland(cell):
		return tr("농지와 겹칩니다.")
	if boundary.drops.has(cell):
		return tr("울타리와 겹칩니다.")
	var tile := Rect2(Vector2(cell) * tile_size, Vector2.ONE * tile_size)
	if bench_bounds.intersects(tile) or shop_bounds.intersects(tile):
		return tr("시설과 겹칩니다.")
	return _cell_obstacle_reason(cell, true)

func install_fence(cell: Vector2i, standing: Vector2i, inventory: RefCounted) -> bool:
	if inventory.selected_id() != FENCE_ITEM or not fence_placement_error(standing, cell).is_empty():
		return false
	boundary.posts[cell] = true
	if not inventory.consume(FENCE_ITEM):
		boundary.posts.erase(cell)
		return false
	if boundary.posts.size() > boundary.peak_posts:
		boundary.peak_posts = boundary.posts.size()
		inventory.progression.record_action("expand_fence", FENCE_ITEM)
	_update_boundary()
	structure_placed.emit()
	return true

func lift_post(cell: Vector2i, standing: Vector2i, inventory: RefCounted) -> bool:
	if inventory.selected_id() not in ["", "mattock"] or standing.distance_squared_to(cell) != 1 or not boundary.posts.erase(cell):
		return false
	_recover_post(cell, inventory)
	_update_boundary()
	tile_updated.emit(cell)
	return true

func collect_fence(cell: Vector2i, inventory: RefCounted) -> bool:
	var amount := mini(boundary.drops.get(cell, 0), inventory.available(FENCE_ITEM))
	if amount <= 0:
		return false
	boundary.drops[cell] -= amount
	if boundary.drops[cell] == 0:
		boundary.drops.erase(cell)
	inventory.add_item(FENCE_ITEM, amount)
	tile_updated.emit(cell)
	return true

# 옛 울타리는 칸의 변에 있었다. 새 기둥 자리에 이미 캐릭터·시설·채집물이 있으면
# 그 자리를 지키고, 겹친 울타리만 원래 밭 중앙에서 주울 수 있게 한다.
func clear_legacy_post_conflicts(foot: Vector2, active_forage: Array) -> void:
	var occupied := {cell_at(foot): true}
	for entry: Dictionary in active_forage:
		occupied[Vector2i(entry.cell[0], entry.cell[1])] = true
	var recovered := 0
	for cell: Vector2i in boundary.posts.keys():
		var tile := Rect2(Vector2(cell) * tile_size, Vector2.ONE * tile_size)
		if occupied.has(cell) or regrown_trees.has(cell) or has_storage_at(cell) or bench_bounds.intersects(tile) or _trunk_overlaps_tile(cell):
			boundary.posts.erase(cell)
			recovered += 1
	if recovered > 0:
		boundary.peak_posts = boundary.posts.size()
		var center := bed_rect.get_center()
		boundary.drops[center] = boundary.drops.get(center, 0) + recovered
		_update_boundary()

func _update_boundary() -> void:
	_post_walls.clear()
	var half := Vector2(4, 3) * tile_size / 32.0
	for cell: Vector2i in boundary.posts:
		var center := cell_center(cell)
		var box := Rect2(center - half, half * 2)
		var corners := [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
		var walls: Array[PackedVector2Array] = []
		for i in 4:
			walls.append(PackedVector2Array([corners[i - 1], corners[i]]))
		for dir in boundary.connections(cell):
			walls.append(PackedVector2Array([center, center + Vector2(dir) * tile_size * 0.5]))
		_post_walls[cell] = walls
	boundary_changed.emit()

func _fence_walls_in(area: Rect2, vacated := Rect2i()) -> Array[PackedVector2Array]:
	var walls: Array[PackedVector2Array] = []
	var first := cell_at(area.position) - Vector2i.ONE
	var last := cell_at(area.end) + Vector2i.ONE
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			if _post_walls.has(cell) and not vacated.has_point(cell):
				walls.append_array(_post_walls[cell])
	return walls

func can_till(cell: Vector2i) -> bool:
	return is_farmland(cell) and not _tilled_cells.has(cell)

func till_line(start: Vector2i, facing: Vector2i, length: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if facing.length_squared() != 1:
		return cells
	var cell := start
	for step in length:
		if not can_till(cell):
			break
		cells.append(cell)
		cell += facing
	return cells

func sprinkler_area(vertex: Vector2i) -> Rect2i:
	return Rect2i(vertex - Vector2i.ONE, Vector2i(2, 2))

func has_sprinkler_plots(vertex: Vector2i) -> bool:
	for offset: Vector2i in SPRINKLER_CELLS:
		if not is_farmland(vertex + offset):
			return false
	return true

func sprinkler_placement_error(vertex: Vector2i, standing: Vector2i, inventory: RefCounted, original := Vector2i(-1, -1)) -> String:
	var reason: String = inventory.purchase_lock_reason(SPRINKLER_ITEM)
	if not reason.is_empty():
		return reason
	if not contains(standing):
		return tr("지도 경계를 벗어납니다.")
	if not has_sprinkler_plots(vertex):
		return tr("밭 네 칸이 만나는 곳을 선택하세요.")
	if sprinklers.has(vertex) and vertex != original:
		return tr("이미 스프링클러가 있어요.")
	return ""

func place_sprinkler(vertex: Vector2i, standing: Vector2i, inventory: RefCounted) -> bool:
	if inventory.selected_id() != SPRINKLER_ITEM or not sprinkler_placement_error(vertex, standing, inventory).is_empty():
		return false
	if not inventory.consume(SPRINKLER_ITEM):
		return false
	sprinklers[vertex] = true
	sprinklers_changed.emit()
	structure_placed.emit()
	for offset: Vector2i in SPRINKLER_CELLS:
		water(vertex + offset)
	return true

# 경작·수확으로 다시 마른 칸만 급수한다. 범위가 겹쳐도 물 주기는 한 번이다.
func _refresh_dry_tile(cell: Vector2i) -> void:
	for offset: Vector2i in SPRINKLER_CELLS:
		var vertex := cell - offset
		if sprinklers.has(vertex) and water(cell):
			return
	tile_updated.emit(cell)

func till(cell: Vector2i) -> bool:
	return till_cells([cell])

func till_cells(cells: Array[Vector2i]) -> bool:
	if cells.is_empty() or not cells.all(can_till):
		return false
	# 첫 급수·화면 갱신 신호에서도 이번 작업으로 갈린 모든 칸이 보여야 한다.
	for cell in cells:
		_tilled_cells[cell] = true
	for cell in cells:
		_refresh_dry_tile(cell)
	return true

func is_watered(cell: Vector2i) -> bool:
	return _watered_cells.has(cell)

func is_fertilized(cell: Vector2i) -> bool:
	return _fertilized_cells.has(cell)

func can_water(cell: Vector2i) -> bool:
	return is_farmland(cell) and _tilled_cells.has(cell) and not is_watered(cell)

func can_fertilize(cell: Vector2i) -> bool:
	return is_farmland(cell) and _tilled_cells.has(cell) and not is_fertilized(cell)

func water(cell: Vector2i) -> bool:
	if not can_water(cell):
		return false
	_watered_cells[cell] = true
	tile_updated.emit(cell)
	return true

func fertilize(cell: Vector2i, item: Fertilizer = COW_MANURE) -> bool:
	if not can_fertilize(cell) or item == null or item.time_reduction_percent <= 0 or item.time_reduction_percent >= 100:
		return false
	_fertilized_cells[cell] = item
	tile_updated.emit(cell)
	return true

func planted_seed(cell: Vector2i) -> String:
	return _planted_cells.get(cell, "")

func planted_crop(cell: Vector2i) -> Resource:
	return _crops_by_seed.get(planted_seed(cell))

func is_rare(cell: Vector2i) -> bool:
	return _rare_cells.has(cell)

func harvest_id(cell: Vector2i) -> String:
	var crop := planted_crop(cell)
	if crop == null:
		return ""
	return String(crop.rare_id if is_rare(cell) else crop.id)

func rare_chance_percent(cell: Vector2i) -> int:
	var feed: Fertilizer = _fertilized_cells.get(cell)
	return feed.rare_percent if feed != null else rarity_rules.unfertilized_percent

func can_plant(cell: Vector2i) -> bool:
	return is_farmland(cell) and _tilled_cells.has(cell) and planted_seed(cell).is_empty()

func plant(cell: Vector2i, seed_id: String) -> bool:
	var crop: Resource = _crops_by_seed.get(seed_id)
	if crop == null or not can_plant(cell) or not crop.seasons.has(season_id):
		return false
	weed_states[cell] = WeedState.PENDING
	events.plant(cell, crop.id)
	_planted_cells[cell] = seed_id
	_growth_elapsed[cell] = 0.0
	_harvest_counts[cell] = 0
	tile_updated.emit(cell)
	return true

func harvest_count(cell: Vector2i) -> int:
	return _harvest_counts.get(cell, 0)

func current_growth_seconds(cell: Vector2i) -> int:
	var crop := planted_crop(cell)
	if crop == null:
		return 0
	return crop.growth_seconds if harvest_count(cell) == 0 else crop.regrowth_seconds

func growth_stage(cell: Vector2i) -> int:
	var crop := planted_crop(cell)
	if events.recovering(cell):
		return crop.Stage.GROWING
	return crop.stage_at(_growth_elapsed[cell], current_growth_seconds(cell)) if crop != null else -1

func visual_stage(cell: Vector2i) -> int:
	var crop := planted_crop(cell)
	if crop == null:
		return -1
	var count := harvest_count(cell)
	if count == 0:
		return growth_stage(cell)
	var offset := 5 if count == 1 else 8
	if not is_watered(cell) and _growth_elapsed.get(cell, 0.0) <= 0.000001:
		return offset
	return offset + (2 if growth_stage(cell) == crop.Stage.MATURE else 1)

func has_weed(cell: Vector2i) -> bool:
	return weed_states.get(cell) == WeedState.GROWING

func weed_base(cell: Vector2i, standing := Vector2i(-2, -2)) -> Vector2:
	var edge := standing - cell
	var offset := Vector2(10, 8)
	if edge.length_squared() == 1:
		# 작업자는 자기 칸에 서고 손 가까운 흙 가장자리에서 풀을 잡는다.
		offset = Vector2(edge.x * 14, 8) if edge.x else Vector2(8, edge.y * 15)
	return cell_center(cell) + offset * tile_size / 32.0

func collect_weed(cell: Vector2i, inventory: RefCounted) -> bool:
	if not has_weed(cell) or not inventory.can_store("weed", 1):
		return false
	weed_states[cell] = WeedState.CLEAR
	if not inventory.add_item("weed", 1):
		weed_states[cell] = WeedState.GROWING
		return false
	tile_updated.emit(cell)
	return true

func advance_growth(delta: float) -> void:
	if delta <= 0.0:
		return
	for cell in _growth_elapsed:
		if events.recovering(cell):
			if events.grow_berry(cell, delta):
				tile_updated.emit(cell)
			continue
		if not is_watered(cell):
			continue
		var crop := planted_crop(cell)
		var elapsed := _growth_elapsed[cell]
		var duration := float(current_growth_seconds(cell))
		if elapsed >= duration:
			continue
		var feed: Fertilizer = _fertilized_cells.get(cell)
		var reduction := feed.time_reduction_percent if feed != null else 0
		var gain := delta * (100.0 / (100 - reduction))
		if has_weed(cell):
			gain *= weed_rules.growth_multiplier
		elif weed_states.get(cell) == WeedState.PENDING:
			var to_sprout := maxf(0, duration * crop.Stage.SPROUT / crop.Stage.MATURE - elapsed)
			if gain >= to_sprout:
				weed_states[cell] = WeedState.CLEAR
				if weed_draw.call() <= weed_rules.chance_percent:
					weed_states[cell] = WeedState.GROWING
					gain = to_sprout + (gain - to_sprout) * weed_rules.growth_multiplier
		if events.trigger_stages.has(cell):
			var trigger: float = duration * events.trigger_stages[cell] / crop.Stage.MATURE
			if elapsed + gain >= trigger:
				events.roll(cell)
		var next := minf(elapsed + gain, duration)
		# 시비 배율의 부동소수점 반올림으로 정확히 성숙할 프레임이 밀리지 않게 한다.
		if absf(duration - next) < 0.000000001:
			next = duration
		_growth_elapsed[cell] = next
		var previous_stage: int = crop.stage_at(elapsed, duration)
		var next_stage: int = crop.stage_at(next, duration)
		if next_stage != previous_stage:
			if next_stage == crop.Stage.MATURE and not crop.rare_id.is_empty():
				if rarity_rng.randi_range(1, 100) <= rare_chance_percent(cell):
					_rare_cells[cell] = true
			tile_updated.emit(cell)

func can_harvest(cell: Vector2i) -> bool:
	var crop := planted_crop(cell)
	return crop != null and growth_stage(cell) == crop.Stage.MATURE

func harvest(cell: Vector2i) -> bool:
	if not can_harvest(cell):
		return false
	_watered_cells.erase(cell)
	_fertilized_cells.erase(cell)
	var crop := planted_crop(cell)
	var next_count := harvest_count(cell) + 1
	if next_count >= crop.harvests_per_plant:
		return remove_crop(cell)
	events.finish(self, cell)
	_harvest_counts[cell] = next_count
	_growth_elapsed[cell] = 0.0
	_rare_cells.erase(cell)
	_refresh_dry_tile(cell)
	return true

func remove_crop(cell: Vector2i) -> bool:
	if not _planted_cells.erase(cell):
		return false
	events.finish(self, cell)
	events.states.erase(cell)
	weed_states.erase(cell)
	_growth_elapsed.erase(cell)
	_harvest_counts.erase(cell)
	_rare_cells.erase(cell)
	_refresh_dry_tile(cell)
	return true

func snapshot() -> Dictionary:
	var tilled: Array = []
	var watered: Array = []
	var fertilized: Array = []
	var crops: Array = []
	for cell: Vector2i in _tilled_cells:
		tilled.append([cell.x, cell.y])
	for cell: Vector2i in _watered_cells:
		watered.append([cell.x, cell.y])
	for cell: Vector2i in _fertilized_cells:
		var item: Resource = _fertilized_cells[cell]
		fertilized.append({"cell": [cell.x, cell.y], "id": String(item.id)})
	for cell: Vector2i in _planted_cells:
		crops.append({
			"cell": [cell.x, cell.y],
			"seed": _planted_cells[cell],
			"growth": _growth_elapsed.get(cell, 0.0),
			"growth_seconds": current_growth_seconds(cell),
			"harvest_count": harvest_count(cell),
			"weed_state": weed_states[cell],
			"event": events.states[cell],
			"event_seconds": events.remaining.get(cell, 0.0),
			"rare": _rare_cells.has(cell),
		})
		if cell == events.pecking_cell:
			crops.back()["pecking"] = true
		if events.trigger_stages.has(cell):
			crops.back()["event_stage"] = events.trigger_stages[cell]
	var felled: Array = []
	var pending_trees: Array = []
	var regrown: Array = []
	var shake_cooldowns: Array = []
	for cell: Vector2i in felled_cells:
		var foot: Vector2 = felled_cells[cell]
		felled.append({"cell": [cell.x, cell.y], "foot": [foot.x, foot.y]})
	for cell: Vector2i in pending_tree_regrowth:
		pending_trees.append({"cell": [cell.x, cell.y], "remaining": pending_tree_regrowth[cell]})
	for cell: Vector2i in regrown_trees:
		regrown.append({"cell": [cell.x, cell.y], "variant": regrown_trees[cell]})
	for cell: Vector2i in _shake_cooldowns:
		shake_cooldowns.append({"cell": [cell.x, cell.y], "remaining": _shake_cooldowns[cell]})
	var chest_data: Array = []
	for chest in chests.values():
		chest_data.append(chest.snapshot())
	var bundle_cells: Array = []
	for cell: Vector2i in bundles:
		bundle_cells.append([cell.x, cell.y])
	var block_cells: Array = []
	for cell: Vector2i in blocks:
		block_cells.append([cell.x, cell.y])
	var sprinkler_vertices := []
	for vertex: Vector2i in sprinklers:
		sprinkler_vertices.append([vertex.x, vertex.y])
	var bench_cell := Vector2i.ZERO
	var bench_size := Vector2i.ZERO
	if bench_bounds.has_area():
		bench_cell = cell_at(bench_bounds.position)
		bench_size = Vector2i((bench_bounds.size / tile_size).round())
	return {
		"world": {"size": [size.x, size.y], "tile_size": tile_size, "seed": world_seed,
			"bed": [bed_rect.position.x, bed_rect.position.y, bed_rect.size.x, bed_rect.size.y], "generation": 1},
		"boundary": boundary.snapshot(),
		"cabin_color": cabin_color,
		"cabin_origin": cabin_lot.position if cabin_lot.has_area() else null,
		"headman_door": cell_at(headman_door) if headman_lot.has_area() else null,
		"headman_route": village_paths.headman_route.duplicate(),
		"tilled": tilled,
		"watered": watered,
		"fertilized": fertilized,
		"crops": crops,
		"rare_rng": str(rarity_rng.state),
		"event_rng": str(events.rng.state),
		"weed_rng": str(weed_rng.state),
		"first_harvest": events.first_harvest,
		"strawberry_planted": events.strawberry_planted,
		"trees": {"felled": felled, "pending": pending_trees, "regrown": regrown, "shake": shake_cooldowns},
		"chests": chest_data,
		"bundles": bundle_cells,
		"blocks": block_cells,
		"sprinklers": sprinkler_vertices,
		"next_chest_id": _next_chest_id,
		"bench": {"present": bench_bounds.has_area(), "cell": [bench_cell.x, bench_cell.y],
			"size": [bench_size.x, bench_size.y], "facing": bench_facing},
	}

static func _is_integer_pair(value: Variant) -> bool:
	return value is Array and value.size() == 2 and typeof(value[0]) == TYPE_INT and typeof(value[1]) == TYPE_INT

static func _is_number_pair(value: Variant) -> bool:
	return value is Array and value.size() == 2 and typeof(value[0]) in [TYPE_INT, TYPE_FLOAT] and typeof(value[1]) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value[0])) and is_finite(float(value[1]))

func _saved_cell(value: Variant) -> bool:
	return _is_integer_pair(value) and contains(Vector2i(value[0], value[1]))

# 재배 시간이 기록되지 않은 이전 저장은 당시 작물의 성숙 기준으로 읽는다.
func _saved_duration(entry: Dictionary, crop: Resource) -> int:
	var duration: Variant = entry.get("growth_seconds", {"lettuce_seed": 70, "young_radish_seed": 90, "pea_seed": 120}.get(entry.seed, crop.growth_seconds))
	return duration if typeof(duration) == TYPE_INT and duration > 0 and duration <= 3600 else 0

func validate_snapshot(data: Dictionary, catalog: Dictionary) -> bool:
	if data.has("cabin_color") and data.cabin_color not in CABIN_COLORS:
		return false
	var world: Variant = data.get("world")
	if not world is Dictionary or not _is_integer_pair(world.get("size")):
		return false
	if Vector2i(world.size[0], world.size[1]) != size or int(world.get("tile_size", -1)) != tile_size or int(world.get("seed", -1)) != world_seed or int(world.get("generation", 0)) != 1:
		return false
	var saved_bed: Variant = world.get("bed")
	if not saved_bed is Array or saved_bed.size() != 4:
		return false
	for value in saved_bed:
		if typeof(value) != TYPE_INT:
			return false
	if Rect2i(Vector2i(saved_bed[0], saved_bed[1]), Vector2i(saved_bed[2], saved_bed[3])) != bed_rect:
		return false
	var saved_boundary := Boundary.new(bed_rect, home)
	if not saved_boundary.read_saved(data.get("boundary")):
		return false
	var tilled := {}
	for cell_data in data.get("tilled", []):
		if not _saved_cell(cell_data):
			return false
		var cell := Vector2i(cell_data[0], cell_data[1])
		if not saved_boundary.has_cell(cell) or tilled.has(cell):
			return false
		tilled[cell] = true
	var watered := {}
	for cell_data in data.get("watered", []):
		if not _saved_cell(cell_data):
			return false
		var cell := Vector2i(cell_data[0], cell_data[1])
		if not tilled.has(cell) or watered.has(cell):
			return false
		watered[cell] = true
	var fertilized := {}
	for entry in data.get("fertilized", []):
		if not entry is Dictionary or not _saved_cell(entry.get("cell")) or not catalog.has(String(entry.get("id", ""))):
			return false
		var cell := Vector2i(entry.cell[0], entry.cell[1])
		var item: Resource = catalog[String(entry.id)]
		if not item is Fertilizer or not tilled.has(cell) or fertilized.has(cell):
			return false
		fertilized[cell] = true
	if not data.get("weed_rng", "0") is String or not String(data.get("weed_rng", "0")).is_valid_int():
		return false
	if not data.get("event_rng", "0") is String or not String(data.get("event_rng", "0")).is_valid_int() or not data.get("first_harvest", false) is bool or not data.get("strawberry_planted", false) is bool:
		return false
	var has_active_bird := false
	var planted := {}
	for entry in data.get("crops", []):
		if not entry is Dictionary or not _saved_cell(entry.get("cell")) or typeof(entry.get("seed")) != TYPE_STRING:
			return false
		var cell := Vector2i(entry.cell[0], entry.cell[1])
		var crop: Resource = _crops_by_seed.get(entry.seed)
		var growth: Variant = entry.get("growth")
		var harvest_count: Variant = entry.get("harvest_count", 0)
		if crop == null or not tilled.has(cell) or planted.has(cell) or typeof(growth) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(growth)) or float(growth) < 0 or _saved_duration(entry, crop) == 0 or float(growth) > _saved_duration(entry, crop) or typeof(harvest_count) != TYPE_INT or harvest_count < 0 or harvest_count >= crop.harvests_per_plant:
			return false
		if typeof(entry.get("rare")) != TYPE_BOOL or (entry.rare and crop.rare_id.is_empty()):
			return false
		if entry.has("weed_state") and (not entry.weed_state is int or entry.weed_state not in WeedState.values()):
			return false
		if not events.valid_plot(entry, crop):
			return false
		if entry.get("pecking", false) or entry.get("event") == events.State.APPROACH:
			if has_active_bird:
				return false
			has_active_bird = true
		planted[cell] = true
	if typeof(data.get("rare_rng")) != TYPE_STRING or not String(data.rare_rng).is_valid_int():
		return false
	var trees: Variant = data.get("trees")
	if not trees is Dictionary:
		return false
	var tree_cells := {}
	for entry in trees.get("felled", []):
		if not entry is Dictionary or not _saved_cell(entry.get("cell")) or not _is_number_pair(entry.get("foot")):
			return false
		var cell := Vector2i(entry.cell[0], entry.cell[1])
		if tree_cells.has(cell):
			return false
		tree_cells[cell] = true
	for key in ["pending", "shake"]:
		for entry in trees.get(key, []):
			if not entry is Dictionary or not _saved_cell(entry.get("cell")) or typeof(entry.get("remaining")) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(entry.remaining)) or float(entry.remaining) < 0:
				return false
			if key == "pending" and not tree_cells.has(Vector2i(entry.cell[0], entry.cell[1])):
				return false
	var regrown_cells := {}
	for entry in trees.get("regrown", []):
		if not entry is Dictionary or not _saved_cell(entry.get("cell")) or typeof(entry.get("variant")) != TYPE_INT or entry.variant < 0 or entry.variant > 1:
			return false
		var cell := Vector2i(entry.cell[0], entry.cell[1])
		if regrown_cells.has(cell):
			return false
		regrown_cells[cell] = true
	var chest_cells := {}
	var chest_ids := {}
	var max_chest_id := 0
	for chest in data.get("chests", []):
		if not chest is Dictionary or typeof(chest.get("id")) != TYPE_INT or typeof(chest.get("capacity")) != TYPE_INT or chest.capacity != _chest_slots or not _saved_cell([chest.get("x"), chest.get("y")]) or not chest.get("slots") is Array or chest.slots.size() != _chest_slots:
			return false
		var facing: Variant = chest.get("facing", 0)
		if typeof(facing) != TYPE_INT or facing < 0 or facing > 3:
			return false
		var cell := Vector2i(chest.x, chest.y)
		if not home.has_point(cell) or chest_cells.has(cell) or chest_ids.has(chest.id):
			return false
		chest_cells[cell] = true
		chest_ids[chest.id] = true
		max_chest_id = maxi(max_chest_id, chest.id)
		for stack in chest.slots:
			if not stack is Dictionary:
				return false
			var id := String(stack.get("id", ""))
			var count: Variant = stack.get("count", 0)
			if id.is_empty():
				if int(count) != 0:
					return false
			elif not catalog.has(id) or typeof(count) != TYPE_INT or count < 1 or count > catalog[id].max_stack(_stack_limit):
				return false
	var bundle_cells: Variant = data.get("bundles", [])
	var vertices: Variant = data.get("sprinklers", [])
	if not vertices is Array:
		return false
	var seen_vertices := {}
	for pair in vertices:
		if not _saved_cell(pair):
			return false
		var vertex := Vector2i(pair[0], pair[1])
		for offset: Vector2i in SPRINKLER_CELLS:
			if not saved_boundary.has_cell(vertex + offset):
				return false
		if seen_vertices.has(vertex):
			return false
		seen_vertices[vertex] = true
	var block_cells: Variant = data.get("blocks", [])
	if not bundle_cells is Array or not block_cells is Array:
		return false
	for pair in bundle_cells + block_cells:
		if not _saved_cell(pair):
			return false
		var cell := Vector2i(pair[0], pair[1])
		if not home.has_point(cell) or chest_cells.has(cell):
			return false
		chest_cells[cell] = true
	if typeof(data.get("next_chest_id")) != TYPE_INT or data.next_chest_id <= max_chest_id:
		return false
	var bench: Variant = data.get("bench")
	if not bench is Dictionary or typeof(bench.get("present")) != TYPE_BOOL or not _is_integer_pair(bench.get("cell")) or not _is_integer_pair(bench.get("size")) or typeof(bench.get("facing")) != TYPE_INT:
		return false
	if bench.facing < BenchFacing.SOUTH or bench.facing > BenchFacing.EAST:
		return false
	if bench.present:
		var cell := Vector2i(bench.cell[0], bench.cell[1])
		var footprint := Vector2i(bench.size[0], bench.size[1])
		if not Rect2i(Vector2i.ZERO, size).encloses(Rect2i(cell, footprint)) or footprint.x * footprint.y != 2:
			return false
	return true

func restore_snapshot(data: Dictionary, catalog: Dictionary, occupied := {}) -> bool:
	data = data.duplicate(true)
	if data.get("chests") is Array:
		var storage := preload("res://features/inventory/stack_store.gd").new(0, _stack_limit, 0, _item_stack_limits)
		for entry in data.chests:
			if entry is Dictionary and entry.get("slots") is Array:
				entry.slots = storage.separated_tools(entry.slots)
	if not validate_snapshot(data, catalog):
		return false
	boundary = Boundary.new(bed_rect, home)
	boundary.read_saved(data.get("boundary"))
	sprinklers.clear()
	for pair in data.get("sprinklers", []):
		sprinklers[Vector2i(pair[0], pair[1])] = true
	_tilled_cells.clear()
	_watered_cells.clear()
	_fertilized_cells.clear()
	events.pecking_cell = events.NO_CELL
	weed_states.clear()
	if data.has("weed_rng"):
		weed_rng.state = int(data.weed_rng)
	events.states.clear()
	events.trigger_stages.clear()
	events.remaining.clear()
	events.first_harvest = data.get("first_harvest", false)
	events.strawberry_planted = data.get("strawberry_planted", false)
	if data.has("event_rng"):
		events.rng.state = int(data.event_rng)
	_planted_cells.clear()
	_growth_elapsed.clear()
	_harvest_counts.clear()
	_rare_cells.clear()
	for cell_data in data.tilled:
		_tilled_cells[Vector2i(cell_data[0], cell_data[1])] = true
	for cell_data in data.watered:
		_watered_cells[Vector2i(cell_data[0], cell_data[1])] = true
	for entry in data.fertilized:
		_fertilized_cells[Vector2i(entry.cell[0], entry.cell[1])] = catalog[entry.id]
	for entry in data.crops:
		var cell := Vector2i(entry.cell[0], entry.cell[1])
		_planted_cells[cell] = entry.seed
		var crop := planted_crop(cell)
		_harvest_counts[cell] = int(entry.get("harvest_count", 0))
		if entry.has("growth_seconds"):
			_growth_elapsed[cell] = (float(entry.growth) / _saved_duration(entry, crop)) * current_growth_seconds(cell)
		else:
			# 기준 시간이 없던 저장에서는 이미 쌓인 성장량을 새 성숙 한도까지 보존한다.
			if entry.seed == "pea_seed":
				_growth_elapsed[cell] = (float(entry.growth) / _saved_duration(entry, crop)) * current_growth_seconds(cell)
			else:
				_growth_elapsed[cell] = minf(float(entry.growth), current_growth_seconds(cell))
		events.restore_plot(cell, entry)
		var pending: bool = harvest_count(cell) == 0 and growth_stage(cell) < crop.Stage.SPROUT
		weed_states[cell] = entry.get("weed_state", WeedState.PENDING if pending else WeedState.CLEAR)
		if crop.id == &"strawberry":
			events.strawberry_planted = true
		if entry.rare:
			_rare_cells[cell] = true
	rarity_rng.state = int(data.rare_rng)
	var trees: Dictionary = data.trees
	for cell: Vector2i in tree_feet.keys():
		unload_tree(cell)
	tree_feet.clear()
	tree_variants.clear()
	_trunk_walls.clear()
	felled_cells.clear()
	pending_tree_regrowth.clear()
	regrown_trees.clear()
	_shake_cooldowns.clear()
	for entry in trees.felled:
		felled_cells[Vector2i(entry.cell[0], entry.cell[1])] = Vector2(float(entry.foot[0]), float(entry.foot[1]))
	for entry in trees.pending:
		pending_tree_regrowth[Vector2i(entry.cell[0], entry.cell[1])] = float(entry.remaining)
	for entry in trees.regrown:
		regrown_trees[Vector2i(entry.cell[0], entry.cell[1])] = entry.variant
	for entry in trees.shake:
		_shake_cooldowns[Vector2i(entry.cell[0], entry.cell[1])] = float(entry.remaining)
	set_home_trees_loaded(true)
	chests.clear()
	for entry in data.chests:
		var cell := Vector2i(entry.x, entry.y)
		var chest := Chest.new(entry.id, cell, entry.capacity, _stack_limit, _item_stack_limits, entry.get("facing", 0))
		chest.store.slots.assign(entry.slots.duplicate(true))
		chests[cell] = chest
	bundles.clear()
	for pair in data.get("bundles", []):
		bundles[Vector2i(pair[0], pair[1])] = true
	blocks.clear()
	for pair in data.get("blocks", []):
		blocks[Vector2i(pair[0], pair[1])] = true
	_next_chest_id = data.next_chest_id
	var bench: Dictionary = data.bench
	bench_bounds = Rect2()
	if bench.present:
		var cell := Vector2i(bench.cell[0], bench.cell[1])
		var footprint := Vector2i(bench.size[0], bench.size[1])
		bench_bounds = Rect2(Vector2(cell) * tile_size, Vector2(footprint) * tile_size)
		bench_facing = bench.facing
	else:
		bench_facing = BenchFacing.SOUTH
	var preferred: Variant = data.get("headman_door")
	if not preferred is Vector2i or not home.has_point(preferred):
		preferred = bed_rect.get_center() + layout.headman_house_offset
	var route: Variant = data.get("headman_route")
	_site_headman_house(preferred, occupied, route if route is PackedVector2Array else PackedVector2Array())
	cabin_color = data.get("cabin_color", CABIN_COLORS[posmod(world_seed, CABIN_COLORS.size())])
	var origin: Variant = data.get("cabin_origin")
	_site_starter_cabin(origin if origin is Vector2i else bed_rect.get_center() + layout.starter_cabin_offset, occupied)
	_update_boundary()
	chests_changed.emit()
	workbench_changed.emit()
	if bench_bounds.has_area():
		workbench_placed.emit()
	sprinklers_changed.emit()
	tree_collisions_changed.emit()
	return true

# 세 곡선은 전역 좌표에서 샘플링한다. 연결점과 방향이 청크 생성 순서와 무관하다.
func trail_point(route: int, step: float) -> Vector2:
	var home_end: Vector2i = home.end
	var space := Vector2(size - home_end)
	var width := minf(size.x, size.y) * layout.trail_bend
	var offset := woodland_noise.get_noise_1d(step * 0.76 + route * 921.0) * width
	match route:
		0: return Vector2(trail_exit_x + offset * smoothstep(0.0, maxf(1.0, space.y * 0.35), step - home_end.y), step)
		1: return Vector2(step, home_end.y + space.y * layout.trail_offsets.y + offset)
		_: return Vector2(home_end.x + space.x * layout.trail_offsets.x + offset, step)

func near_trail(point: Vector2, radius: float) -> bool:
	return (point.y >= home.end.y and absf(point.x - trail_point(0, point.y).x) < radius
		or absf(point.y - trail_point(1, point.x).y) < radius
		or absf(point.x - trail_point(2, point.y).x) < radius)

func surface_at(cell: Vector2i) -> Surface:
	if not contains(cell):
		return Surface.GRASS
	if is_farmland(cell):
		return Surface.TILLED if _tilled_cells.has(cell) else Surface.SOIL
	if size != home.size and not home.has_point(cell):
		return Surface.SOIL if near_trail(Vector2(cell) + Vector2(0.5, 0.5), 0.45) else Surface.GRASS
	# 남쪽 출입구에서 시작해 두 칸 폭으로 완만하게 왼쪽으로 굽는 오솔길.
	var south := cell.y - bed_rect.end.y
	if south < 0 or cell.y >= home.end.y:
		return Surface.GRASS
	var gate_x := bed_rect.get_center().x
	var bend := mini(3, (south + 1) / 2)
	var left := gate_x - bend
	var width := 1 if south == 0 else 2
	return Surface.SOIL if cell.x >= left and cell.x < left + width else Surface.GRASS

func contains(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < size.x and cell.y < size.y

func cell_center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * tile_size

func cell_at(local_position: Vector2) -> Vector2i:
	return Vector2i((local_position / tile_size).floor())

# 울타리의 발 위치를 기준으로 표시와 이동 판정이 같은 경계를 사용한다.
func fence_rect() -> Rect2:
	return Rect2(cell_center(bed_rect.position - Vector2i.ONE), Vector2(bed_rect.size + Vector2i.ONE) * tile_size)

func fence_segments() -> Array[PackedVector2Array]:
	var walls: Array[PackedVector2Array] = []
	for segments: Array in _post_walls.values():
		walls.append_array(segments)
	return walls

func has_storage_at(cell: Vector2i) -> bool:
	return chests.has(cell) or bundles.has(cell) or blocks.has(cell)

func place_block(cell: Vector2i, standing: Vector2i, inventory: RefCounted) -> bool:
	if inventory.selected_id() != BLOCK_ITEM or not can_place_shape(inventory.catalog[BLOCK_ITEM].placement, cell, standing):
		return false
	blocks[cell] = true
	if not inventory.consume(BLOCK_ITEM):
		blocks.erase(cell)
		return false
	inventory.progression.record_action("place", BLOCK_ITEM)
	chests_changed.emit()
	structure_placed.emit()
	return true

func can_split_wood(cell: Vector2i, inventory: RefCounted) -> bool:
	return blocks.has(cell) and inventory != null and inventory.quantity("wood") > 0 and inventory.can_store(SPLIT_PRODUCT, SPLIT_YIELD)

# 목재 소비와 장작 획득을 함께 반영하고, 하나라도 실패하면 되돌린다.
func split_wood(cell: Vector2i, inventory: RefCounted) -> bool:
	if not can_split_wood(cell, inventory) or not inventory.remove_item("wood", 1):
		return false
	if not inventory.add_item(SPLIT_PRODUCT, SPLIT_YIELD):
		inventory.add_item("wood")
		return false
	return true

func place_bundle(cell: Vector2i, standing: Vector2i, inventory: RefCounted) -> bool:
	if inventory.selected_id() != BUNDLE_ITEM or not can_place_shape(inventory.catalog[BUNDLE_ITEM].placement, cell, standing):
		return false
	bundles[cell] = true
	if not inventory.consume(BUNDLE_ITEM):
		bundles.erase(cell)
		return false
	chests_changed.emit()
	structure_placed.emit()
	return true

func unpack_bundle(cell: Vector2i, inventory: RefCounted) -> bool:
	if not bundles.has(cell):
		return false
	var amount: int = inventory.progression.product_recipes[BUNDLE_ITEM].materials.twig
	bundles.erase(cell)
	if not inventory.add_item("twig", amount):
		bundles[cell] = true
		return false
	chests_changed.emit()
	return true

func can_place_chest(cell: Vector2i, standing: Vector2i) -> bool:
	return can_place_shape(CRATE.placement, cell, standing)

func _trail_exit_cell() -> Vector2i:
	return Vector2i(floori(trail_exit_x), home.end.y - 1)

func _keeps_access(blocked: Rect2i, standing: Vector2i, vacated := Rect2i()) -> bool:
	var exit_cell := _trail_exit_cell()
	var required: Array[Vector2i] = [boundary.gate_cell(), bed_rect.get_center(), exit_cell]
	if headman_lot.has_area():
		required.append(cell_at(headman_door) + Vector2i.DOWN)
	if shop_bounds.has_area():
		var approach := cell_at(shop_door + Vector2.DOWN * tile_size * 0.25)
		required.append(approach.clamp(home.position, home.end - Vector2i.ONE))
	# 기존 상자도 한 방향 이상에서 열 수 있어야 한다.
	var pending: Array = chests.keys() + bundles.keys() + blocks.keys()
	if vacated.has_area():
		pending.erase(vacated.position)
	var bench_reachable := vacated.has_point(cell_at(bench_bounds.position)) or not bench_bounds.has_area() or not Rect2(Vector2(home.position) * tile_size, Vector2(home.size) * tile_size).intersects(bench_bounds)
	var placement_reachable := false
	# 농장 밖에서 설치할 때는 농장 출입구에서 시설까지 이어지는 통로를 검사한다.
	var start := standing if home.has_point(standing) else exit_cell
	if blocked.has_point(start):
		return false
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var cursor := 0
	while cursor < queue.size():
		var here := queue[cursor]
		cursor += 1
		required.erase(here)
		var can_interact := not is_farmland(here)
		if can_interact and not bench_reachable:
			bench_reachable = at_workbench(cell_center(here))
		for direction: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next := here + direction
			if can_interact and (pending.has(next) or blocked.has_point(next)) and not crosses_fence(cell_center(here), cell_center(next)):
				pending.erase(next)
				placement_reachable = placement_reachable or blocked.has_point(next)
			if blocked.has_point(next) or seen.has(next) or not home.has_point(next) or not can_move(here, next, vacated):
				continue
			seen[next] = true
			queue.append(next)
		if required.is_empty() and pending.is_empty() and bench_reachable and placement_reachable:
			return true
	return false

func place_chest(cell: Vector2i, standing: Vector2i, inventory: RefCounted, facing := 0) -> bool:
	if facing < 0 or facing > 3:
		return false
	if inventory.selected_id() != Chest.ITEM or not can_place_chest(cell, standing):
		return false
	var chest := Chest.new(_next_chest_id, cell, _chest_slots, inventory.store.limit, inventory.store.item_limits, facing)
	_next_chest_id += 1
	chests[cell] = chest
	if not inventory.consume(Chest.ITEM):
		chests.erase(cell)
		return false
	chests_changed.emit()
	structure_placed.emit()
	return true

func removal_error(cell: Vector2i, inventory: RefCounted) -> String:
	return structure_removal_error(Chest.ITEM, cell, inventory, true, false)

func remove_chest(cell: Vector2i, inventory: RefCounted) -> bool:
	return remove_structure(Chest.ITEM, cell, inventory, true, false)

func structure_kind_at(cell: Vector2i) -> String:
	if bench_bounds.has_point(cell_center(cell)):
		return BENCH_ITEM
	if chests.has(cell):
		return Chest.ITEM
	if bundles.has(cell):
		return BUNDLE_ITEM
	if blocks.has(cell):
		return BLOCK_ITEM
	if boundary.posts.has(cell):
		return FENCE_ITEM
	return ""

func _has_structure(id: String, source: Vector2i) -> bool:
	if id == SPRINKLER_ITEM:
		return sprinklers.has(source)
	return not id.is_empty() and structure_kind_at(source) == id

func structure_move_area(id: String, source: Vector2i, target: Vector2i, rotation: int) -> Rect2i:
	if id == SPRINKLER_ITEM:
		return sprinkler_area(target)
	if id == BENCH_ITEM:
		var original := Rect2i(Vector2i(bench_bounds.position / tile_size), Vector2i(bench_bounds.size / tile_size))
		# 잡은 칸을 축으로 삼으면 한 칸만 밀거나 원래 자리에서 돌릴 수 있다.
		var pivot := source - original.position
		var footprint := original.size
		for turn in posmod(rotation - bench_facing, 4):
			pivot = Vector2i(footprint.y - 1 - pivot.y, pivot.x)
			footprint = Vector2i(footprint.y, footprint.x)
		return Rect2i(target - pivot, footprint)
	return Rect2i(target, Vector2i.ONE)

func structure_move_error(id: String, source: Vector2i, target: Vector2i, standing: Vector2i, rotation: int, inventory: RefCounted) -> String:
	if not _has_structure(id, source):
		return tr("설치물을 선택하세요.")
	var shape: Resource = inventory.catalog[id].placement
	if rotation < 0 or rotation > 3 or (rotation != 0 and not shape.rotatable):
		return tr("회전할 수 없습니다.")
	match id:
		SPRINKLER_ITEM: return sprinkler_placement_error(target, standing, inventory, source)
		FENCE_ITEM: return fence_placement_error(standing, target, source)
	var vacated := Rect2i(source, Vector2i.ONE)
	if id == BENCH_ITEM:
		vacated = Rect2i(Vector2i(bench_bounds.position / tile_size), Vector2i(bench_bounds.size / tile_size))
	var area := structure_move_area(id, source, target, rotation)
	return _shape_placement_error(shape, target, standing, rotation, vacated, area)

func move_structure(id: String, source: Vector2i, target: Vector2i, standing: Vector2i, rotation: int, inventory: RefCounted) -> bool:
	if not structure_move_error(id, source, target, standing, rotation, inventory).is_empty():
		return false
	match id:
		BENCH_ITEM:
			var area := structure_move_area(id, source, target, rotation)
			bench_bounds = Rect2(Vector2(area.position) * tile_size, Vector2(area.size) * tile_size)
			bench_facing = rotation
			workbench_changed.emit()
		Chest.ITEM:
			var chest := chests[source]
			chests.erase(source)
			chest.cell = target
			chest.facing = rotation
			chests[target] = chest
			chests_changed.emit()
		BUNDLE_ITEM:
			bundles.erase(source)
			bundles[target] = true
			chests_changed.emit()
		BLOCK_ITEM:
			blocks.erase(source)
			blocks[target] = true
			chests_changed.emit()
		FENCE_ITEM:
			boundary.posts.erase(source)
			boundary.posts[target] = true
			_update_boundary()
		SPRINKLER_ITEM:
			sprinklers.erase(source)
			sprinklers[target] = true
			sprinklers_changed.emit()
			for offset: Vector2i in SPRINKLER_CELLS:
				water(target + offset)
	return true

func structure_removal_error(id: String, cell: Vector2i, inventory: RefCounted, keep: bool, bag_only := true) -> String:
	if not _has_structure(id, cell):
		return tr("상자가 없습니다.") if id == Chest.ITEM else tr("설치물을 선택하세요.")
	if id == BENCH_ITEM and not keep:
		return tr("목조 제작대는 폐기할 수 없어요.")
	if id == Chest.ITEM:
		for stack in chests[cell].store.slots:
			if not stack.is_empty():
				return tr("상자를 먼저 비워 주세요.")
	if keep and inventory.available(id, bag_only) < 1:
		return tr("인벤토리 공간이 부족해요.")
	return ""

func remove_structure(id: String, cell: Vector2i, inventory: RefCounted, keep: bool, bag_only := true) -> bool:
	if not structure_removal_error(id, cell, inventory, keep, bag_only).is_empty():
		return false
	match id:
		BENCH_ITEM:
			bench_bounds = Rect2()
			bench_facing = BenchFacing.SOUTH
		Chest.ITEM: chests.erase(cell)
		BUNDLE_ITEM: bundles.erase(cell)
		BLOCK_ITEM: blocks.erase(cell)
		FENCE_ITEM: boundary.posts.erase(cell)
		SPRINKLER_ITEM: sprinklers.erase(cell)
	if keep:
		if bag_only:
			inventory.put_in_bag(id)
		else:
			inventory.add_item(id)
	match id:
		BENCH_ITEM: workbench_changed.emit()
		Chest.ITEM, BUNDLE_ITEM, BLOCK_ITEM: chests_changed.emit()
		FENCE_ITEM: _update_boundary()
		SPRINKLER_ITEM: sprinklers_changed.emit()
	return true

func can_move(from_cell: Vector2i, to_cell: Vector2i, vacated := Rect2i()) -> bool:
	if not contains(from_cell) or not contains(to_cell):
		return false
	var difference := to_cell - from_cell
	if absi(difference.x) + absi(difference.y) != 1:
		return false
	return walk_to(cell_center(from_cell), cell_center(to_cell), vacated).is_equal_approx(cell_center(to_cell))

func crosses_fence(start: Vector2, end: Vector2) -> bool:
	for segment in _fence_walls_in(Rect2(start, Vector2.ZERO).expand(end)):
		if Geometry2D.segment_intersects_segment(start, end, segment[0], segment[1]) != null:
			return true
	return false

class WalkContact:
	var fraction := 1.0
	var tangent := Vector2.ZERO

	# 선분이 볼록한 충돌 영역 안에 있는 시간 구간을 구한다. 꼭짓점만 스치는 것은 통행이다.
	func sweep(start: Vector2, motion: Vector2, outline: PackedVector2Array) -> void:
		if outline.is_empty():
			return
		var enter := -INF
		var leave := INF
		var entry_edge := Vector2.ZERO
		var closest := INF
		var escape_edge := Vector2.ZERO
		for i in range(1, outline.size()):
			var edge := outline[i - 1].direction_to(outline[i])
			var inside := edge.cross(start - outline[i - 1])
			var speed := edge.cross(motion)
			if inside < closest or (inside == closest and speed < escape_edge.cross(motion)):
				closest = inside
				escape_edge = edge
			if is_zero_approx(speed):
				if inside <= 0.0:
					return
				continue
			var time := -inside / speed
			if speed < 0.0:
				leave = minf(leave, time)
			elif time > enter:
				enter = time
				entry_edge = edge
			if enter >= leave:
				return
		# 이동 끝이 경계에 닿기만 하면 문턱까지 정확히 걸을 수 있다.
		if leave <= 0.0 or enter >= 1.0 or enter > fraction:
			return
		# 예전 저장 또는 방금 설치된 물체와 발이 겹쳐도 가장 가까운 바깥쪽으로 나갈 수 있다.
		if enter < 0.0:
			if escape_edge.cross(motion) <= 0.0:
				return
			entry_edge = escape_edge
		fraction = maxf(enter, 0.0)
		tangent = entry_edge

func overlaps_actor(foot: Vector2, other_feet: PackedVector2Array) -> bool:
	for other in other_feet:
		# 맞닿기만 한 주민은 설치 모드를 닫을 때 자리를 비킬 필요가 없다.
		var inside := true
		for i in range(1, _actor_outline.size()):
			var a := _actor_outline[i - 1]
			if (_actor_outline[i] - a).cross(foot - other - a) <= 0.0:
				inside = false
				break
		if inside:
			return true
	return false

func walk_to(start: Vector2, destination: Vector2, vacated := Rect2i(), other_feet := PackedVector2Array()) -> Vector2:
	if start == destination:
		return start
	var margin := Vector2.ONE * tile_size * 0.5
	var end := destination.clamp(margin, Vector2(size) * tile_size - margin)
	if end == start:
		return start
	var stop := _walk_step(start, end, vacated, other_feet)
	if stop.tangent == Vector2.ZERO:
		return end
	var at := _before_contact(start, end, stop.fraction)
	var slide_end := (at + (end - at).project(stop.tangent)).clamp(margin, Vector2(size) * tile_size - margin)
	if at.is_equal_approx(slide_end):
		return at
	var second := _walk_step(at, slide_end, vacated, other_feet)
	return slide_end if second.tangent == Vector2.ZERO else _before_contact(at, slide_end, second.fraction)

func _before_contact(start: Vector2, end: Vector2, fraction: float) -> Vector2:
	var travel := start.distance_to(end) * fraction
	return start.move_toward(end, maxf(0.0, travel - tile_size / 32.0))

func _walk_step(start: Vector2, end: Vector2, vacated: Rect2i, other_feet: PackedVector2Array) -> WalkContact:
	var contact := WalkContact.new()
	var motion := end - start
	for foot in other_feet:
		contact.sweep(start - foot, motion, _actor_outline)
	var path := Rect2(start, Vector2.ZERO).expand(end)
	var walls := _fence_walls_in(path, vacated)
	var near := path.grow(5.0 * tile_size / 32.0)
	if cabin_base.has_area() and near.intersects(cabin_base, true):
		contact.sweep(start, motion, _cabin_outline)
	if near.intersects(headman_base, true):
		contact.sweep(start, motion, _house_outline)
	if near.intersects(shop_bounds, true):
		for outline in _shop_outlines:
			contact.sweep(start, motion, outline)
	if not vacated.has_point(cell_at(bench_bounds.position)):
		contact.sweep(start, motion, _bench_outline)
	var first := cell_at(start.min(end)) - Vector2i.ONE
	var last := cell_at(start.max(end)) + Vector2i.ONE
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			if has_storage_at(cell) and not vacated.has_point(cell):
				var box := Rect2(Vector2(cell) * tile_size, Vector2.ONE * tile_size)
				_add_structure_walls(box, walls)
			if _trunk_walls.has(cell):
				contact.sweep(start, motion, _trunk_walls[cell])
	for segment in walls:
		var hit = Geometry2D.segment_intersects_segment(start, end, segment[0], segment[1])
		if hit != null:
			var fraction := start.distance_to(hit) / motion.length()
			if fraction <= contact.fraction:
				contact.fraction = fraction
				contact.tangent = segment[0].direction_to(segment[1])
	return contact
