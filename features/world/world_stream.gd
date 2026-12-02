extends Node2D

var chunk_size: int
var tree_spacing: int
const BUILD_BUDGET_USEC := 1400
const SHADE_STEPS := 16
const UNSET := Vector2i(-100, -100)

class Chunk extends Node2D:
	var ground := TileMapLayer.new()
	var details := TileMapLayer.new()
	var tree_cells: Array[Vector2i] = []
	var props: Array[Sprite2D] = []
	var rows := 0

var chunks: Dictionary[Vector2i, Chunk] = {}
var _queue: Array[Vector2i] = []
var _center := UNSET
var _ahead := UNSET
var _visible_chunks := Rect2i()
var _grid: RefCounted
var _view: Node2D
var _tiles := TileSet.new()
var _last_depth := INF

func configure(grid: RefCounted, view: Node2D) -> void:
	_grid = grid
	chunk_size = grid.layout.chunk_size
	tree_spacing = grid.layout.canopy_spacing
	_view = view
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	y_sort_enabled = true
	var art: Resource = view.art
	_tiles.tile_size = Vector2i.ONE * roundi(32 * art.terrain_density)
	_add_atlas(art.terrain, 4)
	_add_atlas(art.meadow_details, 6)
	update_focus(grid.cell_center(grid.bed_rect.get_center()), Vector2.ZERO)

func _add_atlas(texture: Texture2D, columns: int) -> void:
	var atlas := TileSetAtlasSource.new()
	atlas.texture = texture
	atlas.texture_region_size = _tiles.tile_size
	_tiles.add_source(atlas)
	for x in columns:
		var coords := Vector2i(x, 0)
		atlas.create_tile(coords)
		for shade in range(1, SHADE_STEPS):
			atlas.create_alternative_tile(coords, shade)
			atlas.get_tile_data(coords, shade).modulate = _shade_color(shade)

func _shade_color(shade: int) -> Color:
	var light: float = 1.0 - _grid.layout.edge_darkness * shade / (SHADE_STEPS - 1)
	return Color(light, light, light, 1)

func update_focus(foot: Vector2, direction: Vector2) -> void:
	var cell: Vector2i = _grid.cell_at(foot)
	var center := cell / chunk_size
	var projected := cell + Vector2i((direction.normalized() * (chunk_size * 0.5)).round())
	var ahead := projected.clamp(Vector2i.ZERO, _grid.size - Vector2i.ONE) / chunk_size
	# 카메라 보간 또는 창 크기 변경 중에도 실제 보이는 청크를 먼저 준비한다.
	var canvas := _view.get_global_transform_with_canvas().affine_inverse()
	var visible_world: Rect2 = canvas * get_viewport_rect()
	var first: Vector2i = _grid.cell_at(visible_world.position)
	var last: Vector2i = _grid.cell_at(visible_world.end - Vector2(0.001, 0.001))
	var cells := Rect2i(first, last - first + Vector2i.ONE).intersection(Rect2i(Vector2i.ZERO, _grid.size))
	var visible_keys := Rect2i()
	if cells.has_area():
		var first_key := cells.position / chunk_size
		visible_keys = Rect2i(first_key, (cells.end - Vector2i.ONE) / chunk_size - first_key + Vector2i.ONE)
	var home_visible: bool = _grid.home.has_point(cell) or _grid.home.intersects(cells.grow(4))
	if _view.visible != home_visible:
		_grid.set_home_trees_loaded(home_visible)
		_view.set_home_loaded(home_visible)
	if center != _center or ahead != _ahead or visible_keys != _visible_chunks:
		var jump := _center == UNSET
		if _center != UNSET:
			var distance := (center - _center).abs()
			jump = maxi(distance.x, distance.y) > 1
		_center = center
		_ahead = ahead
		_visible_chunks = visible_keys
		_plan(center, ahead)
		while not _queue.is_empty() and (jump or visible_keys.has_point(_queue.front())):
			_build_rows(_queue.front(), chunk_size)
	var until := Time.get_ticks_usec() + BUILD_BUDGET_USEC
	while not _queue.is_empty() and Time.get_ticks_usec() < until:
		_build_rows(_queue.front(), 2)
	if _last_depth != foot.y:
		_last_depth = foot.y
		for chunk: Chunk in chunks.values():
			if chunk.is_inside_tree():
				_sort_props(chunk, foot.y)

