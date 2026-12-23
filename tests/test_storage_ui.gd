extends SceneTree

var checks := 0
var failures := 0

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func tap(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = down
		root.push_input(event, true)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.size = Vector2i(704, 448)
	var game := preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var player = game.get_node("Farm/Player")
	var inv = game.inventory
	var grid = game.grid
	var ui = game.get_node("HUD/Storage")
	var world = game.get_node("Farm/Chests")
	player.position = grid.cell_center(grid.home.position + Vector2i(2, 2))
	player.facing = Vector2i.RIGHT
	var target: Vector2i = player.occupied_cell() + player.facing
	inv.add_item("wooden_chest", 2)
	inv.assign_slot(0, "wooden_chest")
	world._process(0)
	check(world.preview.visible, "설치 가능한 칸 미리보기")
	tap(KEY_R)
	var preview_texture: Texture2D = world.preview.texture
	tap(KEY_SPACE)
	check(grid.chests.has(target) and inv.quantity("wooden_chest") == 1, "Space 설치")
	if not grid.chests.has(target):
		game.free()
		quit(1)
		return
	var sprite: AnimatedSprite2D = world.sprites[target]
	check(grid.chests[target].facing == 1 and sprite.sprite_frames.get_frame_texture(sprite.animation, 0) == preview_texture, "설치 직후 미리보기와 같은 방향")
	tap(KEY_SPACE)
	check(ui.visible and player.interaction_blocked and not game.get_node("HUD/Controls").visible, "상자 열기와 월드 입력 잠금")
	check(sprite.animation == &"open_west" and sprite.is_playing() and sprite.get_playing_speed() > 0, "설치한 방향의 뚜껑 열기")
	tap(KEY_I)
	check(not player.inventory_open, "중첩 인벤토리 차단")
	inv.add_item("wood", 65)
	inv.add_item("twig", 7)
	inv.add_item("lettuce", 3)
	var chest = grid.chests[target]
	var from = ui.get_node("%BagGrid").get_child(inv.bag_index("wood"))
	from.pressed.emit()
	check(chest.store.total("wood") == 50 and inv.quantity("wood") == 15, "클릭으로 선택 묶음 전체 이동")
	ui.get_node("%AmountMode").button_pressed = true
	ui.get_node("%Amount").value = 9
	var first = ui.get_node("%ChestGrid").get_child(0)
	var second = ui.get_node("%ChestGrid").get_child(1)
	var packet := {"source": first, "id": "wood"}
	check(second._can_drop_data(Vector2.ZERO, packet), "드래그 드롭 대상")
	second._drop_data(Vector2.ZERO, packet)
	check(chest.store.count_at(0) == 41 and chest.store.count_at(1) == 9, "지정 수량만 분리")
	second.pressed.emit()
	check(inv.quantity("wood") == 24 and chest.store.total("wood") == 41, "반대 방향 이동")
	ui.get_node("%Deposit").pressed.emit()
	ui.get_node("%Sort").pressed.emit()
	check(chest.store.total("wood") == 65 and chest.store.total("twig") == 7 and inv.quantity("wood") == 0, "일괄 보관과 정렬")
	check(inv.slot_item(3) == "watering_can", "일괄 보관 시 장착 상태 보존")
	ui.get_node("%Remove").pressed.emit()
	check(ui.visible and grid.chests.has(target), "내용물이 있는 상자 회수 차단")
	if "--capture" in OS.get_cmdline_user_args():
		inv.add_item("vine", 18)
		inv.add_item("pea", 4)
		ui.get_node("%Status").text = " "
		ui.get_node("%AmountMode").button_pressed = false
		await process_frame
		await process_frame
		RenderingServer.force_draw(false)
		check(root.get_texture().get_image().save_png("res://assets/previews/storage_chest.png") == OK, "보관 화면 캡처")
	inv.add_item("chest_upgrade", 1)
	sprite.set_frame_and_progress(1, 0.5)
	tap(KEY_E)
	check(sprite.sprite_frames == world.EXPANDED_FRAMES and sprite.animation == &"open_west", "보관 화면에서 확장한 상자 방향 유지")
	check(sprite.frame == 1 and is_equal_approx(sprite.frame_progress, 0.5) and sprite.is_playing(), "확장 중 뚜껑 진행도 보존")
	for anim in world.FACING_ANIMATIONS:
		check(world.EXPANDED_FRAMES.get_frame_count(anim) == 3, "확장 상자 방향별 열기 3단계 " + anim)
		for i in 3:
			check(world.EXPANDED_FRAMES.get_frame_texture(anim, i).get_size() == Vector2(40, 40), "확장 상자 프레임 크기")
	tap(KEY_ESCAPE)
	check(sprite.animation == &"open_west" and sprite.get_playing_speed() < 0, "같은 방향에서 뚜껑 닫기")
	check(not ui.visible and not player.interaction_blocked and game.get_node("HUD/Controls").visible, "Esc로 복귀")
	game.free()
	await process_frame
	print("보관 상자 UI·이동·입력 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
