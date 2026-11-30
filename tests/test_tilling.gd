extends SceneTree

const MainScene = preload("res://game/main.tscn")
const Tilling = preload("res://features/tools/tilling.gd")
const FarmGrid = preload("res://features/farm/farm_grid.gd")
var checks := 0
var failures := 0
var updates: Array[Vector2i] = []

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func key_event(code: Key, pressed: bool, echo: bool = false) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	event.echo = echo
	return event

func run() -> void:
	var scene = MainScene.instantiate()
	root.add_child(scene)
	# 호미 회귀 테스트의 보유 fixture다. 실제 초기 인벤토리에는 호미가 없다.
	scene.inventory.add_item("hoe")
	scene.inventory.assign_slot(0, "hoe")
	var player = scene.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var visual: AnimatedSprite2D = player.get_node("Visual")
	var grid = scene.grid
	player.set_physics_process(false)
	grid.tile_updated.connect(func(cell: Vector2i): updates.append(cell))
	var start: Vector2i = player.current_cell
	check(work.state == Tilling.State.IDLE and work.progress == 0.0, "Initial idle and zero progress")
	check(work.tool.tool_name == "호미" and work.tool.work_duration == 1.5, "Default hoe and duration")
	check(grid.bed_rect.size == Vector2i(3, 3), "Preserve 3 by 3 bed")
	for y in range(grid.bed_rect.position.y, grid.bed_rect.end.y):
		for x in range(grid.bed_rect.position.x, grid.bed_rect.end.x):
			check(grid.can_till(Vector2i(x, y)), "Every initial farmland cell is ordinary soil")
	check(InputMap.event_is_action(key_event(KEY_SPACE, true), "use_tool"), "Space mapping")
	check(InputMap.event_is_action(key_event(KEY_ESCAPE, true), "cancel_work"), "Escape mapping")

	# 한 번의 실제 입력으로 시작하며 키를 누르고 있을 필요가 없다.
	Input.parse_input_event(key_event(KEY_SPACE, true))
	Input.flush_buffered_events()
	await process_frame
	Input.parse_input_event(key_event(KEY_SPACE, false))
	Input.flush_buffered_events()
	check(work.state == Tilling.State.WORKING, "One Space press starts work")
	check(work.work_cell == start, "Only occupied cell is targeted")
	check(visual.animation == &"hoe_down" and visual.is_playing(), "Hoe animation starts")
	var previous_frame := visual.frame
	await create_timer(0.16).timeout
	check(visual.frame != previous_frame, "Engine advances hoe animation")
	Input.action_press("move_right")
	player._physics_process(0.6)
	check(player.position == grid.cell_center(start) and not player.is_moving, "Movement is locked during work")
	check(is_equal_approx(work.progress, 0.4), "Progress follows work duration")
	check(grid.surface_at(start) == FarmGrid.Surface.SOIL and updates.is_empty(), "Partial work does not change soil")
	for press in range(30):
		check(not work.try_start(), "Duplicate work cannot start")
	work._unhandled_input(key_event(KEY_SPACE, true, true))
	check(is_equal_approx(work.progress, 0.4), "Duplicate and echo input cannot reset progress")
	player._physics_process(0.899)
	check(work.is_working() and grid.can_till(start), "No commit before 1.5 seconds")
	player._physics_process(0.0011)
	check(work.state == Tilling.State.COMPLETED and work.progress == 1.0, "Completion state at duration")
	check(grid.surface_at(start) == FarmGrid.Surface.TILLED, "Complete work commits soil state")
	check(updates == [start], "Exactly one tile update")
	check(player.current_cell == start and visual.animation == &"idle_down", "No same-tick movement after completion")
	check(not work.try_start(), "Already tilled cell rejects duplicate work")
	work.advance(100.0)
	check(updates.size() == 1, "Completed operation cannot commit again")
	player._physics_process(0.2)
	Input.action_release("move_right")
	check(player.current_cell == start + Vector2i.RIGHT, "Movement resumes after completion")

	# 작업 중간 취소 후 시간이 지나도 이전 작업은 완료되지 않는다.
	var cancelled_cell: Vector2i = player.current_cell
	check(work.try_start(), "Start second cell")
	player._physics_process(0.75)
	check(is_equal_approx(work.progress, 0.5), "Halfway progress")
	Input.parse_input_event(key_event(KEY_ESCAPE, true))
	Input.flush_buffered_events()
	await process_frame
	Input.parse_input_event(key_event(KEY_ESCAPE, false))
	Input.flush_buffered_events()
	check(work.state == Tilling.State.CANCELLED and work.progress == 0.0, "Escape cancels and resets progress")
	check(grid.can_till(cancelled_cell) and updates.size() == 1, "Cancel leaves soil unchanged")
	check(visual.animation == &"idle_right", "Cancellation stops hoe animation")
	work.advance(100.0)
	await create_timer(0.05).timeout
	check(grid.can_till(cancelled_cell) and updates.size() == 1, "No late completion after cancellation")
	check(not work.cancel(), "Repeated cancellation is harmless")
	Input.action_press("move_up")
	player._physics_process(0.2)
	Input.action_release("move_up")
	check(player.current_cell == cancelled_cell + Vector2i.UP, "Cancel releases movement lock")
	var restarted_cell: Vector2i = player.current_cell
	check(work.try_start() and work.progress == 0.0, "New cell starts from zero")
	player._physics_process(1.5)
	check(grid.surface_at(restarted_cell) == FarmGrid.Surface.TILLED and grid.can_till(cancelled_cell), "Restart commits only new cell")
	check(updates == [start, restarted_cell], "Cancelled target never emits update")

	# 이동 중·잔디·농지 밖 흙·맵 밖은 작업할 수 없다.
	player.configure(grid, 5.0, Vector2i(10, 5))
	Input.action_press("move_left")
	player._physics_process(0.05)
	Input.action_release("move_left")
	check(not work.try_start(), "Cannot start between tile centers")
	player._physics_process(0.15)
	check(player.current_cell == Vector2i(9, 5), "Movement still finishes on tile center")
	for cell in [Vector2i.ZERO, Vector2i(4, 4)]:
		player.configure(grid, 5.0, cell)
		check(not work.try_start() and work.state == Tilling.State.IDLE, "Reject non-farmland")
		work.advance(100.0)
		check(not grid.can_till(cell) and updates.size() == 2, "Invalid target cannot alter model")
	check(not grid.till(Vector2i(-1, -1)), "Model rejects out of bounds commit")
	check(not grid.till(Vector2i(4, 4)), "Model rejects ordinary dirt outside farm")
	check(not grid.till(start), "Model rejects already tilled commit")

	# 취소 직후 같은 칸 재시작·장비별 시간·외부 위치 변경도 검증한다.
	var equipment = work.tool.duplicate()
	equipment.work_duration = 0.4
	player.configure(grid, 5.0, Vector2i(9, 5), equipment)
	check(work.try_start(), "Equipment duration is configurable")
	player._physics_process(0.2)
	check(is_equal_approx(work.progress, 0.5), "Configured duration controls progress")
	check(work.cancel() and work.try_start(), "Same cell can restart after cancellation")
	check(work.progress == 0.0, "Restart does not preserve cancelled progress")
	equipment.work_duration = 5.0
	player._physics_process(0.4)
	check(work.state == Tilling.State.COMPLETED, "Duration is captured when operation starts")
	player.configure(grid, 5.0, Vector2i(9, 6))
	check(work.try_start(), "Start before forced displacement")
	player.position = grid.cell_center(Vector2i(9, 7))
	player._physics_process(2.0)
	check(work.state == Tilling.State.CANCELLED and grid.can_till(Vector2i(9, 6)), "Displacement cancels original target")
	for entry in [[Vector2i.LEFT, "left"], [Vector2i.RIGHT, "right"], [Vector2i.UP, "up"], [Vector2i.DOWN, "down"]]:
		player.configure(grid, 5.0, Vector2i(9, 6))
		player.facing = entry[0]
		check(work.try_start(), "Start in every direction")
		check(visual.animation == StringName("hoe_" + entry[1]), "Directional hoe animation")
		check(visual.sprite_frames.get_frame_count(visual.animation) == 6, "Six hoe frames")
		work.cancel()
		check(visual.animation == StringName("idle_" + entry[1]), "Cancel preserves facing")

	scene.free()
	print("Tilling checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)
