extends SceneTree

const Fixture := preload("res://tests/work_fixture.gd")
const Main := preload("res://game/main.tscn")
const Home := preload("res://features/cabin/home_build.gd")
var path := OS.get_temp_dir().path_join("tf-house-%d.save" % OS.get_process_id())
var game
var player
var grid
var bag
var intro
var ui
var checks := 0
var failures := 0

func _initialize() -> void:
	TranslationServer.set_locale("ko")
	run.call_deferred()

func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(detail)

func farm() -> void:
	game = Main.instantiate()
	game.save_path = path
	game.legacy_calendar_path = path + ".none"
	change_scene_to_node(game)
	await scene_changed
	game.set_process(false)
	root.size = Vector2i(704, 448)
	player = game.get_node("Farm/Player")
	intro = game.get_node("FirstGreeting")
	ui = game.housing_ui
	grid = game.grid
	bag = game.inventory

func shot(tag: String) -> void:
	if DisplayServer.get_name() == "headless" or not OS.get_cmdline_user_args().has("capture"):
		return
	await process_frame
	await process_frame
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png(OS.get_temp_dir().path_join("tf-house-" + tag + ".png"))

func visit(topic: String, button: String, points: int) -> void:
	var before: int = game.affinity.score("woody")
	game._visit_gap_remaining = 0.0
	intro.visits.remaining = 0.0
	check(game._house_visit() == topic, "방문 조건 " + topic)
	for i in 60:
		game._process(0.1)
		if intro.visible:
			break
	check(intro.visits.active() and intro.visible, "우디 도착 " + topic)
	for i in 5:
		if not intro.visible or intro.get_node("%OfferReplies").visible:
			break
		intro._advance()
	check(intro.get_node("%OfferReplies").is_visible_in_tree(), "세 답변 " + topic)
	await shot(topic)
	intro.get_node("%" + button).pressed.emit()
	for i in 8:
		if not intro.visible:
			break
		intro._advance()
	for i in 60:
		if not intro.visits.active():
			break
		game._process(0.1)
	check(game.affinity.answered(topic) and game.affinity.score("woody") == before + points, "호감도 " + topic)
	check(not player.greeting_open and not intro.visits.active(), "방문 종료 " + topic)

func prepare_site() -> void:
	var lot := Rect2i(grid.cabin_lot.position - Vector2i.ONE, Home.SIZE)
	for cell in grid.tree_feet.keys():
		if lot.grow(1).has_point(cell):
			grid.fell_tree(cell, player.position)
			grid.unload_tree(cell)
	for cell in grid.wild_weeds.keys():
		if lot.has_point(cell):
			grid.remove_meadow_weed(cell)
	var corner := lot.end - Vector2i.ONE
	for index in 8:
		var cell := corner + Vector2i(mini(0, 4 - index), maxi(-2, 2 - index))
		grid.boundary.add_cell(cell)
		if index >= 2 and index < 7:
			check(grid.till(cell) and grid.plant(cell, "lettuce_seed" if index < 5 else "scallion_seed"), "실제 파종 %s" % cell)
			grid.water(cell)
	grid._update_boundary()

