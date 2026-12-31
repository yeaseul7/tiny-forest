extends "res://features/cooking/hearth.gd"

const Chest = preload("res://features/storage/wooden_chest.gd")
var chests: Dictionary[Vector2i, Chest] = {}
const BUNDLE_ITEM := "twig_bundle"
const SPRINKLER_ITEM := "sprinkler"
# 네 칸이 공유하는 꼭짓점. 월드 위치는 vertex * tile_size다.
const SPRINKLER_CELLS := [Vector2i(-1, -1), Vector2i.UP, Vector2i.LEFT, Vector2i.ZERO]
var sprinklers: Dictionary[Vector2i, bool] = {}
signal sprinklers_changed
signal plot_sprayed(center: Vector2i)
const PLOT_ITEMS := ["bamboo_stake", "grape_trellis", "bird_net", "advanced_sprinkler"]
const SUPPORTS := {"kidney_bean": "bamboo_stake", "grape": "grape_trellis"}
var plot_items: Dictionary[Vector2i, String] = {}
var bundles: Dictionary[Vector2i, bool] = {}
# 장작 받침대는 상자처럼 한 칸을 차지하고, 도끼를 든 채 옆에서 목재를 장작으로 쪼갠다.
const BLOCK_ITEM := "chopping_block"
const SPLIT_YIELD := 4
var blocks: Dictionary[Vector2i, bool] = {}
var _next_chest_id := 1
var common_field := preload("res://features/festivals/common_field.gd").new()
var field_life := preload("res://features/progression/life_field.gd").new()
var _chest_slots: int
var _stack_limit: int
var _item_stack_limits: Dictionary = {}

signal tile_updated(cell: Vector2i)
# 화면은 칸마다 갱신하되 작업 대상은 한 번에 바뀐 모든 칸을 반영한 뒤 다시 찾는다.
signal tiles_changed
signal forage_gathered(cell: Vector2i, item: Resource)
var forage: Dictionary[Vector2i, Resource] = {}
var picked_bush_cells: Dictionary[Vector2i, bool] = {}

signal tree_collisions_changed
signal tree_felled(cell: Vector2i, direction: float)
signal stumps_changed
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
## 손도끼로 벤 자리에 남은 그루터기의 발 기준점. 벌목용 도끼로 캐낼 때까지 밑동을 막는다.
var stumps: Dictionary[Vector2i, Vector2] = {}
var regrown_trees: Dictionary[Vector2i, int] = {}
var cleared_meadow: Dictionary[Vector2i, bool] = {}
var wild_weeds: Dictionary[Vector2i, bool] = {}
var yard_props: Dictionary[Vector2i, String] = {}
var village_bench_cell := Vector2i(-1, -1)
var pending_tree_regrowth: Dictionary[Vector2i, float] = {}
var size: Vector2i
var tile_size: int
var bed_rect: Rect2i
const Boundary := preload("res://features/farm/farm_boundary.gd")
const FENCE_ITEM := "wooden_fence"
signal boundary_changed
var boundary: Boundary
var _post_walls: Dictionary[Vector2i, Array] = {}
# 새 마을의 지형 좌표는 시작 밭 중심을 원점으로 하는 타일 단위다.
const COMMON_OFFSET := Vector2(4.5, 3.25)
var farm_meadow := Rect2i()
var cabin_scale: float:
	get: return house.ART_SCALE if house.finished else (1.125 if farm_meadow.has_area() else 1.0)
var woody_house_scale: float:
	get: return layout.woody_exterior_scale if farm_meadow.has_area() else 1.0
var shop_scale: float:
	get:
		if farm_meadow.has_area(): return 0.8
		return 2.0 / 3.0 if uses_village_square() else 1.0
var headman_house_scale: float:
	get:
		if farm_meadow.has_area(): return 4.0 / 3.0
		return 1.5 if uses_village_square() else 1.0
var shop_bounds := Rect2()
var _shop_base := Rect2()
# 상점 PNG의 논리 픽셀 기준 본채, 왼쪽 덤불, 오른쪽 상품 진열대와 통, 화분 밑면.
# 각 부분을 따로 두어 가운데 나무 계단에는 걸어 올라갈 수 있다.
const SHOP_FOOTPRINTS := [
	[Vector2(26, 37), Vector2(73, 14), Vector2(81, 14), Vector2(125, 37), Vector2(125, 113), Vector2(26, 113)],
	[Vector2(2, 113), Vector2(9, 103), Vector2(24, 104), Vector2(28, 115), Vector2(25, 124), Vector2(4, 124)],
	[Vector2(71, 108), Vector2(122, 105), Vector2(125, 115), Vector2(122, 125), Vector2(72, 125)],
	[Vector2(126, 104), Vector2(142, 104), Vector2(139, 118), Vector2(129, 118)]]
var village_hall := preload("res://features/farm/village_hall.gd").new()
var _shop_outlines: Array[PackedVector2Array] = []
var village_paths := preload("res://features/farm/village_paths.gd").new()
const CABIN_COLORS := ["red", "yellow", "green", "blue"]
var cabin_color: String = CABIN_COLORS.pick_random()
const CABIN_ID := "starter_cabin"
const CABIN_SIZE := Vector2i(2, 2)
var house := preload("res://features/cabin/home_build.gd").new()
var cabin_size: Vector2i:
	get: return house.SIZE if house.started() else CABIN_SIZE
var cabin_anchor: Vector2i:
	get: return cabin_lot.position + Vector2i(cabin_size.x / 2, cabin_size.y)
signal cabin_moved
var cabin_lot := Rect2i()
# 플레이어가 편집기로 집을 옮겼는지. 옮기기 전 저장은 모두 자동 배치였으므로 새 기본 위치로 다시 앉힌다.
var cabin_relocated := false
# 각 외관 원화의 문턱 중심을 집터 아래 변 기준으로 환산한다.
var cabin_door: Vector2:
	get: return Vector2(cabin_anchor) * tile_size + Vector2(13 if house.finished else 8, -1) * (tile_size / 32.0 * cabin_scale)
var cabin_base := Rect2()
var _cabin_outline := PackedVector2Array()

var couple_home := preload("res://features/farm/couple_home.gd").new()
var grandmother_home := preload("res://features/farm/grandmother_home.gd").new()
var woody_lot := Rect2i()
var woody_door := Vector2.ZERO
var workshop_foot := Vector2.ZERO
var woody_building := false
var woody_foot: Vector2:
	get: return Vector2(cabin_anchor) * tile_size + Vector2(-1.4, 0.25) * tile_size if woody_building else workshop_foot
## 비 오는 날 우디가 집 안에 있으면 문 앞의 몸 충돌을 빼고 농부가 지나갈 수 있다.
var woody_indoors := false
var woody_base := Rect2()
var _woody_outline := PackedVector2Array()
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
# 24×16 마을에서 공터 사이의 작은 군락과 홀로 선 나무의 발 위치.
const VILLAGE_TREE_FEET := [Vector2i(50, 111), Vector2i(156, 109), Vector2i(87, 212),
	Vector2i(318, 121), Vector2i(665, 113), Vector2i(719, 227),
	Vector2i(62, 354), Vector2i(224, 179), Vector2i(82, 468)]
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
var _grove_trees: Dictionary[Vector2i, int] = {}
var _trunk_walls: Dictionary[Vector2i, PackedVector2Array] = {}
var _tilled_cells: Dictionary[Vector2i, bool] = {}
var _watered_cells: Dictionary[Vector2i, bool] = {}
# 오늘 날씨가 농지를 적시는지. 날짜로 정해지므로 저장하지 않는다.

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
	_item_stack_limits["master_axe"] = 1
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
	common_field.enabled = tile_size == 32 and Rect2i(Vector2i.ZERO, size).encloses(common_field.SITE) and not home.intersects(common_field.SITE)
	boundary = Boundary.new(bed_rect, home, uses_east_lane())
	_update_boundary()
	world_seed = seed_value
	woodland_noise.seed = seed_value
	woodland_noise.frequency = layout.grove_frequency
	woodland_noise.fractal_octaves = 2
	var south := home.end.y - 1 - bed_rect.end.y
	trail_exit_x = bed_rect.get_center().x - mini(3, (south + 1) / 2) + (0.5 if south == 0 else 1.0)
	if layout.generation >= 4 and uses_village_square():
		farm_meadow = Rect2i(center + Vector2i(-10, 0), Vector2i(9, 7))
		trail_exit_x = bed_rect.end.x + layout.lane_clearance if layout.generation >= 5 else center.x + 4.5
	var pixel := cell_size / 32.0
	var world := Rect2(Vector2(home.position) * cell_size, Vector2(home.size) * cell_size)
	var shop_pixel := pixel * shop_scale
	var site := Rect2(Vector2(world.position.x + 26 * pixel, world.end.y - 166 * pixel), Vector2(144, 130) * shop_pixel)
	site.position.x -= mini(layout.shop_west_tiles, home.position.x) * cell_size
	if uses_village_square():
		site.position = cell_center(center + layout.shop_door_offset) - Vector2(50, 127) * shop_pixel
	var world_bounds := Rect2(Vector2.ZERO, Vector2(size) * tile_size)
	var fence_clearance := cell_size * 0.5 if uses_east_lane() else float(cell_size)
	if world_bounds.encloses(site.grow(12 * pixel)) and not site.grow(fence_clearance).intersects(fence_rect()):
		shop_bounds = site
		shop_door = site.position + Vector2(50, 127) * shop_pixel
		_shop_base = Rect2(site.position + Vector2(24, 78) * shop_pixel, Vector2(110, 35) * shop_pixel)
		for part: Array in SHOP_FOOTPRINTS:
			var outline := PackedVector2Array()
			for point: Vector2 in part:
				outline.append(site.position + point * shop_pixel)
			_shop_outlines.append(_walking_outline(outline))
	set_home_trees_loaded(true)
	_site_headman_house(bed_rect.get_center() + layout.headman_house_offset)

	_site_starter_cabin(bed_rect.get_center() + layout.starter_cabin_offset, {})
	_site_woody_house(bed_rect.get_center() + layout.woody_house_offset, {})
	_set_village_details({})
	village_paths.connect_cabin(self)
	couple_home.configure(self, {}, center + layout.couple_home_offset)
	village_paths.connect_couple(self, {})
	village_hall.configure(self)
	village_paths.connect_hall(self, {})
	grandmother_home.configure(self)
	_place_village_groves()

