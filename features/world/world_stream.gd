extends Node2D

const ObjectLight := preload("res://features/farm/object_light.gd")
const GroundShadow := preload("res://features/farm/ground_shadow.gd")

var chunk_size: int
var tree_spacing: int
const BUILD_BUDGET_USEC := 1400
const NatureRules := preload("res://config/art/undergrowth_rules.gd")
const UNSET := Vector2i(-100, -100)

class Chunk extends Node2D:
	var ground := TileMapLayer.new()
	var details := TileMapLayer.new()
	# 값은 지형 종류와 길가·숲 가장자리 표시를 담는다. 시야 밖에서는 청크와 함께 해제한다.
	var cover_sites: Dictionary[Vector2i, int] = {}
	var cover_types: Dictionary[Vector2i, int] = {}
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
var _ground_material: ShaderMaterial
var _tiles := TileSet.new()
var _native_neighbors: Dictionary[Vector2i, Dictionary] = {}
var _original_home_trees: Dictionary[Vector2i, Vector2] = {}
var _east_groves: Dictionary[Vector2i, int] = {}
var _east_understory: Dictionary[Vector2i, int] = {}

var _couple_tree_clearance := Rect2i()
var _wild_tree_exclusion := Rect2i()
var _reserved_cells := {}

func configure(grid: RefCounted, view: Node2D, reserved := {}) -> void:
	_grid = grid
	chunk_size = grid.layout.chunk_size
	tree_spacing = grid.layout.canopy_spacing
	_view = view
	view.season_art_changed.connect(_refresh_season)
	view.cover_obstacles_changed.connect(_refresh_clearance)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	y_sort_enabled = true
	var art: Resource = view.art
	if grid.layout.generation >= 2:
		_ground_material = ShaderMaterial.new()
		_ground_material.shader = preload("res://config/art/meadow_ground.gdshader")
		_ground_material.set_shader_parameter("soil_atlas", art.terrain)
		_ground_material.set_shader_parameter("tile_size", float(grid.tile_size))
		var hall_yard: Rect2 = grid.village_hall.yard
		if hall_yard.has_area():
			var origin := hall_yard.position / float(grid.tile_size)
			var extent := hall_yard.size / float(grid.tile_size)
			_ground_material.set_shader_parameter("hall_yard", Vector4(origin.x, origin.y, extent.x, extent.y))
		if grid.farm_meadow.has_area():
			_ground_material.set_shader_parameter("landscape", true)
			var workyard_offset := Vector2(2, 0) if grid.layout.generation >= 8 else Vector2(-1.35, 0.75)
			_ground_material.set_shader_parameter("workyard", grid.woody_door / grid.tile_size + workyard_offset)
			_ground_material.set_shader_parameter("garden", grid.headman_door / grid.tile_size + Vector2(0.6, 0.85))
	if grid.layout.generation >= 8:
		grid.cabin_moved.connect(_refresh_tent_yard)
		_refresh_tent_yard()
	else:
		view.set_rim_ground_material(_ground_material)
	_tiles.tile_size = Vector2i.ONE * roundi(32 * art.terrain_density)
	_add_atlas(0, art.terrain, 4)
	_add_atlas(1, art.meadow_details, 6)
	_add_atlas(NatureRules.ROCK_ATLAS, art.mossy_rock, 1)
	if art.spring_flowers != null:
		_add_atlas(2, art.spring_flowers, 4)
	_original_home_trees.assign(grid.tree_feet)
	_wild_tree_exclusion = grid.home if grid.layout.generation >= 8 else grid.home.grow(2)
	_reserved_cells = reserved.duplicate()
	_couple_tree_clearance = grid.couple_home.lot.grow_side(SIDE_BOTTOM, 2)
	_place_east_groves(reserved)
	_place_east_understory()

