extends "res://tests/test_mouse_placement.gd"

func run() -> void:
	start_game()
	game.set_process(false)
	player.set_physics_process(false)
	var grandma = farm.get_node("Sundeok")
	var home = game.grid.grandmother_home
	var room = game.get_node("HUD/GrandmotherRoom")
	var view = farm.get_node("FarmView")
	var kennel_dog: Sprite2D = view.get_node("DogHouse/Poppy")
	var iris = game.get_node("HouseEntry")
	var work = player.get_node("Tilling")
	var porch: Vector2 = home.door + Vector2.DOWN * 16
	game.inventory.select_slot(0)
	check(home.lot.end.x == game.grid.village_hall.lot.position.x, "회관 서쪽에 할머니 댁 배치")
	check(not home.dog_in_kennel and view._grandmother_dog.visible and not kennel_dog.visible, "맑은 날 마당에만 뽀삐 표시")
	check(not game.grid.forage.keys().any(home.lot.has_point), "마당에 채집물이 생기지 않음")
	check(home.path[0] == home.door and game.grid.village_hall.yard.has_point(home.path[-1]), "현관에서 회관 마당 가장자리까지 연결")
	check(game.grid.walk_to(home.path[1], porch).is_equal_approx(porch), "강아지와 개집 옆을 지나 현관 접근")
	var saved: Dictionary = game.grid.snapshot()
	var restored = preload("res://features/farm/farm_grid.gd").new(game.grid.size, game.grid.tile_size)
	check(restored.restore_snapshot(saved, game.inventory.catalog, {}, game.grid.cell_at(porch)) and restored.grandmother_home.lot == home.lot, "마당에서 저장해도 위치 유지")
	saved.erase("grandmother_origin")
	check(restored.restore_snapshot(saved, game.inventory.catalog, {home.lot.position: true}) and restored.grandmother_home.lot.position.x == restored.village_hall.lot.end.x, "이전 저장 서쪽 채집물을 피해 동쪽에 배치")
	check(restored.village_hall.yard.has_point(restored.grandmother_home.path[-1]), "동쪽 배치에서도 회관 마당 연결")
	player.position = home.dog_foot + Vector2(-20, 29)
	player.facing = Vector2i.UP
	player.refresh_visual()
	game._follow_player()
	await capture("yard")
	player.position = porch
	work.clear_mouse_target()
	game._follow_player()
	key(KEY_SPACE)
	check(iris.mask.visible, "문 앞에서 Space로 입장")
	if iris.mask.visible:
		await iris.finished
	check(room.visible and room.is_physics_processing() and not room.host.visible, "맑은 날 실내에서 마당 주민을 중복 표시하지 않음")
	game.calendar.played_seconds = 901.0
	game._update_weather()
	check(home.dog_in_kennel and kennel_dog.visible and not view._grandmother_dog.visible, "비가 오면 뽀삐는 개집에만 표시")
	check(room.host.visible and not grandma.visible and not room.has_node("Layout/Actors/Dog"), "실내에는 할머니만 표시")
	check(kennel_dog.texture == view._grandmother_dog.texture and not kennel_dog.has_node("SunShadow"), "개집 안은 뽀삐의 원화만 사용하고 별도 그림자 없음")
	check(room._can_stand(room.entry_position) and not room._can_stand(Vector2(239, 154)), "현관과 강아지 방석의 이동 범위 구분")
	await capture("room")
	check(not player.residents.blocking_feet(player).has(grandma.position), "빈 평상에 할머니 충돌이 남지 않음")
	room.guest.position = room.host.position + Vector2(14, 20)
	room._refresh_door_hint()
	key(KEY_SPACE)
	check(game.get_node("FirstGreeting").visible and not room.is_physics_processing(), "집에서 할머니와 대화")
	await capture("talk")
	game.calendar.played_seconds = 0.0
	game._update_weather()
	check(room.host.visible and not grandma.visible, "대화 중 날씨가 바뀌어도 자리 유지")
	key(KEY_SPACE)
	key(KEY_SPACE)
	check(room.is_physics_processing() and grandma.visible and not room.host.visible and grandma.animation == &"greens", "대화 후 맑은 날 평상 복귀")
	game.calendar.played_seconds = 901.0
	game._update_weather()
	room.guest.position = room.doorway.get_center()
	click(room.layout.get_global_transform_with_canvas() * room.guest.position)
	if iris.mask.visible:
		await iris.finished
	check(not room.visible and not player.interaction_blocked and player.position == porch, "클릭 퇴장 후 같은 마당으로 복귀")
	await capture("rain-yard")
	player.position = home.dog_foot
	game.calendar.played_seconds = 0.0
	game._update_weather()
	check(home.dog_in_kennel and kennel_dog.visible and not view._grandmother_dog.visible, "물그릇 옆에 플레이어가 있으면 개집에서 대기")
	player.position = home.dog_foot + Vector2(-20, 29)
	game._process(0.01)
	check(not home.dog_in_kennel and not kennel_dog.visible and view._grandmother_dog.visible, "플레이어가 비키면 뽀삐가 마당으로 복귀")
	var day := 2
	while day < 300 and not (game.WEATHER_FORECAST.weather_on(day, "spring").id == &"clear" and grandma.stays_home(day, &"clear", game.settings.world_seed)):
		day += 1
	check(day < 300, "맑은 날에도 집에서 쉬는 일정 존재")
	game.calendar.played_seconds = day * game.calendar.DAY_SECONDS
	game._update_weather()
	game._update_weather()
	check(game.weather.id == &"clear" and room.host.visible and not grandma.visible and view._grandmother_dog.visible, "맑은 휴식일에는 할머니만 집에 있고 강아지는 마당에 있음")
	print("할머니 댁 검증 %d개, 실패 %d개" % [checks, failures])
	quit(1 if failures else 0)

func capture(label: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var path := args[0] + "-" + label + ".png"
	check(root.get_texture().get_image().save_png(path) == OK, "실행 화면 저장")
