extends Node2D

const ObjectLight := preload("res://features/farm/object_light.gd")
const GroundShadow := preload("res://features/farm/ground_shadow.gd")
const Tilling := preload("res://features/tools/tilling.gd")
const ForageItem = preload("res://config/forage_item.gd")
const NEAR_BED := 10
const NO_CELL := Vector2i(-1, -1)

class Regrowth:
	var item: Resource
	var old_cell: Vector2i
	var remaining: float

var grid: RefCounted
var stream: Node2D
var _view: Node2D
var _player: Node2D
var _rng := RandomNumberGenerator.new()
var _home_sites: Array[Vector2i] = []
var _bare_home_sites: Array[Vector2i] = []
var _sprites: Dictionary[Vector2i, Sprite2D] = {}
var _shake_drops: Dictionary[Vector2i, int] = {}
var _twig: Resource
var _pending: Array[Regrowth] = []
var _season_items: Array[Resource] = []
var _sites := {}
var _term_index := 0
var _order_items: Array[String] = []
var _bushes: Dictionary[Vector2i, Sprite2D] = {}
var _season_retry := 0.0
var _selected := NO_CELL

func configure(model: RefCounted, view: Node2D, world: Node2D, player: Node2D, catalog: Dictionary, saved: Dictionary = {}) -> void:
	grid = model
	stream = world
	_view = view
	view.season_art_changed.connect(_refresh_season)
	_player = player
	_rng.seed = grid.world_seed ^ 0x4631
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var items: Array[Resource] = []
	for item in catalog.values():
		if item is ForageItem and item.habitat != &"dinner":
			if item.season.is_empty():
				items.append(item)
			else:
				_season_items.append(item)
	_twig = catalog.get("twig")
	player.get_node("Tilling").tree_shaken.connect(_on_tree_shaken)
	grid.forage_gathered.connect(_on_gathered)
	player.get_node("Tilling").preview_changed.connect(_select)
	set_process(false)
	if items.is_empty() and _season_items.is_empty():
		return
	var decorated := {}
	for detail: Sprite2D in view.ground_details.get_children():
		decorated[grid.cell_at(detail.position)] = true
	var start_field: Rect2i = grid.bed_rect.grow(grid.layout.start_field_clearance)
	for y in range(grid.home.position.y, grid.home.end.y):
		for x in range(grid.home.position.x, grid.home.end.x):
			var cell := Vector2i(x, y)
			if start_field.has_point(cell):
				continue
			# 지형 후보의 순서를 유지하고, 이장님 댁처럼 저장마다 자리가 다른 시설은 생성 시 검사한다.
			if view.is_open_meadow(cell, false):
				_home_sites.append(cell)
				if not decorated.has(cell):
					_bare_home_sites.append(cell)
	if not saved.is_empty():
		restore_snapshot(saved, catalog)
		return
	for i in (_shared_slot_count() if not items.is_empty() else 0):
		var near_home: bool = i < items.size() * 2 or grid.home.size == grid.size
		_spawn(items[i % items.size()], near_home)
	_refresh_groups()
	_fill_extra_slots(catalog)

func _shared_slot_count() -> int:
	return maxi(0, grid.layout.forage_limit - grid.layout.extra_vine_slots - grid.layout.extra_pebble_slots)

# 기존 저장도 같은 상한까지 보충한다. 재생성 대기 중인 자리와 가지 드롭은 구분한다.
func _fill_extra_slots(catalog: Dictionary) -> void:
	var common := 0
	var pebbles := 0
	for cell: Vector2i in grid.forage:
		if grid.forage[cell].season.is_empty() and grid.forage[cell].habitat != &"dinner" and not _shake_drops.has(cell):
			common += 1
			if grid.forage[cell].id == "pebble":
				pebbles += 1
	for entry: Regrowth in _pending:
		if entry.item.season.is_empty():
			common += 1
			if entry.item.id == "pebble":
				pebbles += 1
	var shared := _shared_slot_count()
	var missing_pebbles := clampi(shared / 3 + grid.layout.extra_pebble_slots - pebbles, 0, grid.layout.extra_pebble_slots)
	var vine_slots_end: int = grid.layout.forage_limit - missing_pebbles
	for slot in range(maxi(common, shared), grid.layout.forage_limit):
		var item: Resource = catalog.get("vine" if slot < vine_slots_end else "pebble")
		if item != null:
			_spawn(item, grid.home.size == grid.size)

