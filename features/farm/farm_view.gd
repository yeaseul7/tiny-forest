extends Node2D

const PlotArt := preload("res://features/farm/plot_art.gd")
const ObjectLight := preload("res://features/farm/object_light.gd")
const GroundShadow := preload("res://features/farm/ground_shadow.gd")

# 회관 원화 하단에서 실제 접지선까지의 논리 픽셀. 본채의 투명 여백과
# 받침돌·평상 다리·사선 담장의 두께를 제외하고 주민의 발과 비교한다.
const HALL_BASE_INSET := {
	&"house": [9], &"jars": [5], &"platform": [3],
	&"wall_left": [6, 14, 23], &"wall_right": [23, 14, 6],
}

@export var art: Resource = preload("res://config/art/default_farm_art.tres")

signal season_art_changed
signal cover_obstacles_changed(animate_removals: bool)

const NatureRules := preload("res://config/art/undergrowth_rules.gd")
const NATURE := preload("res://config/art/undergrowth_rules.tres")
var _harvest_cell := Vector2i(-1, -1)
var _pulled_cell := Vector2i(-1, -1)
var _weed_view_cell := Vector2i(-1, -1)

var _water_cell := Vector2i(-1, -1)
var _water_angle := 0.0

func pose_watered_crop(cell: Vector2i, angle: float) -> void:
	if angle == 0.0 or grid.visual_stage(cell) <= 0:
		angle = 0.0
	if angle == _water_angle and (angle == 0.0 or cell == _water_cell):
		return
	_water_cell = cell
	_water_angle = angle
	queue_redraw()

func pose_harvest(cell: Vector2i) -> void:
	if _ripe_glints.has(_harvest_cell):
		_ripe_glints[_harvest_cell].show()
	_harvest_cell = cell
	if _ripe_glints.has(cell):
		_ripe_glints[cell].hide()
	queue_redraw()

func pose_weed(cell: Vector2i, standing: Vector2i) -> void:
	_weed_view_cell = standing
	if _pulled_cell != cell:
		_pulled_cell = cell
		queue_redraw()

var _cover_dirty := false
var _animate_cover_removals := false
const COVER_REMOVAL := preload("res://features/farm/cover_removal.tscn")

var _spring_art: Resource
var _season := ""
var _december_trees := false
@onready var _winter_clock := Timer.new()
@onready var _drift_clock := Timer.new()
var _petals := false
var _drift_random := RandomNumberGenerator.new()
@onready var _snowman := Sprite2D.new()

var TERRAIN: Texture2D:
	get: return art.terrain
var TILLED: Texture2D:
	get: return art.tilled
var WET_TILLED: Texture2D:
	get: return art.wet_tilled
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
var _stumps: Dictionary[Vector2i, Sprite2D] = {}
const Tilling := preload("res://features/tools/tilling.gd")
var _focused_tree: Sprite2D
var _faded_trees: Dictionary[Vector2i, bool] = {}
const TREE_BEHIND_ALPHA := 0.27
const PLAYER_SAMPLES := [Vector2(0, -28), Vector2(-6, -25), Vector2(6, -25),
		Vector2(0, -16), Vector2(-5, -11), Vector2(5, -11), Vector2(0, -5)]
var _blocked_tree_hint: Label
var _shakes: Dictionary[Vector2i, Tween] = {}
const BUSH_FEET := [Vector2i(232, 184), Vector2i(207, 201), Vector2i(434, 123),
	Vector2i(466, 145), Vector2i(423, 275), Vector2i(108, 296), Vector2i(596, 238)]
const MEADOW_SEED := 57319
var _bed_rim := StyleBoxTexture.new()
var _rim_layer := Node2D.new()
# 길은 단일 PNG를 중심선 방향으로 반복해 표시한다. 폭은 논리 타일 단위다.
const TRAIL_WIDTH := 0.90
## 우디 원본 셀에서 발바닥이 닿는 y(48×88px 셀 기준).
const WOODY_FOOT_Y := 84.0
var _lane_material: ShaderMaterial
var _footpath := Line2D.new()
var _cabin_path := Line2D.new()
var _shop_path := Line2D.new()
var _woody_path := Line2D.new()
var _hall_path := Line2D.new()
var _grandmother_path := Line2D.new()
var _grandmother_dog: Sprite2D
var _kennel_dog: Sprite2D
var _couple_path := Line2D.new()
var _headman_path := Line2D.new()
var _gate_path := Line2D.new()
var _path_distances: Dictionary[Vector2i, float] = {}
var ground_details := Node2D.new()
const TransitionLayout = preload("res://assets/terrain/transition_layout.gd")
const NEIGHBORS = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT,
	Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]

var grid: RefCounted
var _scenery: Array[Sprite2D] = []
var _window_glows: Array[Sprite2D] = []
var _window_strength := 0.0
var _cabin: Sprite2D
var _construction := -1
var _hammer: AudioStreamPlayer2D
var _home_door: Sprite2D
var _door_open := 0.0
var _shop_door: Sprite2D
var _shop_door_open := 0.0
var shopkeeper: Sprite2D
const CoupleMotion := preload("res://features/greeting/couple_motion.gd")
var _couple: CoupleMotion
var _couple_talking := false
var _couple_direction := Vector2.ZERO
var _couple_door: Sprite2D
var _couple_door_target := false
var _couple_door_tween: Tween
var _woody: Sprite2D
## 비 오는 날에는 의뢰 없이 집 앞에 서 있던 주민(우디)을 집 안에 있는 것으로 보고 숨긴다.
var residents_sheltered := false
var _woody_marker := false
var _ripe_glints: Dictionary[Vector2i, AnimatedSprite2D] = {}
var tillable_cells: Array[Vector2i] = []
var till_row: Array[Vector2i] = []
const NO_FENCE := Vector2i(-1, -1)
var fence_preview := NO_FENCE
var _preview_allowed := false
var _fence_ghost := Node2D.new()
const PlacementGuide := preload("res://features/world/placement_guide.gd")
var _fence_guide := PlacementGuide.new()
var _fence_posts: Dictionary[Vector2i, Sprite2D] = {}
var _move_sprite: CanvasItem
var _move_alpha := 1.0
var _move_plot := Vector2i(-1, -1)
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
	_drift_clock.timeout.connect(_drift_from_tree)
	add_child(_drift_clock)

# 화면에 있는 나무에서만 기존 꽃잎·낙엽 원화를 흘린다. 채집물과 나무 상태는 건드리지 않는다.
func set_term(term: String) -> void:
	_drift_clock.stop()
	_petals = term in ["춘분", "청명"]
	if _petals or term in ["추분", "한로", "상강"]:
		_drift_clock.start(1.2 if term in ["춘분", "상강"] else 2.4)

func _drift_from_tree() -> void:
	if not is_visible_in_tree() or grid == null:
		return
	var area := get_canvas_transform().affine_inverse() * get_viewport_rect()
	var candidates: Array[Sprite2D] = []
	for trees in [_trees, forest_trees]:
		for cell in trees:
			var tree: Sprite2D = trees[cell]
			if _petals and tree.texture != art.cherry_trees:
				continue
			if area.has_point(tree.global_position + Vector2.UP * 64) and tree.is_visible_in_tree():
				candidates.append(tree)
	if candidates.is_empty():
		return
	var source := candidates[_drift_random.randi_range(0, candidates.size() - 1)]
	var leaves := CPUParticles2D.new()
	leaves.texture = _leaf_for(source.texture)
	leaves.position = Vector2(0, -63) * art.structure_density
	leaves.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	leaves.emission_rect_extents = Vector2(23, 9) * art.structure_density
	leaves.amount = 4
	leaves.lifetime = 2.6
	leaves.direction = Vector2(1, 1)
	leaves.spread = 36
	leaves.initial_velocity_min = 8
	leaves.initial_velocity_max = 16
	leaves.gravity = Vector2(0, 9)
	leaves.angular_velocity_min = -100
	leaves.angular_velocity_max = 100
	leaves.one_shot = true
	leaves.finished.connect(leaves.queue_free)
	source.add_child(leaves)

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
const Autumn := preload("res://features/progression/autumn_forage.gd")
const AUTUMN_TREES := {
	"chestnut": preload("res://assets/structures/seasons/autumn/chestnut_trees.png"),
	"ginkgo": preload("res://assets/structures/seasons/autumn/ginkgo_trees.png"),
	"walnut": preload("res://assets/structures/seasons/autumn/walnut_trees.png"),
	"pine_cone": preload("res://assets/structures/seasons/autumn/pine_cone_trees.png"),
}

func tree_texture(cell: Vector2i) -> Texture2D:
	if _season == "autumn":
		var harvest := Autumn.species(grid, cell)
		if AUTUMN_TREES.has(harvest):
			return AUTUMN_TREES[harvest]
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
	if _rim_layer.material != null:
		_rim_layer.material.set_shader_parameter("soil_atlas", art.terrain)
	_rim_layer.queue_redraw()
	_footpath.texture = art.footpath
	_cabin_path.texture = art.footpath
	_shop_path.texture = art.footpath
	_headman_path.texture = art.footpath
	_gate_path.texture = art.footpath
	_woody_path.texture = art.footpath
	_hall_path.texture = art.footpath
	_grandmother_path.texture = art.footpath
	_couple_path.texture = art.footpath
	for sprite in _scenery:
		if sprite.has_meta("garden"):
			_set_garden_art(sprite)
		elif sprite.texture == previous.meadow_details:
			sprite.texture = art.meadow_details
	if _lane_material != null:
		_lane_material.set_shader_parameter("terrain", art.terrain)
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

