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
	var before := camera.zoom.x
	var wheel := InputEventMouseButton.new()
	wheel.pressed = true
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	scene._unhandled_input(wheel)
	check(is_equal_approx(camera.zoom.x, before), "입력 순간 카메라 배율이 튀지 않아야 한다")
	scene._frame_bed(1.0 / 60.0)
	check(camera.zoom.x > before and camera.zoom.x < before * 1.15, "확대 목표까지 부드럽게 보간해야 한다")
	for i in range(120):
		scene._frame_bed(1.0 / 60.0)
	check(is_equal_approx(camera.zoom.x, before * 1.15), "확대 목표에 도달해야 한다")
	var enlarged := camera.zoom.x
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	scene._unhandled_input(wheel)
	scene._frame_bed(1.0 / 60.0)
	check(camera.zoom.x < enlarged and camera.zoom.x > before, "축소도 부드럽게 보간해야 한다")
	for i in range(100):
		scene._unhandled_input(wheel)
	check(is_equal_approx(scene._zoom_multiplier, 0.5), "최소 배율을 제한해야 한다")
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	for i in range(100):
		scene._unhandled_input(wheel)
	check(is_equal_approx(scene._zoom_multiplier, 1.5), "최대 배율을 제한해야 한다")
	print("카메라 검증: 6개, 실패: %d" % failures)
	quit(1 if failures else 0)