func _respawn_seconds(item: Resource) -> int:
	if not item.season.is_empty():
		return grid.layout.seasonal_respawn_seconds
	match item.id:
		"vine": return grid.layout.vine_respawn_seconds
		"pebble": return grid.layout.pebble_respawn_seconds
		_: return grid.layout.forage_respawn_seconds

func _spawn(item: Resource, near_home: bool, previous := NO_CELL) -> bool:
	if _spawn_in_area(item, near_home, previous):
		return true
	if grid.home.size != grid.size:
		return _spawn_in_area(item, not near_home, previous)
	return false

func _spawn_in_area(item: Resource, near_home: bool, previous: Vector2i) -> bool:
	var bare_grass: bool = item.id == "vine" or item.habitat == &"open_grass"
	var candidates: Array[Vector2i] = _bare_home_sites if bare_grass else _home_sites
	var count: int = candidates.size() if near_home else grid.size.x * grid.size.y
	if count == 0:
		return false
	var start := _rng.randi_range(0, count - 1)
	var stride := _stride(count)
	var choices: Array[Vector2i] = []
	for attempt in count:
		var index := (start + attempt * stride) % count
		var cell: Vector2i
		if near_home:
			cell = candidates[index]
		else:
			cell = Vector2i(index % grid.size.x, index / grid.size.x)
			if grid.home.has_point(cell):
				continue
		if grid.home.has_point(cell):
			if not _view.is_open_meadow(cell):
				continue
		elif not stream.is_open_grass(cell, bare_grass) or grid.at_shop_door(grid.cell_center(cell)):
			continue
		if grid.cleared_meadow.has(cell) or grid.is_farmland(cell) or cell == previous or cell == _player.occupied_cell() or _bushes.has(cell):
			continue
		if grid.felled_cells.has(cell) or grid.regrown_trees.has(cell) or grid.has_ground_object(cell):
			continue
		if grid.couple_home.lot.has_point(cell) or grid.cabin_lot.has_point(cell) or grid.is_headman_site(cell) or grid.is_woody_site(cell) or grid.village_paths.has_resident_path(cell) or grid.bench_bounds.has_point(grid.cell_center(cell)):
			continue
		if grid.size != grid.home.size and stream.tree_covers_ground(cell):
			continue
		if not _spaced_from_neighbors(cell):
			continue
		choices.append(cell)
		if choices.size() == 32:
			break
	return _place_spaced(item, choices)

func _spaced_from_neighbors(cell: Vector2i) -> bool:
	# 옆 칸에서 Space를 눌렀을 때 목공소 대화가 채집보다 먼저 열리지 않게 한다.
	if grid.woody_lot.has_area() and grid.cell_center(cell).distance_to(grid.woody_foot) <= grid.tile_size * 2.6:
		return false
	for other: Vector2i in grid.forage:
		if cell.distance_squared_to(other) < 4:
			return false
	return true

# 행 순서대로 이웃 칸만 훑지 않도록 후보 수와 서로소인 보폭으로 한 바퀴 돈다.
func _stride(count: int) -> int:
	var step := maxi(1, roundi(count * 0.618))
	while step > 1:
		var a := count
		var b := step
		while b > 0:
			var remainder := a % b
			a = b
			b = remainder
		if a == 1:
			break
		step -= 1
	return step

