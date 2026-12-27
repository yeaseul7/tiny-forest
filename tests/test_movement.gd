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

func tap_key(code: Key, echo := false) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		event.echo = pressed and echo
		root.push_input(event, true)

func check_exhausted_walk(player: Node2D) -> void:
	var origin := player.position
	var visual: AnimatedSprite2D = player.get_node("Visual")
	var step: float = player.tiles_per_second * player.grid.tile_size * 0.1
	Input.action_press("move_right")
	player.stamina.restore(0.0)
	player._physics_process(0.1)
	check(player.position.is_equal_approx(origin + Vector2.RIGHT * step * 0.6), "기력 0에서는 평소 이동 거리의 60%만 걷는다")
	check(is_equal_approx(visual.speed_scale, player.tiles_per_second * 0.6 / 5.0), "지친 걸음에 걷기 애니메이션을 맞춘다")
	player.position = origin
	player.stamina.restore(0.75)
	Input.action_press("move_down")
	player._physics_process(0.1)
	check(player.position.is_equal_approx(origin + Vector2.ONE.normalized() * step * 0.6), "표시 기력이 0이면 대각선도 같은 비율로 감속한다")
	player.position = origin
	Input.action_release("move_down")
	player.stamina.restore(0.0)
	player.stamina.rest(1.0 / 3.0, player.stamina.Rest.GROUND)
	player._physics_process(0.1)
	check(player.position.is_equal_approx(origin + Vector2.RIGHT * step) and is_equal_approx(visual.speed_scale, player.tiles_per_second / 5.0), "기력 1을 회복하면 이동과 걷기가 정상 속도로 돌아온다")
	release_input()
	player.stamina.restore()
	player.position = origin
	player._physics_process(0.0)

func check_yard_bench() -> void:
	var game := MainScene.instantiate()
	root.add_child(game)
	var player = game.get_node("Farm/Player")
	var visual = player.get_node("Visual")
	var bench: Vector2i = game.grid.yard_props.find_key("bench")
	var approach: Vector2 = game.grid.cell_center(bench + Vector2i.DOWN)
	player.position = approach
	player.facing = Vector2i.LEFT
	check(not player.can_sit_on_bench(), "등진 벤치는 착석 대상에서 제외")
	player.facing = Vector2i.UP
	game.inventory.select_slot(4) # 목조 제작대
	tap_key(KEY_SPACE)
	check(not player.is_seated, "설치 중에는 Space로 벤치에 앉지 않음")
	game.inventory.select_slot(3)
	player.position = game.grid.cell_center(bench + Vector2i.DOWN * 2)
	tap_key(KEY_SPACE)
	check(not player.is_seated, "멀리서 Space를 눌러도 착석하지 않음")
	player.position = approach
	tap_key(KEY_SPACE)
	check(player.is_seated and visual.animation == &"sit_down" and player.occupied_cell() == bench and not player.get_node("HeldItem").visible, "물뿌리개를 든 농부가 도구를 내려놓고 벤치에 착석")
	player.stamina.spend(10)
	game._process(1.0)
	check(player.stamina.current == 94, "벤치에 앉으면 초당 기력 4 회복")
	check(player.standing_position == approach and player.residents.blocking_feet(game.get_node("Farm/Headman")).has(approach), "앉은 동안 저장·하차 위치에 주민이 서지 않음")
	tap_key(KEY_SPACE, true)
	tap_key(KEY_I)
	tap_key(KEY_SPACE)
	tap_key(KEY_LEFT)
	check(player.is_seated and player.inventory_open, "키 반복과 가방 안 입력은 착석 상태 유지")
	tap_key(KEY_ESCAPE)
	tap_key(KEY_SPACE)
	check(not player.is_seated and player.position == approach and player.facing == Vector2i.UP and visual.animation == &"idle_up", "Space로 일어나 원래 자리에서 벤치를 바라봄")
	tap_key(KEY_SPACE)
	Input.action_press("move_right")
	player._physics_process(1.0 / 60.0)
	release_input()
	check(not player.is_seated and player.position.x > approach.x and player.occupied_cell() != bench and visual.animation == &"walk_right", "이동 키로 일어나 곧바로 안전한 자리에서 걷기")
	game.free()

