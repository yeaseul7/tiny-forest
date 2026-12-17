extends SceneTree

var game: Node
var farm: Node2D
var player: Node2D
var checks := 0
var failures := 0

func _initialize() -> void:
	preload("res://config/farm_weeds.tres").set("chance_percent", 0) # 이 테스트는 잡초 없는 밭을 사용한다.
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
	var view = farm.get_node("FarmView")
	var twig := standing + Vector2i.DOWN
	grid.forage[twig] = game.inventory.catalog.twig
	game.inventory.select_slot(5)
	stand(standing)
	player.facing = Vector2i.RIGHT
	work.clear_mouse_target()
	work.update_target()
	check(work.field_action == &"storage" and work.selected_cell == chest_cell and not marker.visible and view.work_target == work.NO_CELL, "인접 상자는 바닥 강조 없이 시선으로 선택")
	for use_click in [true, false]:
		# 직전 취소 검사가 캐릭터를 움직였으므로 같은 거리에서 두 입력을 비교한다.
		stand(standing)
		hover(screen_at(twig))
		check(work.field_action == &"work" and work.selected_cell == twig, "상자 옆에서도 커서의 나뭇가지가 작업 대상")
		if use_click:
			click(screen_at(twig))
		else:
			key(KEY_SPACE)
		check(work.is_working() and work.work_cell == twig and not player.storage_open, "한 번 입력해 표시된 나뭇가지 채집 시작")
		check(not marker.visible and farm.get_node("FarmView").work_target == work.NO_CELL, "클릭과 Space로 채집을 시작하면 대상 표시 숨김")
		work.advance(0.25)
		click(screen_at(chest_cell))
		check(work.work_cell == twig and not player.storage_open, "작업 중 다른 상호작용 차단")
		Input.action_press("move_right")
		player._physics_process(0.01)
		check(not marker.visible, "걷는 첫 프레임에 금색 고정 해제")
		Input.action_release("move_right")
		player._physics_process(0)
		check(not work.is_working() and work.progress == 0 and grid.forage.has(twig) and not player.placement.using_mouse(), "이동 즉시 채집 취소 후 시선 선택 복귀")
		hover(screen_at(chest_cell))
		check(work.field_action == &"storage" and work.selected_cell == chest_cell, "상자를 가리키면 같은 위치에서 해당 상자 선택")
		check(not marker.visible and view.work_target == work.NO_CELL, "상자를 가리켜도 바닥 강조 없음")
		if use_click:
			click(screen_at(chest_cell))
		else:
			key(KEY_SPACE)
		check(player.storage_open, "선택한 상자를 한 번에 열기")
		key(KEY_ESCAPE)
	stand(grid.cell_at(grid.shop_door))
	player.position = grid.shop_door
	game._follow_player()
	var door: Vector2i = grid.cell_at(grid.shop_door)
	work.clear_mouse_target()
	game._process(0.0)
	check(work.field_action == &"shop" and not marker.visible and view.work_target == work.NO_CELL, "입구에 다가가면 바닥 표시 없이 상점 선택")
	var far_cell := door + Vector2i.RIGHT * 3
	hover(screen_at(far_cell))
	click(screen_at(far_cell))
	key(KEY_SPACE)
	check(not player.shop_open, "상점 앞에서 빈 곳을 가리키면 클릭과 Space 모두 상점을 열지 않음")
	hover(screen_at(door))
	check(work.field_action == &"shop" and work.selected_cell == door, "커서로 상점 문 선택")
	check(not marker.visible and view.work_target == work.NO_CELL, "상점 문을 가리켜도 바닥 표시 없음")
	click(screen_at(door))
	check(player.greeting_open and not player.shop_open, "현관을 클릭하면 실내로 전환")
	await game.get_node("HouseEntry").finished
	var room = game.get_node("HUD/ShopRoom")
	check(room.visible and room.is_physics_processing(), "클릭으로 들어간 뒤 실내에서 이동")
	room.guest.position = room.doorway.get_center()
	key(KEY_SPACE)
	await game.get_node("HouseEntry").finished

