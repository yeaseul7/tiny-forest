extends Node2D

const TERRAIN = preload("res://assets/terrain/terrain.png")
const TILLED = preload("res://assets/terrain/tilled_connected.png")
const UNTILLED = preload("res://assets/terrain/untilled.png")
const BOUNDARIES = preload("res://assets/terrain/grass_soil.png")
const GRASS_CORNERS = preload("res://assets/terrain/grass_corners.png")
const TREES = preload("res://assets/terrain/woodland_trees.png")
const FENCE = preload("res://assets/terrain/wooden_fence.png")
# 20×12 기준 원화의 줄기 밑 좌표. 먼 나무부터 그린다.
const TREE_FEET := [Vector2i(559, 104), Vector2i(68, 109), Vector2i(125, 134)]
const TransitionLayout = preload("res://assets/terrain/transition_layout.gd")
const NEIGHBORS = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT,
	Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]

var grid: RefCounted
var _scenery: Array[Sprite2D] = []
var fence_bounds: Rect2
var bed_rect: Rect2i:
	get: return grid.bed_rect

func _ready() -> void:
	get_viewport().size_changed.connect(queue_redraw)

func configure(farm_grid: RefCounted) -> void:
	if grid != null:
		grid.tile_updated.disconnect(_on_tile_updated)
	grid = farm_grid
	grid.tile_updated.connect(_on_tile_updated)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for sprite in _scenery:
		sprite.free()
	_scenery.clear()
	var world_size: Vector2 = Vector2(grid.size) * grid.tile_size
	var bed := Rect2(Vector2(bed_rect.position) * grid.tile_size, Vector2(bed_rect.size) * grid.tile_size)
	var pixel_scale: float = grid.tile_size / 32.0
	for i in range(TREE_FEET.size()):
		var foot := (Vector2(TREE_FEET[i]) * world_size / Vector2(640, 384)).round()
		var bounds := Rect2(foot - Vector2(48, 102) * pixel_scale, Vector2(96, 112) * pixel_scale)
		if bounds.intersects(bed) or not Rect2(Vector2.ZERO, world_size).encloses(bounds):
			continue
		_add_scenery(TREES, Rect2(96 * (i % 2), 0, 96, 112), foot / pixel_scale, Vector2(-48, -102))
	fence_bounds = bed
	_add_fence()
	queue_redraw()

func _add_scenery(texture: Texture2D, region: Rect2, foot: Vector2, offset: Vector2) -> void:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.region_enabled = true
	sprite.region_rect = region
	sprite.centered = false
	sprite.offset = offset
	sprite.scale = Vector2.ONE * grid.tile_size / 32.0
	sprite.position = foot * sprite.scale
	add_child(sprite)
	_scenery.append(sprite)
	if texture == FENCE:
		fence_bounds = fence_bounds.merge(sprite.transform * sprite.get_rect())

func _add_fence() -> void:
	var start := Vector2(bed_rect.position * 32) - Vector2(12, 8)
	var span := Vector2(bed_rect.size * 32) + Vector2(24, 26)
	var columns := maxi(3, bed_rect.size.x | 1)
	var rows := maxi(2, bed_rect.size.y)
	var step := span / Vector2(columns, rows)
	for row in range(rows + 1):
		for col in range(columns + 1):
			var side := col == 0 or col == columns
			var end := row == 0 or row == rows
			if not (side or end):
				continue
			var p := (start + Vector2(col, row) * step).round()
			# 남쪽 중앙의 두 기둥 사이는 출입구로 비워 둔다.
			if end and col < columns and not (row == rows and col == columns / 2):
				var width := roundf(start.x + (col + 1) * step.x) - p.x
				_add_scenery(FENCE, Rect2(0, 0, width, 16), p, Vector2(0, -16))
			if side and row < rows:
				var height := roundf(start.y + (row + 1) * step.y) - p.y
				_add_scenery(FENCE, Rect2(0, 16, 8, height), p, Vector2(-3, -12))
			_add_scenery(FENCE, Rect2(12, 18, 16, 24), p, Vector2(-6, -20))

func update_scenery_depth(player_y: float) -> void:
	for sprite in _scenery:
		sprite.z_index = 4 if player_y < sprite.position.y else 0

func _on_tile_updated(_cell: Vector2i) -> void:
	queue_redraw()

func surface_at(cell: Vector2i) -> int:
	if grid.contains(cell):
		return grid.surface_at(cell)
	# 화면 여백으로 나가는 길만 이어 그린다. 이동·경작 범위는 모델이 결정한다.
	var edge := Vector2i(cell.x, clampi(cell.y, 0, grid.size.y - 1))
	return 0 if grid.is_farmland(edge) else grid.surface_at(edge)

func tilled_neighbor_mask(cell: Vector2i) -> int:
	var mask := 0
	for index in range(4):
		if surface_at(cell + NEIGHBORS[index]) == 2:
			mask |= 1 << index
	return mask

func grass_neighbor_mask(cell: Vector2i) -> int:
	var mask := 0
	for index in range(NEIGHBORS.size()):
		if surface_at(cell + NEIGHBORS[index]) == 0:
			mask |= 1 << index
	return mask

func _draw() -> void:
	if grid == null:
		return
	var to_local_space := get_global_transform_with_canvas().affine_inverse()
	var first: Vector2i = grid.cell_at(to_local_space * Vector2.ZERO)
	var last: Vector2i = grid.cell_at(to_local_space * get_viewport_rect().end)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			var tile := Rect2(Vector2(cell) * grid.tile_size, Vector2.ONE * grid.tile_size)
			var surface := surface_at(cell)
			# 좌표 해시로 고정 배치해 4칸 주기의 반복과 재그리기 시 무늬 변화를 피한다.
			var noise := ((x * 73856093) ^ (y * 19349663)) & 0x7fffffff
			noise = (noise ^ (noise >> 13)) * 1274126177
			noise ^= noise >> 16
			var variant := posmod(noise, 8)
			if surface == 2:
				draw_texture_rect_region(TILLED, tile, Rect2(variant * 32, tilled_neighbor_mask(cell) * 32, 32, 32))
				continue
			if grid.is_farmland(cell):
				draw_texture_rect_region(UNTILLED, tile, Rect2((variant % 4) * 32, 0, 32, 32))
				draw_line(tile.position, tile.position + Vector2(tile.size.x, 0), Color("986e4e"))
				draw_line(tile.position, tile.position + Vector2(0, tile.size.y), Color("986e4e"))
				continue
			if surface == 0:
				var mask := grass_neighbor_mask(cell)
				if mask != 255:
					var index: int = TransitionLayout.INDEX_BY_MASK[mask]
					draw_texture_rect_region(BOUNDARIES, tile, Rect2(Vector2(index % 8, index / 8) * 32, Vector2(32, 32)))
					continue
			var column := variant if variant < 4 else 0
			draw_texture_rect_region(TERRAIN, tile, Rect2(column * 32, surface * 32, 32, 32))
			if surface == 1:
				var mask := grass_neighbor_mask(cell)
				for corner in range(4):
					var sides: int = [9, 3, 12, 6][corner]
					if (mask & sides) == sides:
						var quadrant := Vector2(corner % 2, corner / 2)
						var half_tile := tile.size / 2
						draw_texture_rect_region(GRASS_CORNERS, Rect2(tile.position + quadrant * half_tile, half_tile), Rect2(quadrant * 16, Vector2(16, 16)))