func uses_east_lane() -> bool:
	return layout.generation >= 5 and uses_village_square()

func uses_curved_lane() -> bool:
	return layout.generation >= 7 and uses_east_lane()

func uses_village_square() -> bool:
	return layout.generation >= 3 and home.size.x >= 24 and home.size.y >= 16

# 저장된 집터는 이전 규칙(밭·울타리·시설과 겹치지 않음)만 맞으면 그대로 둔다.
# 새 게임과 자리를 잃은 집은 이동 범위 안에서 preferred와 가장 가까운 자리를 고른다.
func _site_starter_cabin(preferred: Vector2i, occupied: Dictionary, keep_saved := false) -> void:
	_set_cabin_origin(Vector2i.ZERO, false)
	if keep_saved and cabin_site_error(preferred, occupied, true).is_empty():
		_set_cabin_origin(preferred)
		return
	var best := INF
	var bounds := cabin_range()
	var found := false
	var choice := Vector2i.ZERO
	for y in range(bounds.position.y, bounds.end.y - cabin_size.y):
		for x in range(bounds.position.x, bounds.end.x - cabin_size.x + 1):
			var origin := Vector2i(x, y)
			var distance := float(origin.distance_squared_to(preferred))
			if distance >= best or not cabin_site_error(origin, occupied).is_empty():
				continue
			best = distance
			choice = origin
			found = true
	if found:
		_set_cabin_origin(choice)

func _set_cabin_origin(origin: Vector2i, present := true) -> void:
	cabin_lot = Rect2i(origin, cabin_size) if present else Rect2i()
	cabin_base = Rect2()
	_cabin_outline.clear()
	if present:
		var foot := Vector2(cabin_anchor) * tile_size
		var pixel := tile_size / 32.0 * cabin_scale
		cabin_base = Rect2(foot + Vector2(-28, -39) * pixel, Vector2(56, 39) * pixel)
		if house.started():
			cabin_base = Rect2(foot + Vector2(-56, -45) * tile_size / 32.0, Vector2(112, 45) * tile_size / 32.0)
		_cabin_outline = _rect_walking_outline(cabin_base)

## 집을 둘 수 있는 영역. 처음 3×3 밭(bed_rect)에서 가로·세로로 layout.cabin_move_margin칸까지다.
func cabin_range() -> Rect2i:
	var margin: Vector2i = layout.cabin_move_margin
	return bed_rect.grow_individual(margin.x, margin.y, margin.x, margin.y).intersection(home)

func cabin_front(origin: Vector2i) -> Rect2i:
	return Rect2i(origin + Vector2i(cabin_size.x / 2 - 1, cabin_size.y), Vector2i(2, 1))

## legacy는 이전 저장의 집터 검사다. 이동 범위와 문 앞 여유는 보지 않는다.
func cabin_site_error(origin: Vector2i, occupied := {}, legacy := false, building := false) -> String:
	var lot := Rect2i(origin, house.SIZE if building else cabin_size)
	var front := cabin_front(cabin_lot.position if building else origin)
	if lot.merge(front).intersects(couple_home.lot):
		return tr("시설과 겹칩니다.")
	if not legacy and not building and not cabin_range().encloses(lot.merge(front)):
		return tr("집은 밭에서 가로 %d칸, 세로 %d칸 안에만 둘 수 있어요.") % [layout.cabin_move_margin.x, layout.cabin_move_margin.y]
	if not home.encloses(lot):
		return tr("농장 구역 밖입니다.")
	# 밭 둘레에는 기본 울타리가 없다. 실제 설치한 기둥은 아래 footprint_obstacle_reason이 막는다.
	for y in range(lot.position.y, lot.end.y):
		for x in range(lot.position.x, lot.end.x):
			if is_farmland(Vector2i(x, y)) and (not building or bed_rect.has_point(Vector2i(x, y))):
				return tr("농지와 겹칩니다.")
	if lot.intersects(headman_lot):
		return tr("이장님 댁과 출입구는 비워 두세요.")
	var bounds := Rect2(Vector2(lot.position) * tile_size, Vector2(lot.size) * tile_size)
	if woody_lot.has_area():
		var site := lot.merge(front)
		var woody_site := woody_lot.merge(Rect2i(cell_at(woody_foot), Vector2i.ONE))
		if site.intersects(woody_site) or bounds.intersects(woody_base):
			return tr("우디 집과 출입구는 비워 두세요.")
	if bounds.intersects(shop_bounds):
		return tr("상점 건물과 겹칩니다.")
	if bounds.intersects(bench_bounds):
		return tr("제작대와 겹칩니다.")
	for y in range(lot.position.y, lot.end.y):
		for x in range(lot.position.x, lot.end.x):
			var cell := Vector2i(x, y)
			if occupied.has(cell) or sprinklers.has(cell) or sprinklers.has(cell + Vector2i.ONE):
				return tr("시설과 겹칩니다.")
			if tree_feet.has(cell) or regrown_trees.has(cell):
				return tr("나무줄기와 겹칩니다.")
			if (surface_at(cell) != Surface.GRASS and not (building and is_farmland(cell))) or village_paths.has_resident_path(cell) or is_headman_site(cell):
				return tr("길 위에는 집을 지을 수 없어요.")
	var blocked := footprint_obstacle_reason(lot, cabin_lot)
	if not blocked.is_empty():
		return blocked
	if legacy:
		return ""
	var door_bounds := Rect2(Vector2(front.position) * tile_size, Vector2(front.size) * tile_size)
	if door_bounds.intersects(bench_bounds) or door_bounds.intersects(_shop_base) or front.intersects(headman_lot):
		return tr("집 문 앞은 비워 두세요.")
	for x in range(front.position.x, front.end.x):
		var cell := Vector2i(x, front.position.y)
		if is_farmland(cell) or occupied.has(cell) or tree_feet.has(cell) or regrown_trees.has(cell) or not footprint_obstacle_reason(Rect2i(cell, Vector2i.ONE), cabin_lot).is_empty():
			return tr("집 문 앞은 비워 두세요.")
	return ""

## source는 집터 안에서 잡은 칸, target은 그 칸을 옮길 자리다.
func cabin_move_error(source: Vector2i, target: Vector2i, standing: Vector2i) -> String:
	if house.started() and not house.finished:
		return tr("공사 중에는 옮길 수 없어요.")
	if not cabin_lot.has_area() or not cabin_lot.has_point(source):
		return tr("설치물을 선택하세요.")
	if not contains(standing):
		return tr("지도 경계를 벗어납니다.")
	var origin := target - (source - cabin_lot.position)
	var lot := Rect2i(origin, cabin_size)
	if lot.has_point(standing):
		return tr("캐릭터가 서 있는 칸은 비워 두세요.")
	var reason := cabin_site_error(origin)
	if not reason.is_empty():
		return reason
	var front := cabin_front(origin)
	if not _keeps_access(lot, standing, cabin_lot, [front.position, front.position + Vector2i.RIGHT]):
		return tr("설치하면 통로가 막힙니다.")
	return ""

func is_headman_site(cell: Vector2i) -> bool:
	return headman_lot.has_area() and (headman_lot.has_point(cell) or cell == cell_at(headman_door) + Vector2i.DOWN)