func _refresh_tent_yard() -> void:
	var bounds := Rect2()
	if _grid.cabin_lot.has_area():
		# 문 앞 두 칸을 중심으로 말뚝 아래와 진입길의 첫 굽이까지 흙을 잇는다.
		bounds = Rect2(_grid.cabin_front(_grid.cabin_lot.position)).grow_individual(0.34, 0.38, 0.34, 0.18)
	_ground_material.set_shader_parameter("tent_yard", Vector4(bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y))
	_view.set_rim_ground_material(_ground_material)

func _place_east_groves(reserved: Dictionary) -> void:
	var origin := Vector2i(_grid.home.end.x, _grid.home.position.y)
	var occupied := _original_home_trees.values()
	var spacing_squared := float(_grid.tile_size * _grid.layout.village_grove_spacing) ** 2
	for entry: Vector3i in _grid.layout.east_groves:
		var cell := origin + Vector2i(entry.x, entry.y)
		if not _grid.contains(cell) or reserved.has(cell) or _grid.regrown_trees.has(cell) or _grid.is_shop_clearing(cell) or _grid.grandmother_home.blocks_tree(cell) or _couple_tree_clearance.has_point(cell):
			continue
		var foot := _tree_foot(cell, hash(Vector3i(cell.x, cell.y, _grid.world_seed)))
		if _grid.near_trail(Vector2(cell) + Vector2(0.5, 0.5), 1.65) or _grid.near_trail(foot / _grid.tile_size, 1.65):
			continue
		if occupied.any(func(other: Vector2) -> bool: return foot.distance_squared_to(other) < spacing_squared):
			continue
		_east_groves[cell] = entry.z
		occupied.append(foot)

func _place_east_understory() -> void:
	for tree_cell in _east_groves:
		var tree_bits := hash(Vector3i(tree_cell.x, tree_cell.y, _grid.world_seed ^ 0x2C15))
		# 나무마다 식생이 다닥다닥 모이는 방향을 달리하고 옆에는 빈틈을 남긴다.
		var pocket: Vector2i = tree_cell + [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN][tree_bits % 4]
		for y in range(pocket.y - 2, pocket.y + 3):
			for x in range(pocket.x - 2, pocket.x + 3):
				var cell := Vector2i(x, y)
				var distance := cell.distance_squared_to(pocket)
				if distance > 5 or not _grid.contains(cell) or _grid.home.has_point(cell) or _east_groves.has(cell):
					continue
				var point := Vector2(cell) + Vector2(0.5, 0.5)
				if _grid.near_trail(point, 1.65) or _view.cover_blocked(cell):
					continue
				var bits := hash(Vector3i(x, y, _grid.world_seed ^ 0x6F4B))
				if bits % 100 >= (76 if distance <= 2 else 31):
					continue
				var kind := (bits >> 8) % 10
				var index := NatureRules.SHORT_GRASS
				if kind < 3:
					index = NatureRules.BUSHES + (bits >> 13) % 2
				elif kind < 6:
					index = NatureRules.FLOWERS + (bits >> 13) % 4
				_east_understory[cell] = index

func _refresh_season() -> void:
	var art: Resource = _view.art
	# 모든 로드 단계가 같은 TileSet을 참조하므로 셀과 청크를 다시 만들 필요가 없다.
	if _ground_material != null:
		_ground_material.set_shader_parameter("soil_atlas", art.terrain)
	_tiles.get_source(0).texture = art.terrain
	_tiles.get_source(1).texture = art.meadow_details
	if _tiles.has_source(2):
		_tiles.get_source(2).texture = art.spring_flowers
	for chunk: Chunk in chunks.values():
		for cell: Vector2i in chunk.cover_sites:
			_choose_cover(chunk, cell)
		for tree: Sprite2D in chunk.props:
			_view.refresh_tree_texture(tree, _grid.cell_at(tree.position))
		for node in chunk.get_children():
			if node is Line2D:
				node.texture = art.footpath

