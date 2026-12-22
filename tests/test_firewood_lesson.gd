extends "res://tests/test_first_greeting.gd"

const Visits := preload("res://features/greeting/woody_visits.gd")
var capture := false

func run() -> void:
	root.size = Vector2i(704, 448)
	capture = "--capture" in OS.get_cmdline_user_args()
	path = OS.get_temp_dir().path_join("woody-visits-%d.save" % OS.get_process_id())
	var game = await open_farm()
	game.set_process(false)
	Fixture.finish_first_greeting(game)
	game._process(0.0)
	var intro = game.get_node("FirstGreeting")
	var visits = intro.visits
	var inv = game.inventory
	var grid = game.grid
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	check(inv.progression.learned.has("recipe_axe") and not inv.progression.learned.has(Visits.BLOCK), "기본 손도끼만 습득")
	check(not game.active_request.get_node("Content/Woody").visible, "기술 의뢰 없음")
	game._open_woody_conversation()
	check(intro._visit_lines[0] in intro.WOODY_DAILY_LINES, "첫 벌목 전에는 일상 대화")
	key(KEY_SPACE)
	inv.add_item("twig", 2)
	inv.add_item("pebble", 2)
	check(inv.craft("recipe_axe",1), "자유 제작")
	inv.assign_slot(0, "axe")
	inv.select_slot(0)
	for cell: Vector2i in grid.tree_feet.keys():
		if grid.tree_at(cell).id != "young_tree": continue
		player.position = grid.tree_feet[cell] + Vector2.LEFT * grid.tile_size * 0.8
		player.facing = Vector2i.RIGHT
		work.select_cell(cell)
		if not work.try_start(): continue
		work.advance(5.0)
		if inv.quantity("wood") >= 5: break
	check(inv.quantity("wood") >= 5 and inv.progression.level("logging") == 1, "첫 벌목과 목재 획득만으로 승급하지 않음")
	player.position = grid.cell_center(grid.cabin_lot.position + Vector2i(1, 3))
	player.get_node("Tilling").clear_mouse_target()
	inv.select_slot(9)
	visits.tick(1, true, false)
	check(not visits.active() and visits.remaining > 0, "텐트 직후 방문 보류")
	check(game._save_game(), "작업장 분기 저장")
	var copy := path + ".visit"
	DirAccess.copy_absolute(path, copy)
	var initial_affinity: int = game.affinity.score("woody")
	game._open_woody_conversation()
	for text in Visits.BLOCK_LINES:
		check(intro._visit_lines[0] == text, "작업장 " + text)
		if text == Visits.BLOCK_LINES[3]:
			check(intro.get_node("RecipePopup").is_visible_in_tree() and not intro.get_node("Dialogue").visible, "작업장에서도 제작법 팝업만 표시")
			key(KEY_ENTER)
			continue
		if text == Visits.BLOCK_LINES[-1]:
			check(visits.pending_reply == "block_reply" and inv.progression.learned.has(Visits.BLOCK), "답변 전에 제작법 지급")
			visits.remaining = 450.0
			check(game._save_game(), "이전 버전의 반나절 대기와 진행 중인 답변 저장")
			game = await open_farm()
			game.set_process(false)
			intro = game.get_node("FirstGreeting")
			inv = game.inventory
			visits = intro.visits
			check(visits.remaining == 30.0, "이전 모닥불 방문 대기는 최대 30초로 보정")
			check(visits.pending_reply == "block_reply" and inv.progression.learned.has(Visits.BLOCK) and not game.affinity.answered("block_reply"), "전수 직후 재접속하면 제작법과 남은 질문 복원")
			game._open_woody_conversation()
			check(intro.get_node("%OfferReplies").is_visible_in_tree(), "제작법을 다시 주지 않고 답변부터 재개")
			intro.get_node("%CautiousOffer").pressed.emit()
			check(game.affinity.score("woody") == initial_affinity + 1 and intro._visit_lines[0] == "응. 손 조심하고.", "작업장에서 감사 인사 +1")
		key(KEY_SPACE)
	check(inv.progression.learned.has(Visits.BLOCK) and inv.money == 0 and not intro.visible, "방문 전 작업장에서 무료 습득")
	game = await open_farm()
	game.set_process(false)
	visits = game.get_node("FirstGreeting").visits
	check(visits.pending_reply.is_empty() and game.affinity.score("woody") == initial_affinity + 1 and game.affinity.answer_for("block_reply") == "thanks", "답변 직후 재접속 시 추가 질문과 중복 점수 없음")
	check(visits.remaining == 30.0, "목공소 전수 대화 종료 후 30초 대기")
	game.calendar.played_seconds = (16 - game.calendar.START_HOUR) * game.calendar.HOUR_SECONDS
	game._process(30.0)
	check(not visits.active(), "16시 이후에도 직접 쪼갠 장작이 없으면 방문 보류")
	game.inventory.progression.record_action("split", "wood")
	check(game.inventory.progression.xp.logging == 9 and not game.get_node("HUD/Inventory/RecipePopup").visible, "첫 장작 실습 후 승급 없이 모닥불 방문 가능")
	var four_pm: float = (16 - game.calendar.START_HOUR) * game.calendar.HOUR_SECONDS
	game.calendar.played_seconds = game.calendar.DAY_SECONDS
	game._process(0.0)
	check(not visits.active(), "22시가 지나 다음 날 아침이 되면 방문 보류")
	game.calendar.played_seconds += four_pm - game.calendar.HOUR_SECONDS / 60.0
	game._process(0.0)
	check(not visits.active(), "다음 날 15:59에는 모닥불 방문 보류")
	game.calendar.played_seconds += game.calendar.HOUR_SECONDS / 60.0
	game._process(0.0)
	check(visits.active() and visits._lines == Visits.FIRE_LINES, "장작을 미리 쪼개면 다음 날 16:00부터 모닥불 방문")
	unload_current_scene()
	await process_frame
	clean_files()
	path = copy
	game = await open_farm()
	game.set_process(false)
	intro = game.get_node("FirstGreeting")
	visits = intro.visits
	inv = game.inventory
	grid = game.grid
	player = game.get_node("Farm/Player")
	work = player.get_node("Tilling")
	check(visits.remaining > 30.0 and not inv.progression.learned.has(Visits.BLOCK), "텐트 설치 후 첫 방문 대기 시간은 단축하지 않음")
	visits.tick(900, false, false)
	check(not visits.active(), "다른 행동 중 방문 대기")
	game._process(30.0)
	await visit(game, Visits.BLOCK_LINES, "logs")
	check(inv.progression.learned.has(Visits.BLOCK) and inv.progression.learned.has(Visits.FIRE), "받침대 전수 후에도 기본 모닥불 제작법 유지")
	check(visits.remaining == 30.0, "받침대 전수와 퇴장 중에는 재방문 간격을 차감하지 않음")
	check(inv.craft(Visits.BLOCK, 1), "받침대 제작")
	inv.assign_slot(1, "chopping_block")
	inv.select_slot(1)
	var standing: Vector2i = grid.bed_rect.end + Vector2i(1,3)
	var target := standing + Vector2i.RIGHT
	player.position = grid.cell_center(standing)
	grid.forage.erase(target)
	check(grid.place_block(target, standing, inv), "받침대 설치")
	inv.select_slot(0)
	work.select_cell(target)
	check(work.try_start(), "손도끼로 쪼개기 시작")
	work.advance(1.0)
	work.cancel()
	var popup = game.get_node("HUD/Inventory/RecipePopup")
	check(not popup.visible, "장작 패기를 취소하면 승급 제작법을 표시하지 않음")
	check(inv.progression.level("logging") == 1 and not inv.progression.learned.has("recipe_felling_axe"), "취소 시 승급 없음")
	game.calendar.played_seconds = four_pm + game.calendar.HOUR_SECONDS
	check(game._save_game(), "17시 첫 장작 쪼개기 전 저장")
	var late_split := path + ".late"
	check(DirAccess.copy_absolute(path, late_split) == OK, "17시 작업 분기 복사")
	work.select_cell(target)
	work.try_start()
	work.advance(2.0)
	check(inv.quantity("split_firewood") == 4 and inv.progression.xp.logging == 9 and not popup.visible, "장작 네 개를 받아도 쪼개기 한 번에 1점")
	inv.progression.record_action("chop", "young_tree", "axe")
	check(inv.progression.level("logging") == 2 and inv.progression.learned.has("recipe_felling_axe"), "세 번째 벌목으로 승급과 도끼 제작법 습득")
	check(popup.is_visible_in_tree() and popup.get_node("%RecipeReward/Well/Product").texture == inv.catalog.felling_axe.icon, "승급한 순간에 벌목용 도끼 완성품 표시")
	var slot: int = inv.selected_slot
	key(KEY_TAB)
	key(KEY_3)
	click(Vector2(5, 5))
	check(player.interaction_blocked and popup.visible and not game.get_node("HUD/Inventory").panel.visible and inv.selected_slot == slot, "승급 팝업에서 가방·장비 변경과 바깥 클릭 차단")
	await shot(game, "level-recipe")
	key(KEY_SPACE)
	check(not popup.visible and not player.interaction_blocked and not work.is_working() and inv.quantity("split_firewood") == 4, "승급 확인 후 추가 작업 없이 필드 복귀")
	player.position = grid.cell_center(grid.cabin_lot.position + Vector2i(1, 3))
	game.calendar.played_seconds = four_pm
	inv.select_slot(9)
	work.clear_mouse_target()
	game._process(20.0)
	check(game._save_game(), "모닥불 방문까지 10초 남은 상태 저장")
	await Fixture.finish_scene(game)
	path = late_split
	await check_late_split(target)
	clean_files()
	path = copy
	game = await open_farm()
	game.set_process(false)
	visits = game.get_node("FirstGreeting").visits
	inv = game.inventory
	check(visits.remaining == 10.0 and game._visit_gap_remaining == 10.0 and inv.progression.learned.has(Visits.BLOCK), "주민 공통 간격과 우디 대기 각 10초 및 받침대 제작법 복원")
	inv.progression.record_action("split", "wood")
	game._process(9.0)
	check(not visits.active() and visits.remaining == 1.0, "추가로 장작을 쪼개도 퇴장 후 29초까지 방문 보류")
	game._process(1.0)
	check(visits.active(), "퇴장 후 30초에 방문 시작")
	await visit(game, Visits.FIRE_LINES, "warm")
	check(inv.progression.learned.has(Visits.FIRE) and inv.money == 0, "모닥불 대화 후 기본 제작법과 자금 유지")
	await campfire_practice(game)
	unload_current_scene()
	# 장면이 해제된 뒤 오디오 서버가 반복 재생하던 모닥불 소리를 정리할 시간을 준다.
	await create_timer(0.15).timeout
	clean_files()
	print("우디 방문과 모닥불 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func check_late_split(target: Vector2i) -> void:
	var game = await open_farm()
	game.set_process(false)
	var visits = game.get_node("FirstGreeting").visits
	var work = game.get_node("Farm/Player/Tilling")
	game._process(30.0)
	check(not visits.active() and visits.remaining == 0.0, "17시에도 취소한 장작 쪼개기는 인정하지 않음")
	work.select_cell(target)
	check(work.try_start(), "17시 이후 첫 장작 쪼개기")
	game._process(0.0)
	check(not visits.active(), "작업 중에는 우디 방문 보류")
	work.advance(2.0)
	game.inventory.progression.record_action("chop", "young_tree", "axe")
	game._process(0.0)
	check(not visits.active() and game.get_node("HUD/Inventory/RecipePopup").visible, "승급 팝업 중에는 방문 보류")
	key(KEY_SPACE)
	game._process(0.0)
	check(visits.active() and game.inventory.quantity("split_firewood") == 4, "조작 복귀 즉시 장작 소비 없이 방문")
	await Fixture.finish_scene(game)

func clean_files() -> void:
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)