# 예전 저장에서 이 자리를 이미 사용한다면 밭 동쪽의 가장 가까운 빈자리로 옮긴다.
func _site_headman_house(preferred: Vector2i, occupied := {}, saved_route := PackedVector2Array()) -> void:
	headman_lot = Rect2i()
	headman_base = Rect2()
	_house_outline.clear()
	headman_door = Vector2.ZERO
	var pixel := tile_size / 32.0
	var house_pixel := pixel * headman_house_scale
	var base_offset := Vector2(42, 48) * house_pixel
	# 장화의 앞쪽 여유 0.5px를 문턱에 맞춘다.
	var base_size := Vector2(84 * house_pixel, base_offset.y - 0.5 * pixel)
	var best_distance := INF
	for y in range(home.position.y + 2, home.end.y - 1):
		for x in range(bed_rect.end.x + 2, home.end.x - 1):
			var door := Vector2i(x, y)
			var distance := float(door.distance_squared_to(preferred))
			if distance >= best_distance:
				continue
			var base := Rect2(cell_center(door) - base_offset, base_size)
			var top_left := cell_at(base.position)
			var lot := Rect2i(top_left, cell_at(base.end - Vector2.ONE * 0.001) - top_left + Vector2i.ONE)
			if not home.encloses(lot):
				continue
			var approach := door + Vector2i.DOWN
			if not is_clear_village_site(lot, occupied, base) or not is_clear_village_site(Rect2i(approach, Vector2i.ONE), occupied):
				continue
			best_distance = distance
			headman_lot = lot
			headman_base = base
			headman_door = cell_center(door)
	if headman_lot.has_area():
		_house_outline = _rect_walking_outline(headman_base)
	village_paths.configure(self, occupied, saved_route)

func is_woody_site(cell: Vector2i) -> bool:
	return woody_lot.has_area() and (woody_lot.has_point(cell) or cell == cell_at(workshop_foot) or cell == cell_at(woody_door) + Vector2i.DOWN)

# 기존 집과 밭을 먼저 복원한 다음 문 앞까지 길을 낼 수 있는 가장 가까운 터를 고른다.
func _site_woody_house(preferred: Vector2i, occupied: Dictionary, saved_route := PackedVector2Array(), keep_saved := false) -> void:
	if village_paths.main.is_empty():
		return
	var blocked := occupied.duplicate()
	if cabin_lot.has_area():
		var cabin_area := cabin_lot.merge(cabin_front(cabin_lot.position))
		for y in range(cabin_area.position.y, cabin_area.end.y):
			for x in range(cabin_area.position.x, cabin_area.end.x):
				blocked[Vector2i(x, y)] = true
	var candidates: Array[Vector2i] = []
	for y in range(home.position.y + 2, mini(bed_rect.position.y, home.end.y - 1)):
		for x in range(home.position.x + 1, home.end.x - 1):
			candidates.append(Vector2i(x, y))
	candidates.sort_custom(func(a: Vector2i, b: Vector2i): return a.distance_squared_to(preferred) < b.distance_squared_to(preferred))
	if keep_saved and home.encloses(Rect2i(preferred - Vector2i.ONE, Vector2i(3, 3))):
		candidates.erase(preferred)
		candidates.push_front(preferred)
	for cell in candidates:
		var lot := Rect2i(cell - Vector2i.ONE, Vector2i(3, 2))
		var porch := cell + Vector2i.DOWN
		var foot_cell := porch + Vector2i.RIGHT
		if headman_lot.has_point(foot_cell):
			foot_cell = porch + Vector2i.LEFT
		var yard := Rect2i(porch.min(foot_cell), Vector2i(2, 1))
		if not is_clear_village_site(lot, blocked) or not is_clear_village_site(yard, blocked):
			continue
		var site := lot.merge(yard)
		if lot.intersects(headman_lot) or yard.intersects(headman_lot) or site.intersects(bed_rect.grow(1)):
			continue
		var overlaps_lane := false
		for lane_cell: Vector2i in village_paths.headman_cells:
			if site.has_point(lane_cell):
				overlaps_lane = true
				break
		if overlaps_lane:
			continue
		var door := cell_center(cell)
		var route := saved_route
		if route.has(cell_center(foot_cell)) or not village_paths.matches_road(self, route, door):
			var obstacles := blocked.duplicate()
			obstacles[foot_cell] = true
			route = village_paths.route_to(self, obstacles, door, lot)
		if route.is_empty():
			continue
		woody_lot = lot
		woody_door = door
		workshop_foot = cell_center(foot_cell)
		var pixel := tile_size / 32.0 * woody_house_scale
		woody_base = Rect2(door - Vector2(44, 45) * pixel, Vector2(88 * pixel, 45 * pixel - 0.5 * tile_size / 32.0))
		_woody_outline = _rect_walking_outline(woody_base)
		village_paths.set_woody_route(self, route)
		for tree_cell: Vector2i in tree_feet.keys():
			var tree_foot: Vector2 = tree_feet[tree_cell]
			if home.has_point(tree_cell) and _hides_woody(tree_foot, Rect2(tree_foot - Vector2(48, 102) * pixel, Vector2(96, 112) * pixel)):
				unload_tree(tree_cell)
		return

func _set_village_details(occupied: Dictionary, player_cell := Vector2i(-1, -1)) -> void:
	yard_props.clear()
	village_bench_cell = Vector2i(-1, -1)
	wild_weeds.clear()
	if layout.generation < 2 or home.size.x < 24 or home.size.y < 16:
		return
	if headman_lot.has_area():
		var door := cell_at(headman_door)
		var side := Vector2i(1, 1) if uses_village_square() else Vector2i(2, 0)
		_add_yard_prop(door + side, "bench", occupied)
		_add_yard_prop(door + side + Vector2i.DOWN, "flowers", occupied)

	if woody_lot.has_area():
		var door := cell_at(woody_door)
		var work_side := 2 if layout.generation >= 8 else -2
		_add_yard_prop(door + Vector2i(work_side, 0), "timber", occupied)
		_add_yard_prop(door + Vector2i(work_side, 1), "block", occupied)
		if farm_meadow.has_area():
			var tool_site := Vector2i(3, -1) if layout.generation >= 8 else Vector2i(-3, 1)
			_add_yard_prop(door + tool_site, "sawbench", occupied)
	if uses_village_square():
		var center: Vector2 = village_paths.square_center(self)
		if center.is_finite():
			var square := cell_at(center)
			for offset in [Vector2i(2, 0), Vector2i(2, 1), Vector2i(-2, 0), Vector2i(1, 2), Vector2i(-2, 1)]:
				var cell: Vector2i = square + offset
				if cell != player_cell and not yard_props.has(cell) and _free_yard_cell(cell, occupied) \
						and not yard_props.has(cell + Vector2i.DOWN) and _free_yard_cell(cell + Vector2i.DOWN, occupied):
					village_bench_cell = cell
					yard_props[cell] = "bench"
					break
	for offset: Vector2i in [Vector2i(-2, -4), Vector2i(-3, -3), Vector2i(-5, 2), Vector2i(1, -5)]:
		var cell := bed_rect.get_center() + offset
		if not cleared_meadow.has(cell) and _free_yard_cell(cell, occupied):
			wild_weeds[cell] = true

func _free_yard_cell(cell: Vector2i, occupied: Dictionary) -> bool:
	return home.has_point(cell) and surface_at(cell) == Surface.GRASS and not village_paths.has_resident_path(cell) and not is_headman_site(cell) and not is_woody_site(cell) and not cabin_lot.has_point(cell) and not cabin_front(cabin_lot.position).has_point(cell) and is_clear_village_site(Rect2i(cell, Vector2i.ONE), occupied)

func _add_yard_prop(cell: Vector2i, kind: String, occupied: Dictionary) -> void:
	if _free_yard_cell(cell, occupied):
		yard_props[cell] = kind

func yard_prop_foot(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.72)) * tile_size

func is_clear_village_site(area: Rect2i, occupied: Dictionary, building_base := Rect2()) -> bool:
	var bounds := Rect2(Vector2(area.position) * tile_size, Vector2(area.size) * tile_size)
	var overlaps_shop := building_base.intersects(_shop_base) if building_base.has_area() and uses_village_square() else bounds.intersects(shop_bounds)
	if bounds.intersects(bench_bounds) or overlaps_shop:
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
	var village := layout.generation >= 2 and home.size.x >= 24 and home.size.y >= 16
	var feet: Array = VILLAGE_TREE_FEET if village else TREE_FEET
	if farm_meadow.has_area():
		feet = [Vector2i(54, 113), Vector2i(103, 310), Vector2i(64, 211),
			Vector2i(305, 108), Vector2i(683, 112), Vector2i(609, 352),
			Vector2i(615, 465), Vector2i(711, 471), Vector2i(60, 442)]
		if uses_curved_lane():
			feet[4] = Vector2i(350, 415)
	var reference_size := Vector2(768, 512) if village else Vector2(640, 384)
	for i in feet.size():
		var foot := world.position + (Vector2(feet[i]) * world.size / reference_size).round()
		var bounds := Rect2(foot - Vector2(48, 102) * pixel, Vector2(96, 112) * pixel)
		if bounds.intersects(bed) or bounds.intersects(shop_bounds) or not world.encloses(bounds):
			continue
		if _hides_woody(foot, bounds) or village_hall.canopy_covers_yard(foot, pixel):
			unload_tree(cell_at(foot))
			continue
		if loaded:
			register_tree(foot, i % 2)
		elif tree_feet.has(cell_at(foot)):
			unload_tree(cell_at(foot))
	for cell in _grove_trees:
		if loaded:
			register_tree(_grove_foot(cell), _grove_trees[cell])
		elif tree_feet.has(cell):
			unload_tree(cell)