func _add_atlas(id: int, texture: Texture2D, columns: int, rows := 1) -> void:
	var atlas := TileSetAtlasSource.new()
	atlas.texture = texture
	atlas.texture_region_size = _tiles.tile_size
	_tiles.add_source(atlas, id)
	for y in rows:
		for x in columns:
			atlas.create_tile(Vector2i(x, y))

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
	# 숲 가장자리에서 방향을 바꿔도 같은 마을을 연달아 해제·재구성하지 않는다.
	var home_margin := 7 if _view.visible else 4
	var home_visible: bool = _grid.home.has_point(cell) or _grid.home.intersects(cells.grow(home_margin))
	var shop_visible: bool = _grid.shop_bounds.has_area() and visible_world.intersects(_grid.shop_bounds.grow(_grid.tile_size * 2))
	home_visible = home_visible or shop_visible or _grid.village_hall.lot.intersects(cells) or _grid.grandmother_home.lot.intersects(cells)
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
	chunk.ground.material = _ground_material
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
		for cell: Vector2i in _grid.regrown_trees:
			if cell / chunk_size == key:
				_make_tree(chunk, cell, _grid.cell_center(cell), _grid.regrown_trees[cell])
		for tree in chunk.props:
			_activate_tree(chunk, tree)
		add_child(chunk)
		_queue.pop_front()

func _forest_edge_weight(point: Vector2) -> float:
	var rim := point.min(Vector2(_grid.size) - point)
	return 1.0 - smoothstep(0.5, minf(_grid.size.x, _grid.size.y) * _grid.layout.forest_edge_width, minf(rim.x, rim.y))

func _grove_at(point: Vector2, edge: float) -> float:
	var noise: float = _grid.woodland_noise.get_noise_2d(point.x, point.y)
	var grove := lerpf(_grid.layout.minimum_grove_weight, 1.0, smoothstep(-0.28, 0.42, noise + edge * 0.36))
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
	return chance < grove * (0.084 + edge * 0.085) * _grid.layout.tree_density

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
			var edge := _forest_edge_weight(point)
			if _has_tree_candidate(_tree_chance(bits), _grove_at(point, edge), edge):
				if not _wild_tree_exclusion.has_point(other) and not _grid.near_trail(point, 1.65):
					return false
	return true

func _tree_bounds(foot: Vector2) -> Rect2:
	var pixel: float = _grid.tile_size / 32.0
	return Rect2(foot - Vector2(48, 102) * pixel, Vector2(96, 112) * pixel)

# 처음 방문하지 않은 청크도 실제 생성 때와 같은 위치를 돌려준다.
func _native_foot(cell: Vector2i, bits: int) -> Vector2:
	if _grid.common_field.reserved(cell) or _reserved_cells.has(cell) or _grid.regrown_trees.has(cell) or _grid.grandmother_home.blocks_tree(cell) or _couple_tree_clearance.has_point(cell) or _grid.village_paths.hall_cells.has(cell) or _grid.village_hall.lot.has_point(cell) or _grid.village_hall.canopy_covers_yard(_tree_foot(cell, bits), _grid.tile_size / 32.0):
		return Vector2.INF
	if _east_groves.has(cell):
		return _tree_foot(cell, bits)
	if _wild_tree_exclusion.has_point(cell) or _grid.is_shop_clearing(cell):
		return Vector2.INF
	var point := Vector2(cell) + Vector2(0.5, 0.5)
	var edge := _forest_edge_weight(point)
	if _grid.near_trail(point, 1.65) or not _has_tree_candidate(_tree_chance(bits), _grove_at(point, edge), edge):
		return Vector2.INF
	var foot := _tree_foot(cell, bits)
	var spacing_squared := float(tree_spacing * _grid.tile_size) ** 2
	if _grid.layout.generation >= 8 and _grid.home.grow(tree_spacing + 1).has_point(cell):
		for village_foot: Vector2 in _original_home_trees.values():
			if foot.distance_squared_to(village_foot) < spacing_squared:
				return Vector2.INF
	for grove_cell in _east_groves:
		if cell.distance_squared_to(grove_cell) > (tree_spacing + 1) ** 2:
			continue
		var grove_foot := _tree_foot(grove_cell, hash(Vector3i(grove_cell.x, grove_cell.y, _grid.world_seed)))
		if foot.distance_squared_to(grove_foot) < spacing_squared:
			return Vector2.INF
	if _grid.shop_bounds.has_area() and _tree_bounds(foot).intersects(_grid.shop_bounds.grow(_grid.tile_size * 0.5)):
		return Vector2.INF
	return foot if _has_canopy_space(cell, foot, bits) else Vector2.INF

