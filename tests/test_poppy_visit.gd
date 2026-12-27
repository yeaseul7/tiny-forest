extends "res://tests/test_mouse_placement.gd"

const Visit := preload("res://features/greeting/poppy_visit.gd")
const Fixture := preload("res://tests/work_fixture.gd")
var visit: Visit
var talk: CanvasLayer
var clock: RefCounted
var grid: RefCounted

func capture(tag: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		return
	game._follow_player()
	await process_frame
	await process_frame
	# 정지 자세에서는 다음 그리기 신호가 생략될 수 있으므로 캡처할 프레임을 직접 그린다.
	RenderingServer.force_draw(false)
	check(root.get_texture().get_image().save_png(args[0] + "-" + tag + ".png") == OK, "실행 화면 저장")

func capture_choices(prefix: String) -> void:
	for locale in ["en", "ja", "zh_CN", "ko"]:
		TranslationServer.set_locale(locale)
		await process_frame
		await capture(prefix + "choice-" + locale)
	if not OS.get_cmdline_user_args().is_empty():
		var size := root.size
		var scale_before: float = talk.ui_scale
		root.size = Vector2i(576, 384)
		talk.ui_scale = 1.25
		for locale in ["ja", "en", "zh_CN", "ko"]:
			TranslationServer.set_locale(locale)
			await process_frame
			talk._show_line(true)
			await capture(prefix + "compact-" + locale)
		root.size = size
		talk.ui_scale = scale_before
		await process_frame
		talk._show_line(true)
		await process_frame

func check_gift(id: String, count: int, tag: String) -> void:
	var popup = talk.get_node("RecipePopup")
	var reward = popup.get_node("%RecipeReward")
	var item: Resource = game.inventory.catalog[id]
	check(popup.is_visible_in_tree() and not talk.get_node("Dialogue").visible, "순덕 할머니 선물은 공통 획득창에 표시")
	check(reward.get_node("Well/Product").texture == item.icon and reward.get_node("Info/Title").text == tr("%s %d개 획득") % [tr(item.display_name), count], "선물 아이콘과 획득 수량 · " + id)
	check(popup.get_node("Frame").get_global_rect().get_center().distance_to(root.get_visible_rect().get_center()) <= 1, "선물 획득창 중앙 정렬")
	click(Vector2(10, 10))
	check(popup.visible and player.greeting_open, "외부 클릭으로 선물 확인과 대화를 건너뛰지 않음")
	if not OS.get_cmdline_user_args().is_empty():
		await create_timer(0.5).timeout
	await capture(tag)
	if id == "wooden_fence":
		if not OS.get_cmdline_user_args().is_empty():
			var size := root.size
			var scale_before: float = talk.ui_scale
			root.size = Vector2i(576, 384)
			talk.ui_scale = 1.25
			await process_frame
			talk._fit_dialogue()
			for locale in ["ja", "en", "zh_CN", "ko"]:
				TranslationServer.set_locale(locale)
				await capture(tag + "-compact-" + locale)
				check(reward.get_node("Info/Title").text == tr("%s %d개 획득") % [tr(item.display_name), count], "언어 변경 후 선물명과 개수 · " + locale)
			root.size = size
			talk.ui_scale = scale_before
			await process_frame
			talk._fit_dialogue()
		click(popup.get_node("%RecipeConfirm").get_global_rect().get_center())
	else:
		key(KEY_SPACE)
	check(not popup.visible and talk.get_node("Dialogue").is_visible_in_tree() and not talk.get_node("Dialogue/Gift").visible, "확인 후 옛 선물 명패 없이 작별 인사")
	check(visit.motion == Visit.Motion.TALK and game.inventory.quantity(id) == count, "확인 시 선물 중복 지급과 조기 퇴장 없음")
	await capture(tag + "-goodbye")

func until_motion(goal: Visit.Motion) -> void:
	for i in 150:
		if visit.motion == goal:
			return
		game._process(0.05)
	check(false, "예상한 동작 도달 %d / 현재 %d" % [goal, visit.motion])

func setup_game() -> void:
	start_game()
	game.set_process(false)
	player.set_physics_process(false)
	visit = game.poppy
	talk = game.get_node("FirstGreeting")
	grid = game.grid
	clock = game.calendar
	stand(grid.bed_rect.get_center())
	game._visit_gap_remaining = 0.0

func next_clear(day: int) -> int:
	while game.WEATHER_FORECAST.weather_on(day, "spring").id != &"clear":
		day += 1
	clock.played_seconds = day * clock.DAY_SECONDS
	game._update_weather()
	return day

func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.unfocusable = true
		root.mouse_passthrough = true
		DisplayServer.window_set_input_event_callback(Callable(), root.get_window_id())
	setup_game()
	await process_frame
	check(not visit.eligible(0, true), "첫날 제외")
	check(not visit.eligible(1, false) and visit.chances == 0, "악천후는 기회 미소모")
	var day := next_clear(2)
	game._process(20.0)
	check(visit.chances == 0 and not visit.active(), "입력 없이 기다리는 동안 뽀삐 방문 기회 보존")
	var seed_before: int = grid.world_seed
	# 두 번 연속 미당첨이 나오는 월드에서 세 번째 보장을 시험한다.
	for seed_value in 100:
		grid.world_seed = seed_value
		visit.stage = Visit.Stage.WAIT
		visit.last_day = -1
		visit.chances = 0
		if not visit.eligible(day, true) and not visit.eligible(day + 1, true):
			break
	check(not visit.eligible(day + 1, true) and visit.chances == 2, "같은 날짜 재추첨 방지")
	grid.world_seed = seed_before
	day = next_clear(day + 2)
	check(visit.eligible(day, true) and visit.chances == 3, "세 번째 확정")
	game._visit_gap_remaining = 1.0
	Fixture.finish_walk(game)
	game._process(0.05)
	check(not visit.active(), "다른 주민 방문 간격 준수")
	game._visit_gap_remaining = 0.0
	var before: int = grid.wild_weeds.size()
	game._process(0.05)
	check(visit.active() and player.greeting_open, "주인공 마당에서 이벤트 시작")
	if not visit.active():
		quit(1)
		return
	until_motion(Visit.Motion.NIBBLE)
	game._process(0.18)
	await capture("nibble")
	var real: bool = grid.wild_weeds.has(visit._cell)
	check(real, "기본 마당에서는 실제 야생 풀 우선")
	until_motion(Visit.Motion.TALK)
	check(before - grid.wild_weeds.size() == int(real) and game.inventory.quantity("weed") == 0, "마당 풀 한 포기만 소비")
	check(visit.stage == Visit.Stage.BITTEN and talk.visible, "할머니 대화")
	await capture("hello")
	key(KEY_SPACE)
	key(KEY_SPACE)
	check(talk.get_node("%OfferReplies").is_visible_in_tree(), "세 가지 선택지")
	await capture_choices("")
	var rude = talk.get_node("%DeclineOffer")
	click(rude.get_global_rect().get_center())
	check(game.affinity.score("sundeok") == -1, "꾸짖으면 호감도 감소")
	await capture("answer")
	await process_frame
	for i in 3:
		key(KEY_SPACE)
	check(game.inventory.quantity("wooden_fence") == 4 and visit.stage == Visit.Stage.FENCE, "울타리 네 개 선물")
	await check_gift("wooden_fence", 4, "gift")
	key(KEY_SPACE)
	until_motion(Visit.Motion.HOME)
	check(not player.greeting_open and not grid.grandmother_home.dog_away and not talk.visible, "귀가 후 조작 복구")
	check(visit._dog.position.is_equal_approx(grid.grandmother_home.dog_foot), "귀가한 뽀삐가 개집 옆 자리로 복귀")
	check(game.active_request.get_node("Content/Poppy").visible, "울타리 목표 표시")
	await capture("task")
	var inv = game.inventory
	inv.assign_slot(0, "wooden_fence")
	inv.select_slot(0)
	var center: Vector2i = grid.bed_rect.get_center()
	for y in range(-4,5):
		for x in range(-4,5):
			if visit.fence_count() >= 4:
				break
			var cell := center + Vector2i(x, y)
			if grid.fence_placement_error(cell + Vector2i.DOWN, cell).is_empty():
				check(grid.install_fence(cell, cell + Vector2i.DOWN, inv), "직접 설치")
	check(visit.stage == Visit.Stage.DONE and not game.active_request.get_node("Content/Poppy").visible, "네 번째 설치 때 자동 완료")
	check(game.affinity.score("sundeok") == 0, "완료 보너스 한 번")
	grid.boundary_changed.emit()
	check(game.affinity.score("sundeok") == 0 and Visit.valid(visit.snapshot(), day, game.affinity.snapshot()), "중복 완료 방지와 저장 검증")
	await check_walk(day, "walk")
	game.free()
	await process_frame
	await check_fenced()
	await check_disk(false)
	await check_disk(true)
	print("뽀삐 방문 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func check_walk(day: int, tag: String) -> void:
	check(not visit.eligible(day, true), "완료 당일 산책 없음")
	var walk_day := next_clear(day + 1)
	while walk_day < day + 120 and not visit.eligible(walk_day, true):
		walk_day = next_clear(walk_day + 1)
	check(not visit.eligible(walk_day, false), "맑지 않으면 산책하지 않음")
	game.get_node("HUD/Calendar").present(clock)
	game.get_node("HUD/Notice").hide()
	var weeds: Dictionary = grid.wild_weeds.duplicate()
	visit.try_start(true, true, 1.0)
	check(visit.walking() and not player.greeting_open, "산책 시 농작업 유지")
	for i in 150:
		if visit.motion == Visit.Motion.SIT:
			break
		visit.advance(0.05)
	check(visit.motion == Visit.Motion.SIT, "마당에서 잠깐 쉬기")
	await capture(tag)
	for i in 200:
		if not visit.walking():
			break
		visit.advance(0.05)
	check(not visit.walking() and not visit.eligible(walk_day, true) and grid.wild_weeds == weeds, "산책 후 귀가·하루 한 번·풀 보존")

func place_fences(count: int) -> void:
	equip("wooden_fence", count)
	var center: Vector2i = grid.bed_rect.get_center()
	for y in range(2, 6):
		for x in range(-2, 3):
			if visit.fence_count() == count:
				return
			var cell := center + Vector2i(x, y)
			if grid.fence_placement_error(cell + Vector2i.DOWN, cell).is_empty():
				check(grid.install_fence(cell, cell + Vector2i.DOWN, game.inventory), "방문 전 울타리 설치")
	check(visit.fence_count() == count, "설치 수량 확인")

func check_fenced() -> void:
	setup_game()
	await process_frame
	place_fences(4)
	var day := next_clear(3)
	var weeds: Dictionary = grid.wild_weeds.duplicate()
	var posts: Dictionary = grid.boundary.posts.duplicate()
	visit.last_day = day - 1
	visit.chances = 2
	check(visit.eligible(day, true) and visit.chances == 3, "4개 이상도 세 번째 기회 확정")
	Fixture.finish_walk(game)
	game._process(0.05)
	until_motion(Visit.Motion.SNIFF)
	game._process(0.28)
	check(posts.has(visit._cell) and visit._dog.position.distance_to(grid.cell_center(visit._cell)) < grid.tile_size, "실제 울타리 앞에서 킁킁거리기")
	check(not farm.get_node("PoppyGrass").visible, "임시 풀 표시 없음")
	await capture("fence-sniff")
	until_motion(Visit.Motion.MARK)
	game._process(0.65)
	check(visit._mark.visible and visit._mark._leg.rotation > 1.0 and visit._dog.flip_h == (visit._side < 0), "울타리에 등을 돌리고 뒷다리 들기")
	check(game.get_node("PoppyLines/Bubble").visible and player.greeting_open, "마킹 중 말풍선과 연출 유지")
	await capture("fence-mark")
	until_motion(Visit.Motion.TALK)
	check(not visit._mark.visible and visit._dog.self_modulate.a == 1.0, "할머니 대화 전 앉은 자세 복구")
	check(visit.stage == Visit.Stage.AT_FENCE and grid.wild_weeds == weeds and grid.boundary.posts == posts, "풀과 울타리 모두 보존")
	key(KEY_SPACE)
	await capture("fence-hello")
	key(KEY_SPACE)
	check(talk._reply_event() == "poppy_fenced", "울타리 대화 분기")
	await capture_choices("fence-")
	click(talk.get_node("%DeclineOffer").get_global_rect().get_center())
	check(game.affinity.score("sundeok") == -1, "울타리 분기 호감도 감소")
	key(KEY_SPACE)
	key(KEY_SPACE)
	check(visit.stage == Visit.Stage.DONE and game.inventory.quantity("lunchbox") == 1, "설치 과제 없이 도시락 지급과 완료")
	check(not game.active_request.get_node("Content/Poppy").visible and game.inventory.quantity("wooden_fence") == 0, "추가 울타리 보상 및 목표 없음")
	await check_gift("lunchbox", 1, "fence-gift")
	key(KEY_SPACE)
	until_motion(Visit.Motion.HOME)
	grid.boundary_changed.emit()
	check(game.affinity.score("sundeok") == 0 and game.inventory.quantity("lunchbox") == 1, "보상 중복 차단")
	await check_walk(day, "fence-walk")
	check_walk_mark()
	game.free()
	await process_frame

func check_walk_mark() -> void:
	var day := visit.last_day
	for attempt in 3:
		for i in 240:
			day = next_clear(day + 1)
			if visit.eligible(day, true) and visit._roll(day, "poppy_mark", Visit.WALK_MARK_CHANCE):
				break
		visit.try_start(true, true, 1.0)
		for i in 120:
			if visit.motion == Visit.Motion.WALK_MARK:
				break
			visit.advance(0.05)
		visit.advance(0.6)
		check(visit.motion == Visit.Motion.WALK_MARK and visit._mark.visible and not player.greeting_open, "산책 중 마킹은 조작 가능")
		check(not game.get_node("PoppyLines/Bubble").visible, "산책은 말풍선 없이 진행")
		if attempt == 0:
			visit.advance(1.0)
			check(visit.motion == Visit.Motion.SIT, "마킹 후 잠깐 쉬기")
		elif attempt == 2:
			check(grid.remove_structure(grid.FENCE_ITEM, visit._cell, game.inventory, true), "마킹 중인 기둥 회수")
			visit.advance(0.05)
			check(visit.motion == Visit.Motion.SIT and not visit._mark.visible, "울타리 회수 시 마킹 중단")
		visit.stop_walk()
		check(not visit._mark.visible and visit._dog.self_modulate.a == 1.0 and not grid.grandmother_home.dog_away, "산책 중단 시 자세와 위치 복구")
	check(game.affinity.score("sundeok") == 0 and game.inventory.quantity("lunchbox") == 1, "산책 마킹으로 보상과 호감도 변화 없음")

func reopen(path: String) -> Node:
	var scene = preload("res://game/main.tscn").instantiate()
	scene.save_path = path
	scene.legacy_calendar_path = path + ".calendar"
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	change_scene_to_node(scene)
	await scene_changed
	return scene

func check_disk(fenced: bool) -> void:
	setup_game()
	var path := OS.get_temp_dir().path_join("poppy-%d.save" % OS.get_process_id())
	game.save_path = path
	game._save.path = path
	game._save_enabled = true
	visit.last_day = next_clear(2)
	visit.chances = 1
	visit.stage = Visit.Stage.DUE
	place_fences(6 if fenced else 3)
	for cell: Vector2i in grid.wild_weeds.keys():
		grid.remove_meadow_weed(cell)
	var plot: Vector2i = grid.bed_rect.position
	grid.till(plot)
	grid.plant(plot, "spinach_seed")
	var inv = game.inventory
	check(inv.add_item("twig", inv.available("twig")), "가방 채우기")
	Fixture.finish_walk(game)
	game._process(0.01)
	check(farm.get_node("PoppyGrass").visible != fenced, "야생 풀이 없는 미설치 분기에서만 연출용 풀 표시")
	until_motion(Visit.Motion.TALK)
	check(grid.planted_seed(plot) == "spinach_seed" and not farm.get_node("PoppyGrass").visible, "작물 보존 및 임시 풀 제거")
	talk._advance()
	talk._advance()
	talk._answer_offer(0)
	check(game.affinity.score("sundeok") == 2 and game._save_game(), "호감도 상승 직후 대화 중 저장")
	game._save_enabled = false
	game.free()
	var restored = await reopen(path)
	var actor = restored.poppy
	var dialogue = restored.get_node("FirstGreeting")
	var expected := Visit.Stage.AT_FENCE if fenced else Visit.Stage.BITTEN
	check(actor.stage == expected and restored.affinity.score("sundeok") == 2, "대화 선택과 분기 복원")
	actor.try_start(true, true, 1.0)
	check(actor.motion == Visit.Motion.TALK and not dialogue.get_node("%OfferReplies").visible, "답변 반복 없이 반응 대사부터 재개")
	for i in (2 if fenced else 3):
		dialogue._advance()
	var item := "lunchbox" if fenced else "wooden_fence"
	var qty := 1 if fenced else 4
	var goal := Visit.Stage.DONE if fenced else Visit.Stage.FENCE
	check(actor.stage == goal and restored.inventory.snapshot().waiting_rewards.get(item) == qty, "공간이 없으면 수령 대기")
	var reward = dialogue.get_node("RecipePopup/%RecipeReward")
	check(reward.is_visible_in_tree() and reward.get_node("Info/Title").text == restored.inventory.catalog[item].display_name + "\n수령 대기 %d개" % qty and not reward.get_node("Well/Badge").visible, "가방이 가득 차면 획득 표시 없이 대기 수량 안내")
	restored._save_enabled = false
	restored = await reopen(path)
	check(restored.poppy.stage == goal and restored.active_request.get_node("Content/Poppy").visible != fenced, "선물 후 목표 및 완료 복원")
	check(restored.affinity.score("sundeok") == (3 if fenced else 2), "호감도 완료 보너스 복원")
	restored.inventory.remove_item("twig", 50)
	check(restored.inventory.quantity(item) == qty and not restored.poppy.eligible(restored.poppy.last_day, true), "가방을 비우면 한 번만 지급")
	restored._save_enabled = false
	unload_current_scene()
	await process_frame
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
