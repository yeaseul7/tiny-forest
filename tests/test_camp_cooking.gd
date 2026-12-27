extends "res://tests/test_firewood_lesson.gd"

func check_fire_audio(game: Node, cell: Vector2i, cooking: bool, message: String) -> void:
	var world := game.get_node("Farm/Chests")
	world._process(0.0)
	var fire = world.fire_sprites[cell]
	var sound: AudioStreamPlayer = fire.crackle
	check(sound.playing and sound.stream == (fire.COOKING_SOUND if cooking else fire.FIRE_SOUND), message)

func press(button: Button) -> void:
	await process_frame
	click(button.get_global_rect().get_center())
	await process_frame

func run() -> void:
	root.size = Vector2i(704, 448)
	capture = "--capture" in OS.get_cmdline_user_args()
	var game = await open_farm()
	game.set_process(false)
	Fixture.finish_first_greeting(game)
	var inv = game.inventory
	var player = game.get_node("Farm/Player")
	var grid = game.grid
	var ui = game.get_node("HUD/Cooking")
	var target: Vector2i = grid.cabin_lot.position + Vector2i(2, 3)
	var standing: Vector2i = target + Vector2i.LEFT
	grid.forage.erase(target)
	player.position = grid.cell_center(standing)
	player.facing = Vector2i.RIGHT
	player.get_node("Tilling").clear_mouse_target()
	inv.select_slot(9)
	inv.add_item("campfire")
	inv.add_item("split_firewood", 4)
	check(grid.place_block(target, standing, inv) == false, "맨손 설치 거절")
	inv.assign_slot(1, "campfire")
	inv.select_slot(1)
	check(grid.place_block(target, standing, inv), "텐트 앞 모닥불 배치")
	inv.select_slot(9)
	var basic := 0
	for id in ui.slots:
		var dish = inv.catalog[id]
		if dish.unlocked(inv):
			basic += 1
			inv.add_item(dish.ingredient, 3, dish.ingredient)
	check(basic == 6, "기본 구이 6종")
	game.calendar.played_seconds = 680
	game._process(0.0)
	player.refresh_visual()
	if capture:
		key(KEY_I)
		await shot(game, "bag-reference")
		key(KEY_I)
	key(KEY_SPACE)
	check(grid.campfires.get(target) == 300.0, "최초 Space 점화")
	check_fire_audio(game, target, false, "점화만 하면 기존 불소리")
	grid.advance_campfires(78)
	key(KEY_SPACE)
	check(ui.visible and ui.get_node("Menu").visible and player.crafting_open, "불 옆 Space 메뉴 열기")
	if not ui.visible:
		quit(1)
		return
	await shot(game, "cook-menu")
	await process_frame
	await process_frame
	key(KEY_RIGHT)
	await process_frame
	key(KEY_ENTER)
	await process_frame
	check(ui.selected and ui.slots[ui.selected.id].has_focus() and ui.visible, "키보드로 요리 선택")
	key(KEY_ESCAPE)
	check(not ui.visible and not player.crafting_open, "Esc로 모닥불 닫기")
	key(KEY_SPACE)
	check(ui.visible and ui.get_node("%Slots").visible, "한 번에 연료와 조리법 표시")
	await press(ui.slots.roast_sweet_potato)
	check(ui.selected.id == "roast_sweet_potato" and ui.get_node("%Gain").text == "+30", "군고구마 선택과 회복량")
	check(not ui.slots.roast_spinach.get_node("Slot/Lock").visible, "기본 조리법 잠금 표시 없음")
	await shot(game, "cook-ui")
	if "--languages" in OS.get_cmdline_user_args():
		await check_layout(game, ui)
	await press(ui.get_node("%Start"))
	check(not ui.visible and not player.crafting_open and inv.quantity("sweet_potato") == 2 and grid.meals.has(target), "시작과 동시에 조작 복귀 및 재료 1개 사용")
	if not grid.meals.has(target):
		quit(1)
		return
	check(not grid.start_cooking(target, "roast_spinach", inv), "동시 조리 차단")
	check_fire_audio(game, target, true, "조리 시작 시 전용 소리로 전환")
	var fire = game.get_node("Farm/Chests").fire_sprites[target]
	check(fire.COOKING_SOUND.loop, "긴 요리도 조리음 반복")
	var playback = fire.crackle.get_stream_playback()
	check_fire_audio(game, target, true, "조리 중 소리 유지")
	check(fire.crackle.get_stream_playback() == playback, "화면 갱신으로 재생 위치 초기화 방지")
	playback = null
	fire.set_audible(false, 180.0)
	check(not fire.crackle.playing, "가청 범위 밖에서는 조리음 정지")
	check_fire_audio(game, target, true, "가까이 돌아오면 조리음 재개")
	player.stamina.restore(40)
	player.get_node("Tilling").clear_mouse_target()
	player.refresh_visual()
	key(KEY_SPACE)
	check(ui.visible and ui.get_node("%Cancel").visible, "조리 중 관리 메뉴")
	await press(ui.get_node("%Rest"))
	game._process(6.0)
	check(player.by_fire and player.stamina.current == 76 and grid.meals[target].elapsed == 6.0, "조리와 휴식 병행")
	await shot(game, "cook-rest")
	var pose = player.get_node("CookingPose")
	player.refresh_visual()
	check(pose.visible and pose.flip_h, "오른쪽 불을 향해 꼬치 들기")
	player.position = grid.cell_center(target + Vector2i.RIGHT)
	player.refresh_visual()
	check(pose.visible and not pose.flip_h, "왼쪽 불을 향해 꼬치 들기")
	player.position = grid.cell_center(standing)
	player.refresh_visual()
	key(KEY_SPACE)
	var work = player.get_node("Tilling")
	var plot = grid.bed_rect.get_center()
	Fixture.stand_by(player, plot)
	check(work.try_start(), "조리 중 밭 경작 시작")
	work.advance(3.1)
	game._process(3.1)
	check(not grid.can_till(plot) and is_equal_approx(grid.meals[target].elapsed, 9.1), "경작과 조리 동시 진행")
	await shot(game, "cook-away")
	grid.set_raining(true)
	grid.advance_campfires(15)
	check(is_equal_approx(grid.meals[target].elapsed, 9.1) and grid.campfires[target] == 0, "비로 중단")
	game.get_node("Farm/Chests")._process(0.0)
	check(not fire.crackle.playing, "비로 소화되면 조리음 정지")
	check(not grid.remove_structure("campfire", target, inv, true), "조리 중 회수 금지")
	grid.set_raining(false)
	player.position = grid.cell_center(standing)
	player.facing = Vector2i.RIGHT
	work.clear_mouse_target()
	player.refresh_visual()
	key(KEY_SPACE)
	check(ui.visible, "꺼진 화로의 요리 관리")
	await press(ui.get_node("%Toggle"))
	check(grid.campfires[target] > 0 and not ui.visible, "메뉴에서 재점화")
	check_fire_audio(game, target, true, "재점화하면 조리음 재개")
	check(game._save_game(), "요리 저장")
	game = await open_farm()
	game.set_process(false)
	inv = game.inventory
	grid = game.grid
	player = game.get_node("Farm/Player")
	ui = game.get_node("HUD/Cooking")
	check(grid.meals.has(target) and is_equal_approx(grid.meals[target].elapsed, 9.1), "진행률 및 재료 복원")
	if not grid.meals.has(target):
		quit(1)
		return
	check_fire_audio(game, target, true, "저장한 요리의 조리음 복원")
	grid.advance_campfires(5.8)
	check(not grid.take_meal(target, inv, false), "완료 전 수령 불가")
	grid.advance_campfires(0.11)
	check(grid.meals[target].ready and not grid.take_meal(target, inv, true), "완료 순간 취소 거절")
	game._process(0.0)
	check_fire_audio(game, target, false, "완성되면 기존 불소리로 복귀")
	await shot(game, "cook-ready")
	check(player.get_node("Visual").visible and not player.get_node("CookingPose").visible, "조리 자세 종료")
	player.get_node("Tilling").clear_mouse_target()
	player.refresh_visual()
	key(KEY_SPACE)
	check(ui.visible and ui.get_node("%Recipes").text == tr("가져가기"), "완료 메뉴")
	await press(ui.get_node("%Recipes"))
	check(inv.quantity("roast_sweet_potato") == 1 and not grid.take_meal(target, inv, false), "메뉴 수령 및 중복 방지")
	player.stamina.restore(90)
	check(inv.eat("roast_sweet_potato", player.stamina) and player.stamina.current == 100, "섭취 시 상한 100")
	check_recipes(grid, inv, player, target)
	check_parallel(grid, inv, target)
	game = await check_charcoal(game, target)
	await Fixture.finish_scene(game)
	clean_files()
	print("모닥불 요리 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func check_charcoal(game, target: Vector2i):
	var grid = game.grid
	var inv = game.inventory
	var ui = game.get_node("HUD/Cooking")
	var player = game.get_node("Farm/Player")
	grid.campfires.erase(target + Vector2i.DOWN)
	inv.add_item("split_firewood", 4)
	inv.add_item("charcoal", 5)
	inv.add_item("sweet_potato", 3)
	inv.assign_slot(7, "charcoal")
	inv.select_slot(7)
	player.get_node("Tilling").clear_mouse_target()
	player.refresh_visual()
	key(KEY_SPACE)
	check(grid.current_fuel(target) == "charcoal" and grid.campfires[target] == 900.0 and inv.quantity("charcoal") == 4, "숯을 들고 Space로 점화")
	inv.select_slot(9)
	if not grid.campfires[target]:
		return game
	game._process(0.0)
	await shot(game, "coal-field")
	ui.open(target)
	await shot(game, "coal-idle")
	await press(ui.slots.roast_sweet_potato)
	check(ui.get_node("%Seconds").text == tr("%s초") % "12", "숯불 군고구마 12초")
	await shot(game, "coal-recipe")
	ui.close()
	grid.advance_campfires(878)
	grid.add_fuel(target, inv, "split_firewood")
	check(grid.start_cooking(target, "roast_sweet_potato", inv), "숯에서 장작으로 바뀌는 조리")
	grid.advance_campfires(12)
	check(grid.meals[target].ready and grid.meals[target].remaining == 35.0, "남은 숯 10초와 장작 25초로 가열 예측")
	grid.advance_campfires(11)
	check(grid.current_fuel(target) == "split_firewood" and grid.meals[target].remaining == 24.0, "열 누적 유지와 장작 복귀")
	grid.take_meal(target, inv, false)
	grid.advance_campfires(297)
	ui.open(target)
	await press(ui.get_node("%Coal/Add"))
	check(ui.visible and ui.get_node("%Next/Tool").texture == inv.catalog.charcoal.icon, "연료를 더하면 창을 유지하고 다음 연료를 즉시 표시")
	await press(ui.get_node("%Wood/Add"))
	check(grid.campfires[target] == 1202.0 and grid.current_fuel(target) == "split_firewood", "메뉴에서 숯과 장작 추가 후 장작 우선")
	check(ui.get_node("%Later/Tool").texture == inv.catalog.split_firewood.icon, "세 번째 연료도 투입 순서대로 표시")
	await shot(game, "coal-menu")
	if capture:
		root.size = Vector2i(1408, 896)
		await shot(game, "coal-large")
		root.size = Vector2i(704, 448)
		await process_frame
	if "--languages" in OS.get_cmdline_user_args():
		await check_fuel_layout(game, ui)
	ui.close()
	check(grid.start_cooking(target, "roast_sweet_potato", inv), "장작 2초 뒤 숯으로 조리")
	check(game._save_game(), "혼합 연료 및 조리 저장")
	game = await open_farm()
	game.set_process(false)
	grid = game.grid
	inv = game.inventory
	ui = game.get_node("HUD/Cooking")
	check(grid.fuel_queues.get(target, []).size() == 3 and grid.meals.has(target), "연료 세 구간과 요리 복원")
	if not grid.meals.has(target):
		return game
	grid.advance_campfires(6)
	check(grid.current_fuel(target) == "charcoal" and grid.meals[target].elapsed == 7.0, "장작 2초와 숯 4초를 나눠 계산")
	ui.open(target)
	await shot(game, "coal-cooking")
	check(ui.get_node("%Next/Tool").texture == inv.catalog.split_firewood.icon and ui.get_node("%Heat").value == 7, "다음 연료와 조리 게이지 표시")
	grid.advance_campfires(6.4)
	check(grid.meals[target].ready and grid.meals[target].remaining == 60.0, "연료 전환 시점까지 반영해 12.4초에 완성")
	grid.advance_campfires(50)
	await shot(game, "coal-warning")
	if "--languages" in OS.get_cmdline_user_args():
		await check_fuel_layout(game, ui)
	check(grid.meals[target].stage == grid.Meal.Stage.WARNING, "숯불 마지막 10초 경고")
	grid.advance_campfires(10)
	check(grid.meals[target].burnt, "숯불 완성 60초 뒤 탐")
	ui.close()
	grid.advance_campfires(829.6)
	check(grid.current_fuel(target) == "split_firewood" and is_equal_approx(grid.campfires[target], 300.0), "마지막 장작 전환")
	for i in 2:
		grid.add_fuel(target, inv, "charcoal")
	check(grid.fuel_queues[target].size() == 2 and grid.fuel_queues[target][1].seconds == 1800, "연속 숯 합치기")
	ui.open(target)
	check(ui.get_node("%Next/Tool").texture == inv.catalog.charcoal.icon and ui.get_node("%Later/Tool").texture == inv.catalog.charcoal.icon, "같은 연료도 한 칸에 한 개씩 대기")
	ui.close()
	check(not grid._valid_fuel_queue(grid.fuel_queues[target], 300.0), "저장된 연료 합계 불일치 거절")
	grid.set_raining(true)
	grid.advance_campfires(1)
	check(grid.current_fuel(target).is_empty() and not grid.fuel_queues.has(target), "비에 대기 연료까지 소화")
	grid.set_raining(false)
	grid.discard_burnt(target, inv)
	grid.add_fuel(target, inv, "charcoal")
	grid.add_fuel(target, inv, "split_firewood")
	check(game._save_game(), "음식 없는 화로 저장")
	game = await open_farm()
	game.set_process(false)
	grid = game.grid
	check(not grid.meals.has(target) and grid.current_fuel(target) == "charcoal" and grid.campfires[target] == 1200.0, "조리 전에도 연료 순서 복원")
	grid.tend_fire(target, game.inventory)
	check(not grid.fuel_queues.has(target) and grid.campfires[target] == 0, "직접 소화하면 전체 연료 제거")
	return game

func check_fuel_layout(game, ui) -> void:
	var controls = game.get_node("HUD/Controls")
	var original := TranslationServer.get_locale()
	var scale_index: int = controls._scale_index
	for lang in ["en", "ja", "zh_CN", "ko"]:
		TranslationServer.set_locale(lang)
		root.size = Vector2i(512, 336)
		controls._scale_index = 4
		controls._apply_scale()
		await process_frame
		await process_frame
		var panel: Rect2 = ui.get_node("Menu").get_global_rect()
		check(root.get_visible_rect().encloses(panel) and panel.grow(-6).encloses(ui.get_node("Menu/Choices").get_global_rect()), lang + " 혼합 연료 메뉴 여백 유지")
		await shot(game, ("coal-ready-" if ui.get_node("%Flow").visible else "coal-order-") + lang)
	TranslationServer.set_locale(original)
	root.size = Vector2i(704, 448)
	controls._scale_index = scale_index
	controls._apply_scale()
	await process_frame

func check_recipes(grid, inv, player, target: Vector2i) -> void:
	var recipes := {"spinach": [5,12], "young_radish": [7,16], "zucchini": [10,23], "autumn_radish": [8,18], "sweet_potato": [15,30], "winter_carrot": [10,24]}
	for id in recipes:
		var dish: String = "roast_" + id
		var before: int = inv.quantity(id)
		check(grid.start_cooking(target, dish, inv) and inv.quantity(id) == before - 1, id + " 재료")
		grid.advance_campfires(recipes[id][0] - 0.1)
		check(not grid.meals[target].ready, id + " 완료 전")
		grid.advance_campfires(0.11)
		check(grid.take_meal(target, inv, false) and inv.quantity(dish) == 1, id + " 완료 후 수령")
		player.stamina.restore()
		check(not inv.eat(dish, player.stamina), id + " 최대 체력 소비 방지")
		player.stamina.restore(0)
		check(inv.eat(dish, player.stamina) and player.stamina.current == recipes[id][1], id + " 섭취")
	check(grid.start_cooking(target, "roast_spinach", inv), "취소 준비")
	check(grid.take_meal(target, inv, true) and not grid.take_meal(target, inv, true) and inv.quantity("spinach") == 2, "취소 한 번만 반환")
	inv.add_item("red_spinach")
	inv.remove_item("spinach", 2)
	check(not grid.start_cooking(target, "roast_spinach", inv) and inv.quantity("red_spinach") == 1, "희귀 재료 보호")
	grid.campfires[target] = 0.25
	check(grid.start_cooking(target, "roast_zucchini", inv), "연료 부족 상황")
	grid.advance_campfires(10)
	check(grid.meals[target].elapsed == 0.25, "남은 연료만 사용")
	grid.tend_fire(target, inv)
	grid.advance_campfires(11)
	inv.add_item("wood", inv.available("wood"))
	check(not grid.take_meal(target, inv, false) and grid.meals.has(target), "가방이 가득 차도 완성품 유지")
	inv.remove_item("wood", 50)
	check(grid.take_meal(target, inv, false), "공간 확보 후 수령")


func check_layout(game, ui) -> void:
	var controls = game.get_node("HUD/Controls")
	var original := TranslationServer.get_locale()
	var scale_index: int = controls._scale_index
	for lang in ["en", "ja", "zh_CN", "ko"]:
		TranslationServer.set_locale(lang)
		root.size = Vector2i(512, 336)
		controls._scale_index = 4
		controls._apply_scale()
		ui._select(ui.selected)
		await process_frame
		await process_frame
		var frame: Rect2 = ui.get_node("Menu").get_global_rect()
		check(root.get_visible_rect().encloses(frame) and frame.encloses(ui.get_node("%Start").get_global_rect()), lang + " 좁은 창과 최대 배율에서 요리 버튼 표시")
		await shot(game, "cook-" + lang)
	TranslationServer.set_locale(original)
	root.size = Vector2i(704, 448)
	controls._scale_index = scale_index
	controls._apply_scale()
	await process_frame


func check_parallel(grid, inv, target: Vector2i) -> void:
	inv.remove_item("wood", inv.quantity("wood"))
	var other := target + Vector2i.DOWN
	grid.campfires[other] = 60.0
	var credit: int = inv.progression.history.harvested_available("young_radish")
	check(grid.start_cooking(target, "roast_young_radish", inv) and grid.start_cooking(other, "roast_winter_carrot", inv), "다른 모닥불 동시 조리")
	check(inv.progression.history.harvested_available("young_radish") == credit - 1, "조리 중 납품 수량 제외")
	grid.advance_campfires(3)
	grid.tend_fire(target, inv)
	grid.advance_campfires(8)
	check(grid.meals[target].elapsed == 3 and grid.meals[other].ready, "소화 및 완성 독립")
	check(grid.take_meal(target, inv, true) and inv.progression.history.harvested_available("young_radish") == credit, "취소 시 직접 수확 기록 반환")
	check(grid.take_meal(other, inv, false), "두 번째 화로에서 수령")
	var before_sale: int = inv.money
	check(inv.sell({"roast_winter_carrot": 1}) and inv.quantity("roast_winter_carrot") == 0 and inv.money == before_sale + 68, "구운 겨울당근 판매와 정산")
	check(not inv.sell({"roast_winter_carrot": 1}) and inv.money == before_sale + 68, "재고 없는 음식 중복 판매 거절")
	check(not grid.Meal.valid(["snack", 0.0], inv.catalog) and not grid.Meal.valid(["roast_spinach", 9.0], inv.catalog), "잘못된 요리 저장 거절")
