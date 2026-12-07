extends Node2D

@export var art: Resource = preload("res://config/art/default_farm_art.tres")

signal season_art_changed
signal cover_obstacles_changed

const NatureRules := preload("res://config/art/undergrowth_rules.gd")
const NATURE := preload("res://config/art/undergrowth_rules.tres")
var _cover_dirty := false

var _spring_art: Resource
var _season := ""
var _december_trees := false
@onready var _winter_clock := Timer.new()
@onready var _snowman := Sprite2D.new()

var TERRAIN: Texture2D:
	get: return art.terrain
var TILLED: Texture2D:
	get: return art.tilled
var WET_TILLED: Texture2D:
	get: return art.wet_tilled
var PLANTED: Texture2D:
	get: return art.planted
var WET_PLANTED: Texture2D:
	get: return art.wet_planted
var FERTILIZER: Texture2D:
	get: return art.fertilizer
var UNTILLED: Texture2D:
	get: return art.untilled
var TREES: Texture2D:
	get: return art.trees
var FENCE: Texture2D:
	get: return art.fence
const TREE_FALL := preload("res://features/farm/falling_tree.tscn")
const FallingTree := preload("res://features/farm/falling_tree.gd")
var _falling: Dictionary[Vector2i, Node2D] = {}
const WOOD_HIT := preload("res://features/tools/wood_hit.tscn")
var forest_trees: Dictionary[Vector2i, Sprite2D] = {}
var _trees: Dictionary[Vector2i, Sprite2D] = {}
var _shakes: Dictionary[Vector2i, Tween] = {}
const BUSH_FEET := [Vector2i(232, 184), Vector2i(207, 201), Vector2i(434, 123),
	Vector2i(466, 145), Vector2i(423, 275), Vector2i(108, 296), Vector2i(596, 238)]
const MEADOW_SEED := 57319
var _bed_rim := StyleBoxTexture.new()
# 길은 단일 PNG를 중심선 방향으로 반복해 표시한다. 폭은 논리 타일 단위다.
const TRAIL_WIDTH := 0.90
var _footpath := Line2D.new()
var _shop_path := Line2D.new()
var ground_details := Node2D.new()
const TransitionLayout = preload("res://assets/terrain/transition_layout.gd")
const NEIGHBORS = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT,
	Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]

var grid: RefCounted
var _scenery: Array[Sprite2D] = []
var _ripe_glints: Dictionary[Vector2i, AnimatedSprite2D] = {}
var tillable_cells: Array[Vector2i] = []
const NO_FENCE := Vector2i(-1, -1)
var fence_preview := NO_FENCE
var _preview_allowed := false
var _fence_ghost := Node2D.new()
var _fence_guide := preload("res://features/world/placement_guide.gd").new()
var _fence_posts: Dictionary[Vector2i, Sprite2D] = {}
var work_target := Vector2i(-1, -1)
var _world_focus_area := Rect2i()
const FIELD_THEME := preload("res://assets/ui/farm_theme.tres")
var _target_opacity: Dictionary[Vector2i, float] = {}
const TARGET_FADE_IN := 0.14
const TARGET_FADE_OUT := 0.10
var bed_rect: Rect2i:
	get: return grid.bed_rect

func _ready() -> void:
	get_viewport().size_changed.connect(queue_redraw)
	_snowman.name = "WinterSnowman"
	_snowman.hide()
	add_child(_snowman)
	_winter_clock.one_shot = true
	_winter_clock.ignore_time_scale = true
	_winter_clock.process_mode = Node.PROCESS_MODE_ALWAYS
	_winter_clock.timeout.connect(_check_winter_clock)
	add_child(_winter_clock)

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED] and is_node_ready():
		_check_winter_clock()

func _read_winter_month() -> int:
	var now := Time.get_datetime_dict_from_system(false)
	_winter_clock.start(60.0 - int(now.second))
	return int(now.month)

func _check_winter_clock() -> void:
	if _season == "winter":
		set_local_month(_read_winter_month())

func set_local_month(month: int) -> void:
	var festive := _season == "winter" and month == 12
	if festive == _december_trees:
		return
	_december_trees = festive
	if grid != null:
		_refresh_tree_art()

# 장식은 원래 수종과 줄기 위치를 보존한다. 도토리 서식지 판정은 FarmArt의 수종을 읽는다.
func tree_texture(cell: Vector2i) -> Texture2D:
	var local: Vector2i = cell - grid.home.position
	var species: Texture2D = art.tree_texture(local)
	if _december_trees and art.christmas_trees != null and species == art.trees and posmod(local.x + 3 * local.y, 11) == 3:
		return art.christmas_trees
	return species

func set_season(season: String) -> void:
	if _season == season:
		return
	if _spring_art == null:
		_spring_art = art
	var previous := art
	art = _spring_art.for_season(season)
	_season = season
	_december_trees = season == "winter" and _read_winter_month() == 12
	if season != "winter":
		_winter_clock.stop()
	if grid == null:
		return
	_bed_rim.texture = art.bed_rim
	_footpath.texture = art.footpath
	_shop_path.texture = art.footpath
	for sprite in _scenery:
		if sprite.texture == previous.meadow_details:
			sprite.texture = art.meadow_details
	_choose_home_cover()
	refresh_cover_obstacles()
	_refresh_tree_art()
	queue_redraw()