# 같은 종류가 없는 청크와 채집물이 드문 곳부터 채운다.
func _place_spaced(item: Resource, choices: Array[Vector2i]) -> bool:
	var best := NO_CELL
	var best_score := -INF
	var span: int = grid.layout.chunk_size
	var seasonal: bool = not item.season.is_empty()
	var center: Vector2i = grid.bed_rect.get_center()
	var need_near := seasonal and not _has_nearby_group()
	for cell: Vector2i in choices:
		var in_chunk := 0
		var closest := float(span)
		var same := float(span * 2)
		# 맵 경계가 빈 공간으로 계산되어 자원이 끝 줄에 쏠리지 않게 한다.
		var edge := mini(mini(cell.x, cell.y), mini(grid.size.x - 1 - cell.x, grid.size.y - 1 - cell.y))
		var score := -4.0 * maxi(0, 4 - edge)
		for other: Vector2i in grid.forage:
			var distance := cell.distance_to(other)
			closest = minf(closest, distance)
			var matching: bool = grid.forage[other] == item
			if matching:
				same = minf(same, distance)
			if cell / span == other / span:
				in_chunk += 1
				score -= span if matching else span * 0.5
				if seasonal and not grid.forage[other].season.is_empty():
					score -= span * 3
			if seasonal and not grid.forage[other].season.is_empty():
				score -= maxf(0.0, 10.0 - distance) * 3.0
		if seasonal:
			# 공터마다 억새 한 무더기를 우선하고, 맵 끝에 붙은 칸은 후순위로 둔다.
			if item.habitat == &"clearing" and same < 8.0:
				score -= 300.0
			score -= 18.0 * maxi(0, 4 - edge)
			if in_chunk >= 4:
				score -= 200.0
			if need_near:
				var offset := (cell - center).abs()
				if offset.x + offset.y <= NEAR_BED:
					score += 175.0 - (offset.x + offset.y) * 7
		score += closest + same
		if score > best_score:
			best = cell
			best_score = score
	if best == NO_CELL:
		return false
	_place(best, item)
	return true

func _has_nearby_group() -> bool:
	for cell: Vector2i in grid.forage:
		var offset: Vector2i = (cell - grid.bed_rect.get_center()).abs()
		if offset.x + offset.y <= NEAR_BED and not grid.forage[cell].season.is_empty():
			return true
	return false

# 초기 설정은 저장 위치를 읽기 전에, 이후 갱신은 계절 신호와 겹치지 않도록 절기마다 한 번 한다.
func set_term(index: int, orders: Array[String]) -> void:
	if grid != null and index == _term_index and orders == _order_items:
		return
	_term_index = index
	_order_items = orders
	_sites.clear()
	if grid != null:
		_refresh_groups()

func _refresh_groups() -> void:
	_season_retry = 0.0
	var counts := {}
	var targets := {}
	var work := _player.get_node("Tilling")
	var player_cell: Vector2i = _player.occupied_cell()
	var visible_area: Rect2 = get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	for item: Resource in _season_items:
		var target: int = item.count_for_term(_term_index)
		if item.id in _order_items:
			target = maxi(1, target)
		targets[item] = target
		counts[item] = grid.forage.values().count(item)
	for entry: Regrowth in _pending:
		if targets.has(entry.item):
			counts[entry.item] += 1
	# 절기가 넘어가도 대기 중인 자리를 즉시 다시 채우지 않는다.
	for i in range(_pending.size() - 1, -1, -1):
		var entry := _pending[i]
		if targets.has(entry.item) and counts[entry.item] > targets[entry.item]:
			_clear_bush(entry.old_cell)
			_pending.remove_at(i)
			counts[entry.item] -= 1
	var cells: Array = grid.forage.keys().filter(func(c): return targets.has(grid.forage[c]))
	cells.sort_custom(func(a: Vector2i, b: Vector2i): return a.distance_squared_to(player_cell) > b.distance_squared_to(player_cell))
	for cell: Vector2i in cells:
		var item: Resource = grid.forage[cell]
		if counts[item] <= targets[item]:
			continue
		var gathering: bool = work.is_working() and work.active_action == "gather" and work.work_cell == cell
		# 같은 계절 안에서 눈앞의 군락을 갑자기 없애지 않는다.
		if gathering or (item.season == grid.season_id and visible_area.has_point(grid.cell_center(cell))):
			_season_retry = 0.25
			continue
		grid.forage.erase(cell)
		_sprites[cell].hide()
		_sprites[cell].queue_free()
		_sprites.erase(cell)
		counts[item] -= 1
	for item: Resource in _season_items:
		for i in range(counts[item], targets[item]):
			if not _spawn_seasonal(item, NO_CELL):
				_sites.erase(item.id)
				_season_retry = 5.0
				break
	set_process(_season_retry > 0.0 or not _pending.is_empty())

