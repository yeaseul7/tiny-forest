extends SceneTree

const MAIN := preload("res://game/main.tscn")
const Calendar := preload("res://game/game_calendar.gd")
const SEASON_SECONDS := 30 * 15 * 60
const ROOM_PATHS := ["FirstGreeting/Interior", "HUD/CabinRoom", "HUD/ShopRoom", "HUD/WoodyRoom", "HUD/CoupleRoom", "HUD/GrandmotherRoom"]
var failures := 0
var checks := 0

func _initialize() -> void:
	preload("res://config/farm_weeds.tres").set("chance_percent", 0)
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func hover(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	root.push_input(event, true)

func click(point: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)

func press_key(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		root.push_input(event, true)

func check_terms() -> void:
	var clock := Calendar.new()
	var terms := "입춘 우수 경칩 춘분 청명 곡우 입하 소만 망종 하지 소서 대서 입추 처서 백로 추분 한로 상강 입동 소설 대설 동지 소한 대한".split(" ")
	var events := [16, 21, 26, 36, 46, 56, 66, 76, 86, 96, 106, 116, 136]
	var next := 0
	var notices: Array[String] = []
	clock.term_changed.connect(func(term: String): notices.append(term))
	for day in range(1, 121):
		var index := (day - 1) / 5
		check(clock.term == terms[index] and clock.term_index == index, "연중 %d일 시작 절기" % day)
		if day > events[next] + 2:
			next += 1
		var window := clock.festival_window()
		var start: int = (events[next] - 1) % 30 + 1
		check(window.season_id == Calendar.SeasonCatalog.id_at((events[next] - 1) / 30) and window.start == start and window.end == start + 2, "연중 %d일 행사 기간" % day)
		clock.advance(899.75)
		check(clock.term == terms[index], "연중 %d일 종료 직전 절기" % day)
		clock.advance(0.25)
		check(notices.size() == day / 5 and (notices.is_empty() or notices.back() == clock.term), "닷새마다 한 번만 새 절기 알림 · %d일" % day)
	check(clock.year == 2 and clock.term == "입춘" and clock.day == 1, "대한 다음 해 입춘")

func check_term_display(game: Node) -> void:
	var hud := game.get_node("HUD/Calendar")
	var notice: HBoxContainer = game.get_node("HUD/SeasonNotice")
	check(not notice.visible and hud.get_node("%Term").text == "· 입춘", "첫날에는 우측 상단에만 절기 표시")
	click(hud.get_node("%Date").get_global_rect().get_center())
	press_key(KEY_C)
	check(not paused and hud.visible and not game.get_node("HUD/Controls/Popup").visible, "날짜 클릭과 C로 창이 열리지 않는다")
	check(not game.get_node("Farm/Player/Tilling").is_working(), "날짜 클릭은 밭 작업으로 전달되지 않는다")
	var dates := {"ko": "입춘", "en": "Start of Spring", "ja": "立春", "zh_CN": "立春"}
	for locale in dates:
		TranslationServer.set_locale(locale)
		check(not notice.visible and hud.get_node("%Term").text == "· " + dates[locale], locale + " 언어 변경으로 절기 알림을 띄우지 않음")
	TranslationServer.set_locale("ko")

func check_clock_input(game: Node) -> void:
	var hud := game.get_node("HUD/Calendar")
	var face: Control = hud.get_node("%Clock")
	var label: Label = hud.get_node("%Time")
	await process_frame
	await process_frame
	var center := face.get_global_rect().get_center()
	var outside: Vector2 = hud.get_node("%Date").get_global_rect().get_center()
	hover(center)
	check(label.text == "아침", "시계 위에서도 시간대 유지")
	hover(outside)
	check(label.text == "아침", "시계를 벗어나면 시간대 복귀")
	click(center)
	hover(outside)
	check(label.text == "아침", "클릭 후 마우스를 옮겨도 시간대 유지")
	check(not game.get_node("Farm/Player/Tilling").is_working(), "시계 클릭은 밭 작업을 시작하지 않는다")
	hover(hud.get_node("%WeatherIcon").get_global_rect().get_center())
	check(label.text == "아침", "날씨 아이콘 위에서도 시간대 유지")

func check_resident_shadows(game: Node) -> void:
	var farm := game.get_node("Farm")
	var projection: Material = farm.get_node("Player/Visual/SunShadow").material
	for path in ["Sundeok", "FarmView/FarmCouple", "FarmView/GrandmotherDog", "SmallHome/Build"]:
		var shadow := farm.get_node_or_null(path + "/SunShadow") as Node2D
		check(shadow != null and shadow.material == projection, path + " 주인공과 동일한 시간·날씨별 그림자")
	for path in ["Headman/Art/Body", "FarmView/Shopkeeper", "FarmView/Woody", "SmallHome/Woody", "WoodyGuest"]:
		var body = farm.get_node(path)
		for sprite in [body._walk, body._pose, body._boots]:
			if sprite != null:
				var shadow := sprite.get_node_or_null("SunShadow") as Node2D
				check(shadow != null and shadow.material == projection, path + " 자세별 그림자 연결")
	var visitor = farm.get_node("WoodyGuest")
	check(visitor.get_child_count() == 2, "방문용 우디는 걷기와 대기 원화를 한 벌만 사용")
	for path in ROOM_PATHS:
		check(game.get_node(path).find_children("SunShadow", "", true, false).is_empty(), path + " 실내 인물과 강아지의 햇빛 그림자 제외")

func check_room_ambience(game, sound: AudioStreamPlayer) -> void:
	var greeting = game.get_node("FirstGreeting")
	for path in ROOM_PATHS:
		var room = game.get_node(path)
		if room == greeting.get_node("Interior"):
			room.face_host()
			greeting.show()
		else:
			room.enter()
		check(not sound.playing, "%s 입장 즉시 %s 정지" % [path, sound.name])
		game._update_daylight(3.0)
		check(not sound.playing, "%s 실내에서 %s 재생 방지" % [path, sound.name])
		if room == greeting.get_node("Interior"):
			greeting.leave_house()
		else:
			room.hide()
		check(sound.playing, "%s 퇴장 후 %s 재개" % [path, sound.name])

func run() -> void:
	check_terms()
	var sky := preload("res://features/world/weather_view.gd")
	var dawn := sky.sun_at(6, 0)
	var noon := sky.sun_at(13, 0)
	var dusk := sky.sun_at(18.5, 0)
	check(dawn.x > sky.sun_at(9, 0).x and noon.x == 0 and dusk.x < sky.sun_at(16, 0).x, "아침과 저녁에 반대쪽으로 길어지는 그림자")
	check(noon.y < dawn.y and noon.y < dusk.y and noon.w == 0, "정오에는 짧은 그림자와 원색")
	check(dusk.z > sky.sun_at(21, 0).z and sky.sun_at(21, 0).w == 0, "밤에는 직사광이 사라지고 그림자가 약해진다")
	check(sky.sun_at(6, 1).z < dawn.z and sky.sun_at(6, 1).w == 0, "흐린 날에는 직사광 감소")
	check(sky.sun_at(22, 0).is_equal_approx(dawn), "날짜가 바뀌는 순간에도 연속적인 햇빛")
	var clock := Calendar.new()
	check(clock.date_text() == "1년차 · 봄 1일차", "새 달력")
	check(clock.hour == 6.0 and clock.EVENING_START == 570.0, "오전 6시 시작과 저녁 방문 시점 유지")
	for i in 5:
		var edge: float = [180.0, 420.0, 570.0, 720.0, 900.0][i]
		var start: float = [0, 180, 420, 570, 720][i]
		clock.played_seconds = (start + edge) * 0.5
		check(is_equal_approx(clock.hour, [8.0, 12.5, 16.5, 19.0, 21.0][i]), "각 시간대 중간의 조명 시각 " + str(i))
		clock.played_seconds = edge - 0.01
		check(clock.period == i, "시간대 변경 직전 " + str(i))
		clock.played_seconds = edge
		check(clock.period == (i + 1) % 5, "시간대 전환 및 다음 날 아침 " + str(i))
	clock.played_seconds = 899
	check(clock.day == 1, "14분 59초")
	clock.advance(1)
	check(clock.day == 2 and clock.season == "봄", "15분에 날짜 전환")
	clock.advance(SEASON_SECONDS - 1 - clock.played_seconds)
	check(clock.season == "봄" and clock.day == 30, "7시간 29분 59초까지 봄 30일차")
	clock.advance(1)
	for season: String in ["여름", "가을", "겨울"]:
		check(clock.season == season and clock.day == 1 and clock.year == 1, season + " 첫날")
		clock.advance(SEASON_SECONDS)
	check(clock.date_text() == "2년차 · 봄 1일차", "겨울 뒤 다음 해 봄")

	var args := OS.get_cmdline_user_args()
	var path: String = args[0] if not args.is_empty() else "user://test-calendar-%d.dat" % OS.get_process_id()
	var game = MAIN.instantiate()
	# 무음 드라이버에서도 환경음 검증은 실제 MP3 재생 경로를 거친다.
	game.outdoor_audio_enabled = true
	game.save_path = path
	game.legacy_calendar_path = path + ".legacy"
	change_scene_to_node(game)
	await scene_changed
	preload("res://tests/work_fixture.gd").finish_first_greeting(game)
	game.set_process(false)
	check(game.calendar.played_seconds == 0 and game.get_node("HUD/Calendar/%Date").text == "봄 1일차", "저장 없는 실행의 첫 날짜")
	var time: Label = game.get_node("HUD/Calendar/%Time")
	var field: ColorRect = game.get_node("Farm/Weather/Daylight/Field")
	var clock_face: PanelContainer = game.get_node("HUD/Calendar/%Clock")
	var morning: Color = clock_face.get_theme_stylebox("panel").bg_color
	check(not game.get_node("HUD/Calendar/%Moon").visible and game.get_node("HUD/Calendar/%WeatherIcon").visible, "맑은 아침은 날씨 아이콘 표시")
	check(time.text == "아침" and field.visible and field.material.get_shader_parameter("hour") == 6.0, "아침 시간대와 빛 동기화")
	var birds: AudioStreamPlayer = game.get_node("MorningBirds")
	check(birds.playing and birds.stream == preload("res://assets/audio/morning_birds.mp3") and birds.stream.loop, "맑은 첫날 아침부터 새소리 반복 재생")
	game._update_daylight(1.5)
	var bird_rising := birds.volume_linear
	game._update_daylight(1.5)
	check(game.calendar.hour == 6.0 and bird_rising > 0 and bird_rising < birds.volume_linear and is_equal_approx(birds.volume_db, -22.0), "시계가 멈춘 첫인사에도 새소리가 서서히 커진다")
	check_room_ambience(game, birds)
	check(field.get_canvas_layer_node().layer < time.get_canvas_layer_node().layer, "필드 색 보정은 HUD 아래에 표시")
	var first_jingle: AudioStreamPlayer = game.get_node("NewDayJingle")
	check(not first_jingle.playing and first_jingle.stream.resource_path == "res://assets/audio/jingle-new-day.wav", "첫 실행은 조용히 시작하고 날짜 전환 효과음을 연결한다")
	var spring: AudioStreamMP3 = game.get_node("SeasonMusic").stream
	check(spring.resource_path == "res://assets/audio/sunlit_furrows.mp3" and spring.loop and spring.loop_offset == 0.0, "봄에는 Sunlit Furrows를 처음부터 반복 재생")
	await check_clock_input(game)
	check_term_display(game)
	game._process(7.375)
	check(time.text == "아침" and field.material.get_shader_parameter("hour") > 6.0, "시계에 커서를 둔 채 시간대 유지와 햇빛 갱신")
	game._process(0.125)
	check(time.text == "아침" and game.calendar.minute_of_day == 370.0, "내부 시각은 계속 진행")
	hover(Vector2.ZERO)
	game._process(179 - game.calendar.played_seconds)
	check(birds.playing and birds.volume_linear > 0 and birds.volume_linear < bird_rising, "낮이 되기 직전에 새소리가 잦아든다")
	game._process(180 - game.calendar.played_seconds)
	check(not birds.playing, "10시부터 새소리를 멈춘다")
	check(time.text == "낮" and not field.visible, "10시부터 낮 표시와 추가 색 보정 중지")
	check(clock_face.get_theme_stylebox("panel").bg_color != morning, "한낮에는 시계 바탕을 바꾼다")
	game._process(Calendar.AFTERNOON_START - game.calendar.played_seconds)
	check(time.text == "오후", "15시부터 오후 표시")
	game._process(509.75 - game.calendar.played_seconds)
	game._process(0.25)
	check(game.calendar.day == 1 and not first_jingle.playing, "같은 날짜에는 효과음을 재생하지 않는다")
	var next = MAIN.instantiate()
	next.outdoor_audio_enabled = true
	next.save_path = path
	next.legacy_calendar_path = path + ".legacy"
	change_scene_to_node(next)
	await scene_changed
	next.set_process(false)
	check(next.calendar.played_seconds == 510.0, "새 게임 인스턴스가 종료 시점의 시간만 복원")
	time = next.get_node("HUD/Calendar/%Time")
	field = next.get_node("Farm/Weather/Daylight/Field")
	var moon: Label = next.get_node("HUD/Calendar/%Moon")
	var weather_icon: TextureRect = next.get_node("HUD/Calendar/%WeatherIcon")
	var glow: Sprite2D = next.get_node("Farm/FarmView/StarterCabin/WindowGlow")
	check(next.has_node("Farm/Player/Visual/SunShadow") and next.has_node("Farm/FarmView/StarterCabin/SunShadow"), "플레이어와 텐트 원화에 방향 그림자 연결")
	check_resident_shadows(next)
	check(not glow.visible, "해 지기 전에는 텐트 불빛을 숨긴다")
	check(time.text == "오후" and next.get_node("HUD/Calendar").accessibility_description == "오후" and field.visible and is_equal_approx(field.material.get_shader_parameter("hour"), next.calendar.hour), "불러온 시간대와 시각, 빛 즉시 복원")
	var jingle: AudioStreamPlayer = next.get_node("NewDayJingle")
	check(not jingle.playing, "저장을 불러올 때 날짜 전환 효과음을 재생하지 않는다")
	var bag = next.get_node("HUD/Inventory")
	bag.set_inventory_open(true)
	var bgm: AudioStreamPlayer = next.get_node("SeasonMusic")
	var evening := preload("res://assets/audio/velvet_night_in_the_valley.mp3")
	next._process(Calendar.EVENING_START - next.calendar.seconds_today - 1.5)
	check(bgm.stream == spring and bgm.volume_db < -24.0, "해 질 무렵 계절 음악이 잦아든다")
	next._process(1.5)
	check(bgm.stream == evening and evening.loop and bgm.volume_linear < 0.0001, "18시부터 저녁 전용 음악을 작게 시작한다")
	var crickets: AudioStreamPlayer = next.get_node("NightCrickets")
	check(not crickets.playing, "저녁에는 귀뚜라미 소리가 나지 않는다")
	check(time.text == "저녁" and field.material.get_shader_parameter("hour") == 18.0, "18시부터 저녁 표시")
	next._process(Calendar.NIGHT_START - next.calendar.seconds_today)
	check(crickets.playing and crickets.stream.loop and crickets.volume_linear < 0.0001, "밤 시작에 귀뚜라미 반복 재생을 조용히 시작한다")
	check(time.text == "밤" and field.material.get_shader_parameter("hour") == 20.0, "20시부터 밤 표시")
	check(moon.visible and not weather_icon.visible and glow.visible and glow.get_node("Spill").energy > 0, "맑은 밤에는 달과 텐트 불빛을 켠다")
	var forecast := preload("res://config/weather/forecast.tres")
	next.get_node("HUD/Calendar").show_weather(forecast.by_id(&"rain"))
	check(not moon.visible and weather_icon.visible and weather_icon.texture == forecast.by_id(&"rain").icon, "비 오는 밤에는 날씨 표시를 유지한다")
	next.get_node("HUD/Calendar").show_weather(forecast.by_id(&"clear"))
	next._process(1.5)
	var rising := crickets.volume_linear
	next._process(1.5)
	check(rising > 0 and rising < crickets.volume_linear and is_equal_approx(crickets.volume_db, -34.0), "귀뚜라미 소리가 3초 동안 작게 올라온다")
	check(bgm.stream == evening and is_equal_approx(bgm.volume_db, -24.0), "밤에도 저녁 음악과 귀뚜라미 소리를 함께 유지한다")
	check_room_ambience(next, crickets)
	var night_weather: Resource = next.weather
	for night_condition: Resource in forecast.weathers:
		next.weather = night_condition
		next._update_daylight()
		check(crickets.playing == (night_condition.id == &"clear"), "맑은 밤에만 귀뚜라미 재생 · %s" % night_condition.id)
	next.weather = night_weather
	next._update_daylight()
	check(crickets.playing, "다시 맑아지면 귀뚜라미 소리가 돌아온다")
	next._process(Calendar.DAY_SECONDS - next.calendar.seconds_today - 0.5)
	check(crickets.playing and crickets.volume_linear < rising, "날짜 전환 전에 귀뚜라미 소리가 잦아든다")
	check(time.text == "밤" and next.get_node("HUD/Calendar").accessibility_description == "밤", "하루의 마지막 1분")
	next._process(0.5)
	check(time.text == "아침" and field.material.get_shader_parameter("hour") == 6.0, "다음 날 아침으로 전환")
	check(not crickets.playing, "아침 효과음이 나올 때 귀뚜라미 소리는 멈춘다")
	check(bgm.stream == spring and is_equal_approx(bgm.volume_db, -24.0), "아침에는 계절 음악으로 돌아온다")
	var next_birds: AudioStreamPlayer = next.get_node("MorningBirds")
	check(next.weather.id == &"rain" and not next_birds.playing, "비 오는 둘째 날 아침에는 첫 프레임부터 새소리가 없다")
	check(not moon.visible and weather_icon.visible and not glow.visible, "다음 날 아침 달과 텐트 불빛 해제")
	check(not next.get_node("HUD/SeasonNotice").visible, "같은 절기의 일반 날짜 전환은 조용히 처리")
	check(next.calendar.day == 2 and next.calendar.played_seconds == 900 and not next.get_node("HUD/Calendar").visible, "가방에서 남은 시간 경과")
	check(jingle.playing, "가방이 열린 상태에서도 다음 날 효과음을 재생한다")
	jingle.stop()
	next._process(0.0)
	check(not jingle.playing, "날짜가 바뀐 다음 프레임에는 효과음을 다시 재생하지 않는다")
	bag.set_inventory_open(false)

	next._process(15 * Calendar.DAY_SECONDS - next.calendar.played_seconds)
	check(next.get_node("HUD/Calendar/%Term").text == "· 춘분" and not next.get_node("HUD/SeasonNotice").visible, "계절 안의 절기 전환은 오른쪽 위만 갱신")
	next._process(SEASON_SECONDS - 21 - next.calendar.played_seconds)
	var grid = next.grid
	var cell: Vector2i = grid.bed_rect.get_center()
	grid.till(cell)
	grid.plant(cell, "spinach_seed")
	grid.water(cell)
	next._process(20)
	check(grid.growth_stage(cell) == 1 and next.calendar.day == 30, "봄에 누적된 시금치 성장")
	jingle.stop()
	next._process(1)
	check(next.get_node("HUD/Calendar/%Date").text == "여름 1일차", "계절 경계에서 달력 표시 갱신")
	check(jingle.playing, "계절 첫날에도 날짜 전환 효과음을 재생한다")
	var notice: HBoxContainer = next.get_node("HUD/SeasonNotice")
	check(notice.visible and notice.get_node("Name").text == "여름" and notice.get_node("Icon").texture == preload("res://features/ui/season_icons.gd").TEXTURES.summer and next.get_node("HUD/Calendar/%Term").text == "· 입하", "여름에는 계절 아이콘과 이름, 날짜 옆에는 입하 표시")
	check(not paused and notice.mouse_filter == Control.MOUSE_FILTER_IGNORE, "알림은 시간을 멈추거나 입력을 막지 않는다")
	await create_timer(0.4).timeout
	check(notice.visible and is_equal_approx(notice.modulate.a, 1.0) and notice.get_global_rect().end.y < root.get_visible_rect().size.y * 0.35, "화면 상단에만 계절 표시")
	await create_timer(1.8).timeout
	check(not notice.visible and next.get_node("HUD/Calendar/%Term").text == "· 입하", "2초 뒤 계절 연출만 사라짐")
	var summer_player: AudioStreamPlayer = next.get_node("SeasonMusic")
	var summer: AudioStreamMP3 = summer_player.stream
	check(summer.resource_path == "res://assets/audio/morning_on_the_porch.mp3" and summer.loop, "여름 첫날 여름 곡으로 전환하고 반복 재생")
	if AudioServer.get_driver_name() != "Dummy":
		check(summer_player.playing, "여름 첫날 음악 재생 시작")
	var shop = next.get_node("HUD/SeedShop")
	await shop._enter()
	next._process(38.99)
	check(not grid.can_harvest(cell) and next.calendar.season == "여름", "상점에서 기존 작물이 계속 성장")
	next._process(0.011)
	check(grid.can_harvest(cell) and next.calendar.played_seconds > SEASON_SECONDS + 39, "계절 경계를 가로질러 60초에 성숙")
	await shop._leave()
	var help = next.get_node("HUD/Controls")
	next.set_process(true)
	help.open_help()
	var at_pause: float = next.calendar.played_seconds
	await process_frame
	await process_frame
	check(paused and next.calendar.played_seconds == at_pause, "도움말 전체 정지")
	help.close_help()
	await process_frame
	await process_frame
	check(next.calendar.played_seconds > at_pause, "도움말 종료 후 시간 재개")
	next.set_process(false)
	next._process(0.125)
	var before_quit: float = next.calendar.played_seconds
	unload_current_scene()
	await process_frame
	var restored := preload("res://game/game_save.gd").new().read(path)
	check(restored.get("played") == before_quit, "종료 시 마지막 자동저장 이후의 소수 초까지 보존")
	var resumed = MAIN.instantiate()
	resumed.outdoor_audio_enabled = true
	resumed.save_path = path
	resumed.legacy_calendar_path = path + ".legacy"
	change_scene_to_node(resumed)
	await scene_changed
	resumed.set_process(false)
	var restored_birds: AudioStreamPlayer = resumed.get_node("MorningBirds")
	check(restored_birds.playing == (resumed.weather.id == &"clear"), "아침 저장 복원 직후 오늘 날씨에 맞춰 새소리 재생")
	var saved_weather: Resource = resumed.weather
	for condition: Resource in forecast.weathers:
		resumed.weather = condition
		resumed._update_daylight()
		check(restored_birds.playing == (condition.id == &"clear"), "맑은 아침에만 새소리 재생 · %s" % condition.id)
	resumed.weather = saved_weather
	resumed._update_daylight()
	var music: AudioStreamPlayer = resumed.get_node("SeasonMusic")
	check(resumed.calendar.season_id == "summer" and music.stream == summer, "여름에 재개하면 여름 곡 선택")
	if AudioServer.get_driver_name() != "Dummy":
		check(music.playing, "여름 저장 복원 직후 음악 재생")
	var expected_tracks := {
		"autumn": preload("res://assets/audio/sunlight_on_the_furrows_autumn.mp3"),
		"winter": preload("res://assets/audio/fireside_carol.mp3"),
	}
	for season_id: String in ["autumn", "winter"]:
		resumed.calendar.advance(Calendar.DAY_SECONDS * Calendar.DAYS_PER_SEASON)
		var track: AudioStreamMP3 = expected_tracks[season_id]
		check(resumed.calendar.season_id == season_id and music.stream == track and track.loop, "계절 전환 시 전용 곡 반복 재생 · " + season_id)
		if AudioServer.get_driver_name() != "Dummy":
			check(music.playing, "계절 전환 직후 음악 재생 · " + season_id)
		resumed = MAIN.instantiate()
		resumed.save_path = path
		resumed.legacy_calendar_path = path + ".legacy"
		change_scene_to_node(resumed)
		await scene_changed
		resumed.set_process(false)
		music = resumed.get_node("SeasonMusic")
		check(resumed.calendar.season_id == season_id and music.stream == track, "저장 복원 시 제철 곡 선택 · " + season_id)
		var seasonal_seed := "autumn_radish_seed" if season_id == "autumn" else "bomdong_seed"
		check(resumed.inventory.purchase_lock_reason(seasonal_seed).is_empty() and resumed.inventory.purchase_lock_reason("cucumber_seed").contains("여름에만 판매"), "저장 복원 직후 제철 씨앗만 구매 · " + season_id)
		if AudioServer.get_driver_name() != "Dummy":
			check(music.playing, "저장 복원 직후 음악 재생 · " + season_id)
	resumed.calendar.advance(Calendar.DAY_SECONDS * Calendar.DAYS_PER_SEASON)
	check(resumed.calendar.year == 2 and resumed.calendar.season_id == "spring" and music.stream == spring, "다음 해 봄 배경음악으로 전환")
	if AudioServer.get_driver_name() != "Dummy":
		check(music.playing, "다음 해 봄 음악 재생")
	unload_current_scene()
	await process_frame
	# 이전 규칙에서 누적 20시간은 여름 첫날이었다.
	var save := preload("res://game/game_save.gd").new()
	save.path = path
	restored.played = 20.0 * 3600
	check(save.write(restored), "이전 달력의 여름 저장 준비")
	var existing = MAIN.instantiate()
	existing.save_path = path
	existing.legacy_calendar_path = path + ".legacy"
	change_scene_to_node(existing)
	await scene_changed
	existing.set_process(false)
	check(existing.calendar.played_seconds == restored.played and existing.calendar.year == 1 and existing.get_node("HUD/Calendar/%Date").text == "가을 21일차", "기존 저장의 누적 시간을 30일제 달력으로 환산")
	check(not existing.get_node("HUD/SeasonNotice").visible, "저장 복원 시 계절 연출 생략")
	check(existing.calendar.term == "한로" and existing.get_node("HUD/Calendar/%Term").text == "· 한로", "기존 저장에서 절기와 필드 표시 복원")
	check(existing.grid.season_id == "autumn" and existing.grid.can_harvest(cell), "변경된 계절로 복원하고 익은 작물 보존")
	var exit_birds: AudioStreamPlayer = existing.get_node("MorningBirds")
	existing.weather = forecast.by_id(&"clear")
	existing._update_daylight()
	check(exit_birds.playing == (AudioServer.get_driver_name() != "Dummy"), "출력 장치가 있을 때만 아침 환경음 자동 시작")
	existing.outdoor_audio_enabled = true
	existing._update_daylight()
	check(exit_birds.playing, "새소리가 재생 중인 상태에서 씬 종료")
	var playback: WeakRef = weakref(exit_birds.get_stream_playback())
	unload_current_scene()
	# stop 직후에도 오디오 믹서가 다음 처리 주기까지 재생 객체를 참조할 수 있다.
	var deadline := Time.get_ticks_msec() + 1000
	while playback.get_ref() != null and Time.get_ticks_msec() < deadline:
		await process_frame
	check(playback.get_ref() == null, "씬 종료 후 아침 새소리 재생 객체 해제")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".bak")
	print("달력·저장·재배 검증 %d개, 실패 %d개" % [checks, failures])
	quit(1 if failures else 0)
