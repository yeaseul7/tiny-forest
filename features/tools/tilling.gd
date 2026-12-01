extends Node

signal target_changed(cell: Vector2i)

const NO_CELL := Vector2i(-1, -1)
var selected_cell := NO_CELL
var _mouse_selected := false
var _mouse_cell := NO_CELL
var _work_origin := Vector2.ZERO
var _last_aim := Vector2.ZERO
var _last_auto_cell := NO_CELL

enum State { IDLE, WORKING, COMPLETED, CANCELLED }
const ItemDefinition = preload("res://config/item_definition.gd")

var state: State = State.IDLE
var message: String = "금빛 모서리가 표시된 칸에 Space로 작업하세요."
var work_cell := Vector2i(-1, -1)
var tool: Resource
var active_tool: Resource
var active_action: String = "till"
var _active_item_id: String = ""
var work_animation: StringName = &"hands"
var _player: Node2D
var _grid: RefCounted
var _elapsed: float = 0.0
var _duration: float = 1.5

var progress: float:
	get:
		if state == State.COMPLETED:
			return 1.0
		return clampf(_elapsed / _duration, 0.0, 1.0) if is_working() else 0.0

func configure(player: Node2D, grid: RefCounted, equipment: Resource) -> void:
	assert(equipment == null or equipment.work_duration > 0.0)
	_player = player
	if _grid != null and _grid.tile_updated.is_connected(_on_tile_updated):
		_grid.tile_updated.disconnect(_on_tile_updated)
	_grid = grid
	_grid.tile_updated.connect(_on_tile_updated)
	clear_mouse_target()
	_last_auto_cell = NO_CELL
	tool = equipment
	active_tool = null
	active_action = "till"
	_active_item_id = ""
	state = State.IDLE
	_elapsed = 0.0
	work_cell = Vector2i(-1, -1)
	message = "금빛 모서리가 표시된 칸에 Space로 작업하세요."

func is_working() -> bool:
	return state == State.WORKING

func set_tool(equipment: Resource) -> void:
	if tool != equipment:
		cancel()
	tool = equipment
	message = "금빛 모서리가 표시된 칸에 Space로 작업하세요." if equipment != null else "이 아이템으로는 작업할 수 없습니다."

func clear_mouse_target() -> void:
	_mouse_selected = false
	_mouse_cell = NO_CELL

func select_cell(cell: Vector2i) -> void:
	if is_working() or _player.interaction_blocked or _player.is_moving:
		return
	_mouse_selected = true
	_mouse_cell = cell if _in_reach(cell) else NO_CELL
	update_target()

# 수확물이 선택되었거나 빈 슬롯이 없으면, 익은 작물은 잠시 맨손으로 딴다.
func _can_free_hands() -> bool:
	if _player.inventory == null:
		return false
	var item: Resource = _player.inventory.selected_item()
	return _player.inventory.first_empty_quick_slot() < 0 or (item != null and item.kind == ItemDefinition.Kind.CROP)

func _tool_at(cell: Vector2i) -> Resource:
	if _grid.can_harvest(cell) and _can_free_hands():
		return _player.bare_hands_tool
	return tool

func _in_reach(cell: Vector2i) -> bool:
	var target_tool := _tool_at(cell)
	if not _grid.is_farmland(cell) or target_tool == null:
		return false
	var center: Vector2 = _grid.cell_center(cell)
	var side: float = _grid.tile_size
	var reach := Vector2(target_tool.work_range) * side
	if reach.x <= 0 or reach.y <= 0:
		return false
	# 발 바로 밑의 중심만 제외하고, 손이 심는 자리(칸 중앙 ¾)의 어느 부분에든 닿으면 된다.
	var offset: Vector2 = (_player.position - center).abs()
	if offset.length() < side * 0.125:
		return false
	var gap := (offset - Vector2.ONE * side * 0.375).max(Vector2.ZERO)
	return (gap / reach).length_squared() <= 1.00001 and not _grid.crosses_fence(_player.position, center)

