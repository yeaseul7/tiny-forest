extends Node

enum State { IDLE, WORKING, COMPLETED, CANCELLED }

var state: State = State.IDLE
var message: String = "농지 위에서 Space로 경작하세요."
var work_cell := Vector2i(-1, -1)
var tool: Resource
var active_tool: Resource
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
	_grid = grid
	tool = equipment
	active_tool = null
	state = State.IDLE
	_elapsed = 0.0
	work_cell = Vector2i(-1, -1)
	message = "농지 위에서 Space로 경작하세요."

func is_working() -> bool:
	return state == State.WORKING

func set_tool(equipment: Resource) -> void:
	if tool != equipment:
		cancel()
	tool = equipment
	message = "농지 위에서 Space로 경작하세요." if equipment != null else "이 아이템으로는 경작할 수 없습니다."

func try_start() -> bool:
	if is_working() or _player == null:
		return false
	if _player.inventory_open:
		message = "가방을 닫은 뒤 작업하세요."
		return false
	if tool == null:
		message = "이 아이템으로는 경작할 수 없습니다."
		return false
	if not tool.supported_actions.has("till"):
		message = "이 도구는 경작을 지원하지 않습니다."
		return false
	assert(tool.work_range == Vector2i.ONE)
	if _player.is_moving:
		message = "이동을 멈춘 뒤 작업하세요."
		return false
	var cell: Vector2i = _player.occupied_cell()
	if not _grid.is_farmland(cell):
		message = "이곳은 농지가 아닙니다."
		return false
	if not _grid.can_till(cell):
		message = "이미 경작된 칸입니다."
		return false
	work_cell = cell
	active_tool = tool
	_duration = active_tool.work_duration
	work_animation = active_tool.animation_prefix
	assert(_duration > 0.0)
	_elapsed = 0.0
	state = State.WORKING
	message = "%s 작업 중" % tool.tool_name
	_player.refresh_visual()
	return true

func advance(delta: float) -> void:
	if not is_working():
		return
	if _player.is_moving or _player.occupied_cell() != work_cell or not _grid.can_till(work_cell):
		cancel()
		return
	_elapsed = minf(_elapsed + maxf(delta, 0.0), _duration)
	if _elapsed < _duration:
		return
	# 비동기 콜백 없이 현재 작업에 대해서만 한 번 커밋한다.
	if _grid.till(work_cell):
		state = State.COMPLETED
		message = "경작 완료"
		_player.refresh_visual()
	else:
		cancel()

func cancel() -> bool:
	if not is_working():
		return false
	state = State.CANCELLED
	active_tool = null
	_elapsed = 0.0
	message = "경작 취소 · 진행률 초기화"
	_player.refresh_visual()
	return true

func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if event.is_action_pressed("cancel_work") and is_working():
		cancel()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("use_tool"):
		try_start()
		get_viewport().set_input_as_handled()
