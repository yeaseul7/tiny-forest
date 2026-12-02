extends SceneTree

var failures := 0

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func check_centered(player: Node2D, tile_size: int, message: String) -> void:
	var torso := Vector2.UP * tile_size * 0.5
	var screen_position := player.get_global_transform_with_canvas() * torso
	check(screen_position.distance_to(player.get_viewport_rect().get_center()) < 1.0, message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	var camera: Camera2D = scene.get_node("Farm/Camera2D")
	var rim: ColorRect = scene.get_node("HUD/ViewportRim")
	check(rim.mouse_filter == Control.MOUSE_FILTER_IGNORE, "화면 음영이 농지 선택과 UI 클릭을 통과시킨다")
	check(rim.z_index < scene.get_node("HUD/Inventory").z_index, "퀵슬롯과 가방이 화면 음영 위에 표시된다")
	var initial_zoom := camera.zoom
	var wheel := InputEventMouseButton.new()
	wheel.pressed = true
	for button in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		wheel.button_index = button
		root.push_input(wheel, true)
		scene._process(1.0 / 60.0)
		check(camera.zoom == initial_zoom, "휠을 굴려도 화면 배율이 유지된다")
	var player = scene.get_node("Farm/Player")
	var home_position: Vector2 = player.position
	var camera_home := camera.position
	check_centered(player, scene.grid.tile_size, "시작 위치에서 주인공의 몸통이 화면 중앙에 표시된다")
	Input.action_press("move_down")
	for step in range(8):
		player._physics_process(1.0 / 60.0)
		scene._process(1.0 / 60.0)
		check_centered(player, scene.grid.tile_size, "밭에서 걷는 매 프레임에 즉시 따라간다")
	Input.action_release("move_down")
	check(player.position.y > home_position.y, "실제 이동 입력으로 카메라 추적을 검증한다")
	for target: Vector2 in [scene.grid.shop_door, home_position + Vector2.RIGHT * 12 * scene.grid.tile_size]:
		player.position = target
		scene._process(1.0 / 60.0)
		check_centered(player, scene.grid.tile_size, "상점 앞과 탐험 지역에서도 같은 기준으로 추적한다")
		check(camera.zoom == initial_zoom, "농장에서 탐험 지역까지 배율이 유지된다")
	var world := Rect2(Vector2.ZERO, Vector2(scene.grid.size) * scene.grid.tile_size)
	var half_view: Vector2 = scene.get_viewport_rect().size / (2.0 * camera.zoom)
	for corner in [Vector2i.ZERO, Vector2i(scene.grid.size.x - 1, 0), scene.grid.size - Vector2i.ONE, Vector2i(0, scene.grid.size.y - 1)]:
		player.position = scene.grid.cell_center(corner)
		scene._process(1.0 / 60.0)
		var rim_rect := rim.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, rim.size)
		check(rim_rect.is_equal_approx(scene.get_viewport_rect()), "카메라가 월드 모서리에 있어도 음영은 화면에 고정된다")
		var visible_world := Rect2(camera.position - half_view, 2.0 * half_view)
		check(world.grow(0.01).encloses(visible_world) and visible_world.has_point(player.position), "모서리에서 플레이어를 포함하고 월드 밖은 비추지 않는다")
	player.position = home_position
	scene._process(1.0 / 60.0)
	check(camera.position.is_equal_approx(camera_home) and camera.zoom == initial_zoom, "귀환하면 같은 배율로 농장 구도가 복원된다")
	print("카메라 검증 실패 %d개" % failures)
	quit(1 if failures else 0)
