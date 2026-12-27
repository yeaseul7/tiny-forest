extends "res://tests/test_mouse_placement.gd"

const Fixture := preload("res://tests/work_fixture.gd")

func run() -> void:
	start_game()
	var energy = player.stamina
	var gauge = game.get_node("HUD/Stamina")
	var work = player.get_node("Tilling")
	var cell: Vector2i = game.grid.bed_rect.get_center()
	var inv = game.inventory
	var job = game.get_node("HUD/Workbench").job
	check(energy.current == 100 and gauge.get_node("%Level").value == 100, "새 게임 기력과 게이지")
	check(energy.work_cost("till", preload("res://config/default_hoe.tres"), 1) == 3, "호미 한 칸")
	check(energy.work_cost("till", preload("res://config/mattock.tres"), 1) == 2, "괭이 한 칸")
	check(energy.work_cost("till", preload("res://config/wheel_hoe.tres"), 3) == 6, "실제 경작 칸 수만큼 차감")
	for action in ["gather", "weed_pull", "water"]:
		check(energy.work_cost(action, null, 0) == 3, action)
	for action in ["fertilize", "harvest", "plant"]:
		check(energy.work_cost(action, null, 0) == 2, action)
	check(energy.work_cost("chop", null, 0) == 10 and energy.work_cost("expand", null, 0) == 15, "벌목과 개간")
	Fixture.stand_by(player, cell)
	check(work.try_start(), "맨손 경작 시작")
	work.advance(1.0)
	key(KEY_R)
	check(not player.is_seated and work.is_working(), "작업 중 R은 작업을 중단하지 않음")
	work.cancel()
	check(energy.current == 100 and game.grid.can_till(cell), "취소하면 기력과 흙 보존")
	energy.restore(4)
	check(not work.try_start() and not work.is_working() and energy.current == 4 and gauge._shake != null, "기력 부족 시 작업 거절과 피드백")
	energy.restore(5)
	check(work.try_start(), "기력이 딱 맞을 때 경작")
	player.advance_rest(2.5, false)
	check(energy.current == 5, "작업 중에는 제자리에 있어도 회복하지 않음")
	work.advance(3.0)
	work.advance(3.0)
	check(energy.current == 0 and not game.grid.can_till(cell), "작업 완료 한 번만 차감")
	inv.select_slot(2)
	work.select_cell(cell)
	check(not work.try_start() and inv.quantity("spinach_seed") == 6, "기력 부족 시 파종과 소비 방지")
	inv.add_item("weed")
	inv.add_item("vine")
	check(not job.start("recipe_fertilizer", 1) and inv.quantity("weed") == 1, "기력 부족 시 제작 거절")
	check_ground_rest()
	energy.restore(12)
	check(job.start("recipe_fertilizer", 1), "비료 제작 시작")
	job.advance(1)
	job.cancel()
	check(energy.current == 12, "제작 취소 시 유지")
	check(job.start("recipe_fertilizer", 1), "비료 재시작")
	job.advance(2)
	check(energy.current == 10 and inv.quantity("fertilizer") == 1, "제작 기력 2 소모")
	check(gauge.get_node("%Face").texture == gauge.exhausted, "10 이하 지친 표정")
	game._process(1.5)
	player.is_moving = true
	game._process(3.0)
	player.is_moving = false
	game._process(1.0)
	check(energy.current == 10, "이동 중 회복하지 않고 서 있던 시간 초기화")
	game._process(1.0)
	check(energy.current == 11 and gauge.get_node("%Face").texture == gauge.tired, "멈춰 서서 2초에 1 회복하고 표정 갱신")
	for i in 60:
		energy.rest(1.0 / 60, energy.Rest.BENCH)
	check(energy.current == 15 and gauge.get_node("%Face").texture == gauge.tired, "60프레임 벤치에서 4 회복 후 피곤한 표정")
	energy.rest(100.0, energy.Rest.BED)
	check(energy.current == 100, "회복 상한")
	energy.restore(0)
	game.calendar.advance(game.calendar.DAY_SECONDS - game.calendar.played_seconds - 0.5)
	game._process(1.0)
	check(energy.current == 100 and gauge.get_node("%Face").texture == gauge._normal, "새날에 전량 회복")
	check(energy.weather.id == &"rain", "다음 날 기력 비용에 비 적용")
	var next: Vector2i = cell + Vector2i.RIGHT
	inv.select_slot(0)
	Fixture.stand_by(player, next)
	check(work.try_start(), "비 오는 날 맨손 경작")
	work.advance(3.0)
	check(energy.current == 94.5 and game.grid.is_watered(next), "경작 기력 5.5 소모와 빗물 자동 급수")
	check_weather(energy)
	check_rest_duration()
	check(not game.get_node("HUD/WorkStatus").visible, "왼쪽 상단 조작 문구 숨김")
	check(gauge.get_global_rect().end.y < game.active_request.get_parent().global_position.y, "의뢰는 프로필 아래에 배치")
	check_profile(energy, gauge)
	await Fixture.finish_scene(game)
	print("기력 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func check_rest_duration() -> void:
	var energy := preload("res://features/player/stamina.gd").new()
	var forecast := preload("res://config/weather/forecast.tres")
	energy.restore(97.5)
	energy.weather = forecast.by_id(&"rain")
	for frame in 120:
		energy.rest(1.0 / 60.0, energy.Rest.STANDING)
	check(energy.current == 98.5, "비 오는 날에도 120프레임 동안 서 있으면 소수점 보존 후 1 회복")
	energy.rest(30.0, energy.Rest.STANDING)
	check(energy.current == energy.MAXIMUM, "서서 회복할 때도 최대 기력 유지")
	for sample in [
		[energy.Rest.GROUND, &"clear", 3], [energy.Rest.BENCH, &"rain", 3],
		[energy.Rest.BENCH, &"clear", 4], [energy.Rest.FIRE, &"clear", 6],
		[energy.Rest.BED, &"clear", 8],
	]:
		energy.weather = forecast.by_id(sample[1])
		energy.restore(0)
		var rate: int = sample[2]
		var frames := ceili(60.0 * energy.MAXIMUM / rate)
		for frame in frames - 1:
			energy.rest(1.0 / 60.0, sample[0])
			if frame == 599:
				check(energy.current == 10 * rate, "초당 %d 회복 시 10초 누적량" % rate)
		check(energy.current == 99, "초당 %d 회복 시 마지막 프레임 직전" % rate)
		energy.rest(1.0 / 60.0, sample[0])
		check(energy.current == energy.MAXIMUM, "초당 %d 회복 시 완전 회복 시점" % rate)

func check_ground_rest() -> void:
	var hint = game.farm_hint
	var energy = player.stamina
	var origin := player.position
	var facing: Vector2i = player.facing
	game._process(0)
	check(hint.is_visible_in_tree() and hint.text.contains("R") and not hint.action_key.visible, "기력 소진 시 첫 농사 안내 대신 R 휴식 안내")
	game._process(1.99)
	check(energy.current == 0 and hint.visible, "첫 회복 전까지 기력 0과 휴식 안내 유지")
	game._process(0.01)
	check(energy.current == 1 and not energy.exhausted and not (hint.visible and hint.text == hint.EXHAUSTED), "서서 2초 후 탈진과 휴식 안내 해제")
	energy.restore(0)
	key(KEY_I)
	key(KEY_R)
	game._process(3.0)
	check(player.inventory_open and not player.is_seated and not hint.visible and energy.current == 0, "가방에서는 휴식 입력과 안내, 자동 회복 차단")
	key(KEY_ESCAPE)
	key(KEY_5)
	var rotation: int = player.placement.rotation_index
	key(KEY_R)
	game._process(3.0)
	check(not player.is_seated and rotation != player.placement.rotation_index and not hint.visible and energy.current == 0, "설치 중에는 자동 회복 없이 R로 회전")
	key(KEY_ESCAPE)
	game._process(0)
	check(hint.visible and hint.text == hint.EXHAUSTED, "설치를 취소하면 휴식 안내 복귀")
	key(KEY_1)
	game._process(1.5)
	key(KEY_R)
	game._process(0.33)
	check(player.on_ground and player.is_seated and not player.by_fire and player.position == origin, "모닥불 없이 R로 제자리 착석")
	check(not player.get_node("FireSeat").visible and not player.get_node("HeldItem").visible and player.get_node("Shadow").visible, "바닥 휴식 중 도구와 그루터기 없이 그림자 표시")
	check(energy.current == 0 and hint.visible and hint.text == hint.RESTING, "앉으면 일어나기 안내로 전환")
	game._process(1.0 / 3.0 - 0.33)
	check(energy.current == 1, "바닥에서 1/3초에 1 회복")
	key(KEY_R)
	game._process(2)
	check(not player.is_seated and player.position == origin and player.facing == facing and energy.current == 2, "R로 일어나 위치와 방향을 유지하고 서서 2초에 1 회복")
	check(not hint.visible or hint.text not in [hint.EXHAUSTED, hint.RESTING], "기력 회복 후 휴식 안내 종료")
	key(KEY_R)
	game._process(0.2)
	key(KEY_SPACE)
	check(not player.is_seated and not player.get_node("Tilling").is_working(), "Space로 일어날 때 작업 시작 방지")
	key(KEY_R)
	game._process(0.2)
	key(KEY_RIGHT)
	check(not player.is_seated and energy.current == 2, "이동으로 일어나고 이전 휴식의 미완료 시간은 누적하지 않음")
	player._clear_movement_input()

func check_profile(energy, gauge) -> void:
	var level: ProgressBar = gauge.get_node("%Level")
	var portrait: Panel = gauge.get_node("Frame/Portrait")
	var hint: Control = gauge.get_node("Hint")
	check(portrait.size == Vector2(34, 34) and portrait.get_global_rect().get_center().y == level.get_global_rect().get_center().y, "원형 초상화와 기력 막대 중심 정렬")
	check(level.size == Vector2(58, 8) and gauge.get_node("Frame/Bar").size.y == 18, "기력 막대와 배경 높이")
	check(gauge.get_node("%Face").size == gauge.get_node("%Face").texture.get_size(), "기존 초상화를 원본 배율로 표시")
	check(not level.show_percentage and not hint.visible, "평소 수치 숨김")
	hover(portrait.get_global_rect().get_center())
	check(not hint.visible, "얼굴 위에서는 수치 숨김")
	energy.restore(82.5)
	gauge._fill.custom_step(0.2)
	hover(level.get_global_rect().get_center())
	check(hint.visible and gauge.get_node("%Amount").text == "82 / 100", "기력 막대에서만 정수 수치 표시")
	hover(Vector2(300, 200))
	check(not hint.visible, "마우스를 떼면 글씨 숨김")
	var track: Panel = gauge.get_node("%Track")
	for amount in [100, 75, 50, 30, 10, 0, 100]:
		var start := level.value
		energy.restore(amount)
		gauge._fill.custom_step(0.05)
		check(minf(start, amount) < level.value and level.value < maxf(start, amount), "기력 %d까지 부드럽게 변화" % amount)
		check(level.self_modulate.is_equal_approx(gauge.fill_tint.sample(level.ratio)), "막대 길이와 색을 함께 보간")
		gauge._fill.custom_step(0.05)
		if amount < start:
			check(level.value > amount, "소모 시에는 기존 감속 연출 유지")
			gauge._fill.custom_step(0.08)
		else:
			check(level.value == amount, "회복량은 0.1초 안에 막대에 반영")
		check(level.value == amount and level.theme_type_variation == &"StaminaGauge", "기력 %d에서 공통 막대 유지" % amount)
		var tint := level.self_modulate
		match amount:
			100: check(tint == Color.WHITE and track.self_modulate == Color.WHITE, "전량 회복 시 채움과 테두리 원색 복귀")
			50: check(tint.r > tint.g and tint.g > 1.0, "절반에서 금빛 채움")
			30: check(tint.r > 1.0 and tint.g > 0.6 and tint.g < 1.0, "피곤한 표정에 주황색 채움")
			10: check(tint.r > 1.0 and tint.g < 0.5, "지친 표정에 빨간색 채움")
			0: check(track.self_modulate.r > track.self_modulate.g, "기력 0은 채움 없이 붉은 테두리 표시")

func check_weather(energy) -> void:
	var forecast := preload("res://config/weather/forecast.tres")
	var prices := {"clear": 3.0, "rain": 3.3, "thunderstorm": 3.75, "drought": 3.9, "typhoon": 4.5, "snow": 3.45}
	for id: String in prices:
		energy.weather = forecast.by_id(id)
		var cost: float = energy.work_cost("gather", null, 0)
		check(cost == prices[id], id + " 채집 비용")
		check(energy.work_cost("place_fence", null, 0) == 1, id + " 설치 비용 유지")
		energy.restore(50)
		energy.rest(2.0, energy.Rest.BENCH)
		check(energy.current == (58 if id == "clear" else 56), id + " 벤치 회복")
		energy.restore(50)
		energy.rest(2.0, energy.Rest.BED)
		check(energy.current == 66, id + " 침대 회복")
		energy.restore(cost * 10)
		for i in 10:
			check(energy.can_afford(cost), id + " 소수점 누적")
			energy.spend(cost)
		check(energy.current == 0 and not energy.can_afford(cost), id + " 정확한 소진")
