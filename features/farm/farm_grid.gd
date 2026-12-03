extends RefCounted

const Chest = preload("res://features/storage/wooden_chest.gd")
signal chests_changed
var chests: Dictionary[Vector2i, Chest] = {}
var _next_chest_id := 1
var _chest_slots: int

signal tile_updated(cell: Vector2i)
signal forage_gathered(cell: Vector2i, item: Resource)
var forage: Dictionary[Vector2i, Resource] = {}

signal tree_felled(cell: Vector2i, direction: float)
signal crop_sprouted(cell: Vector2i)

enum Surface { GRASS, SOIL, TILLED }

const Fertilizer := preload("res://config/fertilizer_definition.gd")
const COW_MANURE := preload("res://config/items/fertilizer.tres")

const WorldLayout := preload("res://config/world_layout.gd")
var layout: WorldLayout
var woodland_noise := FastNoiseLite.new()
var world_seed: int
var trail_exit_x: float
var home: Rect2i
var felled_cells: Dictionary[Vector2i, Vector2] = {}
var size: Vector2i
var tile_size: int
var bed_rect: Rect2i
var shop_bounds := Rect2()
var _shop_base := Rect2()
var bench_bounds := Rect2()
var shop_door := Vector2.ZERO
const TREE_FEET := [Vector2i(559, 104), Vector2i(68, 109), Vector2i(204, 159), Vector2i(507, 232)]
# 96×112 원화의 발 기준점 (48, 102). 그림자와 가느다란 옆뿌리는 통행할 수 있다.
const TRUNK_OUTLINE := [
	Vector2(-7, -10), Vector2(7, -10), Vector2(7, -7), Vector2(9, -7),
	Vector2(9, -4), Vector2(2, -4), Vector2(2, -2), Vector2(0, -2),
	Vector2(0, 2), Vector2(-2, 2), Vector2(-2, -4), Vector2(-9, -4),
	Vector2(-9, -7), Vector2(-7, -7)]
var tree_definition := preload("res://config/default_tree.tres")
var tree_feet: Dictionary[Vector2i, Vector2] = {}
var _shake_cooldowns: Dictionary[Vector2i, float] = {}
var tree_variants: Dictionary[Vector2i, int] = {}
var _trunk_walls: Dictionary[Vector2i, Array] = {}
var _shop_walls: Array[PackedVector2Array] = []
var _tilled_cells: Dictionary[Vector2i, bool] = {}
var _watered_cells: Dictionary[Vector2i, bool] = {}
var _crops_by_seed: Dictionary[String, Resource] = {}
var _planted_cells: Dictionary[Vector2i, String] = {}
var _growth_elapsed: Dictionary[Vector2i, float] = {}
var _fertilized_cells: Dictionary[Vector2i, Fertilizer] = {}
var _rare_cells: Dictionary[Vector2i, bool] = {}
var rarity_rules: Resource
var rarity_rng := RandomNumberGenerator.new()

