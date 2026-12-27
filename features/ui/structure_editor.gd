extends PanelContainer

signal mode_changed
signal committed

const Guide := preload("res://features/world/placement_guide.gd")
const ChestView := preload("res://features/storage/chest_world.gd")
const BenchView := preload("res://features/crafting/workbench_world.gd")
enum Step { PICK, SELECTED, MOVE, DISCARD }

var step := Step.PICK
var item_id := ""
var source := Vector2i.ZERO
var facing_index := 0
var player: Node2D
var grid: RefCounted
var inventory: RefCounted
var farm: Node2D
var placement: Node
var guide := Guide.new()
var ghost := Sprite2D.new()
var target := Vector2i.ZERO
var _last_target := Vector2i(-1, -1)
var _last_standing := Vector2i(-1, -1)
var _dirty := true
var _move_reason := ""

func configure(actor: Node2D) -> void:
	player = actor
	grid = player.grid
	inventory = player.inventory
	placement = player.placement
	farm = player.get_parent()
	farm.get_node("PlacementGround").add_child(guide)
	farm.add_child(ghost)
	ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	guide.hide()
	ghost.hide()
	%Move.pressed.connect(_start_move)
	%MoveHere.pressed.connect(field_use)
	%Rotate.pressed.connect(rotate)
	%Store.pressed.connect(_remove.bind(true))
	%Discard.pressed.connect(_ask_discard)
	%Cancel.pressed.connect(cancel_step)
	%Confirm.pressed.connect(_remove.bind(false))
	%Done.pressed.connect(close)
	inventory.changed.connect(_invalidate)
	grid.tree_collisions_changed.connect(_invalidate)
	grid.boundary_changed.connect(_invalidate)
	grid.chests_changed.connect(_invalidate)
	grid.workbench_changed.connect(_invalidate)
	grid.sprinklers_changed.connect(_invalidate)
	grid.cabin_moved.connect(_invalidate)
	get_parent().resized.connect(_position_menu)
	resized.connect(_position_menu)
	set_process(false)

func _invalidate() -> void:
	_dirty = true

# 시작 텐트는 인벤토리 품목이 아니므로 이름과 회전 여부를 따로 정한다.
func _display_name() -> String:
	if item_id == grid.CABIN_ID and grid.house.finished:
		return tr("작은 목조 주택")
	return tr("시작 텐트") if item_id == grid.CABIN_ID else tr(inventory.catalog[item_id].display_name)

func _rotatable() -> bool:
	return item_id != grid.CABIN_ID and inventory.catalog[item_id].placement.rotatable

func open() -> void:
	player.get_node("Tilling").cancel()
	placement.editing = true
	placement.preview_cleared.emit()
	player.refresh_visual()
	show()
	set_process(true)
	_pick()
	mode_changed.emit()

func close() -> void:
	if not visible:
		return
	hide()
	set_process(false)
	_pick()
	placement.editing = false
	player.refresh_visual()
	mode_changed.emit()

func _pick() -> void:
	item_id = ""
	step = Step.PICK
	ghost.hide()
	guide.hide()
	_present()

func cancel_step() -> void:
	if step in [Step.DISCARD, Step.MOVE]:
		step = Step.SELECTED
		ghost.hide()
		guide.hide()
		_present()
	elif step == Step.SELECTED:
		_pick()
	else:
		close()

