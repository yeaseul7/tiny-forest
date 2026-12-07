extends SceneTree

const Fixture := preload("res://tests/work_fixture.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func tap(key: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = key
		e.physical_keycode = key
		e.pressed = down
		root.push_input(e, true)

func click(button: Control) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = button.get_global_rect().get_center()
		e.button_index = MOUSE_BUTTON_LEFT
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		e.pressed = down
		root.push_input(e, true)

func capture_ui(file_name: String) -> void:
	if "--capture" in OS.get_cmdline_user_args():
		await process_frame
		RenderingServer.force_draw()
		check(root.get_texture().get_image().save_png("res://assets/previews/" + file_name) == OK, "연출 캡처 " + file_name)

func run() -> void:
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var pests = scene.get_node("HUD/PestGame")
	var card = pests.get_node("%Result")
	var leaves = pests.get_node("%Leaves")
	var swing = pests.get_node("%Swing")
	var catch_sound = pests.get_node("%CatchSound")
	for group in [[leaves, &"appear", 0.3, 0.5], [swing, &"swing", 0.1, 0.2], [catch_sound, &"catch", 0.5, 0.8]]:
		var sounds: AudioStreamRandomizer = group[0].cues[group[1]]
		var takes := []
		for i in sounds.streams_count:
			var take := sounds.get_stream(i)
			check(take != null and take.get_length() >= group[2] and take.get_length() <= group[3], "%s 변형 길이" % group[1])
			if take not in takes:
				takes.append(take)
		check(takes.size() == 4 and sounds.playback_mode == AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS, "%s 서로 다른 네 음원과 연속 중복 방지" % group[1])
	var escape_seconds: float = leaves.cues[&"escape"].get_length()
	var finale_seconds: float = card.get_node("%RankSound").cues[&"protected"].get_length()
	check(escape_seconds >= 0.3 and escape_seconds <= 0.4 and finale_seconds >= 0.8 and finale_seconds <= 1.2, "도주음과 작물 보호 선율 길이")
	var actor = scene.get_node("Farm/Player")
	var bag = scene.get_node("HUD/Inventory")
	var work = actor.get_node("Tilling")
	var grid = scene.grid
	var cell: Vector2i = grid.bed_rect.get_center()
	var next := cell + Vector2i.RIGHT
	var last := cell + Vector2i.DOWN
	grid.events.draw = func(): return 1
	pests.rng.seed = 23
	check(pests.beetle_texture == preload("res://assets/pests/leaf_beetle.png"), "기본 게임에 승인된 딱정벌레 PNG 연결")
	grid.till(cell)
	grid.plant(cell, "lettuce_seed")
	grid.advance_growth(60)
	pests._process(0)
	check(not pests.visible and pests.pending_cell == pests.NO_CELL, "마른 칸은 해충 추첨 대상에서 제외")
	grid.events.trigger_stages[cell] = 2
	grid.water(cell)
	grid.advance_growth(grid.current_growth_seconds(cell) * 0.5 - 1.0)
	pests._process(0)
	check(not pests.visible, "새싹 전에는 미니게임이 열리지 않는다")
	bag.set_inventory_open(true)
	grid.advance_growth(1)
	pests._process(0)
	tap(KEY_SPACE)
	check(not pests.visible and pests.pending_cell == cell, "가방에서 Space를 눌러도 해충이 밭에 대기")
	bag.set_inventory_open(false)
	work.select_cell(last)
	check(work.try_start(), "농사 작업 시작")
	pests._process(0)
	tap(KEY_SPACE)
	check(not pests.visible and work.is_working(), "농사 작업 도중에는 열리지 않는다")
	work.cancel()
	actor.shop_open = true
	pests._process(0)
	check(not pests.visible, "상점 이용 도중에는 열리지 않는다")
	actor.shop_open = false
	actor.position = grid.cell_center(cell + Vector2i.DOWN * 3) + Vector2.DOWN
	work.select_cell(cell)
	tap(KEY_SPACE)
	pests._process(0)
	check(not pests.visible, "감염 칸을 겨냥해도 3칸보다 한 픽셀 멀면 보류")
	Fixture.stand_by(actor, cell)
	work.clear_mouse_target()
	pests._process(2.0)
	check(not pests.visible and not actor.interaction_blocked and pests.pending_cell == cell, "감염 작물 바로 앞에서도 입력 전에는 필드 유지")
	actor.facing = Vector2i.UP
	tap(KEY_SPACE)
	check(not pests.visible and pests.pending_cell == cell, "같은 거리에서 다른 칸을 겨냥하면 시작하지 않는다")
	work.cancel()
	Fixture.stand_by(actor, cell, Vector2i.RIGHT)
	actor.position = grid.cell_center(cell + Vector2i.LEFT)
	work.clear_mouse_target()
	scene._process(0)
	check(work.field_action == &"pest" and scene.get_node("HUD/WorkStatus").text == "Space · 해충 잡기", "감염 작물을 겨냥하면 해충 잡기 안내")
	if "--field-capture" in OS.get_cmdline_user_args():
		await process_frame
		RenderingServer.force_draw()
		check(root.get_texture().get_image().save_png("res://assets/previews/pest_field.png") == OK, "잎 위 딱정벌레 실행 화면 저장")
	actor.position = grid.cell_center(cell + Vector2i.LEFT * 3)
	work.select_cell(cell)
	check(work.field_action == &"pest" and not pests.visible, "정확히 3칸에서도 해당 포기 선택만으로 시작하지 않는다")
	var mouse_click := InputEventMouseButton.new()
	mouse_click.button_index = MOUSE_BUTTON_LEFT
	mouse_click.pressed = true
	mouse_click.position = scene.get_node("Farm").get_global_transform_with_canvas() * grid.cell_center(cell)
	root.push_input(mouse_click, true)
	mouse_click.pressed = false
	root.push_input(mouse_click, true)
	check(not pests.visible and pests.pending_cell == cell, "감염 포기 좌클릭은 해충 잡기를 시작하지 않는다")
	work.select_cell(cell)
	var encounter_foot: Vector2 = actor.position
	tap(KEY_SPACE)
	check(pests.visible and pests.pending_cell == pests.NO_CELL and pests.active_cell == cell and not work.is_working(), "Space 한 번으로 해당 포기의 해충 잡기만 시작")
	check(pests.remaining == 10 and pests.get_node("%Gauge").value == 10 and pests.sites.all(func(site): return not site.bug.visible), "처음에는 시간이 가득 차고 벌레가 없다")
	if "--play" in OS.get_cmdline_user_args():
		return
	pests.set_process(false)
	check(pests.cue == pests.Cue.READY and pests.get_node("%FirstHint").is_visible_in_tree() and pests.get_node("%CueSound").playing, "첫 준비 안내와 효과음")
	click(pests.get_node("%Field"))
	check(not swing.playing and not leaves.playing, "준비 중 밭을 눌러도 헛손질 소리가 나지 않는다")
	await capture_ui("pest_ready.png")
	check(not scene.get_node("HUD/Controls").is_visible_in_tree() and not bag.is_visible_in_tree(), "라운드 중 농장 HUD 숨김")
	pests._process(0.99)
	check(pests.cue == pests.Cue.READY and pests.remaining == 10, "READY 1초 동안 타이머 정지")
	pests._process(0.01)
	pests._process(0.49)
	check(pests.cue == pests.Cue.START and pests.remaining == 10 and pests.sites.all(func(site): return site.escape_at == INF), "START 0.5초 동안 출현 예약과 시간 차감 없음")
	pests._process(0.01)
	check(pests.cue == pests.Cue.NONE and is_equal_approx(pests.remaining, 10), "연출 종료 직후 실제 플레이 10초")
	tap(KEY_I)
	tap(KEY_3)
	tap(KEY_SPACE)
	Input.action_press("move_right")
	actor._physics_process(0.2)
	Input.action_release("move_right")
	check(not bag.panel.visible and scene.inventory.selected_slot == 0 and not work.is_working() and actor.position == encounter_foot, "미니게임 중 이동·농사·가방·퀵슬롯 입력 차단")
	pests._process(pests.next_warning + 0.05)
	var warned = pests.sites.filter(func(site): return site.escape_at < INF)[0]
	check(warned.position != warned.home and not warned.bug.visible, "벌레가 나오기 전에 해당 잎만 흔들린다")
	var frozen_time: float = pests.remaining
	var frozen_position: Vector2 = warned.position
	var frozen_warning: float = pests.next_warning
	click(pests.get_node("%Dismiss"))
	check(pests.get_node("%Confirm").visible and pests.get_node("%Continue").has_focus(), "X 확인창은 계속하기를 기본 선택")
	pests._process(2.0)
	check(pests.remaining == frozen_time and warned.position == frozen_position and pests.next_warning == frozen_warning and not warned.bug.visible, "확인 중 시간·예고·출현 정지")
	await capture_ui("pest_pause.png")
	tap(KEY_ESCAPE)
	check(not pests.get_node("%Confirm").visible and pests.remaining == frozen_time, "확인창 Esc는 진행 복귀")
	var rng_before: int = pests.rng.state
	click(warned.bug)
	check(swing.playing and leaves.playing and leaves.stream == leaves.cues[&"escape"] and not catch_sound.playing, "예고 중 헛손질에는 스윙과 빗나감 소리")
	check(not swing.trigger(&"swing"), "같은 순간 연타한 스윙은 겹쳐 재생하지 않는다")
	check(pests.caught == 0 and pests.missed == 0 and pests.rng.state == rng_before, "헛손질은 점수와 출현 난수에 영향이 없다")
	var intervals := []
	var exposures := []
	var previous_warning: float = pests.next_warning
	var simultaneous := false
	var captured := false
	for tick in range(500):
		pests._process(minf(0.025, maxf(pests.remaining - 0.002, 0.0)))
		if pests.next_warning != previous_warning:
			intervals.append(pests.next_warning - previous_warning)
			previous_warning = pests.next_warning
		var visible_sites: Array = pests.sites.filter(func(site): return site.bug.visible)
		simultaneous = simultaneous or visible_sites.size() > 1
		# 첫 벌레는 잠시 기다려 두 번째와 동시 등장이 가능한지 확인한다.
		if visible_sites.size() == 1 and not simultaneous and visible_sites[0].escape_at - (10 - pests.remaining) > 0.07:
			continue
		for site in visible_sites:
			if pests.caught == 0:
				check(leaves.stream == leaves.cues[&"appear"], "벌레가 보일 때 등장음 전환")
				var before_pause: float = pests.remaining
				tap(KEY_ESCAPE)
				pests._process(1.5)
				pests._catch(site)
				check(not swing.playing and not leaves.playing and not catch_sound.playing, "중단 확인 중 효과음 정지")
				check(site.bug.visible and pests.caught == 0 and pests.remaining == before_pause, "확인창에서 노출 중인 벌레와 포획 상태 유지")
				tap(KEY_ENTER)
				check(not pests.get_node("%Confirm").visible and pests.visible, "기본 선택으로 Enter를 누르면 재개")
			if "--capture" in OS.get_cmdline_user_args() and not captured and pests.caught >= 2 and pests.get_node("%Effects").get_child_count() > 0:
				await process_frame
				RenderingServer.force_draw()
				check(root.get_texture().get_image().save_png("res://assets/previews/pest_game.png") == OK, "실제 타격·콤보·시간 게이지 캡처")
				captured = true
			var before: int = pests.caught
			exposures.append(site.escape_at - site.reveal_at)
			click(site.bug)
			pests._catch(site)
			check(pests.caught == before + 1 and not site.bug.visible, "클릭 즉시 포획하고 중복 타격은 무시")
			if before == 0:
				var hit = pests.get_node("%Effects").get_child(0)
				check(hit.get_node("Flecks").emitting and hit.get_node("Point").text == "+1" and hit.get_node("Beetle").texture != null and swing.playing and catch_sound.playing, "포획 입력과 득점 확정 시 스윙·목금음 시작")
				check(not leaves.playing, "벌레를 누른 입력은 빈 땅의 빗나감 소리를 재생하지 않는다")
			elif before == 4:
				var hit = pests.get_node("%Effects").get_child(-1)
				check(hit.get_node("Point").text == "COMBO 5!" and hit.get_node("Glint").visible and hit.get_node("Point").mouse_filter == Control.MOUSE_FILTER_IGNORE, "높은 콤보는 포획 지점에 단일 문구와 반짝임")
			# 실제 입력처럼 믹서가 각 타격음을 시작할 프레임을 제공한다.
			await create_timer(0.025).timeout
		if pests.remaining < 0.003:
			break
	check(simultaneous and exposures.max() - exposures.min() > 0.1, "동시 출현과 다양한 노출 시간")
	check(intervals.size() > 6 and intervals.front() > intervals.back(), "후반 등장 간격 단축")
	check(pests.caught > 3 and pests.max_combo == pests.caught and pests.missed == 0 and not pests.showing_result, "모두 잡아도 10초 직전까지 계속 진행")
	check(is_equal_approx(pests.get_node("%Gauge").value, pests.remaining), "게이지에 실제 남은 시간 반영")
	pests._process(pests.remaining)
	check(pests.cue == pests.Cue.TIME_UP and not pests.showing_result and pests.remaining == 0 and pests.get_node("%Dismiss").disabled, "10초 종료 후 타임업 연출")
	tap(KEY_ESCAPE)
	pests._process(0.64)
	check(not pests.get_node("%Confirm").visible and not card.visible, "타임업 중 중단·결과 조기 표시 방지")
	pests._process(0.01)
	check(card.get_node("%Rate").text == "0%" and not card.get_node("%Reward").visible, "점수 공개 전 빈 게이지로 시작")
	tap(KEY_SPACE)
	check(not card.get_node("%RankSound").playing, "건너뛰면 축하음 정리")
	check(card.entrance == null and pests.visible and not work.is_working(), "Space는 결과만 즉시 공개")
	check(pests.showing_result and card.get_node("%Rank").text == "PERFECT" and card.get_node("%Rate").text == "100%", "10초 종료 시 전부 잡으면 PERFECT")
	check(card.get_node("%MaxCombo").text == str(pests.max_combo) and card.get_node("%Reward").visible and card.get_node("%Prize").text == "+1", "최대 콤보와 PERFECT 보상 표시")
	pests._finish()
	pests._process(5)
	click(card.get_node("%Return"))
	pests._finish()
	check(pests.rules.reward_item == scene.inventory.catalog.fertilizer and pests.rules.reward_item.display_name == "소똥 비료" and pests.rules.reward_quantity == 1, "PERFECT 보상은 소똥 비료 1개")
	check(scene.inventory.quantity("fertilizer") == 1 and scene.inventory.bag_index("fertilizer") >= 0, "결과 재처리·닫기 후에도 비료를 가방에 한 번만 지급")
	check(not pests.visible and not actor.interaction_blocked and grid.planted_seed(cell) == "lettuce_seed" and scene.inventory.money == 0, "성공 후 밭 복귀와 재배·소지금 보존")
	grid.till(next)
	grid.plant(next, "spinach_seed")
	grid.events.trigger_stages[next] = 2
	grid.water(next)
	grid.advance_growth(35)
	pests._process(0)
	check(not pests.visible and pests.pending_cell == pests.NO_CELL, "재발생 대기 중 다른 작물은 추첨하지 않는다")
	pests._process(pests.cooldown_seconds)
	check(grid.harvest(cell) and grid.water(cell), "보호한 상추의 첫 수확과 재급수")
	grid.advance_growth(35)
	check(grid.harvest(cell) and grid.plant(cell, "lettuce_seed"), "두 번째 수확 뒤 새 포기 파종")
	grid.water(cell)
	grid.advance_growth(60)
	Fixture.stand_by(actor, cell)
	tap(KEY_SPACE)
	check(pests.visible, "재파종한 작물에서 새 이벤트 발생")
	check(not pests.get_node("%FirstHint").visible, "재도전에는 최초 안내 생략")
	grid.fertilize(cell)
	check(pests.caught == 0 and pests.missed == 0 and pests.max_combo == 0, "새 라운드에서 모든 집계 초기화")
	while pests.visible and pests.caught < 2 and not pests.showing_result:
		pests._process(0.04)
		for site in pests.sites:
			if site.bug.visible:
				click(site.bug)
	check(pests.combo == 2 and pests.get_node("%Effects").get_child(-1).get_node("Point").text == "COMBO 2!", "연속 포획 시 현장 콤보 표시")
	while pests.visible and pests.missed == 0 and not pests.showing_result:
		pests._process(0.04)
	check(pests.combo == 0 and pests.max_combo == 2, "도망간 벌레는 놓침으로 집계하고 콤보 초기화")
	check(leaves.playing and leaves.stream == leaves.cues[&"escape"], "도주 확정 시 하강음 재생")
	pests._process(pests.remaining - 2.9)
	check(pests.get_node("%Clock").text == "3" and pests.get_node("%CueSound").playing and pests.get_node("%Clock").get_theme_color("font_color") == pests.CLOCK_URGENT, "마지막 3초 경고색과 나무 소리")
	pests._process(pests.remaining)
	pests._process(pests.CUE_SECONDS[pests.Cue.TIME_UP])
	check(pests.showing_result and card.get_node("%Rank").text == "FAIL" and card.get_node("%Score").text == "2/%d" % (2 + pests.missed) and not card.get_node("%Reward").visible, "시간 초과 실패 통계와 보상 숨김")
	check(grid.planted_crop(cell) == null and not grid.harvest(cell) and scene.inventory.quantity("lettuce") == 0, "상한 작물은 사라지고 수확물을 얻지 못한다")
	check(grid.can_plant(cell) and grid.is_watered(cell) and grid.is_fertilized(cell), "피해 칸의 경작·물·비료 보존")
	check(grid.planted_seed(next) == "spinach_seed" and grid.can_harvest(next) and grid.is_watered(next), "옆 칸의 작물과 토양 상태 보존")
	tap(KEY_ESCAPE)
	check(not actor.interaction_blocked, "실패 결과를 닫으면 농사 입력 복구")
	pests._process(pests.cooldown_seconds)
	check(grid.plant(cell, "lettuce_seed") and grid.growth_stage(cell) == 0, "피해 칸에 다시 심으면 파종 단계부터 시작")
	grid.advance_growth(60)
	Fixture.stand_by(actor, cell)
	tap(KEY_SPACE)
	click(pests.get_node("%Dismiss"))
	click(pests.get_node("%Quit"))
	check(not pests.visible and not actor.interaction_blocked and grid.can_plant(cell), "진행 중 포기 버튼을 누르면 작물 손실")
	pests._process(pests.cooldown_seconds)
	grid.plant(cell, "lettuce_seed")
	grid.advance_growth(60)
	Fixture.stand_by(actor, cell)
	tap(KEY_SPACE)
	grid.advance_growth(60)
	check(not grid.can_harvest(cell) and pests.visible, "퇴치 진행 중에도 성장 정지")
	tap(KEY_ESCAPE)
	check(pests.get_node("%Confirm").visible, "Esc도 중단 확인을 거친다")
	click(pests.get_node("%Continue"))
	check(not pests.get_node("%Confirm").visible and pests.visible, "계속하기 버튼으로 같은 라운드 재개")
	tap(KEY_ESCAPE)
	click(pests.get_node("%Quit"))
	check(not pests.visible and grid.can_plant(cell), "진행 중 Esc로 포기하면 감염된 작물 손실")
	pests._process(pests.cooldown_seconds)
	grid.till(last)
	grid.plant(last, "pea_seed")
	grid.events.trigger_stages[last] = 2
	grid.water(last)
	bag.set_inventory_open(true)
	grid.advance_growth(60)
	check(pests.pending_cell == last, "완두콩도 성장률에 맞춰 출현")
	grid.advance_growth(60)
	bag.set_inventory_open(false)
	pests._process(0)
	check(pests.pending_cell == last and not pests.visible and not grid.can_harvest(last), "대기 시간과 관계없이 감염 포기는 성장 정지")
	Fixture.stand_by(actor, last)
	tap(KEY_SPACE)
	pests.caught = 2
	pests.missed = 1
	pests._finish()
	pests._close()
	grid.advance_growth(60)
	check(grid.harvest(last) and grid.harvest_count(last) == 1, "완두콩 두 번째 회차로 진입")
	grid.water(last)
	grid.events.draw = func(): return 100
	grid.advance_growth(grid.current_growth_seconds(last) * 0.5)
	pests._process(0)
	check(not pests.visible, "확률이 0이면 발생하지 않는다")
	var inv = scene.inventory
	# 잡은 수, 출현 수, 등급, 표정 프레임, 기록된 최대 연속 포획 수
	var cases := [[0, 0, "FAIL", 3, 0], [3, 14, "FAIL", 3, 1], [49, 100, "FAIL", 3, 3],
		[10, 14, "GOOD", 2, 3], [5, 10, "GOOD", 2, 2], [79, 100, "GOOD", 2, 8],
		[8, 10, "GREAT", 1, 6], [99, 100, "GREAT", 1, 50], [14, 14, "PERFECT", 0, 14]]
	var saved_grades := []
	for sample in cases:
		if grid.can_plant(cell):
			grid.plant(cell, "lettuce_seed")
		pests._open(cell)
		pests.caught = sample[0]
		pests.missed = sample[1] - sample[0]
		pests.max_combo = sample[4]
		var stock: int = inv.quantity("fertilizer")
		pests._finish()
		pests._finish()
		var rank: String = sample[2]
		check(card.get_node("%Rank").text == rank and card.get_node("%Portrait").frame == sample[3], "%s/%s 등급과 농부 표정" % [sample[0], sample[1]])
		check((grid.planted_crop(cell) != null) == (rank != "FAIL"), "%s 농작물 보호 판정" % rank)
		check(inv.quantity("fertilizer") == stock + int(rank == "PERFECT"), "%s 종료 호출 중복 보상 방지" % rank)
		check(card.get_node("%Pass").text == "통과 기준 50%" and card.get_node("%Mark").anchor_left == 0.5, "결과 게이지 통과선")
		check(card.get_node("%Score").text == "%d/%d" % [sample[0], sample[1]] and card.get_node("%MaxCombo").text == str(sample[4]), "포획 수와 콤보 독립 표시")
		check(card.get_node("%FirstStar").visible == (sample[4] >= 5) and card.get_node("%SecondStar").visible == (sample[4] >= 10), "연속 포획 수에 따른 장식")
		if rank not in saved_grades and sample[1] > 0:
			await verify_intro(card, rank)
			var bug_rect: Rect2 = card.get_node("Catch/Bug").get_rect()
			var score_rect: Rect2 = card.get_node("%Score").get_rect()
			check(bug_rect.size == Vector2(20, 16) and is_equal_approx(bug_rect.get_center().y, score_rect.get_center().y), "결과 벌레 아이콘 크기와 포획 수 세로 정렬")
			var pass_label: Rect2 = card.get_node("%Pass").get_global_rect()
			check(is_equal_approx(pass_label.get_center().x, card.get_node("%Mark").get_global_rect().get_center().x) and pass_label.end.y < card.get_node("%ComboStamp").get_global_rect().position.y, "통과선 중앙 정렬과 콤보 독립 행")
			check(card.get_node("%ComboStamp").scale == Vector2.ONE, "콤보 등장 연출이 픽셀 원래 크기로 복귀")
			if "--capture" in OS.get_cmdline_user_args():
				await process_frame
				RenderingServer.force_draw()
				var path := "res://assets/previews/pest_result.png" if rank == "PERFECT" else "/tmp/tiny-forest-pest-%s.png" % rank
				check(root.get_texture().get_image().save_png(path) == OK, "%s 결과 캡처" % rank)
			saved_grades.append(rank)
		else:
			click(card.get_node("%Return"))
			check(pests.showing_result and card.visible and card.entrance == null, "첫 클릭은 결과만 공개하고 복귀 입력을 소비")
		tap(KEY_ESCAPE)
	# 설정 변경과 스택 포화가 실제 지급 경로에서도 반영되는지 확인한다.
	pests.rules = pests.rules.duplicate()
	pests.rules.good_percent = 60
	pests.rules.reward_quantity = 2
	check(pests.rules.grade(59, 100) == "FAIL" and pests.rules.grade(60, 100) == "GOOD", "설정 데이터로 보호 기준 변경")
	inv.add_item("fertilizer", 99 - inv.quantity("fertilizer"))
	inv.add_item("wood", inv.available("wood"))
	pests._open(cell)
	pests.caught = 3
	pests._finish()
	pests._finish()
	check(is_equal_approx(card.get_node("%Mark").anchor_left, 0.6), "설정 변경을 게이지 통과선에 반영")
	check(inv.quantity("fertilizer") == 100 and card.get_node("%PendingPrize").text == "1개 수령 대기", "빈칸 없이 기존 스택에 못 들어간 보상만 대기")
	tap(KEY_ESCAPE)
	inv.consume("fertilizer", 2)
	check(inv.quantity("fertilizer") == 99, "대기 보상은 공간이 생기면 한 번만 지급")
	inv.consume("fertilizer")
	check(inv.quantity("fertilizer") == 98, "이후 소비에 대기 보상이 다시 지급되지 않는다")
	scene.free()
	# 한 프레임에 여러 번 재생한 효과음을 오디오 믹서가 정리할 때까지 기다린다.
	await create_timer(0.2).timeout
	print("해충 미니게임 검증 %d개, 실패 %d개" % [checks, failures])
	quit(1 if failures else 0)


func verify_intro(card: Control, rank: String) -> void:
	var timeline: Tween = card.entrance
	timeline.pause()
	var portrait: Sprite2D = card.get_node("%Portrait")
	var bubble: Control = card.get_node("%Bubble")
	var meter: ProgressBar = card.get_node("%Meter")
	var result_sound = card.get_node("%RankSound")
	var key := &"escape" if rank == "FAIL" else &"protected"
	check(result_sound.playing and result_sound.stream == result_sound.cues[key], "%s 판정 즉시 결과음 재생" % rank)
	check(not portrait.visible and meter.value == 0 and not card.get_node("%ComboStamp").visible, "%s 카드 먼저 표시" % rank)
	timeline.custom_step(0.22)
	await process_frame
	check(portrait.visible and bubble.is_visible_in_tree(), "%s 표정·등급·말풍선" % rank)
	check(card.get_node("%ResultHint").is_visible_in_tree(), "연출 중에만 건너뛰기 조작 표시")
	check(portrait.position.x + 36 * portrait.scale.x < bubble.position.x + card.get_node("%Dialogue").position.x, "%s 말풍선 꼬리와 농부 사이 간격" % rank)
	check(card.get_node("%GlintLeft").visible == (rank in ["GREAT", "PERFECT"]), "등급별 반짝임 강도")
	if rank == "PERFECT":
		check(card.get_node("%Rank").scale.x > 1.05, "PERFECT 등급 글자가 튀어 오른다")
	timeline.custom_step(0.08)
	timeline.custom_step(0.34)
	check(meter.value > 0 and meter.value < card.percent and is_equal_approx(card.get_node("%Rate").text.to_float(), floorf(meter.value * 10) / 10.0), "%s 게이지와 수치 동시 증가" % rank)
	timeline.custom_step(0.26)
	check(is_equal_approx(meter.value, card.percent) and card.get_node("%ComboStamp").visible and card.get_node("%ComboStamp").scale.x > 1 and not card.get_node("%Reward").visible, "%s 게이지 완료 후 콤보 공개" % rank)
	timeline.custom_step(0.16)
	check(card.get_node("%Reward").visible == (rank == "PERFECT") and card.get_node("%RewardSound").playing == (rank == "PERFECT"), "보상 있는 등급에서만 보상음·아이콘 공개")
	if rank == "PERFECT":
		check(card.get_node("%Icon").position.y < 0 and card.get_node("%PrizeGlint").visible, "비료 아이콘 도약·반짝임")
	timeline.custom_step(0.3)
	check(card.entrance == null and card.get_node("%Icon").position.y == 0 and not card.get_node("%PrizeGlint").visible, "%s 1.36초 이내 연출 종료" % rank)
	check(not card.get_node("%ResultHint").visible, "결과가 나오면 건너뛰기 조작 숨김")
