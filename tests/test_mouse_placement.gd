extends SceneTree

var game: Node
var farm: Node2D
var player: Node2D
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func hover(screen: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = screen
	root.push_input(event, true)

func click(screen: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = screen
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)

func key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		root.push_input(event, true)

func screen_at(cell: Vector2i) -> Vector2:
	return farm.get_global_transform_with_canvas() * game.grid.cell_center(cell)

func stand(cell: Vector2i) -> void:
	player.position = game.grid.cell_center(cell)
	player.facing = Vector2i.UP
	game._follow_player()

func equip(id: String, amount: int = 1) -> void:
	game.inventory.add_item(id, amount)
	game.inventory.assign_slot(0, id)
	game.inventory.select_slot(0)

func check_field_inputs(standing: Vector2i, chest_cell: Vector2i) -> void:
	var grid = game.grid
	var work = player.get_node("Tilling")
	var marker = farm.get_node("ClickFocus")
	var twig := standing + Vector2i.DOWN
	grid.forage[twig] = game.inventory.catalog.twig
	game.inventory.select_slot(5)
	stand(standing)
	player.facing = Vector2i.RIGHT
	for use_click in [true, false]:
		hover(screen_at(twig))
		check(work.field_action == &"work" and work.selected_cell == twig, "상자 옆에서도 커서의 나뭇가지가 작업 대상")
		if use_click:
			click(screen_at(twig))
		else:
			key(KEY_SPACE)
		check(work.is_working() and work.work_cell == twig and not player.storage_open, "한 번 입력해 표시된 나뭇가지 채집 시작")
		check(marker.visible and marker._style == work.FocusStyle.WORK_CELL, "클릭과 Space로 채집을 확정하면 금색 모서리")
		work.advance(0.25)
		click(screen_at(chest_cell))
		check(work.work_cell == twig and not player.storage_open, "작업 중 다른 상호작용 차단")
		Input.action_press("move_right")
		player._physics_process(0.01)
		check(not marker.visible or marker._style == work.FocusStyle.PREVIEW, "걷는 첫 프레임에 금색 고정 해제")
		Input.action_release("move_right")
		player._physics_process(0)
		check(not work.is_working() and work.progress == 0 and grid.forage.has(twig) and not player.placement.using_mouse(), "이동 즉시 채집 취소 후 시선 선택 복귀")
		hover(screen_at(chest_cell))
		check(work.field_action == &"storage" and work.selected_cell == chest_cell, "상자를 가리키면 같은 위치에서 해당 상자 선택")
		check(marker.visible and marker._style == work.FocusStyle.PREVIEW and not marker.is_processing(), "상자를 가리킬 때는 움직임 없는 옅은 미리보기")
		if use_click:
			click(screen_at(chest_cell))
		else:
			key(KEY_SPACE)
		check(player.storage_open, "표시된 상자를 한 번에 열기")
		key(KEY_ESCAPE)
	stand(grid.cell_at(grid.shop_door))
	player.position = grid.shop_door
	game._follow_player()
	var door: Vector2i = grid.cell_at(grid.shop_door)
	var far_cell := door + Vector2i.RIGHT * 3
	hover(screen_at(far_cell))
	click(screen_at(far_cell))
	key(KEY_SPACE)
	check(not player.shop_open, "상점 앞에서 빈 곳을 가리키면 클릭과 Space 모두 상점을 열지 않음")
	hover(screen_at(door))
	check(work.field_action == &"shop" and work.selected_cell == door, "상점 문에 대상 표시")
	check(marker.visible and marker._style == work.FocusStyle.PREVIEW and not marker.is_processing(), "상점 문으로 시선을 옮겨도 금색 강조 없음")
	click(screen_at(door))
	check(player.shop_open, "문을 한 번 클릭해 상점 열기")
	key(KEY_ESCAPE)

func run() -> void:
	root.size = Vector2i(704, 448)
	game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	farm = game.get_node("Farm")
	player = farm.get_node("Player")
	var grid: RefCounted = game.grid
	var inv: RefCounted = game.inventory
	var bench = farm.get_node("Workbench")
	var standing := Vector2i(7, 7)
	stand(standing)
	key(KEY_2)
	var target := standing + Vector2i.RIGHT
	hover(screen_at(target))
	bench._process(0)
	check(bench.visible and bench._allowed and bench._footprint.has_point(target), "시선 오른쪽에 있는 커서에 두 칸 미리보기")
	key(KEY_R)
	bench._process(0)
	var area: Rect2i = bench._footprint
	check(area == Rect2i(target, Vector2i(1, 2)), "커서 칸을 기준으로 제작대 회전")
	var far_cell := target + Vector2i.RIGHT * 2
	hover(screen_at(far_cell))
	bench._process(0)
	check(bench.visible and not bench._allowed and bench._footprint.has_point(far_cell), "거리 밖에서도 차지할 칸에 빨간 미리보기")
	click(screen_at(far_cell))
	check(not grid.bench_bounds.has_area() and inv.quantity(grid.BENCH_ITEM) == 1, "거리 밖 클릭에 수량 보존")
	click(screen_at(target))
	check(grid.bench_bounds == Rect2(Vector2(area.position) * grid.tile_size, Vector2(area.size) * grid.tile_size) and inv.quantity(grid.BENCH_ITEM) == 0, "직전 미리보기와 다른 위치를 눌러도 클릭 좌표에서 회전 상태로 설치")

	standing = grid.home.position + Vector2i(2, 2)
	stand(standing)
	equip(grid.Chest.ITEM, 2)
	var right := standing + Vector2i.RIGHT
	var up := standing + Vector2i.UP
	var chests = farm.get_node("Chests")
	hover(screen_at(right))
	chests._process(0)
	check(chests._allowed and chests._guide.global_position == Vector2(right) * grid.tile_size, "상자 가이드의 월드 좌표")
	var fixed_screen := screen_at(right)
	stand(standing + Vector2i.DOWN)
	check(player.placement.target_cell() == right + Vector2i.DOWN, "카메라 이동 후 고정된 커서 화면 좌표 재계산")
	stand(standing)
	hover(screen_at(right))
	player.is_moving = true
	click(screen_at(right))
	check(grid.chests.is_empty() and inv.quantity(grid.Chest.ITEM) == 2, "이동 중 클릭은 설치품을 소비하지 않음")
	player.is_moving = false
	key(KEY_SPACE)
	check(grid.chests.has(right) and inv.quantity(grid.Chest.ITEM) == 1, "Space도 커서 위치에 상자 설치")
	player.facing = Vector2i.RIGHT
	equip(grid.BUNDLE_ITEM)
	hover(screen_at(up))
	click(screen_at(up))
	check(grid.bundles.has(up) and inv.quantity(grid.BUNDLE_ITEM) == 0 and not player.storage_open, "앞에 상자가 있어도 커서가 가리킨 다른 칸에 더미 설치")

	equip(grid.FENCE_ITEM, 2)
	var left := standing + Vector2i.LEFT
	var down := standing + Vector2i.DOWN
	hover(screen_at(left))
	player.refresh_visual()
	game._process(0)
	check(farm.get_node("FarmView").fence_preview == left, "울타리 미리보기가 커서 칸에 표시")
	click(screen_at(left))
	var work = player.get_node("Tilling")
	check(work.is_working() and work.work_cell == left and inv.quantity(grid.FENCE_ITEM) == 2, "울타리 클릭 시 작업 시작")
	hover(screen_at(down))
	click(screen_at(down))
	work.advance(1)
	check(grid.boundary.posts.has(left) and not grid.boundary.posts.has(down) and inv.quantity(grid.FENCE_ITEM) == 1, "작업 중 커서 이동·재클릭에도 원래 칸에 한 번만 설치")
	key(KEY_I)
	click(screen_at(down))
	check(not work.is_working() and inv.quantity(grid.FENCE_ITEM) == 1, "가방에서 월드 설치 차단")
	key(KEY_ESCAPE)
	var slot: Control = game.get_node("HUD/Inventory").quick_slots[0]
	var hud := slot.get_global_rect().get_center()
	hover(hud)
	click(hud)
	check(not work.is_working() and inv.quantity(grid.FENCE_ITEM) == 1 and not player.placement.can_preview(), "퀵슬롯 위에서는 설치 미리보기와 클릭이 월드에 전달되지 않음")

	inv.progression.restore({"levels": {"farming": 3}})
	equip(grid.SPRINKLER_ITEM, 2)
	var vertex: Vector2i = grid.bed_rect.get_center()
	stand(vertex)
	var sprinklers = farm.get_node("Sprinklers")
	var at_corner: Vector2 = farm.get_global_transform_with_canvas() * (Vector2(vertex) * grid.tile_size + Vector2(2, 3))
	hover(at_corner)
	sprinklers._process(0)
	check(sprinklers.target_vertex() == vertex and sprinklers.guide.allowed and sprinklers.preview.position == Vector2(vertex) * grid.tile_size, "커서에서 가장 가까운 교차점에 2×2 미리보기")
	click(at_corner)
	click(at_corner)
	check(grid.sprinklers.has(vertex) and inv.quantity(grid.SPRINKLER_ITEM) == 1, "교차점에 한 번만 설치")
	check_field_inputs(standing, right)
	game.free()
	print("마우스 구조물 설치 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