func _make_tree(chunk: Chunk, cell: Vector2i, foot: Vector2, variant: int) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = _view.tree_texture(cell)
	sprite.region_enabled = true
	sprite.region_rect = _view.art.source_region(sprite.texture, Rect2(96 * variant, 0, 96, 112))
	sprite.centered = false
	sprite.offset = Vector2(-48, -102) * _view.art.structure_density
	sprite.scale = Vector2.ONE * _grid.tile_size / (32 * _view.art.structure_density)
	if _east_groves.get(cell, -1) == _grid.tree_definition.art_variant:
		sprite.scale *= 0.84
	sprite.self_modulate = _view.art.tree_tint * _view.art.background_tint
	sprite.position = foot
	ObjectLight.apply(sprite, sprite.get_rect())
	GroundShadow.tree(sprite)
	chunk.add_child(sprite)
	chunk.props.append(sprite)
	# 미리 있던 장식 자리로 나무가 재생된 경우에도 뿌리 한 종류만 남긴다.
	chunk.details.erase_cell(cell)
	return sprite

func _activate_tree(chunk: Chunk, tree: Sprite2D) -> void:
	var cell: Vector2i = _grid.cell_at(tree.position)
	_grid.register_tree(tree.position, int(tree.region_rect.position.x > 0))
	chunk.tree_cells.append(cell)
	_view.forest_trees[cell] = tree

func _has_ground_detail(bits: int) -> bool:
	return ((bits >> 16) & 255) < 65

func _fill_cell(chunk: Chunk, cell: Vector2i) -> void:
	var edge := _forest_edge_weight(Vector2(cell) + Vector2(0.5, 0.5))
	var bits := hash(Vector3i(cell.x, cell.y, _grid.world_seed))
	chunk.ground.set_cell(cell, 0, Vector2i(bits % 4, 0))
	if _grid.grandmother_home.contains(cell) or _grid.couple_home.lot.has_point(cell) or _grid.village_paths.hall_cells.has(cell) or _grid.home.has_point(cell) or _grid.is_shop_clearing(cell) or _grid.village_hall.lot.has_point(cell):
		return
	var point := Vector2(cell) + Vector2(0.5, 0.5)
	if _grid.near_trail(point, 1.65):
		return
	var grove := _grove_at(point, edge)
	var chance := _tree_chance(bits)
	var tree_candidate := _east_groves.has(cell) or _has_tree_candidate(chance, grove, edge)
	if tree_candidate:
		if not _grid.felled_cells.has(cell):
			var foot := _native_foot(cell, bits)
			if foot != Vector2.INF:
				_make_tree(chunk, cell, foot, _east_groves.get(cell, (bits >> 23) & 1))
				return
	if _east_understory.has(cell) or (_has_ground_detail(bits) and not tree_candidate):
		var kind := (bits >> 24) % 4
		var verge: bool = _grid.near_trail(point, 3.1)
		var wooded := chance < grove * 0.48
		chunk.cover_sites[cell] = kind + (4 if verge else 0) + (8 if wooded else 0)
		_choose_cover(chunk, cell)

func _choose_cover(chunk: Chunk, cell: Vector2i) -> void:
	var site := chunk.cover_sites[cell]
	var index: int = _view.nature_index(cell, site & 3, (site & 4) != 0, (site & 8) != 0)
	if _east_understory.has(cell):
		index = _east_understory[cell]
		if NatureRules.source(index) == 2 and not _tiles.has_source(2):
			index = NatureRules.SHORT_GRASS
	chunk.cover_types[cell] = index
	_display_cover(chunk, cell, index)

