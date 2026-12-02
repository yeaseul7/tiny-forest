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
	scene.get_node("Farm/FarmView").update_scenery_depth(at.y)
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
	await capture(scene, grid.cell_center(grid.home.get_center()), ProjectSettings.globalize_path("res://assets/previews/spring_home.png"))
	await capture(scene, grid.cell_center(grid.home.position + Vector2i(9, -9)), ProjectSettings.globalize_path("res://assets/previews/spring_forest.png"))
	print("봄 농장·숲 화면 검수 완료")
	scene.free()
	quit()
