extends SceneTree

var errors := 0

func _initialize() -> void:
	call_deferred("run")

func capture(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var error := root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://assets/previews/" + name))
	if error != OK:
		errors += 1
		push_error("Inventory preview failed: %s" % name)

func run() -> void:
	# 방향 시트는 논리 픽셀 기준의 64×64 영역을 잘라 사용한다.
	root.size = root.content_scale_size
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	var player = scene.get_node("Farm/Player")
	var visual: AnimatedSprite2D = player.get_node("Visual")
	var dust: AnimatedSprite2D = player.get_node("HoeDust")
	var ui = scene.get_node("HUD/Inventory")
	var work = player.get_node("Tilling")
	player.set_physics_process(false)
	await capture("quickslots_initial.png")
	scene.inventory.select_slot(2)
	ui.set_inventory_open(true)
	await capture("inventory.png")
	ui.set_inventory_open(false)
	scene.inventory.select_slot(3)
	await capture("held_watering_can.png")
	var sheet := Image.create(256, 128, false, Image.FORMAT_RGBA8)
	for row in range(2):
		scene.inventory.select_slot(row + 2)
		for col in range(4):
			player.facing = [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP][col]
			player.refresh_visual()
			visual.pause()
			visual.frame = 0
			await process_frame
			await RenderingServer.frame_post_draw
			var source := Rect2i(Vector2i(player.get_global_transform_with_canvas().origin) - Vector2i(32, 32), Vector2i(64, 64))
			sheet.blit_rect(root.get_texture().get_image(), source, Vector2i(col * 64, row * 64))
	sheet.resize(768, 384, Image.INTERPOLATE_NEAREST)
	if sheet.save_png(ProjectSettings.globalize_path("res://assets/previews/held_directions.png")) != OK:
		errors += 1
	player.facing = Vector2i.DOWN
	scene.inventory.select_slot(0)
	work.try_start()
	player._physics_process(1.5)
	visual.pause()
	visual.frame = 3
	dust.pause()
	dust.frame = 2
	await capture("hands_work.png")
	work.cancel()
	# 획득 이후의 호미 표현을 확인하는 fixture이며 초기 지급은 바꾸지 않는다.
	scene.inventory.add_item("hoe")
	scene.inventory.assign_slot(1, "hoe")
	scene.inventory.select_slot(1)
	work.try_start()
	player._physics_process(work.tool.duration_for("till") * 0.5)
	visual.pause()
	visual.frame = 3
	dust.pause()
	dust.frame = 2
	await capture("hoe_selected_work.png")
	print("Inventory previews: errors %d" % errors)
	quit(1 if errors else 0)