func _standing_tree(cell: Vector2i) -> bool:
	return grid.tree_feet.has(cell) if grid.size == grid.home.size else stream.has_standing_tree(cell)

func _habitat_sites(item: Resource) -> Array[Vector2i]:
	var sites: Array[Vector2i] = []
	var world := Rect2i(Vector2i.ZERO, grid.size)
	if item.habitat == &"clearing":
		var radius: Vector2 = Vector2(grid.size) * grid.layout.clearing_radius
		for normalized: Vector2 in grid.layout.clearings:
			var center: Vector2 = normalized * Vector2(grid.size)
			var box := Rect2i(Vector2i(center - radius), Vector2i(radius.ceil()) * 2 + Vector2i.ONE).intersection(world)
			for y in range(box.position.y, box.end.y):
				for x in range(box.position.x, box.end.x):
					if ((Vector2(x + 0.5, y + 0.5) - center) / radius).length_squared() <= 1.0:
						sites.append(Vector2i(x, y))
	else:
		for y in range(world.end.y):
			for x in range(world.end.x):
				var cell := Vector2i(x, y)
				if item.habitat == &"meadow":
					sites.append(cell)
				elif item.habitat in [&"trail", &"field_edge"]:
					var field_edge: bool = item.habitat == &"field_edge"
					if grid.bed_rect.grow(12 if field_edge else 8).has_point(cell) or grid.near_trail(Vector2(cell) + Vector2(0.5, 0.5), 5.0 if field_edge else 3.5):
						sites.append(cell)
				elif _standing_tree(cell):
					if item.habitat == &"oak" and _view.art.tree_texture(cell - grid.home.position) != _view.art.trees:
						continue
					for offset: Vector2i in [Vector2i.DOWN, Vector2i(-1, 1), Vector2i(1, 1)]:
						var site := cell + offset
						if world.has_point(site):
							sites.append(site)
	return sites

