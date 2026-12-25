extends SceneTree

# 각 시선에서 두 번째 칸으로 가는 절대 방향. 순서는 가로 제작대, 세로 제작대다.
const SECOND_STEP := {
	Vector2i.UP: [Vector2i.RIGHT, Vector2i.UP],
	Vector2i.RIGHT: [Vector2i.RIGHT, Vector2i.DOWN],
	Vector2i.DOWN: [Vector2i.LEFT, Vector2i.DOWN],
	Vector2i.LEFT: [Vector2i.LEFT, Vector2i.UP],
}
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	check_first_walk()
	check_gate()
	for look: Vector2i in SECOND_STEP:
		for rotation in 4:
			check_placement(look, rotation)
	print("제작대 시선 4 × 회전 4 · 실패 %d건" % failures)
	quit(1 if failures else 0)

func check_first_walk() -> void:
	var game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	var player = game.get_node("Farm/Player")
	var preview = game.get_node("Farm/Workbench")
	tap(KEY_5)
	Input.action_press("move_left")
	for frame in 20:
		player._physics_process(1.0 / 60.0)
	Input.action_release("move_left")
	player._physics_process(0)
	preview._process(0)
	check(preview.visible and preview._allowed, "시작 지점에서 왼쪽으로 한 칸 걸으면 바로 설치할 수 있다")
	tap(KEY_SPACE)
	check(game.grid.bench_bounds.has_area(), "이동 후 Space로 제작대 설치 완료")
	game.free()

func check_gate() -> void:
	var game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	var grid = game.grid
	var player = game.get_node("Farm/Player")
	var preview = game.get_node("Farm/Workbench")
	var reason: Label = game.get_node("HUD/PlacementReason")
	var post: Vector2i = grid.bed_rect.end + Vector2i.LEFT
	game.inventory.add_item(grid.FENCE_ITEM)
	game.inventory.assign_slot(5, grid.FENCE_ITEM)
	game.inventory.select_slot(5)
	check(grid.install_fence(post, post + Vector2i.DOWN, game.inventory), "제작대와 겹칠 울타리 직접 설치")
	player.position = grid.cell_center(grid.bed_rect.end + Vector2i(-1, 1))
	player.facing = Vector2i.UP
	tap(KEY_5)
	preview._process(0)
	check(not preview._allowed and reason.visible and reason.text == "울타리와 겹칩니다.", "입구 오른쪽 울타리의 빨간 테두리와 사유")
	game._process(0)
	var plaque: Control = game.get_node("HUD/Inventory/%PlacementPanel/Plaque")
	check(plaque.tooltip_text.contains("잔디나 흙길"), "선택한 뒤 명패에 마우스를 올리면 설치 장소 안내")
	tap(KEY_SPACE)
	check(not grid.bench_bounds.has_area() and game.inventory.quantity(grid.BENCH_ITEM) == 1, "울타리 설치 거절 시 제작대 보존")
	check(plaque.is_visible_in_tree() and not plaque.tooltip_text.is_empty(), "설치가 거절되면 설치 안내 유지")
	player.position = grid.cell_center(grid.bed_rect.get_center())
	preview._process(0)
	check(reason.visible and reason.text == "농지와 겹칩니다.", "농지에서는 농지 사유 표시")
	tap(KEY_1)
	preview._process(0)
	check(not reason.visible and not preview.visible, "장비를 바꿔 미리보기를 닫으면 설명도 숨김")
	game.free()

