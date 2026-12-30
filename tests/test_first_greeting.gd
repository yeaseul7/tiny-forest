extends SceneTree

const RequestRewards := preload("res://config/request_rewards.gd")
const Fixture := preload("res://tests/work_fixture.gd")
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
	check(inv.consume("workbench") and not greeting.is_request_ready(inv) and inv.restore_snapshot(initial), "제작대 보유와 무관하게 재소개 없음")
	inv.add_item("spinach", 5, "spinach")
	check(inv.credit_request_rewards(greeting.earned_request_rewards(inv)) == 0, "의뢰 수락 전에 재배한 시금치는 아직 정산하지 않음")
	inv.progression.record_action("place", "workbench")
	check(not greeting.needs_first_workbench(inv) and not greeting.is_request_ready(inv), "설치 후에도 이장님 재소개 없음")
	inv.credit_request_rewards(greeting.earned_request_rewards(inv))
	check(not greeting.can_report_request(inv) and inv.money == 0, "시금치를 수확해도 보고 의뢰나 보상 없음")
	var original := inv.snapshot()
	var invalid := original.duplicate(true)
	invalid.paid_request_rewards["feast_prepare_lettuce"] = -20
	check(not inv.restore_snapshot(invalid) and inv.snapshot() == original, "지급 기록이 손상된 저장을 거절하고 기존 지갑과 지급 이력 보존")
	greeting.woody = GREETING.Woody.INTRODUCED
	var earned := greeting.earned_request_rewards(inv)
	check(earned.is_empty() and inv.credit_request_rewards(earned) == 0, "우디 소개 후에도 폐지한 보상 없음")
	var previous_save := original.duplicate(true)
	previous_save.money = 7
	previous_save.paid_request_rewards = {"headman_workbench": 60, "feast_prepare_lettuce": 5}
	check(inv.restore_snapshot(previous_save) and inv.money == 7, "이전 지급액 일부를 사용한 잔액도 그대로 복원")
	check(inv.credit_request_rewards(earned) == 0 and inv.money == 7, "옛 준비금을 받은 저장에도 차액 지급 없음")
	previous_save.paid_request_rewards["feast_prepare_lettuce"] = 20
	previous_save.paid_request_rewards["feast_deliver_lettuce"] = 120
	check(inv.restore_snapshot(previous_save) and inv.paid_request_amount("feast_deliver_lettuce") == 140 and inv.credit_request_rewards(earned) == 0 and inv.money == 7, "종전 금액으로 두 단계 모두 수령한 저장은 실제 합계와 지갑 보존")
	greeting.free()

func check_harvest_grades() -> void:
	var inv := preload("res://features/inventory/inventory.gd").new(preload("res://config/initial_inventory.tres"))
	inv.add_item("spinach", 3, "spinach")
	inv.add_item("red_spinach", 3, "spinach")
	check(inv.deliver_harvest("spinach", 3, "headman") and inv.quantity("spinach") == 0 and inv.harvested_quantity("red_spinach") == 3, "일반 시금치가 충분하면 붉은 시금치는 보존")
	inv.add_item("spinach", 5)
	inv.add_item("red_spinach", 1)
	check(inv.deliver_harvest("spinach", 3, "headman") and inv.quantity("spinach") == 5 and inv.quantity("red_spinach") == 1, "일반 시금치가 지급품이면 직접 수확한 붉은 시금치 세 포기로 전달")
	var after := inv.snapshot()
	check(not inv.deliver_harvest("spinach", 3, "headman") and inv.snapshot() == after, "전달한 수확 기록을 다시 쓸 수 없고 실패 시 소지품과 기록 보존")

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
	check(entry.get_node("DoorSound").playing, "이장님 댁 출입 시 문소리 재생")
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
	var gold: Texture2D = game.get_node("HUD/Inventory/%SkillsButton/Unread").texture_normal
	var woody := game.get_node("Farm/FarmView").find_child("Woody", true, false)
	for marker in [field, indoors, woody.get_node("RequestMarker"), game.get_node("HUD/ShopRoom").request_marker, game.get_node("HUD/WoodyRoom").request_marker]:
		check(marker.texture == gold, "숙련도와 같은 금빛 의뢰 말풍선 사용 · " + str(marker.get_path()))
		var body: Sprite2D = game.get_node("Farm/Headman/Art/Body") if marker == field else marker.get_parent()
		var top := body.offset.y + body.texture.get_image().get_used_rect().position.y
		if body == woody:
			top = body.offset.y - 2 # 도끼를 가장 높이 든 자세
		var crown: Vector2 = marker.to_local(body.to_global(Vector2(0, top)))
		# 원본의 마지막 줄에서 꼬리가 차지하는 두 픽셀의 중심은 x=2다.
		var tip: Vector2 = marker.get_rect().position + Vector2(2, 16)
		check((tip - crown).distance_to(Vector2(2, -2)) < 0.6, "머리를 향한 꼬리와 여백 · " + str(marker.get_path()))
	check(field_bounds.size.round() == Vector2(20, 22) and room_bounds.size.round() == Vector2(15, 17), "새 시작 카메라와 기존 실내 배율에서 느낌표 크기")
	check(not field.visible and not indoors.visible, "첫 인사 전에는 두 말풍선을 숨김")

func check_gift_popup(game: Node, id: String, caption: String) -> void:
	var intro = game.get_node("FirstGreeting")
	var frame: Control = intro.get_node("RecipePopup/Frame")
	var reward = intro.get_node("RecipePopup/%RecipeReward")
	check(frame.is_visible_in_tree() and not intro.get_node("Dialogue").visible, "대화창 대신 입주 선물 팝업 표시 · " + id)
	check(frame.get_global_rect().get_center().distance_to(root.get_visible_rect().get_center()) <= 1, "입주 선물 화면 중앙 정렬")
	check(not frame.has_node("GiftSource") and not frame.has_node("Station"), "획득창에 출처와 제작 장소 생략")
	check(reward.get_node("Well/Product").texture == game.inventory.catalog[id].icon and reward.get_node("Info/Title").text == caption, "입주 선물 아이콘과 지급 수량 · " + id)
	check(reward.get_node("Info").get_child_count() == 1, "선물 설명 없이 제목만 표시")