# 집을 옮기면 원화 위치와 집터에 가려지는 풀·덤불 장식만 다시 맞춘다.
func _place_cabin(refresh_cover := true) -> void:
	if _cabin == null or not is_instance_valid(_cabin) or not grid.cabin_lot.has_area():
		return
	_cabin.position = Vector2(grid.cabin_anchor) * grid.tile_size
	if grid.house.finished:
		var texture: Texture2D = art.starter_cabins[grid.CABIN_COLORS.find(grid.cabin_color)]
		_cabin.texture = texture
		_cabin.region_rect = Rect2(Vector2.ZERO, texture.get_size())
		_cabin.offset = -texture.get_size() * Vector2(0.5, 1)
		_cabin.scale = Vector2.ONE * grid.cabin_scale * grid.tile_size / 32.0
		var glow := _cabin.get_node("WindowGlow") as Sprite2D
		glow.position = _cabin.offset + Vector2(25, 53)
		glow.scale = Vector2(39, 40) / glow.texture.get_size()
		if not _cabin.has_node("Chimney"):
			var chimney := preload("res://features/cabin/chimney.gd").new()
			chimney.name = "Chimney"
			chimney.home = grid.house
			chimney.position = _cabin.offset + Vector2(43, 16)
			_cabin.add_child(chimney)
	_set_path(_cabin_path, "CabinPath", grid.village_paths.cabin, 0.51)
	if refresh_cover:
		if grid.layout.generation == 2:
			_set_path(_hall_path, "VillageHallPath", grid.village_paths.hall, 0.67)
		schedule_cover_refresh()

func show_construction(phase: int) -> void:
	if _cabin == null or phase == _construction:
		return
	_construction = phase
	var previous := _cabin.get_node_or_null("Supplies")
	if previous:
		previous.free()
	if phase not in [0, 1]:
		return
	var supplies := Node2D.new()
	supplies.name = "Supplies"
	_cabin.add_child(supplies)
	supplies.scale = Vector2.ONE / _cabin.scale * grid.tile_size / 32.0
	# 공사 중에도 텐트로 출입한다. 우디가 일하는 왼쪽과 입구는 비워 둔다.
	if phase == 0:
		_construction_part(supplies, art.cabin_lumber, Vector2(44, -8), 38)
		_construction_part(supplies, art.cabin_stones, Vector2(46, 0), 29)
	else:
		_construction_part(supplies, art.cabin_walls, Vector2(0, -2), 126)

func _construction_part(parent: Node2D, texture: Texture2D, foot: Vector2, width: float) -> void:
	var part := Sprite2D.new()
	part.texture = texture
	part.position = foot
	part.offset = Vector2(0, -texture.get_height() * 0.5)
	part.scale = Vector2.ONE * width / texture.get_width()
	part.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	parent.add_child(part)

func set_builder(working: bool) -> void:
	_woody.stand()
	_woody.position = grid.woody_foot
	_woody.action_animation = &"hammer" if working else &"split"
	if working:
		_woody.play_action()
		if not is_instance_valid(_hammer):
			_hammer = AudioStreamPlayer2D.new()
			_hammer.bus = &"Effects"
			_hammer.stream = preload("res://assets/audio/axe_hit.wav")
			_hammer.max_distance = grid.tile_size * 7
			_hammer.volume_db = -10
			_woody.add_child(_hammer)
			_woody.hammer_struck.connect(_play_hammer)

func _play_hammer() -> void:
	if grid.woody_building and _woody.is_visible_in_tree():
		_hammer.play()

func cover_blocked(cell: Vector2i) -> bool:
	return grid.couple_home.lot.has_point(cell) or grid.cabin_lot.has_point(cell) or grid.is_farmland(cell) or grid.has_ground_object(cell) or grid.is_shop_clearing(cell) or grid.is_headman_site(cell) or grid.is_woody_site(cell) or grid.bench_bounds.has_point(grid.cell_center(cell))

func nature_index(cell: Vector2i, variant: int, verge: bool, wooded: bool) -> int:
	var patch: float = grid.woodland_noise.get_noise_2d(cell.x * 1.8 + 37, cell.y * 1.8 - 19)
	var season := _season if NATURE.cover.has(_season) else "spring"
	var index := NATURE.choose(cell, grid.world_seed ^ variant, season, patch, verge, wooded)
	# 제거한 4×5 undergrowth 시트의 장식은 배치하지 않는다.
	if index < NatureRules.FLOWERS:
		return -1
	if art.spring_flowers == null and index >= NatureRules.FLOWERS and index < NatureRules.BUSHES:
		return NatureRules.SHORT_GRASS
	return index

func _choose_home_cover() -> void:
	for sprite: Sprite2D in ground_details.get_children():
		var cell: Vector2i = grid.cell_at(sprite.position)
		var verge := near_home_path(cell, grid.tile_size * 1.7)
		var index := nature_index(cell, sprite.get_meta("variant"), verge, false)
		if sprite.has_meta("grove_cover"):
			index = sprite.get_meta("grove_cover")
			if art.spring_flowers == null and index < NatureRules.BUSHES:
				index = NatureRules.SHORT_GRASS
		if verge and near_home_path(cell, grid.tile_size * 0.4):
			index = -1
		sprite.set_meta("cover_index", index)
		if index < 0:
			continue
		match NatureRules.source(index):
			NatureRules.ROCK_ATLAS: sprite.texture = art.mossy_rock
			2: sprite.texture = art.spring_flowers
			_: sprite.texture = art.meadow_details
		sprite.region_rect = art.source_region(sprite.texture, Rect2(NatureRules.coords(index) * 32, Vector2i(32, 32)))
		# 잔디 셀 안에서만 그림을 흔들어 밭이나 길 경계를 넘어가지 않게 한다.
		var center: Vector2 = grid.cell_center(cell)
		var jitter: Vector2 = ((sprite.position - center) / sprite.scale).clamp(Vector2(-1,-1), Vector2(1,1))
		sprite.offset = (center - sprite.position) / sprite.scale - sprite.region_rect.size / 2.0 + jitter

func schedule_cover_refresh(animate_removals := false) -> void:
	_animate_cover_removals = _animate_cover_removals or animate_removals
	if not _cover_dirty and is_inside_tree():
		_cover_dirty = true
		refresh_cover_obstacles.call_deferred()

func refresh_cover_obstacles() -> void:
	_cover_dirty = false
	var animate_removals := _animate_cover_removals
	_animate_cover_removals = false
	if grid == null or not is_inside_tree():
		return
	for sprite: Sprite2D in ground_details.get_children():
		var cell: Vector2i = grid.cell_at(sprite.position)
		var on_path := sprite.has_meta("grove_cover") and near_home_path(cell, grid.tile_size * 0.65)
		_set_cover_visible(sprite, int(sprite.get_meta("cover_index", -1)) >= 0 and not cover_blocked(cell) and not on_path, animate_removals)
	for sprite in _scenery:
		if sprite.texture == art.meadow_details and not sprite.has_meta("yard_shrub"):
			var cell: Vector2i = grid.cell_at(sprite.position)
			_set_cover_visible(sprite, not cover_blocked(cell) and not near_home_path(cell, grid.tile_size * 0.4), animate_removals)
	_refresh_snowman()
	cover_obstacles_changed.emit(animate_removals)

func _set_cover_visible(sprite: Sprite2D, show_cover: bool, animate_removals: bool) -> void:
	if animate_removals and not show_cover and sprite.is_visible_in_tree():
		show_cover_removed(sprite.global_position)
	sprite.visible = show_cover

func show_cover_removed(world_position: Vector2) -> void:
	var effect := COVER_REMOVAL.instantiate() as AnimatedSprite2D
	var pixel: float = grid.tile_size / 32.0
	effect.scale = Vector2.ONE * pixel
	effect.animation_finished.connect(effect.queue_free)
	add_sibling(effect)
	effect.global_position = world_position
	effect.play(&"puff")
	var leaves: CPUParticles2D = effect.get_node("Leaves")
	leaves.texture = art.oak_leaf
	leaves.emitting = true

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
			if grid.forage.has(cell) or grid.picked_bush_cells.has(cell):
				continue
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
	GroundShadow.fit(_snowman, Vector2(26, 7) * art.structure_density, Vector2.ZERO, true)
	_snowman.show()

func _leaf_for(tree: Texture2D) -> Texture2D:
	return art.cherry_leaf if tree == art.cherry_trees else art.oak_leaf

