extends Node2D

const ForageItem = preload("res://config/forage_item.gd")
const NO_CELL := Vector2i(-1, -1)

class Regrowth:
	var item: Resource
	var old_cell: Vector2i
	var remaining: float

var grid: RefCounted
var stream: Node2D
var _player: Node2D
var _rng := RandomNumberGenerator.new()
var _home_sites: Array[Vector2i] = []
var _sprites: Dictionary[Vector2i, Sprite2D] = {}
var _shake_drops: Dictionary[Vector2i, bool] = {}
var _twig: Resource
var _pending: Array[Regrowth] = []
var _selected := NO_CELL

func configure(model: RefCounted, view: Node2D, world: Node2D, player: Node2D, catalog: Dictionary) -> void:
	grid = model
	stream = world
	_player = player
	_rng.seed = grid.world_seed ^ 0x4631
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var items: Array[Resource] = []
	for item in catalog.values():
		if item is ForageItem:
			items.append(item)
	_twig = catalog.get("twig")
	player.get_node("Tilling").tree_shaken.connect(_on_tree_shaken)
	grid.forage_gathered.connect(_on_gathered)
	player.get_node("Tilling").target_changed.connect(_select)
	set_process(false)
	if items.is_empty():
		return
	for y in range(grid.home.position.y, grid.home.end.y):
		for x in range(grid.home.position.x, grid.home.end.x):
			var cell := Vector2i(x, y)
			if view.is_open_meadow(cell):
				_home_sites.append(cell)
	for i in grid.layout.forage_limit:
		var near_home: bool = i < items.size() * 2 or grid.home.size == grid.size
		_spawn(items[i % items.size()], near_home, NO_CELL)

func _spawn(item: Resource, near_home: bool, previous: Vector2i) -> bool:
	if near_home and _home_sites.is_empty():
		return false
	for attempt in 100:
		var cell: Vector2i
		if near_home:
			cell = _home_sites[_rng.randi_range(0, _home_sites.size() - 1)]
		else:
			cell = Vector2i(_rng.randi_range(0, grid.size.x - 1), _rng.randi_range(0, grid.size.y - 1))
			if grid.home.has_point(cell) or not stream.is_open_grass(cell):
				continue
		if grid.chests.has(cell) or cell == previous or cell == _player.occupied_cell() or grid.felled_cells.has(cell):
			continue
		var crowded := false
		for other: Vector2i in grid.forage:
			if other.distance_squared_to(cell) < 4:
				crowded = true
				break
		if crowded:
			continue
		_place(cell, item)
		return true
	return false

func _place(cell: Vector2i, item: Resource) -> void:
	var sprite := Sprite2D.new()
	sprite.texture = item.world_texture
	sprite.position = grid.cell_center(cell)
	sprite.scale = Vector2.ONE * grid.tile_size / 32.0
	add_child(sprite)
	grid.forage[cell] = item
	_sprites[cell] = sprite

func _on_tree_shaken(tree: Vector2i) -> void:
	if _twig == null or not grid.try_start_twig_drop_cooldown(tree):
		return
	if _rng.randi_range(1, 100) > grid.tree_definition.twig_drop_percent:
		return
	var cells: Array[Vector2i] = []
	# 가까운 칸부터 사용하고 나무·시설 뒤처럼 플레이어가 닿지 못할 자리는 제외한다.
	for radius in [1, 2]:
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var cell := tree + Vector2i(x, y)
				if grid.chests.has(cell) or not grid.contains(cell) or grid.forage.has(cell) or grid.tree_feet.has(cell) or grid.is_farmland(cell):
					continue
				var at: Vector2 = grid.cell_center(cell)
				if grid.shop_bounds.has_point(at) or grid.at_shop_door(at) or grid.bench_bounds.has_point(at) or not grid.walk_to(_player.position, at).is_equal_approx(at):
					continue
				cells.append(cell)
		if cells.size() >= 3:
			break
	if cells.size() < 2:
		return
	for i in _rng.randi_range(2, mini(3, cells.size())):
		var cell: Vector2i = cells.pop_at(_rng.randi_range(0, cells.size() - 1))
		_shake_drops[cell] = true
		_place(cell, _twig)

func _on_gathered(cell: Vector2i, item: Resource) -> void:
	_sprites[cell].hide()
	_sprites[cell].queue_free()
	_sprites.erase(cell)
	if _shake_drops.erase(cell):
		return
	var regrowth := Regrowth.new()
	regrowth.item = item
	regrowth.old_cell = cell
	regrowth.remaining = grid.layout.forage_respawn_seconds
	_pending.append(regrowth)
	set_process(true)

func _process(delta: float) -> void:
	for i in range(_pending.size() - 1, -1, -1):
		var regrowth := _pending[i]
		regrowth.remaining -= delta
		if regrowth.remaining > 0.0:
			continue
		if _spawn(regrowth.item, grid.home.has_point(regrowth.old_cell), regrowth.old_cell):
			_pending.remove_at(i)
		else:
			regrowth.remaining = grid.layout.forage_respawn_seconds
	set_process(not _pending.is_empty())

func _select(cell: Vector2i) -> void:
	if _sprites.has(_selected):
		_sprites[_selected].self_modulate = Color.WHITE
	_selected = cell
	if _sprites.has(cell):
		_sprites[cell].self_modulate = Color(1.3, 1.25, 1.05)