func _init(dimensions: Vector2i, cell_size: int, bed_size: Vector2i = Vector2i(3, 3), inventory_settings: Resource = preload("res://config/initial_inventory.tres"), seed_value: int = 57319, world_layout: WorldLayout = preload("res://config/default_world_layout.tres")) -> void:
	assert(dimensions.x > 0 and dimensions.y > 0 and cell_size > 0)
	assert(bed_size.x > 0 and bed_size.y > 0)
	_chest_slots = inventory_settings.chest_slots
	rarity_rules = inventory_settings.rarity
	for item in inventory_settings.items:
		if item.crop != null:
			_crops_by_seed[item.id] = item.crop
	size = dimensions
	tile_size = cell_size
	var actual_bed := bed_size.min(size)
	var center: Vector2i = size / 2
	bed_rect = Rect2i(center - actual_bed / 2, actual_bed)
	layout = world_layout
	var home_size := size.min(layout.home_size)
	home = Rect2i(center - home_size / 2, home_size)
	world_seed = seed_value
	woodland_noise.seed = seed_value
	woodland_noise.frequency = layout.grove_frequency
	woodland_noise.fractal_octaves = 2
	var south := home.end.y - 1 - bed_rect.end.y
	trail_exit_x = bed_rect.get_center().x - mini(3, (south + 1) / 2) + (0.5 if south == 0 else 1.0)
	var pixel := cell_size / 32.0
	var world := Rect2(Vector2(home.position) * cell_size, Vector2(home.size) * cell_size)
	var site := Rect2(Vector2(world.position.x + 26 * pixel, world.end.y - 166 * pixel), Vector2(144, 130) * pixel)
	if world.encloses(site.grow(12 * pixel)) and not site.grow(cell_size).intersects(fence_rect()):
		shop_bounds = site
		shop_door = site.position + Vector2(50, 127) * pixel
		_shop_base = Rect2(site.position + Vector2(24, 78) * pixel, Vector2(110, 35) * pixel)
		var corners := [_shop_base.position, Vector2(_shop_base.end.x, _shop_base.position.y), _shop_base.end, Vector2(_shop_base.position.x, _shop_base.end.y)]
		for i in range(4):
			_shop_walls.append(PackedVector2Array([corners[i], corners[(i + 1) % 4]]))

	var bench := Rect2(Vector2(fence_rect().position.x - 62 * pixel, fence_rect().end.y - 24 * pixel), Vector2(38, 15) * pixel)
	if world.encloses(bench.grow(cell_size * 0.5)) and not bench.intersects(shop_bounds):
		bench_bounds = bench
		var corners := [bench.position, Vector2(bench.end.x, bench.position.y), bench.end, Vector2(bench.position.x, bench.end.y)]
		for i in 4:
			_shop_walls.append(PackedVector2Array([corners[i-1], corners[i]]))
	set_home_trees_loaded(true)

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
		else:
			unload_tree(cell_at(foot))

func register_tree(foot: Vector2, variant: int) -> bool:
	var cell := cell_at(foot)
	if felled_cells.has(cell):
		return false
	tree_feet[cell] = foot
	tree_variants[cell] = variant
	var pixel := tile_size / 32.0
	var walls: Array[PackedVector2Array] = []
	for i in TRUNK_OUTLINE.size():
		var a: Vector2 = foot + TRUNK_OUTLINE[i - 1] * pixel
		var b: Vector2 = foot + TRUNK_OUTLINE[i] * pixel
		walls.append(PackedVector2Array([a, b]))
	_trunk_walls[cell] = walls
	return true

func unload_tree(cell: Vector2i) -> void:
	tree_feet.erase(cell)
	tree_variants.erase(cell)
	_trunk_walls.erase(cell)

func shake_seconds_left(cell: Vector2i) -> int:
	return ceili(_shake_cooldowns.get(cell, 0.0))

func try_start_twig_drop_cooldown(cell: Vector2i) -> bool:
	if not tree_feet.has(cell) or _shake_cooldowns.has(cell):
		return false
	_shake_cooldowns[cell] = tree_definition.shake_cooldown_seconds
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
	_shake_cooldowns.erase(cell)
	unload_tree(cell)
	tree_felled.emit(cell, direction)
	return true

func gather(cell: Vector2i, inventory: RefCounted) -> bool:
	var item: Resource = forage.get(cell)
	if item == null or not inventory.can_store(item.id, 1):
		return false
	forage.erase(cell)
	if not inventory.add_item(item.id):
		forage[cell] = item
		return false
	forage_gathered.emit(cell, item)
	return true

func at_workbench(foot: Vector2) -> bool:
	var pixel := tile_size / 32.0
	return bench_bounds.has_area() and Rect2(Vector2(bench_bounds.position.x, bench_bounds.end.y - pixel), Vector2(bench_bounds.size.x, 19 * pixel)).has_point(foot)

func at_shop_door(foot: Vector2) -> bool:
	var nearest := foot.clamp(_shop_base.position, _shop_base.end)
	return _shop_base.has_area() and foot.distance_to(nearest) <= tile_size * 2.0

func is_farmland(cell: Vector2i) -> bool:
	return contains(cell) and bed_rect.has_point(cell)

func can_till(cell: Vector2i) -> bool:
	return is_farmland(cell) and not _tilled_cells.has(cell)

func till(cell: Vector2i) -> bool:
	if not can_till(cell):
		return false
	_tilled_cells[cell] = true
	tile_updated.emit(cell)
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
	if not _crops_by_seed.has(seed_id) or not can_plant(cell):
		return false
	_planted_cells[cell] = seed_id
	_growth_elapsed[cell] = 0.0
	tile_updated.emit(cell)
	return true

