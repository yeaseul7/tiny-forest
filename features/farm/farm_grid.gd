extends RefCounted

const Chest = preload("res://features/storage/wooden_chest.gd")
signal chests_changed
var chests: Dictionary[Vector2i, Chest] = {}
const BUNDLE_ITEM := "twig_bundle"
var bundles: Dictionary[Vector2i, bool] = {}
var _next_chest_id := 1
var _chest_slots: int
var _stack_limit: int

signal tile_updated(cell: Vector2i)
signal forage_gathered(cell: Vector2i, item: Resource)
var forage: Dictionary[Vector2i, Resource] = {}
var picked_bush_cells: Dictionary[Vector2i, bool] = {}

signal tree_collisions_changed
signal tree_felled(cell: Vector2i, direction: float)
signal crop_sprouted(cell: Vector2i)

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
var shop_bounds := Rect2()
var _shop_base := Rect2()
const BENCH := preload("res://config/items/workbench.tres")
const CRATE := preload("res://config/items/wooden_chest.tres")
const BENCH_ITEM := "workbench"
signal workbench_placed
enum BenchFacing { SOUTH, WEST, NORTH, EAST }
var bench_facing := BenchFacing.SOUTH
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
var _structure_walls: Array[PackedVector2Array] = []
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
	site.position.x -= mini(layout.shop_west_tiles, home.position.x) * cell_size
	var world_bounds := Rect2(Vector2.ZERO, Vector2(size) * tile_size)
	if world_bounds.encloses(site.grow(12 * pixel)) and not site.grow(cell_size).intersects(fence_rect()):
		shop_bounds = site
		shop_door = site.position + Vector2(50, 127) * pixel
		_shop_base = Rect2(site.position + Vector2(24, 78) * pixel, Vector2(110, 35) * pixel)
		_add_structure_walls(_shop_base)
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
	var pixel := tile_size / 32.0
	var walls: Array[PackedVector2Array] = []
	for i in TRUNK_OUTLINE.size():
		var a: Vector2 = foot + TRUNK_OUTLINE[i - 1] * pixel
		var b: Vector2 = foot + TRUNK_OUTLINE[i] * pixel
		walls.append(PackedVector2Array([a, b]))
	_trunk_walls[cell] = walls
	tree_collisions_changed.emit()

func unload_tree(cell: Vector2i) -> void:
	tree_feet.erase(cell)
	tree_variants.erase(cell)
	if _trunk_walls.erase(cell):
		tree_collisions_changed.emit()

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
	regrown_trees.erase(cell)
	pending_tree_regrowth[cell] = tree_definition.regrowth_seconds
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
	for obstacle: Rect2 in [fence_rect(), _shop_base, bench_bounds]:
		if obstacle.has_area() and passage.intersects(obstacle):
			return false
	for cell: Vector2i in chests.keys() + bundles.keys():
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
	inventory.progression.complete_action("gather:" + item.id)
	return true

