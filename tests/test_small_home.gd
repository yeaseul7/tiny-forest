extends "res://tests/test_first_greeting.gd"

func run() -> void:
	root.size = Vector2i(704, 448)
	var capture := "--capture" in OS.get_cmdline_user_args()
	for option in ["Kind", "Small", "Sleep"]:
		path = OS.get_temp_dir().path_join("small-home-%s-%d.save" % [option, OS.get_process_id()])
		var game = await open_farm()
		var event = game.get_node("Farm/SmallHome")
		var intro = game.get_node("FirstGreeting")
		var tent = game.get_node("Farm/FarmView/StarterCabin")
		check(not tent.visible, "첫날 텐트 숨김")
		# 이장님 작별 직전부터 세 가지 답변을 독립적으로 검증한다.
		intro.phase = GREETING.Phase.GOODBYE
		intro.player_name = "나리"
		game.get_node("Farm/Player").position = GREETING.meeting_foot(game.grid)
		intro._advance()
		check(event.active() and not tent.visible, "우디 도착")
		for tick in 80:
			if event.step == event.Step.ASK:
				break
			if intro.visible:
				key(KEY_SPACE)
			else:
				event._process(0.1)
		for i in 3: await process_frame
		check(intro.get_node("%TentReplies").is_visible_in_tree(), "세 가지 텐트 답변 표시")
		if capture and option == "Kind":
			await shot(game, "ask")
		if option == "Kind":
			key(KEY_SPACE)
		else:
			click(intro.get_node("%" + option).get_global_rect().get_center())
		var expected: int = {"Kind": 2, "Sleep": 0, "Small": -1}[option]
		check(event.step == event.Step.REPLY and game.affinity.score("woody") == expected, "답변과 호감도 " + option)
		check(intro.get_node("Dialogue/Speech").get_parsed_text() == event.ANSWERS[option.to_lower()][0], "첫 응답 " + option)
		if option == "Kind":
			check(intro.get_node("Dialogue/Portrait").texture.region == GREETING.woody_portrait(GREETING.WoodyMood.SHY).region, "칭찬에 쑥스러워하는 우디")
		check(game._save_game(), "답변 저장")
		game = await open_farm()
		event = game.get_node("Farm/SmallHome")
		intro = game.get_node("FirstGreeting")
		check(event.step == event.Step.REPLY and game.affinity.score("woody") == expected, "재시작해도 선택 및 호감 유지")
		var restored_walk := false
		var restored_build := false
		var watch: Vector2
		var start: Vector2 = game.get_node("Farm/Player").position
		for tick in 140:
			if event.step == event.Step.WALK and not restored_walk:
				restored_walk = true
				for frame in 19:
					event._process(0.1)
				var player = game.get_node("Farm/Player")
				var foot: Vector2 = player.position
				var ahead: Vector2 = event.get_node("Woody").position
				check(foot.distance_to(start) > 64 and player.is_moving and player.get_node("Visual").animation == &"walk_left", "주인공도 모퉁이를 돌아 걸어감")
				check(foot.distance_to(ahead) > 28 and foot.distance_to(ahead) < 42, "두 사람 사이 한 걸음 간격")
				if capture and option == "Kind":
					event.set_process(false)
					await shot(game, "walking")
				check(game._save_game(), "동행 중 저장")
				game = await open_farm()
				event = game.get_node("Farm/SmallHome")
				intro = game.get_node("FirstGreeting")
				check(event.step == event.Step.WALK and game.get_node("Farm/Player").position.distance_to(foot) < 1 and event.get_node("Woody").position.distance_to(ahead) < 1, "동행 도중 두 사람의 위치 복원")
			if event.step == event.Step.BUILD and not restored_build:
				restored_build = true
				var player = game.get_node("Farm/Player")
				watch = player.position
				check(not player.is_moving and player.facing == Vector2i.LEFT and watch.x > event.get_node("Woody").position.x, "우디 옆에 멈춰 작업 방향을 바라봄")
				check(event.get_node("Kit").texture.resource_path.ends_with("roll.png"), "설치 직전 천 꾸러미 표시")
				var canvas = game.get_node("Farm/FarmView/StarterCabin")
				var full_size: Vector2 = canvas.scale
				event._process(0.25)
				check(event.get_node("Build").visible and not event.get_node("Dust").visible, "설치 동작 시작 전 먼지 없음")
				event._process(0.23)
				check(canvas.texture == event.PITCH[0] and canvas.scale == full_size, "천을 펼칠 때 완성 텐트 배율 유지")
				var build = event.get_node("Build")
				var peg = build.get_node("Peg")
				var hammer = build.get_node("Hammer")
				check(build.animation == &"hammer" and build.frame == 4 and event.get_node("Dust").visible, "말뚝 타격 순간에 흙먼지 발생")
				var top: Vector2 = peg.position
				check(hammer.to_global(Vector2(14, -5)).distance_to(peg.to_global(Vector2(7, 0))) < 0.1, "망치 면과 말뚝 윗면 일치")
				for stage in [1, 2]:
					event._process(event.STROKE)
					check(peg.position.y > top.y and is_equal_approx(peg.position.y + peg.region_rect.size.y, 4.0), "타격마다 말뚝이 제자리에서 내려감")
					top = peg.position
					check(hammer.to_global(Vector2(14, -5)).distance_to(peg.to_global(Vector2(7, 0))) < 0.1, "말뚝 높이에 맞춰 망치 접점 이동")
					check(canvas.texture == event.PITCH[stage] and canvas.scale == full_size, "기둥과 천막 설치 중 텐트 배율 유지")
				if capture and option == "Kind":
					event.set_process(false)
					await shot(game, "building")
				check(game._save_game(), "설치 도중 저장")
				game = await open_farm()
				event = game.get_node("Farm/SmallHome")
				intro = game.get_node("FirstGreeting")
				check(event.step == event.Step.BUILD and game.affinity.score("woody") == expected, "건설 단계 재개")
			if event.step == event.Step.READY:
				break
			if intro.visible:
				key(KEY_SPACE)
			else:
				event._process(0.1)
		check(game.get_node("Farm/FarmView/StarterCabin").visible and event.step == event.Step.READY, "지정된 텐트 완성")
		check(restored_walk and restored_build and game.get_node("Farm/Player").position.distance_to(watch) < 0.1, "재개 후에도 텐트 곁에서 지켜봄")
		check(not event.get_node("Dust").visible and not event.get_node("Build").visible and event.get_node("Woody").visible, "완성 후 먼지와 작업 자세 정리")
		if capture and option == "Kind":
			await shot(game, "built")
		Fixture.finish_small_home(game)
		check(not event.active() and not game.get_node("Farm/Player").interaction_blocked and game.get_node("HUD").visible, "퇴장 후 조작 복귀")
		check(game.affinity.score("woody") == expected, "호감 중복 방지")
		check(game.get_node("Farm/Player").is_physics_processing() and game.get_node("Farm/Player").position.distance_to(watch) < 0.1, "텐트 옆에서 조작 재개")
		game = await open_farm()
		check(not game.get_node("Farm/SmallHome").active() and game.get_node("FirstGreeting").met_at_tent and game.get_node("Farm/FarmView/StarterCabin").visible, "완료 후 재등장 없음")
		intro = game.get_node("FirstGreeting")
		intro.talk_to_woody(game.inventory)
		var line := String(intro.get_node("Dialogue/Speech").get_parsed_text())
		if expected < 0:
			check(line == game.life.Lines["woody.1"], "텐트 답변으로 호감도가 음수인 우디의 첫 일상 대화")
		else:
			check(line in GREETING.WOODY_DAILY_LINES, "벌목 전에는 일상 대화")
		unload_current_scene()
		for i in 3: await process_frame
		for suffix in ["", ".bak", ".tmp"]:
			DirAccess.remove_absolute(path + suffix)
	print("작은 보금자리 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func shot(game: Node, tag: String) -> void:
	for frame in 6:
		await process_frame
	game._follow_player()
	game.get_node("Farm/Camera2D").force_update_scroll()
	RenderingServer.force_draw(false)
	var im := root.get_texture().get_image()
	im.resize(704, 448, Image.INTERPOLATE_NEAREST)
	im.save_png(OS.get_temp_dir().path_join("woody-" + tag + ".png"))
