extends SceneTree

const Fixture = preload("res://tests/work_fixture.gd")

func _initialize() -> void:
	call_deferred("run")

func save_detail(center: Vector2, file_name: String) -> Error:
	var detail := root.get_texture().get_image().get_region(Rect2i(
		Vector2i(center) - Vector2i(64, 64), Vector2i(128, 128)))
	detail.resize(384, 384, Image.INTERPOLATE_NEAREST)
	return detail.save_png(ProjectSettings.globalize_path("res://assets/previews/" + file_name))

func run() -> void:
	# 상세 컷의 좌표와 출력 규격을 논리 해상도의 1배로 맞춘다.
	root.size = root.content_scale_size
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	var player = scene.get_node("Farm/Player")
	player.set_physics_process(false)
	var visual: AnimatedSprite2D = player.get_node("Visual")
	visual.pause()
	await RenderingServer.frame_post_draw
	var output := ProjectSettings.globalize_path("res://assets/previews/game.png")
	var error := root.get_texture().get_image().save_png(output)
	if error != OK:
		push_error("Preview save failed: %s" % error)
	print("Preview: %s" % output)
	var inventory_ui = scene.get_node("HUD/Inventory")
	inventory_ui.set_inventory_open(true)
	await process_frame
	await RenderingServer.frame_post_draw
	var bag_error := root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://assets/previews/inventory_game.png"))
	if bag_error != OK:
		error = bag_error
	# 씨앗을 선택한 상태로 수량·선택 테두리·가방 격자을 함께 검수한다.
	scene.inventory.select_slot(2)
	await process_frame
	await RenderingServer.frame_post_draw
	var selected_bag_error := root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://assets/previews/inventory.png"))
	if selected_bag_error != OK:
		error = selected_bag_error
	inventory_ui.set_inventory_open(false)
	await process_frame
	await RenderingServer.frame_post_draw
	var quickslot_rect: Rect2 = inventory_ui.get_node("%QuickSlotFrame").get_global_rect().grow(4)
	var quickslot_detail := root.get_texture().get_image().get_region(Rect2i(quickslot_rect))
	quickslot_detail.resize(quickslot_detail.get_width() * 3, quickslot_detail.get_height() * 3, Image.INTERPOLATE_NEAREST)
	var quickslot_error := quickslot_detail.save_png(ProjectSettings.globalize_path("res://assets/previews/quickslots_detail.png"))
	if quickslot_error != OK:
		error = quickslot_error
	scene.inventory.select_slot(0)
	inventory_ui.set_inventory_open(false)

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
	var frame_size: Vector2i = Vector2i(visual.sprite_frames.get_frame_texture(&"idle_down", 0).get_size())
	var sheet := Image.create(frame_size.x * 8, frame_size.y * 4, false, Image.FORMAT_RGBA8)
	for row in range(4):
		var direction: String = ["down", "left", "right", "up"][row]
		for col in range(8):
			visual.animation = StringName(("idle_" if col < 4 else "walk_") + direction)
			visual.pause()
			visual.frame = col % 4
			await RenderingServer.frame_post_draw
			var frame_texture: Texture2D = visual.sprite_frames.get_frame_texture(visual.animation, visual.frame)
			sheet.blit_rect(frame_texture.get_image(), Rect2i(Vector2i.ZERO, frame_size), Vector2i(col, row) * frame_size)
	var sheet_error := sheet.save_png(ProjectSettings.globalize_path("res://assets/previews/in_game_frames.png"))
	if sheet_error != OK:
		push_error("Animation preview save failed: %s" % sheet_error)
		error = sheet_error
	# 실제 인벤토리와 공통 작업을 거쳐 물·비료 화면도 검수한다.
	var care_cell: Vector2i = work.work_cell
	player.configure(scene.grid, 5.0, care_cell)
	Fixture.stand_by(player, care_cell)
	scene.inventory.select_slot(3)
	for item_id in ["watering_can", "fertilizer"]:
		if item_id == "fertilizer":
			scene.inventory.add_item(item_id, 1)
			scene.inventory.assign_slot(1, item_id)
			scene.inventory.select_slot(1)
		if not work.try_start():
			push_error("물·비료 미리보기 작업을 시작할 수 없습니다: " + item_id)
			error = FAILED
			continue
		player._physics_process(work.tool.work_duration * 0.5)
		visual.pause()
		visual.frame = 3
		await process_frame
		await RenderingServer.frame_post_draw
		var care_error := root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://assets/previews/" + item_id + "_game.png"))
		if care_error != OK:
			error = care_error
		player._physics_process(work.tool.work_duration * 0.5)
	player.configure(scene.grid, 5.0, care_cell + Vector2i.RIGHT)
	scene.inventory.select_slot(0)
	visual.pause()
	await process_frame
	await RenderingServer.frame_post_draw
	var care_done_error := root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://assets/previews/cared_game.png"))
	if care_done_error != OK:
		error = care_done_error
	# 실제 맵 전체의 길·장식 밀도를 한 화면에서 검수한다.
	var camera: Camera2D = scene.get_node("Farm/Camera2D")
	var world := Vector2(scene.grid.size) * float(scene.grid.tile_size)
	var fit := root.get_visible_rect().size / world
	scene.set_process(false)
	scene.get_node("HUD").hide()
	player.configure(scene.grid, scene.settings.tiles_per_second, scene.grid.bed_rect.get_center())
	camera.position = world * 0.5
	camera.zoom = Vector2.ONE * minf(fit.x, fit.y)
	camera.force_update_scroll()
	scene.get_node("Farm/FarmView").queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var overview_error := root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://assets/previews/meadow_overview.png"))
	if overview_error != OK:
		error = overview_error
	scene.free()
	var state_error: Error = await capture_soil_states()
	if state_error != OK:
		error = state_error
	quit(0 if error == OK else 1)

