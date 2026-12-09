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
	set_process(false)

func _invalidate() -> void:
	_dirty = true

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
	%Gap.visible = selected
	%Cancel.visible = step in [Step.DISCARD, Step.MOVE]
	%Confirm.visible = step == Step.DISCARD
	%Done.visible = step != Step.DISCARD
	match step:
		Step.PICK:
			%Title.text = tr("설치물 편집 · 대상을 선택하세요")
		Step.SELECTED:
			var area := Rect2i(source, Vector2i.ONE)
			if item_id == grid.BENCH_ITEM:
				area = Rect2i(grid.cell_at(grid.bench_bounds.position), Vector2i(grid.bench_bounds.size / grid.tile_size))
			elif item_id == grid.SPRINKLER_ITEM:
				area = grid.sprinkler_area(source)
			guide.present(area, grid.tile_size, true)
			%Title.text = tr(inventory.catalog[item_id].display_name)
			%Store.tooltip_text = grid.structure_removal_error(item_id, source, inventory, true)
			%Discard.tooltip_text = grid.structure_removal_error(item_id, source, inventory, false)
			%Store.disabled = not %Store.tooltip_text.is_empty()
			%Discard.disabled = not %Discard.tooltip_text.is_empty()
		Step.DISCARD:
			%Title.text = tr("%s 1개를 폐기할까요?") % tr(inventory.catalog[item_id].display_name)
		Step.MOVE:
			if not _move_reason.is_empty():
				%Title.text = _move_reason
			elif inventory.catalog[item_id].placement.rotatable:
				%Title.text = tr("클릭 / Space · 이동 확정   R · 회전")
			else:
				%Title.text = tr("클릭 / Space · 이동 확정")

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
	if step == Step.MOVE and inventory.catalog[item_id].placement.rotatable:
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
	elif _dirty and step == Step.SELECTED:
		_dirty = false
		_present()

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
		grid.BENCH_ITEM:
			ghost.texture = art.workbench_views.get_frame_texture(&"default", facing_index)
			ghost.scale *= BenchView.ART_SCALE
			ghost.position += Guide.furniture_lift(grid.tile_size)
		grid.Chest.ITEM:
			ghost.texture = ChestView.FRAMES.get_frame_texture(ChestView.FACING_ANIMATIONS[facing_index], 0)
			ghost.position += grid.CRATE.placement.draw_offset + Guide.furniture_lift(grid.tile_size)
		grid.BUNDLE_ITEM:
			ghost.texture = ChestView.BUNDLE
			ghost.position += Guide.furniture_lift(grid.tile_size)
		grid.BLOCK_ITEM:
			ghost.texture = ChestView.BLOCK
			ghost.position += Guide.furniture_lift(grid.tile_size)
		grid.SPRINKLER_ITEM: ghost.texture = art.sprinkler_head
		grid.FENCE_ITEM:
			ghost.texture = inventory.catalog[item_id].icon
			ghost.position += Vector2(1, -10) * ghost.scale
	ghost.show()
	_present()