func _refresh_tree_art() -> void:
	for cell in _trees:
		refresh_tree_texture(_trees[cell], cell)
	for cell in _falling:
		var fall := _falling[cell] as FallingTree
		fall.body.texture = tree_texture(cell)
		fall.get_node("Leaves").texture = _leaf_for(fall.body.texture)
	season_art_changed.emit()

func refresh_tree_texture(tree: Sprite2D, cell: Vector2i) -> void:
	tree.texture = tree_texture(cell)
	var crown := tree.get_node_or_null("StandingBody") as Sprite2D
	if crown != null:
		crown.texture = tree.texture
	set_root_cover(tree, cell)

# 뿌리용 타일은 실제 줄기의 발에 붙여 흔들리는 수관과 분리한다.
func set_root_cover(tree: Sprite2D, cell: Vector2i) -> void:
	var root_cover := tree.get_node_or_null("RootCover") as Sprite2D
	if root_cover == null:
		root_cover = Sprite2D.new()
		root_cover.name = "RootCover"
		root_cover.region_enabled = true
		root_cover.show_behind_parent = true
		tree.add_child(root_cover)
	root_cover.texture = art.undergrowth
	root_cover.region_rect = art.source_region(art.undergrowth, Rect2(NatureRules.coords(NatureRules.ROOT) * 32, Vector2i(32, 32)))
	root_cover.scale = Vector2.ONE * art.structure_density / art.terrain_density
	root_cover.offset = Vector2(3, -2) * art.terrain_density
	root_cover.self_modulate = art.background_tint
	root_cover.visible = not cover_blocked(cell)

func cover_blocked(cell: Vector2i) -> bool:
	if grid.is_farmland(cell) or grid.has_ground_object(cell) or grid.is_shop_clearing(cell) or grid.bench_bounds.has_point(grid.cell_center(cell)):
		return true
	for y in range(cell.y - 1, cell.y + 2):
		for x in range(cell.x - 1, cell.x + 2):
			var nearby := Vector2i(x, y)
			if grid.forage.has(nearby) or grid.picked_bush_cells.has(nearby):
				return true
	return false

func nature_index(cell: Vector2i, variant: int, verge: bool, wooded: bool) -> int:
	var patch: float = grid.woodland_noise.get_noise_2d(cell.x * 1.8 + 37, cell.y * 1.8 - 19)
	var season := _season if NATURE.cover.has(_season) else "spring"
	var index := NATURE.choose(cell, grid.world_seed ^ variant, season, patch, verge, wooded)
	if art.spring_flowers == null and index >= NatureRules.FLOWERS and index < NatureRules.BUSHES:
		return NatureRules.SHORT_GRASS
	return index

func _choose_home_cover() -> void:
	for sprite: Sprite2D in ground_details.get_children():
		var cell: Vector2i = grid.cell_at(sprite.position)
		var verge := near_home_path(cell, grid.tile_size * 1.7)
		var index := nature_index(cell, sprite.get_meta("variant"), verge, false)
		if verge and near_home_path(cell, grid.tile_size * 0.4):
			index = -1
		sprite.set_meta("cover_index", index)
		if index < 0:
			continue
		var source := NatureRules.source(index)
		sprite.texture = art.undergrowth if source == 3 else (art.spring_flowers if source == 2 else art.meadow_details)
		sprite.region_rect = art.source_region(sprite.texture, Rect2(NatureRules.coords(index) * 32, Vector2i(32, 32)))
		# 잔디 셀 안에서만 그림을 흔들어 밭이나 길 경계를 넘어가지 않게 한다.
		var center: Vector2 = grid.cell_center(cell)
		var jitter: Vector2 = ((sprite.position - center) / sprite.scale).clamp(Vector2(-1,-1), Vector2(1,1))
		sprite.offset = (center - sprite.position) / sprite.scale - sprite.region_rect.size / 2.0 + jitter

func schedule_cover_refresh() -> void:
	if not _cover_dirty and is_inside_tree():
		_cover_dirty = true
		refresh_cover_obstacles.call_deferred()

func refresh_cover_obstacles() -> void:
	_cover_dirty = false
	if grid == null or not is_inside_tree():
		return
	for sprite: Sprite2D in ground_details.get_children():
		var cell: Vector2i = grid.cell_at(sprite.position)
		sprite.visible = int(sprite.get_meta("cover_index", -1)) >= 0 and not cover_blocked(cell)
	for sprite in _scenery:
		if sprite.texture == art.meadow_details:
			var cell: Vector2i = grid.cell_at(sprite.position)
			sprite.visible = not cover_blocked(cell) and not near_home_path(cell, grid.tile_size * 0.4)
	for cell: Vector2i in _trees:
		_trees[cell].get_node("RootCover").visible = not cover_blocked(cell)
	_refresh_snowman()
	cover_obstacles_changed.emit()

func _refresh_snowman() -> void:
	_snowman.hide()
	if not visible or _season != "winter" or art.snowman == null:
		return
	# 밭 북동쪽 눈밭을 우선한다. 길·채집물·시설·수관을 피해 가장 가까운 빈자리 한 곳만 쓴다.
	var preferred := Vector2i(bed_rect.end.x + 1, bed_rect.position.y)
	var nearest := Vector2i.ZERO
	var distance := INF
	for y in range(grid.home.position.y, grid.home.end.y):
		for x in range(grid.home.position.x, grid.home.end.x):
			var cell := Vector2i(x, y)
			var d := cell.distance_squared_to(preferred)
			if d < distance and not cover_blocked(cell) and is_open_meadow(cell) and not grid.tree_feet.has(cell):
				nearest = cell
				distance = d
	if distance == INF:
		return
	_snowman.texture = art.snowman
	_snowman.scale = Vector2.ONE * grid.tile_size / (32.0 * art.structure_density)
	_snowman.offset = art.snowman.get_size() / 2.0 - Vector2(16, 38) * art.structure_density
	_snowman.position = grid.cell_center(nearest)
	_snowman.self_modulate = art.background_tint
	_snowman.show()

