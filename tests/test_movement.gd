extends SceneTree

const FarmGrid = preload("res://features/farm/farm_grid.gd")
const MainScene = preload("res://game/main.tscn")
var failures: int = 0
var checks: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)

func release_input() -> void:
	for action in ["move_left", "move_right", "move_up", "move_down"]:
		Input.action_release(action)

func run() -> void:
	var scene = MainScene.instantiate()
	root.add_child(scene)
	scene.set_process(false)
	var player = scene.get_node("Farm/Player")
	player.set_physics_process(false)
	var grid = scene.grid
	check(grid.size == Vector2i(64, 64), "기본 월드 크기")
	check(player.current_cell == grid.bed_rect.get_center(), "Spawn at farm center")
	check(is_equal_approx(player.tiles_per_second, 3.0), "기본 이동 속도는 초당 3칸이다")
	check(player.displayed_foot == player.position, "이동 좌표와 화면의 발 위치가 일치한다")
	# 아래 이동 보간 검증은 초당 5칸의 고정 fixture를 사용한다.
	player.configure(grid, 5.0, player.current_cell)
	for y in range(grid.size.y):
		for x in range(grid.size.x):
			var cell := Vector2i(x, y)
			check(grid.cell_at(grid.cell_center(cell)) == cell, "Cell center round trip")
	check(not grid.contains(Vector2i(-1, 0)), "Negative x boundary")
	check(not grid.contains(Vector2i(0, -1)), "Negative y boundary")
	check(not grid.contains(Vector2i(grid.size.x, 0)), "Positive x boundary")
	check(not grid.contains(Vector2i(0, grid.size.y)), "Positive y boundary")
	check(grid.cell_at(Vector2(-0.1, -0.1)) == Vector2i(-1, -1), "Negative coordinates use floor")

	Input.action_press("move_right")
	player._physics_process(0.05)
	check(player.position.is_equal_approx(grid.cell_center(grid.bed_rect.get_center()) + Vector2(grid.tile_size * 0.25, 0)), "Smooth movement before tile center")
	check(player.current_cell == grid.bed_rect.get_center() and player.is_moving, "Committed tile stays until arrival")
	Input.action_release("move_right")
	player._physics_process(0.15)
	var stop: Vector2 = grid.cell_center(grid.bed_rect.get_center()) + Vector2.RIGHT * grid.tile_size * 0.25
	check(player.position == stop and not player.is_moving, "키를 놓은 정확한 위치에 선다")
	player._physics_process(1.0)
	check(player.position == stop, "정지 중 칸 중앙으로 끌리지 않는다")

	for entry in [["move_left", Vector2i.LEFT], ["move_right", Vector2i.RIGHT], ["move_up", Vector2i.UP], ["move_down", Vector2i.DOWN]]:
		var start: Vector2i = player.current_cell
		Input.action_press(entry[0])
		player._physics_process(0.2)
		release_input()
		check(player.current_cell == start + entry[1], "Four directional single tile movement")

	# 대각선 속도는 줄기 충돌이 없는 빈 초지에서 측정한다.
	player.configure(grid, 5.0, (grid.home.position + Vector2i(5, 4)))
	check(player.displayed_foot == player.position, "밭을 벗어나면 표시 발 위치가 이동 중심으로 돌아온다")
	Input.action_press("move_right")
	Input.action_press("move_up")
	check(player.input_direction() == Vector2i(1, -1), "두 축의 입력을 함께 받는다")
	player._physics_process(0.6)
	var diagonal_end: Vector2 = grid.cell_center((grid.home.position + Vector2i(5, 4))) + Vector2(1, -1).normalized() * 3.0 * grid.tile_size
	check(player.position.is_equal_approx(diagonal_end), "대각선과 직선의 초당 이동 거리가 같다")
	Input.action_release("move_right")
	player._physics_process(0.2)
	check(player.position.is_equal_approx(diagonal_end + Vector2.UP * grid.tile_size), "격자 중앙을 기다리지 않고 방향을 바꾼다")
	Input.action_press("move_down")
	check(player.input_direction() == Vector2i.ZERO, "Opposite keys cancel")
	release_input()

	for entry in [[Vector2i.ZERO, "move_left"], [Vector2i.ZERO, "move_up"], [grid.size - Vector2i.ONE, "move_right"], [grid.size - Vector2i.ONE, "move_down"]]:
		player.configure(grid, 5.0, entry[0])
		Input.action_press(entry[1])
		player._physics_process(2.0)
		release_input()
		check(player.current_cell == entry[0] and not player.is_moving, "Blocked at farm edge")
		check(player.position == grid.cell_center(entry[0]), "Boundary keeps exact position")

	player.configure(grid, 5.0, Vector2i.ZERO)
	Input.action_press("move_right")
	for frame in range(60):
		player._physics_process(1.0 / 60.0)
		check(player.occupied_cell() == grid.cell_at(player.position), "Physical tile matches current position")
	check(player.current_cell == Vector2i(5, 0), "60 FPS movement speed")
	release_input()

	# 설정값을 그대로 재입력하지 않고 실제 키 상수로 방향과 좌표를 검증한다.
	for entry in [[KEY_LEFT, "move_left", Vector2i.LEFT], [KEY_RIGHT, "move_right", Vector2i.RIGHT],
		[KEY_UP, "move_up", Vector2i.UP], [KEY_DOWN, "move_down", Vector2i.DOWN]]:
		player.configure(grid, 5.0, grid.bed_rect.get_center())
		var event := InputEventKey.new()
		event.physical_keycode = entry[0]
		event.pressed = true
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		check(Input.is_action_pressed(entry[1]), "실제 방향키가 올바른 이동 액션을 켠다")
		check(player.input_direction() == entry[2], "실제 방향키의 이동 방향이 일치한다")
		player._physics_process(0.05)
		check(player.position.is_equal_approx(grid.cell_center(grid.bed_rect.get_center()) + Vector2(entry[2]) * grid.tile_size * 0.25), "방향키 입력으로 해당 방향으로 이동을 시작한다")
		event = event.duplicate()
		event.pressed = false
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		player._physics_process(0.15)
		check(player.current_cell == grid.bed_rect.get_center() and not player.is_moving, "방향키를 놓으면 칸 안에서도 멈춘다")
		check(player.input_direction() == Vector2i.ZERO, "방향키를 놓으면 이동 입력이 해제된다")
	var page_up := InputEventKey.new()
	page_up.physical_keycode = KEY_PAGEUP
	page_up.pressed = true
	Input.parse_input_event(page_up)
	Input.flush_buffered_events()
	check(player.input_direction() == Vector2i.ZERO, "Page Up은 캐릭터를 이동시키지 않는다")
	page_up = page_up.duplicate()
	page_up.pressed = false
	Input.parse_input_event(page_up)
	Input.flush_buffered_events()

	for action in ["move_left", "move_right", "move_up", "move_down"]:
		var bindings := InputMap.action_get_events(action)
		check(bindings.size() == 2, "Each direction binds letter and arrow key")
		for binding in bindings:
			var event := InputEventKey.new()
			event.physical_keycode = binding.physical_keycode
			event.pressed = true
			Input.parse_input_event(event)
			Input.flush_buffered_events()
			check(Input.is_action_pressed(action), "Physical key activates direction")
			event = event.duplicate()
			event.pressed = false
			Input.parse_input_event(event)
			Input.flush_buffered_events()
			check(not Input.is_action_pressed(action), "Physical key release")

	# 안쪽·바깥쪽 양방향, 긴 프레임, 출입구와 모서리에서 울타리를 검증한다.
	check(preload("res://tests/work_fixture.gd").restore_fenced_bed(grid, scene.inventory.catalog), "울타리가 설치된 밭에서 이동 검증")
	for edge in [[(grid.home.position + Vector2i(9, 5)), Vector2i.UP], [(grid.home.position + Vector2i(9, 6)), Vector2i.LEFT],
		[(grid.home.position + Vector2i(11, 6)), Vector2i.RIGHT], [(grid.home.position + Vector2i(9, 8)), Vector2i.DOWN],
		[(grid.home.position + Vector2i(11, 8)), Vector2i.DOWN]]:
		for reverse in [false, true]:
			var direction: Vector2i = -edge[1] if reverse else edge[1]
			var start: Vector2i = edge[0] + edge[1] if reverse else edge[0]
			player.configure(grid, 5.0, start)
			var action: String = {Vector2i.UP: "move_up", Vector2i.DOWN: "move_down", Vector2i.LEFT: "move_left", Vector2i.RIGHT: "move_right"}[direction]
			Input.action_press(action)
			player._physics_process(3.0)
			release_input()
			check(not grid.can_move(start, start + direction), "울타리 선분을 양방향으로 통과할 수 없다")
			check(player.position.distance_to(grid.cell_center(start)) < grid.tile_size, "긴 프레임에도 울타리를 통과하지 않는다")
			check(player.facing == direction and not grid.crosses_fence(grid.cell_center(start), player.position), "울타리의 같은 쪽에서 멈춘다")
	for reverse in [false, true]:
		var start: Vector2i = (grid.home.position + Vector2i(10, 9)) if reverse else (grid.home.position + Vector2i(10, 8))
		var action := "move_up" if reverse else "move_down"
		var destination: Vector2i = (grid.home.position + Vector2i(10, 8)) if reverse else (grid.home.position + Vector2i(10, 9))
		player.configure(grid, 5.0, start)
		Input.action_press(action)
		player._physics_process(0.2)
		release_input()
		check(player.current_cell == destination, "남쪽 중앙 출입구로 양방향 출입한다")
	player.configure(grid, 5.0, grid.bed_rect.get_center())
	Input.action_press("move_right")
	player._physics_process(5.0)
	release_input()
	check(player.position.x < grid.fence_rect().end.x, "여러 칸 이동 잔여 시간으로도 울타리를 건너뛰지 않는다")
	for tile_size in [16, 24, 64]:
		var scaled = FarmGrid.new(Vector2i(20, 12), tile_size)
		check(scaled.can_move(Vector2i(9, 6), Vector2i(8, 6)), "빈 밭의 서쪽은 열린다")
		check(preload("res://tests/work_fixture.gd").restore_fenced_bed(scaled, scene.inventory.catalog), "다른 타일 크기에서도 저장된 울타리 복원")
		check(not scaled.can_move(Vector2i(9, 6), Vector2i(8, 6)), "타일 크기를 바꿔도 서쪽 울타리가 막힌다")
		check(scaled.can_move(Vector2i(10, 8), Vector2i(10, 9)), "타일 크기를 바꿔도 출입구가 열린다")

	scene.free()
	var resized = MainScene.instantiate()
	resized.settings = load("res://config/default_settings.tres").duplicate()
	resized.settings.farm_width = 3
	resized.settings.farm_height = 2
	resized.settings.tile_size = 24
	resized.settings.tiles_per_second = 2.0
	root.add_child(resized)
	resized.set_process(false)
	var other = resized.get_node("Farm/Player")
	other.set_physics_process(false)
	check(resized.grid.size == Vector2i(3, 2), "Custom dimensions reach main scene")
	check(other.position == Vector2(36, 36), "Custom tile size and spawn")
	Input.action_press("move_left")
	other._physics_process(0.5)
	release_input()
	check(other.current_cell == Vector2i(0, 1), "Custom movement speed")
	resized.free()
	print("Movement checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)