func check_bed_side_workbench() -> void:
	var grid = game.grid
	var work = player.get_node("Tilling")
	var edge: Vector2i = grid.bed_rect.get_center() + Vector2i.DOWN
	var bench := edge + Vector2i.DOWN
	var plot := edge + Vector2i.UP
	stand(edge)
	player.facing = Vector2i.DOWN
	work.clear_mouse_target()
	key(KEY_2)
	key(KEY_SPACE)
	check(grid.bench_bounds.has_point(grid.cell_center(bench)) and grid.at_workbench(player.position), "농지에 서서 바로 옆 잔디에 제작대 설치")
	player.facing = Vector2i.UP
	key(KEY_1)
	work.update_target()
	check(work.field_action == &"work" and work.selected_cell == plot, "제작대가 바로 뒤에 있어도 앞의 농지를 예고")
	key(KEY_SPACE)
	check(work.is_working() and work.active_action == "till" and not player.crafting_open, "농지에서 Space로 경작 시작")
	work.advance(3.0)
	check(grid.can_plant(plot), "제작대 옆에서 실제 경작 완료")
	key(KEY_3)
	click(screen_at(plot))
	work.advance(1.0)
	check(grid.planted_seed(plot) == "spinach_seed", "같은 칸을 클릭해 파종 완료")
	key(KEY_4)
	key(KEY_SPACE)
	work.advance(1.0)
	check(grid.is_watered(plot), "같은 칸에 Space로 물주기 완료")
	equip("fertilizer")
	click(screen_at(plot))
	work.advance(1.0)
	check(grid.is_fertilized(plot) and game.inventory.quantity("fertilizer") == 0, "제작대 옆 작물에 비료 한 개 사용")
	grid.advance_growth(60.0)
	var harvest_id: String = grid.harvest_id(plot)
	key(KEY_1)
	key(KEY_SPACE)
	work.advance(3.0)
	check(grid.can_plant(plot) and game.inventory.quantity(harvest_id) == 1, "같은 자리에서 맨손으로 한 포기 수확")
	hover(screen_at(bench))
	check(work.field_action == &"" and work.selected_cell == work.NO_CELL, "농지에서 제작대를 가리켜도 선택 테두리 없음")
	click(screen_at(bench))
	key(KEY_SPACE)
	check(not player.crafting_open and not work.is_working(), "농지에서 제작대를 눌러도 제작창이 열리지 않음")
	var grass := bench + Vector2i.RIGHT
	var next_plot := edge + Vector2i.RIGHT
	stand(grass)
	player.facing = Vector2i.UP
	work.clear_mouse_target()
	key(KEY_1)
	key(KEY_SPACE)
	check(work.is_working() and work.work_cell == next_plot, "밭 밖에서도 밭을 바라보면 옆의 제작대보다 농지 우선")
	work.cancel()
	click(screen_at(bench))
	check(player.crafting_open, "잔디에서 제작대를 클릭하면 제작창 열기")
	key(KEY_ESCAPE)
	player.facing = Vector2i.LEFT
	work.clear_mouse_target()
	key(KEY_SPACE)
	check(player.crafting_open, "잔디에서 제작대를 바라보고 Space로 열기")
	key(KEY_ESCAPE)
	stand(next_plot)
	grid.forage[grass] = game.inventory.catalog.twig
	hover(screen_at(grass))
	click(screen_at(grass))
	check(work.selected_cell == work.NO_CELL and not work.is_working() and grid.forage.has(grass), "밭에서는 바로 옆 잔디의 채집물을 선택하지 않음")
	grid.forage.erase(grass)
	equip(grid.Chest.ITEM, 2)
	click(screen_at(grass))
	check(grid.chests.has(grass), "밭 위에서 인접 잔디에 상자 설치")
	click(screen_at(grass))
	check(work.field_action == &"place" and not player.storage_open and game.inventory.quantity(grid.Chest.ITEM) == 1, "밭에서 상자를 든 채 이미 설치한 상자를 누르면 설치 모드와 수량 유지")
	key(KEY_6)
	key(KEY_SPACE)
	check(work.field_action == &"" and not player.storage_open, "밭에서는 맨손으로도 상자를 열지 않음")
	equip("mattock")
	check(grid.remove_chest(grass, game.inventory) and grid.expand_field(grass, next_plot, game.inventory), "제작대 옆 잔디를 개간")
	key(KEY_6)
	stand(grass)
	hover(screen_at(bench))
	key(KEY_SPACE)
	check(work.selected_cell == work.NO_CELL and not player.crafting_open, "개간한 농지에서도 인접 제작대 선택 차단")