func _leaf_for(tree: Texture2D) -> Texture2D:
	return art.cherry_leaf if tree == art.cherry_trees else art.oak_leaf

func configure(farm_grid: RefCounted) -> void:
	if grid != null:
		grid.boundary_changed.disconnect(_refresh_boundary)
		grid.events.pest_changed.disconnect(queue_redraw)
		grid.tile_updated.disconnect(_on_tile_updated)
		grid.tree_felled.disconnect(_on_tree_felled)
		grid.workbench_placed.disconnect(schedule_cover_refresh)
		grid.chests_changed.disconnect(schedule_cover_refresh)
	grid = farm_grid
	if _fence_ghost.get_parent() == null:
		_fence_ghost.name = "FencePreview"
		_fence_ghost.y_sort_enabled = true
		add_child(_fence_ghost)
		_fence_guide.hide()
		add_child(_fence_guide)
	show_fence_preview(NO_FENCE, false)
	work_target = Vector2i(-1, -1)
	tillable_cells = []
	_target_opacity.clear()
	set_process(false)
	grid.boundary_changed.connect(_refresh_boundary)
	grid.events.pest_changed.connect(queue_redraw)
	grid.tile_updated.connect(_on_tile_updated)
	grid.tree_felled.connect(_on_tree_felled)
	grid.workbench_placed.connect(schedule_cover_refresh)
	grid.chests_changed.connect(schedule_cover_refresh)
	_trees.clear()
	_shakes.clear()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for sprite in _scenery:
		sprite.free()
	_scenery.clear()
	if ground_details.get_parent() == null:
		ground_details.name = "MeadowDetails"
		add_child(ground_details)
	for detail in ground_details.get_children():
		detail.free()
	ground_details.modulate = art.background_tint
	_build_footpath()
	_build_shop_path()
	_scatter_ground_details()
	var world_size: Vector2 = Vector2(grid.home.size) * grid.tile_size
	var pixel_scale: float = grid.tile_size / 32.0
	for cell: Vector2i in grid.tree_feet:
		if not grid.home.has_point(cell) or grid.regrown_trees.has(cell):
			continue
		var foot: Vector2 = grid.tree_feet[cell]
		var variant: int = grid.tree_variants[cell]
		_trees[cell] = _add_scenery(tree_texture(cell), Rect2(96 * variant, 0, 96, 112), foot / pixel_scale, Vector2(-48, -102))
		set_root_cover(_trees[cell], cell)
	for i in range(BUSH_FEET.size()):
		var foot: Vector2 = Vector2(grid.home.position) * grid.tile_size + (Vector2(BUSH_FEET[i]) * world_size / Vector2(640, 384)).round()
		var box := Rect2(foot - Vector2(16, 32) * pixel_scale, Vector2(32, 32) * pixel_scale)
		if box.intersects(grid.shop_bounds) or box.intersects(grid.fence_rect()) or grid.surface_at(grid.cell_at(foot)) != 0:
			continue
		_add_scenery(art.meadow_details, Rect2((4 + i % 2) * 32, 0, 32, 32), foot / pixel_scale, Vector2(-16, -32))
	if grid.shop_bounds.has_area():
		var shop_base: Vector2 = grid.shop_bounds.position / pixel_scale + Vector2(0, 113)
		_add_scenery(art.seed_shop, Rect2(0, 0, 144, 130), shop_base, Vector2(0, -113))
		if art.shopkeeper:
			_add_scenery(art.shopkeeper, Rect2(0, 0, 32, 48), shop_base + Vector2(79, 17), Vector2(-16, -45))
	_add_fence()
	_choose_home_cover()
	refresh_cover_obstacles()
	_bed_rim.texture = art.bed_rim
	_bed_rim.modulate_color = art.background_tint
	_bed_rim.draw_center = false
	_bed_rim.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	_bed_rim.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		_bed_rim.set_texture_margin(side, 8 * art.density(art.bed_rim))
	for glint in _ripe_glints.values():
		glint.free()
	_ripe_glints.clear()
	for y in range(bed_rect.position.y, bed_rect.end.y):
		for x in range(bed_rect.position.x, bed_rect.end.x):
			_sync_ripe_glint(Vector2i(x, y))
	for cell: Vector2i in grid.boundary.extra:
		_sync_ripe_glint(cell)
	queue_redraw()

func set_home_loaded(loaded: bool) -> void:
	if visible == loaded:
		return
	visible = loaded
	if loaded:
		configure(grid)
		return
	_fence_posts.clear()
	for sprite in _scenery:
		sprite.free()
	_scenery.clear()
	_trees.clear()
	for detail in ground_details.get_children():
		detail.free()
	for glint in _ripe_glints.values():
		glint.free()
	_ripe_glints.clear()