func run() -> void:
	check_prepared_before_offer()
	check_harvest_grades()
	root.size = Vector2i(704, 448)
	var game = await open_farm()
	var intro = game.get_node("FirstGreeting")
	var npc = game.get_node("Farm/Headman")
	var player = game.get_node("Farm/Player")
	var foot: Vector2 = player.position
	var start: Vector2 = npc.position
	var slot: int = game.inventory.selected_slot
	check(game.grid.village_hall.yard.has_point(foot) and foot.y > game.grid.village_hall.door.y, "마을회관 앞마당에서 시작")
	var camera: Camera2D = game.get_node("Farm/Camera2D")
	var wide := camera.zoom.x
	game._process(0.8)
	var middle_zoom := camera.zoom.x
	game._process(1.4)
	var normal := camera.zoom.x
	check_marker_sizes(game)
	check(wide < middle_zoom and middle_zoom < normal and camera.get_screen_center_position().distance_to(foot) < game.grid.tile_size * 2, "회관 전경에서 농부에게 줌인")
	check(intro.phase == GREETING.Phase.APPROACH and npc.visible and player.facing == Vector2i.DOWN and not intro.get_node("Dialogue").visible, "마주 볼 이장님 접근")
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
	check(start.distance_to(game.grid.village_paths.hall[0]) < 1, "회관 진입로에서 마중을 시작")
	visit.advance(0.1)
	check(npc.position.y < start.y and npc.get_node("Art/Body")._walk.visible, "회관 쪽으로 걸어옴")
	var forward_steps := {}
	var approach_time := 0.0
	while npc.position.distance_to(start) < game.grid.tile_size * 1.8 and approach_time < 2.0:
		visit.advance(1.0 / 60.0)
		var boots = npc.get_node("Art/Body")._walk
		if boots.animation == &"up" and boots.frame in [0, 2]:
			forward_steps[boots.sprite_frames.get_frame_texture(boots.animation, boots.frame)] = true
		approach_time += 1.0 / 60.0
	check(forward_steps.size() == 2, "회관으로 올라오는 동안 오른발과 왼발을 번갈아 디딤")
	var approach_foot: Vector2 = npc.position
	check(game._save_game(), "회관으로 걷는 도중 저장")
	game = await open_farm()
	intro = game.get_node("FirstGreeting")
	npc = game.get_node("Farm/Headman")
	player = game.get_node("Farm/Player")
	visit = npc.get_node("Visit")
	check(player.position.is_equal_approx(foot) and is_equal_approx(game.get_node("Farm/Camera2D").zoom.x, normal), "접근 도중 이어하기는 회관 위치와 기본 배율 유지")
	check(visit.place == visit.Place.TO_FARM and npc.position.distance_to(approach_foot) < 2.0, "첫 방문도 재접속 시 문으로 되돌아가지 않고 같은 길에서 재개")
	var travel_time := 0.0
	while intro.phase == GREETING.Phase.APPROACH and travel_time < 6.0:
		visit.advance(1.0 / 60.0)
		travel_time += 1.0 / 60.0
	check(0.1 + approach_time + travel_time < 5.5, "회관 첫 방문은 5.5초 안에 도착")
	check(player.facing == Vector2i.LEFT and intro.phase == GREETING.Phase.ARRIVAL and not npc.get_node("Art/Body")._walk.visible, "이장님이 멈추면 입주 인사 시작")
	check(intro.get_node("Dialogue/Speech").get_parsed_text() == "어이쿠, 자네가 오늘 이사 온다는 사람이구먼!" and not intro.name_field.is_visible_in_tree(), "첫 페이지에는 이사 온 이웃을 반기는 인사만 표시")
	game._process(game.calendar.DAY_SECONDS * 2.0)
	check(game.calendar.played_seconds == 0.0 and intro.phase == GREETING.Phase.ARRIVAL and game.poppy.chances == 0, "첫 인사에서 입력 없이 기다려도 날짜와 방문은 진행되지 않음")
	check(FileAccess.file_exists(path), "첫 인사 중 시계가 멈춰도 자동 저장")
	game = await open_farm()
	intro = game.get_node("FirstGreeting")
	npc = game.get_node("Farm/Headman")
	player = game.get_node("Farm/Player")
	check(intro.phase == GREETING.Phase.ARRIVAL and intro.player_name.is_empty(), "이름이 없어도 도착 인사부터 복원")
	key(KEY_SPACE)
	check(intro.phase == GREETING.Phase.NAME and intro.get_node("Dialogue/Speech").get_parsed_text() == "난 이 마을 이장일세. 자네 이름은 뭔가?", "이장님 소개와 이름 질문")
	check(npc.get_node("Art/Body")._talk_motion != null, "첫 인사에는 이장님이 농부를 보고 이야기함")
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
	check(intro.get_node("Dialogue/Speech").get_parsed_text() == GREETING.LINES[GREETING.Phase.COMPLIMENT] % "예슬", "받침 있는 이름에도 씨 호칭 사용")
	intro.player_name = "가".repeat(32)
	intro._present_speech()
	check(intro.get_node("Dialogue/Speech").get_line_count() <= 2 and intro.player_name.length() == 32, "긴 이름을 보존하고 인사는 두 줄 안에 표시")
	intro.player_name = "[b]나리"
	check(game._save_game(), "이름을 부르는 대사에서 저장")
	game = await open_farm()
	intro = game.get_node("FirstGreeting")
	check(intro.phase == GREETING.Phase.COMPLIMENT and intro.get_node("Dialogue/Speech").get_parsed_text().contains("[b]나리 씨"), "재실행 시 이름과 해당 대사 복원")
	hint = intro.get_node("%Next")
	check(hint.is_visible_in_tree() and hint.text == "다음" and hint.theme_type_variation == &"DialogueChoice", "목재 명패 모양의 다음 버튼")
	key(KEY_SPACE, true)
	check(intro.phase == GREETING.Phase.COMPLIMENT, "키 자동 반복은 대사를 넘기지 않음")
	click(hint.get_global_rect().get_center())
	check(intro.phase == GREETING.Phase.REASON and not hint.visible and intro.get_node("%Reasons").is_visible_in_tree(), "이사 온 이유를 묻고 다음 버튼 대신 답변 세 개 표시")
	check(intro.get_node("Dialogue/Speech").get_parsed_text() == "괜찮다면 우리 마을에 오게 된 사연을 좀 들려주겠나?", "이사 이유를 조심스럽게 묻는 첫 질문")
	click(Vector2(20, 20))
	key(KEY_D)
	check(intro.phase == GREETING.Phase.REASON and game.get_node("Farm/Player").interaction_blocked, "빈 곳 클릭과 이동으로 선택을 건너뛰지 않음")
	check(game._save_game(), "선택 전에 저장")
	game = await open_farm()
	intro = game.get_node("FirstGreeting")
	await process_frame
	check(intro.phase == GREETING.Phase.REASON and intro.get_node("%OwnFarm").has_focus(), "복원한 선택지의 첫 답변에 키보드 포커스")
	var city: Button = intro.get_node("%CityLife")
	var farm: Button = intro.get_node("%OwnFarm")
	var fresh: Button = intro.get_node("%EasyLife")
	check(farm.get_node("Cursor").text == ">" and farm.get_node("Cursor").is_visible_in_tree(), "첫 답변 앞에 선택 표시")
	for reply: Button in [city, farm, fresh]:
		check(reply.alignment == HORIZONTAL_ALIGNMENT_LEFT, "답변을 양피지에 왼쪽 정렬")
		for state in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
			check(reply.get_theme_stylebox(state) is StyleBoxEmpty, "답변에 배경과 외곽선 없음 · " + String(state))
	key(KEY_DOWN)
	check(city.has_focus() and city.get_node("Cursor").visible and not farm.get_node("Cursor").visible, "방향키로 두 번째 답변에 표시 이동")
	var hover := InputEventMouseMotion.new()
	hover.position = fresh.get_global_rect().get_center()
	root.push_input(hover, true)
	check(fresh.has_focus() and fresh.get_node("Cursor").visible and not city.get_node("Cursor").visible, "마우스를 올린 답변만 선택 표시")
	key(KEY_UP)
	check(city.get_node("Cursor").visible and not fresh.get_node("Cursor").visible and fresh.get_theme_color("font_hover_color") == fresh.get_theme_color("font_color"), "방향키로 돌아오면 마우스가 남은 줄의 강조 해제")
	key(KEY_UP)
	key(KEY_ENTER)
	check(intro.phase == GREETING.Phase.OWN_FARM and intro.get_node("Dialogue/Speech").get_parsed_text() == "허허, 요즘 보기 드문 젊은이로군!", "농장을 꿈꾸는 이웃에게 기대를 전함")
	stored = preload("res://game/game_save.gd").new().read(path)
	check(game.affinity.score("headman") == 2 and game.get_node("AffinityFeedback").get_child_count() == 0, "농장을 꿈꾼다는 답은 호감 +2, 하트 숨김")
	check(stored.get("first_greeting") == GREETING.Phase.OWN_FARM, "고른 답변의 반응을 즉시 저장")
	game = await open_farm()
	intro = game.get_node("FirstGreeting")
	hint = intro.get_node("%Next")
	check(game.affinity.score("headman") == 2 and game.get_node("AffinityFeedback").get_child_count() == 0, "이어서 할 때 호감도 중복 반영과 하트 재생 없음")
	check(intro.phase == GREETING.Phase.OWN_FARM and not intro.get_node("%Reasons").visible and hint.is_visible_in_tree(), "재개하면 재선택 없이 같은 반응부터 표시")
	check(game.inventory.quantity("hoe") == 0 and game.inventory.quantity("workbench") == 0 and game.inventory.quantity("spinach_seed") == 0, "회관에서는 선물을 아직 받지 않음")
	var dialogue_screen: Vector2
	for expected in [GREETING.Phase.OWN_FARM_REPLY, GREETING.Phase.CHAT, GREETING.Phase.FOLLOW, GREETING.Phase.GUIDE]:
		if expected == GREETING.Phase.GUIDE:
			game._follow_player()
			dialogue_screen = game.get_node("Farm/Player").get_global_transform_with_canvas().origin
			movement_key(KEY_S, true)
		key(KEY_SPACE)
		check(intro.phase == expected, "선택 반응과 공통 안내 순서 · %s" % expected)
	player = game.get_node("Farm/Player")
	npc = game.get_node("Farm/Headman")
	visit = npc.get_node("Visit")
	check(intro.get_node("GuideGoal/MoveKey").is_visible_in_tree() and intro.get_node("GuideGoal/MoveKey").text == "← ↑ ↓ →" and not intro.get_node("Dialogue").visible, "따라가기 목표와 방향키 표시")
	key(KEY_SPACE)
	key(KEY_I)
	key(KEY_3)
	check(intro.phase == GREETING.Phase.GUIDE and game.inventory.selected_slot == 0 and not player.inventory_open and not player.get_node("Tilling").is_working(), "안내 중 농사·가방·장비 조작 차단")
	var waiting_foot: Vector2 = player.position
	movement_key(KEY_S, true, true)
	player._physics_process(1.0 / 60)
	movement_key(KEY_S, false)
	check(player.position == waiting_foot and not player.is_moving, "대화 중 누른 키의 자동 반복으로 안내 이동을 시작하지 않음")
	game._follow_player()
	var waiting_screen: Vector2 = player.get_global_transform_with_canvas().origin
	check(waiting_screen.is_equal_approx(dialogue_screen), "회관 대화에서 안내로 전환할 때 농부의 화면 위치 유지")
	for frame in 120:
		player._physics_process(1.0 / 60)
		visit.advance(1.0 / 60)
	game._follow_player()
	intro._process(0.0)
	check(player.position == waiting_foot and player.get_global_transform_with_canvas().origin.is_equal_approx(waiting_screen), "이장님만 앞서갈 때 농부와 카메라 정지")
	var body: Sprite2D = npc.get_node("Art/Body")
	var head_y := (body.get_global_transform_with_canvas() * body.get_rect()).position.y
	var move_key: Label = intro.get_node("GuideGoal/MoveKey")
	check(move_key.is_visible_in_tree() and move_key.get_global_rect().end.y <= head_y - 24.0, "이동 키캡과 이장님 머리 사이에 화살표와 여백 확보")
	var paused: Vector2 = npc.position
	var goal: Label = intro.get_node("GuideGoal")
	var original_goal := goal.text
	player.position = paused + Vector2.RIGHT * game.grid.tile_size * 5
	visit.advance(0.5)
	game._follow_player()
	intro._process(0.0)
	check(npc.position == paused and goal.text.contains("←"), "오른쪽으로 벗어나면 이장님이 기다리고 왼쪽을 안내")
	player.position = paused + Vector2(10, 8) * game.grid.tile_size
	game._follow_player()
	intro._process(0.0)
	check(goal.text.contains("←") and move_key.get_node("Arrow").text == "◀", "화면 모서리 밖에서도 가장자리와 하단의 복귀 방향 일치")
	player.position = paused + Vector2.DOWN * game.grid.tile_size * 3
	intro._process(0.0)
	check(goal.text.contains("↑"), "두 칸 안으로 돌아오기 전까지 이장님 방향 갱신")
	player.position = paused + Vector2.UP * game.grid.tile_size * 1.75
	game._follow_player()
	intro._process(0.0)
	check(goal.text == original_goal, "다시 합류하면 농장 안내 복구")
	check(not move_key.visible, "이장님 바로 뒤에서 농부를 덮는 키캡 숨김")
	player.position = waiting_foot
	game._follow_player()
	intro._process(0.0)
	check(move_key.visible, "농부와 겹치지 않으면 키캡을 다시 표시")
	visit.advance(0.5)
	check(paused == npc.position and paused.distance_to(player.position) >= game.grid.tile_size * 3, "뒤처진 플레이어를 멈춰서 기다림")
	movement_key(KEY_DOWN, true)
	player._physics_process(1.0 / 60)
	var before_turn: Vector2 = player.position
	movement_key(KEY_LEFT, true)
	movement_key(KEY_LEFT, false)
	player._physics_process(1.0 / 60)
	check(player.position.x < before_turn.x and player.position.y > before_turn.y, "아래로 따라가는 중 왼쪽 짧은 입력도 반영")
	var after_turn: Vector2 = player.position
	player._physics_process(1.0 / 60)
	check(player.position.x == after_turn.x and player.position.y > after_turn.y, "다음 프레임에는 누른 방향만 유지")
	movement_key(KEY_DOWN, false)
	player.position = waiting_foot
	player._physics_process(0.0)
	movement_key(KEY_S, true)
	player._physics_process(0.45)
	movement_key(KEY_S, false)
	var walking: Vector2 = player.position
	game._follow_player()
	var stopped_screen: Vector2 = player.get_global_transform_with_canvas().origin
	player._physics_process(0.1)
	visit.advance(0.1)
	game._follow_player()
	check(npc.position != paused and player.position.y > foot.y, "걸어서 따라잡으면 안내 재개")
	check(player.position == walking and not player.is_moving and player.get_global_transform_with_canvas().origin.is_equal_approx(stopped_screen), "S를 놓으면 이장님이 계속 걸어도 농부와 카메라 정지")
	var leading: Vector2 = npc.position
	check(game._save_game(), "농장 안내 중 저장")
	game = await open_farm()
	intro = game.get_node("FirstGreeting")
	check(intro.phase == GREETING.Phase.GUIDE and game.get_node("Farm/Player").position.distance_to(walking) < 2 and game.get_node("Farm/Headman").position.distance_to(leading) < 3, "회관으로 돌아가지 않고 두 사람의 이동 위치 복구")
	Fixture.follow_headman(game)
	check(intro.phase == GREETING.Phase.FARM and not intro.get_node("GuideGoal").visible and not game.get_node("Farm/Player").following_headman, "입구 도착 뒤 이동을 멈추고 자동 대화")
	key(KEY_SPACE)
	key(KEY_SPACE)
	key(KEY_SPACE)
	check(intro.phase == GREETING.Phase.LOOK and not intro.get_node("Dialogue").visible, "잠시 밭을 둘러보는 동안 대사 진행 차단")
	intro._process(GREETING.LOOK_SECONDS)
	check(intro.phase == GREETING.Phase.SOIL, "밭을 둘러본 뒤 흙 소개")
	key(KEY_SPACE)
	check(intro.phase == GREETING.Phase.IMPRESSION and intro.get_node("%Eager").has_focus(), "첫인상 답변 세 개 표시")
	key(KEY_ENTER)
	check(intro.phase == GREETING.Phase.EAGER and game.affinity.score("headman") == 4 and game.get_node("AffinityFeedback").get_child_count() == 0, "호감 선택 두 번으로 +4, 피드백 숨김")
	game = await open_farm()
	intro = game.get_node("FirstGreeting")
	check(intro.phase == GREETING.Phase.EAGER and game.affinity.score("headman") == 4 and not intro.get_node("%Impressions").visible, "농장 첫인상 답변 저장 후 다시 선택하지 않음")
	for expected in [GREETING.Phase.EAGER_REPLY, GREETING.Phase.REMEMBER, GREETING.Phase.PRESENT, GREETING.Phase.HOE_GIFT]:
		key(KEY_SPACE)
		check(intro.phase == expected, "첫인상 반응과 입주 선물 순서 · %s" % expected)
	check(game.inventory.quantity("hoe") == 1 and game.inventory.quantity("spinach_seed") == 0 and game.inventory.slot_item(1) == "hoe", "호미만 먼저 지급")
	check_gift_popup(game, "hoe", "호미 1개 획득")
	click(Vector2(4, 4))
	key(KEY_SPACE, true)
	check(intro.phase == GREETING.Phase.HOE_GIFT and game.inventory.quantity("spinach_seed") == 0, "바깥 클릭과 키 반복으로 씨앗을 받지 않음")
	check(game._save_game(), "호미 선물 팝업에서 저장")
	game = await open_farm()
	intro = game.get_node("FirstGreeting")
	check(intro.phase == GREETING.Phase.HOE_GIFT and intro.player_name == "[b]나리" and game.inventory.quantity("hoe") == 1, "호미 중복 지급 없이 복원")
	check_gift_popup(game, "hoe", "호미 1개 획득")
	await process_frame
	click(intro.get_node("RecipePopup/%RecipeConfirm").get_global_rect().get_center())
	check(intro.phase == GREETING.Phase.SEED_GIFT and game.inventory.quantity("spinach_seed") == 6, "확인을 누르면 다음 선물만 지급")
	check_gift_popup(game, "spinach_seed", "시금치 씨앗 6개 획득")
	check(game._save_game(), "씨앗 선물 팝업에서 저장")
	game = await open_farm()
	intro = game.get_node("FirstGreeting")
	check(intro.phase == GREETING.Phase.SEED_GIFT and game.inventory.quantity("spinach_seed") == 6 and game.inventory.quantity("hoe") == 1, "씨앗 선물 단계와 두 수량을 재실행 후 복원")
	check_gift_popup(game, "spinach_seed", "시금치 씨앗 6개 획득")
	check(not game.active_request.is_visible_in_tree(), "부탁 대화가 끝나기 전에는 패널 숨김")
	hint = intro.get_node("%Next")
	key(KEY_SPACE)
	check(intro.phase == GREETING.Phase.WORKBENCH_GIFT and game.inventory.slot_item(4) == "workbench", "마지막 선물은 5번 제작대")
	check_gift_popup(game, "workbench", "목조 제작대 1개 획득")
	key(KEY_SPACE)
	check(intro.phase == GREETING.Phase.FIRST_CROP and game.inventory.slot_item(2) == "spinach_seed" and not intro.get_node("RecipePopup").visible and intro.get_node("Dialogue").visible, "씨앗 등록 후 Space로 대화 복귀")
	key(KEY_SPACE)
	check(intro.phase == GREETING.Phase.LEAVE and intro.woody == GREETING.Woody.NONE, "작물 소개 뒤 의뢰 수락 없이 인사")
	key(KEY_SPACE)
	check(intro.phase == GREETING.Phase.GOODBYE and hint.is_visible_in_tree() and hint.text == "닫기", "마지막 인사에 닫기 표시")
	player = game.get_node("Farm/Player")
	var dialogue_foot: Vector2 = player.position
	click()
	check(game.get_node("Farm/SmallHome").active() and player.interaction_blocked, "이장님 인사 후 우디 방문")
	Fixture.finish_small_home(game)
	var tent_site: Vector2 = game.grid.cabin_door + Vector2(1.39, 0.09) * game.grid.tile_size
	check(player.position != dialogue_foot and absf(player.position.distance_to(tent_site) / game.grid.tile_size - 1.16) < 0.05, "텐트 설치 지점에서 우디와 한 걸음 간격을 유지하며 도착")
	dialogue_foot = player.position
	check(game.affinity.score("woody") == 0 and intro.met_at_tent, "중립 답변 후 우디와 첫 만남 기록")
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
	check(npc.get_node("Visit").place == npc.get_node("Visit").Place.TO_HOME and npc.position != origin and not keeper.visible, "선물을 준 이장님이 집으로 돌아감")
	check(not npc.get_node("RequestMarker").visible, "설치 전에는 이장님 느낌표 숨김")
	check(not game.has_node("HUD/WorkbenchGoal") and game.inventory.selected_slot == 0, "첫 대화가 끝나도 퀵슬롯에 목표 말풍선 없이 맨손 유지")
	check(not game.active_request.is_visible_in_tree(), "첫인사 직후 의뢰 패널 숨김")
	await process_frame
	origin = npc.position
	click(bag.quick_slots[4].get_global_rect().get_center())
	game._process(0)
	var placement_plaque: Control = bag.get_node("%PlacementPanel/Plaque")
	var placement_hint: Label = bag.get_node("%PlacementOverlay/WorkbenchHint")
	check(game.inventory.selected_slot == 4 and placement_plaque.is_visible_in_tree() and not placement_plaque.tooltip_text.is_empty(), "슬롯 클릭으로 설치 조작 표시")
	check(placement_hint.is_visible_in_tree() and placement_hint.mouse_filter == Control.MOUSE_FILTER_IGNORE, "마우스를 올리지 않아도 첫 설치 조건 표시")
	check(not npc.visible and not keeper.visible, "첫 설치 모드에 들어간 즉시 두 주민을 함께 숨김")
	check_placement_directions(game)
	key(KEY_ESCAPE)
	check(not placement_hint.is_visible_in_tree(), "취소 시 설치 조건 숨김")
	check(npc.visible and npc.position == origin and not keeper.visible, "설치 취소 시 귀가하던 이장님이 멈췄던 위치에서 복귀")
	check(not game.has_node("HUD/WorkbenchGoal") and game.inventory.quantity("workbench") == 1, "취소 시 목표 안내 없이 제작대 보존")
	check(game.inventory.money == 0, "부탁 수락이나 설치 취소로는 보상 미지급")
	key(KEY_I)
	check(game.get_node("HUD/Inventory").panel.visible and not game.active_request.is_visible_in_tree(), "가방에서 필드 부탁 숨김")
	key(KEY_I)
	check(not game.active_request.is_visible_in_tree(), "가방을 닫으면 수락 전 의뢰 숨김")
	key(KEY_TAB)
	var request_visibility: Array[bool] = []
	var record_visibility := func(): request_visibility.append(game.active_request.is_visible_in_tree())
	game.active_request.visibility_changed.connect(record_visibility)
	key(KEY_K)
	check(bag.skills_panel.visible and request_visibility.is_empty(), "가방에서 숙련도로 바로 전환할 때 필드 목표는 계속 숨김")
	key(KEY_ESCAPE)
	game.active_request.visibility_changed.disconnect(record_visibility)
	check(request_visibility.is_empty() and not game.active_request.is_visible_in_tree(), "숙련도를 닫으면 수락 전 의뢰는 계속 숨김")
	key(KEY_TAB)
	click(bag.get_node("%BagHeader").get_node("%Close").get_global_rect().get_center())
	check(not bag.panel.visible and not game.active_request.is_visible_in_tree(), "가방 닫기 버튼으로도 수락 전 의뢰 숨김")
	game.get_node("Farm/Player").position = game.grid.cell_center(game.grid.bed_rect.get_center())
	var saved_foot: Vector2 = game.get_node("Farm/Player").position
	check(game._save_game(), "인사 후 농장 저장")
	var snapshot: Dictionary = preload("res://game/game_save.gd").new().read(path)
	check(not snapshot.has("first_greeting") and snapshot.player_name == "[b]나리", "완료 시 구버전 농장과 같은 저장 형식")
	game = await open_farm()
	check(not game.get_node("FirstGreeting").visible and game.get_node("Farm/Player").position.distance_to(saved_foot) < 1.0, "일반 저장은 기존 위치에서 재개")
	check(not game.active_request.is_visible_in_tree() and not game.get_node("Farm/Headman/RequestMarker").visible, "설치 전 저장에서 의뢰와 느낌표 숨김 유지")
	game.inventory.select_slot(4)
	var actor = game.get_node("Farm/Player")
	actor.get_node("Tilling").clear_mouse_target()
	npc = game.get_node("Farm/Headman")
	# 배치 충돌 검사는 귀가를 마친 이장님이 다시 밭에 방문한 상황에서 진행한다.
	origin = GREETING.headman_foot(game.grid)
	npc.get_node("Visit").wait_at_field(origin)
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
	check(not npc.get_node("RequestMarker").visible, "제작대를 놓아도 이장님에게 보고할 일 없음")
	check(visible_request_tasks(game).is_empty(), "설치 직후 이장님 찾아가기 없음")
	check(game.inventory.progression.farming_xp == 0 and game.inventory.progression.level("farming") == 1, "제작대 설치에는 농사 경험치 없음")
	check(grid.bench_bounds.has_point(origin) and npc.visible and not grid.bench_bounds.has_point(npc.position) and not game.get_node("FirstGreeting").visible, "두 번째 칸의 이장님이 설치 완료 직후 바깥에 나타나고 대화는 열리지 않음")
	var step_start: Vector2 = npc.position
	var destination: Vector2 = game.get_node("StructurePlacement/Residents").snapshot().Headman
	check(step_start != destination and game._save_game(), "비켜나는 도중 도착 위치를 저장")
	await create_timer(0.3).timeout
	check(npc.position == destination and grid.resident_can_stand(grid.cell_at(destination)) and grid.cell_at(destination) != actor.occupied_cell(), "빈 이웃 칸에서 걸음을 마침")
	check(game._save_game(), "설치 완료 저장")
	game = await open_farm()
	check(game.get_node("FirstGreeting").player_name == "[b]나리" and visible_request_tasks(game).is_empty(), "재접속 후에도 이장님 재소개 없음")
	check(game.inventory.money == 0 and not game.get_node("RequestPayment/Receipt").visible, "설치 보상은 재접속 시 재지급·재표시되지 않음")
	npc = game.get_node("Farm/Headman")
	actor = game.get_node("Farm/Player")
	check(npc.visible and npc.position == destination, "다시 열어도 옮겨 선 주민 위치 복구")
	check(not npc.get_node("RequestMarker").visible, "재접속 후에도 이장님 느낌표 없음")
	actor.position = destination + Vector2.DOWN * grid.tile_size
	actor.facing = Vector2i.UP
	actor.get_node("Tilling").clear_mouse_target()
	key(KEY_SPACE)
	check(game.get_node("FirstGreeting").visible and not game.get_node("FirstGreeting/Dialogue/Speech").get_parsed_text().contains("우디"), "이장님과 일상 대화")
	await check_request_chain(game)
	unload_current_scene()
	await process_frame
	check_obstacle_approach()
	check_legacy_name_dialogue()
	await check_walk_after_choice()
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	print("이장님 첫 인사 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func check_walk_after_choice() -> void:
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
	key(KEY_SPACE)
	intro.name_field.text = "나리"
	key(KEY_ENTER)
	check(intro.phase == GREETING.Phase.COMPLIMENT and intro.player_name == "나리", "Enter로 이름 확인 후 환영 대사")
	key(KEY_SPACE)
	await process_frame
	click(intro.get_node("%EasyLife").get_global_rect().get_center())
	check(intro.phase == GREETING.Phase.EASY_LIFE and game.affinity.score("headman") == -1, "편하게 살고 싶다는 답에는 부지런함을 강조함")
	var foot: Vector2 = farmer.position
	movement_key(KEY_RIGHT, true)
	movement_key(KEY_RIGHT, false)
	farmer._physics_process(1.0 / 60.0)
	check(farmer.position == foot and intro.phase == GREETING.Phase.EASY_LIFE, "이동 키로 안내나 선물을 건너뛰지 않음")
	for i in 4:
		key(KEY_SPACE)
	Fixture.follow_headman(game)
	key(KEY_SPACE)
	key(KEY_SPACE)
	intro._process(GREETING.LOOK_SECONDS)
	key(KEY_SPACE)
	await process_frame
	click(intro.get_node("%Untidy").get_global_rect().get_center())
	check(intro.phase == GREETING.Phase.UNTIDY and game.affinity.score("headman") == -2, "두 번의 비호감 선택으로 -2")
	check(intro.get_node("Dialogue/Speech").get_parsed_text() == "허허, 요즘 젊은이들은 참 편하게 시작하려는구먼.", "밭이 어수선하다는 답변에는 이장님의 기존 첫마디 유지")
	Fixture.finish_first_greeting(game)
	var seeds: int = game.inventory.quantity("spinach_seed")
	check(seeds == 6 and intro.woody == GREETING.Woody.NONE and not farmer.interaction_blocked, "비호감 분기도 선물과 의뢰가 같음")
	var saved: Dictionary = preload("res://game/game_save.gd").new().read(path)
	check(saved.get("player_name") == "나리" and not saved.has("first_greeting"), "이름과 첫인사 종료를 저장")
	var visit = game.get_node("Farm/Headman/Visit")
	for frame in 400:
		visit.advance(1.0 / 60)
	check(visit.place == visit.Place.HOME and not game.get_node("Farm/Headman").visible, "안내를 마친 뒤 이장님 댁으로 귀가")
	game._open_headman_conversation(false)
	check(intro.visible and not intro.get_node("%DeclineOffer").is_visible_in_tree(), "시금치 의뢰 선택지 없음")
	await finish_dialogue(intro)
	var tasks := visible_request_tasks(game)
	check(intro.woody == GREETING.Woody.NONE and tasks.is_empty(), "이장님 재방문 후에도 우디 안내나 주문 없음")
	check(game.inventory.quantity("spinach_seed") == seeds and game.inventory.quantity("workbench") == 1, "첫인사 선물 수량 보존")
	game = await open_farm()
	check(visible_request_tasks(game) == tasks, "이장님과 대화 후 상태 복원")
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
		check(clear and detour > 4.0 and npc.position.is_equal_approx(goal) and intro.phase == GREETING.Phase.ARRIVAL, "첫 인사에서 %s 둘레를 걸어 대화 위치에 도착" % kind)
		if kind == "상점 주인":
			scene.get_node("StructurePlacement/Residents").register(keeper, keeper_home)
		grid.bench_bounds = Rect2()
	scene.free()

func check_legacy_name_dialogue() -> void:
	var scene := MAIN.instantiate()
	root.add_child(scene)
	var intro = scene.get_node("FirstGreeting")
	var farmer = scene.get_node("Farm/Player")
	intro.begin(farmer, scene.get_node("Farm/Headman"), GREETING.Phase.NAME)
	check(farmer.position == GREETING.meeting_foot(scene.grid) and intro.name_field.is_visible_in_tree(), "예전 밭 입구의 이름 입력부터 이어서 대화")
	intro.name_field.text = "나리"
	key(KEY_ENTER)
	key(KEY_SPACE)
	check(intro.phase == GREETING.Phase.REASON, "이사 이유가 뜬 입력으로 첫 답변을 자동 선택하지 않음")
	intro.get_node("%CityLife").pressed.emit()
	check(intro.phase == GREETING.Phase.CITY_LIFE and scene.affinity.score("headman") == 0, "도시 생활에 지친 이웃에게 중립 반응")
	key(KEY_SPACE)
	key(KEY_SPACE)
	check(intro.phase == GREETING.Phase.FARM, "구버전 밭 입구 저장은 그 자리에서 농장 소개로 합류")
	key(KEY_SPACE)
	key(KEY_SPACE)
	intro._process(GREETING.LOOK_SECONDS)
	key(KEY_SPACE)
	intro.get_node("%Unsure").pressed.emit()
	check(intro.phase == GREETING.Phase.UNSURE and scene.affinity.score("headman") == 0, "두 질문 모두 중립이면 호감도 유지")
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
	check(greeting.met_at_tent and inv.money == 0 and not greeting.can_offer_shop_order(inv), "텐트 설치와 이장님 대화로 주문을 열지 않음")
	check(inv.progression.learned.has("recipe_fertilizer") and not str(visible_request_tasks(game)).contains("비료"), "제작법 기본 제공과 비료 의뢰 없음")
	var checkpoint_path := path + ".first-harvest"
	check(DirAccess.copy_absolute(path, checkpoint_path) == OK, "상점 방문 전 저장 파일 보관")
	visitor.wait_at_home()
	var player = game.get_node("Farm/Player")
	var threshold: Vector2 = game.grid.headman_door
	var bgm: AudioStreamPlayer = game.get_node("SeasonMusic")
	var outdoor_track := bgm.stream
	var room_track := preload("res://assets/audio/sunlight_on_the_floorboards.mp3")
	player.position = threshold
	player.facing = Vector2i.UP
	player.get_node("Tilling").clear_mouse_target()
	key(KEY_SPACE)
	await finish_entry(game)
	var interior = greeting.get_node("Interior")
	check(bgm.stream == room_track and room_track.loop, "이장님 댁 입장 시 전용 배경음 반복")
	await finish_dialogue(greeting)
	check(interior.is_visible_in_tree() and interior.is_physics_processing(), "현관에서 이장님 댁에 들어가면 마루를 걸을 수 있음")
	var ambient = greeting.get_node("AmbientBubble")
	game._update_resident_ambient(2.6)
	check(ambient.is_visible_in_tree() and not interior.request_marker.visible, "비료 보고 느낌표 없이 이장님 말풍선만 표시")
	var greeting_key := "hi.headman." + str(game.affinity.level("headman"))
	check(ambient.get_node("Line").text in GREETING.HEADMAN_ROOM_LINES + [GREETING.AMBIENT_SEASONS[game.calendar.season_id], game.life.Dialogue.HEADMAN_TERMS[game.calendar.TERMS[game.calendar.term_index]], game.life.Lines.get(greeting_key)], "댁에서는 호감도 인사 또는 실내와 제철 이야기 표시")
	interior.guest.position = Vector2(132, 131)
	walk_in_room(interior, &"move_left", 28)
	check(interior.guest.position.x >= 119.4 and interior.guest.position.x < 121.0, "파란 방석 옆에서 걸음이 멈춤")
	interior.guest.position = Vector2(72, 165)
	walk_in_room(interior, &"move_up", 24)
	check(interior.guest.position.y >= 145.7 and interior.guest.position.y < 147.2, "마루를 걸어 소반에 닿으면 멈춤")
	check(not interior._can_stand(Vector2(56, 86)), "이불장의 바닥 영역을 통과하지 않음")
	interior.guest.position = interior.doorway.get_center()
	walk_in_room(interior, &"move_up", 52)
	check(interior._near_host() and interior.guest.position.y < 120.0, "현관에서 가운데 마루를 걸어 이장님 곁에 도착")
	key(KEY_SPACE)
	await process_frame
	check(not ambient.visible and inv.money == 0 and not greeting.has_node("%RecipeNotice"), "첫 거름 의뢰와 제작법 안내 없이 대화")
	check(not skip.is_visible_in_tree() and not decline.is_visible_in_tree(), "평소 대화에 의뢰 선택지 없음")
	await finish_dialogue(greeting)
	check(greeting.get_node("Interior").host._talk_motion == null, "실내 대화를 닫으면 끄덕임 정리")
	check(bgm.stream == room_track, "실내 대화 후에도 이장님 댁 배경음 유지")
	check(not game.get_node("Farm/FarmView").shopkeeper.visible, "제작법을 배워도 상점 주인은 밭에 오지 않음")
	walk_in_room(interior, &"move_down", 56)
	check(interior.doorway.has_point(interior.guest.position), "이장님 곁에서 걸어서 현관으로 돌아옴")
	key(KEY_SPACE)
	await finish_entry(game)
	await process_frame
	check(not interior.visible and not player.interaction_blocked and player.position == threshold, "같은 현관으로 나와서 농장 조작 복귀")
	check(bgm.stream == outdoor_track, "이장님 댁 퇴장 시 계절 배경음 복귀")
	inv.add_item("spinach", 2, "spinach")
	inv.add_item("red_spinach", 1, "spinach")
	check(inv.quantity("spinach") == 2 and inv.quantity("red_spinach") == 1 and inv.money == 0 and not greeting.can_report_request(inv), "세 포기를 수확해도 보고나 정산 없음")
	var shop = game.get_node("HUD/SeedShop")
	var shop_room = game.get_node("HUD/ShopRoom")
	var trade_choices: Control = shop.get_node("%Choices")
	var order_choices: Control = shop.get_node("%OrderChoices")
	var offer_next: Button = shop.get_node("%OfferNext")
	var accept_order: Button = shop.get_node("%FirstOrder")
	var decline_order: Button = shop.get_node("%DeclineOrder")
	var review: Button = shop.get_node("%ReviewOrder")
	var deliver: Button = shop.get_node("%DeliverOrder")
	var trade: Button = shop.get_node("%TradeMenu")
	shop_room.enter()
	check(not shop_room.request_marker.visible, "농장 방문 전에는 주문 느낌표 없음")
	await shop._enter("나리", greeting.can_offer_shop_order(inv))
	check(shop.get_node("%BuyMenu").is_visible_in_tree() and not offer_next.is_visible_in_tree(), "방문 전에는 일반 거래만 가능")
	await shop._close(0.0)
	shop_room.hide()
	# 실제 귀가 경로와 저장 복원은 test_new_regular에서 검증한다.
	game._regular_arrived(visitor.Place.HOME)
	await process_frame
	var expanded_size: Vector2 = game.active_request.size
	var indicator: Label = game.active_request.get_node("FoldIndicator")
	check(indicator.is_visible_in_tree() and indicator.text == "▲", "펼친 미션 박스 오른쪽에 접기 표시")
	click(game.active_request.get_node("Content/Order").get_global_rect().get_center())
	var summary: Label = game.active_request.get_node("Summary")
	check(summary.is_visible_in_tree() and summary.text == "이벤트 (1)" and visible_request_tasks(game).is_empty(), "접은 패널은 진행 중인 이벤트 수만 표시")
	await process_frame
	check(game.active_request.size.x == expanded_size.x and game.active_request.size.y < expanded_size.y and indicator.text == "▼", "접으면 가로 폭을 유지하고 한 줄 높이와 펼치기 표시로 변경")
	click(indicator.get_global_rect().get_center())
	check(indicator.text == "▲", "화살표를 눌러 펼치면 접기 표시 복원")
	check(not summary.is_visible_in_tree() and visible_request_tasks(game) == [["상점에서 주문 받기", false]], "접힌 박스를 클릭하면 상점에서 주문 받기 복원")
	shop_room.enter()
	check(shop_room.request_marker.visible and shop_room.host.texture == preload("res://assets/npcs/shopkeeper.png"), "상점에 들어서면 상점 주인과 새 주문 느낌표 표시")
	var initial_affinity: int = game.affinity.score("shopkeeper")
	for season: String in ["spring", "summer", "autumn", "winter"]:
		var order = greeting.shop_order
		order.accepted = false
		inv.season_id = season
		shop_room.face_host()
		await shop._enter("나리", greeting.can_offer_shop_order(inv))
		check(offer_next.has_focus() and not accept_order.is_visible_in_tree() and shop.get_node("%Speech").text.contains("나리"), "상점 주인이 이름을 부르며 인사")
		offer_next.pressed.emit()
		check(shop.get_node("%Speech").text.contains("방송국"), "상점 주인의 방송 출연 이야기")
		offer_next.pressed.emit()
		check(accept_order.has_focus() and decline_order.is_visible_in_tree() and not offer_next.is_visible_in_tree() and shop.get_node("%Speech").text.contains("시금치 세 포기"), "시금치 세 포기 제안 · " + season)
		var before_order: Dictionary = inv.snapshot()
		check(not trade_choices.is_visible_in_tree() and shop.get_node_or_null("%SkipOrder") == null, "한 페이지 상점 의뢰에서는 거래와 건너뛰기를 숨김")
		if season == "spring":
			shop.get_node("%BuyMenu").pressed.emit()
			shop.get_node("%SellMenu").pressed.emit()
			check(shop.page == shop.Page.TALK and not order.accepted and inv.snapshot() == before_order, "의뢰 응답 전에는 거래 화면 진입과 씨앗 수령 차단")
			await process_frame
			click(decline_order.get_global_rect().get_center())
			check(not order.accepted and inv.snapshot() == before_order and review.is_visible_in_tree() and review.text == "이벤트 보기" and not order_choices.is_visible_in_tree(), "거절하면 씨앗 지급 없이 이벤트 보기와 거래 선택 표시")
			var deferred: Dictionary = preload("res://game/game_save.gd").new().read(path)
			check(deferred.get("shop_order_declined") == true and not deferred.has("shop_order_season"), "거절한 주문은 계절을 고정하지 않고 저장")
			await process_frame
			click(shop.get_node("%SellMenu").get_global_rect().get_center())
			check(shop.page == shop.Page.SELL, "거절 뒤 클릭으로 판매 진입")
			key(KEY_ESCAPE)
			check(trade_choices.is_visible_in_tree() and not order_choices.is_visible_in_tree(), "같은 대화에서 거래를 닫아도 의뢰를 재차 묻지 않음")
			await shop._close(0.0)
			shop_room.face_host()
			await shop._enter("나리", greeting.can_offer_shop_order(inv))
			check(review.is_visible_in_tree() and shop.get_node("%BuyMenu").is_visible_in_tree() and shop.get_node("%SellMenu").is_visible_in_tree(), "재방문에도 이벤트 보기·구매하기·판매하기 표시")
			await process_frame
			click(review.get_global_rect().get_center())
			check(order_choices.is_visible_in_tree() and not trade_choices.is_visible_in_tree() and not order.accepted, "이벤트 보기로 제안을 다시 듣고 수락 여부 선택")
			await process_frame
			key(KEY_ENTER)
			key(KEY_ENTER)
			await process_frame
			check(accept_order.has_focus() and accept_order.get_node("Cursor").visible, "의뢰 제안에서 수락을 가리킴")
			key(KEY_DOWN)
			check(shop.get_node("%CautiousOrder").has_focus(), "조심스러운 수락으로 이동")
			key(KEY_DOWN)
			check(decline_order.has_focus() and not accept_order.get_node("Cursor").visible, "아래 방향키로 거절을 가리킴")
			key(KEY_UP)
			key(KEY_ENTER)
			check(shop.get_node("%Speech").text.contains("걱정 마세요"), "조심스러운 수락에 안심시키는 대사")
		else:
			accept_order.pressed.emit()
		check(order.accepted and inv.snapshot() == before_order, "주문 수락 시 추가 지급 없음 · " + season)
		check(shop.page == shop.Page.LEAVING and shop.get_node("%Speech").text.contains("시금치") and not trade_choices.visible and not order_choices.visible and not deliver.is_visible_in_tree() and not trade.is_visible_in_tree(), "수락 뒤 감사 인사만 표시 · " + season)
		accept_order.pressed.emit()
		check(inv.snapshot() == before_order, "주문 버튼 재입력으로 씨앗 중복 수령 없음")
		await shop.conversation_closed
		check(not shop.visible and not player.shop_open, "감사 인사 후 자동 종료 · " + season)
	inv.season_id = "spring"
	check(greeting.shop_order.ready_to_deliver(inv), "수락 전에 수확한 일반·희귀 시금치도 합산")
	check(inv.sell({"spinach":2}), "일반 두 포기를 팔면 붉은 시금치 한 포기만 남음")
	shop_room.face_host()
	await shop._enter("나리")
	check(trade_choices.is_visible_in_tree() and not review.is_visible_in_tree() and not deliver.is_visible_in_tree() and not trade.is_visible_in_tree(), "작물 준비 중에는 구매·판매만 표시")
	deliver.pressed.emit()
	check(inv.paid_request_amount(GREETING.ShopOrder.RECEIPT) == 0, "수량이 부족하면 첫 납품이 완료되지 않음")
	inv.add_item("spinach", 1, "spinach")
	check(not deliver.is_visible_in_tree(), "한 포기 부족할 때도 건네기 버튼 숨김")
	inv.add_item("spinach", 1, "spinach")
	await process_frame
	check(deliver.is_visible_in_tree() and deliver.text == "건네기" and deliver.has_focus() and trade.is_visible_in_tree() and not trade_choices.visible, "건네기와 상점 거래하기만 표시")
	check(shop.get_node("%DeliveryIcon").texture == inv.catalog.spinach.icon and shop.get_node("%DeliveryAmount").text == "시금치 × 3", "시금치 두 품질을 합친 납품 수량과 아이콘")
	click(trade.get_global_rect().get_center())
	check(shop.page == shop.Page.BUY and inv.quantity("spinach") == 2, "거래를 고르면 납품하지 않고 거래창 열기")
	shop.trade_tabs.get_node("%SellTab").pressed.emit()
	check(shop.page == shop.Page.SELL and inv.sell({"spinach": 1}), "준비한 작물 중 하나 판매")
	key(KEY_ESCAPE)
	check(trade_choices.is_visible_in_tree() and not deliver.is_visible_in_tree(), "판매로 수량이 부족해지면 거래창에서 돌아올 때 납품 숨김")
	inv.add_item("spinach", 1, "spinach")
	await process_frame
	key(KEY_ENTER)
	check(shop.page == shop.Page.BARGAIN and inv.paid_request_amount(GREETING.ShopOrder.RECEIPT) == 0, "첫 주문도 확정 전에는 미정산")
	check(shop.get_node("%AcceptPrice").text == "납품 확정", "일반 판매와 납품 정산 구분")
	key(KEY_ESCAPE)
	await process_frame
	check(deliver.has_focus() and greeting.shop_order.ready_to_deliver(inv) and inv.paid_request_amount(GREETING.ShopOrder.RECEIPT) == 0, "취소하면 작물을 유지하고 납품 버튼으로 복귀")
	click(deliver.get_global_rect().get_center())
	await process_frame
	check(shop.page == shop.Page.BARGAIN, "건네기 버튼을 클릭해 가격 재확인")
	check(game.affinity.score("shopkeeper") == initial_affinity, "처음 거절한 뒤 재수락·일반 판매·가격 제안으로 점수를 얻지 않음")
	var before_payment: int = inv.money
	click(shop.get_node("%AcceptPrice").get_global_rect().get_center())
	shop.get_node("%AcceptPrice").pressed.emit()
	check(inv.money == before_payment + 120, "납품 확정을 다시 눌러도 한 번만 정산")
	check(game.get_node("RequestPayment/RewardSound").playing and not shop.get_node("%Chime").playing, "첫 납품은 일반 판매음과 겹치지 않고 보상음만 재생")
	check(game.affinity.score("shopkeeper") == initial_affinity + 2, "첫 납품 정산 시 상점 주인 호감도 +2")
	check(inv.paid_request_amount(GREETING.ShopOrder.RECEIPT) == 120, "카운터에서 일반 두 포기와 붉은 시금치 한 포기 납품")
	check(not deliver.is_visible_in_tree() and shop.get_node("%Speech").text == "싱싱하네요! 고마워요, 나리님!", "납품 직후 채소 감사 인사 표시")
	await process_frame
	check(offer_next.has_focus() and not trade_choices.is_visible_in_tree() and not accept_order.is_visible_in_tree(), "첫 납품 감사 인사에서 거래 대신 다음 버튼에 포커스")
	key(KEY_SPACE)
	check(shop.get_node("%Speech").text.contains("오른쪽 벽") and shop_room.get_node("Layout/BoardSign").visible, "실제로 열린 게시판 위치 안내")
	click(shop.get_node("%Speech").get_global_rect().get_center())
	var board_hint: String = shop.get_node("%Speech").text
	check(board_hint.contains("Space") and board_hint.contains("B 키") and offer_next.text == "닫기", "게시판 위치와 여는 법만 안내한 뒤 닫기")
	key(KEY_ENTER)
	if shop.page == shop.Page.TALK:
		key(KEY_ESCAPE)
	await shop.conversation_closed
	check(shop_room.is_physics_processing() and not player.shop_open, "안내 종료 후 상점 이동 재개")
	key(KEY_B)
	check(game.get_node("RequestBoard").visible, "안내 직후 B 키로 게시판 열기")
	key(KEY_ESCAPE)
	shop_room.hide()
	check(not greeting.is_request_ready(inv) and not game.has_node("Farm/VillageFeast"), "납품 후 마을 잔치와 몸보신 의뢰 없음")
	check(not game.active_request.has_node("Content/Hoe") and inv.quantity("red_spinach") == 0 and inv.quantity("spinach") == 0, "납품 작물 차감과 안내 제거")
	inv.progression.record_action("craft", "fertilizer")
	check(not greeting.can_offer_kimjang(inv) and inv.progression.level("farming") < 3, "김장 의뢰는 농사 Lv.3에서 개방")
	var previous_path := path
	path = checkpoint_path
	var checkpoint := await open_farm()
	check(not checkpoint.get_node("FirstGreeting").can_offer_shop_order(checkpoint.inventory) and checkpoint.inventory.progression.learned.has("recipe_fertilizer") and checkpoint.inventory.money == 0, "상점 방문 전 재접속하면 기본 제작법과 잔액 보존")
	path = previous_path
	DirAccess.remove_absolute(checkpoint_path)
