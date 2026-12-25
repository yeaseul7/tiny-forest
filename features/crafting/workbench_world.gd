extends Sprite2D

const ObjectLight := preload("res://features/farm/object_light.gd")
const GroundShadow := preload("res://features/farm/ground_shadow.gd")

const Guide := preload("res://features/world/placement_guide.gd")

const ART_SCALE := 0.625
const TILE_PIXELS := 32.0

var grid: RefCounted
var player: Node2D
var inventory: RefCounted
var _views: SpriteFrames
var _overlay := Guide.new()
var _footprint := Rect2i()
var _allowed := false
var _obstacle := ""
var _reason_label: Label
var _last_standing := Vector2i(-1, -1)

func configure(model: RefCounted, actor: Node2D, items: RefCounted, art: Resource, reason_label: Label, ground: Node2D) -> void:
	_reason_label = reason_label
	grid = model
	player = actor
	inventory = items
	_views = art.workbench_views
	centered = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	scale = Vector2.ONE * grid.tile_size / TILE_PIXELS * ART_SCALE
	_overlay.hide()
	ground.add_child(_overlay)
	player.placement.rotated.connect(_rotate_preview)
	player.placement.preview_cleared.connect(_clear_preview)
	grid.chests_changed.connect(_invalidate_cells)
	grid.tree_collisions_changed.connect(_invalidate_cells)
	grid.boundary_changed.connect(_invalidate_cells)
	grid.workbench_changed.connect(_show_installed)
	if grid.bench_bounds.has_area():
		_show_installed()
	else:
		hide()

func _pose(bounds: Rect2, facing: int) -> void:
	texture = _views.get_frame_texture(&"default", facing)
	offset = -grid.BENCH.placement.foot_offset(texture.get_height())
	position = bounds.get_center() - offset * scale

func _show_installed() -> void:
	_invalidate_cells()
	if not grid.bench_bounds.has_area():
		_clear_preview()
		return
	_reason_label.hide()
	_pose(grid.bench_bounds, grid.bench_facing)
	ObjectLight.apply(self, self.get_rect())
	GroundShadow.fit(self, Vector2(texture.get_width() * 1.06, 16), Vector2.ZERO, true)
	$GroundShadow.show()
	$SunShadow.show()
	_overlay.hide()
	show()

func _process(_delta: float) -> void:
	if grid == null or grid.bench_bounds.has_area():
		return
	visible = inventory.selected_id() == grid.BENCH_ITEM and player.placement.can_preview() and player.get_node("Tilling").field_action == &"place"
	if not visible:
		_overlay.hide()
		_reason_label.hide()
		_invalidate_cells()
		return
	var standing: Vector2i = player.occupied_cell()
	var first: Vector2i = player.placement.target_cell()
	var preview_facing: int = player.placement.rotation_index
	var area: Rect2i = grid.workbench_footprint(first, standing, preview_facing)
	var obstacle: String = grid.footprint_obstacle_reason(area)
	if area != _footprint or standing != _last_standing or obstacle != _obstacle:
		_footprint = area
		_last_standing = standing
		_obstacle = obstacle
		var reason: String = grid.workbench_placement_error(first, standing, preview_facing)
		_allowed = reason.is_empty()
		_pose(Rect2(Vector2(area.position) * grid.tile_size, Vector2(area.size) * grid.tile_size), preview_facing)
		position += Guide.furniture_lift(grid.tile_size)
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
	var sprite_top := (get_global_transform_with_canvas() * get_rect()).position.y
	var at := Vector2(border.get_center().x - label_size.x * 0.5, minf(border.position.y, sprite_top) - label_size.y - 4)
	if at.y < view.position.y:
		at.y = border.end.y + 4
	_reason_label.position = at.clamp(view.position, (view.end - label_size).max(view.position)).round()

func _invalidate_cells() -> void:
	_footprint = Rect2i()

func _clear_preview() -> void:
	_overlay.hide()
	if not grid.bench_bounds.has_area():
		if has_node("GroundShadow"):
			$GroundShadow.hide()
			$SunShadow.hide()
		hide()
		_reason_label.hide()
		_invalidate_cells()

func _rotate_preview() -> void:
	_invalidate_cells()
	_process(0)