func _place_village_groves(occupied := {}, player_cell := Vector2i(-1, -1)) -> void:
	if not uses_curved_lane():
		return
	var spacing_squared := float(layout.village_grove_spacing * tile_size) ** 2
	for entry in layout.village_groves:
		var cell := home.position + Vector2i(entry.x, entry.y)
		var foot := _grove_foot(cell)
		if grandmother_home.blocks_tree(cell) or village_hall.canopy_covers_yard(foot, tile_size / 32.0):
			continue
		if not home.has_point(cell) or cell.distance_squared_to(player_cell) <= 1 or occupied.has(cell):
			continue
		if surface_at(cell) != Surface.GRASS or bed_rect.grow(2).has_point(cell) or farm_meadow.has_point(cell):
			continue
		if has_ground_object(cell) or not footprint_obstacle_reason(Rect2i(cell, Vector2i.ONE)).is_empty() or installation_at(foot) or regrown_trees.has(cell):
			continue
		var approach_clear := true
		for path: PackedVector2Array in [village_paths.main, village_paths.gate, village_paths.shop, village_paths.cabin, village_paths.headman, village_paths.woody, village_paths.couple, village_paths.hall]:
			for i in range(1, path.size()):
				var nearest := Geometry2D.get_closest_point_to_segment(foot, path[i - 1], path[i])
				if foot.distance_squared_to(nearest) < float(tile_size * 1.25) ** 2:
					approach_clear = false
					break
		if not approach_clear or is_shop_clearing(cell) or _hides_woody(foot, Rect2(foot - Vector2(48, 102) * tile_size / 32.0, Vector2(3.0, 3.5) * tile_size)):
			continue
		if tree_feet.values().any(func(other: Vector2) -> bool: return foot.distance_squared_to(other) < spacing_squared):
			continue
		_grove_trees[cell] = entry.z
		register_tree(foot, entry.z)

func _grove_foot(cell: Vector2i) -> Vector2:
	# 나무줄기를 같은 타일 안에서 어긋나게 놓고 다시 열어도 같은 자리를 쓴다.
	var bits := hash(Vector3i(cell.x, cell.y, world_seed ^ 0x7AC5))
	var offset := Vector2(bits % 19 - 9, (bits >> 8) % 27 - 13)
	return (cell_center(cell) + offset * tile_size / 32.0).round()

func village_tree_scale(cell: Vector2i) -> float:
	return 0.84 if _grove_trees.get(cell, -1) == tree_definition.art_variant else 1.0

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

# 우디보다 앞(아래)에 선 마을 나무의 수관이 우디의 논리 24×44px 몸을 덮는지 본다.
func _hides_woody(foot: Vector2, bounds: Rect2) -> bool:
	if not woody_lot.has_area() or foot.y < woody_foot.y:
		return false
	var pixel := tile_size / 32.0
	return bounds.intersects(Rect2(woody_foot - Vector2(12, 42) * pixel, Vector2(24, 44) * pixel))

func unload_tree(cell: Vector2i) -> void:
	tree_feet.erase(cell)
	tree_variants.erase(cell)
	if not stumps.has(cell) and _trunk_walls.erase(cell):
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

func fell_tree(cell: Vector2i, player_foot: Vector2, leave_stump := false) -> bool:
	if not tree_feet.has(cell) or field_life.sites.has(cell):
		return false
	var direction := 1.0 if tree_feet[cell].x >= player_foot.x else -1.0
	felled_cells[cell] = tree_feet[cell]
	if leave_stump:
		stumps[cell] = tree_feet[cell]
	regrown_trees.erase(cell)
	pending_tree_regrowth[cell] = tree_at(cell).regrowth_seconds
	_shake_cooldowns.erase(cell)
	unload_tree(cell)
	tree_felled.emit(cell, direction)
	return true

func remove_stump(cell: Vector2i) -> bool:
	if not stumps.erase(cell):
		return false
	_trunk_walls.erase(cell)
	tree_collisions_changed.emit()
	stumps_changed.emit()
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
	if couple_home.lot.has_point(cell_at(foot)):
		return false
	for obstacle: Rect2 in [fence_rect(), _shop_base, headman_base, woody_base, cabin_base, bench_bounds]:
		if obstacle.has_area() and passage.intersects(obstacle):
			return false
	for cell: Vector2i in chests.keys() + bundles.keys() + blocks.keys() + campfires.keys():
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
	if home.has_point(cell) and item.picked_texture == null:
		cleared_meadow[cell] = true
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
	var clearing := shop_bounds
	if layout.generation == 1:
		clearing = clearing.expand(Vector2(home.position.x * tile_size, shop_door.y))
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

func _cell_obstacle_reason(cell: Vector2i, vacated := Rect2i()) -> String:
	if common_field.reserved(cell) or field_life.sites.has(cell):
		return tr("시설과 겹칩니다.")
	if wild_weeds.has(cell):
		return tr("채집물이 있습니다 · %s") % tr("잡초")
	if grandmother_home.contains(cell) or village_hall.lot.has_point(cell) or couple_home.lot.has_point(cell) or yard_props.has(cell) or is_woody_site(cell) or (cabin_lot.has_point(cell) and not vacated.has_point(cell)):
		return tr("시설과 겹칩니다.")
	if is_headman_site(cell):
		return tr("이장님 댁과 출입구는 비워 두세요.")
	if _trunk_overlaps_tile(cell):
		return tr("나무줄기와 겹칩니다.")
	# 쓰러지는 중이거나 그루터기가 남은 칸만 막는다. 벌목용 도끼로 벤 자리는 빈 풀밭이다.
	if felled_cells.has(cell) and (stumps.has(cell) or _trunk_walls.has(cell)):
		return tr("그루터기와 겹칩니다.")
	if forage.has(cell):
		return tr("채집물이 있습니다 · %s") % tr(forage[cell].display_name)
	if picked_bush_cells.has(cell):
		return tr("덤불과 겹칩니다.")
	if chests.has(cell) and not vacated.has_point(cell):
		return tr("보관 상자와 겹칩니다.")
	if bundles.has(cell) and not vacated.has_point(cell):
		return tr("나뭇가지 더미와 겹칩니다.")
	if campfires.has(cell) and not vacated.has_point(cell):
		return tr("모닥불과 겹칩니다.")
	if blocks.has(cell) and not vacated.has_point(cell):
		return tr("장작 받침대와 겹칩니다.")
	return ""

func has_ground_object(cell: Vector2i) -> bool:
	return common_field.reserved(cell) or field_life.sites.has(cell) or grandmother_home.contains(cell) or village_hall.lot.has_point(cell) or yard_props.has(cell) or wild_weeds.has(cell) or has_storage_at(cell) or boundary.posts.has(cell) or boundary.drops.has(cell)

func installation_at(foot: Vector2) -> bool:
	var cell := cell_at(foot)
	if bench_bounds.has_point(foot) or has_storage_at(cell) or boundary.posts.has(cell):
		return true
	var vertex := Vector2i((foot / tile_size).round())
	return sprinklers.has(vertex) and foot.distance_to(Vector2(vertex) * tile_size) <= tile_size * 0.25

func resident_can_stand(cell: Vector2i) -> bool:
	if cabin_lot.has_point(cell) or not contains(cell) or not planted_seed(cell).is_empty() or cell == boundary.gate_cell() or village_paths.has_resident_path(cell):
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
			var reason := _cell_obstacle_reason(Vector2i(x, y), vacated)
			if not reason.is_empty():
				return reason
	return ""

func _shape_placement_error(shape: Resource, target: Vector2i, standing: Vector2i, rotation: int, vacated := Rect2i(), area := Rect2i(), walkable := false) -> String:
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
	if not walkable and area.has_point(boundary.gate_cell()):
		return tr("밭 출입구는 비워 두세요.")
	if not walkable and layout.generation >= 8:
		for cell: Vector2i in village_paths.cabin_cells:
			if area.has_point(cell):
				return tr("설치하면 통로가 막힙니다.")
	if bounds.intersects(_shop_base) or (shop_bounds.has_area() and area.has_point(cell_at(shop_door))):
		return tr("상점 건물과 겹칩니다.")
	if bounds.intersects(bench_bounds) and not vacated.has_point(cell_at(bench_bounds.position)):
		return tr("제작대와 겹칩니다.")
	var obstacle := footprint_obstacle_reason(area, vacated)
	if not obstacle.is_empty():
		return obstacle
	if not walkable and home.intersects(area) and not _keeps_access(area, standing, vacated):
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

