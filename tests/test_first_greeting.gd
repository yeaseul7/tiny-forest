extends SceneTree

const RequestRewards := preload("res://config/request_rewards.gd")
const MAIN := preload("res://game/main.tscn")
const GREETING := preload("res://features/greeting/first_greeting.gd")
var checks := 0
var failures := 0
var path := OS.get_temp_dir().path_join("first-greeting-%d.save" % OS.get_process_id())

func _initialize() -> void:
	preload("res://config/farm_weeds.tres").set("chance_percent", 0) # 이 테스트는 잡초 없는 밭을 사용한다.
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func open_farm() -> Node:
	var game := MAIN.instantiate()
	game.save_path = path
	game.legacy_calendar_path = path + ".legacy"
	change_scene_to_node(game)
	await scene_changed
	return game

# 우디 소개 뒤 함께 보이는 우디 할 일은 test_woody_lessons.gd에서 따로 검증한다.
func visible_request_tasks(game: Node) -> Array:
	var tasks := []
	for row in game.active_request.get_node("Content").get_children():
		if row is HBoxContainer and row.is_visible_in_tree() and row.name != "Woody":
			tasks.append([row.get_node("Body/Goal").text, row.get_node("Mark/Check").is_visible_in_tree()])
	return tasks

func shows_feast_tasks(game: Node, prepared: bool) -> bool:
	return visible_request_tasks(game) == [["내 밭 시금치 3포기 챙기기", prepared], ["이장님 댁에 시금치 전달", false]]

func check_prepared_before_offer() -> void:
	var greeting := GREETING.new()
	greeting.player_name = "나리"
	var inv := preload("res://features/inventory/inventory.gd").new(preload("res://config/initial_inventory.tres"))
	inv.add_item("spinach", 5, "spinach")
	check(inv.credit_request_rewards(greeting.earned_request_rewards(inv)) == 0, "의뢰 수락 전에 재배한 시금치는 아직 정산하지 않음")
	inv.progression.record_action("place", "workbench")
	inv.credit_request_rewards(greeting.earned_request_rewards(inv))
	greeting.feast = GREETING.Feast.ACTIVE
	check(inv.credit_request_rewards(greeting.earned_request_rewards(inv)) == 0 and inv.money == 10, "이미 시금치가 준비되어 있어도 잔치 수락만으로는 입금하지 않음")
	var original := inv.snapshot()
	var invalid := original.duplicate(true)
	invalid.paid_request_rewards["feast_prepare_lettuce"] = -20
	check(not inv.restore_snapshot(invalid) and inv.snapshot() == original, "지급 기록이 손상된 저장을 거절하고 기존 지갑과 지급 이력 보존")
	greeting.workbench_difficulty = GREETING.RequestRewards.Difficulty.HARD
	greeting.feast = GREETING.Feast.DELIVERED
	var earned := greeting.earned_request_rewards(inv)
	check(earned == {"headman_workbench": 40, "feast_deliver_lettuce": 30}, "제작대 난이도 보상과 시금치 전달 일괄 보상")
	check(inv.credit_request_rewards(earned) == 30 and inv.money == 40, "시금치 세 포기 전달에 30원 한 번 지급")
	var previous_save := original.duplicate(true)
	previous_save.money = 7
	previous_save.paid_request_rewards = {"headman_workbench": 60, "feast_prepare_lettuce": 5}
	check(inv.restore_snapshot(previous_save) and inv.money == 7, "이전 지급액 일부를 사용한 잔액도 그대로 복원")
	check(inv.credit_request_rewards(earned) == 25 and inv.money == 32, "구버전에서 준비금 5원을 받은 농장은 전달 시 차액 25원 지급")
	var settled := inv.snapshot()
	check(settled.paid_request_rewards == {"headman_workbench": 60, "feast_deliver_lettuce": 30} and inv.restore_snapshot(settled) and inv.credit_request_rewards(earned) == 0, "합쳐진 영수증을 다시 읽어도 재지급 없음")
	previous_save.paid_request_rewards["feast_prepare_lettuce"] = 20
	previous_save.paid_request_rewards["feast_deliver_lettuce"] = 120
	check(inv.restore_snapshot(previous_save) and inv.paid_request_amount("feast_deliver_lettuce") == 140 and inv.credit_request_rewards(earned) == 0 and inv.money == 7, "종전 금액으로 두 단계 모두 수령한 저장은 실제 합계와 지갑 보존")
	greeting.free()

func check_harvest_grades() -> void:
	var inv := preload("res://features/inventory/inventory.gd").new(preload("res://config/initial_inventory.tres"))
	inv.add_item("spinach", 3, "spinach")
	inv.add_item("red_spinach", 3, "spinach")
	check(inv.deliver_harvest("spinach", GREETING.feast_quantity, "headman") and inv.quantity("spinach") == 0 and inv.harvested_quantity("red_spinach") == 3, "일반 시금치가 충분하면 붉은 시금치는 보존")
	inv.add_item("spinach", 5)
	inv.add_item("red_spinach", 1)
	check(inv.deliver_harvest("spinach", GREETING.feast_quantity, "headman") and inv.quantity("spinach") == 5 and inv.quantity("red_spinach") == 1, "일반 시금치가 지급품이면 직접 수확한 붉은 시금치 세 포기로 전달")
	var after := inv.snapshot()
	check(not inv.deliver_harvest("spinach", GREETING.feast_quantity, "headman") and inv.snapshot() == after, "전달한 수확 기록을 다시 쓸 수 없고 실패 시 소지품과 기록 보존")

func check_seasonal_shop_orders() -> void:
	var crops := {"spring": "young_radish", "summer": "cucumber", "autumn": "autumn_radish", "winter": "bomdong"}
	for season: String in crops:
		var game := MAIN.instantiate()
		root.add_child(game)
		var inv = game.inventory
		var intro = game.get_node("FirstGreeting")
		var order = intro.shop_order
		game.grid.season_id = season
		intro.feast = GREETING.Feast.DELIVERED
		intro.lesson = GREETING.Lesson.ASSIGNED
		game._invite_shopkeeper()
		var foot: Vector2 = intro.meeting_foot(game.grid)
		game.get_node("Farm/Player").position = foot
		game.shop_visit.wait_at_field(foot + Vector2.RIGHT * 16)
		game._try_shopkeeper_greeting()
		key(KEY_SPACE)
		key(KEY_SPACE)
		var expected_seed: String = crops[season] + "_seed"
		check(order.season == season and order.seed_id() == expected_seed, "계절별 첫 주문과 선물 씨앗 일치 · " + season)
		var speech: RichTextLabel = intro.get_node("Dialogue/Speech")
		check(speech.get_parsed_text().contains(inv.catalog[expected_seed].display_name + " 5개"), "첫인사 선물 대사에 씨앗 이름과 지급 수량 표시 · " + season)
		game.grid.season_id = "spring" if season == "winter" else "winter"
		var full := season == "winter"
		if full:
			inv.add_item("wood", inv.available("wood"))
		key(KEY_SPACE)
		check(speech.get_parsed_text().contains(order.terms.portion), "선물 뒤 주문 대사에 수확물 세 개 표시 · " + season)
		var pickup: Node2D = game.get_node("Farm/ItemPickup")
		check(pickup.get_child(0).texture == inv.catalog[expected_seed].icon and not intro.get_node("%RecipeNotice").visible, "제철 씨앗 아이콘을 채집 방식으로 표시 · " + season)
		if full:
			check(inv.quantity(expected_seed) == 0 and inv.snapshot().waiting_rewards.get(expected_seed) == 5 and pickup.get_child(1).text == "수령 대기" and pickup.get_child_count() == 2, "가방이 가득 차면 씨앗 다섯 개 수령 대기")
			var restored = inv.snapshot()
			check(inv.restore_snapshot(restored) and inv.remove_item("wood", 50) and inv.quantity(expected_seed) == 5, "저장 복원 후 공간이 생기면 씨앗 다섯 개 지급")
			inv.remove_item("wood", inv.quantity("wood"))
		else:
			check(pickup.get_child(1).text == "+5" and pickup.get_child(2).playing and pickup.get_child(2).stream == preload("res://assets/audio/result_reward.wav"), "제철 씨앗 획득 시 +5 표시와 획득음 재생 · " + season)
		key(KEY_SPACE)
		key(KEY_SPACE)
		check(order.active(inv) and inv.quantity(expected_seed) == 5 and order.season == season, "대화 도중 계절이 바뀌어도 처음 약속한 씨앗 다섯 개와 같은 주문 유지")
		var crop: Resource = inv.catalog[expected_seed].crop
		inv.add_item("spinach", 3)
		inv.add_item(crop.id, 2)
		inv.add_item(crop.rare_id, 2)
		var shop = game.get_node("HUD/SeedShop")
		await shop._enter()
		var button: Button = shop.get_node("%DeliverOrder")
		check(not button.disabled and button.text == order.terms.handover % 3, "일반·희귀를 함께 건넬 때도 작물과 수량만 안내 · " + season)
		var expected: int = RequestRewards.round_up((inv.catalog[crop.id].sell_price * 2 + inv.catalog[crop.rare_id].sell_price) * 3 / 2)
		button.pressed.emit()
		check(inv.paid_request_amount(order.RECEIPT) == expected and inv.quantity(crop.id) == 0 and inv.quantity(crop.rare_id) == 1 and inv.quantity("spinach") == 3, "일반 두 개와 희귀 한 개의 가치대로 정산하고 남은 작물 보존 · " + season)
		var receipt_amount: Label = game.get_node("RequestPayment/Receipt/Amount")
		check(receipt_amount.is_visible_in_tree() and receipt_amount.text == "의뢰 보상 +%d원" % expected and shop.get_node("%Speech").text == "와, 정말 싱싱하네요! 앞으로 농부님 농장에 자주 부탁드려야겠어요.\n남은 건 저희 가게에 팔아 주세요. 값은 제대로 쳐 드릴게요!", "희귀 작물을 포함한 실제 납품 보상과 감사 인사 표시 · " + season)
		check(expected % 5 == 0 and RequestRewards.round_up(144) == 145 and RequestRewards.round_up(145) == 145, "상점 주문 보상은 5원 단위로 올림 · " + season)
		if season == "spring":
			await shop.conversation_closed
			check(not shop.visible and shop.page == shop.Page.CLOSED, "감사 인사 후 대화창이 저절로 닫힘")
			await shop._enter()
			check(not shop.has_node("%HoeLesson") and shop.get_node("%BuyMenu").has_focus() and order.hoe_harvests == -1, "다시 말을 걸어도 상점 카운터에는 호미 부탁이 없음")
			check(order.can_offer_hoe_lesson(inv) and game.get_node("FirstGreeting").is_request_ready(inv), "첫 납품 뒤 호미 수업은 이장님이 맡음")
		game.free()

func key(code: Key, echo := false) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		event.echo = pressed and echo
		root.push_input(event, true)

func click(at := Vector2(300, 360)) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)

func finish_entry(game: Node) -> void:
	var entry = game.get_node("HouseEntry")
	check(entry.mask.visible, "현관 입력으로 원형 전환 시작")
	if entry.mask.visible:
		await entry.finished

func walk_in_room(room: Node, action: StringName, frames: int) -> void:
	Input.action_press(action)
	for i in frames:
		if room.is_physics_processing():
			room._physics_process(1.0 / 60.0)
	Input.action_release(action)