func configure(farm_grid: RefCounted, placement_ground: Node2D = null) -> void:
	if grid != farm_grid:
		_path_distances.clear()
	if grid != null:
		grid.boundary_changed.disconnect(_refresh_boundary)
		grid.tile_updated.disconnect(_on_tile_updated)
		grid.tree_felled.disconnect(_on_tree_felled)
		grid.stumps_changed.disconnect(_sync_stumps)
		grid.workbench_changed.disconnect(schedule_cover_refresh)
		grid.chests_changed.disconnect(schedule_cover_refresh)
		grid.structure_placed.disconnect(schedule_cover_refresh.bind(true))
		grid.cabin_moved.disconnect(_place_cabin)
	grid = farm_grid
	if _fence_ghost.get_parent() == null:
		_fence_ghost.name = "FencePreview"
		_fence_ghost.y_sort_enabled = true
		add_child(_fence_ghost)
		_fence_guide.hide()
		var ground: Node2D = placement_ground if placement_ground != null else self
		ground.add_child(_fence_guide)
	show_fence_preview(NO_FENCE, false)
	work_target = Vector2i(-1, -1)
	tillable_cells = []
	till_row = []
	_target_opacity.clear()
	set_process(false)
	grid.boundary_changed.connect(_refresh_boundary)
	grid.tile_updated.connect(_on_tile_updated)
	grid.tree_felled.connect(_on_tree_felled)
	grid.stumps_changed.connect(_sync_stumps)
	for stump in _stumps.values():
		if is_instance_valid(stump):
			stump.free()
	_stumps.clear()
	_sync_stumps.call_deferred()
	grid.workbench_changed.connect(schedule_cover_refresh)
	grid.chests_changed.connect(schedule_cover_refresh)
	grid.structure_placed.connect(schedule_cover_refresh.bind(true))
	grid.cabin_moved.connect(_place_cabin)
	_trees.clear()
	_shakes.clear()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for sprite in _scenery:
		sprite.free()
	_scenery.clear()
	_window_glows.clear()
	if ground_details.get_parent() == null:
		ground_details.name = "MeadowDetails"
		add_child(ground_details)
	for detail in ground_details.get_children():
		detail.free()
	ground_details.modulate = art.background_tint
	_build_village_paths()
	_scatter_ground_details()
	var world_size: Vector2 = Vector2(grid.home.size) * grid.tile_size
	var pixel_scale: float = grid.tile_size / 32.0
	for cell: Vector2i in grid.tree_feet:
		if not grid.home.has_point(cell) or grid.regrown_trees.has(cell):
			continue
		var foot: Vector2 = grid.tree_feet[cell]
		var variant: int = grid.tree_variants[cell]
		var tree := _add_scenery(tree_texture(cell), Rect2(96 * variant, 0, 96, 112), foot / pixel_scale, Vector2(-48, -102))
		tree.scale *= grid.village_tree_scale(cell)
		GroundShadow.tree(tree)
		_trees[cell] = tree
	for i in range(BUSH_FEET.size()):
		var foot: Vector2 = Vector2(grid.home.position) * grid.tile_size + (Vector2(BUSH_FEET[i]) * world_size / Vector2(640, 384)).round()
		var box := Rect2(foot - Vector2(16, 32) * pixel_scale, Vector2(32, 32) * pixel_scale)
		if grid.has_ground_object(grid.cell_at(foot)) or grid.farm_meadow.has_point(grid.cell_at(foot)) or grid.couple_home.lot.has_point(grid.cell_at(foot)) or box.intersects(grid.woody_base) or grid.village_paths.woody_cells.has(grid.cell_at(foot)) or box.intersects(grid.cabin_base) or box.intersects(grid.shop_bounds) or box.intersects(grid.fence_rect()) or grid.surface_at(grid.cell_at(foot)) != 0:
			continue
		_add_scenery(art.meadow_details, Rect2((4 + i % 2) * 32, 0, 32, 32), foot / pixel_scale, Vector2(-16, -32))
	_cabin = null
	_construction = -1
	var cabin: Texture2D = art.starter_home_texture(grid.CABIN_COLORS.find(grid.cabin_color))
	if grid.cabin_lot.has_area() and cabin != null:
		var cabin_size: Vector2 = cabin.get_size() / art.density(cabin)
		_cabin = _add_scenery(cabin, Rect2(Vector2.ZERO, cabin_size), Vector2.ZERO, Vector2(-cabin_size.x / 2, -cabin_size.y))
		_cabin.scale *= grid.cabin_scale
		_cabin.name = "StarterCabin"
		if cabin == art.starter_tent:
			_add_window_glow(_cabin, Vector2(35, 50), Vector2(63, 57))
		else:
			_add_window_glow(_cabin, Vector2(25, 53), Vector2(39, 40))
		_place_cabin(false)
	else:
		# 집터가 없는 작은 맵에서도 빈 길을 뷰와 함께 해제한다.
		_set_path(_cabin_path, "CabinPath", PackedVector2Array(), 0.51)
	_build_couple_home()
	_build_grandmother_home()
	_build_village_hall(pixel_scale)
	if grid.woody_lot.has_area():
		var size: Vector2 = art.woody_house.get_size() / art.density(art.woody_house)
		var house := _add_scenery(art.woody_house, Rect2(Vector2.ZERO, size), grid.woody_door / pixel_scale, Vector2(-size.x * 0.5, -size.y))
		house.scale *= grid.woody_house_scale
		house.name = "WoodyHouse"
		_add_window_glow(house, Vector2(70, 56), Vector2(36, 30))
		var block_texture := preload("res://assets/structures/chopping_block.png")
		var yard_block := _add_scenery(block_texture, Rect2(Vector2.ZERO, block_texture.get_size()), grid.workshop_foot / pixel_scale, Vector2.ZERO)
		yard_block.name = "WoodyChoppingBlock"
		var body: Vector2 = art.woody.get_size() / art.density(art.woody)
		var woody := _add_scenery(art.woody, Rect2(Vector2.ZERO, body), grid.woody_foot / pixel_scale, Vector2(-body.x * 0.5, -WOODY_FOOT_Y / art.density(art.woody)))
		yard_block.region_enabled = false
		yard_block.scale = woody.scale
		# 도끼가 닿는 그림은 그대로 두고 받침대 밑동을 독립된 정렬 기준으로 쓴다.
		yard_block.position += Vector2(33, 8) * yard_block.scale
		yard_block.offset = Vector2(-16, -28)
		ObjectLight.apply(yard_block, yard_block.get_rect())
		GroundShadow.fit(yard_block, Vector2(29, 8), Vector2.ZERO, true)
		woody.name = "Woody"
		woody.enable_sun_shadow()
		woody.visible = not residents_sheltered
		_woody = woody
		var marker := preload("res://features/greeting/request_marker.tscn").instantiate() as Sprite2D
		marker.scale = Vector2.ONE * 0.75 * art.density(art.woody)
		# 도끼를 높이 든 프레임은 원화 위로 2px 더 나온다. 작업 중에도 꼬리 위치는 고정한다.
		marker.position.y = -(WOODY_FOOT_Y + 2) - 10 * marker.scale.y
		marker.visible = _woody_marker
		woody.add_child(marker)
	if grid.headman_lot.has_area() and art.headman_house:
		var house_size: Vector2 = art.headman_house.get_size() / art.density(art.headman_house)
		var house := _add_scenery(art.headman_house, Rect2(Vector2.ZERO, house_size), grid.headman_door / pixel_scale, Vector2(-house_size.x / 2, -house_size.y))
		house.name = "HeadmanHouse"
		for x in [23, 74]:
			_add_window_glow(house, Vector2(x, 51), Vector2(32, 32))
		house.scale *= grid.headman_house_scale
		_home_door = _add_door(house, Rect2(36, 43, 25, 28), Vector2(35, 44))
		set_headman_door_open(_door_open)
		if art.headman_flag:
			var size: Vector2 = art.headman_flag.get_size() / art.density(art.headman_flag)
			var flag := _add_scenery(art.headman_flag, Rect2(Vector2.ZERO, size), grid.headman_door / pixel_scale + Vector2(-34, 9) * grid.headman_house_scale, Vector2(-2, -size.y))
			flag.name = "HeadmanFlag"
			GroundShadow.fit(flag, Vector2(7, 3), Vector2.ZERO, true)
	if grid.shop_bounds.has_area():
		var shop_base: Vector2 = grid.shop_bounds.position / pixel_scale + Vector2(0, 113) * grid.shop_scale
		var shop := _add_scenery(art.seed_shop, Rect2(0, 0, 144, 130), shop_base, Vector2(0, -113))
		shop.name = "SeedShop"
		shop.scale *= grid.shop_scale
		_add_window_glow(shop, Vector2(84, 78), Vector2(52, 36))
		_shop_door = _add_door(shop, Rect2(37, 71, 24, 37), Vector2(36, 105))
		set_shop_door_open(_shop_door_open)
		if art.shopkeeper and shopkeeper == null:
			shopkeeper = _add_scenery(art.shopkeeper, Rect2(0, 0, 32, 48), grid.shop_door / pixel_scale, Vector2(-16, -45))
			shopkeeper.name = "Shopkeeper"
			shopkeeper.enable_sun_shadow()
			shopkeeper.hide()
			# 청크를 다시 그려도 실내 대기와 이동 상태는 Visit가 유지한다.
			_scenery.erase(shopkeeper)
	elif shopkeeper != null:
		shopkeeper.hide()
	_add_village_yards()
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
	if _rim_layer.get_parent() == null:
		_rim_layer.name = "BedRim"
		add_child(_rim_layer)
		_rim_layer.draw.connect(_draw_bed_rim)
	set_rim_ground_material(null)
	for glint in _ripe_glints.values():
		glint.free()
	_ripe_glints.clear()
	for y in range(bed_rect.position.y, bed_rect.end.y):
		for x in range(bed_rect.position.x, bed_rect.end.x):
			_sync_ripe_glint(Vector2i(x, y))
	for cell: Vector2i in grid.boundary.extra:
		_sync_ripe_glint(cell)
	queue_redraw()

