extends SceneTree

const Title := preload("res://game/title.tscn")
const Save := preload("res://game/game_save.gd")
var path := OS.get_temp_dir().path_join("tf-title-%d" % OS.get_process_id())
var failures := 0

func _initialize() -> void:
	create_timer(20.0).timeout.connect(func():
		push_error("메뉴 전환 시간 초과")
		quit(1))
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func click(widget: Control) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = widget.get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)

func tap(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)

func open_title() -> Node:
	var title := Title.instantiate()
	title.save_path = path
	title.legacy_calendar_path = path + ".legacy"
	title.get_node("Controls").settings_path = path + ".cfg"
	change_scene_to_node(title)
	await scene_changed
	await process_frame
	return title

func check_footer(title: Node) -> void:
	var actions := title.get_node("%Actions") as HBoxContainer
	var tab := title.get_node("Controls/%SettingsTab") as Button
	check(actions.get_parent() == title and not title.has_node("Footer"), "메인 하단은 별도 틀 없이 버튼만 표시")
	var play := actions.get_node("Play") as Button
	check(play.size == Vector2(132, 40) and play.get_theme_font_size("font_size") == 16, "시작 버튼의 기존 너비와 상하 여백")
	for button: Button in actions.get_children():
		if button != play:
			check(button.size == Vector2(104, 40) and button.get_theme_font_size("font_size") == 12, "보조 버튼의 기존 너비와 상하 여백 " + button.name)
			check(button.get_rect().get_center().y == play.get_rect().get_center().y, "시작 버튼과 세로 중심 정렬 " + button.name)
		check(button.get_theme_stylebox("normal") == tab.get_theme_stylebox("normal"), "메인과 설정의 같은 책갈피 바탕 " + button.name)
		check(button.get_theme_stylebox("hover") == button.get_theme_stylebox("normal"), "포커스와 별개로 호버가 남지 않음 " + button.name)
		check(button.get_theme_stylebox("focus") == tab.get_theme_stylebox("pressed"), "선택한 책갈피 강조 " + button.name)
	for resolution in [Vector2i(640, 360), Vector2i(1920, 1080), Vector2i(2560, 1080), Vector2i(1408, 896), Vector2i(704, 448)]:
		root.size = resolution
		await process_frame
		await process_frame
		var bounds := root.get_final_transform() * actions.get_global_rect()
		if resolution == Vector2i(640, 360) or resolution == Vector2i(704, 448):
			check(bounds.size.y == 40, "기본 배율에서 하단 버튼 높이 유지 %s" % resolution)
		check(Rect2(Vector2.ZERO, resolution).encloses(bounds), "메인 하단 버튼 잘림 방지 %s" % resolution)
		check(absf(bounds.get_center().x - resolution.x * 0.5) <= 1, "메인 메뉴 가운데 정렬 %s" % resolution)
		check(resolution.y - bounds.end.y >= resolution.y * 0.04, "메인 하단 여백 확보 %s" % resolution)
		var farm := title.get_node("%Farm") as Sprite2D
		var illustration := title.get_node("Illustration") as SubViewportContainer
		var canvas := farm.get_viewport() as SubViewport
		var screen := root.get_final_transform() * illustration.get_global_transform()
		check(canvas.size == Vector2i(illustration.size) and illustration.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "시작 원화를 논리 픽셀에 합성한 뒤 최근접 확대 %s" % resolution)
		if illustration.size.x >= 680 and illustration.size.y >= 436:
			check(farm.scale == Vector2.ONE and farm.position == farm.position.round(), "배경과 인물의 원본 격자 유지 %s" % resolution)
		var art := screen * farm.global_transform
		var image := (art * farm.get_rect()).grow(1.0)
		# 정수 확대 시 창 가장자리의 레터박스는 게임 뷰포트 밖에 있다.
		var viewport := root.get_final_transform() * root.get_visible_rect()
		check(image.encloses(viewport.intersection(Rect2(Vector2.ZERO, resolution))), "농장 배경이 뷰포트를 채움 %s" % resolution)
		check((art * Vector2(535, 435)).y < bounds.position.y, "벤치와 하단 메뉴 분리 %s" % resolution)
		var logo := farm.get_node("Logo") as Sprite2D
		var title_bounds := screen * logo.global_transform * logo.get_rect()
		check(Rect2(Vector2.ZERO, resolution).encloses(title_bounds), "로고 잘림 방지 %s" % resolution)
		check(title_bounds.end.x < (art * Vector2(470, 200)).x, "로고와 땋은 머리 분리 %s" % resolution)
		check(title_bounds.end.y < (art * Vector2(380, 180)).y, "꼭지 궤적과 로고 분리 %s" % resolution)
		if resolution == Vector2i(1408, 896) and DisplayServer.get_name() != "headless":
			await check_pixel_grid(farm)

