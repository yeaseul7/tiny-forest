extends "res://tests/test_mouse_placement.gd"

func run() -> void:
	root.size = Vector2i(704, 448)
	start_game()
	await process_frame
	await create_timer(0.3).timeout
	var home = game.grid.couple_home
	var room = game.get_node("HUD/CoupleRoom")
	var iris = game.get_node("HouseEntry")
	var actor = farm.get_node("FarmView/FarmCouple")
	var house := farm.get_node("FarmView/CoupleHouse") as Sprite2D
	var door: Vector2 = home.door_foot()
	var porch := door + Vector2.DOWN * 27
	var capture_dir := OS.get_cmdline_user_args()
	var seat_foot: Vector2 = home.foot
	var entrance := house.get_node("Door") as Sprite2D
	var opening := entrance.region_rect.size * house.scale
	check(opening.y >= 32 * home.pixel and opening.x >= 24 * home.pixel, "현관은 주인공이 통과할 수 있는 높이와 폭")
	var threshold: Vector2 = house.position + (house.offset + home.DOOR) * house.scale
	check(threshold.is_equal_approx(door), "집을 확대해도 그림의 문턱과 실제 출입점이 일치")
	check(absf(entrance.global_position.x + opening.x * 0.5 - house.to_global(house.offset + home.DOOR).x) < 3 * home.pixel, "열리는 문 중앙과 출입점 정렬")
	# 대문과 현관의 중심이 다르고 첫 방문에는 두 사람이 문 왼쪽에 앉아 있다.
	player.position = home.gate_foot()
	game._follow_player()
	Input.action_press("move_left")
	player._physics_process(1.0 / 60)
	Input.action_release("move_left")
	check(not iris.mask.visible, "마당을 가로지를 때는 입장하지 않음")
	player.position = home.gate_foot()
	Input.action_press("move_up")
	for i in 32:
		player._physics_process(1.0 / 60)
		if iris.mask.visible:
			break
	Input.action_release("move_up")
	check(iris.mask.visible and player.interaction_blocked, "첫날 대문에서 위로 걸으면 평상 대화 없이 입장")
	if iris.mask.visible:
		await iris.finished
		check(room.visible and room.is_physics_processing(), "걸어서 부부 집 입장")
		Input.action_press("move_down")
		for i in 32:
			room._physics_process(1.0 / 60)
			if not room.is_physics_processing():
				break
		Input.action_release("move_down")
		check(iris.mask.visible, "남쪽으로 문턱을 넘으면 자동 퇴장")
		if iris.mask.visible:
			await iris.finished
		check(not room.visible and not player.interaction_blocked, "퇴장 직후 재진입하지 않음")
	for rainy in [false, true]:
		if rainy:
			game.calendar.advance(899.9 - game.calendar.played_seconds)
			game._process(0.2)
			check(actor.animation == &"rise" and actor.frame > 0 and home.foot == seat_foot, "실제 강우 시작 시 평상에서 먼저 일어남")
			game._process(home.TRIP_END - home.time - 0.3)
			var meeting_door := farm.get_node("FarmView/CoupleHouse/Door") as Sprite2D
			check(meeting_door.visible and home.at_door() and actor.visible, "함께 걷다가 현관에 닿으면 문이 열림")
			game._process(1.0)
		check(home.sheltered == rainy, "달력의 실제 강우 상태 적용")
		player.position = porch
		player.facing = Vector2i.UP
		game._follow_player()
		player.placement._pointer = Vector2.INF
		player.get_node("Tilling").clear_mouse_target()
		game._process(0.0)
		check(actor.visible != rainy and room.host.visible == rainy, "필드와 실내 한 곳에만 부부가 보임")
		if not rainy:
			check(actor.animation == &"seated" and actor.is_playing() and actor.sprite_frames.get_frame_count(&"seated") == 4, "평상에 앉아 서로 눈을 맞추는 애니메이션")
			var seated_size: Vector2 = actor.sprite_frames.get_frame_texture(&"seated", 0).get_size() * actor.scale
			check(seated_size.is_equal_approx(home.SEATED_SIZE * home.pixel), "두 사람이 주인공에 가까운 크기로 평상에 앉는다")
			check((actor.position + actor.offset * actor.scale + Vector2(seated_size.x * 0.5, seated_size.y)).is_equal_approx(home.foot.round()), "착석 원화가 평상 발선에 놓인다")
			if not capture_dir.is_empty():
				actor.set_frame_and_progress(2, 0.0)
				await capture(capture_dir[0], "평상에서_눈맞춤")
			player.placement._pointer = Vector2.INF
			key(KEY_SPACE)
		else:
			var target: Vector2 = farm.get_global_transform_with_canvas() * (door + Vector2.UP * 10)
			hover(target)
			click(target)
		check(iris.mask.visible, "현관 앞 Space 또는 클릭으로 입장")
		if not iris.mask.visible:
			break
		check(iris.get_node("DoorSound").playing, "주민 집 출입 시 문소리 재생")
		await iris.finished
		check(room.visible and room.is_physics_processing() and player.interaction_blocked, "실내 이동 및 외부 조작 잠금")
		check(room.background.texture == preload("res://assets/structures/farm_couple_room.png"), "부부 전용 실내 원화")
		check(room.host.texture == null and room.host.pose_frames == null and room.host.stride_frames == null, "이장님 댁의 인물 원화와 동작을 표시하지 않음")
		check(room.couple.is_visible_in_tree() == rainy and room.couple.is_playing() == rainy, "비 오는 날 실내에서만 찻잔 동작 재생")
		check(not room._can_stand(Vector2(55, 88)), "침대 충돌")
		for furniture: Vector2 in [Vector2(73, 145), Vector2(31, 145), Vector2(116, 145), Vector2(216, 91), Vector2(261, 96), Vector2(244, 125)]:
			check(not room._can_stand(furniture), "밥상·방석·개수대·찬장·채소 바구니의 점유 영역 " + str(furniture))
		check(room._can_stand(Vector2(56, 165)) and room._can_stand(Vector2(222, 110)), "밥상 아래와 개수대 앞 마루는 통과 가능")
		check(room._can_stand(room.host.position) != rainy, "실내 주민 충돌은 비 오는 날만 적용")
		var before: Vector2 = room.guest.position
		walk(room, &"move_up", 30)
		check(room.guest.position.y < before.y - 30, "문턱에서 방 중앙까지 이동")
		if rainy and not capture_dir.is_empty():
			room.couple.set_frame_and_progress(2, 0.0)
			await capture(capture_dir[0], "비오는날")
		if rainy:
			room.guest.position = Vector2(56, 168)
			walk(room, &"move_up", 30)
			check(room.guest.position.y >= 154.8 and room.guest.position.y < 156.3, "마루에서 밥상에 닿으면 멈춤")
			room.guest.position = Vector2(244, 155)
			walk(room, &"move_up", 30)
			check(room.guest.position.y >= 130.2 and room.guest.position.y < 131.7, "주방 앞 채소 바구니를 뚫고 지나갈 수 없음")
			room.guest.position = Vector2(170, 110)
			walk(room, &"move_right", 85)
			check(room.guest.position.x > 270.0 and room.guest.position.x <= 272.0, "개수대와 채소 바구니 사이를 지나 오른쪽 벽에서 멈춤")
			room.set_couple_present(false, false)
			room.guest.position = Vector2(122, 101)
			room.set_couple_present(true, false)
			check(room.host.position != room.WINDOW_SPOT and room._can_stand(room.guest.position) and not room.furniture.any(func(obstacle: Rect2): return obstacle.has_point(room.host.position)), "창가에 손님이 있어도 부부가 가구와 손님을 피함")
			room.set_couple_present(true, true)
			check(room.couple.is_visible_in_tree() and not room.couple.is_playing() and room.couple.frame == 0, "뇌우와 태풍에는 창가에서 잔을 내려 대기")
			room.set_couple_present(true, false)
			check(room.couple.is_playing(), "보통 비가 되면 찻잔 동작을 다시 시작")
		room.guest.position = room.doorway.get_center()
		key(KEY_SPACE)
		if iris.mask.visible:
			check(iris.get_node("DoorSound").playing, "주민 집 출입 시 문소리 재생")
			await iris.finished
		check(not room.visible and not player.interaction_blocked and player.position == porch, "같은 현관으로 퇴장")
		check(not room.couple.is_playing(), "퇴장 후 보이지 않는 실내 애니메이션 정지")
		if rainy:
			game.WEATHER_FORECAST.fixed_days[2] = "clear"
			game.calendar.advance(1799.9 - game.calendar.played_seconds)
			game._process(0.2)
			check(actor.visible and not room.host.visible and actor.animation == &"down", "날이 개면 현관에서 함께 걸어 나옴")
			game._process(home.time - 0.5)
			var first_frame: int = actor.frame
			game._process(0.28)
			check(actor.animation == &"rise" and actor.frame < first_frame and home.foot == seat_foot, "평상에 돌아오면 일어나는 자세를 역순으로 재생")
			game._process(0.3)
			check(actor.animation == &"seated" and actor.is_playing() and home.foot == seat_foot, "다시 나란히 앉아 평소 대기로 복귀")
	await preload("res://tests/work_fixture.gd").finish_scene(game)
	print("부부 집 출입 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func walk(room: Node, action: StringName, frames: int) -> void:
	Input.action_press(action)
	for _frame in frames:
		room._physics_process(1.0 / 60.0)
	Input.action_release(action)

func capture(dir: String, label: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(dir.path_join(label + ".png")) == OK, "실행 화면 저장")
	await process_frame