func _action_at(cell: Vector2i) -> String:
	var target_tool := _tool_at(cell)
	if target_tool != null:
		for action in target_tool.supported_actions:
			if _can_apply(action, cell):
				return action
	return ""

func _on_tile_updated(_cell: Vector2i) -> void:
	update_target()

func update_target() -> void:
	if _player == null:
		return
	var next := NO_CELL
	if is_working():
		next = work_cell
	elif not _player.interaction_blocked and not _player.is_moving and (tool != null or _can_free_hands()):
		if _mouse_selected:
			if _in_reach(_mouse_cell) and not _action_at(_mouse_cell).is_empty():
				next = _mouse_cell
		else:
			next = _facing_target()
			_last_auto_cell = next
			_last_aim = _aim_direction()
	if next != selected_cell:
		selected_cell = next
		target_changed.emit(next)

func _aim_direction() -> Vector2:
	return Vector2(_player.diagonal_aim if _player.diagonal_aim != Vector2i.ZERO else _player.facing).normalized()

func _facing_target() -> Vector2i:
	var foot: Vector2 = _player.position
	var forward := _aim_direction()
	# 바로 앞 두둑을 먼저 겨냥한다. 대각선도 두 축에서 같은 칸 비율만큼 내다본다.
	var aim: Vector2 = foot + forward.sign() * (_grid.tile_size * 0.625)
	# 시선이 지나가는 칸만 자동 선택한다. 고랑 경계에서는 양옆 한 픽셀을 허용한다.
	var half_width: float = _grid.tile_size * (0.5 + 1.0 / 32.0)
	var best := NO_CELL
	var best_distance := INF
	var origin: Vector2i = _player.occupied_cell()
	var radius: Vector2i = tool.work_range if tool != null else Vector2i.ZERO
	if _can_free_hands():
		radius = radius.max(_player.bare_hands_tool.work_range)
	var bounds := Rect2i(origin - radius, radius * 2 + Vector2i.ONE).intersection(_grid.bed_rect)
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			var center: Vector2 = _grid.cell_center(cell)
			if absf(forward.cross(center - foot)) > half_width:
				continue
			if forward.dot(foot.direction_to(center)) < 0.5 or not _in_reach(cell) or _action_at(cell).is_empty():
				continue
			var distance := aim.distance_to(center)
			# 모서리에서 거의 같은 두 후보는 직전 선택을 두 픽셀까지 우선한다.
			if cell == _last_auto_cell and _last_aim == forward:
				distance -= 2.0 * _grid.tile_size / 32.0
			if distance < best_distance:
				best = cell
				best_distance = distance
	return best

func try_start() -> bool:
	if is_working() or _player == null:
		return false
	update_target()
	if selected_cell == NO_CELL:
		message = action_hint()
		return false
	var cell := selected_cell
	active_action = _action_at(cell)
	var toward: Vector2 = _grid.cell_center(cell) - _player.position
	if not is_equal_approx(absf(toward.x), absf(toward.y)) or toward.dot(Vector2(_player.facing)) <= 0:
		_player.facing = Vector2i(signi(toward.x), 0) if absf(toward.x) > absf(toward.y) else Vector2i(0, signi(toward.y))
	_work_origin = _player.position
	_active_item_id = _player.inventory.selected_id() if _player.inventory != null else ""
	work_cell = cell
	active_tool = _tool_at(cell)
	_duration = active_tool.work_duration
	work_animation = active_tool.animation_prefix
	assert(_duration > 0.0)
	_elapsed = 0.0
	state = State.WORKING
	message = "수확 중" if active_action == "harvest" else "%s 작업 중" % tool.tool_name
	_player.refresh_visual()
	return true