func _spawn_seasonal(item: Resource, previous: Vector2i) -> bool:
	if not _sites.has(item.id):
		_sites[item.id] = _habitat_sites(item)
	var sites: Array[Vector2i] = _sites[item.id]
	if sites.is_empty():
		return false
	# 공통 재료의 재생성 난수열을 유지한다.
	var start := posmod(hash([grid.world_seed, item.id, previous, grid.forage.size()]), sites.size())
	var stride := _stride(sites.size())
	var need_near: bool = not _has_nearby_group() and item.habitat != &"clearing"
	var center: Vector2i = grid.bed_rect.get_center()
	var choices: Array[Vector2i] = []
	for i in sites.size():
		var cell := sites[(start + i * stride) % sites.size()]
		var offset_from_bed := (cell - center).abs()
		var near := offset_from_bed.x + offset_from_bed.y <= NEAR_BED
		if choices.size() >= 32 and not near and item.habitat != &"clearing":
			continue
		if cell == previous or cell in choices or not _spaced_from_neighbors(cell):
			continue
		# 회관 지붕은 부지 위쪽 칸까지 덮는다.
		if grid.village_hall.lot.grow_side(SIDE_TOP, 1).has_point(cell):
			continue
		if grid.couple_home.lot.has_point(cell) or grid.cabin_lot.has_point(cell) or grid.is_headman_site(cell) or grid.is_woody_site(cell) or grid.village_paths.has_resident_path(cell) or grid.is_farmland(cell) or _bushes.has(cell) or grid.forage.has(cell) or grid.has_ground_object(cell) or cell == _player.occupied_cell() or grid.bench_bounds.has_point(grid.cell_center(cell)):
			continue
		if grid.home.has_point(cell):
			if not _bare_home_sites.has(cell) or not _view.is_open_meadow(cell):
				continue
		elif not stream.is_open_grass(cell, true) or _standing_tree(cell) or grid.at_shop_door(grid.cell_center(cell)):
			continue
		if grid.cleared_meadow.has(cell) or grid.regrown_trees.has(cell) or grid.felled_cells.has(cell):
			continue
		# 나무 아래에서 찾는 열매와 도토리도 앞쪽 나무에 가리지 않는 곳에 둔다.
		if grid.size != grid.home.size and stream.tree_covers_ground(cell):
			continue
		if item.habitat in [&"oak", &"woodland_edge"]:
			var has_tree := false
			for offset: Vector2i in [Vector2i.UP, Vector2i(-1, -1), Vector2i(1, -1)]:
				var tree := cell + offset
				if grid.contains(tree) and _standing_tree(tree) and (item.habitat != &"oak" or _view.art.tree_texture(tree - grid.home.position) == _view.art.trees):
					has_tree = true
					break
			if not has_tree:
				continue
		if not _has_approach(cell):
			continue
		choices.append(cell)
		if near and offset_from_bed.x + offset_from_bed.y <= 7:
			need_near = false
		if item.habitat != &"clearing" and choices.size() >= 32 and (not need_near or choices.size() >= 40):
			break
	return _place_spaced(item, choices)

func _has_approach(cell: Vector2i) -> bool:
	var foot: Vector2 = grid.cell_center(cell)
	for direction: Vector2i in [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP]:
		var other := cell + direction
		if not grid.contains(other) or _standing_tree(other) or grid.boundary.posts.has(other):
			continue
		var dest: Vector2 = grid.cell_center(other)
		if grid.walk_to(foot, dest).is_equal_approx(dest):
			return true
	return false

func _clear_bush(cell: Vector2i) -> void:
	if _bushes.has(cell):
		_bushes[cell].hide()
		_bushes[cell].queue_free()
		_bushes.erase(cell)
		grid.picked_bush_cells.erase(cell)

func _refresh_season() -> void:
	for cell in _sprites:
		if grid.forage[cell].id == "vine":
			_sprites[cell].texture = _view.art.ground_vine
			_sprites[cell].get_node("GroundShadow").texture = _view.art.ground_vine

func _place(cell: Vector2i, item: Resource) -> void:
	var sprite := _ground_sprite(cell, _view.art.ground_vine if item.id == "vine" else item.world_texture, item.id)
	_sprites[cell] = sprite
	grid.forage[cell] = item
	# 빈 덤불은 _ground_sprite만 사용한다. 채집물이 실제로 놓일 때만 표시를 붙인다.
	var glint := AnimatedSprite2D.new()
	glint.name = "GatherGlint"
	glint.sprite_frames = _view.art.ripe_glint
	glint.position = Vector2(6, -3 if item.id == "acorn" else -9)
	sprite.add_child(glint)
	glint.play(&"twinkle")
	glint.frame = _view.texture_variant(cell) % glint.sprite_frames.get_frame_count(&"twinkle")

func _ground_sprite(cell: Vector2i, texture: Texture2D, kind := "wild_raspberry") -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.position = grid.cell_center(cell)
	sprite.scale = Vector2.ONE * grid.tile_size / 32.0
	ObjectLight.apply(sprite, sprite.get_rect())
	match kind:
		"twig", "vine":
			# 바닥에 누운 가느다란 채집물은 원래 윤곽을 따라 그림자를 붙인다.
			var shade := Sprite2D.new()
			shade.name = "GroundShadow"
			shade.texture = texture
			shade.position = Vector2(1, 2)
			shade.show_behind_parent = true
			shade.self_modulate = Color(0.08, 0.07, 0.04, 0.31)
			sprite.add_child(shade)
		"pebble":
			GroundShadow.fit(sprite, Vector2(16, 5), Vector2(0, 4))
		"acorn":
			GroundShadow.fit(sprite, Vector2(14, 5), Vector2(0, 10))
		_:
			if kind != "wildflower":
				GroundShadow.fit(sprite, Vector2(23, 6), Vector2(0, 9))
	add_child(sprite)
	return sprite

