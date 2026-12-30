extends PanelContainer

signal mode_changed
signal committed

const Feedback := preload("res://features/ui/structure_move_feedback.gd")
const Guide := preload("res://features/world/placement_guide.gd")
const ChestView := preload("res://features/storage/chest_world.gd")
const BenchView := preload("res://features/crafting/workbench_world.gd")
enum Step { PICK, SELECTED, MOVE, DISCARD }

var step := Step.PICK
var item_id := ""
var source := Vector2i.ZERO
var facing_index := 0
var _source_facing := 0
var _undo_id := ""
var _undo_from := Vector2i.ZERO
var _undo_to := Vector2i.ZERO
var _undo_facing := 0
var _pinned := Vector2i.ZERO
var _warning_time := 0.0
var _idle_time := 0.0
var _glide := Vector2.ZERO
var _held_time := 0.0
var _turn_time := 0.0
var _feedback := Feedback.new()
var _shadow := Node2D.new()
var _sprout_bounce: Tween
var _hover_id := ""
var _hover_cell := Vector2i.ZERO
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
@onready var warning: Label = $"../MoveWarning"

func configure(actor: Node2D) -> void:
	player = actor
	grid = player.grid
	inventory = player.inventory
	placement = player.placement
	farm = player.get_parent()
	farm.get_node("PlacementGround").add_child(guide)
	farm.add_child(ghost)
	ghost.z_index = 32
	guide.add_child(_shadow)
	_shadow.hide()
	get_parent().add_child(_feedback)
	get_parent().move_child(_feedback, 0)
	ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	guide.hide()
	ghost.hide()
	for button: Button in [%MoveHere, %Rotate, %Cancel, %More, %Undo, %Done]:
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.mouse_entered.connect(_hover_button.bind(button))
		button.mouse_exited.connect(_leave_button.bind(button))
	%More.toggled.connect(%Popup.set_visible)
	%Undo.pressed.connect(_undo)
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

func _hover_button(button: Button) -> void:
	# 같은 프레임에 버튼을 눌러도 직전에 머물던 칸에서 동작하도록 한다.
	if step == Step.MOVE and target != _pinned:
		target = _pinned
		_refresh_preview()
	if button == %MoveHere or button.disabled or button.theme_type_variation != &"MoveTab":
		return
	var sprout := %Sprout as Sprite2D
	if sprout.get_parent() != button:
		sprout.reparent(button, false)
	sprout.show()
	sprout.position = Vector2(11, 0)
	if _sprout_bounce:
		_sprout_bounce.kill()
	_sprout_bounce = create_tween().set_trans(Tween.TRANS_QUAD)
	_sprout_bounce.tween_property(sprout, "position:y", -5, 0.13).set_ease(Tween.EASE_OUT)
	_sprout_bounce.tween_property(sprout, "position:y", 0, 0.12)
	_sprout_bounce.tween_property(sprout, "position:y", -2, 0.08)
	_sprout_bounce.tween_property(sprout, "position:y", 0, 0.09)

func _leave_button(button: Button) -> void:
	if %Sprout.get_parent() == button:
		%Sprout.hide()
	if button.has_focus():
		button.release_focus()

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
	_undo_id = ""
	hide()
	set_process(false)
	_pick()
	placement.editing = false
	player.refresh_visual()
	mode_changed.emit()

func _pick() -> void:
	item_id = ""
	step = Step.PICK
	_end_preview()
	_present()

func _end_preview() -> void:
	_feedback.finish_landing()
	%More.button_pressed = false
	%Sprout.hide()
	_feedback.hide()
	_shadow.hide()
	_hover_id = ""
	guide.self_modulate.a = 1.0
	ghost.offset = Vector2.ZERO
	farm.get_node("FarmView").clear_move_source()
	warning.hide()
	ghost.hide()
	guide.hide()

func cancel_step() -> void:
	if %Popup.visible:
		%More.button_pressed = false
	elif step in [Step.DISCARD, Step.MOVE]:
		step = Step.SELECTED
		_end_preview()
		_present()
	elif step == Step.SELECTED:
		_pick()
	else:
		close()