func advance(delta: float) -> void:
	if not is_working():
		return
	if _player.is_moving or not _player.position.is_equal_approx(_work_origin) or not _in_reach(work_cell) or not _can_apply(active_action, work_cell) or not _equipment_valid():
		cancel()
		return
	_elapsed = minf(_elapsed + maxf(delta, 0.0), _duration)
	if _elapsed < _duration:
		return
	# 상태를 먼저 확정해 마지막 소모품 소비 신호가 완료 작업을 취소하지 않게 한다.
	state = State.COMPLETED
	var applied := false
	match active_action:
		"till": applied = _grid.till(work_cell)
		"water": applied = _grid.water(work_cell)
		"fertilize": applied = _grid.fertilize(work_cell)
		"harvest":
			var produce_id: String = _grid.planted_crop(work_cell).id
			applied = _grid.harvest(work_cell)
			if applied:
				_player.inventory.add_item(produce_id, 1, true)
		"plant": applied = _grid.plant(work_cell, _active_item_id)
	if applied:
		if active_action in ["fertilize", "plant"]:
			_player.inventory.consume(_active_item_id)
		message = {"till": "경작 완료", "water": "물 주기 완료", "fertilize": "비료 주기 완료", "plant": "씨앗 심기 완료", "harvest": "수확 완료"}[active_action]
		_player.refresh_visual()
	else:
		state = State.WORKING
		cancel()

func _can_apply(action: String, cell: Vector2i) -> bool:
	match action:
		"till": return _grid.can_till(cell)
		"harvest":
			if not _grid.can_harvest(cell) or _player.inventory == null:
				return false
			var id: String = _grid.planted_crop(cell).id
			var item: Resource = _player.inventory.catalog.get(id)
			return item != null and _player.inventory.quantity(id) < item.max_quantity
		"water": return _grid.can_water(cell)
		"fertilize": return _grid.can_fertilize(cell) and _has_consumable(action)
		"plant": return _grid.can_plant(cell) and _has_consumable(action)
	return false

func _has_consumable(action: String) -> bool:
	if _player.inventory == null:
		return false
	var item: Resource = _player.inventory.selected_item()
	var expected_kind: int = ItemDefinition.Kind.SEED if action == "plant" else ItemDefinition.Kind.FERTILIZER
	return item != null and item.kind == expected_kind and item.consumable and _player.inventory.quantity(item.id) > 0 and (action != "plant" or item.crop != null)

func _equipment_valid() -> bool:
	if _tool_at(work_cell) != active_tool:
		return false
	if _player.inventory != null and _player.inventory.selected_id() != _active_item_id:
		return false
	return active_action not in ["fertilize", "plant"] or _has_consumable(active_action)

func action_hint() -> String:
	if _player.interaction_blocked:
		return "Tab / I로 가방을 닫은 뒤 작업하세요."
	if _player.is_moving:
		return "이동을 멈추면 작업할 농지가 표시됩니다."
	if selected_cell == NO_CELL:
		if tool != null and not tool.supported_actions.has("till"):
			return "작업 가능한 칸을 향하세요 · 파종·물·비료는 먼저 경작하세요."
		return "인접한 농지를 향하거나 작업할 칸을 클릭하세요."
	var label: String = "수확" if _action_at(selected_cell) == "harvest" else tool.tool_name
	return "Space %s · 대상 (%d, %d) · %.1f초" % [label, selected_cell.x, selected_cell.y, _tool_at(selected_cell).work_duration]

func cancel() -> bool:
	if not is_working():
		return false
	state = State.CANCELLED
	active_tool = null
	_elapsed = 0.0
	message = "작업 취소 · 진행률 초기화"
	_player.refresh_visual()
	return true

func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if is_working():
		for action in ["move_left", "move_right", "move_up", "move_down"]:
			if event.is_action_pressed(action) and not _player.interaction_blocked:
				cancel()
				return
	if event.is_action_pressed("cancel_work") and is_working():
		cancel()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("use_tool"):
		try_start()
		get_viewport().set_input_as_handled()