func reserve_home(lot: Rect2i, roof: String) -> void:
	cabin_color = roof
	cabin_relocated = true
	_set_cabin_origin(lot.position)
	for cell: Vector2i in boundary.extra.keys():
		if not lot.has_point(cell):
			continue
		boundary.extra.erase(cell)
		_tilled_cells.erase(cell)
		_watered_cells.erase(cell)
		_fertilized_cells.erase(cell)
		weed_states.erase(cell)
		remove_crop(cell)
	boundary.bounds = bed_rect
	for cell: Vector2i in boundary.extra:
		boundary.bounds = boundary.bounds.merge(Rect2i(cell, Vector2i.ONE))
	_update_boundary()
	tiles_changed.emit()
	cabin_moved.emit()

func at_workbench(foot: Vector2) -> bool:
	var nearest := foot.clamp(bench_bounds.position, bench_bounds.end)
	return bench_bounds.has_area() and foot.distance_to(nearest) <= tile_size * 0.6 and not crosses_fence(foot, nearest)

func at_shop_door(foot: Vector2) -> bool:
	var nearest := foot.clamp(_shop_base.position, _shop_base.end)
	return _shop_base.has_area() and foot.distance_to(nearest) <= tile_size * 2.0

func is_farmland(cell: Vector2i) -> bool:
	return contains(cell) and boundary.has_cell(cell)

func expansion_error(cell: Vector2i, standing: Vector2i) -> String:
	if standing.distance_squared_to(cell) != 1 or not is_farmland(standing):
		return tr("밭 안에서 바로 옆 잔디를 향하세요.")
	if boundary.posts.has(cell):
		return tr("울타리와 겹칩니다.")
	if cell == boundary.gate_cell():
		return tr("밭 출입구는 비워 두세요.")
	var cabin_access := (layout.generation == 2 or layout.generation >= 8) and village_paths.cabin_cells.has(cell)
	if not home.has_point(cell) or surface_at(cell) != Surface.GRASS or village_paths.has_resident_path(cell) or village_paths.shop_cells.has(cell) or cabin_access:
		return tr("농장 안 빈 잔디만 개간할 수 있어요.")
	var tile := Rect2(Vector2(cell) * tile_size, Vector2.ONE * tile_size)
	if bench_bounds.intersects(tile) or shop_bounds.intersects(tile):
		return tr("시설과 겹칩니다.")
	return _cell_obstacle_reason(cell)

func expand_field(cell: Vector2i, standing: Vector2i, inventory: RefCounted) -> bool:
	if inventory.selected_id() != "mattock" or not expansion_error(cell, standing).is_empty():
		return false
	boundary.add_cell(cell)
	_update_boundary()
	notify_tile_updated(cell)
	return true

func fence_placement_error(standing: Vector2i, cell: Vector2i, original := Vector2i(-1, -1)) -> String:
	if not contains(standing) or not contains(cell):
		return tr("지도 경계를 벗어납니다.")
	if not home.has_point(cell):
		return tr("농장 구역 밖입니다.")
	if standing == cell:
		return tr("캐릭터가 서 있는 칸은 비워 두세요.")
	if cell == boundary.gate_cell():
		return tr("밭 출입구는 비워 두세요.")
	if cell == _trail_exit_cell() or (layout.generation >= 8 and village_paths.cabin_cells.has(cell)):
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
	return _cell_obstacle_reason(cell)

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

func collect_fence(cell: Vector2i, inventory: RefCounted) -> bool:
	var amount := mini(boundary.drops.get(cell, 0), inventory.available(FENCE_ITEM))
	if amount <= 0:
		return false
	boundary.drops[cell] -= amount
	if boundary.drops[cell] == 0:
		boundary.drops.erase(cell)
	inventory.add_item(FENCE_ITEM, amount)
	notify_tile_updated(cell)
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
	if cabin_lot.has_area() and uses_village_square():
		village_paths.connect_cabin(self)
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

func plot_area(id: String, cell: Vector2i) -> Rect2i:
	return Rect2i(cell, Vector2i.ONE).grow(1 if id in ["bird_net", "advanced_sprinkler"] else 0)

func plot_placement_error(id: String, target: Vector2i, inventory: RefCounted, original := Vector2i(-1, -1)) -> String:
	if id not in PLOT_ITEMS or not is_farmland(target):
		return tr("밭 위에 설치하세요.")
	if plot_items.has(target) and target != original:
		return tr("이 칸에는 이미 농사 시설이 있어요.")
	return inventory.purchase_lock_reason(id)

func place_plot_item(target: Vector2i, inventory: RefCounted) -> bool:
	var id: String = inventory.selected_id()
	if not plot_placement_error(id, target, inventory).is_empty() or not inventory.consume(id):
		return false
	_set_plot_item(target, id)
	inventory.progression.record_action("place", id)
	structure_placed.emit()
	return true

func _set_plot_item(cell: Vector2i, id: String) -> void:
	# 설치·이동·회수 전후 성장 비율을 보존하여 같은 구간을 반복해서 단축하지 않는다.
	var duration := current_growth_seconds(cell)
	if id.is_empty():
		plot_items.erase(cell)
	else:
		plot_items[cell] = id
	if duration > 0 and duration != current_growth_seconds(cell):
		_growth_elapsed[cell] = _growth_elapsed[cell] / float(duration) * current_growth_seconds(cell)
	if id == "advanced_sprinkler":
		var sprayed := false
		for y in range(cell.y - 1, cell.y + 2):
			for x in range(cell.x - 1, cell.x + 2):
				if _water_tile(Vector2i(x, y)):
					sprayed = true
		if sprayed:
			plot_sprayed.emit(cell)
	elif id == "bird_net":
		var bird: Vector2i = events.active_bird()
		if bird != events.NO_CELL and plot_area(id, cell).has_point(bird):
			events.finish(self, bird)
	notify_tile_updated(cell)

func nearby_plot_item(cell: Vector2i, id: String) -> Vector2i:
	for y in range(cell.y - 1, cell.y + 2):
		for x in range(cell.x - 1, cell.x + 2):
			var center := Vector2i(x, y)
			if plot_items.get(center, "") == id:
				return center
	return Vector2i(-1, -1)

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
	inventory.progression.record_action("place", SPRINKLER_ITEM)
	sprinklers_changed.emit()
	structure_placed.emit()
	for offset: Vector2i in SPRINKLER_CELLS:
		water(vertex + offset)
	return true

# 비가 오는 동안에는 경작한 농지가 모두 젖는다. 비가 그쳐도 흙은 마르지 않는다.
func set_raining(value: bool) -> void:
	raining = value
	if raining:
		advance_campfires(0.0)
	if not raining:
		return
	var changed := false
	for cell: Vector2i in _tilled_cells.keys():
		if _water_tile(cell):
			changed = true
	if changed:
		tiles_changed.emit()

# 경작·수확으로 다시 마른 칸만 급수한다. 범위가 겹쳐도 물 주기는 한 번이다.
func _refresh_dry_tile(cell: Vector2i) -> void:
	if raining and water(cell):
		return
	var center := nearby_plot_item(cell, "advanced_sprinkler")
	if center.x >= 0 and water(cell):
		plot_sprayed.emit(center)
		return
	for offset: Vector2i in SPRINKLER_CELLS:
		var vertex := cell - offset
		if sprinklers.has(vertex) and water(cell):
			return
	notify_tile_updated(cell)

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

func notify_tile_updated(cell: Vector2i) -> void:
	tile_updated.emit(cell)
	tiles_changed.emit()

func water(cell: Vector2i) -> bool:
	if not _water_tile(cell):
		return false
	tiles_changed.emit()
	return true

func _water_tile(cell: Vector2i) -> bool:
	if not can_water(cell):
		return false
	_watered_cells[cell] = true
	tile_updated.emit(cell)
	return true

func fertilize(cell: Vector2i, item: Fertilizer = COW_MANURE) -> bool:
	if not can_fertilize(cell) or item == null or item.time_reduction_percent <= 0 or item.time_reduction_percent >= 100:
		return false
	_fertilized_cells[cell] = item
	notify_tile_updated(cell)
	return true

func first_crop_cell() -> Vector2i:
	# 여러 포기를 심었으면 수확 가능 → 성장 중 → 급수 대기 순으로 안내한다.
	var target := Vector2i(-1, -1)
	for cell in _planted_cells:
		if can_harvest(cell):
			return cell
		if target.x < 0 or is_watered(cell):
			target = cell
	return target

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
	notify_tile_updated(cell)
	return true

func harvest_count(cell: Vector2i) -> int:
	return _harvest_counts.get(cell, 0)

