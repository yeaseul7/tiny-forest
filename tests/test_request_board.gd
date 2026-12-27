extends SceneTree

const Main := preload("res://game/main.tscn")
const Board := preload("res://features/shop/request_board.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		if failures < 8:
			push_error(message)
		failures += 1

func click(button: Control) -> void:
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = down
		root.push_input(event, true)

func press(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = down
		root.push_input(event, true)

func check_rotation(board: Board) -> void:
	var levels := board.inventory.progression.levels
	var seasonal := ["young_radish", "cucumber", "autumn_radish", "bomdong"]
	for i in seasonal.size():
		levels.farming = i + 1
		board.calendar.played_seconds = i * board.calendar.DAYS_PER_SEASON * board.calendar.DAY_SECONDS
		board.setup(board.inventory, board.grid, board.calendar)
		board.refresh()
		var first := board.cards[0]
		check(first.id == seasonal[i] and first.who == "shop" and first.qty == [3, 5, 7, 9][i], "계절과 숙련도에 맞는 첫 공고 · " + seasonal[i])
		check(board.accept(0) and board.ready_for(["shop"]) == -1, "제철 공고 수락만으로 납품되지 않음")
		var saved := board.snapshot()
		board.refresh()
		check(board.snapshot() == saved, "새로 고침 후에도 제철 주문 보존")
	levels.farming = 10
	levels.foraging = 10
	board.setup(board.inventory, board.grid, board.calendar)
	board.refresh()
	check(board.cards[0].level == 10 and board.cards[0].qty == 11, "최고 레벨 첫 공고는 기존 최대 수량 유지")
	check(board.accept(0) and board.restore(board.snapshot(), board.day), "최고 레벨 공고 수락과 복원")
	levels.farming = 1
	levels.foraging = 1
	board.setup(board.inventory, board.grid, board.calendar)
	var offers := {}
	for day in 150:
		board.calendar.played_seconds = day * board.calendar.DAY_SECONDS
		if day >= 50:
			for i in levels.size():
				levels[levels.keys()[i]] = 1 + (day + i) % 10
		board.refresh()
		var snapshot := board.snapshot()
		var ids := {}
		var hosts := {}
		var skills := {}
		for c in board.cards:
			var skill := board.skill_of(c)
			skills[skill] = true
			ids[c.id] = true
			hosts[c.who] = hosts.get(c.who, 0) + 1
			check(c.level == (1 if skill in ["logging","craft"] else levels[skill]) and board._eligible(c.id), "숙련도와 기본 도끼 주문량")
			check(board.price(c) > 0 and board.price(c) % 5 == 0, "양수인 5원 단위 보상")
			if skill == "farming":
				var crop: Resource = board._pool[c.id].source
				check(crop.planting_level <= levels.farming and board.calendar.season_id in crop.seasons, "제철·누적 해금 작물")
			check(c.id != "split_firewood" and c.id != "pea", "받침대와 상위 수확 도구 없이 수행 가능")
		check(ids.size() == 6 and hosts.values().max() <= 2 and skills.size() == 4, "여섯 공고와 의뢰인 분산")
		board.refresh()
		check(snapshot == board.snapshot(), "당일 다시 열어도 동일한 의뢰")
		if day < 50:
			offers[hash(board.cards)] = true
	check(offers.size() > 40, "1레벨 50일간 계속 추첨")
	# 과거 제작 의뢰는 현재 도끼와 무관하게 수량과 기한을 유지한다.
	board.refresh()
	board.inventory.add_item("felling_axe")
	board.refresh()
	check(board._order_level("logging") == 3 and board._order_level("craft") == 3, "벌목용 도끼 주문량")
	board.inventory.add_item("master_axe")
	board.refresh()
	check(board._order_level("logging") == 5 and board._order_level("craft") == 5, "최고 등급 도끼 주문량")
	board.inventory.remove_item("master_axe", 1)
	board.inventory.remove_item("felling_axe", 1)
	board.refresh()
	var legacy := board.snapshot()
	var index := board.cards.find_custom(func(c): return board.skill_of(c) == "craft")
	var order: Dictionary = legacy.cards[index]
	order.level = 5
	order.qty = 3 if order.id == "wooden_chest" else 9
	order.until = board.day + 2
	check(board.restore(legacy, board.day), "구버전 제작 납품 불러오기")
	board.refresh()
	check(board.cards[index] == order, "제작 납품 수량과 만료일 유지")
	levels.farming = 4
	board.calendar.played_seconds = 240 * board.calendar.DAY_SECONDS
	board.inventory.add_item("mattock")
	board.grid.blocks[Vector2i.ZERO] = true
	check(board._eligible("pea") and board._eligible("split_firewood"), "봄에 괭이와 받침대가 있으면 후보 복귀")

func check_board_rewards(board: Board) -> void:
	# 일반 판매가 기준 사례와 수량이 달라도 한 번만 붙는 공고 보너스.
	for row in [
		["twig", 3, 30], ["shepherds_purse", 1, 30], ["split_firewood", 4, 45],
		["wooden_fence", 2, 55], ["wood", 3, 65], ["spinach", 3, 100],
		["wooden_chest", 1, 125], ["young_radish", 3, 145],
		["young_radish_kimchi", 1, 120], ["honey_strawberry", 9, 2420],
		["glow_mushroom", 1, 45], ["roast_spinach", 1, 75],
	]:
		var card := {"id":row[0], "qty":row[1]}
		check(board.price(card) == row[2], "%s %d개 게시판 보상 %d원" % row)
	check(board.price({"id":"spinach", "qty":3, "paid":90}) == 90, "개편 전 지급한 금액 유지")

func check_all_board_hosts(game: Node) -> void:
	var board: Board = game.requests
	var ui = game.get_node("RequestBoard")
	var home = game.grid.couple_home
	home.set_weather(true, true)
	check(home.resident_feet().is_empty() and game.get_node("HUD/ShopRoom").visible, "부부는 집 안에 있고 플레이어는 상점에 있음")
	for who: String in Board.NAMES:
		var resident := "shopkeeper" if who == "shop" else who
		var item := "wood" if who == "woody" else "spinach"
		var card := {"id":item, "who":who, "level":1, "qty":2}
		board.inventory.add_item(item, card.qty, item if item == "spinach" else "")
		board.cards[0] = card
		check(board.accept(0), "주민 의뢰 수락 · " + who)
		var before: int = board.inventory.quantity(card.id)
		var money: int = board.inventory.money
		var reward := board.price(card)
		var score: int = game.affinity.score(resident)
		var feedback := game.get_node("AffinityFeedback").get_child_count()
		press(KEY_B)
		ui._select(0)
		var button: Button = ui.get_node("Backdrop").get_child(-1).get_child(-1)
		check(button.text == tr("완료하기") and not button.disabled, "게시판 완료 버튼 활성화 · " + who)
		click(button)
		check(card.get("paid") == reward and board.inventory.money == money + reward and board.inventory.quantity(card.id) == before - card.qty, "상점에서 완료 버튼으로 한 번 정산 · " + who)
		check(not ui.receipt_line.is_empty() and game.affinity.score(resident) == score + 1 and not board.complete(0), "감사 인사와 호감도 반영 후 중복 납품 차단 · " + who)
		if who in ["seongho", "eunju"]:
			check(game.get_node("AffinityFeedback").get_child_count() == feedback, "보이지 않는 부부의 야외 하트 생략 · " + who)
		ui.close()
	# 스크립트 오류로 호감도 표시 함수가 중단되면 다음 주민의 하트도 사라진다.
	var effects := game.get_node("AffinityFeedback")
	var prior := effects.get_child_count()
	game._show_affinity({"seongho": 1, "eunju": 1, "shopkeeper": 1})
	check(effects.get_child_count() == prior + 1, "집에 있는 부부를 건너뛴 뒤 상점 주인의 하트 표시")

func check_materials(game: Node) -> void:
	var board: Board = game.requests
	var bag := board.inventory
	var ui = game.get_node("RequestBoard")
	for item in ["wooden_fence", "twig", "wood", "split_firewood"]:
		var id: String = item
		var qty := 3 if id == "split_firewood" else 2
		var card := {"id": id, "who": "woody", "qty": qty, "level": 1}
		if id == "split_firewood":
			board.grid.blocks[Vector2i.ZERO] = true
		board.cards.assign([card])
		board.day = board.calendar.elapsed_days
		check(board.accept(0), "재료 공고 수락")
		if id != "wood":
			bag.add_item(id, qty)
			check(not board.ready(card, ["woody"]), "행동 이력 없는 물품은 납품 불가")
		match id:
			"wooden_fence":
				bag.add_item("wood", 1)
				bag.add_item("twig", 2)
				check(bag.craft("recipe_wooden_fence", 1), "울타리 제작")
			"twig": bag.progression.record_action("gather", id, "", 2)
			"wood": bag.add_item(id, 2)
			"split_firewood":
				bag.progression.record_action("split", "wood")
		var before := bag.quantity(id)
		var money := bag.money
		var price := board.price(card)
		game._meet_woody()
		check(ui.visible and paused, "우디와 대화하면 납품 선택")
		if ui.visible:
			ui._submit()
			ui.close()
		check(bag.quantity(id) == before - qty and bag.money == money + price, "정확한 재료 차감 및 보상")
		check(not board.deliver(0, ["woody"]), "재료 재정산 차단")
	board.cards.clear()
	board.grid.blocks.erase(Vector2i.ZERO)

func check_save(game: Node) -> void:
	var path := "user://request_board_%d.save" % Time.get_ticks_usec()
	game._save.path = path
	game._save_enabled = true
	var saved: Dictionary = game.requests.snapshot()
	check(game._save_game(), "임시 저장")
	game._save_enabled = false
	var other = Main.instantiate()
	other.save_path = path
	other.legacy_calendar_path = path + ".legacy"
	root.add_child(other)
	var data: Dictionary = other._load_game()
	check(not data.is_empty() and other.requests.snapshot() == saved, "수락·정산·위치 복원")
	check(other.inventory.money == game.inventory.money, "정산 잔액 복원")
	other._save_enabled = false
	other.free()
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))