func _build_village_hall(pixel_scale: float) -> void:
	var hall = grid.village_hall
	if not hall.lot.has_area():
		return
	for key: StringName in hall.FEET:
		var texture: Texture2D = art.village_hall_parts[key]
		var density: float = art.density(texture)
		var size := texture.get_size() / density
		var foot: Vector2 = hall.door / pixel_scale + hall.FEET[key]
		# 사선 담장은 왼쪽·가운데·오른쪽의 접지 높이가 다르다.
		var insets: Array = HALL_BASE_INSET[key]
		var width := size.x / insets.size()
		for i in insets.size():
			var region := Rect2(width * i, 0, width, size.y)
			# 원점과 오프셋을 반대로 옮겨 외관과 창문의 월드 좌표를 유지한다.
			var origin := Vector2.UP * float(insets[i])
			var offset := Vector2(-size.x / 2, -size.y) - origin
			var part := _add_scenery(texture, region, foot + origin, offset + region.position)
			part.name = "VillageHall_" + String(key) + ("" if i == 0 else "_%d" % i)
			if insets.size() > 1:
				# 조명은 잘린 영역이 아닌 원화 전체를 기준으로 이어진다.
				var bounds := part.get_rect().position - region.position * density
				part.material.set_shader_parameter("frame_bounds", Vector4(bounds.x, bounds.y, texture.get_width(), texture.get_height()))
			match key:
				&"house":
					GroundShadow.fit(part, Vector2(308, 14) * density, Vector2(0, -2) * density, true)
					for x in [64, 236]:
						_add_window_glow(part, Vector2(x, 94) * density, Vector2(70, 58) * density)
				&"jars":
					GroundShadow.fit(part, Vector2(50, 12) * density, Vector2.ZERO, true)
				&"platform":
					GroundShadow.fit(part, Vector2(72, 12) * density, Vector2.ZERO, true)

func _grandmother_part(top: Vector2, region: Rect2, base_y: float) -> Sprite2D:
	# 한 장에 있는 마루, 개집, 울타리를 각 밑면에서 정렬하되 조명은 원화 전체에 이어진다.
	var foot := Vector2(region.position.x, base_y)
	var part := _add_scenery(art.grandmother_house, region, top + foot, region.position - foot)
	ObjectLight.apply(part, Rect2(-foot * art.density(part.texture), part.texture.get_size()))
	return part

func _build_grandmother_home() -> void:
	var home = grid.grandmother_home
	if not home.lot.has_area():
		return
	var pixel: float = grid.tile_size / 32.0
	var top: Vector2 = home.origin / pixel
	var house := _grandmother_part(top, Rect2(0, 0, 192, 72), 93)
	house.name = "GrandmotherHouse"
	var density: float = art.density(house.texture)
	GroundShadow.fit(house, Vector2(137, 10) * density, Vector2(82, 3) * density, true)
	_add_window_glow(house, Vector2(142, 120), Vector2(93, 72))
	var porch := _grandmother_part(top, Rect2(18, 72, 156, 26.5), 93)
	GroundShadow.cast_sun(porch)
	porch.get_node("SunShadow").position.y = 3 * density
	# 마루와 앞 울타리 사이에 개집을 놓고 처마보다 좁은 받침대에 그림자를 맞춘다.
	var kennel := _add_scenery(art.grandmother_house, Rect2(26, 98.5, 33, 28),
			top + home.KENNEL_FOOT, Vector2(-16.5, -28))
	kennel.name = "DogHouse"
	GroundShadow.fit(kennel, Vector2(27, 6) * density, Vector2.ZERO, true)
	for x in [0, 174]:
		_grandmother_part(top, Rect2(x, 72, 18, 32), 101)
		_grandmother_part(top, Rect2(x, 104, 18, 25), 126)
	for x in [0, 120]:
		var fence := _grandmother_part(top, Rect2(x, 129, 72, 15), 143)
		GroundShadow.fit(fence, Vector2(63, 5) * density, Vector2(36, 0) * density, true)
	_grandmother_part(top, Rect2(72, 129, 48, 15), 143)
	_grandmother_dog = _add_scenery(art.grandmother_dog, Rect2(24, 0, 24, 24), home.dog_foot / pixel, Vector2(-12, -21))
	_grandmother_dog.name = "GrandmotherDog"
	_grandmother_dog.self_modulate = Color.WHITE
	GroundShadow.fit(_grandmother_dog, Vector2(62, 15), Vector2.ZERO, true)
	# 개집 안에서는 같은 앉은 자세를 문턱에 맞추고 마당 그림자는 드리우지 않는다.
	_kennel_dog = Sprite2D.new()
	_kennel_dog.name = "Poppy"
	_kennel_dog.texture = _grandmother_dog.texture
	_kennel_dog.region_enabled = true
	_kennel_dog.region_rect = _grandmother_dog.region_rect
	_kennel_dog.centered = false
	_kennel_dog.offset = _grandmother_dog.offset
	_kennel_dog.position = Vector2(0, -4) * density
	_kennel_dog.scale = Vector2.ONE * 0.64 * density / art.density(art.grandmother_dog)
	kennel.add_child(_kennel_dog)
	show_grandmother_dog()

func visiting_dog() -> Sprite2D:
	return _grandmother_dog

func show_grandmother_dog() -> void:
	if is_instance_valid(_grandmother_dog):
		_kennel_dog.visible = grid.grandmother_home.dog_in_kennel
		_grandmother_dog.visible = not _kennel_dog.visible

func _build_couple_home() -> void:
	if is_instance_valid(_couple):
		_couple.free()
	var home = grid.couple_home
	if not home.lot.has_area():
		return
	var top: Vector2 = home.origin / home.pixel
	var house := _add_scenery(art.couple_house, Rect2(0, 0, 144, 49), top + home.HOUSE_FOOT, -home.HOUSE_CENTER)
	# 문턱 높이를 중심으로 외관을 확대해 마루에서 현관까지의 좌표를 보존한다.
	house.scale *= home.HOUSE_SCALE
	house.name = "CoupleHouse"
	# 원화의 49행부터는 주춧돌과 옆 울타리가 같은 줄에 있다. 주춧돌만 집과 함께 키운다.
	var base := Sprite2D.new()
	base.name = "Foundation"
	base.texture = house.texture
	base.region_enabled = true
	base.region_rect = Rect2(13, 49, 115, 6)
	base.centered = false
	base.position = house.offset + base.region_rect.position
	base.self_modulate = house.self_modulate
	base.material = house.material
	house.add_child(base)
	for x in [0, 131]:
		var side := _add_scenery(art.couple_house, Rect2(x, 49, 13, 15), top + Vector2(x, 64), Vector2(0, -15))
		side.scale.y *= 1.35
	_add_window_glow(house, Vector2(50, 33), Vector2(74, 32))
	_couple_door = _add_door(house, Rect2(87, 30, 21, 16), Vector2(86, 40))
	_couple_door.name = "Door"
	_couple_door_target = home.at_door()
	_couple_door.visible = _couple_door_target
	_couple_door.material.set_shader_parameter("opened", float(_couple_door_target))
	# 앞 울타리는 발 위치에서 따로 정렬한다. 양쪽을 짧게 놓아 두 주민이 함께 통과한다.
	for x in [0, 80]:
		var edge := Vector2(0 if x == 0 else 144, 82)
		var fence := _add_scenery(art.couple_house, Rect2(x,64,64,19), top + edge, Vector2(0 if x == 0 else -64,-18))
		fence.scale.x *= 53.0 / 64.0
		GroundShadow.fit(fence, Vector2(66, 5), Vector2(32 if x == 0 else -32, 0), true)
	_couple = CoupleMotion.new()
	_couple.name = "FarmCouple"
	_couple.sprite_frames = art.couple_frames
	_couple.centered = false
	GroundShadow.cast_sun(_couple, true)
	add_child(_couple)
	show_couple()

func show_couple() -> void:
	if not is_instance_valid(_couple):
		return
	var home = grid.couple_home
	_show_couple_door(home.at_door())
	_couple.visible = home.outside()
	if _couple.visible:
		_couple.position = home.foot.round()
		var actor_scale: Vector2 = Vector2.ONE * home.ACTOR_SCALE / CoupleMotion.DENSITY
		var facing: StringName = home.facing
		if _couple_talking and home.at_farm_gate():
			if absf(_couple_direction.x) > absf(_couple_direction.y):
				facing = &"left" if _couple_direction.x < 0 else &"right"
			else:
				facing = &"up" if _couple_direction.y < 0 else &"idle"
		match facing:
			&"seated":
				var size := _couple.sprite_frames.get_frame_texture(&"seated", 0).get_size()
				_couple.offset = Vector2(-size.x * 0.5, -size.y)
				actor_scale = home.SEATED_SIZE / size
			&"rise": _couple.offset = Vector2(-26, -43) * CoupleMotion.DENSITY
			&"idle":
				_couple.offset = Vector2(-24, -41) * CoupleMotion.DENSITY
			_:
				_couple.offset = Vector2(-26, -43) * CoupleMotion.DENSITY
		_couple.scale = actor_scale * home.pixel
		if home.facing == &"rise":
			# 같은 여섯 자세를 시간 순서대로 읽는다. 날씨가 다시 바뀌면 그 자리에서 역재생된다.
			_couple.pause()
			_couple.animation = &"rise"
			var count := _couple.sprite_frames.get_frame_count(&"rise")
			_couple.frame = mini(count - 1, floori(home.rise_progress() * count))
		elif _couple_talking:
			_couple.pause()
			_couple.animation = facing
			_couple.frame = 1 if facing in [&"left", &"right", &"up"] else 0
		else:
			_couple.play_outside(home.facing)

