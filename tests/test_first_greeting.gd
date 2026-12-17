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

func check_prepared_before_offer() -> void:
	var greeting := GREETING.new()
	greeting.player_name = "나리"
	var inv := preload("res://features/inventory/inventory.gd").new(preload("res://config/initial_inventory.tres"))
	check(greeting.needs_first_workbench(inv) and not greeting.is_request_ready(inv), "첫 제작대 설치 전에는 이장님 느낌표가 뜨지 않음")
	var initial := inv.snapshot()
	check(inv.consume("workbench") and greeting.is_request_ready(inv) and inv.restore_snapshot(initial), "제작대를 잃어버렸어도 첫 시금치 의뢰를 받을 수 있음")
	inv.add_item("spinach", 5, "spinach")
	check(inv.credit_request_rewards(greeting.earned_request_rewards(inv)) == 0, "의뢰 수락 전에 재배한 시금치는 아직 정산하지 않음")
	inv.progression.record_action("place", "workbench")
	check(not greeting.needs_first_workbench(inv) and greeting.is_request_ready(inv), "설치 이력이 있으면 이장님 의뢰를 받을 수 있음")
	inv.credit_request_rewards(greeting.earned_request_rewards(inv))
	greeting.feast = GREETING.Feast.ACTIVE
	check(inv.credit_request_rewards(greeting.earned_request_rewards(inv)) == 0 and inv.money == 0, "이미 시금치가 준비되어 있어도 잔치 수락만으로는 입금하지 않음")
	var stocked := inv.snapshot()
	check(inv.sell({"spinach": 5}) and inv.quantity("spinach") == 0 and greeting.can_report_request(inv), "수확물을 전부 팔아도 첫 수확을 보고할 수 있음")
	check(inv.restore_snapshot(stocked), "보상 영수증 검사용 지갑 복구")
	var original := inv.snapshot()
	var invalid := original.duplicate(true)
	invalid.paid_request_rewards["feast_prepare_lettuce"] = -20
	check(not inv.restore_snapshot(invalid) and inv.snapshot() == original, "지급 기록이 손상된 저장을 거절하고 기존 지갑과 지급 이력 보존")
	greeting.feast = GREETING.Feast.DELIVERED
	var earned := greeting.earned_request_rewards(inv)
	check(earned == {"feast_deliver_lettuce": 30}, "잔치 시금치 보상만 지급")
	check(inv.credit_request_rewards(earned) == 30 and inv.money == 30, "시금치 세 포기 전달에 30원 한 번 지급")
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
	check(field_bounds.size.round() == Vector2(19, 22) and room_bounds.size.round() == Vector2(14, 17), "새 시작 카메라와 기존 실내 배율에서 느낌표 크기")
	check(not field.visible and not indoors.visible, "첫 인사 전에는 두 말풍선을 숨김")

