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
	check(actions.get_parent() == title and not title.has_node("Footer"), "메인 하단은 별도 틀 없이 버튼만 표시")
	var play := actions.get_node("Play") as Button
	check(play.size == Vector2(132, 40) and play.get_theme_font_size("font_size") == 16, "시작 버튼의 기존 너비와 상하 여백")
	for button: Button in actions.get_children():
		if button != play:
			check(button.size == Vector2(104, 40) and button.get_theme_font_size("font_size") == 12, "보조 버튼의 기존 너비와 상하 여백 " + button.name)
			check(button.get_rect().get_center().y == play.get_rect().get_center().y, "시작 버튼과 세로 중심 정렬 " + button.name)
		var board := button.get_theme_stylebox("normal") as StyleBoxTexture
		var focus := button.get_theme_stylebox("focus") as StyleBoxTexture
		var pressed := button.get_theme_stylebox("pressed") as StyleBoxTexture
		var art := "play_plank.png" if button == play else "menu_plank.png"
		check(board != null and board.texture.resource_path == "res://assets/ui/title/" + art, "승인된 나무판자 " + button.name)
		check(button.get_theme_stylebox("hover") == board, "포커스와 별개로 호버가 남지 않음 " + button.name)
		check(focus != null and focus.texture == board.texture and focus.modulate_color.r > 1.0, "선택한 판자 강조 " + button.name)
		check(pressed != null and pressed.texture == board.texture and pressed.modulate_color.r < 1.0, "누른 판자 음영 " + button.name)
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
			check(farm.scale.x <= 0.92 and farm.scale.x == farm.scale.y and farm.position == farm.position.round(), "작아진 배경과 인물의 비율 및 픽셀 정렬 유지 %s" % resolution)
		if resolution == Vector2i(704, 448):
			check(is_equal_approx(farm.get_node("Farmer").global_scale.x, 0.62 * 704 / farm.texture.get_width()), "인물과 밭의 기존 배율 유지")
		var art := screen * farm.global_transform
		var image := (art * farm.get_rect()).grow(1.0)
		# 정수 확대 시 창 가장자리의 레터박스는 게임 뷰포트 밖에 있다.
		var viewport := root.get_final_transform() * root.get_visible_rect()
		check(image.encloses(viewport.intersection(Rect2(Vector2.ZERO, resolution))), "농장 배경이 뷰포트를 채움 %s" % resolution)
		check((art * Vector2(1107, 785)).y < bounds.position.y, "벤치와 하단 메뉴 분리 %s" % resolution)
		var logo := farm.get_node("Logo") as Sprite2D
		var title_bounds := screen * logo.global_transform * logo.get_rect()
		if resolution == Vector2i(704, 448):
			check(title_bounds.is_equal_approx(Rect2(40, 40, 300, 79)), "승인한 나무판자 로고의 위치와 크기")
		check(Rect2(Vector2.ZERO, resolution).encloses(title_bounds), "로고 잘림 방지 %s" % resolution)
		check(title_bounds.end.x < (art * Vector2(1050, 550)).x, "로고와 땋은 머리 분리 %s" % resolution)
		for tick in 120:
			farm._show_moment(tick / 10.0)
			for bird: AnimatedSprite2D in [farm.get_node("Sparrow"), farm.get_node("Companion")]:
				if bird.visible:
					var size := bird.sprite_frames.get_frame_texture(bird.animation, bird.frame).get_size()
					var bird_bounds := screen * bird.global_transform * Rect2(bird.offset - size / 2, size)
					check(not title_bounds.intersects(bird_bounds), "참새와 로고 분리 %s · %d" % [resolution, tick])
		farm._show_moment(farm._time)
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
		check(pixels == image.get_data(), "발과 참새가 움직일 때도 2×2 픽셀 격자 유지 · %.2f초" % moment)
	farm.set_process(true)