func current_growth_seconds(cell: Vector2i) -> int:
	var crop := planted_crop(cell)
	if crop == null:
		return 0
	if harvest_count(cell) == 0:
		return crop.growth_seconds
	if plot_items.has(cell) and SUPPORTS.get(String(crop.id), "") == plot_items[cell]:
		return roundi(crop.regrowth_seconds * 0.8)
	return crop.regrowth_seconds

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
	var offset: int = crop.stem_frame(count)
	if not is_watered(cell) and _growth_elapsed.get(cell, 0.0) <= 0.000001:
		return offset
	return offset + (2 if growth_stage(cell) == crop.Stage.MATURE else 1)

func has_weed(cell: Vector2i) -> bool:
	return wild_weeds.has(cell) or weed_states.get(cell) == WeedState.GROWING

func weed_base(cell: Vector2i, standing := Vector2i(-2, -2)) -> Vector2:
	var edge := standing - cell
	var offset := Vector2(10, 8)
	if edge.length_squared() == 1:
		# 작업자는 자기 칸에 서고 손 가까운 흙 가장자리에서 풀을 잡는다.
		offset = Vector2(edge.x * 14, 8) if edge.x else Vector2(8, edge.y * 15)
	return cell_center(cell) + offset * tile_size / 32.0

func remove_meadow_weed(cell: Vector2i) -> bool:
	if not wild_weeds.erase(cell):
		return false
	cleared_meadow[cell] = true
	notify_tile_updated(cell)
	return true

func collect_weed(cell: Vector2i, inventory: RefCounted) -> bool:
	if not has_weed(cell) or not inventory.can_store("weed", 1):
		return false
	if not inventory.add_item("weed", 1):
		return false
	if not remove_meadow_weed(cell):
		weed_states[cell] = WeedState.CLEAR
		notify_tile_updated(cell)
	inventory.progression.record_action("weed_pull", "weed")
	return true

func advance_growth(delta: float) -> void:
	if delta <= 0.0:
		return
	var changed := false
	for cell in _growth_elapsed:
		if events.recovering(cell):
			if events.grow_berry(cell, delta):
				tile_updated.emit(cell)
				changed = true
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
		if season_id == "winter":
			gain *= crop.winter_growth_multiplier
		if not crop.seasons.has(season_id) and field_life.covered(cell):
			gain *= 1.2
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
			changed = true
	if changed:
		tiles_changed.emit()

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
	if field_life.covered(cell):
		field_life.sites[cell].folded = true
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
	var stump_feet: Array = []
	for cell: Vector2i in stumps:
		stump_feet.append({"cell": [cell.x, cell.y], "foot": [stumps[cell].x, stumps[cell].y]})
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
	var fires := []
	for cell in campfires:
		var fire := [cell.x, cell.y, campfires[cell]]
		if meals.has(cell) or fuel_queues.has(cell):
			fire.append(meals[cell].snapshot() if meals.has(cell) else null)
		if fuel_queues.has(cell):
			fire.append(fuel_queues[cell].duplicate(true))
		fires.append(fire)
	var block_cells: Array = []
	for cell: Vector2i in blocks:
		block_cells.append([cell.x, cell.y])
	var facilities := []
	for cell: Vector2i in plot_items:
		facilities.append({"cell": [cell.x, cell.y], "id": plot_items[cell]})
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
			"bed": [bed_rect.position.x, bed_rect.position.y, bed_rect.size.x, bed_rect.size.y], "generation": layout.generation},
		"cleared_meadow": cleared_meadow.keys(),
		"boundary": boundary.snapshot(),
		"field_life": field_life.snapshot(),
		"cabin_color": cabin_color,
		"house": house.snapshot(),
		"cabin_origin": cabin_lot.position if cabin_lot.has_area() else null,
		"cabin_relocated": cabin_relocated,
		"headman_door": cell_at(headman_door) if headman_lot.has_area() else null,
		"headman_route": village_paths.headman_route.duplicate(),
		"woody_door": cell_at(woody_door) if woody_lot.has_area() else null,
		"couple_origin": couple_home.lot.position if couple_home.lot.has_area() else null,
		"hall_route": village_paths.hall_route.duplicate(),
		"hall_door": cell_at(village_hall.door) if village_hall.lot.has_area() else null,
		"grandmother_origin": grandmother_home.lot.position if grandmother_home.lot.has_area() else null,
		"couple_porch_time": maxf(0.0, couple_home.time - couple_home.RISE_SECONDS),
		"couple_rise_time": minf(couple_home.time, couple_home.RISE_SECONDS),
		"woody_route": village_paths.woody_route.duplicate(),
		"tilled": tilled,
		"watered": watered,
		"fertilized": fertilized,
		"crops": crops,
		"rare_rng": str(rarity_rng.state),
		"event_rng": str(events.rng.state),
		"weed_rng": str(weed_rng.state),
		"first_harvest": events.first_harvest,
		"strawberry_planted": events.strawberry_planted,
		"trees": {"felled": felled, "pending": pending_trees, "regrown": regrown, "shake": shake_cooldowns, "stumps": stump_feet},
		"chests": chest_data,
		"bundles": bundle_cells,
		"blocks": block_cells,
		"campfires": fires,
		"sprinklers": sprinkler_vertices,
		"plot_items": facilities,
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
	if Vector2i(world.size[0], world.size[1]) != size or int(world.get("tile_size", -1)) != tile_size or int(world.get("seed", -1)) != world_seed or int(world.get("generation", 0)) != layout.generation:
		return false
	var cleared: Variant = data.get("cleared_meadow", [])
	if not cleared is Array:
		return false
	for cell: Variant in cleared:
		if not cell is Vector2i or not home.has_point(cell):
			return false
	var saved_bed: Variant = world.get("bed")
	if not saved_bed is Array or saved_bed.size() != 4:
		return false
	for value in saved_bed:
		if typeof(value) != TYPE_INT:
			return false
	if Rect2i(Vector2i(saved_bed[0], saved_bed[1]), Vector2i(saved_bed[2], saved_bed[3])) != bed_rect:
		return false
	var saved_boundary := Boundary.new(bed_rect, home, uses_east_lane())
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
	# 그루터기는 저장된 벤 자리에만 남는다.
	var stump_cells := {}
	for entry in trees.get("stumps", []):
		if not entry is Dictionary or not _saved_cell(entry.get("cell")) or not _is_number_pair(entry.get("foot")):
			return false
		var cell := Vector2i(entry.cell[0], entry.cell[1])
		if stump_cells.has(cell) or not tree_cells.has(cell):
			return false
		stump_cells[cell] = true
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
		if not chest is Dictionary or typeof(chest.get("id")) != TYPE_INT or typeof(chest.get("capacity")) != TYPE_INT or chest.capacity not in [_chest_slots, 24] or not _saved_cell([chest.get("x"), chest.get("y")]) or not chest.get("slots") is Array or chest.slots.size() != chest.capacity:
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
	var facilities: Variant = data.get("plot_items", [])
	if not facilities is Array:
		return false
	var seen_plots := {}
	for entry in facilities:
		if not entry is Dictionary or not _saved_cell(entry.get("cell")) or entry.get("id") not in PLOT_ITEMS:
			return false
		var plot := Vector2i(entry.cell[0], entry.cell[1])
		if not saved_boundary.has_cell(plot) or seen_plots.has(plot):
			return false
		seen_plots[plot] = true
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
	var fires: Variant = data.get("campfires", [])
	if not fires is Array:
		return false
	for fire in fires:
		if not fire is Array or fire.size() not in [3, 4, 5] or not _saved_cell(fire.slice(0, 2)):
			return false
		if fire.size() >= 4 and (fire.size() == 4 or fire[3] != null) and not Meal.valid(fire[3], catalog):
			return false
		if not fire[2] is float or not is_finite(fire[2]) or fire[2] < 0.0:
			return false
		if fire.size() == 5 and not _valid_fuel_queue(fire[4], fire[2]):
			return false
		var cell := Vector2i(fire[0], fire[1])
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

