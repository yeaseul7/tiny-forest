extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func save_detail(center: Vector2, file_name: String) -> Error:
	var detail := root.get_texture().get_image().get_region(Rect2i(
		Vector2i(center) - Vector2i(64, 64), Vector2i(128, 128)))
	detail.resize(384, 384, Image.INTERPOLATE_NEAREST)
	return detail.save_png(ProjectSettings.globalize_path("res://assets/previews/" + file_name))

func run() -> void:
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	var player = scene.get_node("Farm/Player")
	player.set_physics_process(false)
	var visual: AnimatedSprite2D = player.get_node("Visual")
	visual.pause()
	visual.frame = 0
	await RenderingServer.frame_post_draw
	var output := ProjectSettings.globalize_path("res://assets/previews/game.png")
	var error := root.get_texture().get_image().save_png(output)
	if error != OK:
		push_error("Preview save failed: %s" % error)
	print("Preview: %s" % output)
	var detail_center: Vector2 = player.get_global_transform_with_canvas().origin
	var detail_error := save_detail(detail_center, "bed_detail.png")
	if detail_error != OK:
		push_error("Bed preview save failed: %s" % detail_error)
		error = detail_error
	var work = player.get_node("Tilling")
	work.try_start()
	player._physics_process(work.tool.work_duration * 0.5)
	visual.pause()
	visual.frame = 3
	var dust: AnimatedSprite2D = player.get_node("HoeDust")
	dust.pause()
	dust.frame = 2
	await process_frame
	await RenderingServer.frame_post_draw
	var work_error := root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://assets/previews/hoeing_game.png"))
	if work_error != OK:
		push_error("Work preview save failed: %s" % work_error)
		error = work_error
	var work_detail_error := save_detail(detail_center, "hoeing_detail.png")
	if work_detail_error != OK:
		error = work_detail_error
	work.cancel()
	work.try_start()
	player._physics_process(work.tool.work_duration)
	Input.action_press("move_right")
	player._physics_process(0.2)
	Input.action_release("move_right")
	visual.pause()
	visual.frame = 0
	await process_frame
	await RenderingServer.frame_post_draw
	var completed_error := root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://assets/previews/tilled_game.png"))
	if completed_error != OK:
		push_error("Completed preview save failed: %s" % completed_error)
		error = completed_error
	var completed_detail_error := save_detail(detail_center, "tilled_detail.png")
	if completed_detail_error != OK:
		error = completed_detail_error
	# 엔진에서 실제로 읽은 AtlasTexture 프레임을 같은 화면 위치에서 검수한다.
	var sheet := Image.create(256, 128, false, Image.FORMAT_RGBA8)
	var origin: Vector2 = visual.get_global_transform_with_canvas().origin + visual.offset - Vector2(16, 16)
	var source := Rect2i(Vector2i(origin), Vector2i(32, 32))
	for row in range(4):
		var direction: String = ["down", "left", "right", "up"][row]
		for col in range(8):
			visual.animation = StringName(("idle_" if col < 4 else "walk_") + direction)
			visual.pause()
			visual.frame = col % 4
			await RenderingServer.frame_post_draw
			sheet.blit_rect(root.get_texture().get_image(), source, Vector2i(col * 32, row * 32))
	var sheet_error := sheet.save_png(ProjectSettings.globalize_path("res://assets/previews/in_game_frames.png"))
	if sheet_error != OK:
		push_error("Animation preview save failed: %s" % sheet_error)
		error = sheet_error
	quit(0 if error == OK else 1)
