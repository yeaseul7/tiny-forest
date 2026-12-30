extends "res://tests/test_mouse_placement.gd"

const WOODY_TRACK := preload("res://assets/audio/the_carpenter_s_bench.mp3")

func run() -> void:
	root.size = Vector2i(704, 448)
	start_game()
	await process_frame
	await create_timer(0.3).timeout
	var room = game.get_node("HUD/WoodyRoom")
	var bgm: AudioStreamPlayer = game.get_node("SeasonMusic")
	var iris = game.get_node("HouseEntry")
	var greeting = game.get_node("FirstGreeting")
	var door: Vector2 = game.grid.woody_door
	var porch := door + Vector2.DOWN * 16
	var work = player.get_node("Tilling")
	game.inventory.select_slot(0)
	player.position = door + Vector2.DOWN * 80
	player.facing = Vector2i.UP
	game._follow_player()
	var yard = farm.get_node("FarmView")
	var woodcutter = yard.find_child("Woody", true, false)
	woodcutter._until_action = 0.0
	woodcutter._process(0.01)
	woodcutter._process(0.45)
	check(woodcutter.is_acting() and woodcutter._pose.texture == woodcutter.pose_frames.get_frame_texture(&"split", 3) and yard.get_node("WoodyChoppingBlock").visible, "마당에서는 받침대의 장작을 도끼로 내려친다")
	var ambient = game.get_node("HUD/ResidentAmbient")
	player.position = game.grid.woody_foot + Vector2(48, 32)
	game._follow_player()
	game._clear_resident_ambient()
	game._update_resident_ambient(2.4)
	check(not ambient.visible, "마당을 지나칠 때는 혼잣말을 띄우지 않는다")
	game._update_resident_ambient(0.2)
	var first: String = ambient.get_node("Line").text
	check(ambient.visible and first in greeting.WOODY_YARD_LINES and not player.interaction_blocked, "마당에서 조작을 막지 않고 장작 이야기를 한다")
	game._update_resident_ambient(6.0)
	check(not ambient.visible, "한마디가 끝나면 잠시 쉰다")
	game._update_resident_ambient(14.0)
	check(ambient.visible and ambient.get_node("Line").text != first, "직전 혼잣말을 반복하지 않는다")
	player.position = game.grid.woody_foot + Vector2.DOWN * game.grid.tile_size * 4
	game._update_resident_ambient(0.1)
	check(not ambient.visible, "멀어지면 혼잣말을 닫는다")
	player.position = door + Vector2.DOWN * 80
	game._follow_player()
	var target: Vector2 = farm.get_global_transform_with_canvas() * (door + Vector2.UP * 12)
	hover(target)
	click(target)
	check(not iris.mask.visible and not room.visible, "멀리서 문을 눌러도 목공소에 들어가지 않는다")

	for rainy in [false, true]:
		if rainy:
			game._process(900)
		var outdoor_track := bgm.stream
		player.position = porch
		player.facing = Vector2i.UP
		work.clear_mouse_target()
		game._follow_player()
		if rainy:
			target = farm.get_global_transform_with_canvas() * (door + Vector2.UP * 12)
			hover(target)
			click(target)
		else:
			key(KEY_SPACE)
		check(iris.mask.visible, "맑은 날 문 앞 Space와 비 오는 날 문 클릭으로 입장")
		if not iris.mask.visible:
			break
		check(iris.get_node("DoorSound").playing, "주민 집 출입 시 문소리 재생")
		await iris.finished
		check(bgm.stream == WOODY_TRACK and WOODY_TRACK.loop, "목공소 입장 시 전용 배경음 반복")
		check(room.is_visible_in_tree() and room.is_physics_processing() and player.interaction_blocked and not game.get_node("HUD/Inventory").visible, "실내에서만 조작")
		check(room.background.texture == preload("res://assets/structures/woody_room.png"), "목공소 전용 실내 원화 표시")
		check(room.host.is_visible_in_tree() == rainy and farm.get_node("FarmView").find_child("Woody", true, false).visible != rainy, "날씨에 따라 우디는 실내외 한쪽에서만 보인다")
		if not rainy:
			await check_workshop(room)
		var start: Vector2 = room.guest.position
		Input.action_press("move_up")
		for i in 32:
			room._physics_process(1.0 / 60)
		Input.action_release("move_up")
		check(room.guest.position.y < start.y - 35 and player.position == porch, "입구에서 방 중앙까지 걸어간다")
		check(not room._can_stand(Vector2(50, 90)) and not room._can_stand(Vector2(211, 96)) and not room._can_stand(Vector2(242, 90)), "바이스 작업대·등불 협탁·침대의 발치에서 멈춘다")
		check(not room._can_stand(Vector2(24, 113)) and not room._can_stand(Vector2(30, 158)), "서쪽 벽의 판재와 통나무를 통과하지 않는다")
		check(not room._can_stand(Vector2(178, 92)) and not room._can_stand(Vector2(216, 139)), "화분과 설계 탁자을 통과하지 않는다")
		check(room._can_stand(Vector2(53, 132)) and room._can_stand(Vector2(150, 90)) and room._can_stand(Vector2(242, 110)), "목재 더미 옆 마루와 창문 앞, 침대 앞을 걸을 수 있다")
		check(room._can_stand(Vector2(158, 139)) and room._can_stand(Vector2(216, 162)), "작업 책상 옆 중앙 통로와 책상 앞은 열려 있다")
		key(KEY_SPACE)
		check(not greeting.talking_to_woody and not iris.mask.visible, "방 중앙에서 멀리 있는 우디와 문은 작동하지 않는다")
		if rainy:
			await check_rainy_visit(room, greeting)
		room.guest.position = room.doorway.get_center()
		if rainy:
			key(KEY_SPACE)
		else:
			click(room.layout.get_global_transform_with_canvas() * room.doorway.get_center())
		check(iris.mask.visible, "실내 문 클릭과 Space로 퇴장")
		if not iris.mask.visible:
			break
		check(iris.get_node("DoorSound").playing, "주민 집 출입 시 문소리 재생")
		await iris.finished
		check(bgm.stream == outdoor_track, "목공소 퇴장 시 계절 배경음 복귀")
		check(not room.visible and player.position == porch and player.facing == Vector2i.DOWN and not player.interaction_blocked and game.get_node("HUD/Inventory").visible, "나오면 같은 현관에서 농장 조작을 재개한다")
	await preload("res://tests/work_fixture.gd").finish_scene(game)
	print("우디 목공소 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func check_rainy_visit(room: Control, greeting: Node) -> void:
	greeting.phase = greeting.Phase.DONE
	greeting.player_name = "나리"
	greeting.woody = greeting.Woody.MET
	game.inventory.add_item("axe")
	game._update_headman_marker()
	check(room.request_marker.is_visible_in_tree(), "우디에게 들을 이야기가 있으면 실내에서도 표시")
	game.inventory.remove_item("axe", 1)
	greeting.woody = greeting.Woody.INTRODUCED
	game._update_headman_marker()
	check(not room.request_marker.visible, "소개만 받은 첫 방문에는 벌목 안내 표시 없음")
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		await process_frame
		RenderingServer.force_draw(false)
		check(root.get_texture().get_image().save_png(args[0]) == OK, "목공소 실행 화면 저장")
	var body = room.host
	var foot: Vector2 = body.position
	body.stand()
	body._until_action = 0.8
	room._physics_process(0.1)
	check(body._pose.texture == body.pose_frames.get_frame_texture(&"plane", 0) and body.position == foot, "실내에서 대패를 작업면에 대고 준비한다")
	body._until_action = 0.0
	room._physics_process(0.01)
	room._physics_process(0.35)
	check(body.is_acting() and body._pose.texture == body.pose_frames.get_frame_texture(&"plane", 2) and body.position == foot, "발을 고정하고 판재 위로 대패를 끝까지 민다")
	room._physics_process(0.8)
	check(not body.is_acting() and body._pose.texture == body.pose_frames.get_frame_texture(&"plane", 0), "대패질을 끝내면 작업대에서 다음 동작을 준비한다")
	room.guest.position = room.host.position + Vector2(0, 16)
	key(KEY_E)
	check(game.get_node("HUD/SeedShop").visible and not greeting.talking_to_woody, "우디 곁에서도 E는 목공소 거래")
	key(KEY_ESCAPE)
	body._until_action = 0.0
	room._physics_process(0.31)
	check(body.is_acting(), "손님이 곁에 서 있어도 말을 걸기 전에는 작업을 이어간다")
	var ambient = game.get_node("HUD/ResidentAmbient")
	game._clear_resident_ambient()
	game._update_resident_ambient(3.0)
	check(ambient.visible and ambient.get_node("Line").text in greeting.WOODY_ROOM_LINES, "비 오는 목공소에서는 작업대 이야기를 한다")
	var rain = game.weather
	game.weather = preload("res://config/weather/thunderstorm.tres")
	game._update_resident_ambient(0.1)
	check(not ambient.visible, "뇌우가 시작되면 작업 이야기를 멈춘다")
	game._update_resident_ambient(3.0)
	check(ambient.visible and ambient.get_node("Line").text in greeting.WOODY_REST_LINES, "뇌우에는 쉬는 이야기를 한다")
	game.weather = rain
	click(room.layout.get_global_transform_with_canvas() * (room.host.position + Vector2.UP * 14))
	check(not ambient.visible, "직접 말을 걸면 혼잣말을 즉시 닫는다")
	check(game.get_node("SeasonMusic").stream == WOODY_TRACK, "우디와 대화 중 목공소 배경음 유지")
	check(greeting.talking_to_woody and room.is_visible_in_tree() and not room.is_physics_processing() and not room.request_marker.is_visible_in_tree(), "우디를 누르면 목공소에서 대화하고 이동을 멈춘다")
	check(not body.is_acting() and body._pose.texture == body.pose_frames.get_frame_texture(&"idle", 0) and not body._boots.is_visible_in_tree() and not body.is_processing(), "대패질 중 말을 걸면 평소 정면 모습으로 손님을 맞는다")
	await create_timer(0.4).timeout
	var motion: ShaderMaterial = body._pose.material
	check(motion != null and float(motion.get_shader_parameter(&"phase")) > 0.0 and body.position == foot and not body.is_acting(), "실내 이동이 멈춰도 발을 고정한 채 대화 동작이 진행된다")
	game.calendar.played_seconds = 0
	game._update_weather()
	check(room.host.is_visible_in_tree() and game.grid.woody_indoors and not farm.get_node("FarmView").find_child("Woody", true, false).visible, "대화 도중 비가 그쳐도 우디는 방 안에만 있다")
	for i in 12:
		if not greeting.talking_to_woody:
			break
		key(KEY_SPACE)
		await process_frame
	check(not greeting.talking_to_woody and greeting.woody == greeting.Woody.MET and room.is_physics_processing() and player.interaction_blocked, "실내 대화도 같은 의뢰를 진행시키고 방 안 이동으로 복귀한다")
	check(not room.host.visible, "대화를 끝낸 뒤 맑아진 날씨를 반영한다")
	check(body._pose.material == null, "대화 중 날씨가 바뀌어도 실내 대화 동작이 끝난다")
	room.guest.position = room.host.position
	game._process(900)
	check(room.host.visible and room._can_stand(room.guest.position), "손님이 작업 자리에 있을 때 비가 와도 발이 겹치지 않는다")
	room._physics_process(0.5)
	check(not body.is_acting() and body.position != room.work_spot, "자리가 막혔을 때는 작업대 밖에서 대패질하지 않는다")
	room.guest.position = room.entry_position
	for step in 30:
		room._physics_process(1.0 / 60)
	check(body.position == room.work_spot, "자리가 비면 다시 작업대까지 걸어간다")
	room.guest.position = room.host.position + Vector2.DOWN * 18
	key(KEY_SPACE)
	check(greeting.talking_to_woody, "가까이서 Space로 다시 대화")
	key(KEY_SPACE)
	await process_frame
	check(greeting.talking_to_woody and greeting.get_node("Dialogue/Speech").get_parsed_text().contains("‘도구’"), "실내에서도 재료 다음에 제작대 메뉴를 안내")
	key(KEY_SPACE)
	await process_frame

func check_workshop(room: Control) -> void:
	var inv = game.inventory
	var shop = game.get_node("HUD/SeedShop")
	var initial: Dictionary = inv.snapshot()
	for id in ["wooden_chest", "wooden_fence", "gate", "path_stone", "flowerbed"]:
		check(inv.progression.learned.has("recipe_" + id) and inv.required_skill(id).is_empty(), "첫날 기본 제작 " + id)
	var prices := {"garden_lamp": 60, "platform": 150, "chest_upgrade": 150, "stall": 300, "market_bell": 500, "chair": 80, "log_bench": 180}
	var start: Vector2 = room.guest.position
	var hint := room.get_node("ShopSign")
	key(KEY_E)
	check(not hint.visible and not shop.visible, "입구에서는 E 안내와 거래가 비활성")
	room.guest.position = Vector2(50, 110)
	room._physics_process(0)
	check(hint.visible and hint.get_node("Hint/Key").text == "E" and hint.get_node("Hint/Description").text == "목공소 이용", "작업대에 다가가면 E와 이용 설명 표시")
	key(KEY_E)
	await process_frame
	check(shop.visible and not hint.visible and not room.is_physics_processing() and shop.slots.keys() == prices.keys(), "우디가 외출해도 E로 완성품 일곱 종 구매")
	check(game.get_node("SeasonMusic").stream == WOODY_TRACK, "거래 중 목공소 배경음 유지")
	for id: String in prices:
		check(shop.slots[id].get_node("Price/Value").text == tr("%d원") % prices[id], "목공소 진열 가격 " + id)
	check(shop.categories.visible and shop.categories.get_child_count() == 4 and not shop.trade_tabs.visible and shop.controls.get_node("%Submit").disabled, "농장 상점 탭 숨김과 잔액 부족")
	key(KEY_ESCAPE)
	check(not shop.visible and hint.visible and room.is_physics_processing() and not player.shop_open, "거래 종료 후 안내와 목공소 이동 복구")
	room.guest.position = Vector2(50, 110)
	inv.money = prices.garden_lamp * 2
	key(KEY_SPACE)
	for i in 4:
		await process_frame
	check(shop.visible and shop.selected == "garden_lamp" and shop._limit() == 2, "왼쪽 작업대 앞 Space와 구매 상한")
	click(shop.controls.get_node("%Quantity/%Max").get_global_rect().get_center())
	click(shop.controls.get_node("%Submit").get_global_rect().get_center())
	check(inv.quantity("garden_lamp") == 2 and inv.money == 0 and shop.controls.get_node("%Submit").disabled, "최대 수량 실제 결제와 상태 갱신")
	key(KEY_ESCAPE)
	click(room.layout.get_global_transform_with_canvas() * room.COUNTER.get_center())
	check(shop.visible and shop.controls.get_node("%Submit").disabled, "작업대 클릭 재입장 시 최신 잔액 반영")
	key(KEY_ESCAPE)
	room.guest.position = start
	room._physics_process(0)
	check(not hint.visible, "작업대에서 멀어지면 안내 숨김")
	inv.money = 1420
	for id: String in prices:
		var before: int = inv.quantity(id)
		var funds: int = inv.money
		check(not inv.can_purchase(id) and not inv.can_purchase("spinach_seed", 1, true), "판매처 분리 " + id)
		check(inv.purchase(id, 1, true) and inv.money == funds - prices[id] and inv.quantity(id) == before + 1, "완성품 가격과 수량 " + id)
		check(not inv.progression.learned.has("recipe_" + id), "완성품 구매로 제작법을 습득하지 않음 " + id)
	check(inv.money == 0, "목공소 일곱 품목을 하나씩 구매하면 총 1,420원")
	var saved: Dictionary = inv.snapshot()
	check(inv.restore_snapshot(saved) and inv.snapshot() == saved, "목공소 거래 후 저장 복원")
	inv.add_item("wood", inv.available("wood"))
	inv.money = 20000
	check(inv.purchase("stall", 2, true) and inv.quantity("stall") == 3, "빈칸 없이 기존 스택에 추가 입고")
	var full: Dictionary = inv.snapshot()
	check(not inv.purchase("stall", 50, true) and inv.snapshot() == full, "공간 초과 시 부분 입고나 차감 없음")
	var legacy: Dictionary = initial.duplicate(true)
	legacy.progression.levels.installation = 3
	legacy.progression.installation_xp = 25
	legacy.progression.unread_levels.installation = 2
	legacy.progression.recipes.append("recipe_platform")
	check(inv.restore_snapshot(legacy) and inv.progression.learned.has("recipe_platform") and not inv.progression.learned.has("recipe_stall"), "이전 농장에서 배운 제작법만 유지")
	var migrated: Dictionary = inv.snapshot().progression
	check(not migrated.levels.has("installation") and not migrated.has("installation_xp") and not migrated.unread_levels.has("installation"), "재저장 시 설치 숙련도와 승급 알림 정리")
	legacy.progression.levels.logging = 5
	legacy.progression.logging_xp = 300
	legacy.progression.unread_levels.logging = 4
	check(inv.restore_snapshot(legacy), "옛 벌목 저장 복원")
	var old: Dictionary = inv.snapshot()
	check(not old.progression.has("logging_xp") and not old.progression.levels.has("logging") and not old.progression.unread_levels.has("logging"), "벌목 점수와 알림 이관 완료")
	check(inv.restore_snapshot(old) and inv.snapshot() == old and inv.progression.learned.has_all(["recipe_master_axe", "recipe_chair", "recipe_treehouse", "recipe_kiln"]), "이전 해금 영구 보존")
	check(inv.restore_snapshot(initial), "초기 상태 복원")
	inv.money = 3000
	for id in ["wood", "twig", "vine", "pebble", "split_firewood", "charcoal", "hardwood", "timber", "plank", "beam"]:
		check(not inv.can_purchase(id) and not inv.can_purchase(id, 1, true), "기본 재료 구매 불가 " + id)
	room.guest.position = Vector2(50, 110)
	room._physics_process(0)
	click(hint.get_global_rect().get_center())
	await process_frame
	click(shop.categories.get_child(1).get_global_rect().get_center())
	await process_frame
	check(shop.slots.keys() == ["recipe_felling_axe", "recipe_plank", "recipe_sap_tap", "recipe_kiln", "recipe_beam"], "목공소 제작법 다섯 종")
	var submit: Button = shop.controls.get_node("%Submit")
	check(shop.slots.recipe_felling_axe.get_node("Price/Value").text == tr("%d원") % 90, "벌목용 도끼 제작법 90원 표시")
	inv.money = 89
	check(not inv.purchase("recipe_felling_axe", 1, true) and inv.money == 89, "제작법 가격보다 1원 부족하면 결제 거절")
	inv.money = 90
	shop._refresh()
	shop.next_trade_ms = 0
	click(submit.get_global_rect().get_center())
	check(shop.get_node("RecipePopup").visible and inv.money == 0 and inv.progression.learned.has("recipe_felling_axe"), "목공소 도끼 제작법 결제")
	key(KEY_SPACE)
	check(not submit.visible and not inv.purchase("recipe_felling_axe", 1, true), "제작법 중복 구매 차단")
	inv.add_item("wood", 5)
	inv.add_item("vine", 4)
	check(inv.craft("recipe_felling_axe", 1), "벌목용 도끼 제작")
	shop.categories.select("도구 강화")
	check(submit.disabled and not inv.purchase("master_axe", 1, true), "강화 재료 부족")
	inv.add_item("hardwood", 2)
	inv.money = 499
	check(not inv.purchase("master_axe", 1, true) and inv.quantity("felling_axe") == 1 and inv.quantity("hardwood") == 2, "공임 부족 시 재료 보존")
	inv.money = 2000
	shop._refresh()
	shop.next_trade_ms = 0
	await process_frame
	click(submit.get_global_rect().get_center())
	check(inv.money == 1500 and inv.quantity("master_axe") == 1 and inv.quantity("felling_axe") == 0 and inv.quantity("hardwood") == 0 and inv.quantity("vine") == 0, "장인의 도끼 강화 한 번만 결제")
	shop.categories.select("건축 의뢰")
	check(shop.slots.treehouse.get_node("Price/Value").text == tr("%d원") % 1200, "오두막 건축비 1,200원 표시")
	check(not shop.catalog_view.get_node("HousePlans").visible and submit.disabled, "주택 제안 전 계약 잠금")
	var supplies := {"beam": 4, "plank": 5, "vine": 4}
	for id: String in supplies:
		inv.add_item(id, supplies[id])
	inv.add_item("wood", inv.available("wood"))
	var packed: Dictionary = inv.snapshot()
	check(not inv.purchase("treehouse", 1, true) and inv.snapshot() == packed, "가방 포화 시 의뢰와 결제 모두 거절")
	inv.remove_item("wood", 50)
	inv.money = 1199
	var short_funds: Dictionary = inv.snapshot()
	check(not inv.purchase("treehouse", 1, true) and inv.snapshot() == short_funds, "건축비가 1원 부족하면 재료와 소지금 보존")
	inv.money = 1200
	check(inv.purchase("treehouse", 1, true) and inv.quantity("treehouse") == 1 and inv.money == 0 and inv.quantity("beam") == 1, "오두막 건축비와 재료 차감")
	key(KEY_ESCAPE)
	var settled: Dictionary = inv.snapshot()
	check(inv.restore_snapshot(settled) and inv.snapshot() == settled and inv.progression.learned.has("recipe_felling_axe"), "강화·의뢰·습득 저장 후 복원")
	check(inv.restore_snapshot(initial), "정자 의뢰 전 초기 상태 복원")
	await check_pavilion(room)
	room.guest.position = start
	room._physics_process(0)
	check(inv.restore_snapshot(initial), "방문 전 가방 복원")

func check_pavilion(room: Control) -> void:
	var inv = game.inventory
	var shop = game.get_node("HUD/SeedShop")
	inv.money = 600
	inv.progression.restore({"levels":{"foraging":4}})
	for id in ["wood", "plank", "pebble"]:
		inv.add_item(id, 10 if id == "wood" else 4)
	click(room.get_node("ShopSign").get_global_rect().get_center())
	shop.categories.select("건축 의뢰")
	await process_frame
	check(shop.slots.keys() == ["treehouse", "pavilion"], "건축 의뢰에 오두막과 정자 표시")
	var row: Button = shop.slots.pavilion
	click(row.get_global_rect().get_center())
	var submit: Button = shop.controls.get_node("%Submit")
	var locked: Dictionary = inv.snapshot()
	check(shop.selected == "pavilion" and row.get_node("Locked").visible and submit.disabled, "채집 Lv.4 정자 의뢰 잠금")
	check(not inv.purchase("pavilion", 1, true) and inv.snapshot() == locked, "재료와 공임이 충분해도 해금 전 정산 차단")
	inv.progression.record_action("gather", "twig", "", 290)
	shop._refresh()
	check(inv.progression.level("foraging") == 5 and not row.get_node("Locked").visible and not submit.disabled, "채집 Lv.5 정자 의뢰 해금")
	check(submit.text == tr("의뢰하기") and not shop.controls.get_node("%Quantity").visible and shop._limit() == 1, "정자는 한 채씩 의뢰")
	check(row.get_node("Price/Value").text == tr("%d원") % 600 and not inv.can_purchase("pavilion") and not inv.can_purchase("pavilion", 2, true), "공임 600원과 판매처·수량 제한")
	check(not inv.progression.learned.has("recipe_pavilion") and not inv.craft("recipe_pavilion", 1), "해금 후 제작대 우회 방지")
	inv.remove_item("plank", 1)
	var shortage: Dictionary = inv.snapshot()
	check(not inv.purchase("pavilion", 1, true) and inv.snapshot() == shortage, "판재가 부족하면 재료와 공임 보존")
	inv.add_item("plank")
	inv.money = 599
	shortage = inv.snapshot()
	check(not inv.purchase("pavilion", 1, true) and inv.snapshot() == shortage, "공임 부족 시 재료 보존")
	inv.money = 600
	shop._refresh()
	shop.next_trade_ms = 0
	await process_frame
	click(submit.get_global_rect().get_center())
	check(inv.money == 0 and inv.quantity("pavilion") == 1 and inv.quantity("wood") == 0 and inv.quantity("plank") == 0 and inv.quantity("pebble") == 0, "정자 한 채와 공임·재료 정확히 교환")
	key(KEY_ESCAPE)
	var saved: Dictionary = inv.snapshot()
	check(inv.restore_snapshot(saved) and inv.snapshot() == saved and not inv.progression.learned.has("recipe_pavilion"), "정자 의뢰 후 저장 복원")
