extends SceneTree
## 날씨 6종의 실제 화면을 assets/previews/weather/에 저장한다.

const FORECAST := preload("res://config/weather/forecast.tres")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.size = root.content_scale_size
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	preload("res://tests/work_fixture.gd").finish_first_greeting(scene)
	scene.set_process(false)
	var player = scene.get_node("Farm/Player")
	player.set_physics_process(false)
	var grid = scene.grid
	var cell: Vector2i = grid.bed_rect.position
	grid.till(cell)
	grid.water(cell)
	scene._follow_player()
	for weather: Resource in FORECAST.weathers:
		scene.get_node("Farm/Weather").present(weather)
		scene.get_node("HUD/Calendar").show_weather(weather)
		for frame in 30:
			await process_frame
		await RenderingServer.frame_post_draw
		var path := ProjectSettings.globalize_path("res://assets/previews/weather/%s.png" % weather.id)
		root.get_texture().get_image().save_png(path)
		print("Preview: %s" % path)
	quit()