func _scatter_ground_details() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = MEADOW_SEED
	var scale_factor: float = grid.tile_size / 32.0
	var fence: Rect2 = grid.fence_rect().grow(4 * scale_factor)
	for y in range(grid.home.position.y, grid.home.end.y):
		for x in range(grid.home.position.x, grid.home.end.x):
			var cell := Vector2i(x, y)
			if grid.surface_at(cell) != 0 or rng.randf() > 0.33:
				continue
			var foot := (Vector2(cell * 32) + Vector2(rng.randi_range(6, 26), rng.randi_range(13, 29))) * scale_factor
			if fence.has_point(foot) or grid.shop_bounds.has_point(foot) or _on_shop_path(foot):
				continue
			var sprite := Sprite2D.new()
			sprite.region_enabled = true
			var kind := 0 if rng.randf() < 0.55 else rng.randi_range(1, 3)
			if art.spring_flowers != null and rng.randf() < 0.48:
				kind = 4 + rng.randi_range(0, 3)
			sprite.set_meta("variant", kind)
			sprite.centered = false
			sprite.scale = Vector2.ONE * scale_factor / art.terrain_density
			sprite.position = foot
			ground_details.add_child(sprite)

func _add_scenery(texture: Texture2D, region: Rect2, foot: Vector2, offset: Vector2, ghost := false) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.self_modulate = art.background_tint
	if texture == TREES or texture == art.cherry_trees or texture == art.christmas_trees:
		sprite.self_modulate *= art.tree_tint
	sprite.texture = texture
	sprite.region_enabled = true
	sprite.region_rect = art.source_region(texture, region)
	sprite.centered = false
	sprite.offset = offset * art.density(texture)
	sprite.scale = Vector2.ONE * grid.tile_size / 32.0 / art.density(texture)
	sprite.position = foot * grid.tile_size / 32.0
	if ghost:
		_fence_ghost.add_child(sprite)
		return sprite
	add_child(sprite)
	_scenery.append(sprite)
	return sprite

func show_tree_grip(cell: Vector2i, lean: float) -> void:
	var tree: Sprite2D = _trees.get(cell, forest_trees.get(cell))
	if not is_instance_valid(tree):
		return
	if _shakes.has(cell):
		_shakes[cell].kill()
		_shakes.erase(cell)
	FallingTree.standing_body(tree).rotation = lean * 0.025

func show_axe_hit(cell: Vector2i, player_foot: Vector2) -> void:
	var tree: Sprite2D = _trees.get(cell, forest_trees.get(cell))
	if tree == null:
		return
	var crown := FallingTree.standing_body(tree)
	var side := 1.0 if player_foot.x <= tree.position.x else -1.0
	if _shakes.has(cell):
		_shakes[cell].kill()
	var shake := tree.create_tween()
	_shakes[cell] = shake
	shake.tween_property(crown, "rotation", side * 0.045, 0.05)
	shake.tween_property(crown, "rotation", -side * 0.018, 0.06)
	shake.tween_property(crown, "rotation", 0.0, 0.08)
	var chips := WOOD_HIT.instantiate() as CPUParticles2D
	var pixel: float = grid.tile_size / 32.0
	chips.position = tree.position + Vector2(-side * 5, -12) * pixel
	chips.scale = Vector2.ONE * pixel
	chips.direction = Vector2(-side, -1).normalized()
	tree.get_parent().add_child(chips)
	chips.finished.connect(chips.queue_free)
	chips.emitting = true

func forget_forest_tree(cell: Vector2i) -> void:
	forest_trees.erase(cell)
	if _shakes.has(cell):
		_shakes[cell].kill()
		_shakes.erase(cell)

func _on_tree_felled(cell: Vector2i, direction: float) -> void:
	var tree: Sprite2D = _trees.get(cell, forest_trees.get(cell))
	if not is_instance_valid(tree):
		return
	if forest_trees.has(cell):
		var chunk = tree.get_parent()
		chunk.props.erase(tree)
		chunk.tree_cells.erase(cell)
	else:
		_scenery.erase(tree)
	# 낙하 연출은 청크와 별도로 끝까지 재생하고 부모 그루터기와 함께 정리한다.
	tree.get_node("RootCover").free()
	tree.reparent(get_parent())
	grid.block_trunk(cell, grid.felled_cells[cell])
	tree.tree_exiting.connect(grid.unload_tree.bind(cell), CONNECT_ONE_SHOT)
	_trees.erase(cell)
	forest_trees.erase(cell)
	if _shakes.has(cell):
		_shakes[cell].kill()
		_shakes.erase(cell)
	var fall := TREE_FALL.instantiate() as FallingTree
	fall.get_node("Leaves").texture = _leaf_for(tree.texture)
	_falling[cell] = fall
	fall.tree_exiting.connect(func(): _falling.erase(cell), CONNECT_ONE_SHOT)
	fall.start(tree, direction, grid.tile_size / 32.0)

func _refresh_boundary() -> void:
	show_fence_preview(NO_FENCE, false)
	if not visible:
		return
	for sprite in _scenery.duplicate():
		if sprite.texture == FENCE or (sprite.texture == art.meadow_details and grid.is_farmland(grid.cell_at(sprite.position))):
			_scenery.erase(sprite)
			sprite.free()
	for detail in ground_details.get_children():
		if grid.is_farmland(grid.cell_at(detail.position)):
			detail.free()
	_add_fence()
	schedule_cover_refresh()
	queue_redraw()