func _on_tree_shaken(tree: Vector2i) -> void:
	if _twig == null or not grid.try_start_twig_drop_cooldown(tree):
		return
	var kind: Resource = grid.tree_at(tree)
	if _rng.randi_range(1, 100) > kind.twig_drop_percent:
		return
	var quantity_range: Vector2i = kind.twig_drop_quantity
	var quantity := _rng.randi_range(quantity_range.x, quantity_range.y)
	var cells: Array[Vector2i] = []
	# 가까운 칸부터 사용하고 나무·시설 뒤처럼 플레이어가 닿지 못할 자리는 제외한다.
	for radius in [1, 2]:
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var cell := tree + Vector2i(x, y)
				if _bushes.has(cell) or grid.has_ground_object(cell) or not grid.contains(cell) or grid.forage.has(cell) or grid.tree_feet.has(cell) or grid.is_farmland(cell):
					continue
				var at: Vector2 = grid.cell_center(cell)
				if grid.couple_home.lot.has_point(cell) or grid.cabin_lot.has_point(cell) or grid.is_headman_site(cell) or grid.is_woody_site(cell) or grid.village_paths.has_resident_path(cell) or grid.shop_bounds.has_point(at) or grid.at_shop_door(at) or grid.bench_bounds.has_point(at) or not grid.walk_to(_player.position, at).is_equal_approx(at):
					continue
				cells.append(cell)
		if cells.size() >= quantity:
			break
	if cells.is_empty():
		return
	while quantity > 0:
		var cell: Vector2i = cells.pop_at(_rng.randi_range(0, cells.size() - 1))
		# 빈칸이 하나뿐이면 남은 가지를 같은 자리에 놓고 하나씩 줍는다.
		var count := quantity if cells.is_empty() else 1
		_shake_drops[cell] = count
		quantity -= count
		_place(cell, _twig)

func _on_gathered(cell: Vector2i, item: Resource) -> void:
	if _shake_drops.get(cell, 0) > 1:
		_shake_drops[cell] -= 1
		grid.forage[cell] = item
		return
	_sprites[cell].hide()
	_sprites[cell].queue_free()
	_sprites.erase(cell)
	if _shake_drops.erase(cell) or item.habitat == &"dinner":
		return
	if not item.season.is_empty() and _season_retry > 0.0:
		var target: int = maxi(item.count_for_term(_term_index), int(item.id in _order_items))
		if grid.forage.values().count(item) >= target:
			return
	var regrowth := Regrowth.new()
	regrowth.item = item
	regrowth.old_cell = cell
	regrowth.remaining = _respawn_seconds(regrowth.item)
	if item.picked_texture != null:
		_bushes[cell] = _ground_sprite(cell, item.picked_texture)
		grid.picked_bush_cells[cell] = true
	_pending.append(regrowth)
	set_process(true)

func _process(delta: float) -> void:
	if _season_retry > 0.0:
		_season_retry -= delta
		if _season_retry <= 0.0:
			_refresh_groups()
	for i in range(_pending.size() - 1, -1, -1):
		var regrowth := _pending[i]
		regrowth.remaining -= delta
		if regrowth.remaining > 0.0:
			continue
		var regrown := false
		var cell := regrowth.old_cell
		if not regrowth.item.season.is_empty():
			regrown = _spawn_seasonal(regrowth.item, cell)
			if regrown:
				_clear_bush(cell)
			else:
				_sites.erase(regrowth.item.id)
		else:
			regrown = _spawn(regrowth.item, grid.home.has_point(cell), cell)
		if regrown:
			_pending.remove_at(i)
		else:
			regrowth.remaining = _respawn_seconds(regrowth.item)
	set_process(_season_retry > 0.0 or not _pending.is_empty())