func check_resident_walk() -> void:
	var game := MainScene.instantiate()
	root.add_child(game)
	var player = game.get_node("Farm/Player")
	var residents = game.get_node("StructurePlacement/Residents")
	var grid = game.grid
	var center: Vector2 = grid.cell_center(grid.bed_rect.get_center())
	for npc: Node2D in [game.get_node("Farm/Headman"), game.get_node("Farm/FarmView").shopkeeper]:
		player.position = center + Vector2.LEFT * 32
		residents.register(npc, center)
		Input.action_press("move_right")
		player._physics_process(0.7)
		release_input()
		check(player.position.x <= center.x - 10 and player.position.x > center.x - 20, "긴 걸음에서도 주민 앞에 정지 · " + npc.name)
		Input.action_press("move_up")
		Input.action_press("move_right")
		for frame in 35:
			player._physics_process(1.0 / 60.0)
		release_input()
		check(player.position.x > center.x + 12 and player.position.y < center.y - 6, "주민 곁을 대각선으로 우회 · " + npc.name)
		player.position = center + Vector2.LEFT * 16
		residents.set_placing(true)
		residents.set_placing(false)
		check(npc.position == center, "발이 가장자리에서 닿기만 하면 주민은 원래 자리로 복귀")
		residents.set_placing(true)
		player.position = center + Vector2.LEFT * 32
		Input.action_press("move_right")
		player._physics_process(32.0 / (player.tiles_per_second * grid.tile_size))
		release_input()
		check(player.position.is_equal_approx(center), "설치 중 숨은 주민 위치 통행")
		residents.set_placing(false)
		check(npc.visible and npc.position.distance_to(player.position) > 12, "다시 나타나는 주민은 주인공과 겹치지 않음")
		residents.register(npc, center + Vector2.LEFT * 96)
	game.free()

func check_building_walk(tile: int) -> void:
	var grid := FarmGrid.new(Vector2i(64, 64), tile)
	var pixel := tile / 32.0
	var door := grid.headman_door
	var house_pixel := pixel * grid.headman_house_scale
	var side := door + Vector2(-65, -24) * house_pixel
	var hit := grid.walk_to(side, side + Vector2.RIGHT * tile * 4)
	check(hit.x <= door.x - 42 * house_pixel - 5 * pixel, "이장님 댁 옆벽에 장화가 닿으면 긴 걸음도 정지")
	var around := hit
	for frame in ceili(50 * grid.headman_house_scale):
		around = grid.walk_to(around, around + Vector2.ONE * pixel)
	check(around.y > door.y and around.x > hit.x + 8 * pixel, "대각선으로 기단 옆면을 따라 앞 모서리를 돌아간다")
	var back := door + Vector2(0, -60) * house_pixel
	check(grid.walk_to(back, door).y <= door.y - 48 * house_pixel - pixel, "이장님 댁 뒤쪽 외벽 통과 차단")
	check(grid.walk_to(door + Vector2.DOWN * tile, door).is_equal_approx(door) and grid.walk_to(door, door + Vector2.UP * tile).is_equal_approx(door), "현관 문턱에 정확히 도착하고 더 전진하지 않음")
	var overlap := door + Vector2(-42, -24) * house_pixel + Vector2.LEFT * 3 * pixel
	check(grid.walk_to(overlap, overlap + Vector2.RIGHT * tile).is_equal_approx(overlap) and grid.walk_to(overlap, side).is_equal_approx(side), "옛 저장에서 벽에 겹친 장화는 바깥쪽으로 이동")

	var shop_pixel := pixel * grid.shop_scale
	var shop := grid.shop_bounds.position
	var west := shop + Vector2(4, 66) * shop_pixel
	check(grid.walk_to(west, west + Vector2.RIGHT * tile * 3).x <= shop.x + 22 * shop_pixel, "상점 옆벽으로 파고들지 않음")
	for x: int in [14, 89, 115, 134]:
		var front := shop + Vector2(x, 142) * shop_pixel
		var stop := grid.walk_to(front, front + Vector2.UP * tile * 3)
		var edge := 118 if x == 134 else 123
		check(stop.y >= shop.y + edge * shop_pixel, "상점 앞 덤불·진열대·통·화분의 접지점에서 정지")
	var step := shop + Vector2(50, 117) * shop_pixel
	check(grid.walk_to(grid.shop_door + Vector2.DOWN * tile, step).is_equal_approx(step) and grid.at_shop_door(step), "상점 계단을 밟고 거래할 수 있음")