func _add_fence() -> void:
	_fence_posts.clear()
	for cell: Vector2i in grid.boundary.posts:
		var directions: Array[Vector2i] = grid.boundary.connections(cell)
		for dir in directions:
			if dir == Vector2i.RIGHT or dir == Vector2i.DOWN:
				_add_rail(cell, dir, false)
	for cell: Vector2i in grid.boundary.posts:
		_add_post(cell, grid.boundary.connections(cell), false)

func _add_rail(cell: Vector2i, dir: Vector2i, ghost: bool) -> void:
	var start := cell.min(cell + dir)
	var foot := (Vector2(start) + Vector2.ONE * 0.5) * 32.0
	if dir.x != 0:
		_add_scenery(FENCE, Rect2(0, 0, 32, 20), foot, Vector2(0, -18), ghost)
	else:
		_add_scenery(FENCE, Rect2(0, 20, 8, 32), foot, Vector2(-4, -14), ghost)

func _add_post(cell: Vector2i, directions: Array[Vector2i], ghost: bool) -> void:
	var gate: Vector2i = grid.boundary.gate_cell()
	var gate_post := cell == gate + Vector2i.LEFT or cell == gate + Vector2i.RIGHT
	var corner := directions.size() == 2 and directions[0] != -directions[1]
	var variant := 2 if gate_post else int(corner)
	var foot := (Vector2(cell) + Vector2.ONE * 0.5) * 32.0
	var sprite := _add_scenery(FENCE, Rect2(16 + variant * 16, 20, 16, 24), foot, Vector2(-7, -22), ghost)
	if not ghost:
		_fence_posts[cell] = sprite

func pick_post_or_cell(point: Vector2) -> Vector2i:
	var cell: Vector2i = grid.cell_at(point)
	# 기둥 머리가 한 칸 위로 돌출된다. 겹치는 곳에서는 화면 앞쪽 기둥을 먼저 검사한다.
	for candidate: Vector2i in [cell + Vector2i.DOWN, cell]:
		var post := _fence_posts.get(candidate) as Sprite2D
		if post != null and post.is_pixel_opaque(post.transform.affine_inverse() * point):
			return candidate
	return cell

func show_tillable_cells(cells: Array[Vector2i]) -> void:
	tillable_cells = cells
	queue_redraw()

func show_work_target(cell: Vector2i) -> void:
	if cell == work_target:
		return
	work_target = cell
	if grid.home.has_point(cell) and not _target_opacity.has(cell):
		_target_opacity[cell] = 0.0
	set_process(true)

func show_world_focus(area: Rect2i) -> void:
	_world_focus_area = area
	queue_redraw()

func _process(delta: float) -> void:
	var transitioning := false
	for cell: Vector2i in _target_opacity.keys():
		var selected := cell == work_target
		var goal := 1.0 if selected else 0.0
		var duration := TARGET_FADE_IN if selected else TARGET_FADE_OUT
		var opacity := move_toward(_target_opacity[cell], goal, delta / duration)
		if opacity == 0.0 and not selected:
			_target_opacity.erase(cell)
		else:
			_target_opacity[cell] = opacity
		if opacity != goal:
			transitioning = true
	set_process(transitioning)
	queue_redraw()

# 미리보기는 작물 아래의 흙빛만 바꾼다.
func _draw_work_target(cell: Vector2i, tile: Rect2) -> void:
	if _world_focus_area.has_point(cell):
		return
	var strength := smoothstep(0.0, 1.0, _target_opacity.get(cell, 0.0))
	if cell in tillable_cells:
		draw_rect(tile, Color(1.0, 0.86, 0.60, 0.032))
	if strength <= 0.0:
		return
	var tint := FIELD_THEME.get_color(&"preview", &"WorkTarget")
	tint.a *= strength
	draw_rect(tile, tint)

func _on_tile_updated(cell: Vector2i) -> void:
	if not grid.is_farmland(cell):
		schedule_cover_refresh()
	if not visible:
		return
	_sync_ripe_glint(cell)
	queue_redraw()

func _sync_ripe_glint(cell: Vector2i) -> void:
	if not grid.can_harvest(cell):
		if _ripe_glints.has(cell):
			_ripe_glints[cell].free()
			_ripe_glints.erase(cell)
		return
	if _ripe_glints.has(cell):
		return
	var glint := AnimatedSprite2D.new()
	glint.sprite_frames = art.ripe_glint
	var pixel_scale: float = grid.tile_size / 32.0
	var variant := texture_variant(cell)
	glint.scale = Vector2.ONE * pixel_scale
	glint.position = grid.cell_center(cell) + Vector2(7 if variant % 2 else -7, -15) * pixel_scale
	add_child(glint)
	_ripe_glints[cell] = glint
	if grid.is_rare(cell):
		var companion := AnimatedSprite2D.new()
		companion.sprite_frames = art.ripe_glint
		companion.position = Vector2(-2 * (glint.position.x - grid.cell_center(cell).x) / pixel_scale, 4)
		companion.scale = Vector2.ONE * 0.75
		companion.modulate = Color("fff1c3")
		glint.add_child(companion)
		companion.play(&"twinkle")
		companion.frame = (variant + 3) % art.ripe_glint.get_frame_count(&"twinkle")
	glint.play(&"twinkle")
	glint.frame = variant % art.ripe_glint.get_frame_count(&"twinkle")

func show_rare_harvest(cell: Vector2i, icon: Texture2D) -> void:
	var pickup := _show_pickup(self, grid.cell_center(cell), icon)
	var chime := AudioStreamPlayer.new()
	chime.stream = preload("res://assets/audio/rare_harvest.wav")
	pickup.add_child(chime)
	chime.play()

