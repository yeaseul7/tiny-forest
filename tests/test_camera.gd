extends SceneTree

var failures := 0

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	var camera: Camera2D = scene.get_node("Farm/Camera2D")
	var initial_zoom := camera.zoom
	var wheel := InputEventMouseButton.new()
	wheel.pressed = true
	for button in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		wheel.button_index = button
		root.push_input(wheel, true)
		scene._frame_bed(1.0)
		check(camera.zoom == initial_zoom, "휠을 굴려도 화면 배율이 유지된다")
	var player = scene.get_node("Farm/Player")
	var home_position: Vector2 = player.position
	var camera_home := camera.position
	for distance_in_tiles in [5, 12, 19]:
		player.position = home_position + Vector2.RIGHT * distance_in_tiles * scene.grid.tile_size
		scene._frame_bed(1.0)
		check(camera.zoom == initial_zoom, "농장에서 탐험 지역까지 배율이 유지된다")
	check(camera.position.distance_to(player.position) < 1.0, "멀리 이동하면 카메라 중심이 캐릭터를 따라간다")
	var world := Rect2(Vector2.ZERO, Vector2(scene.grid.size) * scene.grid.tile_size)
	var half_view: Vector2 = scene.get_viewport_rect().size / (2.0 * camera.zoom)
	for corner in [Vector2i.ZERO, Vector2i(scene.grid.size.x - 1, 0), scene.grid.size - Vector2i.ONE, Vector2i(0, scene.grid.size.y - 1)]:
		player.position = scene.grid.cell_center(corner)
		scene._frame_bed(10.0)
		var visible_world := Rect2(camera.position - half_view, 2.0 * half_view)
		check(world.grow(0.01).encloses(visible_world) and visible_world.has_point(player.position), "모서리에서 플레이어를 포함하고 월드 밖은 비추지 않는다")
	player.position = home_position
	scene._frame_bed(10.0)
	check(camera.position.is_equal_approx(camera_home) and camera.zoom == initial_zoom, "귀환하면 같은 배율로 농장 구도가 복원된다")
	print("카메라 검증 실패 %d개" % failures)
	quit(1 if failures else 0)