func check_farm_loop(title: Node) -> void:
	var farm = title.get_node("%Farm")
	var left_arm: Sprite2D = farm.get_node("Farmer/Body/LeftArm")
	var right_arm: Sprite2D = farm.get_node("Farmer/Body/RightArm")
	var left: Sprite2D = farm.get_node("Farmer/LeftBoot")
	var right: Sprite2D = farm.get_node("Farmer/RightBoot")
	var bird: AnimatedSprite2D = farm.get_node("Sparrow")
	var companion: AnimatedSprite2D = farm.get_node("Companion")
	var rain: CPUParticles2D = farm.get_node("Rain")
	farm._show_moment(0.0)
	var start := bird.position
	var hands := [left_arm.global_transform, right_arm.global_transform]
	check(left_arm.flip_h and not right_arm.flip_h and left_arm.region_rect == right_arm.region_rect,
			"소매부터 손까지 같은 원화로 좌우 정렬")
	for arm in [left_arm, right_arm]:
		var palm: Vector2 = farm.to_local(arm.to_global(Vector2(-22 if arm.flip_h else 22, 47)))
		check(Rect2(965, 686, 284, 17).has_point(palm), "양손 모두 벤치 윗면 접지")
	check(bird.visible and companion.visible and bird.animation == &"fly" and not rain.visible, "맑은 하늘에 참새 두 마리 등장")
	farm._show_moment(0.4)
	check(right.position.y - left.position.y >= 12 and bird.position.x > start.x, "왼발을 확실히 들고 참새가 밭에 접근")
	farm._show_moment(0.59)
	var down := left.position
	check(down.y == right.position.y, "발을 내리면 양발이 같은 높이")
	farm._show_moment(0.66)
	check(down.y - left.position.y == 3 and right.position.y == down.y, "왼발만 살짝 반동")
	farm._show_moment(0.8)
	check(left.position == down, "다른 발이 움직이기 전에 반동 종료")
	farm._show_moment(1.2)
	check(left.position.y - right.position.y >= 12 and bird.animation == &"land" and companion.animation == &"fly", "오른발을 들고 첫 참새부터 착지")
	farm._show_moment(3.3)
	check(left.position.y == right.position.y and bird.position == Vector2(433, 663) and companion.position == Vector2(323, 663), "두 발을 쉬며 각 지지대에 참새가 앉음")
	farm._show_moment(3.8)
	check(bird.animation == &"land" and companion.animation == &"fly" and companion.flip_h, "왼쪽 참새가 먼저 날아감")
	farm._show_moment(5.8)
	check(bird.flip_h and bird.position.y < 663 and bird.animation == &"fly", "두 번째 참새도 들판으로 이륙")
	var resting := true
	for tick in 120:
		farm._show_moment(tick / 10.0)
		resting = resting and left_arm.global_transform == hands[0] and right_arm.global_transform == hands[1]
	check(resting and not farm.has_node("Stem"), "먹거나 던지는 동작 없이 빈손으로 벤치를 짚음")
	farm._time = farm.LOOP - 0.1
	farm._process(0.1)
	check(bird.position == start and bird.visible, "반복 경계에서 끊김 없이 비행")
	farm.resume_loading(13.2, farm.TitleSky.CLOUDY, farm.TitleSky.SHOWER, 1.25, 16.0)
	check(left.position.y - right.position.y >= 12 and bird.animation == &"land" and companion.animation == &"fly",
			"웹 로딩에서 발과 두 참새의 서로 다른 동작 시점을 이어받음")
	check(rain.visible and is_equal_approx(rain.modulate.a, 0.44) and is_equal_approx(farm._duration, 16.0),
			"로딩 중 흐림에서 비로 변하던 밝기와 날씨 유지 시간 복원")
	farm._process(0.2)
	check(is_equal_approx(farm._time, 1.4) and is_equal_approx(farm._weather_time, 1.45),
			"전환 직후 동작과 날씨가 처음부터 재생되지 않음")
	farm.resume_loading(0.0, farm.TitleSky.CLEAR, farm.TitleSky.CLEAR, 0.0, 12.0)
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
		if button == actions.get_node("Play"):
			check(not sprout.visible, "시작 판자의 새싹 중복 방지")
			point_at(Vector2.ZERO)
			check(not button.has_focus(true), "시작 판자에서 벗어나면 강조 해제")
		else:
			check(sprout.is_visible_in_tree() and sprout.get_parent() == button and sprout.position.y == 0, "보조 판자 위 새싹 " + button.name)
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