func check_pixel_grid(farm: Sprite2D) -> void:
	farm.set_process(false)
	for moment in [0.74, 5.97, 8.15]:
		farm._show_moment(moment)
		await process_frame
		await RenderingServer.frame_post_draw
		# 메뉴 위쪽의 실제 화면에서 모든 2×2 묶음이 단색인지 검사한다.
		var image := root.get_texture().get_image().get_region(Rect2i(0, 0, 1408, 760))
		var pixels := image.get_data()
		image.resize(704, 380, Image.INTERPOLATE_NEAREST)
		image.resize(1408, 760, Image.INTERPOLATE_NEAREST)
		check(pixels == image.get_data(), "회전 중에도 2×2 픽셀 격자 유지 · %.2f초" % moment)
	farm.set_process(true)

func check_farm_loop(title: Node) -> void:
	var farm = title.get_node("%Farm")
	var body: Node2D = farm.get_node("Body")
	var arm: AnimatedSprite2D = body.get_node("Arm")
	var head: Sprite2D = body.get_node("Head")
	var braid: Sprite2D = body.get_node("Braid")
	var pocket: Sprite2D = farm.get_node("Pocket")
	var brace: Sprite2D = farm.get_node("Brace")
	var support := brace.position
	var stem: Sprite2D = farm.get_node("Stem")
	var rain: CPUParticles2D = farm.get_node("Rain")
	farm._show_moment(0.0)
	var rest := head.position
	var shoulder := arm.global_position
	check(arm.sprite_frames.get_frame_count(&"snack") == farm.Pose.size(), "팔 동작과 시트 칸 수 일치")
	check(arm.frame == 0 and not stem.visible and not rain.visible, "햇살 아래 온전한 토마토로 시작")
	for bite in 3:
		farm._show_moment(bite * 1.6 + 0.74)
		check(arm.frame == bite + 1 and head.position.y > rest.y, "입에 닿을 때 한입씩 먹기")
	farm._show_moment(5.55)
	check(arm.frame == farm.Pose.WINDUP and body.rotation > 0 and arm.global_position.x > shoulder.x, "어깨를 당겨 던질 준비")
	farm._show_moment(5.74)
	check(arm.frame == farm.Pose.SWING and not stem.visible, "손을 펴기 전까지 꼭지를 쥠")
	farm._show_moment(5.8)
	var start := stem.position
	check(arm.frame == 4 and stem.visible, "손을 펴면서 꼭지 분리")
	check(braid.rotation > 0 and arm.global_position.x < shoulder.x, "어깨가 먼저 나가고 땋은 머리는 뒤따라감")
	farm._show_moment(6.05)
	check(stem.position.y < start.y and stem.position.x < start.x and arm.frame == 5, "밭 쪽으로 포물선 이동")
	check(body.rotation_degrees < -8 and brace.position == support, "오른손을 짚고 몸을 기울임")
	farm._show_moment(6.47)
	check(body.rotation > 0 and braid.rotation < 0, "던진 뒤 상체 반동과 머리카락 지연")
	farm._show_moment(6.54)
	check(farm.get_node("Leaves").get_rect().has_point(farm.get_node("Leaves").to_local(stem.global_position)), "꼭지가 토마토 잎 안으로 들어감")
	farm._show_moment(7.3)
	check(not stem.visible and arm.frame == 6, "던진 다음 빈손")
	farm._show_moment(7.96)
	check(arm.frame == farm.Pose.REACH and pocket.position.y > 312, "손이 들어가며 주머니가 내려감")
	check(pocket.get_node("Rim").z_index > arm.z_index and arm.z_index > pocket.z_index, "주머니 안쪽으로 손끝 가림")
	farm._show_moment(8.15)
	check(arm.frame == farm.Pose.GRIP, "주머니 안에서 토마토를 잡음")
	farm._show_moment(8.7)
	check(arm.frame == farm.Pose.LIFT and pocket.position.y == 312, "토마토를 꺼내며 주머니 복원")
	farm._time = farm.LOOP - 0.1
	farm._process(0.1)
	check(arm.frame == 0 and head.position == rest and not stem.visible, "반복 경계에서 시작 자세로 복귀")
	check(arm.global_position.is_equal_approx(shoulder) and is_zero_approx(braid.rotation), "어깨와 머리카락 원위치")
	farm._rng.seed = 173
	for i in 16:
		var last: int = farm._sky
		var old_color: Color = farm.modulate
		farm._process(farm._duration - farm._weather_time)
		check(farm._sky != last and farm.modulate.is_equal_approx(old_color), "날씨 중복 없이 서서히 전환")
		farm._process(farm.TRANSITION)
		check(farm.modulate.is_equal_approx(farm.TINT[farm._sky]), "날씨별 색감 적용")
		check(rain.visible == (farm._sky in [farm.TitleSky.SHOWER, farm.TitleSky.SUNSHOWER]), "비 오는 날만 빗방울 표시")