func check_diagonal_fence() -> void:
	var grid = game.grid
	var inv = game.inventory
	var work = player.get_node("Tilling")
	var view = farm.get_node("FarmView")
	var post: Vector2i = grid.bed_rect.end + Vector2i.DOWN * 2
	var target := post + Vector2i.UP
	equip(grid.FENCE_ITEM, 3)
	check(grid.install_fence(post, post + Vector2i.RIGHT, inv), "밭 오른쪽 아래에 연결할 기둥 설치")
	# 발이 목표 칸의 오른쪽 아래 모서리를 몇 픽셀 넘어간 위치.
	var standing := target + Vector2i.ONE
	player.position = Vector2(standing) * grid.tile_size + Vector2(6, 3)
	game._follow_player()
	var count_before: int = inv.quantity(grid.FENCE_ITEM)
	for invalid: Vector2i in [standing, post]:
		hover(screen_at(invalid))
		game._process(0.0)
		click(screen_at(invalid))
		check(not view._preview_allowed and not work.is_working() and inv.quantity(grid.FENCE_ITEM) == count_before, "발밑과 기존 기둥에 설치 차단")
	hover(screen_at(target))
	game._process(0.0)
	check(work.selected_cell == target and view.fence_preview == target and view._preview_allowed and view._fence_ghost.get_child_count() == 2, "대각선에서 위 칸을 가리키면 기둥과 세로 난간을 예고")
	click(screen_at(target))
	check(work.is_working() and work.work_cell == target, "미리보기 칸을 클릭해 설치 시작")
	work.cancel()
	check(not grid.boundary.posts.has(target) and inv.quantity(grid.FENCE_ITEM) == count_before, "대각선 설치 취소 시 울타리 보존")
	key(KEY_SPACE)
	work.advance(1.0)
	check(grid.boundary.connections(target) == [Vector2i.DOWN] and grid.boundary.connections(post).has(Vector2i.UP) and inv.quantity(grid.FENCE_ITEM) == count_before - 1, "같은 미리보기에서 Space로 두 기둥을 잇고 울타리 한 개 소비")
	var distant := target + Vector2i.UP
	hover(screen_at(distant))
	game._process(0)
	check(work.selected_cell == distant and view._preview_allowed, "두 칸 이상 떨어져도 울타리 설치 가능 표시")
	click(screen_at(distant))
	work.advance(1.0)
	check(grid.boundary.posts.has(distant) and inv.quantity(grid.FENCE_ITEM) == count_before - 2, "같은 자리에서 먼 기둥을 클릭해 연결")

func start_game() -> void:
	game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	farm = game.get_node("Farm")
	player = farm.get_node("Player")