func run() -> void:
	await farm()
	Fixture.finish_first_greeting(game)
	game.weather = load("res://config/weather/clear.tres")
	game._visit_gap_remaining = 0.0
	game.calendar.played_seconds = 5 * 900 + 250
	bag.add_item("spinach", 50)
	var total: int = bag.settle_shop_sale({"spinach": 50})
	check(bag.sale_income == total and total > 0, "실제 판매 누적")
	bag.sale_income = 1000
	var legacy: Dictionary = bag.snapshot()
	legacy.erase("sale_income")
	check(bag.restore_snapshot(legacy) and bag.sale_income == total, "옛 판매 기록으로 매출 복구")
	bag.money = 0
	game.calendar.advance(900)
	check(game._house_visit() == "", "첫 납품 전에는 제안하지 않음")
	game.calendar.played_seconds -= 900
	bag._paid_request_rewards[game.requests.ORDER.RECEIPT] = 100
	check(game._house_visit() == "", "6일차에는 제안하지 않음")
	game.calendar.advance(900)
	bag.sale_income = 999
	check(game._house_visit() == "", "누적 판매 부족")
	bag.sale_income = 1000
	game.calendar.played_seconds -= 240
	check(game._house_visit() == "", "이른 아침 방문 없음")
	game.calendar.played_seconds += 240
	game.weather = load("res://config/weather/typhoon.tres")
	check(game._house_visit() == "", "태풍 때 방문 없음")
	game.weather = load("res://config/weather/clear.tres")
	await visit("house_offer", "DeclineOffer", -1)
	check(not grid.house.started() and game.get_node("HUD/WoodyRoom").blueprint.visible, "거절해도 도면 해금")
	check(not grid.house.can_pay(bag), "부족한 비용과 재료")
	prepare_site()
	var outside: Vector2i = grid.cabin_lot.position - Vector2i(2, 1)
	grid.boundary.add_cell(outside)
	check(grid.house.survey(grid, player.occupied_cell()).error != "", "부지 제거 후 단절되는 농지 차단")
	grid.boundary.extra.erase(outside)
	bag.add_item("wood", 30)
	bag.add_item("pebble", 20)
	bag.money = Home.COST
	var tent = game.tent
	for id in [tent.BED, tent.BOX]:
		bag.add_item(id)
		check(tent.place(bag, Vector2i.ZERO if id == tent.BED else Vector2i(4, 1), id, tent.NONE, Vector2.ZERO), "가구 " + id)
	tent.boxes[Vector2i(4, 1)].store.put("twig", 5)
	var furniture: Array = tent.snapshot()
	game._meet_woody()
	check(ui.visible, "대화에서 계약 메뉴 진입")
	ui.plans()
	ui.inspect()
	check(ui.site.error == "", "부지 검사 " + str(ui.site))
	check(ui.site.crops == {"lettuce": 3, "scallion": 2} and ui.site.fields.size() == 6, "작물과 농지 집계")
	ui._warn()
	ui.losses()
	check(root.gui_get_focus_owner().text == "나중에 할게", "기본 취소")
	await shot("loss")
	ui.close()
	check(bag.money == Home.COST and grid.boundary.extra.size() == 8 and not grid.house.started(), "보류 시 보존")
	var room = game.get_node("HUD/WoodyRoom")
	room.enter()
	room.explore()
	room.guest.position = Vector2(166, 124)
	var key := InputEventAction.new()
	key.action = &"use_tool"
	key.pressed = true
	room.interact(key)
	check(ui.visible, "목공소 도면으로 진입")
	ui._roof(2)
	await shot("plans")
	ui.inspect()
	await shot("survey")
	grid.boundary.posts[ui.site.lot.position] = true
	check(not grid.house.sign(grid, bag, player.occupied_cell(), 6, "green", ui.site) and bag.money == Home.COST, "부지 재검사")
	grid.boundary.posts.erase(ui.site.lot.position)
	ui.confirm()
	await shot("confirm")
	ui._sign()
	check(not grid.house.sign(grid, bag, player.occupied_cell(), 6, "green", ui.site), "중복 착공 거절")
	check(grid.house.started() and bag.money == 0 and bag.quantity("wood") == 0 and bag.quantity("pebble") == 0, "계약 차감")
	check(grid.boundary.extra.size() == 2 and grid._planted_cells.is_empty() and grid._watered_cells.is_empty(), "해당 농지만 제거")
	ui.close()
	room.hide()
	player.finish_dialogue()
	check(game._save_game(), "공사 저장")
	await farm()
	check(grid.house.contract_day == 6 and bag.sale_income == 1000 and grid.cabin_color == "green", "공사 복원")
	check(grid.cabin_move_error(grid.cabin_lot.position, grid.cabin_lot.position + Vector2i.RIGHT, player.occupied_cell()) != "", "이동 금지")
	var camera = game.get_node("Farm/Camera2D")
	camera.position = grid.cabin_door + Vector2(-12, -36)
	camera.zoom = Vector2.ONE * 1.4
	camera.reset_smoothing()
	game.weather = load("res://config/weather/clear.tres")
	game._update_woody_location()
	game._advance_house(0.1)
	check(grid.woody_building, "맑은 낮 현장 방문")
	var worker = game.get_node("Farm/FarmView/Woody")
	worker.advance_idle(0.3)
	check(worker._hammer.visible and worker._peg.visible and worker._frame == 2, "망치와 말뚝의 작업 자세 동기화")
	var view = game.get_node("Farm/FarmView")
	var cabin: Sprite2D = view.get_node("StarterCabin")
	var door_before: Vector2 = grid.cabin_door
	var piles := cabin.get_node("Supplies").get_children()
	check(piles.size() == 2 and piles[0].texture == view.art.cabin_lumber and piles[1].texture == view.art.cabin_stones, "착공 당일 각목과 기초석 표시")
	await shot("start")
	game.calendar.advance(900)
	game._advance_house(0.1)
	game.get_node("HUD/Calendar").show_time()
	var walls := cabin.get_node("Supplies").get_children()
	check(walls.size() == 1 and walls[0].texture == view.art.cabin_walls, "둘째 날 판자벽과 사다리 골조 표시")
	check(cabin.texture == view.art.starter_tent and cabin.self_modulate.a == 1 and grid.cabin_door == door_before, "공사 중 텐트와 출입구 유지")
	await shot("walls")
	check(not grid.house.finished and game.get_node("Farm/FarmView")._construction == 1, "둘째 날 공사")
	game.calendar.advance(900)
	game._advance_house(0.1)
	check(grid.house.finished and game.tent.upgraded and game.tent.snapshot() == furniture, "가구와 상자 내용 유지")
	check(not cabin.has_node("Supplies") and cabin.texture == view.art.starter_cabins[2], "완공 후 공사 자재 제거와 선택 지붕 표시")
	await visit("house_done", "AcceptOffer", 3)
	player.position = grid.cabin_door + Vector2.DOWN * 18
	player.facing = Vector2i.UP
	var placement = game.get_node("StructurePlacement")
	player.get_node("Tilling").clear_mouse_target()
	var aim: Vector2i = player.occupied_cell() + Vector2i.UP
	check(placement.field_action(aim, aim) == &"cabin", "완공된 집의 현관 상호작용")
	var interior = game.get_node("HUD/CabinRoom")
	player.greeting_open = true
	interior.enter()
	interior.explore()
	if DisplayServer.get_name() != "headless":
		await create_timer(0.85).timeout
	await shot("furnished")
	var placed: Dictionary = game.tent.items.duplicate()
	game.tent.items.clear()
	interior._redraw_items()
	check(interior.furniture.is_empty() and not interior.kitchen_sprite.visible and interior._can_stand(Vector2(120, 196)), "빈집의 가구와 충돌 없음")
	await shot("empty")
	game.tent.items.assign(placed)
	interior._redraw_items()
	check(interior.furniture.size() == placed.size() and interior.sprites.size() == placed.size(), "직접 배치한 가구만 이전")
	check(game.tent.allowed(Vector2i(-2, 0), game.tent.BOX, game.tent.NONE, Vector2.ZERO), "확장 공간에 가구 배치 가능")
	interior.guest.position = Vector2(450, 202)
	interior.interact(key)
	var cooking = game.get_node("HUD/Cooking")
	check(not cooking.visible and not interior._near_kitchen(), "빈 벽에서 조리 불가")
	var press := InputEventKey.new()
	press.pressed = true
	for code in [KEY_E, KEY_3, KEY_LEFT, KEY_ENTER]:
		press.keycode = code
		interior.interact(press)
	check(grid.house.kitchen_side == -1 and not interior._near_kitchen() and not interior._can_stand(Vector2(120, 183)), "왼쪽 벽에 주방 배치")
	await shot("placed")
	for code in [KEY_3, KEY_R]:
		press.keycode = code
		interior.interact(press)
	check(grid.house.kitchen_side == 0 and not interior.kitchen_sprite.visible and interior._can_stand(Vector2(120, 183)), "주방 회수 후 통행")
	for code in [KEY_3, KEY_ENTER, KEY_E]:
		press.keycode = code
		interior.interact(press)
	check(grid.house.kitchen_side == 1 and interior._near_kitchen(), "오른쪽 벽에 주방 배치")
	interior.interact(key)
	check(cooking.visible and not interior.is_physics_processing(), "주방 열기와 실내 이동 잠금")
	await shot("kitchen")
	cooking.close()
	check(interior.is_physics_processing(), "주방 닫기 후 이동 재개")
	interior.stop_walking()
	game._return_from_cabin(interior)
	player.finish_dialogue()
	game._visit_gap_remaining = 0.0
	check(game._house_visit() == "", "중복 방문 없음")
	for id in game.affinity.RESIDENTS:
		var line: String = game.life.talk(id)
		check(line != "" and line != game.life.talk(id), "입주 축하 1회 " + id)
	var kitchen = grid.house.kitchen
	grid.set_raining(true)
	bag.add_item("charcoal")
	bag.add_item("spinach")
	kitchen.add_fuel(Home.STOVE, bag, "charcoal")
	check(kitchen.start_cooking(Home.STOVE, "roast_spinach", bag), "비 오는 날 실내 조리")
	game._advance_house(1.0)
	check(game._save_game(), "입주 저장")
	await farm()
	check(grid.house.finished and game.affinity.answered("house_done") and game.tent.snapshot() == furniture, "입주 복원")
	check(grid.house.kitchen_side == 1, "주방 배치 복원")
	check(grid.house.kitchen.meals.has(Home.STOVE) and grid.house.kitchen.current_fuel(Home.STOVE) == "charcoal", "조리 상태 보존")
	game._advance_house(3.0)
	check(grid.house.kitchen.take_meal(Home.STOVE, bag, false), "주방 수령")
	for event in ["house_offer", "house_done"]:
		for index in 3:
			var affinity := preload("res://features/greeting/affinity.gd").new()
			var answer: String = intro.REPLIES[event][index][0]
			affinity.choose(event, answer)
			var score: int = [2, 0, -1][index] if event == "house_offer" else [3, 0, -2][index]
			check(affinity.score("woody") == score and affinity.choose(event, answer).is_empty(), "선택지 단일 반영 " + answer)
	var state := Home.new()
	state.contract_day = 29
	check(state.phase(30) == 1 and state.phase(31) == 2, "계절 전환 중 공사")
	unload_current_scene()
	await process_frame
	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	print("주택 건축 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
