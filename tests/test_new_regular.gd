extends "res://tests/test_first_greeting.gd"

func run() -> void:
	root.size = Vector2i(704, 448)
	for option in ["Regular", "Goods", "CraftOwn"]:
		var capture: bool = "--capture" in OS.get_cmdline_user_args() and option == "Regular"
		path = OS.get_temp_dir().path_join("regular-%s-%d.save" % [option, OS.get_process_id()])
		var game = await open_farm()
		game.set_process(false)
		var event = game.get_node("Farm/NewRegular")
		var intro = game.get_node("FirstGreeting")
		intro.phase = GREETING.Phase.GOODBYE
		intro.player_name = "나리"
		game.get_node("Farm/Player").position = GREETING.meeting_foot(game.grid)
		intro._advance()
		Fixture.finish_small_home(game)
		event.tick(30.0, true)
		check(event.step == event.Step.WAIT and event.elapsed == 0.0, "텐트 설치만으로는 방문 시간 누적 안 함")
		game.inventory.add_item("spinach", 1, "spinach")
		game._process(12.0)
		check(event.step == event.Step.WAIT and event.elapsed == 0.0, "안내 완료 전에는 수확 이력만으로 방문하지 않음")
		game.farm_hint.completed("harvest", true)
		check(game.farm_hint.seen == game.farm_hint.ALL, "첫 수확으로 남은 농사 안내 종료")
		var tasks := visible_request_tasks(game)
		var before: Dictionary = game.inventory.snapshot()
		check(event.step == event.Step.WAIT, "우디 퇴장 후 대기")
		game._process(10.0)
		check(event.step == event.Step.WAIT and event.elapsed == event.DELAY, "상점 방문 준비와 주민 공통 대기를 동시에 진행")
		key(KEY_TAB)
		game._process(2.0)
		key(KEY_TAB)
		check(event.step == event.Step.WAIT, "조작 중 대기 유지")
		game._process(5.0)
		check(event.step == event.Step.WAIT and game._visit_gap_remaining == 1.0, "텐트 설치 종료 29초에는 상점 주인 대기")
		game._process(1.0)
		check(event.step == event.Step.WAIT and not game.get_node("Farm/Player").interaction_blocked, "첫 수확 후 장시간 가만히 있으면 방문 준비만 완료")
		Fixture.finish_walk(game)
		game._process(0.01)
		check(event.step == event.Step.APPROACH and game.get_node("Farm/Player").interaction_blocked, "등장 즉시 접근 시작")
		var entry: Vector2 = event._actor.position
		if option == "Goods":
			var legacy: Dictionary = event.event_state()
			legacy.step = event.Step.WAVE
			legacy.visit = {"place": event.Place.FARM, "foot": entry}
			event.restore_event(legacy, "")
			check(event.step == event.Step.APPROACH, "이전 입구 인사 저장도 즉시 접근")
		event.advance(1.0 / 60.0)
		check(event._actor.position.distance_to(entry) > 0.1, "첫 물리 프레임부터 이동")
		if capture: await shot(game, "approach")
		for i in 160:
			if event.step == event.Step.ASK: break
			if event.step == event.Step.HOME:
				var actor = event._actor
				var foot: Vector2 = actor.position
				var first = actor._facing(event._field_glance())
				var tent = actor._facing(game.grid.cabin_door - foot)
				check(intro.visible and first != tent and facing(actor) == first, "대사와 함께 주변을 둘러봄")
				if capture: await shot(game, "field")
				event.tick(event.FIELD_GLANCE + 0.01, true)
				check(facing(actor) == tent, "텐트 쪽으로 돌아봄")
				if capture: await shot(game, "tent")
				if option != "CraftOwn":
					event.tick(event.TENT_GLANCE, true)
					check(facing(actor) == actor._facing(event._player.position - foot) and actor.position == foot, "제자리에서 다시 농부를 바라봄")
					if capture: await shot(game, "farmer")
				key(KEY_SPACE)
			elif intro.visible: key(KEY_SPACE)
			elif event.step == event.Step.APPROACH: event.advance(0.05)
			else: event.tick(0.1, true)
		for frame in 3: await process_frame
		check(intro.get_node("%ShopReplies").is_visible_in_tree(), "상점 답변 표시")
		if capture: await shot(game, "ask")
		if option == "Goods":
			check(game._save_game(), "선택 직전 저장")
			game = await open_farm()
			game.set_process(false)
			event = game.get_node("Farm/NewRegular")
			intro = game.get_node("FirstGreeting")
			for frame in 3: await process_frame
			check(event.step == event.Step.ASK and not game.affinity.answered("new_regular"), "선택지 복원")
		if option == "Regular": key(KEY_SPACE)
		else: click(intro.get_node("%" + option).get_global_rect().get_center())
		var expected: int = {"Regular": 2, "Goods": 0, "CraftOwn": -1}[option]
		check(event.step == event.Step.REPLY and game.affinity.score("shopkeeper") == expected, "호감도 " + option)
		check(game._save_game(), "답변 저장")
		game = await open_farm()
		game.set_process(false)
		event = game.get_node("Farm/NewRegular")
		intro = game.get_node("FirstGreeting")
		check(event.step == event.Step.REPLY and game.affinity.score("shopkeeper") == expected, "저장한 답변 유지")
		check(not intro.can_offer_shop_order(game.inventory), "방문 답변 후 재접속해도 주문 대기")
		for i in 10:
			if event.step == event.Step.BYE: break
			if capture and event.step == event.Step.SELL and event.page == 2: await shot(game, "sell")
			if event.step == event.Step.SELL and event.page == 5:
				check("나리" in intro.get_node("Dialogue/Speech").get_parsed_text(), "이름으로 작별")
			key(KEY_SPACE)
		check(event.step == event.Step.BYE, "작별 인사")
		event.tick(1.0, true)
		check(not game.get_node("Farm/Player").interaction_blocked and game.get_node("HUD").visible, "자유 플레이 복귀")
		check(game.inventory.snapshot() == before and visible_request_tasks(game) == tasks and not intro.shop_order.accepted, "보상과 의뢰 없음")
		if option == "CraftOwn":
			event.advance(0.3)
			check(game._save_game(), "귀가 중 저장")
			game = await open_farm()
			event = game.get_node("Farm/NewRegular")
			check(event.step == event.Step.RETURN and not event.active() and not game.get_node("FirstGreeting").can_offer_shop_order(game.inventory), "귀가 중 자유 플레이 복원")
		for i in 600:
			if event.step == event.Step.OFF: break
			event.advance(0.05)
		check(event.step == event.Step.OFF and not game.get_node("StructurePlacement").shopkeeper_away, "가게 복귀")
		check(game._visit_gap_remaining == 30.0, "가게 복귀 완료 후 다음 주민 방문까지 30초")
		check(game.get_node("FirstGreeting").can_offer_shop_order(game.inventory) and visible_request_tasks(game).has(["상점에서 주문 받기", false]), "가게 도착 후 첫 주문 해금")
		game = await open_farm()
		check(game.get_node("FirstGreeting").can_offer_shop_order(game.inventory), "방문 완료 후 재접속해도 첫 주문 해금 유지")
		check(game._visit_gap_remaining > 29.0, "가게 복귀 후 재접속하면 남은 방문 간격 유지")
		check(game.get_node("Farm/NewRegular").step == preload("res://features/greeting/new_regular.gd").Step.OFF and game.affinity.score("shopkeeper") == expected, "방문과 호감 중복 방지")
		if option == "CraftOwn":
			game.set_process(false)
			game.calendar.played_seconds = game.calendar.AFTERNOON_START
			game._process(29.0)
			check(game.grid.couple_home.visit_progress() == 0.0, "15시여도 상점 주인 귀가 후 29초에는 부부 출발 보류")
			Fixture.finish_walk(game)
			game._process(game._visit_gap_remaining + 2.0)
			check(is_equal_approx(game.grid.couple_home.visit_progress(), 2.0), "간격이 끝난 뒤의 시간만 부부 이동에 반영")
		if option == "Regular":
			var shop = game.get_node("HUD/SeedShop")
			var room = game.get_node("HUD/ShopRoom")
			room.enter()
			check(room.request_marker.visible, "귀가 후 카운터에 첫 주문 표시")
			room.guest.position = room.SERVICE_AREA.get_center()
			room.explore()
			var marker: Sprite2D = room.request_marker
			click(marker.get_global_transform_with_canvas() * marker.get_rect().get_center())
			await create_timer(0.7).timeout
			check(shop.get_node("%OfferNext").is_visible_in_tree(), "이장님과 다시 대화하지 않아도 첫 주문 시작")
			if capture: await shot(game, "first-order")
			var previous_bag: Dictionary = game.inventory.snapshot()
			for i in 2: shop.get_node("%OfferNext").pressed.emit()
			shop.get_node("%FirstOrder").pressed.emit()
			await shop.conversation_closed
			check(game.affinity.score("shopkeeper") == expected + 1, "적극적인 첫 주문 수락 +1")
			check(game.inventory.snapshot() == previous_bag, "첫 주문 수락 시 씨앗 추가 지급 없음")
			game = await open_farm()
			var restored = game.get_node("FirstGreeting")
			check(restored.shop_order.active(game.inventory) and not restored.can_offer_shop_order(game.inventory) and game.inventory.quantity("young_radish_seed") == 0, "저장 복원 후 재수락과 중복 지급 없음")
			check(game.affinity.score("shopkeeper") == expected + 1, "수락 점수 복원")
			# 예전 봄 주문을 이미 수락하고 씨앗을 받은 저장을 재현한다.
			game.inventory.add_item("young_radish_seed", 5)
			check(game._save_game(), "구버전 주문 준비")
			var legacy: Dictionary = game._save.read(path)
			legacy.shop_order_season = "spring"
			check(game._save.write(legacy), "계절이 남아 있는 주문 저장")
			game = await open_farm()
			check(game.inventory.quantity("young_radish_seed") == 5 and visible_request_tasks(game).has(["상점에 시금치 배달  1/3", false]), "이전 씨앗을 보존하고 시금치 납품으로 전환")
			game.inventory.add_item("spinach", 2, "spinach")
			for attempt in 4:
				game.life.bargain(10, false)
			shop = game.get_node("HUD/SeedShop")
			room = game.get_node("HUD/ShopRoom")
			room.enter()
			room.face_host()
			await shop._enter("나리")
			var window: Rect2 = shop.get_node("%Dialogue").get_global_rect()
			var portrait: Rect2 = shop.get_node("%Portrait").get_global_rect()
			shop.get_node("%DeliverOrder").pressed.emit()
			await process_frame
			check(shop.get_node("%Dialogue").get_global_rect() == window and shop.get_node("%Portrait").get_global_rect() == portrait, "일반 대화에서 흥정으로 넘어갈 때 창과 초상화 위치 및 크기 유지")
			check(shop.get_node("%Reaction").text == "얼마면 될까요?", "일반 흥정을 여러 번 한 날에도 첫 납품의 대사 유지")
			var before_sale: int = game.inventory.money
			var slider: HSlider = shop.get_node("%PriceSlider")
			slider.value = slider.max_value
			var maximum: int = shop._offer_price
			check(maximum == 110 and shop._base_price == 90, "첫 시금치 세 포기 최고 제안가")
			game.inventory.bargain_roll = func(): return 0
			shop.get_node("%AcceptPrice").pressed.emit()
			check(shop._offer_price == maximum and game.life.bargains_today() == 4, "첫 납품 최고가 성공과 일반 흥정 횟수 유지")
			check(game.inventory.money == before_sale + maximum and game.get_node("RequestPayment/Receipt/Amount").text == "이벤트 보상 +110원", "최고가와 지갑 증가액 및 보상 알림 일치")
			check(shop.get_node("%OfferTotal").text == "110원" and not shop.get_node("%BasePrice").visible, "첫 납품 성공 시 기본가 없이 정산액 표시")
			check(game.affinity.score("shopkeeper") == expected + 3, "첫 주문 수락과 실제 납품으로 총 +3")
			check(shop.page == shop.Page.BARGAIN_REPLY, "흥정 시 게시판 안내에 앞서 답변 선택")
			shop.get_node("%NeutralReply").pressed.emit()
			check(not shop.get_node("%BasePrice").visible and shop.get_node("%OfferTotal").text == "110원" and shop.get_node("%Extra").text == "+20원", "답변 후에도 실제 받은 총액과 추가 수익 유지")
			await create_timer(1.3).timeout
			key(KEY_SPACE)
			check(shop.get_node("%Speech").text.contains("게시판"), "흥정 답변을 마친 뒤에도 게시판 안내")
			key(KEY_ESCAPE)
			await shop.conversation_closed
			game = await open_farm()
			check(game.inventory.money == before_sale + maximum and game.inventory.paid_request_amount(game.get_node("FirstGreeting").shop_order.RECEIPT) == maximum, "재접속 후 최고 납품액과 잔액 유지")
			check(game.requests.unlocked() and not game.get_node("FirstGreeting").shop_order.active(game.inventory), "정산 후 복원해도 시금치 주문 종료와 게시판 해금 유지")
			check(game.affinity.score("shopkeeper") == expected + 3 and game.affinity.complete_delivery("first_order").is_empty(), "납품 정산 직후 재접속해도 점수 유지")
			shop = game.get_node("HUD/SeedShop")
			game.get_node("HUD/ShopRoom").enter()
			await shop._enter("나리")
			check(shop.get_node("%Choices").is_visible_in_tree() and not shop.get_node("%OfferNext").is_visible_in_tree(), "재방문하면 게시판 안내 없이 거래 가능")
			check(shop._daily_line == game.life.Lines["shopkeeper.first"] and game.affinity.score("shopkeeper") == expected + 4, "다시 접속해도 첫 납품을 기억하고 일상 인사 +1")
			await shop._close(0.0)
		unload_current_scene()
		for frame in 3: await process_frame
		for suffix in ["", ".bak", ".tmp"]: DirAccess.remove_absolute(path + suffix)
	print("새로운 단골손님 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func shot(game: Node, tag: String) -> void:
	for frame in 6:
		await process_frame
	game._follow_player()
	game.get_node("Farm/Camera2D").force_update_scroll()
	RenderingServer.force_draw(false)
	var im := root.get_texture().get_image()
	im.resize(704, 448, Image.INTERPOLATE_NEAREST)
	im.save_png("res://.godot/regular-" + tag + ".png")


func facing(actor: Node) -> StringName:
	return actor._walk.animation if actor._walk.visible else &"down"