func growth_stage(cell: Vector2i) -> int:
	var crop := planted_crop(cell)
	return crop.stage_at(_growth_elapsed[cell]) if crop != null else -1

func advance_growth(delta: float) -> void:
	if delta <= 0.0:
		return
	for cell in _growth_elapsed:
		if not is_watered(cell):
			continue
		var crop := planted_crop(cell)
		var elapsed := _growth_elapsed[cell]
		if elapsed >= crop.growth_seconds:
			continue
		var feed: Fertilizer = _fertilized_cells.get(cell)
		var reduction := feed.time_reduction_percent if feed != null else 0
		var next := minf(elapsed + delta * 100.0 / (100 - reduction), crop.growth_seconds)
		_growth_elapsed[cell] = next
		var previous_stage: int = crop.stage_at(elapsed)
		var next_stage: int = crop.stage_at(next)
		if next_stage != previous_stage:
			if next_stage == crop.Stage.MATURE and not crop.rare_id.is_empty():
				if rarity_rng.randi_range(1, 100) <= rare_chance_percent(cell):
					_rare_cells[cell] = true
			tile_updated.emit(cell)
			if previous_stage < crop.Stage.SPROUT and next_stage >= crop.Stage.SPROUT and next_stage < crop.Stage.MATURE:
				crop_sprouted.emit(cell)

func can_harvest(cell: Vector2i) -> bool:
	var crop := planted_crop(cell)
	return crop != null and growth_stage(cell) == crop.Stage.MATURE

func harvest(cell: Vector2i) -> bool:
	if not can_harvest(cell):
		return false
	_watered_cells.erase(cell)
	_fertilized_cells.erase(cell)
	return remove_crop(cell)

func remove_crop(cell: Vector2i) -> bool:
	if not _planted_cells.erase(cell):
		return false
	_growth_elapsed.erase(cell)
	_rare_cells.erase(cell)
	tile_updated.emit(cell)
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
	var pixel := tile_size / 32.0
	return Rect2(Vector2(bed_rect.position) * tile_size - Vector2(12, 8) * pixel,
		Vector2(bed_rect.size) * tile_size + Vector2(24, 26) * pixel)

func fence_columns() -> int:
	return maxi(3, bed_rect.size.x | 1)

func fence_segments() -> Array[PackedVector2Array]:
	var bounds := fence_rect()
	var left_top := bounds.position
	var right_top := Vector2(bounds.end.x, bounds.position.y)
	var left_bottom := Vector2(bounds.position.x, bounds.end.y)
	var right_bottom := bounds.end
	var step := bounds.size.x / fence_columns()
	var gate_left := left_bottom + Vector2(floori(fence_columns() / 2.0) * step, 0)
	var gate_right := gate_left + Vector2(step, 0)
	return [PackedVector2Array([left_top, right_top]),
		PackedVector2Array([left_top, left_bottom]),
		PackedVector2Array([right_top, right_bottom]),
		PackedVector2Array([left_bottom, gate_left]),
		PackedVector2Array([gate_right, right_bottom])]

func can_place_chest(cell: Vector2i, standing: Vector2i) -> bool:
	if not home.has_point(cell) or standing.distance_squared_to(cell) != 1 or chests.has(cell):
		return false
	if tree_feet.has(cell) or felled_cells.has(cell) or forage.has(cell) or surface_at(cell) != Surface.GRASS:
		return false
	var footprint := Rect2(Vector2(cell) * tile_size, Vector2.ONE * tile_size)
	if footprint.intersects(fence_rect()) or footprint.intersects(shop_bounds) or footprint.intersects(bench_bounds):
		return false
	return _keeps_access(cell, standing)