func tap(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		root.push_input(event, true)

func check_installed_focus(game: Node, cells: Array[Vector2i], label: String) -> void:
	var farm: Node2D = game.get_node("Farm")
	var player = farm.get_node("Player")
	var marker = farm.get_node("ClickFocus")
	var view = farm.get_node("FarmView")
	var work = player.get_node("Tilling")
	game._follow_player()
	work.update_target()
	check(work.field_action == &"bench" and not marker.visible and view.work_target == work.NO_CELL, label + "가까운 제작대는 바닥 강조 없이 선택")
	for cell in cells:
		var motion := InputEventMouseMotion.new()
		motion.position = farm.get_global_transform_with_canvas() * game.grid.cell_center(cell)
		root.push_input(motion, true)
		check(work.field_action == &"bench" and not marker.visible and view.work_target == work.NO_CELL, label + "어느 칸을 가리켜도 바닥 강조 없음")
		for down in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = motion.position
			click.pressed = down
			root.push_input(click, true)
		check(player.crafting_open, label + "어느 쪽 칸을 클릭해도 같은 제작대를 열기")
		tap(KEY_ESCAPE)
	work.clear_mouse_target()
	tap(KEY_SPACE)
	check(player.crafting_open, label + "가까운 제작대를 Space로 열기")
	tap(KEY_ESCAPE)

func check_placement(look: Vector2i, rotation: int) -> void:
	var game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	var grid = game.grid
	var inv = game.inventory
	var player = game.get_node("Farm/Player")
	var preview = game.get_node("Farm/Workbench")
	var reason: Label = game.get_node("HUD/PlacementReason")
	var standing := Vector2i(7, 7)
	player.position = grid.cell_center(standing)
	player.facing = look
	tap(KEY_5)
	check(not player.inventory_open and inv.selected_slot == 4 and inv.selected_id() == grid.BENCH_ITEM, "가방을 열지 않고 숫자 5로 시작 제작대 선택")
	for turn in rotation:
		tap(KEY_R)
	var first := standing + look
	var second: Vector2i = first + SECOND_STEP[look][rotation % 2]
	var area := Rect2i(first.min(second), (first - second).abs() + Vector2i.ONE)
	var bounds := Rect2(Vector2(area.position) * grid.tile_size, Vector2(area.size) * grid.tile_size)
	var side := Vector2i.DOWN if rotation % 2 == 0 else Vector2i.RIGHT
	var label := "시선 %s, 회전 %d · " % [look, rotation]
	for blocked: Vector2i in [first, second]:
		grid.forage[blocked] = inv.catalog.twig
		preview._process(0)
		check(preview._footprint == area and not preview._overlay.allowed and preview.self_modulate == Color.WHITE, label + "한 칸 막히면 같은 두 칸의 지면에 빨간 표시")
		check(reason.is_visible_in_tree() and reason.text == "채집물이 있습니다 · 나뭇가지", label + "막힌 칸의 실제 채집물 이름 표시")
		grid.forage[blocked] = inv.catalog.vine
		preview._process(0)
		check(reason.text == "채집물이 있습니다 · 덩굴", label + "같은 칸의 장애물이 바뀌면 사유 갱신")
		tap(KEY_SPACE)
		check(not game.get_node("HUD/Notice").visible and not grid.bench_bounds.has_area() and inv.quantity(grid.BENCH_ITEM) == 1, label + "설치 거절과 수량 보존")
		grid.forage.erase(blocked)
	preview._process(0)
	check(not reason.visible, label + "설치 가능하면 사유 숨김")
	check(preview._footprint == area and preview._overlay.allowed and preview.self_modulate == Color.WHITE, label + "실제 두 칸의 지면에 초록 표시")
	var lifted_center := bounds.get_center() + Vector2.UP * roundf(grid.tile_size * 0.25)
	check(preview.position + preview.offset * preview.scale == lifted_center and preview.scale == Vector2.ONE * grid.tile_size / 32.0 * 0.625, label + "바닥 앞쪽이 보이는 미리보기 높이와 62.5% 배율")
	check(preview._overlay.global_position == bounds.position and preview._overlay.bounds.size == bounds.size and preview._overlay.global_scale == Vector2.ONE, label + "실제 월드 점유 영역 전체에 가이드 정렬")
	check(preview.position.y == lifted_center.y + preview.texture.get_height() * preview.scale.y / 2.0, label + "회전 원화의 다리 끝으로 정렬")
	check(preview.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, label + "Nearest 필터")
	tap(KEY_1)
	preview._process(0)
	check(not preview.visible and inv.quantity(grid.BENCH_ITEM) == 1, label + "슬롯 전환으로 설치 취소·수량 보존")
	tap(KEY_5)
	preview._process(0)
	var frame: Texture2D = preview.texture
	check(frame == preview._views.get_frame_texture(&"default", rotation), label + "R 회전 원화")
	for cell: Vector2i in [first, second]:
		check(grid.can_move(cell + side, cell), label + "설치 전 두 칸에 진입 가능")
	tap(KEY_SPACE)
	check(grid.bench_bounds == bounds and inv.quantity(grid.BENCH_ITEM) == 0, label + "Space 설치 위치와 소비")
	check(player.stamina.current == 99, label + "성공한 설치 한 번만 기력 차감")
	check(inv.slot_item(4).is_empty() and inv.bag_index(grid.BENCH_ITEM) == -1, label + "설치 후 5번 슬롯과 가방에 제작대가 남지 않는다")
	check(preview.texture == frame and preview.position + preview.offset * preview.scale == bounds.get_center() and not preview._overlay.visible, label + "설치 후 원화와 중심 유지")
	check(preview.z_index == player.z_index and preview.position.y <= bounds.end.y, label + "제작대 앞에 설 때 가려지지 않음")
	check(preview.get_node("GroundShadow").visible and preview.get_node("SunShadow").visible, label + "설치된 제작대의 두 그림자 표시")
	for cell: Vector2i in [first, second]:
		check(not grid.can_move(cell + side, cell), label + "설치 후 두 칸에 진입 차단")
	check(grid.can_move(first + side, second + side), label + "제작대 옆 두 칸은 통행 가능")
	check_installed_focus(game, [first, second], label)
	grid.bench_bounds = Rect2()
	grid.workbench_changed.emit()
	check(not preview.get_node("GroundShadow").visible and not preview.get_node("SunShadow").visible, label + "회수 후 미리보기에 그림자가 남지 않음")
	game.free()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