func visit(game: Node, lines: Array, tag: String) -> void:
	var intro = game.get_node("FirstGreeting")
	var visits = intro.visits
	check(visits.active(), tag + " 방문 시작")
	if not visits.active(): return
	for i in 20:
		if visits.step != visits.Step.ARRIVE: break
		game._process(0.1)
	for text in lines:
		if intro._visit_lines.is_empty():
			check(false, tag + " 대화 누락")
			return
		check(intro._visit_lines[0] == text and intro.get_node("%OfferReplies").visible == (text == lines[-1]), text)
		if text == lines[-1]:
			var before: int = game.affinity.score("woody")
			if tag == "logs":
				key(KEY_ENTER)
				check(game.affinity.score("woody") == before + 2 and game.affinity.answer_for("block_reply") == "praise", "받침대 칭찬 +2")
			else:
				intro.get_node("%DeclineOffer").pressed.emit()
				check(game.affinity.score("woody") == before - 1 and game.affinity.answer_for("fire_reply") == "alone", "불멍 거절 -1")
			check(visits.pending_reply.is_empty() and not intro.get_node("%OfferReplies").visible, "선택 후 우디의 반응만 표시")
		if text == lines[0]: await shot(game, tag)
		if text == Visits.BLOCK_LINES[3]:
			var reward = intro.get_node("RecipePopup/%RecipeReward")
			var recipe = game.inventory.progression.recipes[Visits.BLOCK]
			var frame: Control = intro.get_node("RecipePopup/Frame")
			check(reward.is_visible_in_tree() and frame.get_node("Station").visible and not intro.get_node("Dialogue").visible, "대화창을 숨기고 제작법 팝업만 표시")
			check(frame.get_global_rect().get_center().distance_to(root.get_visible_rect().get_center()) <= 1.0, "제작법 팝업 화면 중앙 정렬")
			click(Vector2(4, 4))
			key(KEY_SPACE, true)
			check(frame.is_visible_in_tree() and intro._visit_lines[0] == text, "바깥 클릭과 키 반복으로 제작법을 넘기지 않음")
			check(reward.get_node("Well/Product").texture == recipe.product.icon and reward.get_node("Info/Title").text == "%s 제작법" % recipe.product.display_name, "우디 전수 완성품과 제작법 이름")
			for item in recipe.materials:
				check(reward.get_node("Info/Materials/Items/" + item + "/Count").text == "×%d" % recipe.materials[item], "실제 제작 재료 수량 " + item)
			await shot(game, tag + "-gift")
			if tag == "logs":
				click(intro.get_node("RecipePopup/%RecipeConfirm").get_global_rect().get_center())
				continue
		else:
			check(not intro.get_node("RecipePopup").visible and intro.get_node("Dialogue/Speech").is_visible_in_tree(), "전수 전후에는 우디의 대사 표시")
		key(KEY_SPACE)
	for i in 20:
		if not visits.active(): break
		game._process(0.1)
	check(not visits.active() and not game.get_node("Farm/Player").interaction_blocked, tag + " 보고 없이 종료")