func _show_couple_door(open: bool) -> void:
	if open == _couple_door_target or not is_instance_valid(_couple_door):
		return
	_couple_door_target = open
	if _couple_door_tween:
		_couple_door_tween.kill()
	var material := _couple_door.material as ShaderMaterial
	_couple_door.show()
	_couple_door_tween = _couple_door.create_tween().set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	_couple_door_tween.tween_method(
		func(amount: float): material.set_shader_parameter("opened", amount),
		material.get_shader_parameter("opened"), float(open), 0.24)
	if not open:
		_couple_door_tween.tween_callback(_couple_door.hide)

func couple_speech(left: bool, ambient: bool) -> void:
	if is_instance_valid(_couple) and _couple.visible:
		_couple.speak(left, ambient)

func finish_couple_speech(ambient: bool) -> void:
	if is_instance_valid(_couple):
		_couple.finish_speech(ambient)

func set_couple_talking(talking: bool, toward := Vector2.ZERO) -> void:
	_couple_direction = toward
	if not talking:
		finish_couple_speech(false)
	_couple_talking = talking
	show_couple()

func set_home_loaded(loaded: bool) -> void:
	if visible == loaded:
		return
	visible = loaded
	if loaded:
		configure(grid)
		return
	if is_instance_valid(_couple):
		_couple.free()
	show_fence_preview(NO_FENCE, false)
	_fence_posts.clear()
	for sprite in _scenery:
		sprite.free()
	_scenery.clear()
	_window_glows.clear()
	_trees.clear()
	for detail in ground_details.get_children():
		detail.free()
	for glint in _ripe_glints.values():
		glint.free()
	_ripe_glints.clear()

func _add_village_yards() -> void:
	for cell: Vector2i in grid.yard_props:
		var foot: Vector2 = grid.yard_prop_foot(cell) * (32.0 / grid.tile_size)
		match grid.yard_props[cell]:
			"bench":
				if grid.farm_meadow.has_area():
					for x in [-11, 2, 13]:
						var shrub := _add_scenery(art.meadow_details, Rect2((4 + posmod(x, 2)) * 32, 0, 32, 32), foot + Vector2(x, -8), Vector2(-16, -29))
						shrub.scale *= 0.62
						shrub.set_meta("yard_shrub", true)
				var size: Vector2 = art.headman_bench.get_size() / art.density(art.headman_bench)
				var seat := _add_scenery(art.headman_bench, Rect2(Vector2.ZERO, size), foot, Vector2(-size.x / 2.0, -size.y))
				seat.name = "HeadmanBench"
				if cell == grid.village_bench_cell:
					seat.name = "VillageBench"
					seat.scale.x *= 1.5
			"sawbench":
				var bench: Texture2D = art.workbench_views.get_frame_texture(&"default", 0)
				var table := _add_scenery(bench, Rect2(Vector2.ZERO, bench.get_size()), foot, Vector2(-bench.get_width() / 2.0, -bench.get_height()))
				table.scale *= 0.58
				GroundShadow.fit(table, Vector2(bench.get_width() * 1.08, 16), Vector2(0, -4), true)
			"flowers":
				for offset: Vector2 in [Vector2(-9, -6), Vector2(6, -5), Vector2(1, 3)]:
					var flower := _add_scenery(art.spring_flowers if art.spring_flowers != null else art.meadow_details, Rect2(0, 0, 32, 32), foot + offset, Vector2(-16, -24))
					flower.set_meta("garden", true)
					_set_garden_art(flower)
			"timber":
				var pile: Texture2D = preload("res://assets/items/log_pile.png")
				var logs := _add_scenery(pile, Rect2(Vector2.ZERO, pile.get_size()), foot + Vector2.UP * 4, Vector2(-16, -25))
				GroundShadow.fit(logs, Vector2(30, 8), Vector2.ZERO, true)
			"block":
				var block: Texture2D = preload("res://assets/structures/chopping_block.png")
				var stump := _add_scenery(block, Rect2(Vector2.ZERO, block.get_size()), foot, Vector2(-16, -25))
				GroundShadow.fit(stump, Vector2(29, 8), Vector2(0, 3), true)

func _set_garden_art(sprite: Sprite2D) -> void:
	sprite.texture = art.spring_flowers if art.spring_flowers != null else art.meadow_details
	var column := posmod(roundi(sprite.position.x), 4)
	sprite.region_rect = art.source_region(sprite.texture, Rect2(32 * column, 0, 32, 32))

func _scatter_ground_details() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = MEADOW_SEED
	var scale_factor: float = grid.tile_size / 32.0
	var fence: Rect2 = grid.fence_rect().grow(4 * scale_factor)
	var occupied := {}
	for y in range(grid.home.position.y, grid.home.end.y):
		for x in range(grid.home.position.x, grid.home.end.x):
			var cell := Vector2i(x, y)
			# 개간한 칸도 원래 잔디일 때와 같은 난수를 소비해야 뒤쪽 칸의 배치가 유지된다.
			var reclaimed: bool = grid.boundary.extra.has(cell)
			var patch: float = grid.woodland_noise.get_noise_2d(x * 1.8, y * 1.8)
			if (not reclaimed and grid.surface_at(cell) != grid.Surface.GRASS) or rng.randf() > 0.36 + patch * 0.43:
				continue
			var foot := (Vector2(cell * 32) + Vector2(rng.randi_range(6, 26), rng.randi_range(13, 29))) * scale_factor
			if fence.has_point(foot) or grid.shop_bounds.has_point(foot) or _on_shop_path(foot):
				continue
			var kind := 0 if rng.randf() < 0.55 else rng.randi_range(1, 3)
			if rng.randf() < 0.48:
				kind = 4 + rng.randi_range(0, 3)
			if reclaimed:
				continue
			_add_ground_detail(foot, kind)
			occupied[cell] = true
	if not grid.layout.village_groves.is_empty():
		_scatter_grove_cover(occupied)

func _scatter_grove_cover(occupied: Dictionary) -> void:
	for y in range(grid.home.position.y, grid.home.end.y):
		for x in range(grid.home.position.x, grid.home.end.x):
			var cell := Vector2i(x, y)
			if occupied.has(cell) or grid.tree_feet.has(cell) or grid.felled_cells.has(cell) or cover_blocked(cell) or grid.surface_at(cell) != grid.Surface.GRASS:
				continue
			if grid.bed_rect.grow(2).has_point(cell) or near_home_path(cell, grid.tile_size * 0.65):
				continue
			var offset: Vector2i = cell - grid.home.position
			var rim: Vector2i = offset.min(grid.home.size - Vector2i.ONE - offset)
			var edge := mini(rim.x, rim.y)
			var bits := hash(Vector3i(x, y, grid.world_seed))
			if bits % 100 >= (54 if edge <= 2 else 13):
				continue
			var verge := near_home_path(cell, grid.tile_size * 1.65)
			var variety := (bits >> 8) % 8
			var index := NatureRules.SHORT_GRASS
			if variety < 3:
				index = NatureRules.FLOWERS + (bits >> 12) % 4
			elif variety < 6 and not verge and edge <= 2:
				index = NatureRules.BUSHES + variety % 2
			_add_ground_detail(grid.cell_center(cell), 0).set_meta("grove_cover", index)

func _add_ground_detail(foot: Vector2, kind: int) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.region_enabled = true
	sprite.set_meta("variant", kind)
	sprite.centered = false
	sprite.scale = Vector2.ONE * grid.tile_size / (32.0 * art.terrain_density)
	sprite.position = foot
	ground_details.add_child(sprite)
	return sprite

func _add_window_glow(building: Sprite2D, center: Vector2, extent: Vector2) -> void:
	# 건물 원본 좌표에 붙여 텐트를 옮기거나 배율이 바뀌어도 빛이 따라간다.
	var glow := Sprite2D.new()
	glow.name = "WindowGlow"
	glow.texture = preload("res://config/art/fire_light.tres")
	glow.position = building.offset + center
	glow.scale = extent / glow.texture.get_size()
	glow.material = preload("res://config/art/window_glow.tres")
	glow.self_modulate = Color(1.0, 0.64, 0.085, _window_strength)
	glow.visible = _window_strength > 0.0
	building.add_child(glow)
	# 창문 원화와 별개로 주변 바닥과 지나가는 인물을 비춘다.
	var spill := PointLight2D.new()
	spill.name = "Spill"
	spill.texture = glow.texture
	spill.color = Color("ffb660")
	spill.energy = _window_strength
	spill.scale = Vector2.ONE * 2.65
	spill.position.y = 40
	glow.add_child(spill)
	_window_glows.append(glow)

func set_window_light(hour: float) -> void:
	var strength := 0.56 * smoothstep(18.2, 19.8, hour) * (1.0 - smoothstep(21.9, 22.0, hour))
	if _window_strength == strength:
		return
	_window_strength = strength
	for glow in _window_glows:
		glow.visible = strength > 0.0
		glow.self_modulate.a = strength
		glow.get_node("Spill").energy = strength