func check_solid_walk(player: Node2D) -> void:
	var grid := FarmGrid.new(Vector2i(20, 12), 32)
	player.configure(grid, 3.0, Vector2i(4, 4))
	var foot := grid.cell_center(Vector2i(4, 4))
	grid.bench_bounds = Rect2(foot + Vector2(0, 1), Vector2(64, 32))
	player.position = foot + Vector2.LEFT * 24
	Input.action_press("move_right")
	for frame in 32:
		player._physics_process(1.0 / 60)
	check(player.position.x <= foot.x - 4, "장화 폭이 제작대 모서리에 닿으면 통과하지 않는다")
	Input.action_press("move_up")
	for frame in 22:
		player._physics_process(1.0 / 60)
	release_input()
	check(player.position.x > foot.x and player.position.y < foot.y - 8, "대각선 입력으로 제작대 바깥을 돌아간다")
	var old_foot := foot + Vector2(-2, 10)
	check(grid.walk_to(old_foot, old_foot + Vector2.RIGHT * 64) == old_foot and grid.walk_to(old_foot, old_foot + Vector2.LEFT * 16) == old_foot + Vector2.LEFT * 16, "이전 위치가 장화 폭만큼 겹치면 제작대 안쪽은 막고 바깥쪽으로 빠져나온다")
	grid.bench_bounds = Rect2()
	grid.register_tree(foot, 0)
	player.position = foot + Vector2(-25, -5)
	Input.action_press("move_right")
	for frame in 45:
		player._physics_process(1.0 / 60)
	release_input()
	check(player.position.x <= foot.x - 12, "가로 이동에서 두 장화가 나무 밑동 바깥에 멈춘다")
	player.position = foot + Vector2(11, -27)
	Input.action_press("move_down")
	player._physics_process(0.8)
	release_input()
	check(player.position.y < foot.y, "긴 프레임에도 밑동 옆면을 관통하지 않는다")
	grid.unload_tree(grid.cell_at(foot))
	check(grid.walk_to(foot + Vector2.LEFT * 20, foot + Vector2.RIGHT * 20) == foot + Vector2.RIGHT * 20, "줄기가 사라지면 원래 자리 통행")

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
	check_exhausted_walk(player)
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
	player.configure(grid, 5.0, (grid.home.position + Vector2i(4, 12)))
	check(player.displayed_foot == player.position, "밭을 벗어나면 표시 발 위치가 이동 중심으로 돌아온다")
	Input.action_press("move_right")
	Input.action_press("move_up")
	check(player.input_direction() == Vector2i(1, -1), "두 축의 입력을 함께 받는다")
	player._physics_process(0.6)
	var diagonal_end: Vector2 = grid.cell_center((grid.home.position + Vector2i(4, 12))) + Vector2(1, -1).normalized() * 3.0 * grid.tile_size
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
		event.physical_keycode = KEY_NONE
		event.keycode = entry[0]
		for pressed in [true, false]:
			event = event.duplicate()
			event.pressed = pressed
			Input.parse_input_event(event)
			Input.flush_buffered_events()
			check(player.input_direction() == (entry[2] if pressed else Vector2i.ZERO), "물리 키 코드가 없는 방향키 입력과 해제")
			player._physics_process(1.0 / 60.0)
	# 한 물리 프레임 사이에 눌렀다 뗀 키도 짧은 이동으로 반영한다.
	for entry in [[KEY_LEFT, Vector2.LEFT], [KEY_D, Vector2.RIGHT], [KEY_W, Vector2.UP], [KEY_DOWN, Vector2.DOWN]]:
		player.configure(grid, 5.0, grid.bed_rect.get_center())
		var start: Vector2 = player.position
		for pressed in [true, false]:
			var event := InputEventKey.new()
			event.physical_keycode = entry[0]
			event.pressed = pressed
			Input.parse_input_event(event)
			Input.flush_buffered_events()
		player._physics_process(1.0 / 60.0)
		var endpoint: Vector2 = start + entry[1] * 5.0 * grid.tile_size / 60.0
		check(player.position.is_equal_approx(endpoint), "짧게 떼는 방향키와 WASD도 한 프레임 이동")
		player._physics_process(1.0 / 60.0)
		check(player.position.is_equal_approx(endpoint) and not player.is_moving, "짧은 입력은 한 번만 적용")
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

	# 상점·이장님 댁 실내는 대화 상태에서 같은 이동 액션을 읽으므로 키 반복으로 끊기지 않아야 한다.
	player.greeting_open = true
	var held := InputEventKey.new()
	held.physical_keycode = KEY_RIGHT
	held.pressed = true
	Input.parse_input_event(held)
	Input.flush_buffered_events()
	player._input(held)
	var repeat := held.duplicate()
	repeat.echo = true
	for i in 3:
		repeat = repeat.duplicate()
		Input.parse_input_event(repeat)
		Input.flush_buffered_events()
		player._input(repeat)
		check(Input.is_action_pressed("move_right"), "실내 탐색 중 누르고 있는 방향키의 반복 입력은 이동을 끊지 않는다")
	player.finish_dialogue()
	repeat = repeat.duplicate()
	Input.parse_input_event(repeat)
	Input.flush_buffered_events()
	player._input(repeat)
	check(not Input.is_action_pressed("move_right") and player.input_direction() == Vector2i.ZERO, "대화 중부터 누른 키는 대화가 끝난 뒤 다시 눌러야 필드에서 움직인다")
	held = held.duplicate()
	held.pressed = false
	Input.parse_input_event(held)
	Input.flush_buffered_events()
	player._input(held)
	release_input()

	for action in ["move_left", "move_right", "move_up", "move_down"]:
		var bindings := InputMap.action_get_events(action)
		check(bindings.size() == 3 and bindings[1].physical_keycode == bindings[2].keycode, "각 방향은 문자 키와 방향키의 물리·논리 입력을 지원")
		for binding in bindings:
			var event := InputEventKey.new()
			event.physical_keycode = binding.physical_keycode
			event.keycode = binding.keycode
			event.pressed = true
			Input.parse_input_event(event)
			Input.flush_buffered_events()
			check(Input.is_action_pressed(action), "이동 키 누름")
			event = event.duplicate()
			event.pressed = false
			Input.parse_input_event(event)
			Input.flush_buffered_events()
			check(not Input.is_action_pressed(action), "이동 키 해제")

	# 안쪽·바깥쪽 양방향, 긴 프레임, 출입구와 모서리에서 울타리를 검증한다.
	check(preload("res://tests/work_fixture.gd").restore_fenced_bed(grid, scene.inventory.catalog), "울타리가 설치된 밭에서 이동 검증")
	for edge in [[(grid.bed_rect.position + Vector2i(0, 0)), Vector2i.UP], [(grid.bed_rect.position + Vector2i(0, 1)), Vector2i.LEFT],
		[(grid.bed_rect.position + Vector2i(2, 1)), Vector2i.RIGHT], [(grid.bed_rect.position + Vector2i(0, 3)), Vector2i.DOWN],
		[(grid.bed_rect.position + Vector2i(2, 3)), Vector2i.DOWN]]:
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
		var gate: Vector2i = grid.boundary.gate_cell()
		var start := gate if reverse else gate + Vector2i.LEFT
		var destination := gate + Vector2i.LEFT if reverse else gate
		var action := "move_left" if reverse else "move_right"
		player.configure(grid, 5.0, start)
		Input.action_press(action)
		player._physics_process(0.2)
		release_input()
		check(player.current_cell == destination, "세로 중심길에서 밭 동쪽 출입구로 양방향 출입한다")
	player.configure(grid, 5.0, grid.bed_rect.get_center())
	Input.action_press("move_right")
	player._physics_process(5.0)
	release_input()
	check(player.position.x < grid.fence_rect().end.x, "여러 칸 이동 잔여 시간으로도 울타리를 건너뛰지 않는다")
	for tile_size in [16, 24, 64]:
		var scaled = FarmGrid.new(Vector2i(20, 12), tile_size)
		check(scaled.can_move(Vector2i(11, 6), Vector2i(12, 6)), "빈 밭의 동쪽은 열린다")
		check(preload("res://tests/work_fixture.gd").restore_fenced_bed(scaled, scene.inventory.catalog), "다른 타일 크기에서도 저장된 울타리 복원")
		check(not scaled.can_move(Vector2i(11, 6), Vector2i(12, 6)), "타일 크기를 바꿔도 동쪽 울타리가 막힌다")
		check(scaled.can_move(Vector2i(10, 8), Vector2i(10, 9)), "타일 크기를 바꿔도 출입구가 열린다")

	check_solid_walk(player)
	for tile in [16, 32, 64]:
		check_building_walk(tile)
	scene.free()
	check_yard_bench()
	check_resident_walk()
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
	var cabin_path := weakref(resized.get_node("Farm/FarmView")._cabin_path) as WeakRef
	resized.free()
	check(cabin_path.get_ref() == null, "집터 없는 작은 맵의 길도 씬과 함께 해제")
	print("Movement checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)