func _present() -> void:
	var selected := step == Step.SELECTED
	var moving := step == Step.MOVE
	var can_undo := step == Step.PICK and not _undo_id.is_empty()
	theme_type_variation = &"MoveRow" if moving or can_undo else &"PlacementPlaque"
	%Pointer.visible = step == Step.PICK and not can_undo
	%Move.visible = selected
	%Undo.visible = can_undo
	%More.visible = moving and item_id != grid.CABIN_ID
	var options_parent: Control = %Popup if moving else $Actions
	if %Options.get_parent() != options_parent:
		%Options.reparent(options_parent, false)
		if not moving:
			$Actions.move_child(%Options, %Done.get_index())
	%Options.visible = selected or moving
	if selected or step == Step.MOVE:
		var store_error: String = grid.structure_removal_error(item_id, source, inventory, true)
		var discard_error: String = grid.structure_removal_error(item_id, source, inventory, false)
		%Store.disabled = not store_error.is_empty()
		%Discard.disabled = not discard_error.is_empty()
		%Store.tooltip_text = store_error if %Store.disabled else tr("가방에 보관") + (" (B)" if selected else "")
		%Discard.tooltip_text = discard_error if %Discard.disabled else tr("폐기") + " (Del)"
	%MoveHere.visible = step == Step.MOVE
	%Rotate.visible = step == Step.MOVE and _rotatable()
	%Title.visible = step in [Step.PICK, Step.DISCARD] and not can_undo
	%Done.custom_minimum_size = Vector2(84, 34) if can_undo else Vector2(24, 24)
	%Done.icon = null if can_undo else preload("res://assets/ui/recipe_check.png")
	%Done.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if selected else HORIZONTAL_ALIGNMENT_LEFT
	%Done.text = "" if selected else tr("완료")
	%Cancel.visible = step in [Step.DISCARD, Step.MOVE]
	%Confirm.visible = step == Step.DISCARD
	%Done.visible = step in [Step.PICK, Step.SELECTED]
	%Done.theme_type_variation = &"MoveTab" if can_undo else (&"QuantityButton" if selected else &"TradeButton")
	%Rotate.tooltip_text = tr("우클릭 · 회전") + " (R)"
	match step:
		Step.PICK:
			%Title.text = tr("옮길 물건을 선택하세요")
		Step.SELECTED:
			var area: Rect2i = grid.structure_move_area(item_id, source, source, _facing())
			guide.present(area, grid.tile_size, true)
			%Title.text = _display_name()
		Step.DISCARD:
			%Title.text = tr("%s 1개를 폐기할까요?") % _display_name()
		Step.MOVE:
			%MoveHere.disabled = not _move_reason.is_empty()
			%MoveHere.modulate = Color("#ac9184") if %MoveHere.disabled else Color.WHITE
			%MoveHere.tooltip_text = _move_reason if %MoveHere.disabled else tr("이동 확정") + " (Space)"
			warning.visible = %MoveHere.disabled

	reset_size()
	_position_menu()

func _footprint() -> Rect2:
	var to_hud := _feedback.get_global_transform_with_canvas().affine_inverse()
	return to_hud * guide.get_global_transform_with_canvas() * guide.bounds

func _show_move_feedback() -> void:
	var rect := _footprint()
	var hand := Vector2.INF
	if placement.using_mouse() and placement.pointer_over_field() and not %Popup.visible:
		var world_to_hud := _feedback.get_global_transform_with_canvas().affine_inverse() * farm.get_global_transform_with_canvas()
		hand = rect.get_center() + Vector2(25, -14) + world_to_hud.basis_xform(_glide)
	_feedback.mark(rect, guide.allowed, facing_index if _rotatable() else -1, hand)
	if ghost.visible and item_id != grid.Chest.ITEM:
		var to_hud := _feedback.get_global_transform_with_canvas().affine_inverse()
		rect = rect.merge(to_hud * ghost.get_global_transform_with_canvas() * ghost.get_rect())
	var hint := ""
	if guide.allowed and _rotatable() and facing_index == _source_facing and _turn_time <= 0 and _idle_time > 0.22 and _idle_time < 1.6:
		hint = tr("우클릭 · 회전") if placement.using_mouse() else "R · " + tr("회전")
	_feedback.caption(_feedback.hint, hint, rect, position.y)
	_feedback.caption(warning, _move_reason, rect, position.y)

func _position_menu() -> void:
	if not is_visible_in_tree():
		return
	var mount := get_parent() as Control
	var area := Rect2(Vector2(4, 4), mount.size - Vector2(8, 8))
	var at := Vector2(area.get_center().x - size.x / 2, area.end.y - size.y - 14)
	if step == Step.SELECTED:
		var to_mount := mount.get_global_transform_with_canvas().affine_inverse() * guide.get_global_transform_with_canvas()
		var footprint: Rect2 = to_mount * guide.bounds
		at = Vector2(footprint.get_center().x - size.x / 2, footprint.end.y + 6)
		if at.y + size.y > area.end.y:
			at.y = footprint.position.y - size.y - 6
	position = at.clamp(area.position, (area.end - size).max(area.position)).round()