func check_stamp(ui: CanvasLayer, stamp: Texture2D, caption: String) -> void:
	var borders := ui.get_node("Backdrop").find_children("*", "NinePatchRect", true, false)
	var seals := borders.filter(func(n): return n.texture == stamp)
	check(not seals.is_empty(), "의뢰서 도장 그림 · " + caption)
	if not seals.is_empty():
		var labels: Array[Node] = seals[0].get_parent().find_children("*", "Label", false, false)
		check(labels.size() == 1 and labels[0].text == caption, "도장 문구 · " + caption)

func check_quantity(ui: CanvasLayer, count: int, goal: int, color: Color) -> void:
	var amount := tr("%d / %d") % [count, goal]
	var labels := ui.get_node("Backdrop").find_children("*", "Label", true, false)
	check(labels.any(func(n): return n.text == amount and n.get_theme_color("font_color") == color), "수량 강조 · " + amount)

func check_resident_orders(game: Node) -> void:
	var board: Board = game.requests
	var inv := board.inventory
	var ui = game.get_node("RequestBoard")
	var order := Board.ORDER.new()
	order.accepted = true
	inv.add_item("spinach", 3, "spinach")
	check(inv.fulfill_shop_order(order) == 90, "시금치 첫 납품과 게시판 해금")
	var first := board.cards[0].duplicate()
	inv.add_item("premium_apple")
	inv.add_item("mountain_herb_pack")
	board.refresh()
	check(not board.cards.any(board.is_special), "숙련도 이전에는 소지품만으로 특산물 공고가 열리지 않음")
	inv.progression.record_action("till", "", "", 12000)
	inv.progression.record_action("gather", "twig", "", 4400)
	board.refresh()
	var apple := board.cards.find_custom(func(c): return c.id == "premium_apple")
	var herbs := board.cards.find_custom(func(c): return c.id == "mountain_herb_pack")
	check(apple >= 0 and herbs >= 0 and board.cards.size() == 6, "농사와 채집 특산물 각 한 자리")
	if apple < 0 or herbs < 0:
		return
	var offer := board.cards[apple]
	check(offer.who in ["shop", "eunju"] and offer.qty == 1 and board.price(offer) == 80, "특품 사과 판매가와 농작물 보너스")
	check(board.price(board.cards[herbs]) == 110, "산약초 꾸러미의 가공품 보너스")
	board.tutorial_seen = true
	ui.open()
	ui._select(apple)
	ui._submit()
	ui.close()
	check(offer.has("until") and board.accept(herbs) and not board.accept(0), "화면에서 수락하고 동시 진행 한도 유지")
	check(inv.sell({"premium_apple":1}) and inv.add_item("apple"), "수락 후 특품 판매와 일반 과일 준비")
	board.refresh()
	check(board.available(offer) == 0 and not board.deliver(apple, [offer.who]), "특품 주문에 일반 과일 대체 금지")
	check_save(game)
	var saved := board.snapshot()
	for key in ["who", "qty", "level"]:
		var bad := saved.duplicate(true)
		bad.cards[apple][key] = {"who":"woody", "qty":2, "level":5}[key]
		check(not board.restore(bad, board.day), "잘못된 특산물 공고 거절 " + key)
	check(board.restore(saved, board.day), "보유품을 소진한 진행 중 의뢰 복원")
	game.calendar.played_seconds += game.calendar.DAY_SECONDS
	board.refresh()
	check(board.cards[apple] == offer and inv.add_item("premium_apple"), "다음 날 같은 자리와 기한 유지")
	var money := inv.money
	check(not board.deliver(apple, ["woody"]), "다른 주민에게 특산물 전달 차단")
	ui.meet([offer.who], func(): pass)
	check(ui.visible and ui._index == apple, "의뢰인 대화에서 준비된 특산물 선택")
	ui._submit()
	ui.close()
	check(inv.money == money + 80 and inv.quantity("premium_apple") == 0 and inv.quantity("apple") == 1, "지정 품질만 차감하고 정산")
	check(not board.deliver(apple, [offer.who]) and board.price(board.cards[apple]) == 80, "완료 보존과 재지급 방지")
	check_save(game)
	game.calendar.played_seconds += game.calendar.DAY_SECONDS
	check(not board.complete(herbs), "기한이 지난 게시판 공고는 교체 전에도 완료 불가")
	board.refresh()
	check(board.active_count() == 0 and inv.quantity("mountain_herb_pack") == 1, "만료 시 채집품 유지")
	inv.remove_item("mountain_herb_pack", 1)
	inv.remove_item("apple", 1)
	board.refresh()
	check(not board.cards.any(board.is_special), "미수락 공고의 재고가 없으면 기본 공고로 복귀")
	inv.add_item("mixed_fruit_syrup")
	check(not board._eligible("mixed_fruit_syrup"), "혼합 과일청 농사 조건 확인")
	inv.progression.record_action("till", "", "", 52500)
	board.refresh()
	check(board._eligible("mixed_fruit_syrup"), "두 숙련도 충족 시 혼합 과일청 가능")
	inv.remove_item("mixed_fruit_syrup", 1)
	var seen := {}
	for rows in [Board.Orders.FARMING, Board.Orders.FORAGING]:
		for row in rows:
			for id: String in row[2]:
				check(not seen.has(id) and inv.catalog.has(id) and inv.SHOP.accepts_sale(inv.catalog[id]), id + " 고유 판매 품목")
				seen[id] = true
				check(inv.add_item(id), id + " 준비")
				board.setup(inv, game.grid, game.calendar)
				board.refresh()
				var index := board.cards.find_custom(func(c): return c.id == id)
				check(index >= 0 and board.cards[index].who in row[1], id + " 지정 주민 공고")
				if index < 0:
					continue
				var current := board.snapshot()
				board.refresh()
				check(board.snapshot() == current and board.cards[0].id == first.id, id + " 제철 주문과 당일 배치 보존")
				var host: String = board.cards[index].who
				var quoted := board.price(board.cards[index])
				var balance := inv.money
				check(board.accept(index) and board.deliver(index, [host]) and inv.quantity(id) == 0, id + " 수락과 전달")
				check(quoted > inv.catalog[id].sell_price and inv.money == balance + quoted, id + " 표시 보상과 지급액 일치")
	for id in ["premium_apple", "plum_syrup", "apple_juice", "raspberry_jam", "mountain_herb_pack", "beam"]:
		inv.add_item(id)
	var rotated := {}
	for day in 120:
		game.calendar.played_seconds = (day + 3) * game.calendar.DAY_SECONDS
		board.refresh()
		var basic := {}
		var hosts := {}
		for card in board.cards:
			hosts[card.who] = hosts.get(card.who, 0) + 1
			if board.is_special(card):
				rotated[card.id] = true
			else:
				basic[board.skill_of(card)] = true
		check(basic.size() == 4 and hosts.values().max() <= 2 and board.cards.filter(board.is_special).size() == 2, "기본 네 분야와 의뢰인 분산")
	check(rotated.size() == 6, "사계절 동안 여섯 특산물 순환")

