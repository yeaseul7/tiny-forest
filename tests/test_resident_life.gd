extends "res://tests/test_poppy_visit.gd"

const Affinity := preload("res://features/greeting/affinity.gd")
const Life := preload("res://features/greeting/resident_life.gd")
const Meal := preload("res://features/cooking/camp_meal.gd")

func run() -> void:
	check_seasonal_remarks()
	check_levels()
	check_bargain_rates()
	setup_game()
	await process_frame
	check_memories()
	game.free()
	await process_frame
	setup_game()
	await process_frame
	await check_board_and_save()
	print("주민 호감도 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func check_seasonal_remarks() -> void:
	var resident := Life.new()
	var clock := preload("res://game/game_calendar.gd").new()
	resident.calendar = clock
	var previews := []
	for day in range(1, 121):
		var line := resident.seasonal_remark("headman")
		check((line == Life.Dialogue.HEADMAN_TERMS[clock.term]) if day % 5 == 1 else line.is_empty(), "절기마다 이장님 이야기 한 번 · %d일" % day)
		var hint := resident.seasonal_remark("shopkeeper")
		if not hint.is_empty():
			previews.append(day)
		check(resident.seasonal_remark("headman").is_empty() and resident.seasonal_remark("shopkeeper").is_empty(), "같은 날 말풍선 반복 방지")
		clock.advance(clock.DAY_SECONDS)
	check(previews == [15, 20, 25, 35, 45, 55, 65, 75, 85, 95, 105, 115], "마을 행사 12개 전날 준비 이야기")
	check(not resident.seasonal_remark("headman").is_empty(), "다음 해 입춘 이야기")
	check(Life.valid(resident.snapshot(), clock.elapsed_days), "절기 이야기를 들은 날짜 저장")

func check_levels() -> void:
	var model := Affinity.new()
	check(model.restore({}), "구버전은 일상 점수 없이 시작")
	model.choose("small_home", "small")
	check(model.level("woody") == 1, "서먹한 관계")
	for id in Affinity.RESIDENTS:
		var start := model.score(id)
		for day in 32:
			check(model.daily(id, "talk", day) == {id: 1}, "매일 첫 인사만 +1")
			check(model.daily(id, "talk", day).is_empty(), "당일 중복 차단")
			var expected := 2
			for threshold in [5, 15, 30]:
				expected += int(start + day + 1 >= threshold)
			check(model.level(id) == expected, "주민별 단계 경계")
		check(model.daily(id, "board", 31) == {id: 1} and model.daily(id, "board", 31).is_empty(), "인사와 납품 별도")
	var copy := Affinity.new()
	check(copy.restore(model.snapshot(), 31) and copy.snapshot() == model.snapshot(), "여섯 주민별 기록 복원")
	check(not copy.restore(model.snapshot(), 30), "미래 날짜 거절")
	check(not Life.valid({"dates":{"pair": 3}, "counts":{}}, 2), "아직 듣지 않은 미래 대화 거절")

func check_bargain_rates() -> void:
	var inventory := preload("res://features/inventory/inventory.gd")
	var scores := [-1, 0, 5, 15, 30]
	var bonus := [-5, 0, 5, 10, 15]
	var openings := ["오늘은 얼마를 생각하고 계세요?", "얼마면 될까요?", "오늘도 좋은 걸 가져오셨네요!", "직접 기르신 거라 믿고 사는 거예요.", "우리 사이에 제가 좀 더 쳐 드려야죠!"]
	for index in scores.size():
		var life := Life.new()
		life.affinity = Affinity.new()
		life.calendar = preload("res://game/game_calendar.gd").new()
		check(life.affinity.restore({"scores": {"shopkeeper": scores[index]}, "bargain_reply_count": 30}), "기존 흥정 점수로 시작")
		check(life.bargain_opening() == openings[index], "호감도별 첫 흥정 인사")
		var previous := ""
		for attempt in 8:
			var points: int = bonus[index] - [0, 5, 10, 15, 20, 20, 20, 20][attempt]
			check(life.bargains_today() == attempt and life.bargain_adjustment() == points, "당일 다섯 번째부터 감점 고정")
			check(inventory.bargain_threshold(10, life.bargain_adjustment()) == 100 + 2 * points, "열무 36원 제안 확률")
			check(inventory.bargain_threshold(19, life.bargain_adjustment()) == 55 + 2 * points, "열무 39원 제안 확률")
			var line := life.bargain_opening()
			check(not line.is_empty() and previous != line and life.bargain_opening() == line, "직전 흥정과 다른 대사, 같은 화면에서 대사 유지")
			if attempt == 2:
				check(line == ("아이고, 우리 단골손님 또 시작이시네!" if index == 4 else "오늘 흥정에 재미 들이셨나 봐요?"), "각별한 단골에게는 농담")
			previous = line
			life.bargain(10, attempt % 2 == 0)
		life.calendar.played_seconds += life.calendar.DAY_SECONDS
		check(life.bargains_today() == 0 and life.bargain_opening() == openings[index] and life.bargain_adjustment() == bonus[index], "새날 첫 인사와 보정 복구")
		life.bargain(1, false)
		check(life.bargains_today() == 1 and life.snapshot().counts.attempts == 9, "일일 횟수와 평생 기록 분리")
	check(inventory.bargain_threshold(1, 15) == 195 and inventory.bargain_threshold(20, -25) == 5, "성공 확률은 2.5% 이상 97.5% 이하")

func check_memories() -> void:
	var life: Life = game.life
	var model: Affinity = game.affinity
	var bag = game.inventory
	model.choose("small_home", "small")
	check(life.talk("woody") == Life.Lines["woody.1"], "인사로 점수가 회복돼도 처음엔 서먹한 말투")
	for day in range(1, 6):
		model.daily("woody", "talk", day)
	clock.played_seconds = clock.DAY_SECONDS * 5
	check(life.talk("woody") == Life.Lines["woody.tent"], "텐트에 대한 첫 답변을 기억")
	check(life.talk("woody", true, true) == Life.Lines["woody.rain3"], "비 오는 날 목공소")
	check(life.greet("woody") == Life.Lines["hi.woody.3"] and life.greet("woody") == "", "먼저 건네는 인사는 하루 한 번")
	check(model.score("woody") == 5, "자동 인사에 점수 없음")
	bag.add_item("spinach", 1, "spinach")
	check(life.talk("headman") == Life.Lines["headman.spinach"], "첫 수확을 기억")
	check(life.talk("headman") != Life.Lines["headman.spinach"], "같은 소식은 한 번만")
	check(life.couple_story()[1] == [Life.Lines["pair.harvest"], Life.Lines["pair.harvestb"]], "부부가 첫 수확 소식을 주고받음")
	check(life.couple_story().is_empty(), "하루 한 가지 소식")
	check(life.talk("sundeok", false, false, true) == Life.Lines["sundeok.tired"], "체력에 맞춰 걱정")
	visit.marked.emit()
	check(life.talk("sundeok") == Life.Lines["sundeok.mark"], "뽀삐 마킹 반응")
	var food = bag.catalog.roast_sweet_potato
	var meal := Meal.new(food, food.cook_seconds)
	grid.meal_stage_changed.emit(meal)
	meal.advance(22)
	grid.meal_stage_changed.emit(meal)
	check(life.snapshot().counts["meal/" + food.id] == 1 and life.talk("eunju") == Life.Lines["eunju.cook"], "조리 완료 후 타기 직전 경고는 제외")
	life.news("seongho.expand")
	clock.played_seconds += 3 * clock.DAY_SECONDS
	check(life.talk("seongho") != Life.Lines["seongho.expand"], "지난 소식 만료")
	for i in 3:
		life.bargain(15, true)
	check(life.talk("shopkeeper") == Life.Lines["shopkeeper.streak"], "연속 흥정 성공 반응")
	check(Life.valid(life.snapshot(), clock.elapsed_days), "상황별 대화와 흥정 기록은 저장 가능")
	for id in Affinity.RESIDENTS:
		for day in range(9, 40):
			model.daily(id, "talk", day)
	clock.played_seconds = clock.DAY_SECONDS * 39 + clock.DAYLIGHT_START
	for id in Affinity.RESIDENTS:
		check(life.greet(id) == Life.Lines["hi." + id + ".5"], "최고 단계 인사 " + id)
		var host: String = "shop" if id == "shopkeeper" else id
		check(life.deliver(host, "spinach") == Life.Lines["paid." + id + ".5"], "최고 단계 납품 답례 " + id)
	check(life.bargain(10, false) == Life.Lines["lose.5"], "친근한 흥정 실패 반응")
	check(life.couple_story()[1][0] == Life.Lines["pair.food"], "은주에게 전달한 작물 이야기")

func check_board_and_save() -> void:
	var board = game.requests
	var ui = game.get_node("RequestBoard")
	var order = board.ORDER.new()
	order.accepted = true
	game.inventory.add_item("spinach", 3, "spinach")
	check(game.inventory.fulfill_shop_order(order) > 0, "게시판 해금")
	var index: int = board.cards.find_custom(func(c): return c.id == "spinach")
	check(index >= 0, "첫날 시금치 공고")
	if index < 0:
		game.free()
		return
	var card: Dictionary = board.cards[index]
	card.who = "sundeok"
	check(board.accept(index) and not board.deliver(index, ["sundeok"]), "수량 부족 시 납품 취소")
	game.inventory.add_item("spinach", card.qty, "spinach")
	check(not board.deliver(index, ["headman"]) and game.affinity.score("sundeok") == 0, "다른 주민에게는 납품 불가")
	game._meet_sundeok()
	check(ui.visible and ui._index == index, "할머니와 대화 시 납품 우선")
	ui._submit()
	check(ui.receipt_line == Life.Lines["paid.sundeok.2"] and game.affinity.score("sundeok") == 1, "납품 답례와 점수")
	for lang in ["en", "ja", "zh_CN", "ko"]:
		TranslationServer.set_locale(lang)
		await process_frame
		for id in Affinity.RESIDENTS:
			for stage in range(1, 6):
				var line: String = Life.Lines["paid.%s.%d" % [id, stage]]
				var note: Label = ui._text(ui.get_node("Backdrop"), tr(line), Rect2(16,81,277,21), ui.INK, 1)
				check(note.autowrap_mode == TextServer.AUTOWRAP_OFF, "답례 한 줄 " + lang + " " + line)
				note.free()
	ui.close()
	check(not board.deliver(index, ["sundeok"]) and game.affinity.score("sundeok") == 1, "번역 변경과 중복 정산은 점수 없음")
	game.life.talk("sundeok", true)
	game.life.couple_story()
	game.life.bargain(15, true)
	game.affinity.reply_to_bargain("thanks", clock.elapsed_days)
	var memory: Dictionary = game.life.snapshot()
	var path := OS.get_temp_dir().path_join("resident-life-%d.save" % OS.get_process_id())
	game._save.path = path
	game._save_enabled = true
	check(game._save_game(), "호감도와 기억 저장")
	game._save_enabled = false
	game.free()
	var restored = await reopen(path)
	check(restored.life.snapshot() == memory and restored.requests.unlocked(), "흥정·부부 대화·납품 기억 복원")
	check(restored.life.bargains_today() == 1 and restored.life.bargain_adjustment() == -5, "재접속해도 당일 흥정 감점 유지")
	check(restored.affinity.reply_to_bargain("thanks", restored.calendar.elapsed_days).is_empty(), "재접속해도 감사 점수 중복 지급 방지")
	restored.life.talk("sundeok")
	check(restored.affinity.score("sundeok") == 2 and restored.life.couple_story().is_empty(), "재접속해도 중복 인사·대화 방지")
	restored._save_enabled = false
	unload_current_scene()
	await process_frame
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
