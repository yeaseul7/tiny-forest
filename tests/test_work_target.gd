extends SceneTree

var failures := 0
var checks := 0

func _initialize() -> void:
	preload("res://config/farm_weeds.tres").set("chance_percent", 0) # 이 테스트는 잡초 없는 밭을 사용한다.
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func hover_cell(scene: Node2D, cell: Vector2i) -> void:
	var event := InputEventMouseMotion.new()
	event.position = scene.get_node("Farm").get_global_transform_with_canvas() * scene.grid.cell_center(cell)
	root.push_input(event, true)

func tap(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = pressed
		root.push_input(event, true)

func check_coordinate_selection(scene: Node2D, player: Node2D, work: Node) -> void:
	var grid = scene.grid
	var view = scene.get_node("Farm/FarmView")
	var bed: Rect2i = grid.bed_rect
	for y in range(bed.position.y, bed.end.y):
		for x in range(bed.position.x, bed.end.x):
			var origin := Vector2i(x, y)
			for direction: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN, Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
				var target := origin + direction
				if not bed.has_point(target):
					continue
				var forward := Vector2(direction).normalized()
				var diagonal := direction.x != 0 and direction.y != 0
				var boundary: Vector2 = Vector2(direction) * grid.tile_size * 0.5
				var offsets := [Vector2.ZERO, forward.orthogonal(), -forward.orthogonal(), -forward,
					boundary - Vector2(direction), boundary, boundary + Vector2(direction)]
				for offset: Vector2 in offsets:
					player.position = grid.cell_center(origin) + offset
					player.facing = Vector2i(direction.x, 0) if diagonal else direction
					player.diagonal_aim = direction if diagonal else Vector2i.ZERO
					work.clear_mouse_target()
					player.refresh_visual()
					check(view.work_target == target, "방향 선택 %s → %s, 발 오프셋 %s" % [origin, target, offset])
					hover_cell(scene, target)
					check(view.work_target == target and work.selected_cell == target, "같은 위치에서 클릭한 칸을 표시한다")
	player.configure(grid, 3.0, bed.get_center())

func check_equipment_range(scene: Node, player: Node2D, work: Node) -> void:
	var grid = scene.grid
	var view = scene.get_node("Farm/FarmView")
	var left: Vector2i = grid.bed_rect.position + Vector2i.DOWN
	var far := left + 2 * Vector2i.RIGHT
	var original: Resource = player.selected_equipment()
	player.configure(grid, 3.0, left, original)
	check(not view.tillable_cells.has(far), "기본 한 칸 거리 바깥에는 경작 표시가 없다")
	work.select_cell(far)
	check(work.selected_cell == work.NO_CELL, "표시 범위 밖의 클릭을 거절한다")
	var longer: Resource = original.duplicate()
	longer.work_range = Vector2i(2, 1)
	work.set_tool(longer)
	player.refresh_visual()
	check(view.tillable_cells.has(far) and not view.tillable_cells.has(left), "장비 거리 설정을 바꾸면 새 후보가 보이고 발 중앙은 제외된다")
	work.select_cell(far)
	check(work.selected_cell == far and work.try_start() and work.work_cell == far, "늘어난 거리에 표시한 칸에서 개별 작업을 시작한다")
	work.cancel()
	work.set_tool(original)
	player.refresh_visual()
	check(not view.tillable_cells.has(far) and work.selected_cell == work.NO_CELL and grid.can_till(far), "취소 후 기본 거리와 미경작 상태 복구")

func run() -> void:
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	var player = scene.get_node("Farm/Player")
	player.set_physics_process(false)
	var grid = scene.grid
	grid.rarity_rng.seed = 42
	grid.events.draw = func(): return 100
	var inv = scene.inventory
	var work = player.get_node("Tilling")
	var view = scene.get_node("Farm/FarmView")
	check_equipment_range(scene, player, work)
	check_coordinate_selection(scene, player, work)
	var center: Vector2i = grid.bed_rect.get_center()
	var corner := Vector2(center) * float(grid.tile_size)
	player.position = corner
	player.facing = Vector2i.DOWN
	player.refresh_visual()
	Input.action_press("move_down")
	Input.action_press("move_right")
	player._physics_process(0.005)
	Input.action_release("move_down")
	Input.action_release("move_right")
	player._physics_process(0.0)
	check(work.selected_cell == center, "대각선 이동 후에는 그 방향의 두둑을 선택한다")
	player.configure(grid, 3.0, center)
	player.position = corner
	player.refresh_visual()
	var first: Vector2i = work.selected_cell
	check(first == center + Vector2i.LEFT or first == center, "모서리에서는 바라보는 쪽 두 칸 중 하나를 선택한다")
	for offset in [-0.25, 0.25, -0.1, 0.1]:
		player.position = corner + Vector2(offset, 0)
		player.refresh_visual()
		check(work.selected_cell == first, "동률에 가까운 대각선 후보는 미세한 흔들림에도 유지한다")
	player.position = corner
	hover_cell(scene, center)
	view._process(view.TARGET_FADE_IN)
	check(view._target_opacity.size() == 1 and view._target_opacity[center] == 1 and not view.is_processing(), "선택이 자리 잡으면 효과 갱신을 멈춘다")
	var above := center + Vector2i.UP
	hover_cell(scene, above)
	view._process(0.05)
	var old_alpha: float = view._target_opacity[center]
	var new_alpha: float = view._target_opacity[above]
	check(view.work_target == above and old_alpha > 0 and old_alpha < 1 and new_alpha > 0 and new_alpha < 1, "새 대상이 즉시 정해지고 두 칸의 표시가 자연스럽게 교차한다")
	hover_cell(scene, center)
	check(view._target_opacity[center] == old_alpha and view._target_opacity[above] == new_alpha, "빠르게 되돌려도 밝기가 튀지 않는다")
	view._process(view.TARGET_FADE_IN)
	for cell in [center, center + Vector2i.UP, center - Vector2i.ONE, center + Vector2i.LEFT]:
		hover_cell(scene, cell)
		check(work.selected_cell == cell and view.work_target == cell, "마우스로 고랑 주변 네 칸을 각각 선택한다")
	hover_cell(scene, center + Vector2i.ONE)
	check(view.work_target == work.NO_CELL and not work.try_start(), "범위 밖 클릭은 표시와 작업을 모두 막는다")
	view._process(view.TARGET_FADE_OUT)
	check(view._target_opacity.is_empty() and not view.is_processing(), "범위를 벗어나면 남은 표시가 한 번 사라지고 멈춘다")
	player.position = grid.cell_center(center)
	hover_cell(scene, center)
	check(view.work_target == work.NO_CELL, "발밑 두둑 중심은 작업 대상에서 제외한다")
	var left := center + Vector2i.LEFT
	hover_cell(scene, left)
	check(work.try_start() and work.work_cell == left and player.facing == Vector2i.LEFT, "선택된 왼쪽 칸을 향해 작업한다")
	hover_cell(scene, center + Vector2i.RIGHT)
	check(work.work_cell == left and work.selected_cell == left and view.work_target == work.NO_CELL, "작업 중 다시 클릭해도 대상은 고정되고 미리보기는 숨긴다")
	work.advance(0.5)
	var stance: Vector2 = player.position
	var key := InputEventKey.new()
	key.physical_keycode = KEY_W
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	Input.action_press("move_right")
	player._physics_process(0.05)
	check(work.state == work.State.CANCELLED and work.progress == 0.0, "대각선 이동 입력으로 작업과 진행률을 즉시 취소")
	check(player.position.x > stance.x and player.position.y < stance.y and player.is_moving and view.work_target == work.NO_CELL, "같은 틱에 대각선으로 이동하고 작업 대상 표시 해제")
	var release := InputEventKey.new()
	release.physical_keycode = KEY_W
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()
	Input.action_release("move_right")
	work.advance(100)
	check(grid.can_till(left), "취소된 작업은 뒤늦게 완료되지 않는다")
	player._physics_process(0)
	player.position = grid.cell_center(center)
	player.refresh_visual()
	var right := center + Vector2i.RIGHT
	grid.till(left)
	grid.till(right)
	inv.select_slot(2)
	hover_cell(scene, right)
	var seed_count: int = inv.quantity("spinach_seed")
	check(work.try_start(), "표시한 칸에 씨앗 심기 시작")
	work.advance(0.99)
	Input.action_press("move_left")
	player._physics_process(0.02)
	Input.action_release("move_left")
	work.advance(1.0)
	check(work.state == work.State.CANCELLED and grid.planted_seed(right).is_empty() and inv.quantity("spinach_seed") == seed_count, "파종 완료 직전에도 이동을 우선하고 씨앗을 보존한다")
	player._physics_process(0.0)
	player.position = grid.cell_center(center)
	hover_cell(scene, right)
	check(work.try_start() and work.progress == 0.0, "취소 뒤 파종을 처음부터 다시 시작한다")
	work.advance(0.5)
	hover_cell(scene, left)
	work.advance(0.5)
	check(grid.planted_seed(right) == "spinach_seed" and grid.planted_seed(left).is_empty() and inv.quantity("spinach_seed") == seed_count - 1, "오른쪽 대상에만 파종하고 한 개 소비한다")
	inv.select_slot(3)
	inv.add_item("fertilizer", 3)
	inv.assign_slot(1, "fertilizer")
	inv.select_slot(1)
	hover_cell(scene, right)
	check(view.work_target == right and work.try_start(), "비료 대상과 모서리 표시가 일치한다")
	hover_cell(scene, left)
	work.advance(1.0)
	check(grid.is_fertilized(right) and not grid.is_fertilized(left) and inv.quantity("fertilizer") == 2, "표시된 칸에만 비료 한 개를 사용한다")
	inv.select_slot(3)
	hover_cell(scene, right)
	check(view.work_target == right and work.try_start(), "물 주기도 같은 표시 칸에서 시작한다")
	work.advance(1.0)
	check(grid.is_watered(right) and not grid.is_watered(left), "선택된 칸에만 물을 준다")
	inv.select_slot(0)
	check(view.work_target == work.NO_CELL, "성숙 전 작물에는 맨손 모서리 표시가 없다")
	grid.advance_growth(120)
	check(view.work_target == right, "자라서 수확 가능해지는 즉시 모서리 표시가 나타난다")
	if "--capture" in OS.get_cmdline_user_args():
		scene._process(0.0)
		await create_timer(view.TARGET_FADE_IN + 0.05).timeout
		await process_frame
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("res://assets/previews/work_target.png") == OK, "성숙한 작물 선택 화면 저장")
	check(work.try_start() and work.active_action == "harvest", "빈 슬롯으로 성숙한 작물 수확")
	work.advance(0.5)
	work.cancel()
	check(grid.can_harvest(right) and grid.is_watered(right) and grid.is_fertilized(right) and inv.quantity("spinach") == 0, "수확 취소는 작물과 물·비료, 수량을 보존한다")
	check(work.try_start(), "포화 전 수확 시작")
	var previous_count: int = inv.progression.history.count("harvest")
	inv.add_item("wood", inv.available("wood"))
	work.advance(3)
	check(not work.is_working() and grid.can_harvest(right) and inv.quantity("spinach") == 0 and inv.progression.history.count("harvest") == previous_count, "완료 직전 포화 시 작물과 행동 기록 보존")
	check(inv.sell({"wood": inv.quantity("wood")}), "재검증을 위한 수납 공간 확보")
	inv.add_item("spinach", inv.available("spinach"))
	check(view.work_target == right and not work.try_start() and work.action_hint().contains("공간") and grid.can_harvest(right), "수납 공간이 없으면 작물을 보존한다")
	inv.sell({"spinach": inv.quantity("spinach")})
	# 다른 성숙한 작물로 정상 수확과 보상 종류를 검증한다.
	grid.water(left)
	grid.fertilize(left)
	grid.plant(left, "pea_seed")
	grid.advance_growth(grid.current_growth_seconds(left))
	check(grid.harvest(left) and grid.harvest_count(left) == 1 and not grid.can_plant(left), "첫 수확 후 같은 칸의 완두콩 유지")
	check(grid.water(left), "마지막 수확 전 다시 급수")
	grid.advance_growth(grid.current_growth_seconds(left))
	inv.add_item("mattock")
	inv.assign_slot(0, "mattock")
	inv.select_slot(0)
	hover_cell(scene, left)
	check(view.work_target == left and work.try_start(), "괭이로 완두콩 수확 시작")
	work.advance(3.0)
	work.advance(3.0)
	check(inv.quantity("pea") == 1 and inv.bag_index("pea") >= 0 and grid.planted_crop(left) == null, "미등록 완두콩은 수확 완료 시 가방에 한 개만 들어간다")
	check(inv.slot_item(0) == "mattock" and inv.selected_slot == 0, "수확 직후 괭이 선택을 유지한다")
	var ui = scene.get_node("HUD/Inventory")
	check(ui.bag_slots[inv.bag_index("pea")].get_node("Count").text == "1", "새 수확물의 수량은 가방에만 표시한다")
	check(inv.assign_slot(0, "pea") and inv.bag_index("pea") == -1, "직접 등록하면 완두콩이 가방에서 퀵슬롯으로 이동한다")
	check(ui.quick_slots[0].get_node("Count").text == "1", "퀵슬롯에 수확 수량이 표시된다")
	check(grid.can_harvest(right) and grid.is_watered(right) and grid.is_fertilized(right), "옆 칸의 작물과 물·비료를 유지한다")
	check(grid.can_plant(left) and grid.can_water(left) and grid.can_fertilize(left), "수확한 경작지에는 다시 파종하고 물과 비료를 줄 수 있다")
	check(view.work_target == work.NO_CELL and not scene.get_node("Farm/FarmView")._ripe_glints.has(left), "수확한 칸의 모서리 표시와 반짝임을 제거한다")
	var fence: Rect2 = grid.fence_rect()
	inv.add_item(grid.FENCE_ITEM)
	inv.assign_slot(4, grid.FENCE_ITEM)
	inv.select_slot(4)
	check(grid.install_fence(left + Vector2i.LEFT, left, inv), "작업 범위 차단용 울타리 설치")
	player.position = Vector2(fence.position.x - 1, grid.cell_center(left).y)
	inv.select_slot(2)
	hover_cell(scene, left)
	check(view.work_target == work.NO_CELL and not work.try_start(), "울타리 건너편에 있는 농지는 선택할 수 없다")
	player.position = grid.cell_center(center)
	hover_cell(scene, left)
	check(work.try_start(), "수확 후 마른 경작지에 다시 심을 수 있다")
	work.advance(1.0)
	grid.advance_growth(120)
	check(grid.planted_seed(left) == "spinach_seed" and grid.growth_stage(left) == 0, "새 작물은 물을 다시 주기 전까지 파종 단계에 머문다")
	inv.select_slot(3)
	check(work.try_start(), "수확한 칸에 물뿌리개를 다시 사용할 수 있다")
	work.advance(1.0)
	grid.advance_growth(30)
	check(grid.growth_stage(left) == 2, "물만 다시 준 시금치는 기본 속도로 자란다")
	inv.select_slot(1)
	check(work.try_start() and work.active_action == "fertilize", "새 작물에 비료 주기")
	work.advance(1.0)
	check(grid.is_fertilized(left) and inv.quantity("fertilizer") == 1, "비료를 다시 주면 한 개를 소비한다")
	grid.advance_growth(26.9)
	check(not grid.can_harvest(left), "소똥 비료 적용 후 남은 27초 직전")
	grid.advance_growth(0.11)
	check(grid.can_harvest(left), "새로 준 비료가 남은 성장 시간을 단축한다")
	inv.select_slot(3)
	# 가득 찬 퀵슬롯에서도 수확 도구는 직접 선택한다.
	var above_crop := center + Vector2i.UP
	grid.till(above_crop)
	grid.plant(above_crop, "lettuce_seed")
	grid.water(above_crop)
	grid.advance_growth(120)
	hover_cell(scene, above_crop)
	check(work.try_start() and work.active_action == "harvest" and work.active_tool == player.bare_hands_tool and inv.selected_slot == 3 and not player.get_node("HeldItem").visible, "물뿌리개를 든 채 맨손 수확으로 대체")
	work.advance(0.5)
	check(inv.selected_id() == "watering_can" and grid.can_harvest(above_crop), "맨손 수확 중에도 선택 슬롯과 작물 유지")
	work.cancel()
	check(player.get_node("HeldItem").visible and inv.selected_slot == 3, "취소하면 물뿌리개 표시와 슬롯을 복구")
	inv.select_slot(0)
	hover_cell(scene, above_crop)
	check(work.try_start() and work.active_tool == player.bare_hands_tool and inv.selected_slot == 0, "도구가 없는 수확물을 든 경우에도 슬롯을 유지하고 맨손 사용")
	work.cancel()
	inv.assign_slot(1, "mattock")
	inv.select_slot(1)
	hover_cell(scene, above_crop)
	check(work.try_start() and player.get_node("HeldItem").visible, "선택한 괭이를 든 채 수확")
	work.advance(1.5)
	check(inv.quantity("lettuce") == 1 and inv.bag_index("lettuce") >= 0, "가득 찬 슬롯의 새 수확물은 가방에 보관된다")
	check([inv.slot_item(0), inv.slot_item(1), inv.slot_item(2), inv.slot_item(3)] == ["pea", "mattock", "spinach_seed", "watering_can"], "기존 퀵슬롯 배치 보존")
	check(grid.water(above_crop), "상추 밑동 재급수")
	grid.advance_growth(35)
	check(grid.harvest(above_crop) and grid.plant(above_crop, "pea_seed"), "최종 수확 뒤 같은 칸에 완두콩 파종")
	grid.water(above_crop)
	grid.advance_growth(120)
	hover_cell(scene, above_crop)
	await create_timer(0.25).timeout
	inv.select_slot(3)
	hover_cell(scene, above_crop)
	var resting_animation: StringName = player.get_node("Visual").animation
	var farming_before_block: int = inv.progression.history.count("harvest")
	var water_count_before_block: int = inv.quantity("watering_can")
	tap(KEY_SPACE)
	check(not work.is_working() and inv.selected_slot == 3, "맨손도 괭이도 안 되는 완두콩은 Space에서 물뿌리개 슬롯을 유지하고 거절")
	check(grid.can_harvest(above_crop) and inv.progression.history.count("harvest") == farming_before_block and inv.quantity("watering_can") == water_count_before_block, "불가능한 작업은 작물·행동 기록·아이템을 바꾸지 않는다")
	check(player.get_node("Visual").animation == resting_animation and not player.get_node("WorkIndicator").visible, "불가능한 작업은 애니메이션과 게이지를 시작하지 않는다")
	inv.select_slot(1)
	hover_cell(scene, above_crop)
	check(work.try_start() and inv.selected_slot == 1, "같은 괭이로 다음 포기를 수확")
	work.advance(1.875)
	check(inv.quantity("pea") == 2 and ui.quick_slots[0].get_node("Count").text == "2", "이미 등록된 작물은 첫 슬롯에 합산")
	check(inv.sell({"pea": 1}) and ui.quick_slots[0].get_node("Count").text == "1" and inv.bag_index("pea") == -1, "부분 판매 즉시 등록된 슬롯의 수량만 줄어든다")
	check(inv.sell({"pea": 1}) and inv.slot_item(0) == "" and ui.quick_slots[0].get_node("Count").text == "", "마지막 한 개를 팔면 슬롯과 수량 표시가 함께 비워진다")
	check(inv.add_item("pea") and inv.bag_index("pea") >= 0 and inv.slot_item(0) == "", "소진 후 다시 획득하면 가방으로 들어간다")
	scene.free()
	var wide = load("res://game/main.tscn").instantiate()
	wide.settings = load("res://config/default_settings.tres").duplicate()
	wide.settings.bed_size = Vector2i(5, 3)
	root.add_child(wide)
	var outer: Vector2i = wide.grid.bed_rect.end - Vector2i.ONE
	var worker = wide.get_node("Farm/Player")
	var extended_work = worker.get_node("Tilling")
	worker.configure(wide.grid, 3.0, outer + Vector2i.LEFT)
	extended_work.select_cell(outer)
	check(extended_work.selected_cell == outer and extended_work.try_start(), "5×3 설정에서도 늘어난 바깥쪽 칸에 작업한다")
	extended_work.advance(3.0)
	check(not wide.grid.can_till(outer), "농지 크기를 바꿔도 표시한 바깥 칸에만 경작을 반영한다")
	worker.configure(wide.grid, 3.0, center)
	wide.inventory.select_slot(2)
	wide.grid.till(right)
	worker.diagonal_aim = Vector2i(1, 1)
	worker.refresh_visual()
	check(extended_work.selected_cell == center + Vector2i.ONE and extended_work._action_at(extended_work.selected_cell) == "till", "대각선 목표에서 파종할 수 없으면 같은 목표를 맨손 경작으로 대체")
	check(extended_work.try_start() and extended_work.active_action == "till" and wide.inventory.selected_slot == 2, "대체 경작도 선택한 씨앗 슬롯을 유지")
	extended_work.cancel()
	wide.grid.till(center + Vector2i.ONE)
	worker.diagonal_aim = Vector2i.ZERO
	worker.refresh_visual()
	check(extended_work.selected_cell == center + Vector2i.DOWN and extended_work._action_at(extended_work.selected_cell) == "till", "정면 파종이 불가할 때 정면의 맨손 작업으로 판정")
	hover_cell(wide, right)
	check(extended_work.selected_cell == right, "옆줄도 손이 닿으면 클릭으로 직접 지정할 수 있다")
	wide.free()
	print("작업 대상 검증 %d개, 실패 %d개" % [checks, failures])
	quit(1 if failures else 0)