func _select(cell: Vector2i, kind: Tilling.PreviewKind) -> void:
	if _sprites.has(_selected):
		_sprites[_selected].self_modulate = Color.WHITE
	_selected = cell
	if kind == Tilling.PreviewKind.GROUND and _sprites.has(cell):
		_sprites[cell].self_modulate = Color(1.3, 1.25, 1.05)

func snapshot() -> Dictionary:
	var active: Array = []
	var pending: Array = []
	var shake_drops: Array = []
	for cell: Vector2i in grid.forage:
		var item: Resource = grid.forage[cell]
		active.append({"cell": [cell.x, cell.y], "id": String(item.id)})
	for regrowth: Regrowth in _pending:
		pending.append({"id": String(regrowth.item.id), "cell": [regrowth.old_cell.x, regrowth.old_cell.y], "remaining": regrowth.remaining})
	for cell: Vector2i in _shake_drops:
		shake_drops.append({"cell": [cell.x, cell.y], "count": _shake_drops[cell]})
	return {"spread": true, "active": active, "pending": pending, "shake_drops": shake_drops, "rng": str(_rng.state)}

static func _is_cell(value: Variant, grid: RefCounted) -> bool:
	return value is Array and value.size() == 2 and typeof(value[0]) == TYPE_INT and typeof(value[1]) == TYPE_INT and grid.contains(Vector2i(value[0], value[1]))

func validate_snapshot(data: Dictionary, catalog: Dictionary, model: RefCounted = null) -> bool:
	if model == null:
		model = grid
	for field in ["active", "pending", "shake_drops"]:
		if not data.get(field) is Array:
			return false
	if typeof(data.get("rng")) != TYPE_STRING or not String(data.rng).is_valid_int():
		return false
	var active_cells := {}
	var active_items := {}
	for entry in data.get("active", []):
		if not entry is Dictionary or not _is_cell(entry.get("cell"), model) or not catalog.has(String(entry.get("id", ""))) or not catalog[String(entry.id)] is ForageItem:
			return false
		var cell := Vector2i(entry.cell[0], entry.cell[1])
		if active_cells.has(cell):
			return false
		active_cells[cell] = true
		active_items[cell] = String(entry.id)
	for entry in data.get("pending", []):
		if not entry is Dictionary or not _is_cell(entry.get("cell"), model) or not catalog.has(String(entry.get("id", ""))) or not catalog[String(entry.id)] is ForageItem or typeof(entry.get("remaining")) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(entry.remaining)) or float(entry.remaining) < 0:
			return false
	var drop_cells := {}
	for entry in data.get("shake_drops", []):
		if not entry is Dictionary or not _is_cell(entry.get("cell"), model) or typeof(entry.get("count")) != TYPE_INT or entry.count < 1 or entry.count > 99:
			return false
		var cell := Vector2i(entry.cell[0], entry.cell[1])
		if drop_cells.has(cell) or not active_cells.has(cell) or active_items.get(cell, "") != "twig":
			return false
		drop_cells[cell] = true
	return true

# 구버전의 야외 공통 재료 중 일부를 새 채집물로 배정한다. 농장 주변 제작 재료와 나무 흔들기 드롭은 보존한다.
func _introduce_pebbles(pebble: Resource) -> void:
	if grid.layout.forage_limit < 3 or pebble == null or grid.forage.values().has(pebble) or _pending.any(func(r: Regrowth): return r.item == pebble):
		return
	var introduced := 0
	for cell: Vector2i in grid.forage.keys():
		if grid.home.has_point(cell) or _shake_drops.has(cell) or not grid.forage[cell].season.is_empty():
			continue
		if _spawn(pebble, introduced % 2 == 0, NO_CELL):
			grid.forage.erase(cell)
			_sprites[cell].free()
			_sprites.erase(cell)
			introduced += 1
		if introduced >= _shared_slot_count() / 3:
			return
	for r: Regrowth in _pending:
		if not grid.home.has_point(r.old_cell) and r.item.season.is_empty():
			r.item = pebble
			introduced += 1
			if introduced >= _shared_slot_count() / 3:
				return