func restore_snapshot(data: Dictionary, catalog: Dictionary, occupied := {}, player_cell := Vector2i(-1, -1)) -> bool:
	data = data.duplicate(true)
	if data.get("chests") is Array:
		var storage := preload("res://features/inventory/stack_store.gd").new(0, _stack_limit, 0, _item_stack_limits)
		for entry in data.chests:
			if entry is Dictionary and entry.get("slots") is Array:
				entry.slots = storage.separated_tools(entry.slots)
	if not validate_snapshot(data, catalog) or not house.restore(data.get("house", {}), catalog) or not field_life.restore(data.get("field_life", {}), self, catalog):
		return false
	yard_props.clear()
	wild_weeds.clear()
	cleared_meadow.clear()
	for cell: Vector2i in data.get("cleared_meadow", []):
		cleared_meadow[cell] = true
	boundary = Boundary.new(bed_rect, home, uses_east_lane())
	boundary.read_saved(data.get("boundary"))
	plot_items.clear()
	for entry in data.get("plot_items", []):
		plot_items[Vector2i(entry.cell[0], entry.cell[1])] = entry.id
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
	_grove_trees.clear()
	_trunk_walls.clear()
	felled_cells.clear()
	stumps.clear()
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
	# 그루터기가 없던 이전 저장은 벤 자리를 모두 빈 풀밭으로 읽는다.
	for entry in trees.get("stumps", []):
		var stump_cell := Vector2i(entry.cell[0], entry.cell[1])
		if felled_cells.has(stump_cell):
			stumps[stump_cell] = Vector2(float(entry.foot[0]), float(entry.foot[1]))
			block_trunk(stump_cell, stumps[stump_cell])
	stumps_changed.emit()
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
	campfires.clear()
	fuel_queues.clear()
	meals.clear()
	for fire in data.get("campfires", []):
		var cell := Vector2i(fire[0], fire[1])
		campfires[cell] = fire[2]
		if fire.size() == 5:
			fuel_queues[cell] = fire[4].duplicate(true)
		if fire.size() >= 4 and fire[3] != null:
			meals[cell] = Meal.restore(fire[3], catalog)
			meals[cell].fuel_queue = fuel_queues.get(cell, [])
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
	couple_home.lot = Rect2i()
	grandmother_home.lot = Rect2i()
	grandmother_home.approach = Rect2i()
	woody_lot = Rect2i()
	woody_base = Rect2()
	_woody_outline.clear()
	var preferred: Variant = data.get("headman_door")
	if not preferred is Vector2i or not home.has_point(preferred):
		preferred = bed_rect.get_center() + layout.headman_house_offset
	var route: Variant = data.get("headman_route")
	var house_blocked := occupied.duplicate()
	var saved_cabin: Variant = data.get("cabin_origin")
	if house.started() and (not saved_cabin is Vector2i or not data.get("cabin_relocated", false)):
		return false
	if uses_village_square() and saved_cabin is Vector2i and data.has("cabin_relocated"):
		for y in cabin_size.y + 1:
			for x in cabin_size.x:
				house_blocked[saved_cabin + Vector2i(x, y)] = true
	_site_headman_house(preferred, house_blocked, route if route is PackedVector2Array else PackedVector2Array())
	cabin_color = data.get("cabin_color", CABIN_COLORS[posmod(world_seed, CABIN_COLORS.size())])
	var origin: Variant = data.get("cabin_origin")
	cabin_relocated = data.get("cabin_relocated") is bool and data.cabin_relocated and origin is Vector2i
	if data.has("cabin_relocated") and origin is Vector2i:
		# 마을 개편 직후 자동 배치한 집만, 새 집터와 문 앞이 비어 있을 때 가까이 옮긴다.
		var center := bed_rect.get_center()
		var old_cabin: bool = layout.generation in [2, 3] and origin == center + Vector2i(-8, -1)
		var old_tent_site: bool = layout.generation >= 8 and layout.starter_cabin_offset == Vector2i(-4, -4) and origin == center + Vector2i(-4, -2)
		if not house.started() and not cabin_relocated and (old_cabin or old_tent_site):
			_set_cabin_origin(Vector2i.ZERO, false)
			var target := center + layout.starter_cabin_offset
			var target_area := Rect2i(target, cabin_size).merge(cabin_front(target))
			if not target_area.has_point(player_cell) and cabin_site_error(target, occupied).is_empty():
				origin = target
		if house.started():
			_set_cabin_origin(origin)
			if not home.encloses(cabin_lot) or cabin_lot.intersects(bed_rect):
				return false
			for field: Vector2i in boundary.extra:
				if cabin_lot.has_point(field):
					return false
		else:
			_site_starter_cabin(origin, occupied, true)
	else:
		# 집 이동 기능 이전 저장은 모두 자동 배치였으므로 새 기본 위치(밭 서쪽)로 옮긴다. 저장된 캐릭터 자리는 피한다.
		var cabin_blocked: Dictionary = occupied.duplicate()
		if home.has_point(player_cell):
			cabin_blocked[player_cell] = true
		_site_starter_cabin(bed_rect.get_center() + layout.starter_cabin_offset, cabin_blocked)
	var woody_origin: Variant = data.get("woody_door")
	var woody_route: Variant = data.get("woody_route")
	var woody_blocked: Dictionary = occupied.duplicate()
	if not woody_origin is Vector2i and home.has_point(player_cell):
		woody_blocked[player_cell] = true
	_site_woody_house(woody_origin if woody_origin is Vector2i and home.has_point(woody_origin) else bed_rect.get_center() + layout.woody_house_offset, woody_blocked, woody_route if woody_route is PackedVector2Array else PackedVector2Array(), woody_origin is Vector2i)
	_set_village_details(occupied, player_cell)
	village_paths.connect_cabin(self)
	var couple_origin: Variant = data.get("couple_origin")
	var reserved := occupied.duplicate()
	var default_couple_origin := bed_rect.get_center() + layout.couple_home_offset
	if not couple_origin is Vector2i or not home.has_point(couple_origin):
		couple_origin = default_couple_origin
		reserved[player_cell] = true
	elif layout.generation >= 8 and couple_origin == bed_rect.get_center() + Vector2i(9, -7):
		# 새 터가 점유돼 있으면 한 칸만 옮기거나 종전 집터를 유지한다.
		reserved[player_cell] = true
		for offset: Vector2i in [Vector2i.ZERO, Vector2i.LEFT]:
			var site := Rect2i(default_couple_origin + offset, couple_home.LOT_SIZE)
			if couple_home.can_use_site(self, site, reserved):
				couple_origin = site.position
				break
	elif layout.generation >= 6 and woody_lot.has_area() and couple_origin.x < woody_lot.end.x and default_couple_origin.x >= woody_lot.end.x:
		# 저장된 시설이나 캐릭터 자리와 겹치지 않을 때만 우디 집 오른쪽으로 옮긴다.
		var site := Rect2i(default_couple_origin, couple_home.LOT_SIZE)
		if not site.has_point(player_cell) and couple_home.can_use_site(self, site, reserved):
			couple_origin = default_couple_origin
	var saved_time: Variant = data.get("couple_porch_time", 0.0)
	var walk_time := clampf(float(saved_time), 0.0, couple_home.WALK_SECONDS) if typeof(saved_time) in [TYPE_INT, TYPE_FLOAT] and is_finite(saved_time) else 0.0
	# 예전 저장은 걷기 위치만 기록했다. 이동 도중이나 실내라면 이미 일어난 상태다.
	var rise_time: Variant = data.get("couple_rise_time", 0.0)
	var rise := couple_home.RISE_SECONDS if walk_time > 0.0 else 0.0
	if walk_time == 0.0 and typeof(rise_time) in [TYPE_INT, TYPE_FLOAT] and is_finite(rise_time):
		rise = clampf(float(rise_time), 0.0, couple_home.RISE_SECONDS)
	couple_home.configure(self, reserved, couple_origin, walk_time + rise)
	village_paths.connect_couple(self, reserved)
	village_hall.configure(self, occupied, data.get("hall_door"), player_cell)
	village_paths.connect_hall(self, occupied, data.get("hall_route"))
	grandmother_home.configure(self, occupied, data.get("grandmother_origin"), player_cell)
	_place_village_groves(occupied, player_cell)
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
	if farm_meadow.has_area():
		return Surface.SOIL if village_paths.main_cells.has(cell) else Surface.GRASS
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
	return chests.has(cell) or bundles.has(cell) or blocks.has(cell) or campfires.has(cell)

func place_block(cell: Vector2i, standing: Vector2i, inventory: RefCounted) -> bool:
	var id: String = inventory.selected_id()
	if id not in [BLOCK_ITEM, CAMPFIRE] or not can_place_shape(inventory.catalog[id].placement, cell, standing):
		return false
	if id == CAMPFIRE:
		campfires[cell] = 0.0
	else:
		blocks[cell] = true
	if not inventory.consume(id):
		blocks.erase(cell)
		campfires.erase(cell)
		return false
	inventory.progression.record_action("place", id)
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
	inventory.progression.record_action("place", BUNDLE_ITEM)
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
	inventory.progression.record_action("recover", BUNDLE_ITEM)
	chests_changed.emit()
	return true

func can_place_chest(cell: Vector2i, standing: Vector2i) -> bool:
	return can_place_shape(CRATE.placement, cell, standing)

func _trail_exit_cell() -> Vector2i:
	return Vector2i(floori(trail_exit_x), home.end.y - 1)