func _plan(center: Vector2i, ahead: Vector2i) -> void:
	var valid := Rect2i(Vector2i.ZERO, Vector2i((Vector2(_grid.size) / chunk_size).ceil()))
	var wanted: Dictionary[Vector2i, bool] = {}
	for y in range(_visible_chunks.position.y, _visible_chunks.end.y):
		for x in range(_visible_chunks.position.x, _visible_chunks.end.x):
			wanted[Vector2i(x, y)] = true
	for focus: Vector2i in [center, ahead]:
		for y in range(focus.y - 1, focus.y + 2):
			for x in range(focus.x - 1, focus.x + 2):
				var key := Vector2i(x, y)
				if valid.has_point(key):
					wanted[key] = true
	for key: Vector2i in chunks.keys():
		if not wanted.has(key):
			_unload(key)
	_queue.clear()
	for key: Vector2i in wanted:
		if not chunks.has(key) or not chunks[key].is_inside_tree():
			_queue.append(key)
	_queue.sort_custom(func(a: Vector2i, b: Vector2i):
		if _visible_chunks.has_point(a) != _visible_chunks.has_point(b):
			return _visible_chunks.has_point(a)
		return a.distance_squared_to(center) < b.distance_squared_to(center))

func _new_chunk(key: Vector2i) -> Chunk:
	var chunk := Chunk.new()
	chunk.name = "Chunk_%d_%d" % [key.x, key.y]
	chunk.y_sort_enabled = true
	for layer: TileMapLayer in [chunk.ground, chunk.details]:
		layer.tile_set = _tiles
		layer.scale = Vector2.ONE * _grid.tile_size / _tiles.tile_size.x
		layer.self_modulate = _view.art.background_tint
		layer.collision_enabled = false
		layer.navigation_enabled = false
		chunk.add_child(layer)
	chunk.ground.z_index = -4
	chunk.details.z_index = -2
	chunks[key] = chunk
	return chunk

func _build_rows(key: Vector2i, count: int) -> void:
	var chunk: Chunk = chunks.get(key)
	if chunk == null:
		chunk = _new_chunk(key)
	var base := key * chunk_size
	var height := mini(chunk_size, _grid.size.y - base.y)
	var end := mini(height, chunk.rows + count)
	for y in range(base.y + chunk.rows, base.y + end):
		for x in range(base.x, mini(base.x + chunk_size, _grid.size.x)):
			_fill_cell(chunk, Vector2i(x, y))
	chunk.rows = end
	if end == height:
		_add_trails(chunk, key)
		for tree in chunk.props:
			if _grid.register_tree(tree.position, int(tree.region_rect.position.x > 0)):
				var cell: Vector2i = _grid.cell_at(tree.position)
				chunk.tree_cells.append(cell)
				_view.forest_trees[cell] = tree
			else:
				_view.FallingTree.set_stump(tree, _grid.tile_size / 32.0)
		add_child(chunk)
		_sort_props(chunk, _last_depth)
		_queue.pop_front()

func _edge_at(point: Vector2) -> float:
	var rim := point.min(Vector2(_grid.size) - point)
	return 1.0 - smoothstep(0.5, minf(_grid.size.x, _grid.size.y) * _grid.layout.edge_fade_width, minf(rim.x, rim.y))

func _grove_at(point: Vector2, edge: float) -> float:
	var noise: float = _grid.woodland_noise.get_noise_2d(point.x, point.y)
	var grove := smoothstep(-0.28, 0.42, noise + edge * 0.36)
	var radius: Vector2 = Vector2(_grid.size) * _grid.layout.clearing_radius
	for center: Vector2 in _grid.layout.clearings:
		var distance := ((point - center * Vector2(_grid.size)) / radius).length()
		grove *= smoothstep(0.85, 1.5, distance + noise * 0.22)
	return grove

func _tree_chance(bits: int) -> float:
	return float((bits >> 2) & 4095) / 4096.0

func _tree_foot(cell: Vector2i, bits: int) -> Vector2:
	var jitter := Vector2(((bits >> 14) & 15) - 7, ((bits >> 18) & 15) - 7) / 24.0
	return ((Vector2(cell) + Vector2(0.5, 0.5) + jitter) * _grid.tile_size).round()

func _has_tree_candidate(chance: float, grove: float, edge: float) -> bool:
	return chance < grove * (0.084 + edge * 0.085)

func _has_canopy_space(cell: Vector2i, foot: Vector2, priority: int) -> bool:
	# 다른 청크와 벌목된 자리도 원래 후보로 비교해야 재방문 순서가 숲을 바꾸지 않는다.
	var distance_squared := pow(tree_spacing * _grid.tile_size, 2)
	for y in range(maxi(0, cell.y - tree_spacing), mini(_grid.size.y, cell.y + tree_spacing + 1)):
		for x in range(maxi(0, cell.x - tree_spacing), mini(_grid.size.x, cell.x + tree_spacing + 1)):
			var other := Vector2i(x, y)
			var bits := hash(Vector3i(x, y, _grid.world_seed))
			if bits < priority or (bits == priority and other <= cell):
				continue
			if foot.distance_squared_to(_tree_foot(other, bits)) >= distance_squared:
				continue
			var point := Vector2(other) + Vector2(0.5, 0.5)
			var edge := _edge_at(point)
			if _has_tree_candidate(_tree_chance(bits), _grove_at(point, edge), edge):
				if not _grid.home.grow(2).has_point(other) and not _grid.near_trail(point, 1.65):
					return false
	return true

