extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	scene.grid.events.draw = func(): return 100
	scene.set_process(false)
	var player = scene.get_node("Farm/Player")
	player.set_physics_process(false)
	var start: Vector2i = scene.grid.bed_rect.position
	var seeds := ["lettuce_seed", "pea_seed", "spinach_seed", "young_radish_seed"]
	for y in range(3):
		for x in range(3):
			var cell := start + Vector2i(x, y)
			scene.grid.till(cell)
			# 빈 마른 두둑과 빈 젖은 두둑도 성숙한 작물 옆에서 확인한다.
			if x == 2 and y == 0:
				continue
			scene.grid.water(cell)
			if x == 2 and y == 2:
				continue
			scene.grid.plant(cell, seeds[(y * 3 + x) % seeds.size()])
	scene.grid.advance_growth(120.0)
	var center := start + Vector2i.ONE
	for entry in [["standing", center, ""], ["across", center + Vector2i.LEFT, "move_right"], ["along", center + Vector2i.UP, "move_down"]]:
		player.configure(scene.grid, 3.0, entry[1])
		# 자유 이동의 가로·세로 경로를 실제 고랑 위에서 시작한다.
		player.position += Vector2.ONE * scene.grid.tile_size * 0.4375
		player.refresh_visual()
		if entry[2] != "":
			Input.action_press(entry[2])
			player._physics_process(0.5 / player.tiles_per_second)
			Input.action_release(entry[2])
		scene._process(0.0)
		var visual: AnimatedSprite2D = player.get_node("Visual")
		visual.pause()
		visual.frame = 0 if entry[2] == "" else 1
		await process_frame
		await RenderingServer.frame_post_draw
		var path := "res://assets/previews/crop_spacing_%s.png" % entry[0]
		if root.get_texture().get_image().save_png(ProjectSettings.globalize_path(path)) != OK:
			quit(1)
			return
	scene.free()
	quit(0)
