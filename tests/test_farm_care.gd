extends SceneTree

const Fixture = preload("res://tests/work_fixture.gd")

const Grid = preload("res://features/farm/farm_grid.gd")
const Work = preload("res://features/tools/tilling.gd")
var checks := 0
var failures := 0
var updates: Array[Vector2i] = []

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func _initialize() -> void:
	preload("res://config/farm_weeds.tres").set("chance_percent", 0) # 이 테스트는 잡초 없는 밭을 사용한다.
	call_deferred("run")

func run() -> void:
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	var player = scene.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var held = player.get_node("HeldItem")
	var body = player.get_node("Visual")
	var dust = player.get_node("HoeDust")
	var ui = scene.get_node("HUD/Inventory")
	var inventory = scene.inventory
	var grid = scene.grid
	grid.events.draw = func(): return 100
	player.set_physics_process(false)
	var cell: Vector2i = player.current_cell
	Fixture.stand_by(player, cell)
	grid.tile_updated.connect(func(changed_cell: Vector2i): updates.append(changed_cell))
	for id in ["fertilizer", "bone_meal", "bat_guano"]:
		check(inventory.quantity(id) == 0 and inventory.bag_index(id) == -1, "비료 초기 보유량 0 · " + id)
	inventory.add_item("fertilizer", 9)
	for action in ["water", "fertilize"]:
		check(not grid.call(action, Vector2i(-1, -1)), "맵 밖 작업 거절")
		check(not grid.call(action, Vector2i(4, 4)), "밭 밖 흙 작업 거절")
		check(not grid.call(action, cell), "경작 전 작업 거절")
	check(not grid.is_watered(cell) and not grid.is_fertilized(cell), "초기에는 마르고 비료 없는 흙이다")
	inventory.select_slot(3)
	check(work.try_start() and work.active_action == "till" and not grid.is_watered(cell), "물뿌리개 선택 중 미경작 칸은 맨손 경작")
	work.cancel()
	inventory.assign_slot(1, "fertilizer")
	inventory.select_slot(1)
	check(work.try_start() and work.active_action == "till" and inventory.quantity("fertilizer") == 9, "경작 전에는 비료를 소비하지 않는다")
	work.cancel()
	check(grid.till(cell), "경작 준비")
	updates.clear()
	check(work.try_start(), "비료 작업 시작")
	player._physics_process(0.5)
	check(work.is_working() and is_equal_approx(work.progress, 0.5), "비료는 1초 작업이다")
	check(player.get_node("WorkIndicator/%Meter").value == 0.5, "비료 반초에 게이지 절반")
	check(not grid.is_fertilized(cell) and inventory.quantity("fertilizer") == 9, "완료 전 지형과 수량 유지")
	for i in range(10):
		check(not work.try_start(), "중복 입력은 기존 작업을 유지한다")
	work.cancel()
	work.advance(100.0)
	check(not grid.is_fertilized(cell) and inventory.quantity("fertilizer") == 9 and updates.is_empty(), "취소 후 늦은 완료와 소비가 없다")
	check(work.try_start(), "비료 재시작")
	inventory.select_slot(3)
	check(work.state == Work.State.CANCELLED, "장비 변경 시 비료 작업 취소")
	work.advance(100.0)
	check(inventory.quantity("fertilizer") == 9, "장비 변경은 비료를 소비하지 않는다")
	check(work.try_start(), "물 주기 시작")
	check(body.animation == &"water_down" and body.sprite_frames.get_animation_speed(body.animation) == 6.0, "물 주기는 1초짜리 전용 잡기·기울이기 자세를 사용한다")
	body.pause()
	body.frame = 3
	check(held.visible and held._working and held._work_frame == 3, "물뿌리개 작업 자세와 본체 프레임 동기화")
	check(not dust.visible, "물 주기는 흙먼지를 만들지 않는다")
	player._physics_process(0.5)
	ui.set_inventory_open(true)
	check(work.state == Work.State.CANCELLED and not grid.is_watered(cell), "가방 열기는 물 주기를 취소한다")
	check(not work.try_start(), "가방이 열렸으면 작업 불가")
	ui.set_inventory_open(false)
	# 실제 Space 입력으로 물 주기를 끝낸다.
	var event := InputEventKey.new()
	event.physical_keycode = KEY_SPACE
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	check(work.is_working() and work.active_action == "water", "Space로 물 주기를 시작한다")
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	player._physics_process(0.5)
	check(player.get_node("WorkIndicator/%Meter").value == 0.5, "급수 반초에 게이지 절반")
	player._physics_process(0.5)
	check(work.state == Work.State.COMPLETED and grid.is_watered(cell) and inventory.progression.farming_xp == 0, "빈 밭 급수는 흙만 적신다")
	check(inventory.quantity("watering_can") == 1 and not grid.is_fertilized(cell), "물뿌리개는 유지되고 비료 상태와 독립적이다")
	check(not work.try_start() and updates == [cell], "이미 젖은 흙은 중복 작업하지 않는다")
	work.advance(100.0)
	check(updates.size() == 1, "완료 상태는 재반영하지 않는다")
	inventory.select_slot(1)
	check(work.try_start(), "젖은 흙에도 비료를 줄 수 있다")
	body.pause()
	body.frame = 3
	check(held.visible and not dust.visible, "비료는 별도 봉투와 알갱이를 표시하고 흙먼지는 숨긴다")
	player._physics_process(1.0)
	check(grid.is_fertilized(cell) and grid.is_watered(cell), "물과 비료 상태가 공존한다")
	check(inventory.quantity("fertilizer") == 8 and ui.quick_slots[1].get_node("Count").text == "8", "비료 완료 시 한 개만 소비하고 UI 갱신")
	check(not work.try_start() and inventory.quantity("fertilizer") == 8, "비료 중복 사용 거절")
	work.advance(100.0)
	check(inventory.quantity("fertilizer") == 8 and updates.size() == 2, "비료 재소비 방지")
	var second: Vector2i = cell + Vector2i.LEFT
	grid.till(second)
	Fixture.stand_by(player, second)
	check(work.try_start(), "두 번째 칸 비료 시작")
	player.position = grid.cell_center(cell)
	player._physics_process(1.0)
	check(work.state == Work.State.CANCELLED and not grid.is_fertilized(second), "외부 위치 변경 시 기존 대상 취소")
	Fixture.stand_by(player, second)
	inventory.consume("fertilizer", 7)
	check(inventory.quantity("fertilizer") == 1 and work.try_start(), "마지막 비료 사용 시작")
	player._physics_process(1.0)
	check(work.state == Work.State.COMPLETED and grid.is_fertilized(second), "마지막 비료도 정상 완료 상태다")
	check(inventory.quantity("fertilizer") == 0 and inventory.slot_item(1).is_empty(), "비료 소진 시 슬롯 해제")
	check(not held.visible and work.tool.tool_name == "맨손" and ui.quick_slots[1].get_node("Count").text.is_empty(), "소진 후 맨손과 UI 동기화")
	inventory.select_slot(3)
	check(grid.plant(second, "spinach_seed"), "비료 준 칸에 시금치 파종")
	var xp_before: int = inventory.progression.farming_xp
	check(work.try_start(), "파종한 칸에 물 주기 시작")
	work.advance(0.5)
	work.cancel()
	work.advance(1.0)
	check(inventory.progression.farming_xp == xp_before and not grid.is_watered(second), "작물 급수 취소 시 경험치 보존")
	check(work.try_start(), "작물 급수 재시작")
	player._physics_process(1.0)
	check(grid.is_watered(second) and grid.is_fertilized(second), "비료 다음 물 주기 순서도 보존")
	check(not work.try_start(), "이미 젖은 작물은 중복 급수 불가")
	work.advance(2.0)
	check(inventory.progression.farming_xp == xp_before + 1 and inventory.progression.history.count("water", "spinach", "planted") == 1, "작물에 물 주기 완료 시 1점만 지급")
	for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var target: Vector2i = cell + Vector2i.UP
		grid.till(target)
		Fixture.stand_by(player, target, direction)
		check(work.try_start(), "방향별 물 주기 시작")
		check(String(body.animation).begins_with("water_") and body.sprite_frames.get_frame_count(body.animation) == 6, "방향별 전용 물 주기 여섯 자세")
		body.pause()
		body.frame = 3
		check(held._direction == [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP].find(direction), "손 아이템 방향 동기화")
		check((held.get_index() < player.get_node("Visual").get_index()) == (direction == Vector2i.UP), "위쪽 작업은 본체 뒤로 그린다")
		work.cancel()
		check(not held._working and String(body.animation).begins_with("idle_"), "취소 시 기울인 물뿌리개와 물줄기가 즉시 정리된다")
	Fixture.stand_by(player, cell + Vector2i.UP)
	inventory.add_item("fertilizer", 1)
	inventory.assign_slot(1, "fertilizer")
	inventory.select_slot(1)
	check(work.try_start(), "비료 수량 외부 변경 전 시작")
	inventory.consume("fertilizer")
	work.advance(100.0)
	check(work.state == Work.State.CANCELLED and not grid.is_fertilized(cell + Vector2i.UP), "작업 중 비료 소진은 지형을 변경하지 않는다")
	inventory.select_slot(3)
	player.is_moving = true
	check(not work.try_start(), "이동 중 물 주기 거절")
	player.is_moving = false
	check(not grid.is_watered(cell + Vector2i.RIGHT) and grid.can_till(cell + Vector2i.RIGHT), "주변 칸은 변경하지 않는다")
	check_grades(scene, cell + Vector2i.RIGHT)
	check_spring_maturity(inventory)
	check_batch_updates()
	check_watering_motion(scene, cell + Vector2i.UP)
	scene.free()
	await process_frame
	await create_timer(0.25).timeout
	print("물·비료 검증: %d개, 실패: %d" % [checks, failures])
	quit(1 if failures else 0)

