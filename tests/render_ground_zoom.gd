extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	var player = scene.get_node("Farm/Player")
	var camera: Camera2D = scene.get_node("Farm/Camera2D")
	player.set_physics_process(false)
	player.get_node("Visual").pause()
	# 같은 위치·작물 상태에서 실제 휠 조작으로 카메라 배율만 바꾼다.
	var start: Vector2i = scene.grid.bed_rect.position
	for x in range(3):
		var cell := start + Vector2i(x, 0)
		scene.grid.till(cell)
		scene.grid.water(cell)
		scene.grid.plant(cell, "lettuce_seed")
	await process_frame
	var base_zoom := camera.zoom.x
	var wheel := InputEventMouseButton.new()
	wheel.pressed = true
	for mode in ["default", "near", "far"]:
		var multiplier := 1.0
		if mode != "default":
			wheel.button_index = MOUSE_BUTTON_WHEEL_UP if mode == "near" else MOUSE_BUTTON_WHEEL_DOWN
			multiplier = 1.5 if mode == "near" else 0.5
			for step in range(12):
				scene._unhandled_input(wheel)
			for frame in range(150):
				scene._frame_bed(1.0 / 60.0)
		await process_frame
		await RenderingServer.frame_post_draw
		if not is_equal_approx(camera.zoom.x, base_zoom * multiplier):
			push_error("카메라 배율이 검수 목표와 다릅니다: " + mode)
			quit(1)
			return
		var path := ProjectSettings.globalize_path("res://assets/previews/ground_zoom_%s.png" % mode)
		if root.get_texture().get_image().save_png(path) != OK:
			quit(1)
			return
		print("지면 검수 촬영: %s, 기본 배율 대비 %.1f배" % [mode, multiplier])
	scene.free()
	quit(0)