func _display_cover(chunk: Chunk, cell: Vector2i, index: int, animate_removals := false) -> void:
	if index < 0 or _grid.regrown_trees.has(cell) or _view.cover_blocked(cell):
		if animate_removals and chunk.details.is_visible_in_tree() and chunk.details.get_cell_source_id(cell) >= 0:
			_view.show_cover_removed(chunk.details.to_global(chunk.details.map_to_local(cell)))
		chunk.details.erase_cell(cell)
	else:
		chunk.details.set_cell(cell, NatureRules.source(index), NatureRules.coords(index))

func _refresh_clearance(animate_removals: bool) -> void:
	for chunk: Chunk in chunks.values():
		for cell: Vector2i in chunk.cover_types:
			_display_cover(chunk, cell, chunk.cover_types[cell], animate_removals)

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
				_add_trail_line(chunk, points, route)
				points = PackedVector2Array()
		if not points.is_empty():
			_add_trail_line(chunk, points, route)

func _add_trail_line(chunk: Chunk, points: PackedVector2Array, route: int) -> void:
	var line := Line2D.new()
	line.points = points
	line.texture = _view.art.footpath
	line.texture_mode = Line2D.LINE_TEXTURE_TILE
	line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	line.width = _grid.tile_size * 0.9
	if route == 0 and _grid.uses_east_lane():
		line.width = _grid.tile_size * _grid.layout.main_path_width
		line.material = _view.get_node("Footpath").material
	line.default_color = _view.art.background_tint
	line.z_index = -3
	chunk.add_child(line)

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

# 방문 전후에 같은 숲 나무를 기준으로 주변 채집 자리를 찾는다.
func _standing_tree_foot(cell: Vector2i) -> Vector2:
	if _grid.regrown_trees.has(cell):
		return _grid.cell_center(cell)
	if _grid.felled_cells.has(cell):
		return Vector2.INF
	if _grid.home.has_point(cell):
		return _original_home_trees.get(cell, Vector2.INF)
	return _native_foot(cell, hash(Vector3i(cell.x, cell.y, _grid.world_seed)))

func has_standing_tree(cell: Vector2i) -> bool:
	return _standing_tree_foot(cell) != Vector2.INF

# 청크가 로드되지 않았어도 이 칸을 덮을 수 있는 나무만 실제 원화 범위로 확인한다.
func tree_covers_ground(cell: Vector2i) -> bool:
	var center: Vector2 = _grid.cell_center(cell)
	var bounds := _tree_bounds(Vector2.ZERO).grow(_grid.tile_size * 0.45)
	var first: Vector2i = _grid.cell_at(center - bounds.end).max(Vector2i.ZERO)
	var last: Vector2i = _grid.cell_at(center - bounds.position).min(_grid.size - Vector2i.ONE)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var foot := _standing_tree_foot(Vector2i(x, y))
			if foot != Vector2.INF and bounds.has_point(center - foot):
				return true
	return false

func is_open_grass(cell: Vector2i, bare_ground := false) -> bool:
	var point := Vector2(cell) + Vector2(0.5, 0.5)
	if _grid.grandmother_home.contains(cell) or _grid.village_paths.hall_cells.has(cell) or _grid.village_hall.lot.has_point(cell) or _grid.is_shop_clearing(cell) or _grid.near_trail(point, 1.4):
		return false
	var edge := _forest_edge_weight(point)
	var bits := hash(Vector3i(cell.x, cell.y, _grid.world_seed))
	if bare_ground and _has_ground_detail(bits) and not _grid.near_trail(point, 1.65):
		return false
	return not _has_tree_candidate(_tree_chance(bits), _grove_at(point, edge), edge)