func run() -> void:
	var game = Main.instantiate()
	root.add_child(game)
	await process_frame
	var board: Board = game.requests
	var inv = game.inventory
	var ui = game.get_node("RequestBoard")
	var room = game.get_node("HUD/ShopRoom")
	var sign = room.get_node("Layout/BoardSign")
	var hint = room.get_node("BoardHint")
	# 출입 연출을 건너뛰어 입장 벨 재생이 테스트 종료까지 남지 않게 한다.
	room.enter()
	game._finish_entering_shop()
	room.guest.position = Vector2(222,146)
	room._refresh_door_hint()
	press(KEY_SPACE)
	press(KEY_B)
	check(not sign.visible and not hint.visible and not ui.visible and board.cards.is_empty() and not board.tutorial_seen, "첫 납품 이전 잠금")
	var order := Board.ORDER.new()
	order.accepted = true
	inv.add_item("spinach", 3, "spinach")
	check(inv.fulfill_shop_order(order) > 0 and sign.visible and board.cards.size() == 6, "첫 납품 정산 후 해금")
	check_board_rewards(board)
	await process_frame
	room.guest.position = room.entry_position
	room._refresh_door_hint()
	press(KEY_SPACE)
	check(not ui.visible and not hint.visible and not board.tutorial_seen, "입구에서는 Space로 게시판이 열리지 않음")
	room.guest.position = Vector2(222,146)
	room._refresh_door_hint()
	check(room._can_stand(room.guest.position) and hint.visible and not room._near_host(), "채소 매대 앞의 걸을 수 있는 위치에서만 게시판 안내")
	var bag = game.get_node("HUD/Inventory")
	press(KEY_I)
	check(bag.panel.is_visible_in_tree() and not room.is_physics_processing() and not hint.visible, "상점에서 I로 가방을 열면 이동과 게시판 안내 중지")
	press(KEY_B)
	press(KEY_SPACE)
	check(not ui.visible and bag.panel.visible, "가방 뒤 게시판 입력 차단")
	press(KEY_ESCAPE)
	check(not bag.visible and room.is_physics_processing() and hint.visible, "가방을 닫으면 매장 탐색 복귀")
	press(KEY_TAB)
	check(bag.panel.is_visible_in_tree() and not bag.get_node("FieldHUD").is_visible_in_tree(), "Tab으로 필드 UI 없이 가방 열기")
	press(KEY_TAB)
	check(not bag.visible and room.is_physics_processing(), "Tab으로 가방 닫기")
	var arrow: Rect2 = hint.get_node("Arrow").get_global_rect()
	check(hint.text == "Space" and absf(arrow.get_center().x - sign.get_global_rect().get_center().x) <= 1.0 and arrow.end.y <= sign.get_global_rect().position.y + 1, "Space 키 아래 화살표가 게시판 가운데를 가리킴")
	var music: AudioStreamPlayer = game.get_node("SeasonMusic")
	if not music.playing:
		music.play()
	var playback := music.get_stream_playback()
	var volume := music.volume_db
	var clock_before: float = game.calendar.played_seconds
	press(KEY_SPACE)
	check(ui.visible and paused and ui._tutorial and not board.tutorial_seen and not hint.visible, "첫 Space로 안내를 열면 키 표시 숨김")
	await create_timer(0.3).timeout
	check(music.playing and not music.stream_paused and music.get_stream_playback() == playback, "게시판에서 재시작 없이 같은 음악 유지")
	check(is_equal_approx(music.volume_db, volume - 4.0) and game.calendar.played_seconds == clock_before, "게시판에서는 시간 정지와 음악 4dB 감쇠")
	press(KEY_ESCAPE)
	await create_timer(0.3).timeout
	check(is_equal_approx(music.volume_db, volume) and music.get_stream_playback() == playback and music.process_mode == Node.PROCESS_MODE_INHERIT, "닫으면 기존 곡의 음량과 일시 정지 동작 복원")
	playback = null
	check(not board.tutorial_seen and not ui.visible, "안내를 닫기만 하면 완료하지 않음")
	press(KEY_SPACE)
	check(ui._tutorial and not board.tutorial_seen, "공고를 보기 전에는 다시 안내")
	var instructions := PackedStringArray()
	for label in ui.get_node("Backdrop").find_children("*", "Label", true, false):
		instructions.append(label.text)
	var guide := " ".join(instructions)
	check(guide.contains("게시판") and not guide.contains("Space"), "게시판 튜토리얼과 필드 키 표시 분리")
	check(guide.contains("2건") and guide.contains("다음 날까지") and guide.contains("완료하기") and guide.contains("의뢰인"), "첫 이용 안내에 한도·기한·두 가지 납품 방법 표시")
	press(KEY_SPACE)
	check(ui.visible and not hint.visible and not ui._tutorial and ui._index == -1 and board.active_count() == 0 and board.tutorial_seen, "다음 Space로 수락 없이 목록 보기")
	press(KEY_ESCAPE)
	check(hint.visible, "게시판을 닫으면 키 안내 복귀")
	press(KEY_SPACE)
	check(ui.visible and not ui._tutorial and ui._index == -1, "다시 열면 바로 목록 표시")
	press(KEY_ESCAPE)
	var legacy := board.snapshot()
	legacy.erase("tutorial_seen")
	check(board.restore(legacy, board.day) and not board.tutorial_seen, "안내 기록 없는 기존 저장 호환")
	click(sign)
	check(ui.visible and paused and ui._tutorial, "상점 벽면 클릭·첫 안내·배경 정지")
	if ui.visible:
		click(ui.get_node("Backdrop").get_child(0).get_child(-1))
	check(ui.visible and not ui._tutorial and board.tutorial_seen, "공고 보기 클릭")
	press(KEY_ESCAPE)
	check(not ui.visible and not paused, "닫으면 재개")
	room.guest.position = room.entry_position
	room._refresh_door_hint()
	press(KEY_B)
	check(ui.visible and paused and not ui._tutorial, "상점 단축키와 안내 이력 공유")
	var index := board.cards.find_custom(func(c): return board.skill_of(c) == "farming")
	var c := board.cards[index]
	check(c.id == "young_radish" and c.who == "shop" and c.qty == 3, "첫 게시판에 상점 주인의 봄 열무 세 포기 주문")
	var frame = ui.get_node("Backdrop").get_child(0)
	var buttons := frame.get_children().filter(func(n): return n is Button and n.theme_type_variation == &"SocketButton")
	check(buttons.size() == 6, "한 화면에 여섯 공고")
	click(buttons[index])
	check(ui._index == index, "공고 클릭으로 상세 열기")
	if ui._index != index:
		ui._select(index)
	click(ui.get_node("Backdrop").get_child(-1).get_child(-1))
	check(c.has("until") and ui._index == -1, "수락하고 목록 복귀")
	check_stamp(ui, ui.ACTIVE_STAMP, tr("진행 중"))
	check_quantity(ui, 0, c.qty, ui.INK)
	ui._select(index)
	var pending: Button = ui.get_node("Backdrop").get_child(-1).get_child(-1)
	check(pending.text == tr("완료하기") and pending.disabled, "수락 직후 수량이 부족하면 완료 버튼 비활성화")
	click(pending)
	check(c.has("until") and not board.complete(index), "미준비 공고는 클릭과 직접 호출 모두 정산 차단")
	ui.close()
	var other := (index + 1) % 6
	check(board.accept(other) and not board.accept((index + 2) % 6) and not board.accept(index), "동시 두 건 및 중복 수락 차단")
	inv.add_item(c.id, c.qty)
	check(board.available(c) == 0, "수확 이력 없는 품목 제외")
	var rare: String = board._pool[c.id].source.rare_id
	inv.add_item(c.id, c.qty - 1, c.id)
	inv.add_item(rare, 1, c.id)
	var money: int = inv.money
	var price := board.price(c)
	check(price == 190, "일반 열무 2포기와 희귀 1포기의 판매가 128원에 농작물 보너스를 한 번만 적용")
	check(not board.deliver(index, ["woody"]), "다른 주민에게 납품 불가")
	for locale in ["en", "ja", "zh_CN", "ko"]:
		TranslationServer.set_locale(locale)
		await process_frame
		press(KEY_B)
		check_stamp(ui, ui.ACTIVE_STAMP, tr("진행 중"))
		check_quantity(ui, c.qty, c.qty, ui.READY_INK)
		ui._select(index)
		check_stamp(ui, ui.ACTIVE_STAMP, tr("진행 중"))
		check_quantity(ui, c.qty, c.qty, ui.READY_INK)
		var complete: Button = ui.get_node("Backdrop").get_child(-1).get_child(-1)
		check(complete.text == tr("완료하기") and not complete.disabled, "게시판 상세에서 준비한 공고 완료 가능 · " + locale)
		var details := complete.get_parent().find_children("*", "Label", true, false)
		check(details.size() == 6 and details.any(func(n): return n.text == tr("%d원") % price),
			"일반 공고에는 주민·상태·품목·수량·보상·기한만 표시 · " + locale)
		var tasks: String = room.get_node("RequestCorner/ActiveRequest/Content/BoardTasks").text
		var expected := tr("%s %d / %d") % [tr(inv.catalog[c.id].display_name), c.qty, c.qty]
		check(expected in tasks.replace("\u00a0", " ").split("\n"), "체크리스트는 준비 후에도 품목과 수량만 표시 · " + locale)
		ui.close()
	var reward_sound: AudioStreamPlayer = game.get_node("RequestPayment/RewardSound")
	check(not reward_sound.playing, "납품 실패 시 보상음 없음")
	ui.meet([c.who], func(): pass)
	check(ui.visible and ui._index == index, "해당 주민에게 납품창 표시")
	check_stamp(ui, ui.ACTIVE_STAMP, tr("진행 중"))
	var submit: Button = ui.get_node("Backdrop").get_child(-1).get_child(-1)
	check(submit.text == tr("납품하기"), "수량을 채워 의뢰인을 만나면 납품 가능")
	ui.close()
	var score: int = game.affinity.score("shopkeeper")
	press(KEY_B)
	ui._select(index)
	click(ui.get_node("Backdrop").get_child(-1).get_child(-1))
	check(ui._index == index and not ui.receipt_line.is_empty() and game.affinity.score("shopkeeper") == score + 1, "게시판 정산 후 의뢰인 답례와 호감도 반영")
	check(ui.get_node("Backdrop").get_child(-1).get_child(-1).text == tr("목록으로"), "완료한 공고에서 완료 버튼 제거")
	check_stamp(ui, ui.DONE_STAMP, tr("완료", "request_board"))
	ui._submit()
	press(KEY_ESCAPE)
	check(ui.visible and ui._index == -1, "완료 화면에서 목록으로 복귀")
	ui._select(other)
	check(ui.receipt_line.is_empty(), "다른 공고에 이전 의뢰인의 답례를 표시하지 않음")
	ui.close()
	check(reward_sound.playing, "게시판 납품 정산 시 보상음 재생")
	check(c.get("paid") == price and inv.money == money + price and not board.complete(index) and not board.deliver(index, [c.who]), "게시판과 대화에서 중복 정산 차단")
	check(inv.quantity(c.id) == c.qty and inv.quantity(rare) == 0, "수확한 일반·희귀만 차감")
	check_save(game)
	var invalid := board.snapshot()
	invalid.cards[0].qty = 0
	check(not board.restore(invalid, board.day), "잘못된 수량 복원 차단")
	var pinned := board.cards[other].duplicate()
	var skill := "farming"
	inv.progression.levels[skill] += 1
	inv.progression.level_up.emit(skill, inv.progression.level(skill))
	check(board.cards[other] == pinned, "승급해도 수락한 의뢰 보존")
	game.calendar.played_seconds = game.calendar.DAY_SECONDS
	board.refresh()
	check(board.cards[other] == pinned and not board.cards[index].has("paid"), "다음 날 완료 교체 및 수락 유지")
	game.calendar.played_seconds *= 2
	board.refresh()
	check(board.active_count() == 0, "이틀 경과 후 만료")
	inv.progression.levels[skill] = 1
	check_all_board_hosts(game)
	check_materials(game)
	board.setup(inv, game.grid, game.calendar)
	check_rotation(board)
	await preload("res://tests/work_fixture.gd").finish_scene(game)
	var late_game = Main.instantiate()
	root.add_child(late_game)
	check_resident_orders(late_game)
	await preload("res://tests/work_fixture.gd").finish_scene(late_game)
	print("게시판 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