func finish_work(scene: Node2D, cell: Vector2i, slot: int) -> bool:
	var player = scene.get_node("Farm/Player")
	player.configure(scene.grid, scene.settings.tiles_per_second, cell)
	Fixture.stand_by(player, cell)
	scene.inventory.select_slot(slot)
	var work = player.get_node("Tilling")
	if not work.try_start():
		push_error("상태별 미리보기 작업 실패: " + work.message)
		return false
	player._physics_process(work.tool.work_duration)
	return work.state == work.State.COMPLETED

func capture_soil_states() -> Error:
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	scene.set_process(false)
	var player = scene.get_node("Farm/Player")
	player.set_physics_process(false)
	var start: Vector2i = scene.grid.bed_rect.position
	# 첫 행: 미경작 / 맨손 경작 / 경작 후 물.
	# 둘째 행: 파종 / 파종 후 물 / 물+파종+비료. 실제 초기 밭은 모두 미경작이다.
	for offset in [Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)]:
		if not finish_work(scene, start + offset, 0):
			scene.free()
			return FAILED
	for offset in [Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)]:
		if not finish_work(scene, start + offset, 2):
			scene.free()
			return FAILED
	for offset in [Vector2i(2, 0), Vector2i(1, 1), Vector2i(2, 1)]:
		if not finish_work(scene, start + offset, 3):
			scene.free()
			return FAILED
	scene.inventory.add_item("fertilizer", 1)
	scene.inventory.assign_slot(1, "fertilizer")
	if not finish_work(scene, start + Vector2i(2, 1), 1):
		scene.free()
		return FAILED
	# 파종 중의 본체·씨앗 봉투·알갱이도 실제 렌더러로 검수한다.
	finish_work(scene, start + Vector2i(1, 2), 0)
	scene.inventory.select_slot(2)
	var work = player.get_node("Tilling")
	if not work.try_start():
		scene.free()
		return FAILED
	player._physics_process(0.5)
	var visual: AnimatedSprite2D = player.get_node("Visual")
	visual.pause()
	visual.frame = 3
	scene._process(0.0)
	await process_frame
	await RenderingServer.frame_post_draw
	var error := root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://assets/previews/planting_game.png"))
	work.cancel()
	player.configure(scene.grid, scene.settings.tiles_per_second, start + Vector2i(1, 3))
	scene.inventory.select_slot(0)
	scene._process(1.0)
	scene.get_node("HUD/WorkStatus").text = "위: 미경작 / 경작 / 물   ·   가운데: 파종 / 파종+물 / 파종+물+비료\n상태 비교용 미리보기 · 실제 시작 시에는 아홉 칸 모두 미경작입니다."
	visual.pause()
	await process_frame
	await RenderingServer.frame_post_draw
	var state_error := root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://assets/previews/soil_states_game.png"))
	scene.free()
	return state_error if state_error != OK else error