func _present() -> void:
	var selected := step == Step.SELECTED
	%Move.visible = selected
	%Store.visible = selected
	%Discard.visible = selected
	%MoveHere.visible = step == Step.MOVE
	%Rotate.visible = step == Step.MOVE and _rotatable()
	%Title.visible = not selected
	custom_minimum_size.x = 0 if selected else 282
	%Done.text = "" if selected else tr("완료")
	%Cancel.visible = step in [Step.DISCARD, Step.MOVE]
	%Confirm.visible = step == Step.DISCARD
	%Done.visible = step in [Step.PICK, Step.SELECTED]
	%Done.theme_type_variation = &"QuantityButton" if selected else &"TradeButton"
	match step:
		Step.PICK:
			%Title.text = tr("설치물 편집 · 대상을 선택하세요")
		Step.SELECTED:
			var area := Rect2i(source, Vector2i.ONE)
			if item_id == grid.BENCH_ITEM:
				area = Rect2i(grid.cell_at(grid.bench_bounds.position), Vector2i(grid.bench_bounds.size / grid.tile_size))
			elif item_id in grid.PLOT_ITEMS:
				area = grid.plot_area(item_id, source)
			elif item_id == grid.SPRINKLER_ITEM:
				area = grid.sprinkler_area(source)
			elif item_id == grid.CABIN_ID:
				area = grid.cabin_lot
			guide.present(area, grid.tile_size, true)
			%Title.text = _display_name()
			var store_error: String = grid.structure_removal_error(item_id, source, inventory, true)
			var discard_error: String = grid.structure_removal_error(item_id, source, inventory, false)
			%Store.disabled = not store_error.is_empty()
			%Discard.disabled = not discard_error.is_empty()
			%Store.tooltip_text = store_error if %Store.disabled else tr("가방에 보관") + " (B)"
			%Discard.tooltip_text = discard_error if %Discard.disabled else tr("폐기") + " (Del)"
		Step.DISCARD:
			%Title.text = tr("%s 1개를 폐기할까요?") % _display_name()
		Step.MOVE:
			%MoveHere.disabled = not _move_reason.is_empty()
			if not _move_reason.is_empty():
				%Title.text = _move_reason
			elif _rotatable():
				%Title.text = tr("클릭 / Space · 이동 확정   R · 회전")
			else:
				%Title.text = tr("클릭 / Space · 이동 확정")

	reset_size()
	_position_menu()

func _position_menu() -> void:
	if not is_visible_in_tree():
		return
	var mount := get_parent() as Control
	var area := Rect2(Vector2(4, 4), mount.size - Vector2(8, 8))
	var at := Vector2(area.get_center().x - size.x / 2, area.end.y - size.y - 8)
	if step == Step.SELECTED:
		var to_mount := mount.get_global_transform_with_canvas().affine_inverse() * guide.get_global_transform_with_canvas()
		var footprint: Rect2 = to_mount * guide.bounds
		at = Vector2(footprint.get_center().x - size.x / 2, footprint.end.y + 6)
		if at.y + size.y > area.end.y:
			at.y = footprint.position.y - size.y - 6
	position = at.clamp(area.position, (area.end - size).max(area.position)).round()

func selected_shortcut(event: InputEvent) -> bool:
	if step != Step.SELECTED or not event is InputEventKey or not event.pressed:
		return false
	if event.is_action_pressed("edit_structures"):
		if not %Store.disabled:
			_remove(true)
	elif event.keycode == KEY_DELETE:
		if not %Discard.disabled:
			_ask_discard()
	else:
		return false
	return true

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and visible and inventory != null:
		_dirty = true
		_present()

func _ask_discard() -> void:
	step = Step.DISCARD
	_present()
	%Cancel.grab_focus()

func _remove(keep: bool) -> void:
	if (step == Step.SELECTED and keep) or (step == Step.DISCARD and not keep):
		if grid.remove_structure(item_id, source, inventory, keep):
			_pick()
			committed.emit()
		else:
			step = Step.SELECTED
			_present()

func _start_move() -> void:
	step = Step.MOVE
	target = source
	facing_index = 0
	match item_id:
		grid.BENCH_ITEM:
			facing_index = grid.bench_facing
		grid.Chest.ITEM:
			facing_index = grid.chests[source].facing
	_dirty = true
	_refresh_preview()

func rotate() -> void:
	if step == Step.MOVE and _rotatable():
		facing_index = (facing_index + 1) % 4
		_dirty = true
		_refresh_preview()

