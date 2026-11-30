extends RefCounted

signal tile_updated(cell: Vector2i)

enum Surface { GRASS, SOIL, TILLED }

# 20×12 원화에서 각 행의 흙길 시작·끝(포함). 설정 크기에 맞춰 같은 윤곽을 사용한다.
const CLEARING_SPANS := [
	Vector2i(15, 15), Vector2i(14, 15), Vector2i(13, 15), Vector2i(10, 16),
	Vector2i(7, 17), Vector2i(5, 18), Vector2i(4, 18), Vector2i(5, 17),
	Vector2i(4, 15), Vector2i(3, 12), Vector2i(2, 7), Vector2i(2, 4),
]

var size: Vector2i
var tile_size: int
var bed_rect: Rect2i
var _tilled_cells: Dictionary[Vector2i, bool] = {}

func _init(dimensions: Vector2i, cell_size: int, bed_size: Vector2i = Vector2i(3, 3)) -> void:
	assert(dimensions.x > 0 and dimensions.y > 0 and cell_size > 0)
	assert(bed_size.x > 0 and bed_size.y > 0)
	size = dimensions
	tile_size = cell_size
	var actual_bed := bed_size.min(size)
	var center: Vector2i = size / 2
	bed_rect = Rect2i(center - actual_bed / 2, actual_bed)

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

func surface_at(cell: Vector2i) -> Surface:
	if not contains(cell):
		return Surface.GRASS
	if is_farmland(cell):
		return Surface.TILLED if _tilled_cells.has(cell) else Surface.SOIL
	var row: Vector2i = CLEARING_SPANS[cell.y * CLEARING_SPANS.size() / size.y]
	var x := cell.x * 20 / size.x
	return Surface.SOIL if x >= row.x and x <= row.y else Surface.GRASS

func contains(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < size.x and cell.y < size.y

func cell_center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * tile_size

func cell_at(local_position: Vector2) -> Vector2i:
	return Vector2i((local_position / tile_size).floor())
