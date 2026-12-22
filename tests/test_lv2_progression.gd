extends SceneTree

const Fixture := preload("res://tests/work_fixture.gd")
const SETTINGS := preload("res://config/initial_inventory.tres")

var checks := 0
var failures := 0
var serial := 0
var capture_regions := {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	preload("res://config/farm_weeds.tres").set("chance_percent", 0) # 이 테스트는 잡초 없는 밭을 사용한다.
	call_deferred("run")

func new_game() -> Node:
	serial += 1
	var game = preload("res://game/main.tscn").instantiate()
	game.save_path = "user://test-lv2-%d-%d.save" % [OS.get_process_id(), serial]
	game.legacy_calendar_path = game.save_path + ".legacy"
	root.add_child(game)
	game._save_enabled = false
	game.grid.events.draw = func(): return 100
	game.set_process(false)
	game.get_node("Farm/Player").set_physics_process(false)
	return game

func tap(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func use_tool(game: Node, cell: Vector2i, action: String, seconds: float) -> void:
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	Fixture.stand_by(player, cell)
	tap(KEY_SPACE)
	check(work.is_working() and work.active_action == action, "Space로 작업 시작 · " + action)
	player._physics_process(seconds)
	check(work.state == work.State.COMPLETED, "작업 완료 · " + action)

func harvest_with_tool(game: Node, cell: Vector2i, duration: float) -> String:
	var id: String = game.grid.harvest_id(cell)
	var before: int = game.inventory.quantity(id)
	use_tool(game, cell, "harvest", duration)
	check(game.inventory.quantity(id) == before + 1, "매 수확 성공 시 한 개 지급")
	return id

func capture(game: Node, name: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args():
		return
	var directory := OS.get_environment("TF_REPEAT_HARVEST_FRAMES")
	if directory.is_empty():
		directory = "res://assets/previews/repeat_harvest"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory) if directory.begins_with("res://") else directory)
	game._process(0.0)
	await create_timer(0.6).timeout
	await process_frame
	await RenderingServer.frame_post_draw
	RenderingServer.force_draw(false)
	var image := root.get_texture().get_image()
	var cell: Vector2i = game.get_node("Farm/Player/Tilling").selected_cell
	var center: Vector2 = game.get_node("Farm/FarmView").get_global_transform_with_canvas() * game.grid.cell_center(cell)
	capture_regions[name] = image.get_region(Rect2i(Vector2i(center.round()) - Vector2i(32, 32), Vector2i(64, 64)))
	check(image.save_png(directory.path_join(name + ".png")) == OK, "반복 수확 화면 캡처 · " + name)

func check_crop_data(game: Node) -> void:
	var inventory = game.inventory
	var expected := {
		"pea": ["spring", 2, 80, 72, 85, 35, 4],
		"chives": ["spring", 3, 72, 49, 85, 35, 3],
		"eggplant": ["summer", 2, 64, 60, 90, 35, 3],
		"cherry_tomato": ["summer", 3, 72, 49, 85, 35, 4],
		"broccoli": ["autumn", 2, 64, 60, 90, 35, 4],
		"red_chard": ["autumn", 3, 72, 49, 85, 35, 3],
		"winter_leek": ["winter", 2, 64, 60, 90, 35, 4],
		"kale": ["winter", 3, 72, 49, 85, 35, 3],
	}
	var season_count := {}
	inventory.money = 2000
	inventory.progression.levels.farming = 4
	inventory.progression.changed.emit()
	for id: String in expected:
		var row: Array = expected[id]
		var seed_id := id + "_seed"
		var seed: Resource = inventory.catalog[seed_id]
		var crop: Resource = seed.crop
		check(crop.seasons.size() == 1 and crop.seasons[0] == row[0], id + " 파종 계절")
		check(crop.harvests_per_plant == row[1] and seed.buy_price == row[2] and crop.produce_sell_price == row[3], id + " 회차·씨앗값·회당 판매가")
		check(crop.growth_seconds == row[4] and crop.regrowth_seconds == row[5] and inventory.required_level(seed_id) == row[6], id + " 첫 성장·재성장·해금 레벨")
		check(crop.stages.get_width() >= (5 + 3 * (crop.harvests_per_plant - 1)) * crop.stages.get_height(), id + " 재성숙까지 모든 프레임 연결")
		check(inventory.catalog[String(crop.rare_id)].sell_price == row[3] * 2, id + " 희귀 판매가")
		season_count[row[0]] = int(season_count.get(row[0], 0)) + 1
		preload("res://tests/work_fixture.gd").advance_to_season(game, row[0])
		check(inventory.purchase(seed_id), id + " Lv.4 씨앗 구매")
	preload("res://tests/work_fixture.gd").advance_to_season(game, "spring")
	check(season_count == {"spring": 2, "summer": 2, "autumn": 2, "winter": 2}, "Lv.3·4 계절별 두 작물, 총 8종")
	check(inventory.catalog.pea_seed.crop.min_harvest_grade == 2 and inventory.catalog.chives_seed.crop.min_harvest_grade == 0, "완두콩 괭이 조건 유지, 신규 작물 맨손 수확")
	check(not inventory.can_purchase("felling_axe") and not inventory.can_purchase("recipe_felling_axe"), "벌목용 도끼의 새 해금·구매 보류")

func check_pea_cycles(game: Node) -> void:
	var grid = game.grid
	var inventory = game.inventory
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var cell: Vector2i = grid.bed_rect.position
	grid.season_id = "spring"
	grid.rarity_rules = grid.rarity_rules.duplicate(true)
	grid.rarity_rules.unfertilized_percent = 0
	check(grid.till(cell), "완두콩 경작지 준비")
	var seeds: int = inventory.quantity("pea_seed")
	inventory.assign_slot(0, "pea_seed")
	use_tool(game, cell, "plant", 1.0)
	check(inventory.quantity("pea_seed") == seeds - 1, "처음 파종할 때만 씨앗 소비")
	inventory.select_slot(3)
	use_tool(game, cell, "water", 1.0)
	grid.advance_growth(85)
	Fixture.stand_by(player, cell)
	inventory.add_item("mattock")
	inventory.assign_slot(0, "mattock")
	inventory.select_slot(0)
	work.select_cell(cell)
	check(grid.can_harvest(cell) and not grid.is_rare(cell) and grid.harvest_id(cell) == "pea", "첫 성숙 때 회차별 희귀 결과 판정")
	check(work.action_hint().contains("2회 중 1회째 수확 가능"), "필드 안내에 첫 회차 표시")
	await capture(game, "pea_first_mature")
	var previous_count: int = inventory.progression.history.count("harvest")
	var produce: String = harvest_with_tool(game, cell, 1.875)
	check(produce == "pea" and grid.planted_seed(cell) == "pea_seed" and grid.harvest_count(cell) == 1, "중간 수확은 작물·뿌리를 남김")
	check(not grid.is_watered(cell) and grid.can_water(cell) and grid.visual_stage(cell) == 5, "중간 수확 뒤 급수 필요 상태와 밑동 표시")
	check(inventory.progression.history.count("harvest") == previous_count + 1, "수확 성공마다 행동 한 건 기록")
	await capture(game, "pea_after_first_harvest")
	work.select_cell(cell)
	check(work.action_hint().contains("물을 주면 다시 자라요"), "중간 수확 직후 다음 행동 안내")
	var saved: Dictionary = grid.snapshot()
	var reopened := new_game()
	check(reopened.grid.restore_snapshot(saved, reopened.inventory.catalog), "중간 수확 저장 데이터 복원")
	check(reopened.grid.harvest_count(cell) == 1 and not reopened.grid.is_watered(cell) and reopened.grid.visual_stage(cell) == 5, "재접속 후 남은 회차·급수·밑동 상태 보존")
	reopened.free()
	inventory.select_slot(3)
	use_tool(game, cell, "water", 1.0)
	grid.advance_growth(17.5)
	check(grid.visual_stage(cell) == 6 and not game.get_node("Farm/FarmView")._ripe_glints.has(cell), "재성장 전용 원화 · 반짝임 없음")
	await capture(game, "pea_regrowing")
	grid.advance_growth(17.49)
	check(not grid.can_harvest(cell), "재성장 35초 직전")
	grid.advance_growth(0.01)
	check(grid.can_harvest(cell) and grid.visual_stage(cell) == 7, "두 번째 성숙·희귀 재판정·다 자란 덩굴 표시")
	inventory.select_slot(0)
	await capture(game, "pea_second_mature")
	work.select_cell(cell)
	var second_count: int = inventory.progression.history.count("harvest")
	var second := harvest_with_tool(game, cell, 1.875)
	check(second == "pea" and grid.planted_crop(cell) == null and inventory.quantity("pea") == 2, "완두콩 두 번째 수확 후 포기 제거")
	check(inventory.progression.history.count("harvest") == second_count + 1 and second_count == previous_count + 1, "두 번째 수확 한 건, 중간 급수로 수확 횟수 보존")

func check_three_harvest_crop(game: Node) -> void:
	var grid = game.grid
	var inventory = game.inventory
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var cell: Vector2i = grid.bed_rect.position + Vector2i.RIGHT
	game.calendar.advance(game.calendar.DAY_SECONDS * game.calendar.DAYS_PER_SEASON)
	game.get_node("HUD/Calendar").present(game.calendar)
	check(grid.season_id == "summer" and grid.till(cell), "방울토마토 여름 밭")
	inventory.assign_slot(0, "cherry_tomato_seed")
	inventory.progression.levels.farming = 1
	Fixture.stand_by(player, cell)
	tap(KEY_SPACE)
	check(not work.is_working() and inventory.quantity("cherry_tomato_seed") == 1 and work.action_hint().contains("농사 Lv.4"), "획득한 신규 씨앗도 Lv.1에는 심을 수 없음")
	inventory.progression.levels.farming = 4
	use_tool(game, cell, "plant", 1.0)
	check(inventory.quantity("cherry_tomato_seed") == 0, "씨앗 하나로 세 회차 시작")
	for cycle in 3:
		inventory.select_slot(3)
		use_tool(game, cell, "water", 1.0)
		var seconds: int = grid.current_growth_seconds(cell)
		grid.advance_growth(seconds * 0.5)
		if cycle == 1:
			check(grid.visual_stage(cell) == 6, "방울토마토 초록 송이 재성장")
			await capture(game, "cherry_tomato_regrowing")
		grid.advance_growth(seconds * 0.5)
		inventory.select_slot(0)
		check(inventory.selected_id().is_empty() and grid.can_harvest(cell), "맨손 수확 가능")
		check(grid.harvest_count(cell) == cycle and grid.visual_stage(cell) == [4, 7, 10][cycle], "회차별 성숙 프레임")
		if cycle == 0:
			await capture(game, "cherry_tomato_first_mature")
		elif cycle == 1:
			await capture(game, "cherry_tomato_second_mature")
		var records_before: int = inventory.progression.history.count("harvest")
		var id := harvest_with_tool(game, cell, 3.0)
		check(id == "cherry_tomato" and inventory.progression.history.count("harvest") == records_before + 1, "회당 수확물과 행동 기록")
		if cycle < 2:
			check(grid.planted_crop(cell) != null and not grid.is_watered(cell) and grid.visual_stage(cell) == [5, 8][cycle], "수확한 줄기는 다시 물 주기 전까지 대기")
			if cycle == 0:
				await capture(game, "cherry_tomato_after_first_harvest")
			if cycle == 1:
				game.calendar.advance(game.calendar.DAY_SECONDS * game.calendar.DAYS_PER_SEASON)
				check(grid.season_id == "autumn", "마지막 회차는 가을에 재배")
		else:
			check(grid.planted_crop(cell) == null and grid.can_plant(cell), "마지막 수확 뒤 빈 경작지")
	check(inventory.quantity("cherry_tomato") == 3, "씨앗 하나로 수확물 세 개")

func compare_captures() -> void:
	if capture_regions.is_empty():
		return
	var directory := OS.get_environment("TF_REPEAT_HARVEST_FRAMES")
	if directory.is_empty():
		directory = "res://assets/previews/repeat_harvest"
	for crop in ["pea", "cherry_tomato"]:
		var comparison := Image.create_empty(256, 64, false, Image.FORMAT_RGBA8)
		var i := 0
		for stage in ["first_mature", "after_first_harvest", "regrowing", "second_mature"]:
			var region: Image = capture_regions[crop + "_" + stage]
			region.convert(Image.FORMAT_RGBA8)
			comparison.blit_rect(region, Rect2i(0, 0, 64, 64), Vector2i(64 * i, 0))
			i += 1
		comparison.resize(512, 128, Image.INTERPOLATE_NEAREST)
		check(comparison.save_png(directory.path_join(crop + "_comparison.png")) == OK, "실제 화면 작물 영역 비교")

func click(control: Control) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = control.get_global_rect().get_center()
		event.pressed = pressed
		root.push_input(event, true)

func check_forest_bag(game: Node) -> void:
	var inv = game.inventory
	var player = game.get_node("Farm/Player")
	var bag = game.get_node("HUD/Inventory")
	player.position = game.grid.cell_center(game.grid.home.end + Vector2i(4, 4))
	inv.progression.restore({"levels": {"foraging": 2, "logging": 2}})
	check(inv.add_item("twig", 5) and inv.add_item("wood", 100), "숲에서 재료 소지")
	var before: Dictionary = inv.progression.snapshot()
	var funds: int = inv.money
	tap(KEY_I)
	await process_frame
	var button: Button = bag.get_node("%ConvertItem")
	click(bag.bag_slots[inv.bag_index("twig")])
	check(not button.is_visible_in_tree(), "채집 Lv.2에도 나뭇가지 가방 버튼 숨김")
	click(bag.bag_slots[inv.bag_index("wood")])
	await process_frame
	check(button.is_visible_in_tree() and not button.disabled, "가방에서 목재 묶기 가능")
	click(button)
	check(inv.quantity("wood") == 0 and inv.quantity("log_pile") == 1, "숲에서 통나무 더미로 묶기")
	var index: int = inv.bag_index("log_pile")
	if index >= 0:
		click(bag.bag_slots[index])
		await process_frame
		click(button)
	check(inv.quantity("wood") == 100 and inv.quantity("log_pile") == 0, "같은 가방에서 목재 전량 풀기")
	tap(KEY_I)
	check(inv.progression.snapshot() == before and inv.money == funds, "묶고 풀어도 돈과 행동 기록 보존")

func check_seasonal_logging() -> void:
	for season in preload("res://config/season_catalog.gd").SEASONS:
		var game := new_game()
		var inv = game.inventory
		var grid = game.grid
		var player = game.get_node("Farm/Player")
		var view = game.get_node("Farm/FarmView")
		grid.season_id = season.id
		view.set_season(season.id)
		inv.add_item("axe")
		inv.assign_slot(0, "axe")
		inv.select_slot(0)
		for texture: Texture2D in [view.art.trees, view.art.cherry_trees]:
			var cut := false
			for cell: Vector2i in grid.tree_feet.keys():
				if view.art.tree_texture(cell - grid.home.position) != texture:
					continue
				player.position = grid.tree_feet[cell] + Vector2.LEFT * grid.tile_size * 0.8
				player.facing = Vector2i.RIGHT
				var work = player.get_node("Tilling")
				work.select_cell(cell)
				if not work.try_start():
					continue
				var wood: int = inv.quantity("wood")
				work.advance(5.0)
				cut = inv.quantity("wood") == wood + 3 and grid.felled_cells.has(cell)
				break
			check(cut and inv.progression.level("logging") == 1, season.label + "의 수종별 Lv.1 손도끼 벌목")
		await Fixture.finish_scene(game)

func check_logging_clock(game: Node) -> void:
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var inv = game.inventory
	inv.progression.record_action("craft", "axe")
	inv.add_item("axe")
	inv.assign_slot(0, "axe")
	inv.select_slot(0)
	player.set_physics_process(true)
	await create_timer(0.3).timeout
	for seconds: int in [5, 4]:
		var target: Vector2i = game.grid.tree_feet.keys()[0]
		player.position = game.grid.tree_feet[target] + Vector2.LEFT * game.grid.tile_size * 0.8
		player.facing = Vector2i.RIGHT
		work.select_cell(target)
		var wood: int = inv.quantity("wood")
		await physics_frame
		var start := Time.get_ticks_usec()
		tap(KEY_SPACE)
		check(work.is_working() and work._duration == seconds, "장착 중인 손도끼로 벌목 시작")
		while work.is_working() and Time.get_ticks_usec() - start < 8000000:
			await physics_frame
		var elapsed := (Time.get_ticks_usec() - start) / 1000000.0
		print("손도끼 %d초 작업의 실측 %.3f초" % [seconds, elapsed])
		check(work.state == work.State.COMPLETED and inv.quantity("wood") == wood + 3, "벌목 완료와 목재 3개")
		check(inv.progression.level("logging") == 1 and inv.selected_id() == "axe", "장작 실습 전에는 벌목 Lv.1과 손도끼 유지")
	player.set_physics_process(false)

func run() -> void:
	root.size = Vector2i(704, 448)
	var game := new_game()
	await process_frame
	check_crop_data(game)
	await check_pea_cycles(game)
	await check_three_harvest_crop(game)
	compare_captures()
	await check_forest_bag(game)
	await check_seasonal_logging()
	if "--realtime" in OS.get_cmdline_user_args():
		await check_logging_clock(game)
	await Fixture.finish_scene(game)
	print("숙련도 Lv.2 농사·채집·벌목 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
