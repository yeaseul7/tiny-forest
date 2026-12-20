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
		if text == Visits.BLOCK_LINES[-1]:
			check(visits.pending_reply == "block_reply" and inv.progression.learned.has(Visits.BLOCK), "답변 전에 제작법 지급")
			game = await open_farm()
			game.set_process(false)
			intro = game.get_node("FirstGreeting")
			inv = game.inventory
			visits = intro.visits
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
	visits.tick(900, true, true)
	check(not visits.active(), "작업장에서 습득한 제작법 재전수 없음")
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
	check(visits.remaining > 0 and not inv.progression.learned.has(Visits.BLOCK), "방문 대기 시간 복원")
	visits.tick(900, false, false)
	check(not visits.active(), "다른 행동 중 방문 대기")
	game._process(0.0)
	await visit(game, Visits.BLOCK_LINES, "logs")
	check(inv.progression.learned.has(Visits.BLOCK) and not inv.progression.learned.has(Visits.FIRE), "받침대만 전수")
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
	check(inv.progression.level("logging") == 1 and not inv.progression.learned.has("recipe_felling_axe"), "취소 시 승급 없음")
	work.select_cell(target)
	work.try_start()
	work.advance(2.0)
	check(inv.quantity("split_firewood") == 4 and inv.progression.level("logging") == 2 and inv.progression.learned.has("recipe_felling_axe"), "장작 획득 직후 자동 승급과 도끼 제작법")
	visits.tick(1, true, true)
	check(not visits.active(), "장작 생성 직후 연속 방문 방지")
	visits.tick(450, true, false)
	check(not visits.active(), "낮에는 모닥불 전수 보류")
	player.position = grid.cell_center(grid.cabin_lot.position + Vector2i(1, 3))
	game.calendar.played_seconds = 680.0
	inv.select_slot(9)
	work.clear_mouse_target()
	game._process(0.0)
	game._process(0.6)
	await visit(game, Visits.FIRE_LINES, "warm")
	check(inv.progression.learned.has(Visits.FIRE) and inv.money == 0, "무료 모닥불 제작법과 자유 플레이")
	await campfire_practice(game)
	unload_current_scene()
	await process_frame
	clean_files()
	print("우디 방문과 모닥불 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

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
		if text in [Visits.BLOCK_LINES[3], Visits.FIRE_LINES[3]]:
			await shot(game, tag + "-gift")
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
	game._process(0.99)
	check(player.stamina.current == 45, "1초 전 회복 대기")
	game._process(0.01)
	check(player.stamina.current == 46 and is_equal_approx(grid.campfires[target], 299.0), "초당 체력 1, 기존 연료 소모 유지")
	await shot(game, "camp-rest")
	key(KEY_SPACE)
	game._process(1.0)
	check(not player.is_seated and player.stamina.current == 46 and grid.campfires[target] > 0, "Space로 일어나면 회복 종료, 불 유지")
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
	check(not intro.visits.active() and not game.active_request.has_node("Content/Repair"), "재접속해도 추가 방문과 평상 수리 의뢰 없음")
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