func check_path_placement() -> void:
	var grid = game.grid
	var inv = game.inventory
	var gate: Vector2i = grid.boundary.gate_cell()
	var road := Vector2i.ZERO
	for y in range(grid.bed_rect.end.y + 1, grid.home.end.y - 2):
		var point: Vector2 = grid.village_paths.junction_at(grid.cell_center(Vector2i(0, y)).y)
		var cell: Vector2i = grid.cell_at(point)
		if grid.surface_at(cell + Vector2i.DOWN) == grid.Surface.SOIL and grid.surface_at(cell + Vector2i.ONE) == grid.Surface.GRASS:
			road = cell
			break
	if road == Vector2i.ZERO:
		check(false, "남쪽 큰길에 세로 설치를 시험할 두 칸이 있어야 함")
		return
	var standing := road + Vector2i.DOWN * 2
	stand(standing)
	key(KEY_2)
	key(KEY_R)
	var bench = farm.get_node("Workbench")
	hover(screen_at(road))
	bench._process(0)
	check(grid.surface_at(road) == grid.Surface.SOIL and grid.surface_at(road + Vector2i.DOWN) == grid.Surface.SOIL, "제작대 두 칸 모두 남쪽 흙길")
	check(bench.visible and bench._overlay.allowed, "흙길 위 제작대의 설치 가능 미리보기")
	key(KEY_SPACE)
	check(grid.bench_bounds.has_point(grid.cell_center(road)) and inv.quantity(grid.BENCH_ITEM) == 0, "Space로 흙길에 제작대 설치")
	var edge := road + Vector2i.DOWN
	check(grid.surface_at(edge + Vector2i.RIGHT) == grid.Surface.GRASS and grid.move_structure(grid.BENCH_ITEM, road, edge, standing, 0, inv), "두 칸 이상 떨어진 채 제작대를 흙길과 잔디에 걸쳐 이동")

	var route: PackedVector2Array = grid.village_paths.headman
	var branch: Vector2i = grid.cell_at(grid.village_paths.headman_route[3])
	stand(branch + Vector2i.DOWN)
	equip(grid.Chest.ITEM, 2)
	hover(screen_at(branch))
	var chests = farm.get_node("Chests")
	chests._process(0)
	check(chests._allowed, "이장님 댁 흙길에 상자 설치 가능 표시")
	click(screen_at(branch))
	check(grid.chests.has(branch) and inv.quantity(grid.Chest.ITEM) == 1, "클릭으로 갈림길에 상자 한 개 설치")
	check(not grid.can_place_chest(branch, player.occupied_cell()), "흙길에서 설치물끼리 겹침 방지")
	var restored = preload("res://features/farm/farm_grid.gd").new(grid.size, grid.tile_size)
	check(restored.restore_snapshot(grid.snapshot(), inv.catalog) and restored.chests.has(branch) and restored.bench_bounds == grid.bench_bounds and restored.village_paths.headman == route, "다시 열어도 길이 우회하지 않고 설치물 아래에 유지")
	check(not grid.can_place_chest(gate, gate + Vector2i.DOWN) and not grid.can_place_chest(grid.cell_at(grid.headman_door) + Vector2i.DOWN, branch), "농장과 이장님 댁 출입구 보호")

	equip(grid.FENCE_ITEM)
	check(grid.install_fence(road, standing, inv) and grid.boundary.posts.has(road), "비워진 흙길에 울타리 설치")
	check(not grid.fence_placement_error(gate + Vector2i.LEFT, gate).is_empty() and not grid.fence_placement_error(gate, gate + Vector2i.LEFT).is_empty(), "울타리로 밭 출입구와 농지를 점유할 수 없음")
	var exit_cell := Vector2i(floori(grid.trail_exit_x), grid.home.end.y - 1)
	check(not grid.fence_placement_error(exit_cell + Vector2i.LEFT, exit_cell).is_empty(), "농장 밖으로 이어지는 길목 보호")
	var bundle_cell := gate + Vector2i.DOWN
	equip(grid.BUNDLE_ITEM)
	check(grid.place_bundle(bundle_cell, standing, inv), "떨어진 자리에서 입구 옆 흙길에 나뭇가지 더미 설치")

