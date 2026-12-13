extends SceneTree

const Grid = preload("res://features/farm/farm_grid.gd")
const FarmView = preload("res://features/farm/farm_view.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var captures: Array[Image] = []
	var failed := false
	for example in range(4):
		var bed := Vector2i(3, 3) if example < 2 else Vector2i(7, 5)
		var grid = Grid.new(Vector2i(20, 12), 32, bed)
		var origin: Vector2i = grid.bed_rect.position
		var cultivated: Array[Vector2i] = []
		if example == 0:
			cultivated.append(origin + Vector2i.ONE)
		elif example == 1:
			for y in range(3):
				for x in range(3):
					cultivated.append(origin + Vector2i(x, y))
		else:
			# 검수용 L자·빈칸·바깥 모서리·안쪽 모서리를 포함한 확장 농지.
			for y in range(5):
				for x in range(7):
					if (y <= 2 and x <= 2 and Vector2i(x, y) != Vector2i.ONE) or (x >= 2 and y >= 2 and not (x == 6 and y == 2)):
						cultivated.append(origin + Vector2i(x, y))
		for cell in cultivated:
			grid.till(cell)
			if example == 3:
				if (cell - origin).x >= 3 or (cell - origin).y == 0:
					grid.water(cell)
				if posmod(cell.x + cell.y, 3) == 0:
					grid.plant(cell, "lettuce_seed")
		var stage := Node2D.new()
		root.add_child(stage)
		var view := FarmView.new()
		stage.add_child(view)
		view.configure(grid)
		# 지면 연결을 검수하는 화면에는 장식이나 UI를 겹치지 않는다.
		for decoration in view.get_children():
			if decoration is CanvasItem and decoration.name != &"BedRim":
				decoration.hide()
		var camera := Camera2D.new()
		camera.position = (Vector2(grid.bed_rect.position) + Vector2(grid.bed_rect.size) * 0.5) * grid.tile_size
		camera.zoom = Vector2.ONE * (3.0 if example < 2 else 2.0)
		stage.add_child(camera)
		camera.force_update_scroll()
		view.queue_redraw()
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var capture := root.get_texture().get_image()
		captures.append(capture)
		var name: String = ["farm_single.png", "farm_connected.png", "farm_irregular.png", "farm_mixed.png"][example]
		if capture.save_png(ProjectSettings.globalize_path("res://assets/previews/" + name)) != OK:
			failed = true
		stage.free()
	var size := captures[0].get_size()
	var board := Image.create(size.x * 2, size.y * 2, false, Image.FORMAT_RGBA8)
	for index in range(captures.size()):
		board.blit_rect(captures[index], Rect2i(Vector2i.ZERO, size), Vector2i(index % 2, index / 2) * size)
	if board.save_png(ProjectSettings.globalize_path("res://assets/previews/farm_connections.png")) != OK:
		failed = true
	print("농지 연결 화면 검수: %s" % ("실패" if failed else "완료"))
	quit(1 if failed else 0)
