extends "res://tests/test_mouse_placement.gd"

func run() -> void:
	root.size = Vector2i(704, 448)
	start_game()
	await process_frame
	await create_timer(0.3).timeout
	var room = game.get_node("HUD/WoodyRoom")
	var iris = game.get_node("HouseEntry")
	var greeting = game.get_node("FirstGreeting")
	var door: Vector2 = game.grid.woody_door
	var porch := door + Vector2.DOWN * 16
	var work = player.get_node("Tilling")
	game.inventory.select_slot(0)
	player.position = door + Vector2.DOWN * 80
	player.facing = Vector2i.UP
	game._follow_player()
	var yard = farm.get_node("FarmView")
	var woodcutter = yard.find_child("Woody", true, false)
	woodcutter._until_action = 0.0
	woodcutter._process(0.01)
	woodcutter._process(0.45)
	check(woodcutter.is_acting() and woodcutter._pose.texture == woodcutter.pose_frames.get_frame_texture(&"split", 3) and yard.get_node("WoodyChoppingBlock").visible, "마당에서는 받침대의 장작을 도끼로 내려친다")
	var ambient = game.get_node("HUD/ResidentAmbient")
	player.position = game.grid.woody_foot + Vector2(48, 32)
	game._follow_player()
	game._clear_resident_ambient()
	game._update_resident_ambient(2.4)
	check(not ambient.visible, "마당을 지나칠 때는 혼잣말을 띄우지 않는다")
	game._update_resident_ambient(0.2)
	var first: String = ambient.get_node("Line").text
	check(ambient.visible and first in greeting.WOODY_YARD_LINES and not player.interaction_blocked, "마당에서 조작을 막지 않고 장작 이야기를 한다")
	game._update_resident_ambient(6.0)
	check(not ambient.visible, "한마디가 끝나면 잠시 쉰다")
	game._update_resident_ambient(14.0)
	check(ambient.visible and ambient.get_node("Line").text != first, "직전 혼잣말을 반복하지 않는다")
	player.position = game.grid.woody_foot + Vector2.DOWN * game.grid.tile_size * 4
	game._update_resident_ambient(0.1)
	check(not ambient.visible, "멀어지면 혼잣말을 닫는다")
	player.position = door + Vector2.DOWN * 80
	game._follow_player()
	var target: Vector2 = farm.get_global_transform_with_canvas() * (door + Vector2.UP * 12)
	hover(target)
	click(target)
	check(not iris.mask.visible and not room.visible, "멀리서 문을 눌러도 목공소에 들어가지 않는다")

	for rainy in [false, true]:
		if rainy:
			game._process(900)
		player.position = porch
		player.facing = Vector2i.UP
		work.clear_mouse_target()
		game._follow_player()
		if rainy:
			target = farm.get_global_transform_with_canvas() * (door + Vector2.UP * 12)
			hover(target)
			click(target)
		else:
			key(KEY_SPACE)
		check(iris.mask.visible, "맑은 날 문 앞 Space와 비 오는 날 문 클릭으로 입장")
		if not iris.mask.visible:
			break
		await iris.finished
		check(room.is_visible_in_tree() and room.is_physics_processing() and player.interaction_blocked and not game.get_node("HUD/Inventory").visible, "실내에서만 조작")
		check(room.background.texture == preload("res://assets/structures/woody_room.png"), "목공소 전용 실내 원화 표시")
		check(room.host.is_visible_in_tree() == rainy and farm.get_node("FarmView").find_child("Woody", true, false).visible != rainy, "날씨에 따라 우디는 실내외 한쪽에서만 보인다")
		var start: Vector2 = room.guest.position
		Input.action_press("move_up")
		for i in 32:
			room._physics_process(1.0 / 60)
		Input.action_release("move_up")
		check(room.guest.position.y < start.y - 35 and player.position == porch, "입구에서 방 중앙까지 걸어간다")
		check(not room._can_stand(Vector2(50, 78)) and not room._can_stand(Vector2(211, 73)) and not room._can_stand(Vector2(242, 82)), "바이스 작업대·등불 협탁·침대의 발치에서 멈춘다")
		check(not room._can_stand(Vector2(24, 113)) and not room._can_stand(Vector2(30, 164)), "서쪽 벽의 판재와 통나무를 통과하지 않는다")
		check(not room._can_stand(Vector2(150, 75)) and not room._can_stand(Vector2(216, 139)), "싱크대와 강아지 집 작업 책상을 통과하지 않는다")
		check(room._can_stand(Vector2(53, 132)) and room._can_stand(Vector2(150, 90)) and room._can_stand(Vector2(242, 92)), "목재 더미 옆 마루와 싱크대 앞, 침대 앞을 걸을 수 있다")
		check(room._can_stand(Vector2(158, 139)) and room._can_stand(Vector2(216, 162)), "작업 책상 옆 중앙 통로와 책상 앞은 열려 있다")
		key(KEY_SPACE)
		check(not greeting.talking_to_woody and not iris.mask.visible, "방 중앙에서 멀리 있는 우디와 문은 작동하지 않는다")
		if rainy:
			await check_rainy_visit(room, greeting)
		room.guest.position = room.doorway.get_center()
		if rainy:
			key(KEY_SPACE)
		else:
			click(room.layout.get_global_transform_with_canvas() * room.doorway.get_center())
		check(iris.mask.visible, "실내 문 클릭과 Space로 퇴장")
		if not iris.mask.visible:
			break
		await iris.finished
		check(not room.visible and player.position == porch and player.facing == Vector2i.DOWN and not player.interaction_blocked and game.get_node("HUD/Inventory").visible, "나오면 같은 현관에서 농장 조작을 재개한다")
	await preload("res://tests/work_fixture.gd").finish_scene(game)
	print("우디 목공소 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func check_rainy_visit(room: Control, greeting: Node) -> void:
	greeting.phase = greeting.Phase.DONE
	greeting.player_name = "나리"
	greeting.woody = greeting.Woody.MET
	game.inventory.add_item("axe")
	game._update_headman_marker()
	check(room.request_marker.is_visible_in_tree(), "우디에게 들을 이야기가 있으면 실내에서도 표시")
	game.inventory.remove_item("axe", 1)
	greeting.woody = greeting.Woody.INTRODUCED
	game._update_headman_marker()
	check(not room.request_marker.visible, "소개만 받은 첫 방문에는 벌목 안내 표시 없음")
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		await process_frame
		RenderingServer.force_draw(false)
		check(root.get_texture().get_image().save_png(args[0]) == OK, "목공소 실행 화면 저장")
	var body = room.host
	var foot: Vector2 = body.position
	body.stand()
	body._until_action = 0.8
	room._physics_process(0.1)
	check(body._pose.texture == body.pose_frames.get_frame_texture(&"plane", 0) and body.position == foot, "실내에서 대패를 작업면에 대고 준비한다")
	body._until_action = 0.0
	room._physics_process(0.01)
	room._physics_process(0.35)
	check(body.is_acting() and body._pose.texture == body.pose_frames.get_frame_texture(&"plane", 2) and body.position == foot, "발을 고정하고 판재 위로 대패를 끝까지 민다")
	room._physics_process(0.8)
	check(not body.is_acting() and body._pose.texture == body.pose_frames.get_frame_texture(&"plane", 0), "대패질을 끝내면 작업대에서 다음 동작을 준비한다")
	room.guest.position = room.host.position + Vector2(0, 16)
	body._until_action = 0.0
	room._physics_process(0.31)
	check(body.is_acting(), "손님이 곁에 서 있어도 말을 걸기 전에는 작업을 이어간다")
	var ambient = game.get_node("HUD/ResidentAmbient")
	game._clear_resident_ambient()
	game._update_resident_ambient(3.0)
	check(ambient.visible and ambient.get_node("Line").text in greeting.WOODY_ROOM_LINES, "비 오는 목공소에서는 작업대 이야기를 한다")
	var rain = game.weather
	game.weather = preload("res://config/weather/thunderstorm.tres")
	game._update_resident_ambient(0.1)
	check(not ambient.visible, "뇌우가 시작되면 작업 이야기를 멈춘다")
	game._update_resident_ambient(3.0)
	check(ambient.visible and ambient.get_node("Line").text in greeting.WOODY_REST_LINES, "뇌우에는 쉬는 이야기를 한다")
	game.weather = rain
	click(room.layout.get_global_transform_with_canvas() * (room.host.position + Vector2.UP * 14))
	check(not ambient.visible, "직접 말을 걸면 혼잣말을 즉시 닫는다")
	check(greeting.talking_to_woody and room.is_visible_in_tree() and not room.is_physics_processing() and not room.request_marker.is_visible_in_tree(), "우디를 누르면 목공소에서 대화하고 이동을 멈춘다")
	check(not body.is_acting() and body._pose.texture == body.pose_frames.get_frame_texture(&"idle", 0) and not body._boots.is_visible_in_tree() and not body.is_processing(), "대패질 중 말을 걸면 평소 정면 모습으로 손님을 맞는다")
	await create_timer(0.4).timeout
	var motion: ShaderMaterial = body._pose.material
	check(motion != null and float(motion.get_shader_parameter(&"phase")) > 0.0 and body.position == foot and not body.is_acting(), "실내 이동이 멈춰도 발을 고정한 채 대화 동작이 진행된다")
	game.calendar.played_seconds = 0
	game._update_weather()
	check(room.host.is_visible_in_tree() and game.grid.woody_indoors and not farm.get_node("FarmView").find_child("Woody", true, false).visible, "대화 도중 비가 그쳐도 우디는 방 안에만 있다")
	for i in 12:
		if not greeting.talking_to_woody:
			break
		key(KEY_SPACE)
		await process_frame
	check(not greeting.talking_to_woody and greeting.woody == greeting.Woody.MET and room.is_physics_processing() and player.interaction_blocked, "실내 대화도 같은 의뢰를 진행시키고 방 안 이동으로 복귀한다")
	check(not room.host.visible, "대화를 끝낸 뒤 맑아진 날씨를 반영한다")
	check(body._pose.material == null, "대화 중 날씨가 바뀌어도 실내 대화 동작이 끝난다")
	room.guest.position = room.host.position
	game._process(900)
	check(room.host.visible and room._can_stand(room.guest.position), "손님이 작업 자리에 있을 때 비가 와도 발이 겹치지 않는다")
	room._physics_process(0.5)
	check(not body.is_acting() and body.position != room.work_spot, "자리가 막혔을 때는 작업대 밖에서 대패질하지 않는다")
	room.guest.position = room.entry_position
	for step in 30:
		room._physics_process(1.0 / 60)
	check(body.position == room.work_spot, "자리가 비면 다시 작업대까지 걸어간다")
	room.guest.position = room.host.position + Vector2.DOWN * 18
	key(KEY_SPACE)
	check(greeting.talking_to_woody, "가까이서 Space로 다시 대화")
	key(KEY_SPACE)
	await process_frame
	check(greeting.talking_to_woody and greeting.get_node("Dialogue/Speech").get_parsed_text().contains("벌목 도구"), "실내에서도 재료 다음에 제작대 메뉴를 안내")
	key(KEY_SPACE)
	await process_frame