func run() -> void:
	root.size = Vector2i(704, 448)
	start_game()
	check_path_placement()
	game.free()
	start_game()
	check_bed_side_workbench()
	check_diagonal_fence()
	game.free()
	start_game()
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
	grid.forage[far_cell] = inv.catalog.twig
	hover(screen_at(far_cell))
	bench._process(0)
	check(bench.visible and not bench._allowed and bench._footprint.has_point(far_cell), "먼 칸의 채집물 위에는 빨간 미리보기")
	click(screen_at(far_cell))
	check(not grid.bench_bounds.has_area() and inv.quantity(grid.BENCH_ITEM) == 1, "먼 칸의 설치가 막히면 수량 보존")
	grid.forage.erase(far_cell)
	bench._process(0)
	area = bench._footprint
	check(bench._allowed and area == Rect2i(far_cell, Vector2i(1, 2)), "세 칸 떨어진 빈 칸에 회전한 제작대의 초록색 미리보기")
	hover(screen_at(target))
	click(screen_at(far_cell))
	check(grid.bench_bounds == Rect2(Vector2(area.position) * grid.tile_size, Vector2(area.size) * grid.tile_size) and inv.quantity(grid.BENCH_ITEM) == 0 and player.occupied_cell() == standing, "캐릭터 이동 없이 클릭 좌표에 회전한 제작대 설치")

	standing = grid.bed_rect.get_center() + Vector2i(-6, 4)
	stand(standing)
	equip(grid.Chest.ITEM, 2)
	var right := standing + Vector2i.RIGHT
	var up := standing + Vector2i.UP
	grid.forage.erase(up)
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
	stand(standing + Vector2i.DOWN)
	hover(screen_at(up))
	key(KEY_R)
	check(chests.preview.visible and chests._allowed and player.occupied_cell().distance_squared_to(up) == 4, "두 칸 떨어진 잔디에 초록색 상자 미리보기")
	var preview: Texture2D = chests.preview.texture
	click(screen_at(up))
	check(grid.chests.has(up) and grid.chests[up].facing == player.placement.rotation_index and grid.chests[up].facing != grid.chests[right].facing, "클릭으로 상자마다 선택한 방향 보존")
	var placed: AnimatedSprite2D = chests.sprites[up]
	check(placed.sprite_frames.get_frame_texture(placed.animation, 0) == preview, "회전 직후 클릭한 상자와 직전 미리보기 일치")
	check(grid.remove_chest(up, inv), "회전한 빈 상자 회수")
	stand(standing)
	player.facing = Vector2i.RIGHT
	equip(grid.BUNDLE_ITEM)
	hover(screen_at(up))
	click(screen_at(up))
	check(grid.bundles.has(up) and inv.quantity(grid.BUNDLE_ITEM) == 0 and not player.storage_open, "앞에 상자가 있어도 커서가 가리킨 다른 칸에 더미 설치")

	equip(grid.FENCE_ITEM, 2)
	var left := standing + Vector2i.LEFT
	var down := standing + Vector2i.DOWN
	var residents = game.get_node("StructurePlacement/Residents")
	var keeper: Sprite2D = farm.get_node("FarmView").shopkeeper
	var shop_foot := keeper.position
	residents.register(keeper, grid.cell_center(left))
	hover(screen_at(left))
	player.refresh_visual()
	game._process(0)
	check(farm.get_node("FarmView").fence_preview == left, "울타리 미리보기가 커서 칸에 표시")
	click(screen_at(left))
	var work = player.get_node("Tilling")
	check(work.is_working() and work.work_cell == left and inv.quantity(grid.FENCE_ITEM) == 2, "울타리 클릭 시 작업 시작")
	check(not keeper.visible, "울타리 설치 작업 중 상점 주인의 모습과 대화 대상 숨김")
	hover(screen_at(down))
	click(screen_at(down))
	work.advance(1)
	check(grid.boundary.posts.has(left) and not grid.boundary.posts.has(down) and inv.quantity(grid.FENCE_ITEM) == 1, "작업 중 커서 이동·재클릭에도 원래 칸에 한 번만 설치")
	check(keeper.visible and grid.cell_at(keeper.position) != left, "지연 설치한 기둥이 있던 칸에서 상점 주인이 비켜남")
	key(KEY_I)
	click(screen_at(down))
	check(not work.is_working() and inv.quantity(grid.FENCE_ITEM) == 1, "가방에서 월드 설치 차단")
	key(KEY_ESCAPE)
	var slot: Control = game.get_node("HUD/Inventory").quick_slots[0]
	var hud := slot.get_global_rect().get_center()
	hover(hud)
	click(hud)
	check(not work.is_working() and inv.quantity(grid.FENCE_ITEM) == 1 and not player.placement.can_preview(), "퀵슬롯 위에서는 설치 미리보기와 클릭이 월드에 전달되지 않음")

	inv.progression.restore({"levels": {"installation": 2}})
	equip(grid.SPRINKLER_ITEM, 2)
	var vertex: Vector2i = grid.bed_rect.get_center()
	residents.register(keeper, Vector2(vertex) * grid.tile_size)
	stand(vertex)
	var sprinklers = farm.get_node("Sprinklers")
	var at_corner: Vector2 = farm.get_global_transform_with_canvas() * (Vector2(vertex) * grid.tile_size + Vector2(2, 3))
	hover(at_corner)
	sprinklers._process(0)
	check(sprinklers.target_vertex() == vertex and sprinklers.guide.allowed and sprinklers.preview.position == Vector2(vertex) * grid.tile_size, "커서에서 가장 가까운 교차점에 2×2 미리보기")
	click(at_corner)
	click(at_corner)
	check(grid.sprinklers.has(vertex) and inv.quantity(grid.SPRINKLER_ITEM) == 1, "교차점에 한 번만 설치")
	check(keeper.visible and not grid.installation_at(keeper.position) and not grid.installation_at(grid.cell_center(vertex)), "스프링클러 본체에 겹친 주민만 이동하고 물을 뿌리는 밭은 빈자리로 인정")
	residents.register(keeper, shop_foot)
	await check_field_inputs(standing, right)
	var bell: AudioStreamPlayer = game.get_node("ShopDoorBell")
	if bell.playing:
		await bell.finished
	await process_frame
	game.free()
	print("마우스 구조물 설치 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