func check_grades(scene: Node, cell: Vector2i) -> void:
	var grid = scene.grid
	var inv = scene.inventory
	var player = scene.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	Fixture.stand_by(player, cell)
	grid.till(cell)
	inv.money = 210
	for id in ["fertilizer", "bone_meal", "bat_guano"]:
		check(inv.add_item(id, 2), "%s 두 개 준비" % id)
	for sample in [["fertilizer", "bone_meal", 0.90], ["bone_meal", "bat_guano", 0.85], ["bat_guano", "fertilizer", 0.80]]:
		var id: String = sample[0]
		var other: String = sample[1]
		grid.plant(cell, "spinach_seed")
		inv.assign_slot(1, id)
		inv.select_slot(1)
		var stock: int = inv.quantity(id)
		check(work.try_start(), "%s 비료 작업 시작" % id)
		work.advance(0.5)
		inv.assign_slot(1, other)
		work.advance(1.0)
		check(not grid.is_fertilized(cell) and inv.quantity(id) == stock, "작업 중 비료 교체는 효과와 소비를 취소")
		inv.assign_slot(1, id)
		check(work.try_start(), "%s 비료 작업 재시작" % id)
		work.advance(1.0)
		check(grid.is_fertilized(cell) and inv.quantity(id) == stock - 1, "완료 시 선택한 비료만 한 개 소비")
		check(inv.progression.history.count("first_manure_applied") == 0, "폐지한 첫 거름 의뢰 기록 없음")
		inv.assign_slot(1, other)
		var other_stock: int = inv.quantity(other)
		check(not work.try_start() and inv.quantity(other) == other_stock, "다른 등급도 중복 시비 불가")
		grid.advance_growth(120)
		check(grid.growth_stage(cell) == 0, "마른 땅에서는 비료와 무관하게 성장 정지")
		grid.water(cell)
		grid.advance_growth(grid.planted_crop(cell).growth_seconds * sample[2] - 0.25)
		check(not grid.can_harvest(cell), "%s 성숙 직전" % id)
		grid.advance_growth(0.25)
		check(grid.harvest(cell) and grid.can_fertilize(cell) and grid.can_water(cell), "%s 지정 시간에 성숙하고 수확하면 비료와 물 초기화" % id)
	grid.plant(cell, "spinach_seed")
	grid.water(cell)
	grid.advance_growth(grid.planted_crop(cell).growth_seconds - 0.25)
	check(not grid.can_harvest(cell), "다음 작물에 이전 비료 효과가 남지 않는다")
	grid.advance_growth(0.25)
	check(grid.can_harvest(cell), "무비료 시금치는 60초에 성숙한다")