func _add_scenery(texture: Texture2D, region: Rect2, foot: Vector2, offset: Vector2, ghost := false) -> Sprite2D:
	var sprite := Sprite2D.new()
	if texture == art.shopkeeper:
		sprite.set_script(preload("res://features/greeting/resident_body.gd"))
		sprite.set("stride_frames", preload("res://assets/npcs/shopkeeper_frames.tres"))
		sprite.set("pose_frames", preload("res://assets/npcs/shopkeeper_poses.tres"))
		sprite.set("stride_height", 60.0)
		sprite.set("threshold_travel", 17.0 * art.shopkeeper_density * grid.shop_scale)
	elif texture == art.woody:
		sprite.set_script(preload("res://features/greeting/resident_body.gd"))
		sprite.set("stride_frames", preload("res://assets/npcs/woody_frames.tres"))
		sprite.set("pose_frames", preload("res://assets/npcs/woody_poses.tres"))
		sprite.set("action_animation", &"split")
		sprite.set("action_interval", Vector2(1.2, 2.1))
		sprite.set("stride_height", 103.0)
	else:
		sprite.self_modulate = art.background_tint
	if texture == TREES or texture == art.cherry_trees or texture == art.christmas_trees:
		sprite.self_modulate *= art.tree_tint
	elif texture == art.starter_tent or art.starter_cabins.has(texture) or texture == art.couple_house or texture == art.woody_house or texture == art.headman_house or texture == art.headman_flag or texture == art.seed_shop or texture in art.village_hall_parts.values():
		sprite.material = art.building_material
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
	var density: float = art.density(texture)
	var width := sprite.region_rect.size.x
	if texture == art.seed_shop:
		# 계단은 걸어 올라갈 수 있으므로 정렬점은 문턱에 두고 그림자만 주춧돌에 맞춘다.
		GroundShadow.fit(sprite, Vector2(132, 13) * density, Vector2(81, 12) * density, true)
	elif texture == art.couple_house and region.position.y == 0:
		GroundShadow.fit(sprite, Vector2(128, 10) * density, Vector2(0, 1) * density, true)
	elif texture == art.starter_tent or texture in art.starter_cabins or texture == art.woody_house or texture == art.headman_house:
		GroundShadow.fit(sprite, Vector2(width, 10 * density), Vector2(0, -2) * density, true)
	elif texture == art.headman_bench:
		GroundShadow.fit(sprite, Vector2(width * 1.1, 8 * density), Vector2(0, -2) * density, true)
	elif texture == art.meadow_details and region.position.x >= 128:
		GroundShadow.fit(sprite, Vector2(30, 8) * density, Vector2(0, -3) * density)
	elif texture == FENCE and region.size.x == 16:
		GroundShadow.fit(sprite, Vector2(13, 5) * density, Vector2(0, -1) * density, true)
	add_child(sprite)
	ObjectLight.apply(sprite, sprite.get_rect())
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
	var stump: Sprite2D = _stumps.get(cell)
	if is_instance_valid(stump) and not _falling.has(cell):
		_spray_wood_chips(stump, 1.0 if player_foot.x <= stump.position.x else -1.0)
		return
	var tree: Sprite2D = _trees.get(cell, forest_trees.get(cell))
	if tree == null:
		return
	shake_tree(cell, player_foot)
	_spray_wood_chips(tree, 1.0 if player_foot.x <= tree.position.x else -1.0)

func shake_tree(cell: Vector2i, player_foot: Vector2) -> void:
	var tree: Sprite2D = _trees.get(cell, forest_trees.get(cell))
	if not is_instance_valid(tree):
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

func _spray_wood_chips(tree: Sprite2D, side: float) -> void:
	var chips := WOOD_HIT.instantiate() as CPUParticles2D
	var pixel: float = grid.tile_size / 32.0
	chips.position = tree.position + Vector2(-side * 5, -12) * pixel
	chips.scale = Vector2.ONE * pixel
	chips.direction = Vector2(-side, -1).normalized()
	tree.get_parent().add_child(chips)
	chips.finished.connect(chips.queue_free)
	chips.emitting = true

func forget_forest_tree(cell: Vector2i) -> void:
	_faded_trees.erase(cell)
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
	_faded_trees.erase(cell)
	tree.modulate.a = 1.0
	# 낙하 연출은 청크와 별도로 끝까지 재생하고 부모 그루터기와 함께 정리한다.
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
	var keep_stump: bool = grid.stumps.has(cell)
	if keep_stump:
		_stumps[cell] = tree
	fall.start(tree, direction, grid.tile_size / 32.0, keep_stump)

# 저장에서 복원했거나 캐낸 그루터기를 모델과 맞춘다. 서 있던 나무와 같은 깊이 정렬 부모에 둔다.
func _sync_stumps() -> void:
	if grid == null or get_parent() == null:
		return
	for cell: Vector2i in _stumps.keys():
		if not grid.stumps.has(cell) or not is_instance_valid(_stumps[cell]):
			if is_instance_valid(_stumps[cell]):
				_stumps[cell].queue_free()
			_stumps.erase(cell)
	for cell: Vector2i in grid.stumps:
		if _stumps.has(cell):
			continue
		var stump := Sprite2D.new()
		stump.name = "Stump"
		FallingTree.set_stump(stump, grid.tile_size / 32.0)
		stump.position = grid.stumps[cell]
		stump.self_modulate = art.tree_tint * art.background_tint
		get_parent().add_child(stump)
		_stumps[cell] = stump

func _refresh_boundary() -> void:
	_rim_layer.queue_redraw()
	if grid.uses_village_square():
		_set_path(_cabin_path, "CabinPath", grid.village_paths.cabin, 0.51)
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
	var side := Vector2i.UP if grid.boundary.east_gate else Vector2i.LEFT
	var gate_post := cell == gate + side or cell == gate - side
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

# 발의 Y 정렬상 앞에 있는 나무만 검사한다. 투명한 원화 여백은 가림에서 제외한다.
func update_tree_visibility(foot: Vector2, delta: float) -> void:
	var cell: Vector2i = grid.cell_at(foot)
	for key in _faded_trees:
		_faded_trees[key] = false
	for y in range(cell.y, cell.y + 5):
		for x in range(cell.x - 2, cell.x + 3):
			var key := Vector2i(x, y)
			var tree: Sprite2D = _trees.get(key, forest_trees.get(key))
			if tree == null or tree.position.y <= foot.y or not tree.is_visible_in_tree():
				continue
			var crown := tree.get_node_or_null("StandingBody") as Sprite2D
			for offset: Vector2 in PLAYER_SAMPLES:
				var point := to_global(foot + offset * (grid.tile_size / 32.0))
				if _hits_sprite(crown if crown != null else tree, point):
					_faded_trees[key] = true
					break
	for key in _faded_trees.keys():
		var tree: Sprite2D = _trees.get(key, forest_trees.get(key))
		if not is_instance_valid(tree):
			_faded_trees.erase(key)
			continue
		var behind := _faded_trees[key]
		var target := TREE_BEHIND_ALPHA if behind else 1.0
		var duration := 0.12 if behind else 0.22
		tree.modulate.a = move_toward(tree.modulate.a, target, delta * (1.0 - TREE_BEHIND_ALPHA) / duration)
		if not behind and tree.modulate.a == 1.0:
			_faded_trees.erase(key)

func pick_tree(point: Vector2) -> Vector2i:
	var cell: Vector2i = grid.cell_at(point)
	var hit := Vector2i(-1, -1)
	var front: Sprite2D
	var world := to_global(point)
	# 96×112 원화에서 밑동은 (48, 102)다. 겹치는 수관은 발의 Y 정렬 순서로 판정한다.
	for y in range(cell.y - 1, cell.y + 5):
		for x in range(cell.x - 2, cell.x + 3):
			var candidate := Vector2i(x, y)
			var tree: Sprite2D = _trees.get(candidate, forest_trees.get(candidate))
			if tree == null or not tree.is_visible_in_tree():
				continue
			if front != null and (tree.position.y < front.position.y or (tree.position.y == front.position.y and not tree.is_greater_than(front))):
				continue
			var crown := tree.get_node_or_null("StandingBody") as Sprite2D
			if _hits_sprite(crown if crown != null else tree, world):
				front = tree
				hit = candidate
	return hit

func _hits_sprite(sprite: Sprite2D, world: Vector2) -> bool:
	var local := sprite.to_local(world)
	return sprite.get_rect().has_point(local) and sprite.is_pixel_opaque(local)

func show_tillable_cells(cells: Array[Vector2i], row: Array[Vector2i]) -> void:
	tillable_cells = cells
	till_row = row
	queue_redraw()

func show_work_target(cell: Vector2i, kind: Tilling.PreviewKind) -> void:
	work_target = cell
	var is_tree := kind != Tilling.PreviewKind.GROUND
	if is_instance_valid(_focused_tree):
		_focused_tree.modulate = Color(Color.WHITE, _focused_tree.modulate.a)
	_focused_tree = _trees.get(cell, forest_trees.get(cell)) if is_tree else null
	if is_tree:
		_target_opacity.erase(cell)
		if _focused_tree != null:
			var tint := &"tree_blocked" if kind == Tilling.PreviewKind.BLOCKED_TREE else &"tree_preview"
			_focused_tree.modulate = Color(FIELD_THEME.get_color(tint, &"WorkTarget"), _focused_tree.modulate.a)
	elif cell == Vector2i(-1, -1):
		_target_opacity.clear()
	elif grid.home.has_point(cell) and not _target_opacity.has(cell):
		_target_opacity[cell] = 0.0
	set_process(not _target_opacity.is_empty())
	queue_redraw()