func show_wood_pickup(cell: Vector2i, icon: Texture2D, amount: int) -> void:
	var fall: FallingTree = _falling.get(cell)
	if fall:
		fall.converted.connect(_display_pickup.bind(icon, amount, &"WoodPickup"), CONNECT_ONE_SHOT)
	else:
		_display_pickup(to_global(grid.cell_center(cell)), icon, amount, &"WoodPickup")

func show_forage_pickup(cell: Vector2i, item: Resource) -> void:
	_display_pickup(to_global(grid.cell_center(cell)), item.icon, 1, &"ForagePickup")

func _display_pickup(world_position: Vector2, icon: Texture2D, amount: int, effect_name: StringName) -> void:
	# 숲 청크에서는 농장 뷰가 숨겨져 있으므로 공통 월드 부모에 보상을 띄운다.
	var world := get_parent() as Node2D
	var pickup := Node2D.new()
	pickup.name = effect_name
	pickup.position = world.to_local(world_position).round()
	var pixel: float = grid.tile_size / 32.0
	pickup.scale = Vector2.ONE * pixel
	pickup.z_index = 100
	world.add_child(pickup)
	var item_icon := Sprite2D.new()
	item_icon.texture = icon
	item_icon.scale = Vector2.ONE * 10.0 / icon.get_width()
	item_icon.position.x = -7
	pickup.add_child(item_icon)
	var count := Label.new()
	count.theme_type_variation = &"WoodPickupCount"
	count.text = "+%d" % amount
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pickup.add_child(count)
	count.position = Vector2(0, -roundf(count.get_minimum_size().y * 0.5))
	var rise := pickup.create_tween().set_parallel(true)
	rise.tween_property(pickup, "position:y", pickup.position.y - 12 * pixel, 0.76).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	rise.tween_property(pickup, "modulate:a", 0.0, 0.30).set_delay(0.46)
	rise.chain().tween_callback(pickup.queue_free)