func movement_key(code: Key, pressed: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	event.echo = echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func check_marker_sizes(game: Node) -> void:
	var field: Sprite2D = game.get_node("Farm/Headman/RequestMarker")
	var room = game.get_node("FirstGreeting/Interior")
	var indoors: Sprite2D = room.request_marker
	room.fit(Rect2(Vector2.ZERO, Vector2(704, 448)))
	var field_bounds := field.get_global_transform_with_canvas() * field.get_rect()
	var room_bounds := indoors.get_global_transform_with_canvas() * indoors.get_rect()
	check(field.texture == preload("res://assets/ui/skill_unread_bubble.png") and indoors.texture == field.texture, "밭과 실내에서 같은 느낌표 말풍선 사용")
	check(field_bounds.size.round() == Vector2(16, 19) and room_bounds.size.round() == Vector2(14, 17), "기본 화면에서 승인된 밭·실내 말풍선 크기")
	check(not field.visible and not indoors.visible, "첫 인사 전에는 두 말풍선을 숨김")

func run() -> void:
	await check_logging_only_request()
	await check_seasonal_shop_orders()
	check_prepared_before_offer()
	check_harvest_grades()
	root.size = Vector2i(704, 448)
	var game = await open_farm()
	check_marker_sizes(game)
	var intro = game.get_node("FirstGreeting")
	var npc = game.get_node("Farm/Headman")
	var player = game.get_node("Farm/Player")
	var foot: Vector2 = player.position
	var start: Vector2 = npc.position
	var slot: int = game.inventory.selected_slot
	check(player.occupied_cell() == game.grid.boundary.gate_cell() and not game.grid.is_farmland(player.occupied_cell()), "밭 밖 입구에서 시작")
	check(intro.phase == GREETING.Phase.APPROACH and npc.visible and player.facing == Vector2i.LEFT and not intro.get_node("Dialogue").visible, "마주 볼 이장님 접근")
	key(KEY_SPACE)
	key(KEY_I)
	key(KEY_3)
	key(KEY_K)
	Input.action_press("move_right")
	player._physics_process(0.25)
	Input.action_release("move_right")
	click()
	check(intro.phase == GREETING.Phase.APPROACH and player.position == foot and not game.get_node("HUD").visible, "접근 연출 중 이동·조기 대화·가방 차단")
	check(slot == game.inventory.selected_slot and not player.get_node("Tilling").is_working() and not game.get_node("HUD/Inventory").panel.visible, "연출 입력으로 장비·농지 유지")
	var visit = npc.get_node("Visit")
	check(start.distance_to(game.grid.headman_door) < 1, "첫 방문은 실제 집 문턱에서 시작")
	visit.advance(0.25)
	check(game.get_node("Farm/FarmView")._door_open > 0 and npc.position == start, "집 문이 먼저 열림")
	visit.advance(0.32)
	check(npc.position.y > start.y and npc.get_node("Art/Body")._walk.visible, "이장님 보행 거리와 장화 걸음")
	var forward_steps := {}
	var approach_time := 0.0
	while npc.position.distance_to(start) < game.grid.tile_size * 1.8 and approach_time < 2.0:
		visit.advance(1.0 / 60.0)
		var boots = npc.get_node("Art/Body")._walk
		if boots.animation == &"down" and boots.frame in [0, 2]:
			forward_steps[boots.flip_h] = true
		approach_time += 1.0 / 60.0
	check(forward_steps.size() == 2, "집을 나서서 내려오는 동안 오른발과 왼발을 번갈아 디딤")
	var approach_foot: Vector2 = npc.position
	check(game._save_game(), "집을 나와 걷는 도중 저장")
	game = await open_farm()
	intro = game.get_node("FirstGreeting")
	npc = game.get_node("Farm/Headman")
	player = game.get_node("Farm/Player")
	visit = npc.get_node("Visit")
	check(visit.place == visit.Place.TO_FARM and npc.position.distance_to(approach_foot) < 2.0, "첫 방문도 재접속 시 문으로 되돌아가지 않고 같은 길에서 재개")
	var travel_time := 0.0
	while intro.phase == GREETING.Phase.APPROACH and travel_time < 6.0:
		visit.advance(1.0 / 60.0)
		travel_time += 1.0 / 60.0
	check(0.87 + approach_time + travel_time < 5.5, "기본 농장의 첫 방문은 문을 여는 시간까지 5.5초 안에 도착")
	check(intro.phase == GREETING.Phase.ARRIVAL and intro.get_node("Dialogue/Speech").get_parsed_text() == GREETING.LINES[0] and not npc.get_node("Art/Body")._walk.visible, "플레이어 앞에 멈춰 첫 인사")
	var hint: Button = intro.get_node("%Next")
	check(hint.is_visible_in_tree() and hint.text == "다음" and hint.theme_type_variation == &"DialogueChoice", "다음 대사에는 대화 선택지 모양의 다음 버튼")
	key(KEY_SPACE, true)
	check(intro.phase == GREETING.Phase.ARRIVAL, "키 자동 반복은 대사를 넘기지 않음")
	key(KEY_SPACE)
	check(intro.get_node("Dialogue/Speech").get_parsed_text() == GREETING.LINES[1], "Space로 두 번째 대사")
	click(hint.get_global_rect().get_center())
	check(intro.get_node("Dialogue/Speech").get_parsed_text() == GREETING.LINES[2] and player.interaction_blocked, "다음 버튼 클릭 한 번에 한 줄만 넘겨 이름 질문")
	var input: LineEdit = intro.name_field
	check(input.has_focus() and intro.get_node("%Confirm").disabled, "이름칸 자동 포커스와 빈 이름 거절")
	check(not hint.is_visible_in_tree(), "이름을 쓸 때는 대화 넘기기 안내 숨김")
	click(intro.get_node("%Confirm").get_global_rect().get_center())
	key(KEY_ENTER)
	check(intro.phase == GREETING.Phase.NAME, "빈 이름은 클릭이나 Enter로 확정 불가")
	input.grab_focus()
	input.edit()
	for ch in "  [b]나리  ":
		var letter := InputEventKey.new()
		letter.pressed = true
		letter.unicode = ch.unicode_at(0)
		root.push_input(letter, true)
	await process_frame
	check(input.text == "  [b]나리  " and not intro.get_node("%Confirm").disabled, "한글과 일반 문자가 실제 입력칸으로 전달됨")
	check(game._save_game(), "입력 도중 저장")
	game = await open_farm()
	intro = game.get_node("FirstGreeting")
	check(intro.phase == GREETING.Phase.NAME and intro.name_field.text == "  [b]나리  ", "이름 초안 복구")
	click(intro.get_node("%Confirm").get_global_rect().get_center())
	check(intro.phase == GREETING.Phase.COMPLIMENT and intro.player_name == "[b]나리", "확인 버튼은 양끝 공백을 정리하고 칭찬 한 문장만 진행")
	var stored: Dictionary = preload("res://game/game_save.gd").new().read(path)
	check(stored.get("player_name") == "[b]나리" and not stored.has("name_draft") and stored.get("first_greeting") == GREETING.Phase.COMPLIMENT, "확정한 이름과 대화 위치 즉시 저장")
	check(intro.get_node("Dialogue/Speech").get_parsed_text() == "[b]나리라… 앞으로 잘 부탁하네!", "이름에 있는 대괄호도 글자로 표시")
	intro.player_name = "예슬"
	intro._present_speech()
	check(intro.get_node("Dialogue/Speech").get_parsed_text() == "예슬이라… 앞으로 잘 부탁하네!", "받침 있는 이름은 '이라'로 부름")
	intro.player_name = "[b]나리"
	check(game._save_game(), "이름을 부르는 대사에서 저장")
	game = await open_farm()
	intro = game.get_node("FirstGreeting")
	check(intro.phase == GREETING.Phase.COMPLIMENT and intro.get_node("Dialogue/Speech").get_parsed_text().begins_with("[b]나리라"), "재실행 시 이름과 해당 대사 복원")
	for line in range(GREETING.LINES.find("여기 작은 집과 밭은 한동안 비어 있었다네."), GREETING.LINES.size()):
		key(KEY_SPACE)
		check(intro.get_node("Dialogue/Speech").get_parsed_text() == GREETING.LINES[line], "첫 만남 %d번째 대사" % (line + 1))
	check(intro.phase == GREETING.Phase.ASK_WORKBENCH and intro.get_node("Dialogue/Speech").get_parsed_text() == GREETING.LINES.back(), "설치 부탁까지 조작 잠금")
	check(not game.active_request.is_visible_in_tree(), "부탁 대화가 끝나기 전에는 패널 숨김")
	hint = intro.get_node("%Next")
	check(hint.is_visible_in_tree() and hint.text == "수락", "제작대 설치를 부탁하는 마지막 대사는 수락 버튼")
	player = game.get_node("Farm/Player")
	var dialogue_foot: Vector2 = player.position
	movement_key(KEY_D, true)
	movement_key(KEY_DOWN, true)
	click()
	check(not intro.visible and not game.get_node("Farm/Player").interaction_blocked and game.get_node("HUD").visible, "마지막 질문 확인 후 조작 복귀")
	check(not game.get_node("Farm/Player/Tilling").is_working(), "마지막 클릭은 농사 입력에서 제외")
	movement_key(KEY_D, true, true)
	movement_key(KEY_DOWN, true, true)
	for frame in 60:
		player._physics_process(1.0 / 60.0)
	check(player.position == dialogue_foot and not player.is_moving, "마지막 클릭 뒤 대화 중 눌린 두 방향과 자동 반복으로 걷지 않는다")
	movement_key(KEY_RIGHT, true)
	player._physics_process(1.0 / 60.0)
	check(player.position.x > dialogue_foot.x and player.position.y == dialogue_foot.y, "대화에서 누르고 있던 D와 별개로 새 오른쪽 방향키 이동")
	movement_key(KEY_RIGHT, false)
	movement_key(KEY_D, true, true)
	player._physics_process(1.0 / 60.0)
	check(not player.is_moving, "오른쪽 방향키를 떼면 대화에서 누른 D의 반복 입력으로 걷지 않음")
	movement_key(KEY_D, false)
	movement_key(KEY_D, true)
	player._physics_process(1.0 / 60.0)
	check(player.position.x > dialogue_foot.x and player.position.y == dialogue_foot.y, "다시 누른 오른쪽 키만 즉시 이동한다")
	movement_key(KEY_D, false)
	movement_key(KEY_DOWN, false)
	var stopped: Vector2 = player.position
	player._physics_process(1.0 / 60.0)
	check(player.position == stopped and not player.is_moving, "키를 놓으면 그 위치에 멈춘다")
	var bag = game.get_node("HUD/Inventory")
	npc = game.get_node("Farm/Headman")
	var origin: Vector2 = npc.position
	var keeper = game.get_node("Farm/FarmView").shopkeeper
	await create_timer(0.35).timeout
	check(npc.visible and not keeper.visible and game.shop_visit.place == game.shop_visit.Place.HOME, "첫 의뢰 때 이장님은 밭에서, 사장님은 상점 안에서 대기")
	check(not npc.get_node("RequestMarker").visible, "아직 제작대를 설치하지 않았으면 이장님 머리 위는 비어 있음")
	check(not game.has_node("HUD/WorkbenchGoal") and game.inventory.selected_slot == 0, "첫 대화가 끝나도 퀵슬롯에 목표 말풍선 없이 맨손 유지")
	check(visible_request_tasks(game) == [["목조 제작대 설치하기", false]], "첫 대화를 마치면 미체크 상태의 제작대 설치 한 항목 표시")
	check_headman_approach(game)
	await process_frame
	click(bag.quick_slots[1].get_global_rect().get_center())
	game._process(0)
	var placement_plaque: Control = bag.get_node("%PlacementPanel/Plaque")
	check(game.inventory.selected_slot == 1 and placement_plaque.is_visible_in_tree() and not placement_plaque.tooltip_text.is_empty(), "슬롯 클릭으로 단일 설치 도움말 표시")
	check(not npc.visible and not keeper.visible, "첫 설치 모드에 들어간 즉시 두 주민을 함께 숨김")
	check_placement_directions(game)
	key(KEY_ESCAPE)
	check(npc.visible and npc.position == origin and not keeper.visible, "설치 취소 시 밭의 이장님만 복귀하고 사장님은 상점 안에서 대기")
	check(not game.has_node("HUD/WorkbenchGoal") and game.inventory.quantity("workbench") == 1, "취소 시 목표 안내 없이 제작대 보존")
	check(game.inventory.money == 0, "부탁 수락이나 설치 취소로는 보상 미지급")
	key(KEY_I)
	check(game.get_node("HUD/Inventory").panel.visible and not game.active_request.is_visible_in_tree(), "가방에서 필드 부탁 숨김")
	key(KEY_I)
	check(visible_request_tasks(game) == [["목조 제작대 설치하기", false]], "가방을 닫으면 미설치 부탁 복귀")
	key(KEY_TAB)
	var request_visibility: Array[bool] = []
	var record_visibility := func(): request_visibility.append(game.active_request.is_visible_in_tree())
	game.active_request.visibility_changed.connect(record_visibility)
	key(KEY_K)
	check(bag.skills_panel.visible and request_visibility.is_empty(), "가방에서 숙련도로 바로 전환할 때 필드 목표는 계속 숨김")
	key(KEY_ESCAPE)
	game.active_request.visibility_changed.disconnect(record_visibility)
	check(request_visibility == [true] and visible_request_tasks(game) == [["목조 제작대 설치하기", false]], "숙련도를 닫으면 미완료 제작대 목표를 한 번만 다시 표시")
	key(KEY_TAB)
	click(bag.get_node("%Close").get_global_rect().get_center())
	check(not bag.panel.visible and visible_request_tasks(game) == [["목조 제작대 설치하기", false]], "가방 닫기 버튼으로도 제작대 목표 복귀")
	game.get_node("Farm/Player").position = game.grid.cell_center(game.grid.bed_rect.get_center())
	var saved_foot: Vector2 = game.get_node("Farm/Player").position
	check(game._save_game(), "인사 후 농장 저장")
	var snapshot: Dictionary = preload("res://game/game_save.gd").new().read(path)
	check(not snapshot.has("first_greeting") and snapshot.player_name == "[b]나리", "완료 시 구버전 농장과 같은 저장 형식")
	game = await open_farm()
	check(not game.get_node("FirstGreeting").visible and not game.get_node("Farm/Headman").visible and game.get_node("Farm/Player").position == saved_foot, "일반 저장은 기존 위치에서 재개")
	check(visible_request_tasks(game) == [["목조 제작대 설치하기", false]], "설치 전 저장을 불러오면 진행 중인 부탁 복구")
	game.inventory.select_slot(1)
	var actor = game.get_node("Farm/Player")
	actor.get_node("Tilling").clear_mouse_target()
	npc = game.get_node("Farm/Headman")
	var cell: Vector2i = game.grid.cell_at(origin)
	var grid = game.grid
	# 클릭 대상 바로 다음 칸에 주민이 있어야 두 칸 전체의 겹침을 검증한다.
	var second_cell_found := false
	for direction: Vector2i in [Vector2i.RIGHT, Vector2i.UP, Vector2i.LEFT, Vector2i.DOWN]:
		var rotation := int(direction.x == 0)
		var target := cell - direction
		var standing := target - direction
		if grid.can_place_workbench(target, standing, rotation) and grid.workbench_footprint(target, standing, rotation).has_point(cell):
			actor.position = grid.cell_center(standing)
			actor.facing = direction
			actor.placement.rotation_index = rotation
			second_cell_found = true
			break
	check(second_cell_found, "제작대 두 번째 칸이 이장님 자리인 설치 가능 위치")
	actor.refresh_visual()
	key(KEY_SPACE)
	check(game.grid.bench_bounds.has_area() and game.inventory.quantity("workbench") == 0, "실제 설치 성공과 제작대 한 개 소비")
	check(game.inventory.money == 10 and game.inventory.quantity("spinach_seed") == 5, "첫 설치 보상과 기본 시금치 씨앗 다섯 개 확인")
	check(game.get_node("RequestPayment/Receipt").is_visible_in_tree() and game.get_node("RequestPayment/Receipt/Amount").text == "의뢰 보상 +10원", "설치 현장에서 실제 입금액 표시")
	check(npc.get_node("RequestMarker").is_visible_in_tree(), "제작대를 놓은 순간 비켜나는 이장님 위에 보고 말풍선 표시")
	check(visible_request_tasks(game) == [["목조 제작대 설치하기", true], ["이장님 찾아가기", false]], "제작대 설치 직후 설치 완료와 이장님께 알리기를 할 일로 표시하고 잔치 부탁은 숨김")
	await process_frame
	var expanded_size: Vector2 = game.active_request.size
	var indicator: Label = game.active_request.get_node("FoldIndicator")
	check(indicator.is_visible_in_tree() and indicator.text == "▲", "펼친 미션 박스 오른쪽에 접기 표시")
	click(game.active_request.get_node("Content/Prepare").get_global_rect().get_center())
	var summary: Label = game.active_request.get_node("Summary")
	check(summary.is_visible_in_tree() and summary.text == "미션 (1)" and visible_request_tasks(game).is_empty(), "두 단계짜리 부탁은 박스를 접으면 미션 한 개로 표시")
	await process_frame
	check(game.active_request.size.x == expanded_size.x and game.active_request.size.y < expanded_size.y and indicator.text == "▼", "접으면 가로 폭을 유지하고 한 줄 높이와 펼치기 표시로 변경")
	click(indicator.get_global_rect().get_center())
	check(indicator.text == "▲", "화살표를 눌러 펼치면 접기 표시 복원")
	check(not summary.is_visible_in_tree() and visible_request_tasks(game).size() == 2, "접힌 박스를 클릭하면 두 단계와 완료 표시 복원")
	check(game.inventory.progression.completed_count("farming") == 1 and game.inventory.progression.level("farming") == 1, "설치만 마치면 농사 의뢰 1/5")
	check(grid.bench_bounds.has_point(origin) and npc.visible and not grid.bench_bounds.has_point(npc.position) and not game.get_node("FirstGreeting").visible, "두 번째 칸의 이장님이 설치 완료 직후 바깥에 나타나고 대화는 열리지 않음")
	var step_start: Vector2 = npc.position
	var destination: Vector2 = game.get_node("StructurePlacement/Residents").snapshot().Headman
	check(step_start != destination and game._save_game(), "비켜나는 도중 도착 위치를 저장")
	await create_timer(0.3).timeout
	check(npc.position == destination and grid.resident_can_stand(grid.cell_at(destination)) and grid.cell_at(destination) != actor.occupied_cell(), "빈 이웃 칸에서 걸음을 마침")
	check(game._save_game(), "설치 완료 저장")
	game = await open_farm()
	check(game.get_node("FirstGreeting").player_name == "[b]나리" and visible_request_tasks(game) == [["목조 제작대 설치하기", true], ["이장님 찾아가기", false]], "설치한 농장 재개 시 이장님께 알리기 할 일 유지")
	check(game.inventory.money == 10 and not game.get_node("RequestPayment/Receipt").visible, "설치 보상은 재접속 시 재지급·재표시되지 않음")
	npc = game.get_node("Farm/Headman")
	actor = game.get_node("Farm/Player")
	check(npc.visible and npc.position == destination, "다시 열어도 옮겨 선 주민 위치 복구")
	check(npc.get_node("RequestMarker").is_visible_in_tree(), "아직 보고하지 않은 제작대는 재접속 후에도 말풍선 표시")
	actor.position = destination + Vector2.DOWN * grid.tile_size
	actor.facing = Vector2i.UP
	actor.get_node("Tilling").clear_mouse_target()
	key(KEY_SPACE)
	check(game.get_node("FirstGreeting").visible and game.get_node("FirstGreeting/Dialogue/Speech").get_parsed_text() == "오호, 제작대를 잘 놓았구먼!", "직접 말을 걸면 제작대 설치 칭찬으로 대화 시작")
	game = await check_feast_request(game)
	await check_later_placements(game, game.get_node("Farm/Headman"))
	unload_current_scene()
	await process_frame
	check_obstacle_approach()
	check_shopkeeper_visit()
	await check_legacy_shop_visit()
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	print("이장님 첫 인사 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func check_obstacle_approach() -> void:
	var scene := MAIN.instantiate()
	root.add_child(scene)
	var intro = scene.get_node("FirstGreeting")
	var npc: Node2D = scene.get_node("Farm/Headman")
	var grid = scene.grid
	var visitor = npc.get_node("Visit")
	for kind: String in ["제작대", "상점 주인", "나무"]:
		intro.begin(scene.get_node("Farm/Player"), npc, GREETING.Phase.APPROACH)
		var start := npc.position
		var goal := GREETING.headman_foot(grid)
		var lane: PackedVector2Array = grid.village_paths.headman
		var middle := lane[0].lerp(lane[1], 0.5)
		var obstacle := Rect2(middle - Vector2(20, 14), Vector2(40, 28))
		var keeper = scene.get_node("Farm/FarmView").shopkeeper
		var keeper_home: Vector2 = keeper.position
		match kind:
			"제작대": grid.bench_bounds = obstacle
			"상점 주인":
				scene.get_node("StructurePlacement/Residents").register(keeper, middle)
				obstacle = Rect2(middle - Vector2(9, 4), Vector2(18, 8))
			"나무":
				grid.register_tree(middle + Vector2.DOWN * 5, 0)
				obstacle = Rect2(middle - Vector2(5, 4), Vector2(10, 6))
		var clear := true
		var detour := 0.0
		for frame in 1200:
			var before := npc.position
			visitor.advance(1.0 / 60.0)
			clear = clear and not obstacle.has_point(npc.position) and before.distance_to(npc.position) <= grid.tile_size * visitor.walk_tiles_per_second / 60.0 + 0.001
			detour = maxf(detour, npc.position.distance_to(Geometry2D.get_closest_point_to_segment(npc.position, start, goal)))
			if intro.phase != GREETING.Phase.APPROACH:
				break
		check(clear and detour > 4.0 and npc.position.is_equal_approx(goal) and intro.phase == GREETING.Phase.ARRIVAL, "첫 인사에서 %s 둘레를 걸어 대화 위치에 도착" % kind)
		if kind == "상점 주인":
			scene.get_node("StructurePlacement/Residents").register(keeper, keeper_home)
		grid.bench_bounds = Rect2()
	scene.free()

func check_headman_approach(game: Node) -> void:
	var player = game.get_node("Farm/Player")
	var npc: Node2D = game.get_node("Farm/Headman")
	var intro = game.get_node("FirstGreeting")
	var work = player.get_node("Tilling")
	var original: Vector2 = player.position
	var tile: float = game.grid.tile_size
	player.position = npc.position + Vector2.RIGHT * 2 * tile
	player.facing = Vector2i.RIGHT
	work.clear_mouse_target()
	key(KEY_SPACE)
	check(not intro.visible, "대화 거리 밖에서는 Space로 이장님을 부르지 않음")
	work.cancel()
	player.position = npc.position + Vector2.RIGHT * tile
	game._follow_player()
	click(game.active_request.get_global_rect().end + Vector2(8, 8))
	check(not intro.visible, "이장님 곁에서 다른 곳을 클릭하면 대화가 열리지 않음")
	game._process(0)
	check(game.active_request.is_visible_in_tree() and not game.get_node("HUD/WorkStatus").is_visible_in_tree(), "제작대 설치 부탁 아래에는 이장님 근접 대화 안내를 숨김")
	key(KEY_SPACE)
	check(intro.visible and intro.get_node("Dialogue/Speech").get_parsed_text().begins_with("제작대는 놓았나?"), "커서와 시선에 관계없이 Space로 진행 중인 설치 부탁 확인")
	key(KEY_SPACE)
	check(not intro.visible and intro.feast == GREETING.Feast.NOT_OFFERED, "미설치 시 한 번의 안내로 대화를 끝내고 다음 부탁 보류")
	movement_key(KEY_RIGHT, true)
	player._physics_process(1.0 / 60.0)
	check(player.is_moving, "이장님 곁에서 이동 중")
	key(KEY_SPACE)
	check(intro.visible, "걸음을 멈추기 전에도 Space로 대화")
	movement_key(KEY_RIGHT, false)
	key(KEY_SPACE)
	player._physics_process(0.0)
	game._follow_player()
	click(game.get_node("Farm").get_global_transform_with_canvas() * (npc.position + Vector2.UP * tile * 0.5))
	check(intro.visible, "모습을 직접 클릭해도 이장님과 같은 대화 시작")
	key(KEY_SPACE)
	player.position = original
	work.clear_mouse_target()

func check_placement_directions(game: Node) -> void:
	var player = game.get_node("Farm/Player")
	var placement = game.get_node("StructurePlacement")
	for entry in [[KEY_UP, Vector2i.UP], [KEY_LEFT, Vector2i.LEFT], [KEY_DOWN, Vector2i.DOWN], [KEY_RIGHT, Vector2i.RIGHT]]:
		var start: Vector2 = player.position
		movement_key(entry[0], true)
		player._physics_process(1.0 / 60.0)
		movement_key(entry[0], false)
		var stop: Vector2 = player.position
		movement_key(entry[0], true, true)
		player._physics_process(1.0 / 60.0)
		check((stop - start).normalized().is_equal_approx(Vector2(entry[1])) and player.facing == entry[1], "제작대를 든 채 방향키로 즉시 방향 전환")
		check(player.position == stop and not player.is_moving and placement.can_preview() and placement.target_cell() == player.occupied_cell() + entry[1], "키를 뗀 뒤 늦은 반복 입력에도 제자리에 멈추고 바라보는 칸을 설치 대상으로 유지")
		movement_key(entry[0], false)
	movement_key(KEY_LEFT, true)
	movement_key(KEY_A, true)
	movement_key(KEY_LEFT, false)
	player._physics_process(1.0 / 60.0)
	check(player.input_direction() == Vector2i.LEFT and player.is_moving, "같은 방향의 두 키 중 A가 눌려 있으면 계속 이동")
	movement_key(KEY_A, false)
	player._physics_process(0.0)
	var foot: Vector2 = player.position
	movement_key(KEY_UP, true)
	movement_key(KEY_UP, false)
	player._physics_process(1.0 / 60.0)
	check(player.position == foot and placement.target_cell() == player.occupied_cell() + Vector2i.UP, "한 물리 프레임보다 짧은 방향 입력은 걷지 않고 설치할 칸만 돌림")
	movement_key(KEY_RIGHT, true)
	root.focus_exited.emit()
	movement_key(KEY_RIGHT, true, true)
	movement_key(KEY_DOWN, true)
	player._physics_process(1.0 / 60.0)
	check(player.position.x == foot.x and player.position.y > foot.y, "창 포커스를 잃기 전에 누른 키는 새 방향과 섞이지 않음")
	movement_key(KEY_DOWN, false)
	movement_key(KEY_RIGHT, false)
	player._physics_process(0.0)

func check_feast_request(game: Node) -> Node:
	var marker: Sprite2D = game.get_node("Farm/Headman/RequestMarker")
	check(not marker.visible, "보고 대화가 열린 순간 이장님의 말풍선을 숨김")
	var speech: RichTextLabel = game.get_node("FirstGreeting/Dialogue/Speech")
	key(KEY_SPACE)
	check(speech.get_parsed_text() == "이제 이곳도 조금씩 농장다운 모습을 갖추겠군." and game.get_node("FirstGreeting").feast == GREETING.Feast.NOT_OFFERED, "부탁을 수락하기 전에 농장 칭찬부터 이어 감")
	var hint: Button = game.get_node("FirstGreeting/%Next")
	check(hint.is_visible_in_tree() and hint.text == "다음", "다시 말을 걸었을 때 다음 버튼")
	click()
	check(speech.get_parsed_text() == "마침 오늘 저녁에 시금치나물을 해 먹을까 생각 중이었다네.", "저녁 시금치나물을 이유로 부탁")
	click()
	check(speech.get_parsed_text() == "처음에 챙겨 준 시금치 씨앗이 다섯 개였지?", "시작 씨앗 다섯 개 안내")
	click()
	check(speech.get_parsed_text() == "자네 밭에서 기른 시금치 세 포기만 우리 집으로 가져다주겠나?", "이장님이 부탁할 수량과 전달 장소 명시")
	click()
	check(hint.text == "다음" and speech.get_parsed_text() == "물론, 정성껏 기른 작물이니 값은 제대로 쳐주겠네!", "시금치 값 약속 뒤 우디 소개로 이어 감")
	click()
	click()
	check(speech.get_parsed_text().contains("우디라고 하지"), "시금치를 기다리는 동안 만날 우디 소개")
	click()
	check(speech.get_parsed_text().contains("통나무를 쌓아 둔 집"), "우디 집을 알아볼 단서")
	click()
	check(hint.text == "수락" and speech.get_parsed_text() == "농장을 가꾸는 데 여러모로 도움이 될 테니 한번 만나 보게나.", "시금치 부탁과 우디 소개의 마지막 줄은 수락 버튼")
	check(game.get_node("FirstGreeting").shop_intro == GREETING.ShopIntro.NOT_STARTED, "시금치 부탁의 마지막 대사가 끝나기 전에는 상점 주인이 출발하지 않음")
	key(KEY_SPACE)
	check(game.get_node("FirstGreeting").woody == GREETING.Woody.INTRODUCED and game.active_request.get_node("Content/Woody").is_visible_in_tree(), "부탁을 수락하면 우디 찾아가기도 표시")
	check(shows_feast_tasks(game, false) and game.get_node("FirstGreeting").feast == GREETING.Feast.ACTIVE and not game.get_node("Farm/Player").interaction_blocked, "잔치 대화를 마치면 시금치 준비와 전달을 각각 빈 칸으로 표시")
	var visitor = game.get_node("Farm/Headman/Visit")
	check(visitor.place == visitor.Place.TO_HOME and not game.get_node("StructurePlacement").can_talk_to_headman(), "다음 의뢰 수락 뒤 귀가 중에는 밭에서 보고할 수 없음")
	visitor.advance(1.2)
	check(game.get_node("FirstGreeting").shop_intro == GREETING.ShopIntro.NOT_STARTED and not game.get_node("StructurePlacement").shopkeeper_away, "시금치 부탁을 받은 시점에는 상점에서 영업")
	var returning_foot: Vector2 = game.get_node("Farm/Headman").position
	check(game._save_game(), "귀가 길의 현재 걸음 저장")
	game = await open_farm()
	visitor = game.get_node("Farm/Headman/Visit")
	check(game.get_node("FirstGreeting").shop_intro == GREETING.ShopIntro.NOT_STARTED, "시금치 의뢰 도중 다시 열어도 상점 방문은 대기")
	check(visitor.place == visitor.Place.TO_HOME and returning_foot.distance_to(game.get_node("Farm/Headman").position) < 2, "재접속하면 같은 길 위에서 귀가 재개")
	for frame in 300:
		visitor.advance(0.1)
	check(visitor.place == visitor.Place.HOME and not game.get_node("Farm/Headman").visible, "집 문턱까지 걸은 주민은 실내에서 기다림")
	game.inventory.select_slot(1)
	key(KEY_ESCAPE)
	check(not game.get_node("Farm/Headman").visible, "설치 모드를 닫아도 실내 주민은 나타나지 않음")
	var actor_at_door = game.get_node("Farm/Player")
	actor_at_door.position = game.grid.headman_door + Vector2.DOWN * game.grid.tile_size
	actor_at_door.facing = Vector2i.UP
	actor_at_door.get_node("Tilling").clear_mouse_target()
	game._follow_player()
	var door_pixel: Vector2 = game.get_node("Farm").get_global_transform_with_canvas() * (game.grid.headman_door + Vector2.UP * game.grid.tile_size * 0.5)
	click(door_pixel)
	var entry = game.get_node("HouseEntry")
	var intro = game.get_node("FirstGreeting")
	check(entry.mask.visible and not intro.visible and game.get_node("HUD").visible and actor_at_door.interaction_blocked, "원이 닫히는 동안 현관 화면을 유지하고 이동 잠금")
	key(KEY_TAB)
	key(KEY_SPACE)
	click(door_pixel)
	check(not game.get_node("HUD/Inventory").panel.visible and not intro.visible, "닫히는 중의 가방·대화·재입장 입력 차단")
	if entry.mask.visible and not intro.visible:
		await intro.visibility_changed
		await process_frame
	check(entry.mask.material.get_shader_parameter("aperture") == 0.0 and intro.visible and not game.get_node("HUD").visible, "화면이 완전히 검을 때 실내로 전환")
	key(KEY_SPACE)
	click()
	await finish_entry(game)
	check(game.get_node("FirstGreeting/Interior").is_visible_in_tree(), "집 문을 실제로 클릭하면 실내에서 주민을 만남")
	key(KEY_SPACE)
	var room = intro.get_node("Interior")
	var outside_foot: Vector2 = actor_at_door.position
	check(not room.get_node("DoorHint").is_visible_in_tree(), "이장님 곁에서 대화를 닫으면 출입문 글씨를 표시하지 않음")
	check(room.is_visible_in_tree() and not intro.get_node("Dialogue").visible and not game.get_node("HUD").visible, "미완료 부탁에서 Space는 대화만 닫고 실내 유지")
	check(not room.request_marker.is_visible_in_tree(), "재료가 부족하면 실내 이장님 머리 위에 느낌표가 없음")
	var threshold: Vector2 = room.layout.to_global(room.DOORWAY.get_center())
	click(threshold)
	key(KEY_ESCAPE)
	key(KEY_TAB)
	check(room.is_physics_processing() and not entry.mask.visible and not game.get_node("HUD/Inventory").panel.visible, "먼 출입문 클릭이나 Esc·가방 입력으로 퇴장하지 않음")
	walk_in_room(room, &"move_right", 32)
	key(KEY_SPACE)
	check(not intro.get_node("Dialogue").visible and not entry.mask.visible, "이장님과 문에서 떨어진 곳에서는 Space를 눌러도 방에 머묾")
	var start_y: float = room.guest.position.y
	walk_in_room(room, &"move_down", 100)
	check(room.is_physics_processing() and room.guest.position.y <= room.FLOOR.end.y, "남쪽 벽은 출입문 너비 안에서만 통과")
	walk_in_room(room, &"move_up", roundi((room.guest.position.y - start_y) * 60.0 / room.WALK_SPEED))
	walk_in_room(room, &"move_left", 32)
	key(KEY_SPACE)
	check(intro.get_node("Dialogue").visible and not entry.mask.visible, "이장님 곁에서 재입장 없이 다시 대화")
	click()
	walk_in_room(room, &"move_down", 56)
	check(room.get_node("DoorHint").is_visible_in_tree() and room.get_node("DoorHint").text == "클릭 / Space · 밖으로 나가기" and actor_at_door.position == outside_foot, "실내에서 걸어서 문에 다가가면 퇴장 안내")
	key(KEY_SPACE)
	await finish_entry(game)
	check(not room.is_visible_in_tree() and game.get_node("HUD").visible and not actor_at_door.interaction_blocked and actor_at_door.facing == Vector2i.DOWN, "문 앞 Space로 퇴장한 뒤 현관에서 바깥을 향해 조작 복구")
	actor_at_door.facing = Vector2i.UP
	actor_at_door.get_node("Tilling").clear_mouse_target()
	speech = game.get_node("FirstGreeting/Dialogue/Speech")
	hint = game.get_node("FirstGreeting/%Next")
	var inv = game.inventory
	inv.add_item("spinach_seed", 5)
	inv.add_item("cucumber", 5, "cucumber")
	inv.add_item("spinach", 5)
	check(shows_feast_tasks(game, false), "씨앗·다른 작물·직접 수확하지 않은 시금치는 준비 체크에서 제외")
	check(inv.money == 10, "지급받은 시금치나 잘못된 품목에 준비 보상 미지급")
	key(KEY_SPACE)
	await finish_entry(game)
	check(inv.quantity("spinach") == 5 and inv.harvested_quantity("spinach") == 0 and not speech.get_parsed_text().begins_with("고맙네!"), "수확 기록 없이 받은 시금치 다섯 포기로는 전달할 수 없음")
	check(game.get_node("FirstGreeting/Interior").visible and speech.get_parsed_text() == "시금치는 다 거뒀나?\n자네 밭에서 세 포기만 거둬 오면 된다네." and hint.text == "닫기", "시금치가 모자라면 현재 부탁만 한 화면으로 안내")
	key(KEY_SPACE)
	inv.add_item("spinach", 2, "spinach")
	key(KEY_SPACE)
	check(inv.quantity("spinach") == 7 and game.get_node("FirstGreeting").feast == GREETING.Feast.ACTIVE, "직접 수확한 시금치가 모자라면 수량과 의뢰 유지")
	key(KEY_SPACE)
	walk_in_room(room, &"move_down", 100)
	check(room.is_visible_in_tree() and room.is_physics_processing() and not entry.mask.visible, "문턱까지 걸어가도 Space 없이는 나가지 않음")
	key(KEY_SPACE)
	await finish_entry(game)
	actor_at_door.facing = Vector2i.UP
	check(inv.harvested_quantity("spinach") == 2 and shows_feast_tasks(game, false), "직접 수확한 시금치가 두 포기면 준비 칸을 비워 둠")
	inv.add_item("red_spinach", 1, "spinach")
	check(shows_feast_tasks(game, true), "일반 두 포기와 붉은 시금치 한 포기를 합쳐 준비 체크")
	check(inv.money == 10 and not game.get_node("RequestPayment/Receipt").visible, "첫 준비 완료는 체크만 표시하고 입금과 영수증 없음")
	var house := game.get_node("Farm/FarmView/HeadmanHouse")
	var request_icon := preload("res://assets/ui/skill_unread_bubble.png")
	for sprite: Sprite2D in house.find_children("*", "Sprite2D", true, false):
		check(sprite.texture != request_icon or not sprite.is_visible_in_tree(), "전달 준비가 끝나도 이장님 댁 위에는 느낌표를 표시하지 않음")
	inv.sell({"red_spinach": 1})
	check(shows_feast_tasks(game, false), "준비한 시금치를 팔면 체크가 즉시 풀림")
	inv.sell({"spinach": 1})
	check(inv.harvested_quantity("spinach") == 1 and game._save_game(), "시금치 판매 후 저장")
	game = await open_farm()
	check(shows_feast_tasks(game, false) and game.get_node("FirstGreeting").feast == GREETING.Feast.ACTIVE, "재접속 후 진행 중인 부탁의 체크 상태 복구")
	inv = game.inventory
	var balance_before_delivery: int = inv.money
	inv.add_item("spinach", 1, "spinach")
	inv.add_item("red_spinach", 1, "spinach")
	inv.assign_slot(4, "spinach")
	check(inv.harvested_quantity("spinach") == 2 and inv.harvested_quantity("red_spinach") == 1 and inv.progression.level("farming") == 1, "두 품질로 세 포기를 채워도 전달 전에는 농사 Lv.1")
	check(game._save_game(), "두 품질의 시금치를 준비한 농장 저장")
	game = await open_farm()
	inv = game.inventory
	check(shows_feast_tasks(game, true), "일반 두 포기와 붉은 시금치 한 포기를 보유한 저장을 열면 준비 완료")
	check(inv.money == balance_before_delivery, "판매·재접속 후 다시 준비해도 추가 지급 없음")
	key(KEY_TAB)
	check(game.get_node("HUD/Inventory").panel.visible, "의뢰가 진행 중일 때 가방 열기")
	key(KEY_TAB)
	var actor = game.get_node("Farm/Player")
	actor.get_node("Tilling").clear_mouse_target()
	game._process(0)
	check(shows_feast_tasks(game, true) and not game.get_node("HUD/WorkStatus").is_visible_in_tree(), "가방을 닫아도 잔치 체크리스트 아래 집 입장 안내를 숨김")
	key(KEY_SPACE)
	key(KEY_SPACE)
	check(inv.harvested_quantity("spinach") == 2 and inv.harvested_quantity("red_spinach") == 1 and game.get_node("FirstGreeting").feast == GREETING.Feast.ACTIVE, "전환을 시작하고 Space를 연타해도 도착 전에 전달하지 않음")
	await finish_entry(game)
	room = game.get_node("FirstGreeting/Interior")
	var badge: Sprite2D = room.request_marker
	check(badge.is_visible_in_tree() and badge.get_parent() == room.host and not game.get_node("FirstGreeting/Dialogue").visible, "보고 가능할 때 실내 이장님 머리 위에 느낌표 표시")
	check(inv.money == balance_before_delivery and inv.harvested_quantity("spinach") == 2 and inv.harvested_quantity("red_spinach") == 1, "집에 들어간 것만으로는 수확물이나 보상을 정산하지 않음")
	walk_in_room(room, &"move_right", 18)
	click(badge.get_global_transform_with_canvas().origin)
	check(badge.is_visible_in_tree() and game.get_node("FirstGreeting").feast == GREETING.Feast.ACTIVE, "먼 곳에서 느낌표를 눌러도 의뢰는 대기")
	walk_in_room(room, &"move_left", 18)
	click(badge.get_global_transform_with_canvas().origin)
	check(not badge.is_visible_in_tree() and game.get_node("FirstGreeting/Dialogue").visible, "곁에서 느낌표를 클릭하면 전달하고 대화 중에는 숨김")
	check(game.get_node("FirstGreeting/Dialogue/Speech").get_parsed_text() == "허허, 아주 싱싱한 시금치구먼!" and inv.quantity("spinach") == 5 and inv.harvested_quantity("spinach") == 0 and inv.quantity("red_spinach") == 0 and inv.harvested_quantity("cucumber") == 5, "일반 두 포기와 붉은 한 포기를 전달하고 다른 수확물과 지급품은 보존")
	check(inv.progression.history.count("deliver", "spinach", "headman") == 2 and inv.progression.history.count("deliver", "red_spinach", "headman") == 1, "실제로 전달한 품질별 수량 기록")
	check(inv.progression.level("farming") == 1 and inv.progression.completed.has("farming_deliver_lettuce"), "시금치 전달을 완료하고 농사 Lv.1에서 비료 제작 의뢰로 이어짐")
	check(inv.slot_item(4) == "spinach" and game.get_node("FirstGreeting").feast == GREETING.Feast.DELIVERED, "전달 뒤 남은 지급품의 퀵슬롯과 미션 완료 반영")
	check(inv.money == balance_before_delivery + 30 and game.get_node("RequestPayment/Receipt").is_visible_in_tree() and game.get_node("RequestPayment/Receipt/Amount").text == "의뢰 보상 +30원", "실내 전달과 동시에 30원 입금 및 보상 표시")
	var greeting = game.get_node("FirstGreeting")
	check(greeting.lesson == GREETING.Lesson.INVITED, "시금치를 건네면 농사 비법 의뢰 대기")
	for line in range(1, GREETING.FEAST_THANKS_LINES.size()):
		key(KEY_SPACE)
		check(greeting.get_node("Dialogue/Speech").get_parsed_text() == GREETING.FEAST_THANKS_LINES[line], "납품 완료 %d번째 대사" % (line + 1))
	check(game.get_node("FirstGreeting/%Next").text == "수락", "다시 찾아오라는 부탁으로 끝나는 마지막 줄은 수락 버튼")
	key(KEY_SPACE)
	check(not game.get_node("FirstGreeting/Dialogue").visible and greeting.lesson == GREETING.Lesson.INVITED and greeting.get_node("RoomRequestCorner").visible, "감사 대화를 닫으면 실내에 새 의뢰 표시")
	check(greeting.get_node("RoomRequestCorner/ActiveRequest/Content/Title").text == "이장님의 농사 비법" and greeting.get_node("RoomRequestCorner/ActiveRequest/Content/Action/Body/Goal").text == "이장님 찾아가기", "이장님의 농사 비법 · 이장님 찾아가기")
	check(room.request_marker.is_visible_in_tree() and greeting.shop_intro == GREETING.ShopIntro.NOT_STARTED, "새 의뢰를 알리는 느낌표를 표시하고 집 안에서는 상점 주인이 출발하지 않음")
	game = await open_farm()
	check(game.inventory.money == balance_before_delivery + 30 and not game.get_node("RequestPayment/Receipt").visible, "감사 대화 중 재접속해도 보상과 영수증은 한 번")
	check(visible_request_tasks(game) == [["이장님 찾아가기", false]] and game.get_node("FirstGreeting").feast == GREETING.Feast.DELIVERED, "재실행하면 시금치 부탁 대신 농사 비법 의뢰 표시")
	check(not game.get_node("Farm/Headman/RequestMarker").visible, "전달을 끝낸 농장을 다시 열면 보고 말풍선이 생기지 않음")
	check(game.get_node("FirstGreeting").shop_intro == GREETING.ShopIntro.NOT_STARTED and not game.get_node("StructurePlacement").shopkeeper_away, "이장님께 다시 찾아가 제작법을 배우기 전에는 상점 주인이 찾아오지 않음")
	var save := preload("res://game/game_save.gd").new()
	save.path = path
	var legacy: Dictionary = save.read(path)
	await check_fertilizer_lesson(game)
	unload_current_scene()
	await process_frame
	legacy.erase("fertilizer_lesson")
	legacy.inventory.erase("paid_request_rewards")
	legacy.inventory.money = 17
	var old_book: Dictionary = legacy.inventory.progression
	old_book.levels.farming = 2
	old_book.history.erase("place/workbench/")
	old_book.history.erase("deliver/spinach/headman")
	old_book.history.erase("deliver/red_spinach/headman")
	old_book.completed = ["farming_first_harvest"]
	old_book.unread_missions = ["farming_first_harvest"]
	old_book.unread_levels.clear()
	check(save.write(legacy), "제작대와 전달 완료만 기록한 이전 농장 파일 작성")
	game = await open_farm()
	var book = game.inventory.progression
	check(game.inventory.money == 57, "지급 이력이 없는 완료 저장은 제작대 10원과 전달 30원을 기존 잔액에 한 번 합산")
	check(book.level("farming") == 2 and not book.completed.has(GREETING.FERTILIZER_MISSION) and book.history.count("place", "workbench") == 1 and book.history.count("deliver", "lettuce", "headman") == 5 and book.history.count("deliver", "spinach", "headman") == 0, "이전 농장의 Lv.2와 납품 기록을 보존하고 첫 제작 의뢰는 대기")
	check(not book.unread_missions.has("farming_first_harvest") and game.inventory.quantity("spinach") == 5, "이전 농장 복원 시 폐지한 목표 알림 제거와 남은 시금치 보존")
	game.inventory.add_item("spinach", 5)
	game.get_node("Farm/Player/Tilling").clear_mouse_target()
	key(KEY_SPACE)
	await finish_entry(game)
	check(game.get_node("FirstGreeting").visible and game.inventory.quantity("spinach") == 10 and game.inventory.progression.history.count("deliver", "lettuce", "headman") == 5, "다시 대화해도 중복 전달 없음")
	check(game.inventory.money == 57 and game._save_game(), "완료 후 다시 말을 걸어도 추가 보상 없음")
	check(book.learned.has(GREETING.FERTILIZER_RECIPE) and game.get_node("FirstGreeting").lesson == GREETING.Lesson.VINE, "옛 잔치 완료 저장은 기존 제작법을 보존하고 덩굴 설명부터 재개")
	key(KEY_SPACE)
	key(KEY_SPACE)
	key(KEY_SPACE)
	room = game.get_node("FirstGreeting/Interior")
	check(room.is_physics_processing(), "완료된 부탁에서도 대화를 닫으면 실내에 머묾")
	walk_in_room(room, &"move_down", 56)
	click(room.layout.to_global(room.DOORWAY.get_center()))
	await finish_entry(game)
	game = await open_farm()
	check(game.inventory.money == 57 and not game.get_node("RequestPayment/Receipt").visible, "이전 저장을 다시 열어도 보상 이관은 한 번")
	return game

func check_fertilizer_lesson(game: Node) -> void:
	var recipe := GREETING.FERTILIZER_RECIPE
	game.get_node("Farm/Player/Tilling").clear_mouse_target()
	key(KEY_SPACE)
	await finish_entry(game)
	var greeting = game.get_node("FirstGreeting")
	var notice: Control = greeting.get_node("%RecipeNotice")
	check(greeting.lesson == GREETING.Lesson.TEA and greeting.get_node("Dialogue/Speech").get_parsed_text() == GREETING.LESSON_LINES[0] % greeting.player_name and not game.inventory.progression.learned.has(recipe), "다시 찾아가면 이름을 부르며 차 한잔 권하는 인사로 시작")
	key(KEY_SPACE)
	check(greeting.lesson == GREETING.Lesson.CATCH_UP and greeting.get_node("Dialogue/Speech").get_parsed_text() == GREETING.LESSON_LINES[1], "지난번 시금치 이야기로 안부")
	key(KEY_SPACE)
	check(greeting.lesson == GREETING.Lesson.SOIL and not notice.visible, "밭의 잡초를 어떻게 하는지 물음")
	key(KEY_SPACE)
	check(greeting.lesson == GREETING.Lesson.PAST and not notice.visible, "쓸모없는 것이 많지 않다는 이야기")
	key(KEY_SPACE)
	check(greeting.lesson == GREETING.Lesson.OFFER and not notice.visible and not game.inventory.progression.completed.has(GREETING.VISIT_MISSION), "젊을 적 방법을 알려주겠다는 대사와 습득 순간 구분")
	click()
	check(notice.is_visible_in_tree() and greeting.lesson == GREETING.Lesson.VINE and game.inventory.progression.learned.has(recipe) and game.inventory.progression.completed.has(GREETING.VISIT_MISSION), "재료를 말하는 대사에서 실제 제작법과 비료 아이콘 명패를 표시하고 찾아가기 의뢰 완료")
	check(not greeting.get_node("RoomRequestCorner").visible, "배운 직후에도 대화 도중에는 다음 목표 숨김")
	game = await open_farm()
	game.get_node("Farm/Player/Tilling").clear_mouse_target()
	key(KEY_SPACE)
	await finish_entry(game)
	greeting = game.get_node("FirstGreeting")
	check(greeting.lesson == GREETING.Lesson.VINE and game.inventory.progression.learned.has(recipe) and not greeting.get_node("%RecipeNotice").visible, "습득 후 재접속하면 중복 이펙트 없이 덩굴 설명에서 재개")
	key(KEY_SPACE)
	check(greeting.lesson == GREETING.Lesson.HINT and greeting.get_node("Dialogue/Speech").get_parsed_text() == GREETING.LESSON_LINES[6], "잡초를 상점에서 구할 수 있다는 안내")
	key(KEY_SPACE)
	key(KEY_SPACE)
	check(greeting.lesson == GREETING.Lesson.ASSIGNED and greeting.get_node("RoomRequestCorner/ActiveRequest/Content/Action/Body/Goal").is_visible_in_tree(), "마지막 대사를 닫은 뒤 실내에 첫 제작 의뢰 표시")
	await process_frame
	var room_panel: Control = greeting.get_node("RoomRequestCorner/ActiveRequest")
	click(room_panel.get_global_rect().get_center())
	check(room_panel.get_node("Summary").is_visible_in_tree(), "이장님 댁에서도 미션 박스를 클릭해 접기")
	var room = greeting.get_node("Interior")
	check(not room.request_marker.is_visible_in_tree(), "제작법 설명을 마치고 실내를 돌아다닐 때 이미 전달한 의뢰의 느낌표를 숨김")
	walk_in_room(room, &"move_down", 70)
	if room.is_physics_processing():
		key(KEY_SPACE)
	await finish_entry(game)
	await process_frame
	var field_summary: Label = game.active_request.get_node("Summary")
	check(field_summary.is_visible_in_tree() and field_summary.text == "미션 (3)", "실내에서 접은 상태로 퇴장하면 비료 제작·우디·상점 주인 방문 세 미션 표시")
	click(field_summary.get_global_rect().get_center())
	check(visible_request_tasks(game) == [["소똥 비료 1개 만들기", false], ["상점 주인 찾아가기", false]], "밭으로 돌아오면 비료 제작 목표와 농장에 오는 상점 주인을 함께 안내")
	check_farm_timeline(game, false)
	check(greeting.shop_intro == GREETING.ShopIntro.EXPECTED and game.get_node("StructurePlacement").shopkeeper_away, "소똥 비료 제작 미션을 받으면 제작 전에 사장님이 출발")
	game = await check_shop_introduction(game)
	greeting = game.get_node("FirstGreeting")
	var inv = game.inventory
	var wallet: int = inv.money
	check(inv.purchase("weed") and inv.money == wallet - 3, "의뢰 보상금으로 상점 잡초 구입")
	var vine_cell: Variant = game.grid.forage.find_key(inv.catalog["vine"])
	check(vine_cell != null and game.grid.gather(vine_cell, inv), "밭 주변에서 덩굴 한 줄기 채집")
	inv.grant_reward("fertilizer", 1)
	var count: int = inv.quantity("fertilizer")
	var vine_count: int = inv.quantity("vine")
	var bench = game.get_node("HUD/Workbench")
	var player = game.get_node("Farm/Player")
	player.position = Vector2(game.grid.bench_bounds.get_center().x, game.grid.bench_bounds.end.y + 8)
	player.facing = Vector2i.UP
	player.get_node("Tilling").clear_mouse_target()
	key(KEY_SPACE)
	check(bench.visible, "설치한 목조 제작대 열기")
	bench._category_chosen("자원 가공품")
	bench.slots[recipe].pressed.emit()
	bench.get_node("%Make").pressed.emit()
	bench.job.advance(1)
	bench.get_node("%CancelCraft").pressed.emit()
	check(greeting.lesson == GREETING.Lesson.ASSIGNED and inv.quantity("vine") == vine_count and inv.progression.level("farming") == 1, "비료 보유 및 제작 취소 시 농사 Lv.1과 재료 보존")
	bench.get_node("%Make").pressed.emit()
	bench.job.advance(2)
	check(greeting.lesson == GREETING.Lesson.COMPLETE and inv.quantity("fertilizer") == count + 1 and inv.quantity("vine") == vine_count - 1, "잡초·덩굴로 비료가 완성되면 가방에 보관하고 즉시 완료")
	check(inv.progression.level("farming") == 2 and inv.progression.completed.has(GREETING.FERTILIZER_MISSION), "상점 의뢰를 먼저 끝낸 경우 마지막 비료 제작으로 농사 Lv.2 달성")
	bench.close()
	game = await open_farm()
	check(game.get_node("FirstGreeting").lesson == GREETING.Lesson.COMPLETE and visible_request_tasks(game).is_empty() and game.inventory.quantity("fertilizer") == count + 1, "완료를 복원한 뒤 목표가 다시 뜨지 않음")
	check(game.active_request.get_node("Content/Woody").is_visible_in_tree() == (game.get_node("FirstGreeting").woody == GREETING.Woody.INTRODUCED), "아직 만나지 않은 우디 찾아가기만 남김")
	check_farm_timeline(game, true)
	var save := preload("res://game/game_save.gd").new()
	save.path = path
	unload_current_scene()
	await process_frame
	var old := save.read(path)
	var npc_tasks := [GREETING.FERTILIZER_MISSION, GREETING.ShopOrder.RECEIPT, GREETING.ShopOrder.HOE_MISSION]
	for id in npc_tasks:
		old.inventory.progression.completed.erase(id)
	check(save.write(old), "의뢰 자체에만 완료 이력이 남은 이전 저장 작성")
	game = await open_farm()
	check(game.inventory.progression.level("farming") == 2 and game.inventory.progression.completed.has_all(npc_tasks), "이전 저장의 비료 제작·첫 주문·호미 수확 완료를 복원")
	check(game.inventory.quantity("fertilizer") == count + 1 and game.inventory.money == old.inventory.money, "완료 이력을 복원해도 제작물과 소지금 보존")
	unload_current_scene()
	await process_frame
	old.shop_hoe_harvests = 2
	old.shop_hoe_followup_seen = false
	old.erase("shop_wood_request")
	check(save.write(old), "호미 의뢰 도중 이미 Lv.2였던 이전 저장 작성")
	game = await open_farm()
	check(game.inventory.progression.level("farming") == 2 and not game.inventory.progression.completed.has(GREETING.ShopOrder.HOE_MISSION) and game.get_node("FirstGreeting").shop_order.hoe_harvests == 2, "기존 농사 Lv.2와 진행 중이던 호미 수확 2/3을 각각 보존")

func check_farm_timeline(game: Node, fertilizer_done: bool) -> void:
	key(KEY_K)
	var panel := game.get_node("HUD/Inventory/%Skills")
	panel.get_node("%Tabs/farming").pressed.emit()
	var sections := panel.get_node("%Rows")
	check(sections.get_child(0).name == &"Level1", "받은 농사 의뢰를 Lv.1에 표시")
	var first := sections.get_node("Level1/Content/Missions")
	# 상점 주인의 첫 주문은 앞선 의뢰가 없어 방문 전에는 '의뢰 받기'로 안내하지 않는다.
	check(first.get_child_count() == (6 if fertilizer_done else 4) and first.get_node("farming_visit_headman/Mark/Check").is_visible_in_tree() and not first.has_node("receive_request_shopkeeper") and first.get_node("farming_place_workbench/Mark/Check").is_visible_in_tree() and first.get_node("farming_deliver_lettuce/Mark/Check").is_visible_in_tree(), "완료한 제작대와 잔치 목표를 각각 한 줄로 보존")
	var lesson := first.get_node("farming_make_fertilizer")
	check(lesson.is_visible_in_tree() and lesson.get_node("Mark/Check").visible == fertilizer_done, "비료 목표가 같은 타임라인에서 대기·완료 상태를 유지")
	key(KEY_ESCAPE)

func check_shop_introduction(game: Node) -> Node:
	var player = game.get_node("Farm/Player")
	player.position = game.grid.cell_center(game.grid.bed_rect.position)
	key(KEY_I)
	for i in 240:
		game.shop_visit.advance(0.1)
		game._try_shopkeeper_greeting(0.1)
	check(game.get_node("HUD/Inventory").panel.visible and not game.get_node("FirstGreeting").visible, "밭에 도착해도 열린 가방을 덮지 않음")
	key(KEY_I)
	var intro = game.get_node("FirstGreeting")
	for i in 240:
		game.shop_visit.advance(0.1)
		game._try_shopkeeper_greeting(0.1)
		if intro.talking_to_shopkeeper:
			break
	check(intro.visible and intro.talking_to_shopkeeper and player.greeting_open and intro.get_node("Dialogue/Nameplate/Speaker").text == "상점 주인", "입구에서 이동한 농부에게 걸어와 상점 주인 이름으로 자동 대화")
	check(intro.get_node("Dialogue/Speech").get_parsed_text().begins_with("실례합니다! 혹시 여기가 [b]나리님 농장인가요?"), "농부 이름의 특수문자까지 그대로 불러 인사")
	key(KEY_SPACE)
	check(intro.shop_intro == GREETING.ShopIntro.MARKET and game._save_game(), "작물 매입을 설명하는 대사에서 저장")
	game = await open_farm()
	intro = game.get_node("FirstGreeting")
	check(intro.visible and intro.talking_to_shopkeeper and intro.get_node("Dialogue/Speech").get_parsed_text() == GREETING.SHOP_LINES[1], "불러오면 이장님 대사나 첫 줄로 돌아가지 않고 읽던 대사로 재개")
	click()
	var seed_id: String = intro.shop_order.seed_id()
	var seed: Resource = game.inventory.catalog[seed_id]
	var initial: int = game.inventory.quantity(seed_id)
	check(intro.get_node("Dialogue/Speech").get_parsed_text().contains(seed.display_name), "선물할 씨앗의 실제 이름으로 소개")
	key(KEY_SPACE)
	var gift: Node2D = game.get_node("Farm/ItemPickup")
	check(intro.shop_intro == GREETING.ShopIntro.SHORTAGE and gift.is_visible_in_tree() and gift.global_position.is_equal_approx(game.get_node("Farm/Player/WorkIndicator").global_position.round()) and game.inventory.quantity(seed_id) == initial + 5, "씨앗을 건네는 순간 농부 머리 위에 획득 효과 표시")
	game = await open_farm()
	intro = game.get_node("FirstGreeting")
	check(intro.shop_intro == GREETING.ShopIntro.SHORTAGE and game.inventory.quantity(seed_id) == initial + 5 and not game.has_node("Farm/ItemPickup"), "씨앗 수령 직후 다시 열면 선물과 획득 연출을 반복하지 않음")
	key(KEY_SPACE)
	check(intro.get_node("Dialogue/Speech").get_parsed_text().contains("가게로 가져다주세요"), "세 개의 납품 장소와 보상 안내")
	key(KEY_SPACE)
	check(not intro.visible and intro.shop_intro == GREETING.ShopIntro.DONE and game.shop_visit.place == game.shop_visit.Place.TO_HOME and not game.get_node("Farm/Player").interaction_blocked, "마지막 인사를 닫으면 조작을 돌려주고 상점으로 귀환")
	game.shop_visit.advance(0.5)
	check(game._save_game(), "상점으로 돌아가는 도중 저장")
	game = await open_farm()
	check(game.shop_visit.place == game.shop_visit.Place.TO_HOME and game.get_node("HUD/SeedShop").visited, "재접속해도 방문을 반복하지 않고 귀환을 이어감")
	var farmer = game.get_node("Farm/Player")
	var field_foot: Vector2 = farmer.position
	farmer.position = game.grid.shop_door
	farmer.get_node("Tilling").clear_mouse_target()
	key(KEY_SPACE)
	check(not game.get_node("HUD/SeedShop").visible, "귀환 중에는 문 앞에서 말을 걸어도 거래가 열리지 않음")
	farmer.position = field_foot
	for i in 400:
		game.shop_visit.advance(0.1)
	check(game.shop_visit.place == game.shop_visit.Place.HOME and not game.get_node("StructurePlacement").shopkeeper_away and not game.get_node("FirstGreeting").visible, "귀환하면 상점 문에서 다시 거래할 수 있음")
	var tasks := visible_request_tasks(game)
	check(tasks.size() == 2 and tasks.back()[0].contains("0/3"), "비료 미션과 상점 주문 진행도를 함께 표시")
	var shop = game.get_node("HUD/SeedShop")
	await preload("res://tests/work_fixture.gd").visit_shop(game)
	var button: Button = shop.get_node("%DeliverOrder")
	var speech: Label = shop.get_node("%Speech")
	var crop_name: String = seed.crop.display_name
	check(shop.page == shop.Page.TALK and button.is_visible_in_tree() and button.disabled and not shop.has_node("%HoeLesson"), "상점에는 호미 의뢰가 없고 작물이 부족하면 납품 비활성")
	check(speech.text == "어서 오세요! 농사는 잘되어 가세요? 주문은 천천히 가져다주셔도 괜찮아요.", "빈손으로 들어가면 재촉하지 않는 인사")
	var crop_id: String = seed.crop.id
	var inv = game.inventory
	var before: int = inv.money
	inv.add_item(crop_id, 1)
	check(speech.text == "어서 오세요! 농사는 잘되어 가세요? 주문은 천천히 가져다주셔도 괜찮아요." and button.text.ends_with("1/3"), "한 개만 있어도 납품 인사를 먼저 꺼내지 않음")
	inv.add_item(crop_id, 1)
	button.pressed.emit()
	check(button.disabled and inv.quantity(crop_id) == 2 and inv.money == before, "두 개로는 납품할 수 없고 소지품과 잔액 보존")
	check(speech.text == "이제 하나만 더 있으면 되겠네요! 거의 다 왔어요." and button.text == "%s 건네기 2/3" % crop_name, "두 개일 때는 한 개 더 모아 달라는 대사와 진행 수량 표시")
	inv.add_item(crop_id, 1)
	var payout: int = RequestRewards.round_up(inv.catalog[crop_id].sell_price * 3 * 3 / 2)
	check(not button.disabled and button.text == shop.first_order.terms.handover % 3 and speech.text == "어머, 제가 부탁드린 거죠? 어디 한번 볼까요?", "준비됐을 때만 반가운 인사와 건네기 활성화")
	button.pressed.emit()
	button.pressed.emit()
	check(inv.money == before + payout and inv.quantity(crop_id) == 0 and not button.visible, "세 개를 건네고 약속한 금액을 한 번만 받음")
	var receipt_amount: Label = game.get_node("RequestPayment/Receipt/Amount")
	check(speech.text == "와, 정말 싱싱하네요! 앞으로 [b]나리님 농장에 자주 부탁드려야겠어요.\n남은 건 저희 가게에 팔아 주세요. 값은 제대로 쳐 드릴게요!" and game.get_node("RequestPayment/Receipt/Coin").is_visible_in_tree() and receipt_amount.is_visible_in_tree() and receipt_amount.text == "의뢰 보상 +%d원" % payout, "납품 완료 시 감사 인사와 금화 옆에 실제 입금액 표시")
	var room = game.get_node("HUD/ShopRoom")
	var headman_visit = game.get_node("Farm/Headman/Visit")
	check(not room.request_marker.is_visible_in_tree() and headman_visit.place == headman_visit.Place.TO_FARM, "첫 납품을 마치면 상점 주인 대신 이장님이 밭으로 출발")
	await shop.conversation_closed
	check(not shop.visible and room.visible and not room.request_marker.is_visible_in_tree(), "감사 인사 뒤 대화창이 닫히고 상점 주인에게는 새 부탁이 없음")
	var visit_hint: Control = room.get_node("RequestCorner/ActiveRequest/Content/Order")
	check(visit_hint.is_visible_in_tree() and visit_hint.get_node("Body/Goal").text == "이장님 찾아가기", "납품을 마친 계산대 앞에서 밭에 온 이장님 안내")
	var shop_panel: Control = room.get_node("RequestCorner/ActiveRequest")
	click(shop_panel.get_global_rect().get_center())
	check(shop_panel.get_node("Summary").is_visible_in_tree() and not shop.visible, "상점 안 미션 박스를 눌러도 거래 대화를 시작하지 않고 접기")
	await process_frame
	click(shop_panel.get_node("Summary").get_global_rect().get_center())
	check(visit_hint.is_visible_in_tree(), "상점 안에서 다시 펼치면 의뢰인 안내 복원")
	await shop._leave()
	game = await open_farm()
	check(game.inventory.money == before + payout and not game.get_node("FirstGreeting").shop_order.active(game.inventory) and visible_request_tasks(game) == [["소똥 비료 1개 만들기", false], ["이장님 찾아가기", false]], "납품 완료를 복원하면 비료 제작과 호미 수업을 줄 이장님 표시")
	check(not game.get_node("RequestPayment/Receipt").visible, "재접속하면 지급 연출을 재생하지 않음")
	headman_visit = game.get_node("Farm/Headman/Visit")
	check(headman_visit.place == headman_visit.Place.FARM and game.get_node("Farm/Headman/RequestMarker").visible, "재접속하면 이장님이 밭에서 느낌표를 띄우고 기다림")
	game = await check_hoe_lesson(game)
	game = await check_wood_request(game)
	return game

## 이장님과의 대화를 끝까지 넘기며 들은 대사를 모은다.
func hear_headman(game: Node) -> Array[String]:
	var heard: Array[String] = []
	var dialogue: Control = game.get_node("FirstGreeting/Dialogue")
	for i in 12:
		if not dialogue.visible:
			break
		heard.append(dialogue.get_node("Speech").get_parsed_text())
		key(KEY_SPACE)
		await process_frame
	return heard

func check_hoe_lesson(game: Node) -> Node:
	var shop = game.get_node("HUD/SeedShop")
	var greeting = game.get_node("FirstGreeting")
	var speech: RichTextLabel = greeting.get_node("Dialogue/Speech")
	game._open_headman_conversation(false)
	await process_frame
	check(speech.get_parsed_text() == greeting.player_name + ", 상점 주인 부탁을 잘 들어줬다며? 마을에 칭찬이 자자하구먼.", "밭에 온 이장님이 농부 이름을 부르며 호미 이야기를 꺼냄")
	for page in 4:
		key(KEY_SPACE)
	check(speech.get_parsed_text() == "호미로 거둔 작물을 아무거나 가져다주겠나? 내가 솜씨를 한번 봐 줌세." and greeting.get_node("%Next").text == "수락" and shop.first_order.hoe_harvests == -1, "호미가 없으면 만드는 법까지 듣고 마지막 줄에서 수락")
	key(KEY_SPACE)
	await process_frame
	check(shop.first_order.hoe_harvests == 0 and not greeting.visible, "수락하면 호미 수확 집계를 시작")
	var headman_visit = game.get_node("Farm/Headman/Visit")
	check(headman_visit.place == headman_visit.Place.TO_HOME, "수업을 준 이장님은 집으로 돌아가 기다림")
	check(visible_request_tasks(game).has(["호미로 작물 수확하기 0/3", false]) and not visible_request_tasks(game).has(["이장님 찾아가기", false]), "수락하면 찾아가기를 호미 수확 목표로 교체")
	var inv = game.inventory
	check(inv.purchase("hoe") and inv.assign_slot(4, "hoe"), "납품비로 산 호미를 등록")
	inv.add_item("spinach", 3)
	var cell: Vector2i = game.grid.bed_rect.position
	var actor = game.get_node("Farm/Player")
	var work = actor.get_node("Tilling")
	game.grid.events.draw = func(): return 100
	for attempt in 3:
		var seed_id: String = "spinach_seed" if attempt < 2 else shop.first_order.seed_id()
		game.grid.remove_crop(cell)
		game.grid.till(cell)
		check(game.grid.plant(cell, seed_id), "호미 의뢰 검증용 씨앗 파종 · " + seed_id)
		game.grid.water(cell)
		game.grid.advance_growth(180)
		var produce_id: String = game.grid.harvest_id(cell)
		var before: int = inv.quantity(produce_id)
		preload("res://tests/work_fixture.gd").stand_by(actor, cell)
		inv.select_slot(3 if attempt == 0 else 4)
		work.select_cell(cell)
		key(KEY_SPACE)
		check(work.is_working() and work.active_action == "harvest", "성숙한 작물의 실제 수확 시작")
		if attempt == 1:
			work.advance(0.2)
			key(KEY_ESCAPE)
			check(shop.first_order.hoe_harvests == 0 and game.grid.can_harvest(cell), "수확 취소는 호미 의뢰에 포함하지 않음")
			work.select_cell(cell)
			key(KEY_SPACE)
		work.advance(8)
		check(shop.first_order.hoe_harvests == attempt and inv.quantity(produce_id) == before + 1, "맨손 대체는 제외하고 호미 수확물만 세며 가방에 보관")
	game = await open_farm()
	shop = game.get_node("HUD/SeedShop")
	check(shop.first_order.hoe_harvests == 2 and visible_request_tasks(game).has(["호미로 작물 수확하기 2/3", false]), "재접속 시 호미 수확 두 포기 복원")
	greeting = game.get_node("FirstGreeting")
	var goals: Array = game.inventory.progression.goal_timeline("farming", greeting.growth_goal_states(game.inventory), greeting.growth_goal_captions(game.inventory))[1]
	check(goals[-1].id == GREETING.ShopOrder.HOE_MISSION and goals[-1].label == "호미로 작물 수확하기 2/3" and not goals[-1].complete, "재접속 후 숙련도에도 같은 호미 의뢰 2/3을 표시")
	actor = game.get_node("Farm/Player")
	game.grid.events.draw = func(): return 100
	check(game.grid.plant(cell, "spinach_seed"), "재접속 후 마지막 검증용 시금치 파종")
	game.grid.water(cell)
	game.grid.advance_growth(180)
	preload("res://tests/work_fixture.gd").stand_by(actor, cell)
	var last_id: String = game.grid.harvest_id(cell)
	var last_count: int = game.inventory.quantity(last_id)
	key(KEY_SPACE)
	actor.get_node("Tilling").advance(8)
	check(shop.first_order.hoe_harvests == 3 and game.inventory.quantity(last_id) == last_count + 1, "세 번째 호미 수확도 작물을 가방에 보관")
	check(visible_request_tasks(game).has([greeting.hoe_delivery_task(), false]) and greeting.can_report_request(game.inventory), "세 번 거둔 뒤 이장님께 호미로 거둔 작물을 전달할 목표 표시")
	check(not game.inventory.progression.completed.has(GREETING.ShopOrder.HOE_MISSION), "전달하기 전에는 호미 의뢰를 완료하지 않음")
	game = await open_farm()
	greeting = game.get_node("FirstGreeting")
	shop = game.get_node("HUD/SeedShop")
	inv = game.inventory
	var hoe_crops: Dictionary = shop.first_order.hoe_produce.duplicate()
	check(hoe_crops.values().reduce(func(total, count): return total + count, 0) == 3, "재접속해도 호미로 거둔 작물 세 개의 기록 유지")
	inv.add_item("spinach", 2, "spinach")
	var carried := 0
	for id: String in hoe_crops:
		carried += inv.quantity(id)
	game._open_headman_conversation(false)
	await process_frame
	var heard := await hear_headman(game)
	var after := 0
	for id: String in hoe_crops:
		after += inv.quantity(id)
	check(heard.size() >= 2 and heard[0] == "허허, 흙이 깔끔하게 털려 있구먼. 호미질이 제법일세." and heard[1] == "이제 수확이 한결 빨라질 걸세.", "호미로 거둔 작물을 건네면 이장님이 칭찬")
	check(after == carried - 1 and shop.first_order.hoe_delivered and inv.progression.completed.has(GREETING.ShopOrder.HOE_MISSION), "호미로 거둔 작물 하나만 받고 호미 의뢰 완료")
	check(not visible_request_tasks(game).has([greeting.hoe_delivery_task(), false]) and not visible_request_tasks(game).any(func(task): return task[0].begins_with("호미로 작물 수확하기")), "전달 뒤 호미 수업 목표 정리")
	game = await open_farm()
	check(game.get_node("FirstGreeting").shop_order.hoe_delivered and game.get_node("FirstGreeting").shop_order.hoe_harvests == 3, "재접속 후 전달 완료 유지")
	return game

# 이장님께 호미 수확물을 전달하면 상점 주인이 농장에 찾아와 목재를 부탁하고, 가게에서 준비 상태에 따라 다르게 응대한다.
func check_wood_request(game: Node) -> Node:
	var Order := GREETING.ShopOrder
	var greeting = game.get_node("FirstGreeting")
	var inv = game.inventory
	check(greeting.shop_order.wood == Order.Wood.EXPECTED and game.get_node("StructurePlacement").shopkeeper_away, "이장님께 호미 수확물을 전달하면 상점 주인이 목재를 부탁하러 농장으로 나옴")
	inv.progression.record_action("chop", "young_tree", "axe")
	check(not greeting.shop_order.accept_at_counter(inv), "농장 방문이 예정되면 벌목 조건도 충족해도 상점 중복 수락 차단")
	for tool_id in Order.CHOPPING_TOOLS:
		inv.remove_item(tool_id, inv.quantity(tool_id))
	inv.remove_item("wood", inv.quantity("wood"))
	# 실제 게임처럼 귀가 중인 이장님도 함께 걷게 해 길을 비켜 준다.
	var headman_walk = game.get_node("Farm/Headman/Visit")
	for frame in 600:
		if game.shop_visit.place == game.shop_visit.Place.FARM:
			break
		headman_walk.advance(1.0 / 60.0)
		game.shop_visit.advance(1.0 / 60.0)
	check(game.shop_visit.place == game.shop_visit.Place.FARM, "목재를 부탁하러 밭에 도착")
	greeting.greet_from_shop(inv, game.grid)
	var speech: RichTextLabel = greeting.get_node("Dialogue/Speech")
	check(speech.get_parsed_text().contains("큰일 났어요"), "농장 방문 첫 대사는 큰일이 난 듯 다급하게")
	key(KEY_SPACE)
	key(KEY_SPACE)
	check(speech.get_parsed_text().contains("우지끈 부러졌지"), "작업대 다리가 부러진 소소한 사고를 설명")
	key(KEY_SPACE)
	check(speech.get_parsed_text().contains("목재 다섯 개") and greeting.shop_order.wood == Order.Wood.EXPECTED, "부탁 대사에서는 아직 의뢰를 수락하지 않음")
	key(KEY_SPACE)
	check(speech.get_parsed_text().contains("조금씩만") and greeting.shop_order.wood == Order.Wood.EXPECTED, "멋쩍은 마무리 대사 전에는 의뢰를 수락하지 않음")
	key(KEY_SPACE)
	check(greeting.shop_order.wood == Order.Wood.ACCEPTED and greeting.shop_order.hoe_delivered and not greeting.visible, "대화를 마치면 목재 의뢰 수락")
	check(visible_request_tasks(game).has(["손도끼 제작", false]), "손도끼가 없으면 먼저 손도끼 제작 안내")
	var goals: Array = inv.progression.goal_timeline("logging", greeting.growth_goal_states(inv))[1]
	check(goals[-1].id == Order.WOOD_MISSION and not goals[-1].complete and inv.progression.level("logging") == 1, "수락한 목재 의뢰를 벌목 Lv.2 조건으로 표시")
	var shop = game.get_node("HUD/SeedShop")
	var button: Button = shop.get_node("%DeliverOrder")
	await shop._enter()
	check(button.is_visible_in_tree() and button.disabled and button.text == "목재 건네기 0/5" and shop.get_node("%Speech").text.begins_with("나무는 손도끼로 베면 돼요.") and shop.get_node("%BuyMenu").visible, "미완료 방문: 손도끼 만드는 법 안내, 거래는 그대로 가능")
	await shop._leave()
	inv.add_item("axe")
	inv.add_item("wood", 2)
	check(visible_request_tasks(game).has(["나무를 베어 목재 모으기 2/5", false]), "손도끼가 생기면 목재 수량 진행")
	game = await open_farm()
	greeting = game.get_node("FirstGreeting")
	inv = game.inventory
	shop = game.get_node("HUD/SeedShop")
	button = shop.get_node("%DeliverOrder")
	for frame in 600:
		if game.shop_visit.place == game.shop_visit.Place.HOME:
			break
		game.shop_visit.advance(1.0 / 60.0)
	check(greeting.shop_order.wood == Order.Wood.ACCEPTED and not game.get_node("StructurePlacement").shopkeeper_away and visible_request_tasks(game).has(["나무를 베어 목재 모으기 2/5", false]), "재접속 후 수락한 목재 의뢰와 진행 수량 복원")
	await shop._enter()
	check(button.disabled and button.text == "목재 건네기 2/5" and shop.get_node("%Speech").text.begins_with("목재가 3개 더 필요해요."), "미완료 방문: 남은 목재 수량 안내")
	await shop._leave()
	inv.add_item("wood", 4)
	check(visible_request_tasks(game).has(["상점에 목재 가져가기", false]), "목재가 모이면 상점으로 가져갈 목적 표시")
	var before: int = inv.money
	await shop._enter()
	check(not button.disabled and button.text == "목재 5개 건네기" and shop.get_node("%Speech").text.begins_with("목재 가져오셨어요?"), "완료 방문: 건네기 활성화와 반가운 인사")
	button.pressed.emit()
	button.pressed.emit()
	check(inv.money == before + 75 and inv.quantity("wood") == 1 and not button.visible and shop.get_node("%Speech").text.begins_with("덕분에 작업대를 버리지"), "목재 다섯 개만 한 번 건네고 75원 보상과 감사 인사")
	check(inv.progression.completed.has(Order.WOOD_MISSION) and inv.progression.history.count("deliver", "wood", "shop") == 5, "벌목 숙련도에 의뢰 완료와 전달 기록")
	await shop._leave()
	game = await open_farm()
	shop = game.get_node("HUD/SeedShop")
	check(game.inventory.money == before + 75 and game.inventory.progression.completed.has(Order.WOOD_MISSION) and not visible_request_tasks(game).has(["상점에 목재 가져가기", false]), "재접속 후 목재 의뢰 완료 유지")
	await shop._enter()
	check(shop.get_node("%Speech").text == shop.REPAIRED_BENCH_LINE and shop.first_order.repair_remarked and not shop.get_node("%DeliverOrder").visible, "수리 뒤 첫 방문에는 고친 작업대를 자랑하고 목재 의뢰는 반복하지 않음")
	await shop._leave()
	game._save_game()
	game = await open_farm()
	shop = game.get_node("HUD/SeedShop")
	check(shop.first_order.repair_remarked, "작업대 자랑을 들은 기억 복원")
	await shop._leave()
	return game

func check_later_placements(game: Node, npc: Node2D) -> void:
	var inv = game.inventory
	var grid = game.grid
	var actor = game.get_node("Farm/Player")
	var keeper = game.get_node("Farm/FarmView").shopkeeper
	game.shop_visit.wait_at_field(game.grid.shop_door + Vector2.RIGHT * game.grid.tile_size)
	var keeper_foot: Vector2 = keeper.position
	var standing: Vector2i = grid.home.position + Vector2i(2, 2)
	var foot: Vector2 = grid.cell_center(standing + Vector2i.UP)
	npc.get_node("Visit").wait_at_field(foot)
	inv.add_item(grid.Chest.ITEM, 2)
	inv.assign_slot(0, grid.Chest.ITEM)
	key(KEY_1)
	check(not npc.visible and not keeper.visible, "첫 설치 이후에도 상자를 들면 두 주민 숨김")
	actor.position = grid.cell_center(standing)
	actor.facing = Vector2i.RIGHT
	actor.get_node("Tilling").clear_mouse_target()
	key(KEY_SPACE)
	check(grid.chests.size() == 1 and inv.quantity(grid.Chest.ITEM) == 1 and npc.visible and npc.position == foot and keeper.position == keeper_foot, "다른 곳에 상자를 놓으면 남은 수량과 무관하게 원래 위치로 복귀")
	actor.facing = Vector2i.UP
	await process_frame
	await process_frame
	check(not npc.visible and not keeper.visible, "이어 놓을 다른 칸을 조준하면 다시 주민 숨김")
	key(KEY_SPACE)
	await create_timer(0.3).timeout
	check(grid.chests.has(grid.cell_at(foot)) and npc.visible and npc.position != foot and keeper.visible and keeper.position == keeper_foot, "상자를 주민 발밑에 설치하면 겹친 주민만 이동")

func check_legacy_shop_visit() -> void:
	var save := preload("res://game/game_save.gd").new()
	save.path = path
	var old := save.read(path)
	old.erase("shop_order_season")
	old["shop_intro"] = 5
	old["fertilizer_lesson"] = GREETING.Lesson.ASSIGNED
	old.get("resident_visits", {}).erase("Shopkeeper")
	check(save.write(old), "방문 기록이 없는 이전 농장 준비")
	var game = await open_farm()
	check(game.get_node("FirstGreeting").shop_intro == GREETING.ShopIntro.EXPECTED and game.get_node("StructurePlacement").shopkeeper_away, "구형 상점 소개를 마친 농장도 비료 의뢰를 받았다면 첫 주문 방문 시작")
	unload_current_scene()
	await process_frame
	old.erase("shop_intro")
	old["feast_request"] = GREETING.Feast.ACTIVE
	old["fertilizer_lesson"] = GREETING.Lesson.NONE
	check(save.write(old), "시금치 전달 전인 이전 농장 준비")
	game = await open_farm()
	check(game.get_node("FirstGreeting").shop_intro == GREETING.ShopIntro.NOT_STARTED and game.shop_visit.place == game.shop_visit.Place.HOME and not game.get_node("StructurePlacement").shopkeeper_away, "시금치 부탁 중인 이전 농장에서는 비료 의뢰까지 상점 안에서 영업")
	unload_current_scene()
	await process_frame
	old["shop_order_season"] = ""
	old["shop_intro"] = GREETING.ShopIntro.NOT_STARTED
	old.npc_positions["Shopkeeper"] = old.position
	check(save.write(old), "첫 주문이 생긴 버전의 상점 앞 대기 위치 저장")
	game = await open_farm()
	check(game.shop_visit.place == game.shop_visit.Place.HOME and not game.shop_visit.get_parent().visible and not game.get_node("StructurePlacement/Residents").snapshot().has("Shopkeeper"), "예전에 밖에 서 있던 사장님도 방문 전에는 실내에서 대기하고 길을 비움")
	unload_current_scene()
	await process_frame

func check_shopkeeper_visit() -> void:
	var scene := MAIN.instantiate()
	root.add_child(scene)
	var view = scene.get_node("Farm/FarmView")
	var keeper = view.shopkeeper
	var visit = keeper.get_node("Visit")
	check(visit.place == visit.Place.HOME and not keeper.visible and not view._shop_door.visible, "첫 방문 전에는 상점 문이 닫혀 있고 사장님은 실내에 있음")
	visit.come_to_farm()
	visit.advance(0.1)
	check(view._shop_door.visible and not keeper._walk.visible and keeper.self_modulate.a == 0, "외출 시 사장님보다 상점 문이 먼저 열림")
	visit.advance(0.25)
	var leaving: Dictionary = visit.snapshot()
	var offset_y: float = keeper._walk.position.y
	visit.wait_at_home()
	visit.restore_place(leaving.foot, leaving)
	check(view._shop_door.visible and keeper._walk.is_visible_in_tree() and keeper._walk.animation == &"down" and offset_y < 0 and keeper._walk.position.y == offset_y, "문 밖으로 걷던 도중 복원하면 같은 계단 높이와 방향 유지")
	var directions := {}
	for step in 400:
		visit.advance(0.1)
		if keeper._walk.visible:
			directions[keeper._walk.animation] = true
		if visit.place == visit.Place.FARM:
			break
	check(visit.place == visit.Place.FARM and keeper.position.is_equal_approx(visit.meeting) and directions.size() >= 2 and not view._shop_door.visible, "사장님이 상점 문을 닫고 방향별 걸음으로 밭에 도착")
	visit.mission_given(visit.Report.AT_FARM)
	visit.advance(5.0)
	check(visit.place == visit.Place.FARM and keeper.position.is_equal_approx(visit.meeting), "밭에서 보고받는 의뢰는 수락 후에도 대기")
	visit.mission_given(visit.Report.AT_HOME)
	view.set_home_loaded(false)
	var entered := false
	for step in 400:
		visit.advance(0.1)
		if visit.place == visit.Place.TO_HOME and visit.snapshot().door_time > 0 and not entered:
			view.set_home_loaded(true)
			visit.advance(0.2)
			var entering: Dictionary = visit.snapshot()
			visit.restore_place(entering.foot, entering)
			entered = keeper._walk.is_visible_in_tree() and keeper._walk.animation == &"up" and view._shop_door.visible
		if visit.place == visit.Place.HOME:
			break
	check(entered and visit.place == visit.Place.HOME and not keeper.visible and not view._shop_door.visible and keeper.position.is_equal_approx(scene.grid.shop_door), "화면 밖에서도 상점까지 귀환하고 계단을 올라 실내에 들어가면 문을 닫음")
	visit.come_to_farm()
	var farmer: Vector2 = visit.meeting + Vector2.UP * scene.grid.tile_size * 2
	visit.advance(1.0)
	var road: Dictionary = visit.snapshot()
	visit.approach_farmer(farmer)
	check(visit.snapshot().stops == road.stops, "상점 길을 걷는 중에는 밭의 농부를 향해 잔디를 가로지르지 않음")
	for tick in 600:
		visit.advance(1.0 / 60.0)
		if visit.snapshot().stops.size() == 1:
			break
	var before_turn: Dictionary = visit.snapshot()
	visit.approach_farmer(farmer)
	var after_turn: Dictionary = visit.snapshot()
	check(after_turn.stops.size() == 2 and after_turn.stops[0].distance_to(farmer) <= scene.grid.tile_size * 1.01 and before_turn.walk_distance > 0.0 and after_turn.walk_distance == before_turn.walk_distance, "갈림길에서 농부 쪽으로 돌아설 때 보행 주기 유지")
	visit.wait_at_home()
	visit.restore_place(after_turn.foot, after_turn)
	check(visit.snapshot().walk_distance == after_turn.walk_distance and keeper.position.is_equal_approx(after_turn.foot), "걷는 도중 재접속하면 발 위치와 보폭을 함께 복원")
	scene.free()

# 농사 의뢰를 시작하지 않은 농장에서 목재를 미리 모으고 상점 경로로 승급한다.
func check_logging_only_request() -> void:
	var main_path := path
	path += ".logging"
	var game = await open_farm()
	var fixture := preload("res://tests/work_fixture.gd")
	fixture.finish_first_greeting(game)
	var inv = game.inventory
	inv.add_item("twig", 2)
	inv.add_item("pebble", 2)
	check(logging_goals(game) == [["손도끼 제작", false], ["손도끼로 나무 베기", false], ["상점 주인에게\n목재가 필요한지 물어보기", false]], "벌목 Lv.2 목표는 중복 없이 세 단계, 상점 의뢰는 수락 전 안내 문구로 표시")
	check(inv.progression.active_missions("logging").size() == 3, "목표 수와 승급 조건 수 일치")
	check(inv.craft("recipe_axe", 1), "농사 없이 손도끼 제작")
	inv.assign_slot(0, "axe")
	inv.select_slot(0)
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var trees: Array = game.grid.tree_feet.keys().filter(func(cell): return game.grid.tree_at(cell).id == "young_tree")
	for cell: Vector2i in trees.slice(0, 2):
		player.position = game.grid.tree_feet[cell] + Vector2.LEFT * game.grid.tile_size * 0.8
		player.facing = Vector2i.RIGHT
		work.select_cell(cell)
		check(work.try_start(), "손도끼로 어린 나무 벌목 시작")
		work.advance(6)
	check(inv.quantity("wood") == 6, "의뢰 수락 전 두 그루에서 목재 6개 획득")
	var shop = game.get_node("HUD/SeedShop")
	await fixture.visit_shop(game)
	check(shop.get_node("%WoodRequest").is_visible_in_tree(), "어린 나무 벌목 후 상점에서 수리 의뢰 수락 가능")
	shop.get_node("%WoodRequest").pressed.emit()
	var order = shop.first_order
	check(order.wood_active(inv) and order.hoe_harvests == -1, "호미 수확 전에 벌목 의뢰 수락")
	check(logging_goals(game)[-1] == ["상점 주인에게 목재 전달하기", false], "목재가 모이면 상점 주인에게 전달하라고 안내")
	inv.remove_item("wood", 3)
	check(logging_goals(game)[-1] == ["작업대 수리용 목재 모으기  3/5", false], "수락 후 모은 목재 수량 안내")
	inv.add_item("wood", 3)
	game = await open_farm()
	inv = game.inventory
	shop = game.get_node("HUD/SeedShop")
	order = shop.first_order
	check(order.wood_active(inv) and inv.quantity("wood") == 6, "재접속 후 수락 상태와 미리 모은 목재 유지")
	await shop._enter()
	var balance: int = inv.money
	shop.get_node("%DeliverOrder").pressed.emit()
	shop.get_node("%DeliverOrder").pressed.emit()
	check(inv.money == balance + 75 and inv.quantity("wood") == 1 and inv.progression.level("logging") == 2, "기존 목재로 한 번만 정산하고 농사 없이 벌목 승급")
	var receipt_amount: Label = game.get_node("RequestPayment/Receipt/Amount")
	check(receipt_amount.is_visible_in_tree() and receipt_amount.text == "의뢰 보상 +75원", "목재 납품에도 지급한 보상 표시")
	game = await open_farm()
	order = game.get_node("FirstGreeting").shop_order
	check(logging_goals(game)[-1] == ["상점에 목재 5개 가져다주기", true], "납품 후 원래 의뢰 이름으로 완료 표시")
	check(order.wood_delivered(game.inventory) and game.inventory.money == balance + 75 and game.get_node("HUD/ShopRoom/Layout/Actors/RepairedBench").visible, "재접속 후 수리한 작업대와 영수증·보상 유지")
	var save := preload("res://game/game_save.gd").new()
	save.path = path
	var legacy := save.read(path)
	legacy.erase("shop_wood_request")
	check(save.write(legacy), "목재 납품 영수증만 남은 저장 작성")
	game = await open_farm()
	order = game.get_node("FirstGreeting").shop_order
	check(order.wood == order.Wood.ACCEPTED and game.inventory.money == balance + 75 and game.get_node("HUD/ShopRoom/Layout/Actors/RepairedBench").visible, "이전 저장의 영수증으로 수리·완료 복원, 재지급 없음")
	order.hoe_harvests = 0
	for i in order.HOE_GOAL:
		order.record_harvest("hoe")
	check(not order.expect_wood_request() and not order.accept_at_counter(game.inventory), "납품 뒤 농사 경로도 충족해도 의뢰 재발급 방지")
	unload_current_scene()
	await process_frame
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	path = main_path

func logging_goals(game: Node) -> Array:
	var greeting = game.get_node("FirstGreeting")
	var inv = game.inventory
	var groups: Dictionary = inv.progression.goal_timeline("logging", greeting.growth_goal_states(inv), greeting.growth_goal_captions(inv))
	return groups.get(1, []).map(func(entry: Dictionary) -> Array: return [entry.label, entry.complete])