func _outside_field(old: Vector2i, occupied: Dictionary) -> Vector2i:
	for radius in range(1, maxi(grid.size.x, grid.size.y)):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var cell := old + Vector2i(x, y)
				if not grid.contains(cell) or occupied.has(cell) or grid.home.has_point(cell) or grid.has_ground_object(cell):
					continue
				if cell == _player.occupied_cell() or grid.felled_cells.has(cell) or grid.regrown_trees.has(cell):
					continue
				if stream.is_open_grass(cell, true) and not _standing_tree(cell) and not stream.tree_covers_ground(cell):
					return cell
	return old

func restore_snapshot(data: Dictionary, catalog: Dictionary) -> bool:
	if not validate_snapshot(data, catalog):
		return false
	for sprite: Sprite2D in _sprites.values():
		sprite.free()
	_sprites.clear()
	for cell: Vector2i in _bushes.keys():
		_clear_bush(cell)
	grid.forage.clear()
	_pending.clear()
	_shake_drops.clear()
	# 이전 저장에서 공동밭 부지와 겹친 물건은 인접 풀밭으로 옮긴다.
	var moved := {}
	var occupied := {}
	for entry in data.active + data.pending:
		occupied[Vector2i(entry.cell[0], entry.cell[1])] = true
	for cell: Vector2i in occupied.keys():
		if not grid.common_field.reserved(cell):
			continue
		var next := _outside_field(cell, occupied)
		moved[cell] = next
		occupied[next] = true
	for entry in data.active:
		var cell := Vector2i(entry.cell[0], entry.cell[1])
		_place(moved.get(cell, cell), catalog[entry.id])
	for entry in data.pending:
		var regrowth := Regrowth.new()
		regrowth.item = catalog[entry.id]
		regrowth.old_cell = Vector2i(entry.cell[0], entry.cell[1])
		regrowth.old_cell = moved.get(regrowth.old_cell, regrowth.old_cell)
		regrowth.remaining = float(entry.remaining)
		if regrowth.item.id in ["vine", "pebble"]:
			regrowth.remaining = minf(regrowth.remaining, _respawn_seconds(regrowth.item))
		if regrowth.item.picked_texture != null:
			_bushes[regrowth.old_cell] = _ground_sprite(regrowth.old_cell, regrowth.item.picked_texture)
			grid.picked_bush_cells[regrowth.old_cell] = true
		_pending.append(regrowth)
	for entry in data.shake_drops:
		var cell := Vector2i(entry.cell[0], entry.cell[1])
		_shake_drops[moved.get(cell, cell)] = entry.count
	_rng.state = int(data.rng)
	_introduce_pebbles(catalog.get("pebble"))
	_refresh_groups()
	_fill_extra_slots(catalog)
	if not data.get("spread", false):
		_spread_legacy()
	return true

# 구형 저장의 자연 생성분만 한 번 분산한다. 재생성 대기, 흔든 가지, 의뢰용 물건은 유지한다.
func _spread_legacy() -> void:
	var nearby := {}
	var state := _rng.state
	for cell: Vector2i in grid.forage.keys():
		var item: Resource = grid.forage[cell]
		if item.habitat == &"dinner" or _shake_drops.has(cell):
			continue
		var local: bool = grid.home.has_point(cell) and nearby.get(item.id, 0) < 2
		if local:
			nearby[item.id] = nearby.get(item.id, 0) + 1
		var moved := _spawn(item, local) if item.season.is_empty() else _spawn_seasonal(item, cell)
		if moved:
			grid.forage.erase(cell)
			_sprites[cell].free()
			_sprites.erase(cell)
	_rng.state = state