func show_blocked_tree_hint(cell: Vector2i) -> void:
	if is_instance_valid(_blocked_tree_hint):
		_blocked_tree_hint.free()
	var hint := Label.new()
	_blocked_tree_hint = hint
	hint.name = "BlockedTreeHint"
	hint.theme_type_variation = &"BlockedWorkHint"
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.z_index = 100
	hint.text = "× 벌목용 도끼 필요"
	get_parent().add_child(hint)
	hint.reset_size()
	var center: Vector2 = grid.tree_feet[cell] + Vector2.UP * grid.tile_size * 1.6
	hint.global_position = (to_global(center) - hint.size * 0.5).round()
	_float_away(hint, grid.tile_size / 32.0)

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
	if not till_row.is_empty():
		if cell in till_row:
			draw_rect(tile.grow(-1), FIELD_THEME.get_color(&"till_row", &"WorkTarget"))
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
	glint.visible = cell != _harvest_cell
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
	chime.bus = &"Effects"
	chime.stream = preload("res://assets/audio/rare_harvest.wav")
	pickup.add_child(chime)
	chime.play()

func show_wood_pickup(cell: Vector2i, icon: Texture2D, amount: int) -> void:
	var fall: FallingTree = _falling.get(cell)
	if fall:
		# 한 나무에서 두 재료가 나오면 각각의 콜백과 높이를 따로 둔다.
		var lift: Vector2 = Vector2.UP * fall.pickup_rows * 15.0 * grid.tile_size / 32.0
		fall.pickup_rows += 1
		fall.converted.connect(func(at: Vector2):
			_display_pickup(at + lift, icon, amount, &"WoodPickup")
		, CONNECT_ONE_SHOT)
	else:
		_display_pickup(to_global(grid.cell_center(cell)), icon, amount, &"WoodPickup")

func show_weed_pickup(cell: Vector2i, icon: Texture2D) -> void:
	_display_pickup(to_global(grid.weed_base(cell, _weed_view_cell)), icon, 1, &"WeedPickup")

func show_forage_pickup(cell: Vector2i, item: Resource) -> void:
	show_item_pickup(to_global(grid.cell_center(cell)), item.icon)

func show_item_pickup(world_position: Vector2, icon: Texture2D, waiting := false, amount := 1) -> void:
	_display_pickup(world_position, icon, amount, &"ItemPickup", tr("수령 대기") if waiting else "")

func _display_pickup(world_position: Vector2, icon: Texture2D, amount: int, effect_name: StringName, status := "") -> Node2D:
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
	count.theme_type_variation = &"WoodPickupCount" if status.is_empty() else &"HudText"
	count.text = "+%d" % amount if status.is_empty() else status
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pickup.add_child(count)
	count.position = Vector2(0, -roundf(count.get_minimum_size().y * 0.5))
	_float_away(pickup, pixel)
	return pickup

func _float_away(effect: CanvasItem, pixel: float) -> void:
	var rise := effect.create_tween().set_parallel(true)
	rise.tween_property(effect, "position:y", -12 * pixel, 0.76).as_relative().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	rise.tween_property(effect, "modulate:a", 0.0, 0.30).set_delay(0.46)
	rise.chain().tween_callback(effect.queue_free)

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

func _build_village_paths() -> void:
	_set_path(_footpath, "Footpath", grid.village_paths.main, TRAIL_WIDTH)
	_set_path(_shop_path, "ShopPath", grid.village_paths.shop, 0.72)
	_set_path(_headman_path, "HeadmanPath", grid.village_paths.headman, 0.72)
	_set_path(_gate_path, "GatePath", grid.village_paths.gate, 0.72)
	_set_path(_woody_path, "WoodyPath", grid.village_paths.woody, 0.72)
	_set_path(_hall_path, "VillageHallPath", grid.village_paths.hall, 0.67)
	_set_path(_grandmother_path, "GrandmotherPath", grid.grandmother_home.path, 0.72)
	_set_path(_couple_path, "CouplePath", grid.village_paths.couple, 0.72)

func _set_path(path: Line2D, node_name: String, points: PackedVector2Array, width_in_tiles: float) -> void:
	var old_width := path.width
	var old_points := path.points
	if path.get_parent() == null:
		path.name = node_name
		path.z_index = -3
		add_child(path)
		move_child(path, 0)
	if grid.farm_meadow.has_area():
		if _lane_material == null:
			_lane_material = ShaderMaterial.new()
			_lane_material.shader = preload("res://config/art/village_lane.gdshader")
		_lane_material.set_shader_parameter("terrain", art.terrain)
		_lane_material.set_shader_parameter("tile_size", float(grid.tile_size))
		_lane_material.set_shader_parameter("earth_tint", Color(0.98, 1.03, 1.04) if grid.uses_east_lane() else Color.WHITE)
		path.material = _lane_material
	path.texture = art.footpath
	path.texture_mode = Line2D.LINE_TEXTURE_TILE
	path.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	path.self_modulate = art.background_tint
	path.width = width_in_tiles * grid.tile_size
	path.points = points
	if grid.uses_east_lane():
		var is_main: bool = path == _footpath or (grid.layout.generation >= 8 and path == _hall_path)
		path.width = (grid.layout.main_path_width if is_main else grid.layout.side_path_width) * grid.tile_size
		path.width_curve = null
		path.joint_mode = Line2D.LINE_JOINT_ROUND
	elif grid.layout.generation >= 2 and points.size() >= 2:
		var widths := Curve.new()
		widths.max_value = 2.5
		var length := 0.0
		var lengths := PackedFloat32Array([0.0])
		for i in range(1, points.size()):
			length += points[i].distance_to(points[i - 1])
			lengths.append(length)
		var fork: Vector2 = grid.village_paths.village_fork(grid)
		if grid.uses_village_square() and grid.headman_lot.has_area():
			fork = grid.village_paths.square_center(grid)
		for i in points.size():
			var t := lengths[i] / maxf(length, 1.0)
			var widening := 1.0 - smoothstep(0.0, 1.6 * grid.tile_size, points[i].distance_to(fork))
			widths.add_point(Vector2(t, 1.0 + 0.15 * sin(t * TAU) + 1.25 * widening))
		path.width_curve = widths
		path.joint_mode = Line2D.LINE_JOINT_ROUND
	if old_points != points or old_width != path.width:
		_path_distances.clear()

func _on_shop_path(foot: Vector2) -> bool:
	for i in range(1, _shop_path.points.size()):
		var nearest := Geometry2D.get_closest_point_to_segment(foot, _shop_path.points[i - 1], _shop_path.points[i])
		if foot.distance_to(nearest) < _shop_path.width * 0.5 + grid.tile_size * 0.12:
			return true
	return false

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

func clear_move_source() -> void:
	if is_instance_valid(_move_sprite):
		_move_sprite.modulate.a = _move_alpha
	_move_sprite = null
	if _move_plot.x >= 0:
		_move_plot = Vector2i(-1, -1)
		queue_redraw()

func structure_sprite(id: String, cell: Vector2i) -> Node2D:
	match id:
		grid.CABIN_ID: return _cabin
		grid.FENCE_ITEM: return _fence_posts.get(cell)
		grid.SPRINKLER_ITEM: return $"../Sprinklers".heads.get(cell)
		grid.BENCH_ITEM: return $"../Workbench"
		grid.Chest.ITEM: return $"../Chests".sprites.get(cell)
		grid.BUNDLE_ITEM: return $"../Chests".bundle_sprites.get(cell)
		grid.BLOCK_ITEM: return $"../Chests".block_sprites.get(cell)
		grid.CAMPFIRE: return $"../Chests".fire_sprites.get(cell)
	return null

func show_move_source(id: String, cell: Vector2i) -> void:
	# 밭 설치물은 개별 노드 없이 지면에 직접 그린다.
	if id in grid.PLOT_ITEMS:
		if cell != _move_plot:
			_move_plot = cell
			queue_redraw()
		return
	var sprite := structure_sprite(id, cell)
	if sprite == _move_sprite:
		return
	clear_move_source()
	if sprite != null:
		_move_sprite = sprite
		_move_alpha = sprite.modulate.a
		sprite.modulate.a *= PlacementGuide.SOURCE_ALPHA

func _draw_plot_item(cell: Vector2i) -> void:
	if not grid.plot_items.has(cell):
		return
	var id: String = grid.plot_items[cell]
	var tint := Color(1, 1, 1, PlacementGuide.SOURCE_ALPHA) if cell == _move_plot else Color.WHITE
	draw_texture_rect(PlotArt.texture(grid, id, cell), PlotArt.bounds(grid, cell, id), false, tint)