func advance_regrowth(delta: float, player_cell: Vector2i) -> void:
	if delta <= 0.0 or _grid.pending_tree_regrowth.is_empty():
		return
	var camera_rect: Rect2 = get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	var full_chunks: Dictionary[Vector2i, bool] = {}
	for origin: Vector2i in _grid.pending_tree_regrowth.keys():
		_grid.pending_tree_regrowth[origin] -= delta
		if _grid.pending_tree_regrowth[origin] > 0.0:
			continue
		# 같은 청크는 시작 순서만 다르다. 모든 칸을 확인한 뒤에는 다음 재시도까지 기다린다.
		var key := origin / chunk_size
		if not full_chunks.has(key) and _regrow_in_chunk(origin, player_cell, camera_rect):
			_grid.pending_tree_regrowth.erase(origin)
		else:
			full_chunks[key] = true
			_grid.pending_tree_regrowth[origin] = 1.0

func _regrow_in_chunk(origin: Vector2i, player_cell: Vector2i, camera_rect: Rect2) -> bool:
	var key := origin / chunk_size
	var world := Rect2i(Vector2i.ZERO, _grid.size)
	var area := Rect2i(key * chunk_size, Vector2i.ONE * chunk_size).intersection(world)
	var feet := PackedVector2Array()
	var native := _original_neighbors(key, area.grow(tree_spacing).intersection(world))
	for cell: Vector2i in native:
		if not _grid.felled_cells.has(cell):
			feet.append(native[cell])
	for cell: Vector2i in _grid.regrown_trees:
		feet.append(_grid.cell_center(cell))
	var start := hash(Vector3i(origin.x, origin.y, _grid.world_seed)) % area.get_area()
	for offset in area.get_area():
		var index := (start + offset) % area.get_area()
		var cell := area.position + Vector2i(index % area.size.x, index / area.size.x)
		if _grid.grandmother_home.blocks_tree(cell) or _couple_tree_clearance.has_point(cell) or _grid.village_paths.hall_cells.has(cell) or _grid.village_hall.canopy_covers_yard(_grid.cell_center(cell), _grid.tile_size / 32.0):
			continue
		if _grid.home.has_point(cell) or _grid.felled_cells.has(cell) or _grid.cleared_meadow.has(cell) or _grid.is_farmland(cell) or cell == player_cell or _grid.forage.has(cell) or _grid.picked_bush_cells.has(cell) or _grid.has_ground_object(cell):
			continue
		var foot: Vector2 = _grid.cell_center(cell)
		if camera_rect.intersects(_tree_bounds(foot)):
			continue
		var point := Vector2(cell) + Vector2(0.5, 0.5)
		if _grid.is_shop_clearing(cell) or _grid.near_trail(point, 1.65) or _grove_at(point, _forest_edge_weight(point)) <= 0.0:
			continue
		var spaced := true
		for other in feet:
			if foot.distance_squared_to(other) < pow(tree_spacing * _grid.tile_size, 2):
				spaced = false
				break
		if not spaced or not _grid.tree_has_passage(foot):
			continue
		var variant := hash(cell) % 2
		_grid.regrown_trees[cell] = variant
		var chunk: Chunk = chunks.get(key)
		if chunk != null and chunk.is_inside_tree():
			var tree := _make_tree(chunk, cell, foot, variant)
			_activate_tree(chunk, tree)
		return true
	return false

# 원래 숲은 시드로 고정된다. 공간 부족으로 재시도할 때 미로드 청크를 다시 계산하지 않는다.
func _original_neighbors(key: Vector2i, area: Rect2i) -> Dictionary:
	if _native_neighbors.has(key):
		return _native_neighbors[key]
	var native: Dictionary[Vector2i, Vector2] = {}
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			if _original_home_trees.has(cell):
				native[cell] = _original_home_trees[cell]
			else:
				var foot := _native_foot(cell, hash(Vector3i(x, y, _grid.world_seed)))
				if foot != Vector2.INF:
					native[cell] = foot
	_native_neighbors[key] = native
	return native
