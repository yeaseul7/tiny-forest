extends Sprite2D

const Guide := preload("res://features/world/placement_guide.gd")

const ART_SCALE := 0.75
const TILE_PIXELS := 32.0
const ALLOWED := Guide.ALLOWED
const BLOCKED := Guide.BLOCKED

var grid: RefCounted
var player: Node2D
var inventory: RefCounted
var _views: SpriteFrames
var _facing := 0
var _overlay := Guide.new()
var _footprint := Rect2i()
var _allowed := false
var _obstacle := ""
var _reason_label: Label
var _last_standing := Vector2i(-1, -1)

func configure(model: RefCounted, actor: Node2D, items: RefCounted, art: Resource, reason_label: Label) -> void:
	_reason_label = reason_label
	grid = model
	player = actor
	inventory = items
	_views = art.workbench_views
	centered = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	scale = Vector2.ONE * grid.tile_size / TILE_PIXELS * ART_SCALE
	_overlay.show_behind_parent = true
	add_child(_overlay)
	grid.chests_changed.connect(_invalidate_cells)
	grid.tree_collisions_changed.connect(_invalidate_cells)
	grid.boundary_changed.connect(_invalidate_cells)
	grid.workbench_placed.connect(_show_installed)
	if grid.bench_bounds.has_area():
		_show_installed()
	else:
		hide()

func _pose(bounds: Rect2, facing: int) -> void:
	texture = _views.get_frame_texture(&"default", facing)
	offset = -grid.BENCH.placement.foot_offset(texture.get_height())
	position = bounds.get_center() - offset * scale

func _show_installed() -> void:
	_reason_label.hide()
	_pose(grid.bench_bounds, grid.bench_facing)
	_overlay.hide()
	self_modulate = Color.WHITE
	show()

func _process(_delta: float) -> void:
	if grid == null or grid.bench_bounds.has_area():
		return
	visible = inventory.selected_id() == grid.BENCH_ITEM and not player.interaction_blocked and not player.is_moving
	if not visible:
		_reason_label.hide()
		_invalidate_cells()
		return
	var standing: Vector2i = player.occupied_cell()
	var first: Vector2i = standing + player.facing
	var area: Rect2i = grid.workbench_footprint(first, standing, _facing)
	var obstacle: String = grid.footprint_obstacle_reason(area)
	if area != _footprint or standing != _last_standing or obstacle != _obstacle:
		_footprint = area
		_last_standing = standing
		_obstacle = obstacle
		var reason: String = grid.workbench_placement_error(first, standing, _facing)
		_allowed = reason.is_empty()
		_pose(Rect2(Vector2(area.position) * grid.tile_size, Vector2(area.size) * grid.tile_size), _facing)
		self_modulate = Color(ALLOWED if _allowed else BLOCKED, 0.58)
		_overlay.present(area, grid.tile_size, _allowed)
		_reason_label.text = reason
		_reason_label.reset_size()
		_reason_label.visible = not _allowed
	if _reason_label.visible:
		_position_reason()

func _position_reason() -> void:
	var border := _overlay.get_global_transform_with_canvas() * _overlay.bounds
	var view := get_viewport_rect().grow(-4)
	var label_size := _reason_label.size
	var at := Vector2(border.get_center().x - label_size.x * 0.5, border.position.y - label_size.y - 4)
	if at.y < view.position.y:
		at.y = border.end.y + 4
	_reason_label.position = at.clamp(view.position, (view.end - label_size).max(view.position)).round()

func _invalidate_cells() -> void:
	_footprint = Rect2i()

func _input(event: InputEvent) -> void:
	if inventory == null or inventory.selected_id() != grid.BENCH_ITEM or player.interaction_blocked or event.is_echo():
		return
	if event.is_action_pressed("rotate_placement"):
		_facing = (_facing + 1) % 4
		_invalidate_cells()
	elif event.is_action_pressed("use_tool") and not grid.has_storage_at(player.occupied_cell() + player.facing) and not player.get_node("Tilling").targets_forage() and not grid.can_harvest(player.get_node("Tilling").selected_cell):
		if not player.is_moving and not player.get_node("Tilling").is_working():
			var standing: Vector2i = player.occupied_cell()
			grid.place_workbench(standing + player.facing, standing, inventory, _facing)
	else:
		return
	get_viewport().set_input_as_handled()