func campfire_practice(game: Node) -> void:
	var intro = game.get_node("FirstGreeting")
	var inv = game.inventory
	var grid = game.grid
	var player = game.get_node("Farm/Player")
	var visits = intro.visits
	inv.add_item("pebble", 5)
	inv.add_item("twig", 3)
	var job = preload("res://features/crafting/craft_job.gd").new()
	job.inventory = inv
	check(job.start(Visits.FIRE, 1), "모닥불 제작 시작")
	job.advance(2.99)
	check(inv.quantity("campfire") == 0 and inv.quantity("split_firewood") == 4, "완료 전 미소모")
	job.advance(0.01)
	check(inv.quantity("campfire") == 1 and inv.quantity("split_firewood") == 2, "3초 제작 완료")
	var target: Vector2i = grid.cabin_lot.position + Vector2i(2, 3)
	var standing := target + Vector2i.LEFT
	grid.forage.erase(target)
	player.position = grid.cell_center(standing)
	player.facing = Vector2i.RIGHT
	player.get_node("Tilling").clear_mouse_target()
	player.refresh_visual()
	inv.assign_slot(1, "campfire")
	inv.select_slot(1)
	key(KEY_SPACE)
	check(grid.campfires.has(target), "텐트 앞 Space 설치")
	if not grid.campfires.has(target):
		print("설치 실패 ", target, " ", player.occupied_cell(), " ", player.placement.target_cell())
		return
	inv.select_slot(9)
	key(KEY_F)
	check(not player.is_seated, "꺼진 모닥불에서는 휴식 불가")
	await shot(game, "camp-cold")
	player.get_node("Tilling").clear_mouse_target()
	player.get_node("Tilling").update_target()
	key(KEY_SPACE)
	check(grid.campfires[target] == 300.0 and inv.quantity("split_firewood") == 1, "첫 점화")
	await shot(game, "camp-lit")
	game.calendar.played_seconds = 680.0
	game._process(0.0)
	await shot(game, "camp-evening")
	var world = game.get_node("Farm/Chests")
	world._process(0.0)
	var fire = world.fire_sprites[target]
	check(fire.light.visible and fire.animation == &"burn" and fire.sprite_frames.get_frame_count(&"burn") == 6, "저녁 조명과 불꽃 6프레임")
	check(fire.crackle.playing, "가까운 모닥불 소리")
	check(not grid.structure_move_error("campfire", target, target + Vector2i.RIGHT, standing, 0, inv).is_empty(), "연소 중 이동 금지")
	check(not grid.remove_structure("campfire", target, inv, true), "연소 중 회수 금지")
	visits.tick(60, true, false)
	visits.tick(900, true, true)
	check(not visits.active() and not player.interaction_blocked, "점화 후 저녁에도 자유 플레이 유지")
	player.stamina.restore(45)
	player.position = grid.cell_center(standing + Vector2i.LEFT)
	key(KEY_F)
	check(not player.is_seated, "두 칸 밖에서는 휴식 불가")
	player.position = grid.cell_center(standing)
	key(KEY_F)
	check(player.by_fire and player.get_node("Visual").animation == &"sit_fire" and player.get_node("FireSeat").visible and player.standing_position == player.position, "옆 칸에서 F로 제자리 착석")
	game._process(0.15)
	check(player.stamina.current == 45, "모닥불 회복량은 한 점이 될 때까지 누적")
	game._process(0.85)
	check(player.stamina.current == 51 and is_equal_approx(grid.campfires[target], 299.0), "모닥불 첫 1초에 체력 6 회복, 연료 1초 소모")
	game._process(1.0)
	check(player.stamina.current == 57 and is_equal_approx(grid.campfires[target], 298.0), "모닥불 2초에 체력 12 회복")
	await shot(game, "camp-rest")
	key(KEY_SPACE)
	check(not player.is_seated and player.stamina.current == 57 and grid.campfires[target] > 0, "Space로 일어나면 회복 종료, 불 유지")
	key(KEY_F)
	movement_key(KEY_LEFT, true)
	movement_key(KEY_LEFT, false)
	check(not player.by_fire, "이동 입력으로 휴식 종료")
	player._clear_movement_input()
	player.facing = Vector2i.RIGHT
	player.get_node("Tilling").clear_mouse_target()
	inv.assign_slot(5, "split_firewood")
	inv.select_slot(5)
	key(KEY_SPACE)
	check(grid.campfires[target] == 598.0 and inv.quantity("split_firewood") == 0, "장작 추가")
	grid.advance_campfires(343.0)
	check(game._save_game(), "불이 켜진 채 저장")
	game = await open_farm()
	game.set_process(false)
	grid = game.grid
	inv = game.inventory
	intro = game.get_node("FirstGreeting")
	check(grid.campfires.has(target) and absf(grid.campfires[target]-255.0) < 1.0, "남은 연료 복원")
	if not grid.campfires.has(target): return
	intro.visits.tick(900, true, true)
	check(inv.progression.learned.has(Visits.FIRE) and not intro.visits.active() and not game.active_request.has_node("Content/Repair"), "재접속 후 모닥불 제작법 유지와 중복 방문 방지")
	grid.advance_campfires(grid.campfires[target]-0.1)
	check(grid.campfires[target] > 0, "시간 만료 직전 유지")
	player = game.get_node("Farm/Player")
	player.stamina.restore(50)
	key(KEY_F)
	check(player.by_fire, "재접속 후 불 옆에서 다시 앉기")
	game._process(1.1)
	check(grid.campfires[target] == 0 and not player.is_seated and player.stamina.current == 50, "자동 소화 후 남은 프레임은 회복하지 않음")
	inv.select_slot(9)
	grid.tend_fire(target, inv)
	check(grid.campfires[target] == 0, "연료 부족")
	inv.add_item("split_firewood", 3)
	grid.tend_fire(target, inv)
	key(KEY_F)
	check(player.by_fire, "재점화 후 휴식")
	grid.set_raining(true)
	game._process(1.0)
	check(not player.is_seated and player.stamina.current == 50, "빗물로 불이 꺼지면 휴식 종료")
	grid.tend_fire(target, inv)
	check(grid.campfires[target] == 0 and inv.quantity("split_firewood") == 2, "비 자동 소화와 재점화 제한")
	grid.set_raining(false)
	grid.tend_fire(target, inv)
	grid.tend_fire(target, inv)
	check(grid.campfires[target] == 0 and inv.quantity("split_firewood") == 1 and grid.remove_structure("campfire", target, inv, true), "수동 소화와 회수")

func shot(game: Node, tag: String) -> void:
	if not capture: return
	for i in 4: await process_frame
	game._follow_player()
	game.get_node("Farm/Camera2D").force_update_scroll()
	RenderingServer.force_draw(false)
	root.get_texture().get_image().save_png("res://.godot/firewood-" + tag + ".png")