func selected_shortcut(event: InputEvent) -> bool:
	if step == Step.PICK and event is InputEventKey and event.pressed and event.keycode == KEY_Z and (event.ctrl_pressed or event.meta_pressed):
		_undo()
		return true
	if step not in [Step.SELECTED, Step.MOVE] or not event is InputEventKey or not event.pressed:
		return false
	if step == Step.SELECTED and event.is_action_pressed("edit_structures"):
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
	_end_preview()
	step = Step.DISCARD
	_present()
	%Cancel.grab_focus()

func _remove(keep: bool) -> void:
	if (step in [Step.SELECTED, Step.MOVE] and keep) or (step == Step.DISCARD and not keep):
		if grid.remove_structure(item_id, source, inventory, keep):
			_undo_id = ""
			_pick()
			committed.emit()
		else:
			_end_preview()
			step = Step.SELECTED
			_present()

func _facing() -> int:
	if item_id == grid.BENCH_ITEM:
		return grid.bench_facing
	if item_id == grid.Chest.ITEM:
		return grid.chests[source].facing
	return 0

func _start_move() -> void:
	_feedback.finish_landing()
	step = Step.MOVE
	_glide = Vector2.ZERO
	_held_time = 0
	_idle_time = 0
	_turn_time = 0
	_pinned = source
	target = source
	facing_index = _facing()
	_source_facing = facing_index
	_dirty = true
	_refresh_preview()

func rotate() -> void:
	if step == Step.MOVE and _rotatable():
		_turn_time = 0.26
		facing_index = (facing_index + 1) % 4
		_dirty = true
		_refresh_preview()

# 현재 편집 중 마지막 이동만 기록한다. 되돌릴 때도 같은 점유 검사와 저장 경로를 거친다.
func _undo() -> void:
	if step != Step.PICK or _undo_id.is_empty():
		return
	_feedback.finish_landing()
	var reason: String = grid.structure_move_error(_undo_id, _undo_from, _undo_to, player.occupied_cell(), _undo_facing, inventory)
	if not reason.is_empty():
		_feedback.caption(warning, reason, get_rect(), position.y)
		_warning_time = 1.8
		return
	if grid.move_structure(_undo_id, _undo_from, _undo_to, player.occupied_cell(), _undo_facing, inventory):
		var id := _undo_id
		_undo_id = ""
		_finish_move(id, _undo_to, _undo_from)

func _finish_move(id: String, cell: Vector2i, previous: Vector2i) -> void:
	placement.get_node("Residents").placement_finished()
	_pick()
	var area: Rect2i = grid.structure_move_area(id, cell, cell, grid.bench_facing if id == grid.BENCH_ITEM else 0)
	Feedback.sparkle(farm, Rect2(Vector2(area.position) * grid.tile_size, Vector2(area.size) * grid.tile_size))
	var sprite: Node2D = farm.get_node("FarmView").structure_sprite(id, cell)
	_feedback.land(sprite, Vector2(previous - cell) * float(grid.tile_size))
	committed.emit()

func field_use(clicked := false) -> void:
	if step == Step.DISCARD:
		return
	if step == Step.MOVE:
		if %Popup.visible:
			%More.button_pressed = false
			return
		_update_target()
		if grid.move_structure(item_id, source, target, player.occupied_cell(), facing_index, inventory):
			if source != target or _source_facing != facing_index:
				_undo_id = item_id
				_undo_from = target
				_undo_to = source
				_undo_facing = _source_facing
			_finish_move(item_id, target, target)
		else:
			_dirty = true
			_refresh_preview()
		return
	if not _find_item():
		_pick()
		return
	if clicked:
		_start_move()
		return
	_end_preview()
	step = Step.SELECTED
	_present()

func _find_item() -> bool:
	var cell: Vector2i = player.occupied_cell() + player.facing
	var vertex: Vector2i = farm.get_node("Sprinklers").target_vertex()
	var hit_head: bool = grid.sprinklers.has(vertex)
	if placement.using_mouse():
		var point: Vector2 = placement.pointer_in_farm()
		cell = farm.get_node("FarmView").pick_post_or_cell(point)
		hit_head = hit_head and point.distance_to(Vector2(vertex) * grid.tile_size) <= grid.tile_size * 0.4
	item_id = grid.SPRINKLER_ITEM if hit_head else grid.structure_kind_at(cell)
	source = vertex if hit_head else cell
	return not item_id.is_empty()