func field_use() -> void:
	if step == Step.DISCARD:
		return
	if step == Step.MOVE:
		_update_target()
		if grid.move_structure(item_id, source, target, player.occupied_cell(), facing_index, inventory):
			placement.get_node("Residents").placement_finished()
			_pick()
			committed.emit()
		else:
			_dirty = true
			_refresh_preview()
		return
	var cell: Vector2i = player.occupied_cell() + player.facing
	var vertex: Vector2i = farm.get_node("Sprinklers").target_vertex()
	var hit_head: bool = grid.sprinklers.has(vertex)
	if placement.using_mouse():
		var point: Vector2 = placement.pointer_in_farm()
		cell = farm.get_node("FarmView").pick_post_or_cell(point)
		hit_head = hit_head and point.distance_to(Vector2(vertex) * grid.tile_size) <= grid.tile_size * 0.4
	item_id = grid.SPRINKLER_ITEM if hit_head else grid.structure_kind_at(cell)
	if item_id.is_empty():
		_pick()
		return
	source = vertex if hit_head else cell
	step = Step.SELECTED
	_present()

func _process(_delta: float) -> void:
	if step == Step.MOVE:
		_update_target()
		_refresh_preview()
	elif step == Step.SELECTED:
		if _dirty:
			_dirty = false
			_present()
		else:
			_position_menu()

func _update_target() -> void:
	if placement.using_mouse() and get_viewport().gui_get_hovered_control() != null:
		return
	if item_id == grid.SPRINKLER_ITEM:
		target = farm.get_node("Sprinklers").target_vertex()
	elif placement.using_mouse():
		target = grid.cell_at(placement.pointer_in_farm())
	else:
		target = player.occupied_cell() + player.facing

func _refresh_preview() -> void:
	var standing: Vector2i = player.occupied_cell()
	if not _dirty and target == _last_target and standing == _last_standing:
		return
	_dirty = false
	_last_target = target
	_last_standing = standing
	_move_reason = grid.structure_move_error(item_id, source, target, standing, facing_index, inventory)
	var allowed := _move_reason.is_empty()
	var area: Rect2i = grid.structure_move_area(item_id, source, target, facing_index)
	guide.present(area, grid.tile_size, allowed)
	ghost.position = (Vector2(area.position) + Vector2(area.size) * 0.5) * grid.tile_size
	ghost.scale = Vector2.ONE * grid.tile_size / 32.0
	var art: Resource = farm.get_node("FarmView").art
	match item_id:
		grid.CABIN_ID:
			# 집 원화는 집터 아래 변 중앙을 발 기준으로 위로 그린다.
			var color: int = grid.CABIN_COLORS.find(grid.cabin_color)
			ghost.texture = art.starter_cabins[color] if grid.house.finished else art.starter_home_texture(color)
			if ghost.texture == null:
				ghost.hide()
				return
			ghost.scale *= grid.cabin_scale if grid.house.finished else grid.cabin_scale / art.density(ghost.texture)
			ghost.position = Vector2(area.position + Vector2i(area.size.x / 2, area.size.y)) * grid.tile_size - Vector2(0, ghost.texture.get_height() * ghost.scale.y * 0.5)
		grid.BENCH_ITEM:
			ghost.texture = art.workbench_views.get_frame_texture(&"default", facing_index)
			ghost.scale *= BenchView.ART_SCALE
			ghost.position += Guide.furniture_lift(grid.tile_size)
		grid.Chest.ITEM:
			ghost.texture = ChestView.frames_for(grid.chests[source]).get_frame_texture(ChestView.FACING_ANIMATIONS[facing_index], 0)
			ghost.position += grid.CRATE.placement.draw_offset + Guide.furniture_lift(grid.tile_size)
		grid.BUNDLE_ITEM:
			ghost.texture = ChestView.BUNDLE
			ghost.position += Guide.furniture_lift(grid.tile_size)
		grid.CAMPFIRE:
			ghost.texture = inventory.catalog[item_id].icon
			ghost.position += Guide.furniture_lift(grid.tile_size)
		grid.BLOCK_ITEM:
			ghost.texture = ChestView.BLOCK
			ghost.position += Guide.furniture_lift(grid.tile_size)
		_ when item_id in grid.PLOT_ITEMS:
			preload("res://features/farm/plot_art.gd").position_sprite(ghost, grid, item_id, target, source)
		grid.SPRINKLER_ITEM: ghost.texture = art.sprinkler_head
		grid.FENCE_ITEM:
			ghost.texture = inventory.catalog[item_id].icon
			ghost.position += Vector2(1, -10) * ghost.scale
	ghost.show()
	_present()