func _show_pickup(layer: Node2D, at: Vector2, icon: Texture2D) -> Sprite2D:
	var pickup := Sprite2D.new()
	pickup.texture = icon
	pickup.z_index = 100
	pickup.position = at
	var pixel: float = grid.tile_size / 32.0
	pickup.scale = Vector2.ONE * pixel * 0.75
	layer.add_child(pickup)
	var tween := pickup.create_tween()
	tween.tween_property(pickup, "position:y", pickup.position.y - 25 * pixel, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(pickup, "scale", Vector2.ONE * pixel, 0.22)
	tween.tween_interval(0.22)
	tween.tween_property(pickup, "modulate:a", 0.0, 0.26)
	tween.tween_callback(pickup.queue_free)
	return pickup

func surface_at(cell: Vector2i) -> int:
	if grid.contains(cell):
		return grid.surface_at(cell)
	# 화면 여백으로 나가는 길만 이어 그린다. 이동·경작 범위는 모델이 결정한다.
	var edge := Vector2i(cell.x, clampi(cell.y, 0, grid.size.y - 1))
	return 0 if grid.is_farmland(edge) else grid.surface_at(edge)

func bed_neighbor_mask(cell: Vector2i) -> int:
	var mask := 0
	for index in range(4):
		if grid.is_farmland(cell + NEIGHBORS[index]):
			mask |= 1 << index
	return mask

func _build_footpath() -> void:
	if _footpath.get_parent() == null:
		_footpath.name = "Footpath"
		add_child(_footpath)
		move_child(_footpath, 0)
	_footpath.clear_points()
	if bed_rect.end.y >= grid.home.end.y:
		return
	_footpath.texture = art.footpath
	_footpath.self_modulate = art.background_tint
	_footpath.texture_mode = Line2D.LINE_TEXTURE_TILE
	_footpath.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_footpath.width = TRAIL_WIDTH * grid.tile_size

	var fence: Rect2 = grid.fence_rect()
	var gate_x: float = grid.cell_center(grid.boundary.gate_cell()).x
	var exit_y: int = grid.home.end.y - 1
	var ends := PackedInt32Array()
	for x in range(grid.home.position.x, grid.home.end.x):
		if grid.surface_at(Vector2i(x, exit_y)) == grid.Surface.SOIL:
			ends.append(x)
	if ends.is_empty():
		return
	var exit_x: float = (ends[0] + ends[-1] + 1) * 0.5 * grid.tile_size
	var bottom: float = grid.home.end.y * grid.tile_size
	_footpath.add_point(Vector2(gate_x, bed_rect.end.y * grid.tile_size))
	# 기둥 사이는 곧게 통과하고, 굽이의 시작과 끝은 남북 방향으로 이어진다.
	var steps := maxi(2, ceili((bottom - fence.end.y) / (grid.tile_size * 0.25)))
	for i in range(steps + 1):
		var t := float(i) / steps
		_footpath.add_point(Vector2(lerpf(gate_x, exit_x, smoothstep(0.0, 1.0, t)), lerpf(fence.end.y, bottom, t)))
	if grid.size == grid.home.size:
		_footpath.add_point(Vector2(exit_x, bottom + grid.tile_size))

func _build_shop_path() -> void:
	if _shop_path.get_parent() == null:
		_shop_path.name = "ShopPath"
		add_child(_shop_path)
		move_child(_shop_path, 0)
	_shop_path.clear_points()
	if not grid.shop_bounds.has_area():
		return
	var door: Vector2 = grid.shop_door
	for i in range(1, _footpath.get_point_count()):
		var a := _footpath.get_point_position(i - 1)
		var b := _footpath.get_point_position(i)
		if a.y > door.y or b.y < door.y or b.y <= a.y:
			continue
		var junction := a.lerp(b, (door.y - a.y) / (b.y - a.y))
		_shop_path.texture = art.footpath
		_shop_path.texture_mode = Line2D.LINE_TEXTURE_TILE
		_shop_path.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		_shop_path.self_modulate = art.background_tint
		_shop_path.width = grid.tile_size * 0.72
		_shop_path.points = PackedVector2Array([door - Vector2(grid.tile_size * 0.5, 0), junction])
		return

func _on_shop_path(foot: Vector2) -> bool:
	if _shop_path.get_point_count() < 2:
		return false
	var nearest := Geometry2D.get_closest_point_to_segment(foot, _shop_path.points[0], _shop_path.points[1])
	return foot.distance_to(nearest) < _shop_path.width * 0.5 + grid.tile_size * 0.12

func cultivated_neighbor_mask(cell: Vector2i, watered_only: bool = false) -> int:
	var mask := 0
	for index in range(NEIGHBORS.size()):
		var neighbor: Vector2i = cell + NEIGHBORS[index]
		if grid.surface_at(neighbor) == 2 and (not watered_only or grid.is_watered(neighbor)):
			mask |= 1 << index
	return mask

func texture_variant(cell: Vector2i) -> int:
	# 상태나 재그리기 횟수와 무관하게 흙덩이의 위치를 좌표에 고정한다.
	var noise := ((cell.x * 73856093) ^ (cell.y * 19349663)) & 0x7fffffff
	noise = (noise ^ (noise >> 13)) * 1274126177
	noise ^= noise >> 16
	return posmod(noise, 8)

func _draw_weeds(tile: Rect2, variant: int) -> void:
	const GRASS := preload("res://assets/field_events/weed.png")
	# 왼쪽 잎, 온전한 풀, 오른쪽 잎. 각각의 밑동 사이에 흙이 드러난다.
	const REGIONS := [Rect2(0, 1, 4, 5), Rect2(0, 0, 9, 6), Rect2(5, 1, 4, 5)]
	const ORIGINS := [Vector2(3, 16), Vector2(18, 23), Vector2(25, 5)]
	var pixel := tile.size.x / 32.0
	for index in REGIONS.size():
		var region: Rect2 = REGIONS[index]
		var origin: Vector2 = ORIGINS[index]
		if variant % 2 == 1:
			origin.x = 32 - region.size.x - origin.x
		var target := Rect2((tile.position + origin * pixel).round(), region.size * pixel)
		draw_texture_rect_region(GRASS, target, region, art.background_tint)

func _draw() -> void:
	if grid == null:
		return
	var to_local_space := get_global_transform_with_canvas().affine_inverse()
	var first: Vector2i = grid.cell_at(to_local_space * Vector2.ZERO)
	var last: Vector2i = grid.cell_at(to_local_space * get_viewport_rect().end)
	if grid.size != grid.home.size:
		var area: Rect2i = grid.boundary.bounds
		if grid.home.has_point(work_target):
			area = area.merge(Rect2i(work_target, Vector2i.ONE))
		first = first.max(area.position)
		last = last.min(area.end - Vector2i.ONE)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			var tile := Rect2(Vector2(cell) * grid.tile_size, Vector2.ONE * grid.tile_size)
			var surface := surface_at(cell)
			var variant := texture_variant(cell)
			if surface == 2:
				var cultivated_index: int = TransitionLayout.INDEX_BY_MASK[cultivated_neighbor_mask(cell)]
				_draw_art_region(TILLED, tile, Rect2(variant * 32, cultivated_index * 32, 32, 32))
				if grid.is_watered(cell):
					var wet_index: int = TransitionLayout.INDEX_BY_MASK[cultivated_neighbor_mask(cell, true)]
					_draw_art_region(WET_TILLED, tile, Rect2(variant * 32, wet_index * 32, 32, 32))
				if grid.is_fertilized(cell):
					_draw_art_region(FERTILIZER, tile, Rect2((variant % 4) * 32, 0, 32, 32))
				_draw_work_target(cell, tile)
				var crop: Resource = grid.planted_crop(cell)
				if crop != null:
					if grid.events.has_weed(cell):
						_draw_weeds(tile, variant)
					var side: int = crop.stages.get_height()
					var stage: int = grid.visual_stage(cell)
					var crop_rect := tile.grow(-tile.size.x / 8.0)
					# 제철 작물은 재성숙 시 회차별 곁꽃과 새 송이를 보여 준다.
					if grid.events.recovering(cell):
						draw_texture_rect(preload("res://assets/field_events/green_strawberry.png"), crop_rect, false)
					elif grid.is_rare(cell) and (grid.harvest_count(cell) == 0 or crop.show_rare_art_on_regrowth):
						draw_texture_rect(crop.rare_art, crop_rect, false)
					else:
						draw_texture_rect_region(crop.stages, crop_rect, Rect2(stage * side, 0, side, side))
					if cell == grid.events.pest_cell:
						var beetle := preload("res://assets/pests/leaf_beetle_field.png")
						var size := (Vector2(beetle.get_size()) * tile.size.x / 32.0).round()
						draw_texture_rect(beetle, Rect2((tile.position + tile.size * Vector2(0.66, 0.38) - size * 0.5).round(), size), false)
				continue
			if grid.is_farmland(cell):
				_draw_art_region(UNTILLED, tile, Rect2((variant % 4) * 32, 0, 32, 32))
				_draw_work_target(cell, tile)
				continue
			if grid.size != grid.home.size:
				_draw_work_target(cell, tile)
				continue
			_draw_art_region(TERRAIN, tile, Rect2((variant % 4) * 32, 0, 32, 32))
			_draw_work_target(cell, tile)
	if not grid.boundary.extra.is_empty():
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var cell := Vector2i(x, y)
				if grid.is_farmland(cell):
					_draw_exposed_rim(cell)
	if not grid.boundary.drops.is_empty():
		var icon: Texture2D = preload("res://config/items/wooden_fence.tres").icon
		for cell: Vector2i in grid.boundary.drops:
			var extent: Vector2 = Vector2(22, 14) * grid.tile_size / 32.0
			draw_texture_rect(icon, Rect2(grid.cell_center(cell) - extent * 0.5, extent), false)
	if grid.boundary.extra.is_empty():
		_draw_original_rim()
	if grid.size == grid.home.size and _footpath.get_point_count() > 0:
		var end_index := _footpath.get_point_count() - 1
		var end := _footpath.get_point_position(end_index)
		end.y = maxi(grid.size.y + 1, last.y + 1) * grid.tile_size
		if end != _footpath.get_point_position(end_index):
			_footpath.set_point_position(end_index, end)

func show_fence_preview(cell: Vector2i, allowed: bool) -> void:
	if fence_preview == cell and _preview_allowed == allowed:
		return
	fence_preview = cell
	_preview_allowed = allowed
	_fence_guide.visible = cell != NO_FENCE
	if _fence_guide.visible:
		_fence_guide.present(Rect2i(cell, Vector2i.ONE), grid.tile_size, allowed)
	for sprite in _fence_ghost.get_children():
		sprite.free()
	if cell != NO_FENCE and not grid.boundary.posts.has(cell):
		var directions: Array[Vector2i] = grid.boundary.connections(cell)
		if allowed:
			for dir in directions:
				_add_rail(cell, dir, true)
		_add_post(cell, directions, true)
		_fence_ghost.modulate = Color("#a5e98a") if allowed else Color("#e76550")
	queue_redraw()

func _draw_exposed_rim(cell: Vector2i) -> void:
	# 승인된 96px 테두리 시트에서 외부와 맞닿은 면의 띠만 사용한다.
	var mask := bed_neighbor_mask(cell)
	if mask == 15:
		return
	var scale_factor: float = grid.tile_size / 32.0
	var origin: Vector2 = Vector2(cell) * grid.tile_size
	for side in 4:
		if mask & (1 << side):
			continue
		var axis := Vector2.RIGHT if side % 2 == 0 else Vector2.DOWN
		var across := Vector2.ONE - axis
		var starts_at_end := side in [1, 2]
		for half in 2:
			var neighbor := Vector2i(axis) * (-1 if half == 0 else 1)
			var outer_corner: bool = not grid.is_farmland(cell + neighbor)
			var offset := axis * (half * 16) + across * (24 if starts_at_end else 0)
			var sample := axis * ((0 if half == 0 else 80) if outer_corner else (32 + half * 16)) + across * (88 if starts_at_end else 0)
			var span := axis * 16 + across * 8
			_draw_art_region(art.bed_rim, Rect2(origin + offset * scale_factor, span * scale_factor), Rect2(sample, span))

func _draw_original_rim() -> void:
	var rim_scale: float = grid.tile_size / (32.0 * art.density(art.bed_rim))
	draw_set_transform(Vector2(bed_rect.position) * grid.tile_size, 0, Vector2.ONE * rim_scale)
	draw_style_box(_bed_rim, Rect2(Vector2.ZERO, Vector2(bed_rect.size) * grid.tile_size / rim_scale))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

# PNG에서 지정 영역을 표시할 뿐 픽셀·도형으로 그래픽을 생성하지 않는다.
func _draw_art_region(texture: Texture2D, target: Rect2, logical_source: Rect2) -> void:
	draw_texture_rect_region(texture, target, art.source_region(texture, logical_source), art.background_tint)

func near_home_path(cell: Vector2i, margin: float) -> bool:
	var foot: Vector2 = grid.cell_center(cell)
	for path in [_footpath, _shop_path]:
		for i in range(1, path.points.size()):
			var nearest := Geometry2D.get_closest_point_to_segment(foot, path.points[i - 1], path.points[i])
			if foot.distance_to(nearest) < path.width * 0.5 + margin:
				return true
	return false

# 최초 배치 때 실제 길과 구조물의 영역으로 농장 주변 채집 후보를 정한다.
func is_open_meadow(cell: Vector2i) -> bool:
	var foot: Vector2 = grid.cell_center(cell)
	var clearance: float = grid.tile_size * 0.45
	if grid.surface_at(cell) != grid.Surface.GRASS or grid.fence_rect().grow(clearance).has_point(foot):
		return false
	if grid.shop_bounds.has_area() and (grid.shop_bounds.grow(clearance).has_point(foot) or grid.at_shop_door(foot)):
		return false
	if near_home_path(cell, clearance):
		return false
	for sprite in _scenery:
		if (sprite.transform * sprite.get_rect()).grow(clearance).has_point(foot):
			return false
	return true