func _hover_source() -> void:
	if not placement.using_mouse() or not placement.pointer_over_field() or not _find_item():
		_feedback.hide()
		_hover_id = ""
		return
	if _hover_id != item_id or _hover_cell != source or _dirty:
		_hover_id = item_id
		_hover_cell = source
		_dirty = false
		var area: Rect2i = grid.structure_move_area(item_id, source, source, _facing())
		guide.present(area, grid.tile_size, true)
		guide.hide()
	var rect := _footprint()
	_feedback.mark(rect, true, -1, rect.get_center() + Vector2(5, 1))
	_feedback.caption(_feedback.hint, _display_name(), rect, position.y)

func _process(delta: float) -> void:
	if step == Step.PICK:
		if warning.visible:
			_warning_time -= delta
			warning.visible = _warning_time > 0
		_hover_source()
	elif step == Step.MOVE:
		_update_target()
		_refresh_preview()
		_idle_time += delta
		_held_time += delta
		_turn_time = maxf(0.0, _turn_time - delta)
		if _idle_time >= 0.13:
			_pinned = target
		var lift := 7.5 * smoothstep(0.0, 0.2, _held_time) + sin(_held_time * 5) * 0.8
		lift += sin(PI * minf(_held_time / 0.4, 1.0)) * 4.0 + sin(PI * _turn_time / 0.26) * 3.0
		# 칸 표시는 즉시 갱신하고 손과 물체만 짧게 따라오게 한다.
		_glide = _glide.lerp(Vector2.ZERO, 1.0 - exp(-22.0 * delta))
		ghost.offset = (_glide.round() + Vector2.UP * roundf(lift)) / ghost.scale
		_show_move_feedback()
	elif step == Step.SELECTED:
		if _dirty:
			_dirty = false
			_present()
		else:
			_position_menu()

func _update_target() -> void:
	if %Popup.visible:
		return
	var hovered := get_viewport().gui_get_hovered_control()
	if placement.using_mouse() and hovered != null:
		# 포인터가 조작 줄로 내려가는 동안 스친 칸을 확정하지 않는다.
		if hovered == self or is_ancestor_of(hovered):
			target = _pinned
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
	if _last_target != target:
		if ghost.visible and _held_time > 0.0:
			_glide = (_glide + Vector2(_last_target - target) * float(grid.tile_size)).limit_length(grid.tile_size)
		_idle_time = 0
	_last_target = target
	_last_standing = standing
	_move_reason = grid.structure_move_error(item_id, source, target, standing, facing_index, inventory)
	if not _move_reason.is_empty() and _move_reason == tr("농지와 겹칩니다."):
		_move_reason = tr("밭 위에는 놓을 수 없어요")
	var allowed := _move_reason.is_empty()
	var area: Rect2i = grid.structure_move_area(item_id, source, target, facing_index)
	guide.present(area, grid.tile_size, allowed)
	guide.self_modulate.a = 0.35 if allowed else 0.8
	_shadow.visible = item_id != grid.CABIN_ID
	if _shadow.visible:
		preload("res://features/farm/ground_shadow.gd").fit(_shadow, Vector2(guide.bounds.size.x * 0.84, 7), guide.bounds.get_center() + Vector2(0, 6))
	ghost.modulate = Color.WHITE if allowed else Color("#ffb2a2")
	ghost.position = (Vector2(area.position) + Vector2(area.size) * 0.5) * grid.tile_size
	ghost.scale = Vector2.ONE * grid.tile_size / 32.0
	var view := farm.get_node("FarmView")
	view.show_move_source(item_id, source)
	var art: Resource = view.art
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
		grid.Chest.ITEM:
			ghost.texture = ChestView.frames_for(grid.chests[source]).get_frame_texture(ChestView.FACING_ANIMATIONS[facing_index], 0)
			ghost.position += grid.CRATE.placement.draw_offset
		grid.BUNDLE_ITEM:
			ghost.texture = ChestView.BUNDLE
		grid.CAMPFIRE:
			ghost.texture = inventory.catalog[item_id].icon
		grid.BLOCK_ITEM:
			ghost.texture = ChestView.BLOCK
		_ when item_id in grid.PLOT_ITEMS:
			preload("res://features/farm/plot_art.gd").position_sprite(ghost, grid, item_id, target, source)
		grid.SPRINKLER_ITEM: ghost.texture = art.sprinkler_head
		grid.FENCE_ITEM:
			ghost.texture = inventory.catalog[item_id].icon
			ghost.position += Vector2(1, -10) * ghost.scale
	ghost.show()
	_present()
	_show_move_feedback()