func _keeps_access(blocked: Vector2i, standing: Vector2i) -> bool:
	var fence := fence_rect()
	var gate := cell_at(Vector2(fence.get_center().x, fence.end.y) + Vector2.DOWN * tile_size * 0.5)
	var exit_cell := Vector2i(floori(trail_exit_x), home.end.y - 1)
	var required: Array[Vector2i] = [gate, bed_rect.get_center(), exit_cell]
	if shop_bounds.has_area():
		required.append(cell_at(shop_door + Vector2.DOWN * tile_size * 0.25))
	if bench_bounds.has_area():
		required.append(cell_at(Vector2(bench_bounds.get_center().x, bench_bounds.end.y) + Vector2.DOWN * tile_size * 0.4))
	# 기존 상자도 한 방향 이상에서 열 수 있어야 한다.
	var pending := chests.duplicate()
	var seen := {standing: true}
	var queue: Array[Vector2i] = [standing]
	var cursor := 0
	while cursor < queue.size():
		var here := queue[cursor]
		cursor += 1
		required.erase(here)
		for direction: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next := here + direction
			pending.erase(next)
			if next == blocked or seen.has(next) or not home.has_point(next) or not can_move(here, next):
				continue
			seen[next] = true
			queue.append(next)
		if required.is_empty() and pending.is_empty():
			return true
	return false

func place_chest(cell: Vector2i, standing: Vector2i, inventory: RefCounted) -> bool:
	if inventory.selected_id() != Chest.ITEM or not can_place_chest(cell, standing):
		return false
	var chest := Chest.new(_next_chest_id, cell, _chest_slots, inventory.store.limit)
	_next_chest_id += 1
	chests[cell] = chest
	if not inventory.consume(Chest.ITEM):
		chests.erase(cell)
		return false
	chests_changed.emit()
	return true

func removal_error(cell: Vector2i, inventory: RefCounted) -> String:
	if not chests.has(cell):
		return "상자가 없습니다."
	for stack in chests[cell].store.slots:
		if not stack.is_empty():
			return "상자를 먼저 비워 주세요."
	if not inventory.can_store(Chest.ITEM, 1):
		return "인벤토리 공간이 부족해요."
	return ""

func remove_chest(cell: Vector2i, inventory: RefCounted) -> bool:
	if not removal_error(cell, inventory).is_empty():
		return false
	var chest := chests[cell]
	chests.erase(cell)
	if not inventory.add_item(Chest.ITEM):
		chests[cell] = chest
		return false
	chests_changed.emit()
	return true

func can_move(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if not contains(from_cell) or not contains(to_cell):
		return false
	var difference := to_cell - from_cell
	if absi(difference.x) + absi(difference.y) != 1:
		return false
	return walk_to(cell_center(from_cell), cell_center(to_cell)).is_equal_approx(cell_center(to_cell))

func crosses_fence(start: Vector2, end: Vector2) -> bool:
	for segment in fence_segments():
		if Geometry2D.segment_intersects_segment(start, end, segment[0], segment[1]) != null:
			return true
	return false

# 이동은 월드 좌표에서 처리한다. 한 프레임에 울타리를 넘을 만큼 멀리 가도 첫 교점 앞에서 멈춘다.
func walk_to(start: Vector2, destination: Vector2) -> Vector2:
	if start == destination:
		return start
	var margin := Vector2.ONE * tile_size * 0.5
	var end := destination.clamp(margin, Vector2(size) * tile_size - margin)
	if end == start:
		return start
	var direction := start.direction_to(end)
	var travel := start.distance_to(end)
	var wall_tangent := Vector2.ZERO
	var walls := fence_segments()
	walls.append_array(_shop_walls)
	var first := cell_at(start.min(end)) - Vector2i.ONE
	var last := cell_at(start.max(end)) + Vector2i.ONE
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			if chests.has(cell):
				var box := Rect2(Vector2(cell) * tile_size, Vector2.ONE * tile_size)
				var corners := [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
				for i in 4:
					walls.append(PackedVector2Array([corners[i-1], corners[i]]))
			if _trunk_walls.has(cell):
				walls.append_array(_trunk_walls[cell])
	for segment in walls:
		var hit = Geometry2D.segment_intersects_segment(start, end, segment[0], segment[1])
		if hit != null and start.distance_to(hit) <= travel:
			travel = start.distance_to(hit)
			wall_tangent = segment[0].direction_to(segment[1])
	if wall_tangent == Vector2.ZERO:
		return end
	var stop := start + direction * maxf(0.0, travel - tile_size / 32.0)
	# 대각선으로 울타리에 닿으면 막히지 않은 축의 남은 이동만 처리한다.
	if not is_zero_approx(direction.x) and not is_zero_approx(direction.y):
		return walk_to(stop, stop + (end - stop).project(wall_tangent))
	return stop