func _fill_cell(chunk: Chunk, cell: Vector2i) -> void:
	var edge := _edge_at(Vector2(cell) + Vector2(0.5, 0.5))
	var shade := roundi(edge * (SHADE_STEPS - 1))
	var bits := hash(Vector3i(cell.x, cell.y, _grid.world_seed))
	chunk.ground.set_cell(cell, 0, Vector2i(bits % 4, 0), shade)
	if _grid.home.has_point(cell):
		return
	var point := Vector2(cell) + Vector2(0.5, 0.5)
	if _grid.near_trail(point, 1.65):
		return
	var grove := _grove_at(point, edge)
	var chance := _tree_chance(bits)
	if _has_tree_candidate(chance, grove, edge):
		var foot := _tree_foot(cell, bits)
		if _grid.home.grow(2).has_point(cell) or not _has_canopy_space(cell, foot, bits):
			return
		var sprite := Sprite2D.new()
		sprite.texture = _view.art.trees
		sprite.region_enabled = true
		sprite.region_rect = _view.art.source_region(sprite.texture, Rect2(96 * ((bits >> 23) & 1), 0, 96, 112))
		sprite.centered = false
		sprite.offset = Vector2(-48, -102) * _view.art.structure_density
		sprite.scale = Vector2.ONE * _grid.tile_size / (32 * _view.art.structure_density)
		sprite.self_modulate = _view.art.tree_tint * _view.art.background_tint * _shade_color(shade)
		sprite.position = foot
		chunk.add_child(sprite)
		chunk.props.append(sprite)
	elif ((bits >> 16) & 255) < 65:
		var kind := (bits >> 24) % 4
		if chance < grove * 0.48:
			kind = 4 + (kind % 2)
		chunk.details.set_cell(cell, 1, Vector2i(kind, 0), shade)

func _add_trails(chunk: Chunk, key: Vector2i) -> void:
	for route in 3:
		var horizontal := route == 1
		var start := (key.x if horizontal else key.y) * chunk_size
		var end := mini(start + chunk_size, _grid.size.x if horizontal else _grid.size.y)
		if route == 0:
			start = maxi(start, _grid.home.end.y)
		var points := PackedVector2Array()
		for step in range(start, end):
			var a: Vector2 = _grid.trail_point(route, step)
			var b: Vector2 = _grid.trail_point(route, step + 1)
			if Vector2i(((a + b) * 0.5).floor()) / chunk_size == key:
				if points.is_empty():
					points.append(a * _grid.tile_size)
				points.append(b * _grid.tile_size)
			elif not points.is_empty():
				_add_trail_line(chunk, points)
				points = PackedVector2Array()
		if not points.is_empty():
			_add_trail_line(chunk, points)

func _add_trail_line(chunk: Chunk, points: PackedVector2Array) -> void:
	var line := Line2D.new()
	line.points = points
	line.texture = _view.art.footpath
	line.texture_mode = Line2D.LINE_TEXTURE_TILE
	line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	line.width = _grid.tile_size * 0.9
	var gradient := Gradient.new()
	for idx in 2:
		var pos: Vector2 = points[0 if idx == 0 else -1] / _grid.tile_size
		var darkness := _edge_at(pos)
		gradient.set_color(idx, _view.art.background_tint * _shade_color(roundi(darkness * (SHADE_STEPS - 1))))
	line.gradient = gradient
	line.z_index = -3
	chunk.add_child(line)

func _sort_props(chunk: Chunk, foot_y: float) -> void:
	for sprite in chunk.props:
		if is_instance_valid(sprite):
			sprite.z_index = 4 if sprite.position.y > foot_y else 0

func _unload(key: Vector2i) -> void:
	var chunk := chunks[key]
	for cell in chunk.tree_cells:
		_view.forget_forest_tree(cell)
		_grid.unload_tree(cell)
	chunks.erase(key)
	chunk.free()

func _exit_tree() -> void:
	# 완성 전 노드는 트리 밖에서 만들므로 부모가 자동 해제하지 않는다.
	for chunk: Chunk in chunks.values():
		if chunk.get_parent() == null:
			chunk.free()
