extends SceneTree

const MAIN := preload("res://game/main.tscn")
const FORECAST := preload("res://config/weather/forecast.tres")
const SeasonCatalog := preload("res://config/season_catalog.gd")
const DAYS_PER_SEASON := 30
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

func run() -> void:
	var ids: Array[StringName] = []
	for weather: Resource in FORECAST.weathers:
		ids.append(weather.id)
	check(ids == [&"clear", &"rain", &"thunderstorm", &"drought", &"typhoon", &"snow"], "날씨 6종")
	check(FORECAST.weather_on(0, "spring").id == &"clear" and FORECAST.weather_on(1, "spring").id == &"rain", "첫해 봄 1일차 맑음, 2일차 비")

	var only := {&"drought": "summer", &"typhoon": "autumn", &"snow": "winter"}
	var seen := {}
	var deterministic := true
	for day in 1200:
		var season := SeasonCatalog.id_at(day / DAYS_PER_SEASON)
		var weather: Resource = FORECAST.weather_on(day, season)
		deterministic = deterministic and weather == FORECAST.weather_on(day, season)
		seen[weather.id] = int(seen.get(weather.id, 0)) + 1
		if only.has(weather.id):
			check(only[weather.id] == season, "%s는 %s에만 온다 (%d일)" % [weather.id, only[weather.id], day])
		if season == "winter":
			check(weather.id in [&"clear", &"snow"], "겨울에는 맑음과 눈만 (%d일)" % day)
	check(deterministic, "같은 날짜는 항상 같은 날씨")
	for id in ids:
		check(seen.has(id), "10년 동안 %s가 한 번 이상 나온다" % id)

	var path := "user://test-weather-%d.dat" % OS.get_process_id()
	var game = MAIN.instantiate()
	game.save_path = path
	game.legacy_calendar_path = path + ".legacy"
	change_scene_to_node(game)
	await scene_changed
	preload("res://tests/work_fixture.gd").finish_first_greeting(game)
	game.set_process(false)
	var icon: TextureRect = game.get_node("HUD/Calendar/%WeatherIcon")
	var view = game.get_node("Farm/Weather")
	check(icon.texture == FORECAST.by_id(&"clear").icon and view.get_node("Sky").get_child_count() == 0, "첫날 맑음 아이콘과 연출 없음")
	game._process(900)
	check(game.calendar.day == 2 and icon.texture == FORECAST.by_id(&"rain").icon, "날짜가 바뀌면 오늘 날씨 아이콘 갱신")
	check(view.get_node("Sky").get_child_count() == 2 and view.get_node("Tint").color == FORECAST.by_id(&"rain").tint, "비 파티클 두 층과 색조")
	check(view.cracked_cells().is_empty(), "비 오는 날에는 밭 갈라짐 없음")

	var grid = game.grid
	view.present(FORECAST.by_id(&"drought"))
	var cell: Vector2i = grid.bed_rect.get_center()
	check(view.cracked_cells().has(cell) and view.cracked_cells().size() == grid.bed_rect.get_area(), "가뭄에는 빈 농지 전체가 갈라진다")
	grid.till(cell)
	grid.water(cell)
	check(not view.cracked_cells().has(cell), "물 준 칸은 갈라짐을 덮지 않는다")
	var planted := cell + Vector2i.RIGHT
	grid.till(planted)
	grid.plant(planted, "spinach_seed")
	check(not view.cracked_cells().has(planted), "파종한 칸은 갈라짐을 덮지 않는다")
	check(grid.is_watered(cell) and not grid.is_watered(planted), "날씨 연출은 농사 상태를 바꾸지 않는다")
	view.present(FORECAST.by_id(&"clear"))
	check(view.cracked_cells().is_empty() and view.get_node("Sky").get_child_count() == 0 and view.get_node("Tint").color == Color.WHITE, "맑음으로 돌아오면 연출 정리")

	game.queue_free()
	for file in [path, path + ".legacy"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	print("test_weather: %d/%d" % [checks - failures, checks])
	quit(1 if failures else 0)