func check_resolution(menu: Node) -> void:
	var options: OptionButton = menu.get_node("%Resolution")
	check(options.is_visible_in_tree(), "창 모드에서 해상도 선택 가능")
	check(menu._window_presets(Vector2i(1366, 768)).back() == Vector2i(1280, 720), "모니터 작업 영역 밖의 해상도 제외")
	root.size = Vector2i(640, 360)
	await process_frame
	await process_frame
	check(options.text == "640 × 360", "직접 조절한 창 크기 표시")
	click(options)
	await process_frame
	await process_frame
	var popup := options.get_popup()
	check(popup.visible and Rect2i(menu.UiScale.safe_area(root, root)).encloses(Rect2i(popup.position, popup.size)), "작은 창 안에서 해상도 목록 표시")
	popup.hide()
	for index in options.item_count:
		if options.get_item_metadata(index) == Vector2i(960, 600):
			options.item_selected.emit(index)
			break
	await process_frame
	await process_frame
	check(root.size == Vector2i(960, 600) and options.text == "960 × 600", "선택한 해상도 즉시 적용")
	var config := ConfigFile.new()
	check(config.load(menu.settings_path) == OK and config.get_value("display", "resolution", null) == root.size, "창 해상도 별도 저장")

func check_restore_defaults(farm: Node) -> void:
	var menu = farm.get_node("HUD/Controls")
	tap(KEY_F1)
	await process_frame
	click(menu.get_node("%SettingsTab"))
	await process_frame
	click(menu.get_node("%LanguageOptions").get_child(1))
	await process_frame
	var settings_before := FileAccess.get_file_as_bytes(path + ".cfg")
	var farm_before := FileAccess.get_file_as_bytes(path)
	var restore: Button = menu.get_node("%RestoreDefaults")
	var cancel: Button = menu.get_node("%CancelReset")
	click(restore)
	check(cancel.is_visible_in_tree() and cancel.has_focus(), "기본값 복원 확인창은 취소에 포커스")
	click(menu.get_node("%HelpTab"))
	check(cancel.is_visible_in_tree() and not menu.get_node("%Guide").visible, "확인창 뒤의 탭 클릭 차단")
	tap(KEY_ESCAPE)
	check(paused and restore.has_focus() and not cancel.is_visible_in_tree(), "Esc로 확인창만 닫고 설정으로 복귀")
	click(restore)
	click(cancel)
	check(settings_before == FileAccess.get_file_as_bytes(path + ".cfg") and menu._scale_index == 3
			and TranslationServer.get_locale().begins_with("en"), "취소하면 파일과 적용 중인 설정 보존")
	click(restore)
	click(menu.get_node("%ConfirmReset"))
	await process_frame
	check(paused and restore.has_focus() and not cancel.is_visible_in_tree(), "복원 후 설정 화면과 일시 정지 유지")
	check(menu._scale_index == 0 and menu.get_node("%ScaleOptions").get_child(0).button_pressed
			and TranslationServer.get_locale() == menu._startup_locale and not menu._fullscreen(), "언어·화면·배율 초기화")
	check(not menu._config.has_section_key("display", "resolution"), "기본값 복원 시 해상도 선택 초기화")
	if Vector2i(1408, 896) in menu._window_presets(menu._window_limit()):
		check(root.size == Vector2i(1408, 896), "기본 창 크기로 복원")
	for bus in menu.VOLUME_KEYS:
		check(menu._volume_sliders[bus].value == 100 and is_equal_approx(AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(bus)), 1.0), "기본 음량 복원 " + String(bus))
	check(farm_before == FileAccess.get_file_as_bytes(path) and farm.inventory.money == 872, "설정 초기화 후 농장 저장 파일과 소지금 유지")
	tap(KEY_ESCAPE)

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
	await check_resolution(menu)
	for i in [1, 2, 3, 0]:
		click(menu.get_node("%LanguageOptions").get_child(i))
		await process_frame
		check(TranslationServer.get_locale().begins_with(menu.LANGUAGES[i]), "언어 전환 %d" % i)
	click(menu.get_node("%ScaleOptions").get_child(3))
	await process_frame
	click(menu.get_node("%SoundTab"))
	await process_frame
	check(menu.get_node("%SoundPanel").is_visible_in_tree() and not menu.get_node("%Preferences").visible, "사운드 탭 열기")
	check(title.get_node("Music").bus == &"Music", "시작 화면 배경음 분리")
	var rows = menu.get_node("%SoundPanel/Rows")
	var music: HSlider = rows.get_node("MusicRow/Volume")
	click(music)
	tap(KEY_LEFT)
	check(music.value == 45 and rows.get_node("MusicRow/Percentage").text == "45%", "마우스와 방향키로 배경음 조절")
	rows.get_node("EffectsRow/Volume").value = 0
	rows.get_node("AmbienceRow/Volume").value = 30
	menu.get_node("%Volume").value = 0
	for bus in [&"Music", &"Effects", &"Ambience"]:
		check(AudioServer.get_bus_send(AudioServer.get_bus_index(bus)) == &"Master", "%s 전체 음량 연결" % bus)
	check(is_zero_approx(AudioServer.get_bus_volume_linear(0)) and music.value == 45, "전체 음소거 시 개별 음량 유지")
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
	check(farm.get_node("SeasonMusic").bus == &"Music" and farm.get_node("PlantingSound").bus == &"Effects"
			and farm.get_node("NightCrickets").bus == &"Ambience" and farm.get_node("MorningBirds").bus == &"Ambience", "농장 배경음·효과음·환경음 분리")
	check(is_equal_approx(AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(&"Music")), 0.45)
			and is_zero_approx(AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(&"Effects")))
			and is_equal_approx(AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(&"Ambience")), 0.30), "농장 진입 시 개별 음량 복원")
	farm._save_enabled = false
	unload_current_scene()
	await process_frame
	var legacy := FileAccess.open(path + ".legacy", FileAccess.WRITE)
	legacy.store_double(15.0)
	legacy.close()
	title = await open_title()
	check(root.size == Vector2i(960, 600), "저장한 해상도로 메인 화면 열기")
	check(title.get_node("%Actions/Play").text == "이어하기", "기존 달력도 이어하기 표시")
	tap(KEY_ENTER)
	await scene_changed
	farm = current_scene
	menu = farm.get_node("HUD/Controls")
	await process_frame
	var track: AudioStreamPlayer = farm.get_node("SeasonMusic")
	if not track.playing:
		track.play()
	var playback := track.get_stream_playback()
	var clock_before: float = farm.calendar.played_seconds
	tap(KEY_F1)
	check(paused and menu.get_node("%Guide").is_visible_in_tree(), "필드에서 F1로 일시 정지")
	click(menu.get_node("%SoundTab"))
	await process_frame
	menu.get_node("%SoundPanel/Rows/MusicRow/Volume").value = 65
	check(track.playing and not track.stream_paused and track.get_stream_playback() == playback
			and is_equal_approx(AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(&"Music")), 0.65), "설정에서 같은 배경음 재생 중 즉시 음량 변경")
	check(farm.get_node("MorningBirds").can_process() and not farm.get_node("PlantingSound").can_process()
			and farm.calendar.played_seconds == clock_before, "설정에서 환경음만 계속 재생하고 농장 시간과 작업은 정지")
	menu.get_node("%SoundPanel/Rows/EffectsRow/Volume").value = 70
	check(menu.get_node("EffectPreview").playing and not menu.get_node("EffectPreview").stream_paused, "효과음 변경 시 바로 미리 듣기")
	menu.close_help()
	check(not paused and track.get_stream_playback() == playback and track.process_mode == Node.PROCESS_MODE_INHERIT, "설정 종료 후 재시작 없이 음악 유지 및 일시 정지 규칙 복원")
	playback = null
	tap(KEY_F1)
	check(paused and is_equal_approx(AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(&"Effects")), 0.70), "일시 정지 중 효과음 변경")
	farm._save_enabled = false
	click(menu.get_node("%SaveAndTitle"))
	check(paused and current_scene == farm and menu.get_node("Popup/Frame/SaveStatus").visible, "저장에 실패하면 농장 유지")
	farm._save_enabled = true
	farm.inventory.money = 872
	click(menu.get_node("%SaveAndTitle"))
	await scene_changed
	check(current_scene.get_node("Controls/%SoundPanel/Rows/EffectsRow/Volume").value == 70, "농장에서 설정한 효과음은 메인에서도 유지")
	check(not paused and current_scene.scene_file_path == Title.resource_path, "저장 후 메인 화면 복귀")
	check(FileAccess.file_exists(path) and current_scene.get_node("%Actions/Play").text == "이어하기", "저장 성공 후 이어하기 표시")
	await process_frame
	click(current_scene.get_node("%Actions/Play"))
	await scene_changed
	check(current_scene.inventory.money == 872, "마지막 농장 복원")
	await process_frame
	await check_restore_defaults(current_scene)
	title = await open_title()
	menu = title.get_node("Controls")
	check(menu._scale_index == 0 and menu.get_node("%Volume").value == 100 and menu.get_node("%SoundPanel/Rows/EffectsRow/Volume").value == 100, "메인 화면을 다시 열어도 기본 설정 유지")
	unload_current_scene()
	await process_frame
	for suffix in ["", ".bak", ".legacy", ".cfg"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	print("시작·설정·도움말·저장 후 복귀 검증 실패 ", failures)
	quit(int(failures > 0))