func check_spring_maturity(inventory: RefCounted) -> void:
	var grid := Grid.new(Vector2i(3, 3), 32)
	var cell := Vector2i.ONE
	grid.till(cell)
	var multipliers := {"": 1.0, "fertilizer": 0.9, "bone_meal": 0.85, "bat_guano": 0.8}
	for crop: String in ["spinach", "lettuce", "young_radish", "pea", "scallion", "minari", "cucumber", "autumn_radish", "bomdong", "strawberry", "zucchini", "sweet_potato", "winter_carrot"]:
		grid.season_id = inventory.catalog[crop + "_seed"].crop.seasons[0]
		for feed: String in multipliers:
			grid.remove_crop(cell) # 각 비료에서 첫 수확까지의 시간을 측정한다.
			grid.plant(cell, crop + "_seed")
			if not feed.is_empty():
				grid.fertilize(cell, inventory.catalog[feed])
			grid.water(cell)
			var seconds: float = inventory.catalog[crop + "_seed"].crop.growth_seconds * multipliers[feed]
			grid.advance_growth(seconds - 0.01)
			check(not grid.can_harvest(cell), "%s / %s · %.2f초 직전" % [crop, feed, seconds])
			grid.advance_growth(0.01)
			check(grid.harvest(cell), "%s / %s · %.2f초에 성숙" % [crop, feed, seconds])

