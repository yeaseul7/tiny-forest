extends SceneTree

## 비·뇌우·태풍에는 의뢰 없이 집 앞에 나와 있는 주민만 집에 들어간다. 의뢰 중인 주민은 밖에 남는다.
const MAIN := preload("res://game/main.tscn")
const FORECAST := preload("res://config/weather/forecast.tres")
const Greeting := preload("res://features/greeting/first_greeting.gd")
const Visit := preload("res://features/greeting/resident_visit.gd")
var failures := 0
var checks := 0
var path := OS.get_temp_dir().path_join("test-rain-shelter-%d.dat" % OS.get_process_id())

func _initialize() -> void:
	preload("res://config/farm_weeds.tres").set("chance_percent", 0)
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func open_farm() -> Node:
	var game = MAIN.instantiate()
	game.save_path = path
	game.legacy_calendar_path = path + ".legacy"
	change_scene_to_node(game)
	await scene_changed
	game.set_process(false)
	return game

func run() -> void:
	var sheltering: Array[StringName] = []
	for weather: Resource in FORECAST.weathers:
		if weather.shelters_residents:
			sheltering.append(weather.id)
	check(sheltering == [&"rain", &"thunderstorm", &"typhoon"], "비·뇌우·태풍에만 주민이 집에 머문다")

	var game = await open_farm()
	preload("res://tests/work_fixture.gd").finish_first_greeting(game)
	var grid = game.grid
	var headman: Node2D = game.get_node("Farm/Headman")
	var visitor: Node = headman.get_node("Visit")
	var woody: Node2D = game.get_node("Farm/FarmView").get_node_or_null("Woody")
	check(woody != null and woody.visible and not grid.woody_indoors, "맑은 첫날 우디는 집 앞")
	var gate: Vector2 = grid.woody_foot + Vector2.DOWN * grid.tile_size
	check(not grid.walk_to(gate, grid.woody_foot).is_equal_approx(grid.woody_foot), "집 앞에 선 우디 자리는 지나갈 수 없다")

	# 첫인사 후 귀가와 별개로 밭에서 의뢰를 기다리는 상황을 설정한다.
	visitor.wait_at_field(headman.position)
	# 둘째 날은 비가 온다. 실제 날짜 변경으로 날씨를 바꾼다.
	game._process(900)
	check(game.weather.id == &"rain", "둘째 날 비")
	check(not woody.visible and grid.woody_indoors, "비가 오면 할 일 없는 우디는 집 안에 들어가 보이지 않는다")
	check(grid.walk_to(gate, grid.woody_foot).is_equal_approx(grid.woody_foot), "우디가 집 안에 있으면 문 앞 자리를 지나갈 수 있다")
	check(visitor.place == Visit.Place.FARM and headman.visible, "의뢰를 기다리는 이장님은 비가 와도 밭에 남는다")

	var greeting = game.get_node("FirstGreeting")
	greeting.woody = Greeting.Woody.INTRODUCED
	check(not game.get_node("Farm/FarmView").shopkeeper.visible, "상점 주인은 비 오는 날에도 상점에서 주문을 받는다")

	check(game._save_game(), "비 오는 날 저장")
	await preload("res://tests/work_fixture.gd").finish_scene(game)
	game = await open_farm()
	woody = game.get_node("Farm/FarmView").get_node_or_null("Woody")
	check(game.weather.id == &"rain" and not woody.visible and game.grid.woody_indoors, "비 오는 날 다시 열어도 우디는 집 안")
	var kennel_dog := game.get_node("Farm/FarmView/DogHouse/Poppy")
	var yard_dog := game.get_node("Farm/FarmView/GrandmotherDog")
	check(kennel_dog.visible and not yard_dog.visible, "비 오는 날 불러오면 뽀삐는 개집 안")

	# 날짜를 넘겨 비가 그친 날을 찾는다.
	for day in 30:
		if not game.weather.shelters_residents:
			break
		game._process(900)
	check(not game.weather.shelters_residents and woody.visible and not game.grid.woody_indoors, "비가 그치면 우디가 집 앞에 다시 선다")
	check(not kennel_dog.visible and yard_dog.visible, "비가 그치면 뽀삐가 물그릇 옆으로 복귀")
	for weather: Resource in FORECAST.weathers:
		game.weather = weather
		game._update_dog_location()
		check(kennel_dog.visible == weather.shelters_residents and yard_dog.visible != kennel_dog.visible, "날씨별 뽀삐 위치 · " + str(weather.id))

	await preload("res://tests/work_fixture.gd").finish_scene(game)
	for file in [path, path + ".bak", path + ".legacy"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	print("test_rain_shelter: %d/%d" % [checks - failures, checks])
	quit(1 if failures else 0)
