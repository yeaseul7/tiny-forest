extends Node2D

const MARKER := preload("res://features/farm/pesticide_marker.tscn")
const Marker := preload("res://features/farm/pesticide_marker.gd")
var grid: RefCounted
var markers: Dictionary[Vector2i, Marker] = {}

func configure(model: RefCounted) -> void:
	grid = model
	grid.tile_updated.connect(_sync_cell)
	grid.boundary_changed.connect(_sync_all)
	_sync_all()

func _sync_all() -> void:
	# 같은 밭에 저장을 복원하면 보호가 사라진 칸도 함께 정리한다.
	for cell: Vector2i in markers.keys():
		_sync_cell(cell)
	for cell: Vector2i in grid.pesticide_cells():
		_sync_cell(cell)

func _sync_cell(cell: Vector2i) -> void:
	var left: float = grid.pesticide_seconds(cell)
	var marker: Marker = markers.get(cell)
	if left <= 0.0:
		if marker != null:
			markers.erase(cell)
			marker.free()
	elif marker == null:
		marker = MARKER.instantiate()
		add_child(marker)
		markers[cell] = marker
		marker.scale = Vector2.ONE * grid.tile_size / 32.0
		marker.position = (grid.cell_center(cell) + Vector2(9, -15) * marker.scale).round()
		marker.present(left)

func present(placement: Node, work_cell: Vector2i) -> void:
	if markers.is_empty() or not is_visible_in_tree():
		return
	var target := work_cell
	if placement.using_mouse():
		target = grid.cell_at(placement.pointer_in_farm()) if placement.pointer_over_field() else Vector2i(-1, -1)
	elif target == Vector2i(-1, -1):
		target = placement.target_cell()
	for cell in markers:
		markers[cell].present(grid.pesticide_seconds(cell), cell == target)