func point_at(position: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = position
	root.push_input(event, true)

func check_sprout(title: Node) -> void:
	var sprout := title.get_node("%Sprout") as Sprite2D
	var actions := title.get_node("%Actions") as HBoxContainer
	point_at(Vector2.ZERO)
	check(not sprout.visible, "포인터가 바깥에 있으면 새싹 숨김")
	check(not actions.get_node("Play").has_focus(true), "초기 키보드 대상인 시작 버튼도 기본색")
	for button: Button in actions.get_children():
		var bounds := button.get_global_rect()
		point_at(bounds.get_center())
		check(button.has_focus(true), "마우스를 올린 버튼만 강조 " + button.name)
		check(sprout.is_visible_in_tree() and sprout.get_parent() == button, "가리키는 버튼으로 새싹 이동 " + button.name)
		check(bounds == button.get_global_rect(), "버튼 위치와 크기 유지 " + button.name)
	# 프레임 속도에 관계없이 첫 도약과 착지 시점을 검사한다.
	var bounce: Tween = title._bounce
	bounce.pause()
	bounce.custom_step(0.13)
	check(sprout.offset.y == -5, "새싹이 위로 튀어 오름")
	bounce.custom_step(0.4)
	check(sprout.visible and sprout.offset.y == 0, "새싹이 제자리에서 멈춤")
	point_at(Vector2.ZERO)
	check(not actions.get_node("Quit").has_focus(), "포인터가 떠나면 종료 선택 해제")
	point_at(actions.get_node("Settings").get_global_rect().get_center())
	tap(KEY_RIGHT)
	check(actions.get_node("Help").has_focus(true) and not sprout.visible, "포인터가 설정에 있어도 방향키로 도움말만 강조")
	point_at(actions.get_node("Settings").get_global_rect().get_center() + Vector2.RIGHT)
	check(actions.get_node("Settings").has_focus(true) and sprout.visible, "같은 버튼 안에서 마우스를 움직이면 다시 마우스 강조")
	point_at(actions.get_node("Help").get_global_rect().get_center())
	point_at(Vector2.ZERO)
	check(not sprout.visible and sprout.offset.y == 0, "이동 중 벗어나면 새싹 즉시 초기화")
	for button: Button in actions.get_children():
		check(not button.has_focus(true), "포인터가 떠나면 기본색 복귀 " + button.name)
	point_at(actions.get_node("Settings").get_global_rect().get_center())
	click(actions.get_node("Settings"))
	check(not sprout.visible and not actions.visible, "설정을 열면 새싹과 버튼 숨김")
	point_at(Vector2.ZERO)
	tap(KEY_ESCAPE)
	actions.get_node("Play").grab_focus()

func run() -> void:
	# 창 크기가 바뀌어도 실제 포인터와 키 입력이 테스트의 버튼 선택에 섞이지 않게 한다.
	root.mouse_passthrough = true
	root.unfocusable = true
	root.size = Vector2i(704, 448)
	TranslationServer.set_locale("ko")
	var title = await open_title()
	var menu = title.get_node("Controls")
	var play: Button = title.get_node("%Actions/Play")
	await check_footer(title)
	check_farm_loop(title)
	check(play.has_focus() and play.text == "게임 시작", "첫 실행 시 게임 시작에 포커스")
	check_sprout(title)
	tap(KEY_RIGHT)
	tap(KEY_ENTER)
	await process_frame
	check(menu.get_node("%Preferences").is_visible_in_tree() and not title.get_node("%Actions").visible, "키보드로 설정 열기")
	check(not title.get_node("%Farm").is_processing() and title.get_node("%Farm/Rain").speed_scale == 0.0, "메뉴를 열면 동작과 날씨 일시 정지")
	for i in [1, 2, 3, 0]:
		click(menu.get_node("%LanguageOptions").get_child(i))
		await process_frame
		check(TranslationServer.get_locale().begins_with(menu.LANGUAGES[i]), "언어 전환 %d" % i)
	click(menu.get_node("%ScaleOptions").get_child(3))
	await process_frame
	menu.get_node("%Volume").value = 55
	check(is_equal_approx(AudioServer.get_bus_volume_linear(0), 0.55), "전체 음량 변경")
	click(menu.get_node("%HelpTab"))
	await process_frame
	check(menu.get_node("%Guide").is_visible_in_tree() and not menu.get_node("%Preferences").visible, "도움말 전환")
	tap(KEY_ESCAPE)
	check(title.get_node("%Actions/Settings").has_focus() and not paused, "설정 버튼으로 복귀")
	check(title.get_node("%Farm").is_processing() and title.get_node("%Farm/Rain").speed_scale == 1.0, "메뉴를 닫으면 동작과 날씨 재개")
	click(play)
	await scene_changed
	var farm = current_scene
	check(farm.save_path == path and farm.get_node("FirstGreeting").phase != farm.Greeting.Phase.DONE, "처음 시작은 프롤로그로 연결")
	check(farm.get_node("HUD/Controls")._scale_index == 3, "메인에서 선택한 배율 유지")
	farm._save_enabled = false
	unload_current_scene()
	await process_frame
	var legacy := FileAccess.open(path + ".legacy", FileAccess.WRITE)
	legacy.store_double(15.0)
	legacy.close()
	title = await open_title()
	check(title.get_node("%Actions/Play").text == "이어하기", "기존 달력도 이어하기 표시")
	tap(KEY_ENTER)
	await scene_changed
	farm = current_scene
	menu = farm.get_node("HUD/Controls")
	await process_frame
	tap(KEY_F1)
	check(paused and menu.get_node("%Guide").is_visible_in_tree(), "필드에서 F1로 일시 정지")
	farm._save_enabled = false
	click(menu.get_node("%SaveAndTitle"))
	check(paused and current_scene == farm and menu.get_node("Popup/Frame/SaveStatus").visible, "저장에 실패하면 농장 유지")
	farm._save_enabled = true
	farm.inventory.money = 872
	click(menu.get_node("%SaveAndTitle"))
	await scene_changed
	check(not paused and current_scene.scene_file_path == Title.resource_path, "저장 후 메인 화면 복귀")
	check(FileAccess.file_exists(path) and current_scene.get_node("%Actions/Play").text == "이어하기", "저장 성공 후 이어하기 표시")
	await process_frame
	click(current_scene.get_node("%Actions/Play"))
	await scene_changed
	check(current_scene.inventory.money == 872, "마지막 농장 복원")
	unload_current_scene()
	await process_frame
	for suffix in ["", ".bak", ".legacy", ".cfg"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	print("시작·설정·도움말·저장 후 복귀 검증 실패 ", failures)
	quit(int(failures > 0))