func _draw() -> void:
	if grid == null:
		return
	# 밭은 마을 내부로 한정된다. 카메라 이동 중에는 기존 그리기 명령을 그대로 사용한다.
	var first := Vector2i.ZERO
	var last: Vector2i = grid.size - Vector2i.ONE
	if grid.size != grid.home.size or grid.farm_meadow.has_area():
		var area: Rect2i = grid.boundary.bounds
		if grid.home.has_point(work_target):
			area = area.merge(Rect2i(work_target, Vector2i.ONE))
		first = area.position
		last = area.end - Vector2i.ONE
	else:
		var to_local_space := get_global_transform_with_canvas().affine_inverse()
		first = grid.cell_at(to_local_space * Vector2.ZERO)
		last = grid.cell_at(to_local_space * get_viewport_rect().end)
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
				_draw_plot_item(cell)
				_draw_work_target(cell, tile)
				var crop: Resource = grid.planted_crop(cell)
				if crop != null:
					var side: int = crop.stages.get_height()
					var stage: int = grid.visual_stage(cell)
					var crop_rect := tile.grow(-tile.size.x / 8.0)
					var bending := cell == _water_cell and _water_angle != 0.0 and stage > 0
					if bending:
						var root := crop_rect.get_center() + Vector2.DOWN * crop_rect.size.y * 0.45
						draw_set_transform(root, _water_angle)
						crop_rect.position -= root
					# 제철 작물은 재성숙 시 회차별 곁꽃과 새 송이를 보여 준다.
					if cell == _harvest_cell:
						# 반복 수확 작물은 열매만 손으로 옮기고 다음 회차의 줄기를 남긴다.
						var next: int = grid.harvest_count(cell) + 1
						if next < crop.harvests_per_plant:
							var stem: int = crop.stem_frame(next)
							draw_texture_rect_region(crop.stages, crop_rect, Rect2(stem * side, 0, side, side))
					elif grid.events.recovering(cell):
						draw_texture_rect(preload("res://assets/field_events/green_strawberry.png"), crop_rect, false)
					elif grid.is_rare(cell) and (grid.harvest_count(cell) == 0 or crop.show_rare_art_on_regrowth):
						draw_texture_rect(crop.rare_art, crop_rect, false)
					else:
						draw_texture_rect_region(crop.stages, crop_rect, Rect2(stage * side, 0, side, side))
					if bending:
						draw_set_transform(Vector2.ZERO)
					if grid.has_weed(cell) and cell != _pulled_cell:
						var base: Vector2 = grid.weed_base(cell)
						# 밭 전용 16px 원화를 원본 픽셀 밀도(1칸 32px 기준 1배)로 그린다.
						var weed: Texture2D = preload("res://assets/field_events/field_weed.png")
						var size := weed.get_size() * tile.size / 32.0
						draw_texture_rect(weed, Rect2(base - size * Vector2(0.5, 0.94), size), false)
				continue
			if grid.is_farmland(cell):
				_draw_art_region(UNTILLED, tile, Rect2((variant % 4) * 32, 0, 32, 32))
				_draw_plot_item(cell)
				_draw_work_target(cell, tile)
				continue
			if grid.size != grid.home.size or grid.farm_meadow.has_area():
				_draw_work_target(cell, tile)
				continue
			_draw_art_region(TERRAIN, tile, Rect2((variant % 4) * 32, 0, 32, 32))
			_draw_work_target(cell, tile)
	for cell: Vector2i in grid.wild_weeds:
		if cell != _pulled_cell:
			var weed := preload("res://assets/field_events/field_weed.png")
			var extent := weed.get_size() * float(grid.tile_size) / 32.0
			draw_texture_rect(weed, Rect2(grid.weed_base(cell) - extent * Vector2(0.5, 0.94), extent), false)
	if not grid.boundary.drops.is_empty():
		var icon: Texture2D = preload("res://config/items/wooden_fence.tres").icon
		for cell: Vector2i in grid.boundary.drops:
			var extent: Vector2 = Vector2(22, 14) * grid.tile_size / 32.0
			draw_texture_rect(icon, Rect2(grid.cell_center(cell) - extent * 0.5, extent), false)
	if grid.size == grid.home.size and not grid.farm_meadow.has_area() and _footpath.get_point_count() > 0:
		var end_index := _footpath.get_point_count() - 1
		var end := _footpath.get_point_position(end_index)
		end.y = maxi(grid.size.y + 1, last.y + 1) * grid.tile_size
		if end != _footpath.get_point_position(end_index):
			_footpath.set_point_position(end_index, end)

func show_fence_preview(cell: Vector2i, allowed: bool) -> void:
	if not visible:
		cell = NO_FENCE
		allowed = false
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
	queue_redraw()

func set_rim_ground_material(ground_material: ShaderMaterial) -> void:
	var rim_material: ShaderMaterial
	if ground_material == null:
		rim_material = ShaderMaterial.new()
		rim_material.shader = preload("res://config/art/meadow_ground.gdshader")
		rim_material.set_shader_parameter("shade_ground", false)
		rim_material.set_shader_parameter("soil_atlas", art.terrain)
		rim_material.set_shader_parameter("tile_size", float(grid.tile_size))
	else:
		rim_material = ground_material.duplicate()
	rim_material.set_shader_parameter("rim_overlay", true)
	_rim_layer.material = rim_material
	_rim_layer.queue_redraw()

func _draw_bed_rim() -> void:
	if grid.boundary.extra.is_empty():
		_draw_original_rim()
		return
	var bounds: Rect2i = grid.boundary.bounds
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			if grid.is_farmland(cell):
				_draw_exposed_rim(cell)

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
			var area := Rect2(origin + offset * scale_factor, span * scale_factor)
			_rim_layer.draw_texture_rect_region(art.bed_rim, area, art.source_region(art.bed_rim, Rect2(sample, span)), art.background_tint)

func _draw_original_rim() -> void:
	var rim_scale: float = grid.tile_size / (32.0 * art.density(art.bed_rim))
	_rim_layer.draw_set_transform(Vector2(bed_rect.position) * grid.tile_size, 0, Vector2.ONE * rim_scale)
	_rim_layer.draw_style_box(_bed_rim, Rect2(Vector2.ZERO, Vector2(bed_rect.size) * grid.tile_size / rim_scale))
	_rim_layer.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

# PNG에서 지정 영역을 표시할 뿐 픽셀·도형으로 그래픽을 생성하지 않는다.
func _draw_art_region(texture: Texture2D, target: Rect2, logical_source: Rect2) -> void:
	draw_texture_rect_region(texture, target, art.source_region(texture, logical_source), art.background_tint)

func near_home_path(cell: Vector2i, margin: float, include_headman := true) -> bool:
	if include_headman and _path_distances.has(cell):
		return _path_distances[cell] < margin
	var foot: Vector2 = grid.cell_center(cell)
	var distance := INF
	for path in [_footpath, _shop_path, _headman_path, _woody_path, _couple_path, _hall_path, _grandmother_path, _cabin_path]:
		if not include_headman and (path == _headman_path or path == _woody_path or path == _couple_path):
			continue
		var points: PackedVector2Array = path.points
		for i in range(1, points.size()):
			var nearest := Geometry2D.get_closest_point_to_segment(foot, points[i - 1], points[i])
			distance = minf(distance, foot.distance_to(nearest) - path.width * 0.5)
	if include_headman:
		_path_distances[cell] = distance
	return distance < margin

# 최초 배치 때 실제 길과 구조물의 영역으로 농장 주변 채집 후보를 정한다.
func is_open_meadow(cell: Vector2i, include_house := true) -> bool:
	var foot: Vector2 = grid.cell_center(cell)
	var clearance: float = grid.tile_size * 0.45
	if grid.couple_home.lot.has_point(cell) or grid.cabin_lot.has_point(cell) or (include_house and (grid.is_headman_site(cell) or grid.is_woody_site(cell))) or grid.surface_at(cell) != grid.Surface.GRASS or grid.fence_rect().grow(clearance).has_point(foot):
		return false
	if grid.shop_bounds.has_area() and (grid.shop_bounds.grow(clearance).has_point(foot) or grid.at_shop_door(foot)):
		return false
	if near_home_path(cell, clearance, include_house):
		return false
	for sprite in _scenery:
		if sprite.texture == art.headman_house:
			# 집터와 집 뒤 한 줄이 기존 채집 여백이다. 용마루 높이는 지면 판정에서 제외한다.
			if include_house and grid.headman_lot.has_point(cell + Vector2i.DOWN):
				return false
			continue
		if not include_house and sprite.texture in [art.headman_flag, art.woody_house, art.woody]:
			continue
		if (sprite.transform * sprite.get_rect()).grow(clearance).has_point(foot):
			return false
	return true

func set_headman_door_open(amount: float) -> void:
	_door_open = amount
	if is_instance_valid(_home_door):
		_home_door.visible = amount > 0
		_home_door.material.set_shader_parameter("opened", amount)

func show_woody_marker(value: bool) -> void:
	_woody_marker = value
	if is_instance_valid(_woody):
		_woody.get_node("RequestMarker").visible = value

func set_residents_sheltered(value: bool) -> void:
	residents_sheltered = value
	if is_instance_valid(_woody):
		_woody.visible = not value

func set_shop_door_open(amount: float) -> void:
	_shop_door_open = amount
	if is_instance_valid(_shop_door):
		_shop_door.visible = amount > 0
		_shop_door.material.set_shader_parameter("opened", amount)

func _add_door(building: Sprite2D, region: Rect2, shadow_pixel: Vector2) -> Sprite2D:
	var door := Sprite2D.new()
	door.texture = building.texture
	door.centered = false
	door.region_enabled = true
	door.region_rect = region
	door.position = building.offset + region.position
	var material := ShaderMaterial.new()
	material.shader = preload("res://features/greeting/house_door.gdshader")
	material.set_shader_parameter("hinge_x", region.position.x)
	material.set_shader_parameter("door_width", region.size.x)
	material.set_shader_parameter("shadow_pixel", shadow_pixel)
	door.material = material
	building.add_child(door)
	return door