func check_batch_updates() -> void:
	var grid := Grid.new(Vector2i(3, 3), 32)
	for cell in [Vector2i.ZERO, Vector2i.ONE]:
		grid.till(cell)
		grid.plant(cell, "spinach_seed")
	var cells: Array[Vector2i] = []
	var batches: Array[int] = []
	grid.tile_updated.connect(func(cell: Vector2i): cells.append(cell))
	grid.tiles_changed.connect(func(): batches.append(cells.size()))
	grid.set_raining(true)
	grid.set_raining(true)
	check(batches == [2] and cells.has(Vector2i.ZERO) and cells.has(Vector2i.ONE), "비가 오면 두 칸 급수 후 한 번만 작업 대상 갱신")
	grid.advance_growth(60.0)
	grid.advance_growth(1.0)
	check(batches == [2, 4] and grid.can_harvest(Vector2i.ZERO) and grid.can_harvest(Vector2i.ONE), "동시 성장 후 한 번만 갱신하고 변화가 없으면 생략")

func check_watering_motion(scene: Node, target: Vector2i) -> void:
	scene.inventory.select_slot(3)
	var player = scene.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var body = player.get_node("Visual")
	var splash = player.get_node("HeldItem/WaterSplash")
	var view = scene.get_node("Farm/FarmView")
	var grid = scene.grid
	grid.events.draw = func(): return 100
	check(grid.plant(target, "lettuce_seed") and grid.water(target), "재수확 상추 준비")
	grid.advance_growth(600.0)
	check(grid.harvest(target) and grid.visual_stage(target) > 0, "첫 수확 뒤 잎과 줄기를 남긴다")
	for direction in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		Fixture.stand_by(player, target, direction)
		check(work.try_start() and work.active_action == "water", "재수확 작물에 물 주기")
		body.set_frame_and_progress(3, 0.5)
		player.refresh_visual()
		var held = player.get_node("HeldItem")
		var tip: Vector2 = held.to_global(splash.SPOUTS[held._direction][1] - scene.inventory.catalog.watering_can.work_foot)
		var flow: Vector2 = splash.global_position - tip
		check(flow.dot(Vector2(direction)) > 0, "가까운 칸에서도 물이 주둥이 앞쪽으로 나간다")
		check(is_zero_approx(splash.global_rotation), "물뿌리개를 기울여도 물방울은 지면 기준으로 낙하한다")
		var contact: Vector2 = view.to_local(splash.global_position)
		check(splash.is_visible_in_tree() and grid.cell_at(contact) == target, "물줄기는 작업 칸에 닿는다")
		check(splash._drops[0].visible and splash._drops[-1].visible, "물줄기와 튀는 방울을 함께 표시")
		check(view._water_cell == target and absf(view._water_angle) > 0.05, "잎이 물줄기에 기울어진다")
		work.cancel()
		check(is_zero_approx(held.rotation), "작업 취소 후 손에 든 물뿌리개 각도 복원")
		check(not splash.visible and view._water_angle == 0.0 and not grid.is_watered(target), "취소 시 작물과 흙 원상 복구")