func _add_structure_walls(box: Rect2) -> void:
	var corners := [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
	for i in 4:
		_structure_walls.append(PackedVector2Array([corners[i - 1], corners[i]]))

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

func workbench_cell_occupied(cell: Vector2i) -> bool:
	return _trunk_overlaps_tile(cell) or felled_cells.has(cell) or forage.has(cell) or picked_bush_cells.has(cell) or has_storage_at(cell)

func footprint_occupied(area: Rect2i) -> bool:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if workbench_cell_occupied(Vector2i(x, y)):
				return true
	return false

func can_place_shape(shape: Resource, target: Vector2i, standing: Vector2i, rotation := 0) -> bool:
	if not contains(standing) or standing.distance_squared_to(target) != 1:
		return false
	var area: Rect2i = shape.area(target, standing, rotation)
	if not Rect2i(Vector2i.ZERO, size).encloses(area) or (shape.home_only and not home.encloses(area)):
		return false
	var bounds := Rect2(Vector2(area.position) * tile_size, Vector2(area.size) * tile_size)
	if bounds.intersects(fence_rect()) or bounds.intersects(_shop_base) or bounds.intersects(bench_bounds):
		return false
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			if surface_at(cell) != Surface.GRASS or workbench_cell_occupied(cell):
				return false
	return not home.intersects(area) or _keeps_access(area, standing)

func can_place_workbench(cell: Vector2i, standing: Vector2i, facing := BenchFacing.SOUTH) -> bool:
	return not bench_bounds.has_area() and can_place_shape(BENCH.placement, cell, standing, facing) and can_move(standing, cell)

func place_workbench(cell: Vector2i, standing: Vector2i, inventory: RefCounted, facing := BenchFacing.SOUTH) -> bool:
	if inventory.selected_id() != BENCH_ITEM or not can_place_workbench(cell, standing, facing):
		return false
	if not inventory.consume(BENCH_ITEM):
		return false
	var footprint := workbench_footprint(cell, standing, facing)
	bench_facing = facing
	bench_bounds = Rect2(Vector2(footprint.position) * tile_size, Vector2(footprint.size) * tile_size)
	_add_structure_walls(bench_bounds)
	workbench_placed.emit()
	return true

func at_workbench(foot: Vector2) -> bool:
	var nearest := foot.clamp(bench_bounds.position, bench_bounds.end)
	return bench_bounds.has_area() and foot.distance_to(nearest) <= tile_size * 0.6 and not crosses_fence(foot, nearest)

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
	var crop: Resource = _crops_by_seed.get(seed_id)
	if crop == null or not can_plant(cell) or not crop.seasons.has(season_id):
		return false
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

func advance_growth(delta: float) -> void:
	if delta <= 0.0:
		return
	for cell in _growth_elapsed:
		if not is_watered(cell):
			continue
		var crop := planted_crop(cell)
		var elapsed := _growth_elapsed[cell]
		var duration := float(current_growth_seconds(cell))
		if elapsed >= duration:
			continue
		var feed: Fertilizer = _fertilized_cells.get(cell)
		var reduction := feed.time_reduction_percent if feed != null else 0
		var next := minf(elapsed + delta * (100.0 / (100 - reduction)), duration)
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
	var crop := planted_crop(cell)
	var next_count := harvest_count(cell) + 1
	if next_count >= crop.harvests_per_plant:
		return remove_crop(cell)
	_harvest_counts[cell] = next_count
	_growth_elapsed[cell] = 0.0
	_rare_cells.erase(cell)
	tile_updated.emit(cell)
	return true

func remove_crop(cell: Vector2i) -> bool:
	if not _planted_cells.erase(cell):
		return false
	_growth_elapsed.erase(cell)
	_harvest_counts.erase(cell)
	_rare_cells.erase(cell)
	tile_updated.emit(cell)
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
			"rare": _rare_cells.has(cell),
		})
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
	var bench_cell := Vector2i.ZERO
	var bench_size := Vector2i.ZERO
	if bench_bounds.has_area():
		bench_cell = cell_at(bench_bounds.position)
		bench_size = Vector2i((bench_bounds.size / tile_size).round())
	return {
		"world": {"size": [size.x, size.y], "tile_size": tile_size, "seed": world_seed,
			"bed": [bed_rect.position.x, bed_rect.position.y, bed_rect.size.x, bed_rect.size.y], "generation": 1},
		"tilled": tilled,
		"watered": watered,
		"fertilized": fertilized,
		"crops": crops,
		"rare_rng": str(rarity_rng.state),
		"trees": {"felled": felled, "pending": pending_trees, "regrown": regrown, "shake": shake_cooldowns},
		"chests": chest_data,
		"bundles": bundle_cells,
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
	var tilled := {}
	for cell_data in data.get("tilled", []):
		if not _saved_cell(cell_data):
			return false
		var cell := Vector2i(cell_data[0], cell_data[1])
		if not is_farmland(cell) or tilled.has(cell):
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
			elif not catalog.has(id) or typeof(count) != TYPE_INT or count < 1 or count > _stack_limit:
				return false
	var bundle_cells: Variant = data.get("bundles", [])
	if not bundle_cells is Array:
		return false
	for pair in bundle_cells:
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

func restore_snapshot(data: Dictionary, catalog: Dictionary) -> bool:
	if not validate_snapshot(data, catalog):
		return false
	_tilled_cells.clear()
	_watered_cells.clear()
	_fertilized_cells.clear()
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
		var chest := Chest.new(entry.id, cell, entry.capacity, _stack_limit)
		chest.store.slots.assign(entry.slots.duplicate(true))
		chests[cell] = chest
	bundles.clear()
	for pair in data.get("bundles", []):
		bundles[Vector2i(pair[0], pair[1])] = true
	_next_chest_id = data.next_chest_id
	_structure_walls.clear()
	if _shop_base.has_area():
		_add_structure_walls(_shop_base)
	var bench: Dictionary = data.bench
	bench_bounds = Rect2()
	if bench.present:
		var cell := Vector2i(bench.cell[0], bench.cell[1])
		var footprint := Vector2i(bench.size[0], bench.size[1])
		bench_bounds = Rect2(Vector2(cell) * tile_size, Vector2(footprint) * tile_size)
		bench_facing = bench.facing
		_add_structure_walls(bench_bounds)
	else:
		bench_facing = BenchFacing.SOUTH
	chests_changed.emit()
	if bench_bounds.has_area():
		workbench_placed.emit()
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

func has_storage_at(cell: Vector2i) -> bool:
	return chests.has(cell) or bundles.has(cell)

func place_bundle(cell: Vector2i, standing: Vector2i, inventory: RefCounted) -> bool:
	if inventory.selected_id() != BUNDLE_ITEM or not can_place_shape(inventory.catalog[BUNDLE_ITEM].placement, cell, standing):
		return false
	bundles[cell] = true
	if not inventory.consume(BUNDLE_ITEM):
		bundles.erase(cell)
		return false
	chests_changed.emit()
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

func _keeps_access(blocked: Rect2i, standing: Vector2i) -> bool:
	var fence := fence_rect()
	var gate := cell_at(Vector2(fence.get_center().x, fence.end.y) + Vector2.DOWN * tile_size * 0.5)
	var exit_cell := Vector2i(floori(trail_exit_x), home.end.y - 1)
	var required: Array[Vector2i] = [gate, bed_rect.get_center(), exit_cell]
	if shop_bounds.has_area():
		var approach := cell_at(shop_door + Vector2.DOWN * tile_size * 0.25)
		required.append(approach.clamp(home.position, home.end - Vector2i.ONE))
	# 기존 상자도 한 방향 이상에서 열 수 있어야 한다.
	var pending: Array = chests.keys() + bundles.keys()
	var bench_reachable := not bench_bounds.has_area() or not Rect2(Vector2(home.position) * tile_size, Vector2(home.size) * tile_size).intersects(bench_bounds)
	var seen := {standing: true}
	var queue: Array[Vector2i] = [standing]
	var cursor := 0
	while cursor < queue.size():
		var here := queue[cursor]
		cursor += 1
		required.erase(here)
		bench_reachable = bench_reachable or at_workbench(cell_center(here))
		for direction: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next := here + direction
			pending.erase(next)
			if blocked.has_point(next) or seen.has(next) or not home.has_point(next) or not can_move(here, next):
				continue
			seen[next] = true
			queue.append(next)
		if required.is_empty() and pending.is_empty() and bench_reachable:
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
	walls.append_array(_structure_walls)
	var first := cell_at(start.min(end)) - Vector2i.ONE
	var last := cell_at(start.max(end)) + Vector2i.ONE
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			if has_storage_at(cell):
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
