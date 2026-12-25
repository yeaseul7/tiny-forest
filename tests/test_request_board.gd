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
	await process_frame
	room.guest.position = room.entry_position
	room._refresh_door_hint()
	press(KEY_SPACE)
	check(not ui.visible and not hint.visible and not board.tutorial_seen, "입구에서는 Space로 게시판이 열리지 않음")
	room.guest.position = Vector2(222,146)
	room._refresh_door_hint()
	check(room._can_stand(room.guest.position) and hint.visible and not room._near_host(), "채소 매대 앞의 걸을 수 있는 위치에서만 게시판 안내")
	var arrow: Rect2 = hint.get_node("Arrow").get_global_rect()
	check(hint.text == "Space" and absf(arrow.get_center().x - sign.get_global_rect().get_center().x) <= 1.0 and arrow.end.y <= sign.get_global_rect().position.y + 1, "Space 키 아래 화살표가 게시판 가운데를 가리킴")
	press(KEY_SPACE)
	check(ui.visible and paused and ui._tutorial and board.tutorial_seen and not hint.visible, "첫 Space로 안내를 열면 키 표시 숨김")
	var instructions := PackedStringArray()
	for label in ui.get_node("Backdrop").find_children("*", "Label", true, false):
		instructions.append(label.text)
	var guide := " ".join(instructions)
	check(guide.contains("게시판") and not guide.contains("Space"), "게시판 튜토리얼과 필드 키 표시 분리")
	check(guide.contains("2건") and guide.contains("다음 날까지") and guide.contains("납품하기"), "첫 이용 안내에 수락 한도·기한·납품 방법 표시")
	press(KEY_SPACE)
	check(ui.visible and not hint.visible and not ui._tutorial and ui._index == -1 and board.active_count() == 0, "다음 Space로 수락 없이 목록 보기")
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
	check(ui.visible and not ui._tutorial, "공고 보기 클릭")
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
	check(price == Board.Rewards.delivery_price(inv.catalog[c.id].sell_price * (c.qty - 1) + inv.catalog[rare].sell_price), "두 품질 합산 후 올림")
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
		ui.close()
	var reward_sound: AudioStreamPlayer = game.get_node("RequestPayment/RewardSound")
	check(not reward_sound.playing, "납품 실패 시 보상음 없음")
	ui.meet([c.who], func(): pass)
	check(ui.visible and ui._index == index, "해당 주민에게 납품창 표시")
	check_stamp(ui, ui.ACTIVE_STAMP, tr("진행 중"))
	var submit: Button = ui.get_node("Backdrop").get_child(-1).get_child(-1)
	check(submit.text == tr("납품하기"), "수량을 채워 의뢰인을 만나면 납품 가능")
	click(submit)
	check_stamp(ui, ui.DONE_STAMP, tr("완료", "request_board"))
	ui.close()
	check(reward_sound.playing, "게시판 납품 정산 시 보상음 재생")
	check(c.has("paid") and inv.money == money + price and not board.deliver(index, [c.who]), "한 번만 정산")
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
	check_materials(game)
	board.setup(inv, game.grid, game.calendar)
	check_rotation(board)
	await preload("res://tests/work_fixture.gd").finish_scene(game)
	print("게시판 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