func _keeps_access(blocked: Rect2i, standing: Vector2i, vacated := Rect2i(), also_required: Array[Vector2i] = []) -> bool:
	var exit_cell := _trail_exit_cell()
	var required: Array[Vector2i] = [boundary.gate_cell(), bed_rect.get_center(), exit_cell]
	required.append_array(also_required)
	if woody_lot.has_area():
		required.append(cell_at(woody_door) + Vector2i.DOWN)
	if headman_lot.has_area():
		required.append(cell_at(headman_door) + Vector2i.DOWN)
	if shop_bounds.has_area():
		var approach := cell_at(shop_door + Vector2.DOWN * tile_size * 0.25)
		required.append(approach.clamp(home.position, home.end - Vector2i.ONE))
	# 기존 상자도 한 방향 이상에서 열 수 있어야 한다.
	var pending: Array = chests.keys() + bundles.keys() + blocks.keys() + campfires.keys()
	for cell: Vector2i in field_life.sites:
		if field_life.blocks(cell) and home.has_point(cell) and not tree_feet.has(cell):
			pending.append(cell)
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
	inventory.progression.record_action("place", Chest.ITEM)
	chests_changed.emit()
	structure_placed.emit()
	return true

func removal_error(cell: Vector2i, inventory: RefCounted) -> String:
	return structure_removal_error(Chest.ITEM, cell, inventory, true, false)

func remove_chest(cell: Vector2i, inventory: RefCounted) -> bool:
	return remove_structure(Chest.ITEM, cell, inventory, true, false)

func structure_kind_at(cell: Vector2i) -> String:
	if plot_items.has(cell):
		return plot_items[cell]
	if bench_bounds.has_point(cell_center(cell)):
		return BENCH_ITEM
	if chests.has(cell):
		return Chest.ITEM
	if bundles.has(cell):
		return BUNDLE_ITEM
	if campfires.has(cell):
		return CAMPFIRE
	if blocks.has(cell):
		return BLOCK_ITEM
	if boundary.posts.has(cell):
		return FENCE_ITEM
	if cabin_lot.has_point(cell):
		return CABIN_ID
	return ""

func _has_structure(id: String, source: Vector2i) -> bool:
	if id == SPRINKLER_ITEM:
		return sprinklers.has(source)
	return not id.is_empty() and structure_kind_at(source) == id

func structure_move_area(id: String, source: Vector2i, target: Vector2i, rotation: int) -> Rect2i:
	if id in PLOT_ITEMS:
		return plot_area(id, target)
	if id == SPRINKLER_ITEM:
		return sprinkler_area(target)
	if id == CABIN_ID:
		return Rect2i(target - (source - cabin_lot.position), cabin_size)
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
	if id == CAMPFIRE and meals.has(source):
		return tr("모닥불의 음식을 먼저 거둬 주세요.")
	if id == CAMPFIRE and campfires.get(source, 0.0) > 0.0:
		return tr("먼저 모닥불을 꺼 주세요.")
	if not _has_structure(id, source):
		return tr("설치물을 선택하세요.")
	if id == CABIN_ID:
		return cabin_move_error(source, target, standing) if rotation == 0 else tr("회전할 수 없습니다.")
	var shape: Resource = inventory.catalog[id].placement
	if rotation < 0 or rotation > 3 or (rotation != 0 and not shape.rotatable):
		return tr("회전할 수 없습니다.")
	if id in PLOT_ITEMS:
		return plot_placement_error(id, target, inventory, source)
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
	if id in PLOT_ITEMS:
		_set_plot_item(source, "")
		_set_plot_item(target, id)
		return true
	match id:
		CABIN_ID:
			_set_cabin_origin(structure_move_area(id, source, target, rotation).position)
			cabin_relocated = true
			village_paths.connect_cabin(self)
			if layout.generation == 2:
				village_paths.connect_hall(self, forage)
			cabin_moved.emit()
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
		CAMPFIRE:
			campfires.erase(source)
			campfires[target] = 0.0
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
	if id == CAMPFIRE and meals.has(cell):
		return tr("모닥불의 음식을 먼저 거둬 주세요.")
	if id == CAMPFIRE and campfires.get(cell, 0.0) > 0.0:
		return tr("먼저 모닥불을 꺼 주세요.")
	if not _has_structure(id, cell):
		return tr("상자가 없습니다.") if id == Chest.ITEM else tr("설치물을 선택하세요.")
	if id == CABIN_ID:
		return tr("집은 보관하거나 폐기할 수 없어요.")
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
	if id in PLOT_ITEMS:
		_set_plot_item(cell, "")
	var expanded: bool = id == Chest.ITEM and chests[cell].store.slots.size() == 24
	match id:
		BENCH_ITEM:
			bench_bounds = Rect2()
			bench_facing = BenchFacing.SOUTH
		Chest.ITEM: chests.erase(cell)
		BUNDLE_ITEM: bundles.erase(cell)
		CAMPFIRE: campfires.erase(cell)
		BLOCK_ITEM: blocks.erase(cell)
		FENCE_ITEM: boundary.posts.erase(cell)
		SPRINKLER_ITEM: sprinklers.erase(cell)
	if keep:
		if id != FENCE_ITEM:
			inventory.progression.record_action("recover", id)
		if bag_only:
			inventory.put_in_bag(id)
		else:
			inventory.add_item(id)
		if expanded:
			inventory.grant_reward("chest_upgrade", 1)
	match id:
		BENCH_ITEM: workbench_changed.emit()
		Chest.ITEM, BUNDLE_ITEM, BLOCK_ITEM, CAMPFIRE: chests_changed.emit()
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

func walk_to(start: Vector2, destination: Vector2, vacated := Rect2i(), other_feet := PackedVector2Array(), include_couple := true) -> Vector2:
	if start == destination:
		return start
	var margin := Vector2.ONE * tile_size * 0.5
	var end := destination.clamp(margin, Vector2(size) * tile_size - margin)
	if end == start:
		return start
	var stop := _walk_step(start, end, vacated, other_feet, include_couple)
	if stop.tangent == Vector2.ZERO:
		return end
	var at := _before_contact(start, end, stop.fraction)
	var slide_end := (at + (end - at).project(stop.tangent)).clamp(margin, Vector2(size) * tile_size - margin)
	if at.is_equal_approx(slide_end):
		return at
	var second := _walk_step(at, slide_end, vacated, other_feet, include_couple)
	return slide_end if second.tangent == Vector2.ZERO else _before_contact(at, slide_end, second.fraction)

func _before_contact(start: Vector2, end: Vector2, fraction: float) -> Vector2:
	var travel := start.distance_to(end) * fraction
	return start.move_toward(end, maxf(0.0, travel - tile_size / 32.0))

func _walk_step(start: Vector2, end: Vector2, vacated: Rect2i, other_feet: PackedVector2Array, include_couple: bool) -> WalkContact:
	var contact := WalkContact.new()
	var motion := end - start
	for foot in other_feet:
		contact.sweep(start - foot, motion, _actor_outline)
	var path := Rect2(start, Vector2.ZERO).expand(end)
	var walls := _fence_walls_in(path, vacated)
	var near := path.grow(5.0 * tile_size / 32.0)
	if cabin_base.has_area() and vacated != cabin_lot and near.intersects(cabin_base, true):
		contact.sweep(start, motion, _cabin_outline)
	if woody_lot.has_area():
		if not woody_indoors:
			contact.sweep(start - woody_foot, motion, _actor_outline)
		if near.intersects(woody_base, true):
			contact.sweep(start, motion, _woody_outline)
	if couple_home.lot.has_area() and Rect2(Vector2(couple_home.lot.position) * tile_size, Vector2(couple_home.lot.size) * tile_size).intersects(near, true):
		for outline in couple_home.outlines:
			contact.sweep(start, motion, outline)
	if include_couple and couple_home.outside():
		for resident in couple_home.resident_feet():
			if near.grow(tile_size).has_point(resident):
				contact.sweep(start - resident, motion, _actor_outline)
	if grandmother_home.bounds.intersects(near, true):
		for outline in grandmother_home.outlines:
			contact.sweep(start, motion, outline)
		if not grandmother_home.dog_in_kennel and not grandmother_home.dog_away:
			contact.sweep(start - grandmother_home.dog_foot, motion, _actor_outline)
	if village_hall.world_bounds.intersects(near):
		for outline in village_hall.outlines:
			contact.sweep(start, motion, outline)
	if common_field.started and near.intersects(common_field.BOUNDS):
		var origin := common_field.ORIGIN
		for rail: Rect2 in common_field.RAILS:
			_add_structure_walls(Rect2(origin + rail.position, rail.size).grow(3), walls)
		if not common_field.complete and common_field.arrival_left <= 0:
			if not common_field.resting:
				for i in range(0 if common_field.headman_present else 1, common_field.FEET.size()):
					contact.sweep(start - origin - common_field.FEET[i], motion, _actor_outline)
			_add_structure_walls(Rect2(origin + common_field.TRUCK - Vector2(47, 18), Vector2(94, 18)), walls)
			_add_structure_walls(Rect2(origin + common_field.CHEST - Vector2(12, 12), Vector2(24, 12)), walls)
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
			if yard_props.get(cell, "") in ["bench", "timber", "block", "sawbench"] or field_life.blocks(cell) or (has_storage_at(cell) and not vacated.has_point(cell)):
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