func run() -> void:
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
			forward_steps[boots.sprite_frames.get_frame_texture(boots.animation, boots.frame)] = true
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
	check(intro.phase == GREETING.Phase.NAME and not npc.get_node("Art/Body")._walk.visible, "이장님이 플레이어 앞에 멈추면 이름 입력 단계로 전환")
	check(intro.get_node("Dialogue/Speech").get_parsed_text() == "어서 오게. 난 이 마을 이장일세. 자네 이름은 뭔가?", "첫 페이지에서 인사와 이름 질문을 함께 표시")
	check(npc.get_node("Art/Body")._talk_motion != null, "첫 인사에는 이장님의 정면 끄덕임을 재생")
	var hint: Button = intro.get_node("%Next")
	check(player.interaction_blocked, "이름 질문 중 이동을 막음")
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
	movement_key(KEY_D, true)
	movement_key(KEY_DOWN, true)
	click(intro.get_node("%Confirm").get_global_rect().get_center())
	check(intro.phase == GREETING.Phase.COMPLIMENT and intro.player_name == "[b]나리", "확인 버튼은 양끝 공백을 정리하고 칭찬 한 문장만 진행")
	var stored: Dictionary = preload("res://game/game_save.gd").new().read(path)
	check(stored.get("player_name") == "[b]나리" and not stored.has("name_draft") and stored.get("first_greeting") == GREETING.Phase.COMPLIMENT, "확정한 이름과 대화 위치 즉시 저장")
	check(intro.get_node("Dialogue/Speech").get_parsed_text() == GREETING.LINES[GREETING.Phase.COMPLIMENT] % "[b]나리", "이름에 있는 대괄호도 글자로 표시")
	intro.player_name = "예슬"
	intro._present_speech()
	check(intro.get_node("Dialogue/Speech").get_parsed_text() == GREETING.LINES[GREETING.Phase.COMPLIMENT] % "예슬", "받침 있는 이름은 '이라'로 부름")
	intro.player_name = "가".repeat(32)
	intro._present_speech()
	check(intro.get_node("Dialogue/Speech").get_line_count() <= 2 and intro.player_name.length() == 32, "긴 이름을 보존하고 인사는 두 줄 안에 표시")
	intro.player_name = "[b]나리"
	check(game._save_game(), "이름을 부르는 대사에서 저장")
	game = await open_farm()
	intro = game.get_node("FirstGreeting")
	check(intro.phase == GREETING.Phase.COMPLIMENT and intro.get_node("Dialogue/Speech").get_parsed_text().contains("[b]나리 씨"), "재실행 시 이름과 해당 대사 복원")
	hint = intro.get_node("%Next")
	check(hint.is_visible_in_tree() and hint.text == "다음" and hint.theme_type_variation == &"DialogueChoice", "대화 선택지 모양의 다음 버튼")
	key(KEY_SPACE, true)
	check(intro.phase == GREETING.Phase.COMPLIMENT, "키 자동 반복은 대사를 넘기지 않음")
	click(hint.get_global_rect().get_center())
	check(intro.phase == GREETING.Phase.WORKBENCH_GIFT and intro.get_node("Dialogue/Speech").get_parsed_text() == "이 제작대는 내 선물일세." and hint.text == "다음", "세 번째 페이지는 제작대 선물만 안내")
	check(game._save_game(), "제작대 선물 대사에서 저장")
	game = await open_farm()
	intro = game.get_node("FirstGreeting")
	check(intro.phase == GREETING.Phase.WORKBENCH_GIFT and intro.player_name == "[b]나리", "기존 선물 단계 번호에서 제작대 대사를 복원")
	key(KEY_SPACE)
	check(intro.phase == GREETING.Phase.SEED_GIFT and intro.get_node("Dialogue/Speech").get_parsed_text() == GREETING.LINES[GREETING.Phase.SEED_GIFT], "다음 페이지는 시금치 씨앗 선물만 안내")
	check(game._save_game(), "씨앗 선물 대사에서 저장")
	game = await open_farm()
	intro = game.get_node("FirstGreeting")
	check(intro.phase == GREETING.Phase.SEED_GIFT and intro.get_node("Dialogue/Speech").get_parsed_text() == GREETING.LINES[GREETING.Phase.SEED_GIFT] and game.inventory.quantity("spinach_seed") == 6, "씨앗 선물 대사와 씨앗 수량을 재실행 후 복원")
	check(not game.active_request.is_visible_in_tree(), "부탁 대화가 끝나기 전에는 패널 숨김")
	hint = intro.get_node("%Next")
	key(KEY_SPACE)
	check(intro.phase == GREETING.Phase.FIRST_CROP and hint.is_visible_in_tree() and hint.text == "닫기", "씨앗 선물 안내가 첫인사의 마지막 페이지")
	player = game.get_node("Farm/Player")
	var dialogue_foot: Vector2 = player.position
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
	check(npc.visible and not keeper.visible, "첫 의뢰 때 이장님은 밭에서, 사장님은 상점 안에서 대기")
	check(not npc.get_node("RequestMarker").visible, "설치 전에는 이장님 느낌표 숨김")
	check(not game.has_node("HUD/WorkbenchGoal") and game.inventory.selected_slot == 0, "첫 대화가 끝나도 퀵슬롯에 목표 말풍선 없이 맨손 유지")
	check(visible_request_tasks(game) == [["목조 제작대 설치하기", false], ["시금치 수확하기  0/3", false]], "첫 대화를 마치면 제작대 설치하기 표시")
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
	check(visible_request_tasks(game) == [["목조 제작대 설치하기", false], ["시금치 수확하기  0/3", false]], "가방을 닫으면 제작대 설치 안내 복귀")
	key(KEY_TAB)
	var request_visibility: Array[bool] = []
	var record_visibility := func(): request_visibility.append(game.active_request.is_visible_in_tree())
	game.active_request.visibility_changed.connect(record_visibility)
	key(KEY_K)
	check(bag.skills_panel.visible and request_visibility.is_empty(), "가방에서 숙련도로 바로 전환할 때 필드 목표는 계속 숨김")
	key(KEY_ESCAPE)
	game.active_request.visibility_changed.disconnect(record_visibility)
	check(request_visibility == [true] and visible_request_tasks(game) == [["목조 제작대 설치하기", false], ["시금치 수확하기  0/3", false]], "숙련도를 닫으면 제작대 설치 안내를 한 번만 다시 표시")
	key(KEY_TAB)
	click(bag.get_node("%BagHeader").get_node("%Close").get_global_rect().get_center())
	check(not bag.panel.visible and visible_request_tasks(game) == [["목조 제작대 설치하기", false], ["시금치 수확하기  0/3", false]], "가방 닫기 버튼으로도 제작대 설치 안내 복귀")
	game.get_node("Farm/Player").position = game.grid.cell_center(game.grid.bed_rect.get_center())
	var saved_foot: Vector2 = game.get_node("Farm/Player").position
	check(game._save_game(), "인사 후 농장 저장")
	var snapshot: Dictionary = preload("res://game/game_save.gd").new().read(path)
	check(not snapshot.has("first_greeting") and snapshot.player_name == "[b]나리", "완료 시 구버전 농장과 같은 저장 형식")
	game = await open_farm()
	check(not game.get_node("FirstGreeting").visible and game.get_node("Farm/Player").position.distance_to(saved_foot) < 1.0, "일반 저장은 기존 위치에서 재개")
	check(visible_request_tasks(game) == [["목조 제작대 설치하기", false], ["시금치 수확하기  0/3", false]] and not game.get_node("Farm/Headman/RequestMarker").visible, "설치 전 저장에서 설치 안내와 숨긴 느낌표 복원")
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
	check(game.inventory.money == 0 and game.inventory.quantity("spinach_seed") == 6, "설치 보상 없음과 시금치 씨앗 여섯 개 확인")
	check(not game.get_node("RequestPayment/Receipt").is_visible_in_tree(), "제작대 설치에는 입금액 표시 없음")
	check(not npc.get_node("RequestMarker").is_visible_in_tree(), "제작대를 놓은 순간 비켜나는 이장님 위에 보고 말풍선 표시")
	check(visible_request_tasks(game) == [["시금치 수확하기  0/3", false]], "설치 직후 이장님 찾아가기로 바뀜")
	await process_frame
	var expanded_size: Vector2 = game.active_request.size
	var indicator: Label = game.active_request.get_node("FoldIndicator")
	check(indicator.is_visible_in_tree() and indicator.text == "▲", "펼친 미션 박스 오른쪽에 접기 표시")
	click(game.active_request.get_node("Content/Action").get_global_rect().get_center())
	var summary: Label = game.active_request.get_node("Summary")
	check(summary.is_visible_in_tree() and summary.text == "의뢰 (1)" and visible_request_tasks(game).is_empty(), "접은 패널은 진행 중인 의뢰 수만 표시")
	await process_frame
	check(game.active_request.size.x == expanded_size.x and game.active_request.size.y < expanded_size.y and indicator.text == "▼", "접으면 가로 폭을 유지하고 한 줄 높이와 펼치기 표시로 변경")
	click(indicator.get_global_rect().get_center())
	check(indicator.text == "▲", "화살표를 눌러 펼치면 접기 표시 복원")
	check(not summary.is_visible_in_tree() and visible_request_tasks(game) == [["시금치 수확하기  0/3", false]], "접힌 박스를 클릭하면 이장님 찾아가기 복원")
	check(game.inventory.progression.farming_xp == 0 and game.inventory.progression.level("farming") == 1, "제작대 설치에는 농사 경험치 없음")
	check(grid.bench_bounds.has_point(origin) and npc.visible and not grid.bench_bounds.has_point(npc.position) and not game.get_node("FirstGreeting").visible, "두 번째 칸의 이장님이 설치 완료 직후 바깥에 나타나고 대화는 열리지 않음")
	var step_start: Vector2 = npc.position
	var destination: Vector2 = game.get_node("StructurePlacement/Residents").snapshot().Headman
	check(step_start != destination and game._save_game(), "비켜나는 도중 도착 위치를 저장")
	await create_timer(0.3).timeout
	check(npc.position == destination and grid.resident_can_stand(grid.cell_at(destination)) and grid.cell_at(destination) != actor.occupied_cell(), "빈 이웃 칸에서 걸음을 마침")
	check(game._save_game(), "설치 완료 저장")
	game = await open_farm()
	check(game.get_node("FirstGreeting").player_name == "[b]나리" and visible_request_tasks(game) == [["시금치 수확하기  0/3", false]], "설치한 농장 재개 시 이장님께 알리기 할 일 유지")
	check(game.inventory.money == 0 and not game.get_node("RequestPayment/Receipt").visible, "설치 보상은 재접속 시 재지급·재표시되지 않음")
	npc = game.get_node("Farm/Headman")
	actor = game.get_node("Farm/Player")
	check(npc.visible and npc.position == destination, "다시 열어도 옮겨 선 주민 위치 복구")
	check(not npc.get_node("RequestMarker").is_visible_in_tree(), "이장님의 시금치 의뢰는 재접속 후에도 말풍선 표시")
	actor.position = destination + Vector2.DOWN * grid.tile_size
	actor.facing = Vector2i.UP
	actor.get_node("Tilling").clear_mouse_target()
	key(KEY_SPACE)
	check(game.get_node("FirstGreeting").visible and game.get_node("FirstGreeting/Dialogue/Speech").get_parsed_text().begins_with("시금치를 거두는 건"), "직접 말을 걸면 첫 시금치 의뢰로 대화 시작")
	await check_request_chain(game)
	unload_current_scene()
	await process_frame
	check_obstacle_approach()
	await check_walk_after_name()
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	print("이장님 첫 인사 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func check_walk_after_name() -> void:
	var first_path := path
	path += ".walk.save"
	var game := await open_farm()
	var intro = game.get_node("FirstGreeting")
	var farmer = game.get_node("Farm/Player")
	var visitor = game.get_node("Farm/Headman/Visit")
	for _frame in 360:
		if intro.phase != GREETING.Phase.APPROACH:
			break
		visitor.advance(1.0 / 60.0)
	intro.name_field.text = "나리"
	key(KEY_ENTER)
	check(intro.phase == GREETING.Phase.COMPLIMENT and intro.player_name == "나리", "Enter로 이름 확인 후 환영 대사")
	var foot: Vector2 = farmer.position
	var seeds: int = game.inventory.quantity("spinach_seed")
	movement_key(KEY_RIGHT, true)
	movement_key(KEY_RIGHT, false)
	farmer._physics_process(1.0 / 60.0)
	check(intro.phase == GREETING.Phase.DONE and not intro.visible and not farmer.interaction_blocked and game.get_node("HUD").visible, "이름 확인 뒤 방향키 한 번으로 첫인사를 마치고 조작 복귀")
	check(farmer.position.x > foot.x and farmer.position.y == foot.y, "짧게 누른 첫 방향키 그대로 한 걸음 이동")
	check(game.inventory.quantity("spinach_seed") == seeds and intro.feast == GREETING.Feast.ACTIVE, "첫인사를 걸어서 마쳐도 시작 씨앗과 의뢰 상태 보존")
	var saved: Dictionary = preload("res://game/game_save.gd").new().read(path)
	check(saved.get("player_name") == "나리" and not saved.has("first_greeting"), "이름과 첫인사 종료를 저장")
	var headman: Node2D = game.get_node("Farm/Headman")
	farmer.position = headman.position + Vector2.RIGHT * game.grid.tile_size
	farmer.facing = Vector2i.LEFT
	farmer.is_moving = false
	farmer.get_node("Tilling").clear_mouse_target()
	key(KEY_SPACE)
	check(intro.visible and intro.get_node("Dialogue/Speech").get_parsed_text().begins_with("시금치를 거두는 건"), "제작대 설치 전에도 말을 걸어 시금치 의뢰를 들을 수 있음")
	await finish_dialogue(intro)
	var parallel_tasks := [["목조 제작대 설치하기", false], ["시금치 수확하기  0/3", false]]
	check(intro.feast == GREETING.Feast.ACTIVE and not game.grid.bench_bounds.has_area() and visible_request_tasks(game) == parallel_tasks, "설치와 시금치 전달이 별도 항목으로 함께 표시")
	check(game.inventory.quantity("spinach_seed") == seeds and game.inventory.quantity("workbench") == 1, "의뢰 수락 시 첫인사 선물 수량 보존")
	game = await open_farm()
	check(visible_request_tasks(game) == parallel_tasks, "설치 전에 수락한 시금치 의뢰와 설치 안내를 함께 복원")
	unload_current_scene()
	await process_frame
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	path = first_path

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
		check(clear and detour > 4.0 and npc.position.is_equal_approx(goal) and intro.phase == GREETING.Phase.NAME, "첫 인사에서 %s 둘레를 걸어 대화 위치에 도착" % kind)
		if kind == "상점 주인":
			scene.get_node("StructurePlacement/Residents").register(keeper, keeper_home)
		grid.bench_bounds = Rect2()
	scene.free()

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

func finish_dialogue(greeting: Node) -> void:
	var pages: int = greeting._visit_lines.size()
	check(pages <= 4, "한 번의 대화는 네 페이지 이내")
	for i in pages:
		if not greeting.get_node("Dialogue").is_visible_in_tree():
			break
		key(KEY_SPACE)
		await process_frame

func check_request_chain(game: Node) -> void:
	var greeting = game.get_node("FirstGreeting")
	var inv = game.inventory
	var headman = game.get_node("Farm/Headman")
	var visitor = headman.get_node("Visit")
	var skip: Button = greeting.get_node("%SkipOffer")
	var decline: Button = greeting.get_node("%DeclineOffer")
	await finish_dialogue(greeting)
	check(greeting.feast == GREETING.Feast.ACTIVE and inv.money == 0, "첫 시금치 의뢰를 수락해도 입금하지 않음")
	check(not inv.progression.learned.has(GREETING.FERTILIZER_RECIPE), "전달 전 제작법 잠금")
	inv.add_item("spinach", 2, "spinach")
	inv.add_item("red_spinach", 1, "spinach")
	check(inv.progression.level("farming") == 1 and inv.progression.farming_xp == 12, "일반·희귀 시금치 수확 경험치 합산")
	visitor.wait_at_home()
	var player = game.get_node("Farm/Player")
	var threshold: Vector2 = game.grid.headman_door
	player.position = threshold
	player.facing = Vector2i.UP
	player.get_node("Tilling").clear_mouse_target()
	key(KEY_SPACE)
	await finish_entry(game)
	var interior = greeting.get_node("Interior")
	check(interior.is_visible_in_tree() and interior.is_physics_processing(), "현관에서 이장님 댁에 들어가면 마루를 걸을 수 있음")
	var ambient = greeting.get_node("AmbientBubble")
	game._update_resident_ambient(2.6)
	check(ambient.is_visible_in_tree() and interior.request_marker.visible, "댁에서는 보고 느낌표와 이장님 말풍선을 함께 표시")
	check(ambient.get_node("Line").text in GREETING.HEADMAN_ROOM_LINES + [GREETING.AMBIENT_SEASONS[game.calendar.season_id]], "댁에서는 실내와 제철 이야기만 표시")
	interior.guest.position = Vector2(76, 131)
	walk_in_room(interior, &"move_left", 28)
	check(interior.guest.position.x >= 61.0 and interior.guest.position.x < 63.0, "소파 옆에서 걸음이 멈춤")
	interior.guest.position = Vector2(222, 157)
	walk_in_room(interior, &"move_up", 24)
	check(interior.guest.position.y >= 144.0 and interior.guest.position.y < 146.0, "방석 위를 걸어 소반에 닿으면 멈춤")
	check(not interior._can_stand(Vector2(180, 85)), "접은 이불의 바닥 영역을 통과하지 않음")
	interior.guest.position = interior.doorway.get_center()
	walk_in_room(interior, &"move_up", 52)
	check(interior._near_host() and interior.guest.position.y < 120.0, "현관에서 가운데 마루를 걸어 이장님 곁에 도착")
	key(KEY_SPACE)
	await process_frame
	check(not ambient.visible, "시금치 전달 중에는 말풍선을 닫는다")
	check(greeting.feast == GREETING.Feast.DELIVERED and inv.money == 30, "집에서 일반·희귀 시금치를 함께 건네고 30원")
	check(not inv.progression.learned.has(GREETING.FERTILIZER_RECIPE) and greeting.lesson == GREETING.Lesson.READY, "첫 수확 축하와 비료 전수 분리")
	check(inv.quantity("spinach") == 2 and inv.quantity("red_spinach") == 1 and greeting.can_offer_shop_order(inv), "시금치는 보존하고 첫 거래를 개방")
	var checkpoint_path := path + ".first-harvest"
	check(DirAccess.copy_absolute(path, checkpoint_path) == OK, "비료 전수 전 저장 파일 보관")
	await finish_dialogue(greeting)
	key(KEY_SPACE)
	await process_frame
	check(greeting._visit_lines == PackedStringArray(GREETING.FERTILIZER_LINES) and inv.progression.learned.has(GREETING.FERTILIZER_RECIPE), "다음 대화에서 비료 전수")
	check(greeting.get_node("Interior").host._talk_motion != null, "실내에서 이장님 끄덕임")
	check(skip.is_visible_in_tree() and not decline.is_visible_in_tree(), "여러 페이지 비료 안내에는 건너뛰기 표시")
	key(KEY_SPACE)
	check(greeting.get_node("%RecipeNotice").visible, "비료 설명 페이지에 제작법 습득 표시")
	check(greeting._visit_lines.size() == 2 and skip.is_visible_in_tree(), "비료 안내를 한 장 넘겨도 남은 대사는 건너뛸 수 있음")
	click(skip.get_global_rect().get_center())
	check(greeting._visit_lines == PackedStringArray([GREETING.FERTILIZER_LINES[-1]]) and not skip.is_visible_in_tree() and greeting.get_node("%Next").text == "네, 만들어 볼게요!", "건너뛰면 마지막 안내와 제작 응답 표시")
	check(inv.progression.unread_goal_skill().is_empty(), "시금치 전달 시 숙련도 목표 알림 없음")
	check(inv.money == 30 and inv.progression.learned.has(GREETING.FERTILIZER_RECIPE), "건너뛴 뒤에도 시금치 보상과 비료 제작법 유지")
	await finish_dialogue(greeting)
	check(greeting.get_node("Interior").host._talk_motion == null, "실내 대화를 닫으면 끄덕임 정리")
	check(not game.get_node("Farm/FarmView").shopkeeper.visible, "제작법을 배워도 상점 주인은 밭에 오지 않음")
	walk_in_room(interior, &"move_down", 56)
	check(interior.doorway.has_point(interior.guest.position), "이장님 곁에서 걸어서 현관으로 돌아옴")
	key(KEY_SPACE)
	await finish_entry(game)
	await process_frame
	check(not interior.visible and not player.interaction_blocked and player.position == threshold, "같은 현관으로 나와서 농장 조작 복귀")
	var shop = game.get_node("HUD/SeedShop")
	var shop_room = game.get_node("HUD/ShopRoom")
	var trade_choices: Control = shop.get_node("%Choices")
	var order_choices: Control = shop.get_node("%OrderChoices")
	var accept_order: Button = shop.get_node("%FirstOrder")
	var decline_order: Button = shop.get_node("%DeclineOrder")
	var review: Button = shop.get_node("%ReviewOrder")
	var deliver: Button = shop.get_node("%DeliverOrder")
	var trade: Button = shop.get_node("%TradeMenu")
	shop_room.enter()
	check(shop_room.request_marker.visible and shop_room.host.texture == preload("res://assets/npcs/shopkeeper.png"), "상점에 들어서면 상점 주인과 새 주문 느낌표 표시")
	for season: String in GREETING.ShopOrder.BY_SEASON:
		var order = greeting.shop_order
		order.accepted = false
		order.season = ""
		shop_room.face_host()
		await shop._enter("나리", season, true)
		check(accept_order.is_visible_in_tree() and shop.get_node("%Speech").text.contains("나리"), "상점 주인이 이름을 부르며 인사")
		accept_order.pressed.emit()
		check(shop.get_node("%Speech").text.contains("TV"), "상점 주인의 방송 출연 이야기")
		accept_order.pressed.emit()
		check(decline_order.is_visible_in_tree() and shop.get_node("%Speech").text.contains("씨앗"), "제철 씨앗 제안 · " + season)
		var seed := String(GREETING.ShopOrder.BY_SEASON[season].id) + "_seed"
		var old: int = inv.quantity(seed)
		check(not trade_choices.is_visible_in_tree() and shop.get_node_or_null("%SkipOrder") == null, "한 페이지 상점 의뢰에서는 거래와 건너뛰기를 숨김")
		if season == "spring":
			shop.get_node("%BuyMenu").pressed.emit()
			shop.get_node("%SellMenu").pressed.emit()
			check(shop.page == shop.Page.TALK and not order.accepted and inv.quantity(seed) == old, "의뢰 응답 전에는 거래 화면 진입과 씨앗 수령 차단")
			await process_frame
			click(decline_order.get_global_rect().get_center())
			check(not order.accepted and inv.quantity(seed) == old and review.is_visible_in_tree() and not order_choices.is_visible_in_tree(), "거절하면 씨앗 지급 없이 의뢰 받기와 거래 선택 표시")
			var deferred: Dictionary = preload("res://game/game_save.gd").new().read(path)
			check(deferred.get("shop_order_declined") == true and deferred.shop_order_season == "", "거절한 주문은 계절을 고정하지 않고 저장")
			await process_frame
			click(shop.get_node("%SellMenu").get_global_rect().get_center())
			check(shop.page == shop.Page.SELL, "거절 뒤 클릭으로 판매 진입")
			key(KEY_ESCAPE)
			check(trade_choices.is_visible_in_tree() and not order_choices.is_visible_in_tree(), "같은 대화에서 거래를 닫아도 의뢰를 재차 묻지 않음")
			await shop._close(0.0)
			shop_room.face_host()
			await shop._enter("나리", season, true)
			check(review.is_visible_in_tree() and shop.get_node("%BuyMenu").is_visible_in_tree() and shop.get_node("%SellMenu").is_visible_in_tree(), "재방문에도 의뢰 받기·구매하기·판매하기 표시")
			await process_frame
			click(review.get_global_rect().get_center())
			check(order_choices.is_visible_in_tree() and not trade_choices.is_visible_in_tree() and not order.accepted, "의뢰 받기로 제안을 다시 듣고 수락 여부 선택")
			await process_frame
			check(accept_order.has_focus(), "의뢰 결정 중 키보드 포커스는 수락 버튼에 둠")
			accept_order.pressed.emit()
			accept_order.pressed.emit()
			key(KEY_ENTER)
		else:
			accept_order.pressed.emit()
		check(order.accepted and order.season == season and inv.quantity(seed) == old + 5, "제철 씨앗 한 번 지급 · " + season)
		check(shop.page == shop.Page.LEAVING and shop.get_node("%Speech").text.contains("씨앗 다섯") and not trade_choices.visible and not order_choices.visible and not deliver.is_visible_in_tree() and not trade.is_visible_in_tree(), "수락 뒤 감사 인사만 표시 · " + season)
		accept_order.pressed.emit()
		check(inv.quantity(seed) == old + 5, "주문 버튼 재입력으로 씨앗 중복 수령 없음")
		await shop.conversation_closed
		check(not shop.visible and not player.shop_open, "감사 인사 후 자동 종료 · " + season)
	var order = greeting.shop_order
	shop_room.face_host()
	await shop._enter("나리", "spring")
	check(trade_choices.is_visible_in_tree() and not review.is_visible_in_tree() and not deliver.is_visible_in_tree() and not trade.is_visible_in_tree(), "작물 준비 중에는 구매·판매만 표시")
	deliver.pressed.emit()
	check(inv.paid_request_amount(GREETING.ShopOrder.RECEIPT) == 0, "수량이 부족하면 제철 의뢰가 완료되지 않음")
	inv.add_item(order.terms.id, 2, order.terms.id)
	check(not deliver.is_visible_in_tree(), "한 개 부족할 때도 건네기 버튼 숨김")
	inv.add_item(order.terms.id, 1, order.terms.id)
	await process_frame
	check(deliver.is_visible_in_tree() and deliver.text == "봄동 건네기" and deliver.has_focus() and trade.is_visible_in_tree() and not trade_choices.visible, "수락한 계절의 작물 건네기와 상점 거래하기만 표시")
	click(trade.get_global_rect().get_center())
	check(shop.page == shop.Page.BUY and inv.quantity(order.terms.id) == 3, "거래를 고르면 납품하지 않고 거래창 열기")
	shop.trade_tabs.get_node("%SellTab").pressed.emit()
	check(shop.page == shop.Page.SELL and inv.sell({order.terms.id: 1}), "준비한 작물 중 하나 판매")
	key(KEY_ESCAPE)
	check(trade_choices.is_visible_in_tree() and not deliver.is_visible_in_tree(), "판매로 수량이 부족해지면 거래창에서 돌아올 때 납품 숨김")
	inv.add_item(order.terms.id, 1, order.terms.id)
	await process_frame
	key(KEY_ENTER)
	check(shop.page == shop.Page.BARGAIN and inv.paid_request_amount(GREETING.ShopOrder.RECEIPT) == 0, "첫 주문도 확정 전에는 미정산")
	shop.get_node("%AcceptPrice").pressed.emit()
	check(inv.paid_request_amount(GREETING.ShopOrder.RECEIPT) == 145, "카운터에서 제철 채소 세 개 납품")
	check(not deliver.is_visible_in_tree() and shop.get_node("%Speech").text == "싱싱하네요! 고마워요, 나리님!", "납품 직후 채소 감사 인사 표시")
	check(visitor.place == visitor.Place.FARM and headman.position.distance_to(game.grid.headman_door) <= game.grid.tile_size * 2 and headman.get_node("RequestMarker").visible, "납품 뒤 이장님은 댁 앞에서 느낌표로 대기")
	check(order.wood == GREETING.ShopOrder.Wood.NONE and order.can_offer_wood_request(inv), "납품 후 수리 의뢰는 우디에게서 받을 수 있음")
	await shop.conversation_closed
	shop_room.hide()
	game._open_headman_conversation(false)
	skip.pressed.emit()
	check(decline.is_visible_in_tree() and not order.rare_request_active(), "희귀 채소 부탁의 대사만 건너뜀")
	await finish_dialogue(greeting)
	check(order.rare_request_active() and order.hoe_harvests == 0, "이장님에게서 몸보신할 희귀 채소 부탁 수락")
	var rare_price: int = inv.catalog.red_spinach.sell_price * 2
	game._open_headman_conversation(false)
	var delivered: Dictionary = preload("res://game/game_save.gd").new().read(path)
	check(delivered.shop_hoe_followup_seen and delivered.inventory.paid_request_rewards.get(greeting.RARE_REWARD) == rare_price, "희귀 채소 전달과 품질별 사례를 한 번에 저장")
	await finish_dialogue(greeting)
	check(order.rare_delivered and inv.quantity("red_spinach") == 0, "의뢰 전에 맨손으로 거둔 희귀 채소 한 포기를 전달")
	check(inv.paid_request_amount(greeting.RARE_REWARD) == rare_price, "희귀 채소 판매가의 두 배 지급")
	inv.progression.record_action("craft", "fertilizer")
	check(not greeting.can_offer_kimjang(inv) and inv.progression.level("farming") < 3, "김장 의뢰는 농사 Lv.3에서 개방")
	var previous_path := path
	path = checkpoint_path
	var checkpoint := await open_farm()
	check(checkpoint.get_node("FirstGreeting").lesson == GREETING.Lesson.READY and not checkpoint.inventory.progression.learned.has(GREETING.FERTILIZER_RECIPE) and checkpoint.inventory.money == 30, "축하 직후 재접속하면 제작법 전수 대기와 입금액 보존")
	path = previous_path
	DirAccess.remove_absolute(checkpoint_path)
