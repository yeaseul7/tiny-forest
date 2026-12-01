extends RefCounted

signal tile_updated(cell: Vector2i)
signal crop_sprouted(cell: Vector2i)

enum Surface { GRASS, SOIL, TILLED }

const FERTILIZED_GROWTH_RATE := 1.5

var size: Vector2i
var tile_size: int
var bed_rect: Rect2i
var shop_bounds := Rect2()
var shop_door := Vector2.ZERO
var _shop_walls: Array[PackedVector2Array] = []
var _tilled_cells: Dictionary[Vector2i, bool] = {}
var _watered_cells: Dictionary[Vector2i, bool] = {}
var _crops_by_seed: Dictionary[String, Resource] = {}
var _planted_cells: Dictionary[Vector2i, String] = {}
var _growth_elapsed: Dictionary[Vector2i, float] = {}
var _fertilized_cells: Dictionary[Vector2i, bool] = {}

func _init(dimensions: Vector2i, cell_size: int, bed_size: Vector2i = Vector2i(3, 3), inventory_settings: Resource = preload("res://config/initial_inventory.tres")) -> void:
	assert(dimensions.x > 0 and dimensions.y > 0 and cell_size > 0)
	assert(bed_size.x > 0 and bed_size.y > 0)
	for item in inventory_settings.items:
		if item.crop != null:
			_crops_by_seed[item.id] = item.crop
	size = dimensions
	tile_size = cell_size
	var actual_bed := bed_size.min(size)
	var center: Vector2i = size / 2
	bed_rect = Rect2i(center - actual_bed / 2, actual_bed)
	var pixel := cell_size / 32.0
	var world := Rect2(Vector2.ZERO, Vector2(size) * cell_size)
	var site := Rect2(Vector2(26 * pixel, world.end.y - 166 * pixel), Vector2(144, 130) * pixel)
	if world.encloses(site.grow(12 * pixel)) and not site.grow(cell_size).intersects(fence_rect()):
		shop_bounds = site
		shop_door = site.position + Vector2(50, 127) * pixel
		var base := Rect2(site.position + Vector2(24, 78) * pixel, Vector2(110, 35) * pixel)
		var corners := [base.position, Vector2(base.end.x, base.position.y), base.end, Vector2(base.position.x, base.end.y)]
		for i in range(4):
			_shop_walls.append(PackedVector2Array([corners[i], corners[(i + 1) % 4]]))

func at_shop_door(foot: Vector2) -> bool:
	var pixel := tile_size / 32.0
	return shop_bounds.has_area() and Rect2(shop_door - Vector2(19, 13) * pixel, Vector2(38, 32) * pixel).has_point(foot)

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

func fertilize(cell: Vector2i) -> bool:
	if not can_fertilize(cell):
		return false
	_fertilized_cells[cell] = true
	tile_updated.emit(cell)
	return true

func planted_seed(cell: Vector2i) -> String:
	return _planted_cells.get(cell, "")

func planted_crop(cell: Vector2i) -> Resource:
	return _crops_by_seed.get(planted_seed(cell))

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
		var rate := FERTILIZED_GROWTH_RATE if is_fertilized(cell) else 1.0
		var next := minf(elapsed + delta * rate, crop.growth_seconds)
		_growth_elapsed[cell] = next
		var previous_stage: int = crop.stage_at(elapsed)
		var next_stage: int = crop.stage_at(next)
		if next_stage != previous_stage:
			tile_updated.emit(cell)
			if previous_stage < crop.Stage.SPROUT and next_stage >= crop.Stage.SPROUT and next_stage < crop.Stage.MATURE:
				crop_sprouted.emit(cell)

func can_harvest(cell: Vector2i) -> bool:
	var crop := planted_crop(cell)
	return crop != null and growth_stage(cell) == crop.Stage.MATURE

func harvest(cell: Vector2i) -> bool:
	if not can_harvest(cell):
		return false
	_planted_cells.erase(cell)
	_growth_elapsed.erase(cell)
	_watered_cells.erase(cell)
	_fertilized_cells.erase(cell)
	tile_updated.emit(cell)
	return true

func surface_at(cell: Vector2i) -> Surface:
	if not contains(cell):
		return Surface.GRASS
	if is_farmland(cell):
		return Surface.TILLED if _tilled_cells.has(cell) else Surface.SOIL
	# 남쪽 출입구에서 시작해 두 칸 폭으로 완만하게 왼쪽으로 굽는 오솔길.
	var south := cell.y - bed_rect.end.y
	if south < 0:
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
