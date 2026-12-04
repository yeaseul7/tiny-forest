extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func capture(scene: Node2D, at: Vector2, output: String) -> void:
	var player = scene.get_node("Farm/Player")
	var camera: Camera2D = scene.get_node("Farm/Camera2D")
	player.position = at
	camera.position = at
	camera.zoom = Vector2.ONE * 1.05
	camera.force_update_scroll()
	var stream = scene.get_node("Farm/WorldStream")
	stream.update_focus(at, Vector2.ZERO)
	while not stream._queue.is_empty():
		stream._build_rows(stream._queue.front(), stream.chunk_size)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var error := root.get_texture().get_image().save_png(output)
	if error != OK:
		push_error("봄 화면 저장 실패: " + output)

func run() -> void:
	root.size = root.content_scale_size
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	scene.set_process(false)
	scene.get_node("Farm/Player").set_physics_process(false)
	scene.get_node("HUD").hide()
	var grid = scene.grid
	scene.get_node("Farm/Player/Visual").pause()
	var all_seasons := "--seasons" in OS.get_cmdline_user_args()
	var folder := "res://assets/previews/seasons" if all_seasons else "res://assets/previews"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for i in (4 if all_seasons else 1):
		var prefix: String = folder.path_join(scene.calendar.season_id)
		await capture(scene, grid.cell_center(grid.home.get_center()), prefix + "_home.png")
		await capture(scene, grid.cell_center(grid.home.position + Vector2i(9, -9)), prefix + "_forest.png")
		if all_seasons:
			scene.calendar.advance(scene.calendar.DAY_SECONDS * scene.calendar.DAYS_PER_SEASON)
	print("농장·숲 화면 저장 · ", folder)
	scene.free()
	quit()
