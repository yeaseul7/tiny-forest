extends SceneTree
# 시금치를 기다리는 동안 이장님이 우디를 소개하고, 우디가 손도끼 → 작은 나무 → 목재 쓰임새 순으로 요령을 알려 주는지 검증한다.

const MAIN := preload("res://game/main.tscn")
const GREETING := preload("res://features/greeting/first_greeting.gd")
var checks := 0
var failures := 0
var path := OS.get_temp_dir().path_join("woody-lessons-%d.save" % OS.get_process_id())

func _initialize() -> void:
	preload("res://config/farm_weeds.tres").set("chance_percent", 0)
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func open_farm() -> Node:
	var game := MAIN.instantiate()
	game.save_path = path
	game.legacy_calendar_path = path + ".legacy"
	change_scene_to_node(game)
	await scene_changed
	return game

func close_farm() -> void:
	unload_current_scene()
	await process_frame

func key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event, true)

func speech(game: Node) -> String:
	return game.get_node("FirstGreeting/Dialogue/Speech").get_parsed_text()

func tasks(game: Node) -> Array:
	var result := []
	for row in game.active_request.get_node("Content").get_children():
		if row is HBoxContainer and row.is_visible_in_tree():
			result.append(row.get_node("Body/Goal").text)
	return result

## 대화를 끝까지 넘기며 들은 대사를 모은다.
func listen(game: Node) -> Array[String]:
	var heard: Array[String] = []
	for i in 12:
		if not game.get_node("FirstGreeting/Dialogue").visible:
			break
		heard.append(speech(game))
		key(KEY_SPACE)
		await process_frame
	return heard

func woody_marker(game: Node) -> bool:
	return game.get_node("Farm/FarmView").find_child("Woody", true, false).get_node("RequestMarker").visible

func prepare_spinach_request() -> void:
	var game = await open_farm()
	check(game._save_game(), "새 농장 저장")
	await close_farm()
	var save := preload("res://game/game_save.gd").new()
	save.path = path
	var data: Dictionary = save.read(path)
	data.erase("first_greeting")
	data.erase("resident_visits")
	data["player_name"] = "나리"
	data["feast_request"] = GREETING.Feast.ACTIVE
	check(save.write(data), "시금치 의뢰를 받은 농장 준비")

func run() -> void:
	await prepare_spinach_request()
	var game = await open_farm()
	var greeting = game.get_node("FirstGreeting")
	var inv = game.inventory
	var grid = game.grid
	var player = game.get_node("Farm/Player")
	var placement = game.get_node("StructurePlacement")
	check(greeting.has_woody and greeting.woody == GREETING.Woody.NONE and not tasks(game).any(func(task): return task.contains("우디")), "소개 전에는 우디 할 일이 없음")

	# 시금치를 기다리는 중 이장님께 말을 걸면 우디를 소개한다.
	game._open_headman_conversation(false)
	await process_frame
	var heard := await listen(game)
	check(heard[0].begins_with("시금치는 다 거뒀나?") and heard.any(func(line): return line.contains("우디라고 하지")), "시금치 안내 뒤 우디 소개")
	check(greeting.woody == GREETING.Woody.INTRODUCED and greeting.feast == GREETING.Feast.ACTIVE, "소개를 들어도 시금치 의뢰는 유지")
	var place: String = GREETING.woody_place(grid)
	check(place == "밭 북동쪽", "새 농장의 목공소는 시작 밭 북동쪽")
	check(tasks(game).has("목수 우디 찾아가기\n%s 목공소" % place) and (tasks(game).has("이장님 댁에 시금치 전달") or tasks(game).has("이장님께 시금치 전달")), "의뢰 패널에 시금치와 우디 찾아가기를 함께 표시")
	check(woody_marker(game), "우디 머리 위에 느낌표")
	game._open_headman_conversation(false)
	await process_frame
	heard = await listen(game)
	check(not heard.any(func(line): return line.contains("우디라고 하지")), "우디 소개는 한 번만")

	# 우디 근처에서 Space로 말을 걸 수 있고, 멀리서는 걸 수 없다.
	player.position = grid.woody_foot + Vector2.DOWN * grid.tile_size
	check(placement.resident_in_talk_range() == &"woody", "우디 1칸 앞에서 대화 가능")
	grid.woody_indoors = true
	check(placement.resident_in_talk_range() != &"woody", "비가 와 집에 들어간 우디와는 대화 불가")
	grid.woody_indoors = false
	player.position = grid.woody_foot + Vector2.DOWN * grid.tile_size * 3
	check(placement.resident_in_talk_range() != &"woody", "3칸 밖에서는 대화 불가")
	player.position = grid.woody_foot + Vector2.DOWN * grid.tile_size

	var space := InputEventAction.new()
	space.action = &"use_tool"
	space.pressed = true
	game._unhandled_input(space)
	await process_frame
	check(greeting.talking_to_woody and game.get_node("FirstGreeting/Dialogue/Nameplate/Speaker").text == "우디", "Space로 우디와 대화 시작")
	check(speech(game).begins_with("응? 네가 새로 이사 왔다는"), "우디 첫 만남 대사")
	heard = await listen(game)
	check(heard[-1].contains("손도끼부터 하나 만들어"), "손도끼 제작 권유로 마무리")
	check(greeting.woody == GREETING.Woody.MET and not greeting.talking_to_woody and not player.menu_or_dialogue_open, "대화를 마치면 조작 복귀")
	check(tasks(game).has("손도끼 제작") and not woody_marker(game), "다음 할 일은 손도끼 제작")
	check(greeting._wood_request_line(2).contains("우디에게 수리를 부탁"), "우디를 만난 뒤 상점 주인의 작업대 대사 변경")
	check(not greeting._wood_request_line(3).contains("배우셨다면서요"), "베는 요령을 듣기 전에는 배웠다고 하지 않음")

	game._open_woody_conversation()
	await process_frame
	heard = await listen(game)
	check(heard == ["손도끼는 나뭇가지 두 개랑 돌멩이 두 개면 제작대에서 만들 수 있어."], "손도끼가 없으면 재료만 다시 알려 줌")
	check(greeting.woody == GREETING.Woody.MET, "손도끼 전에는 다음 단계로 넘어가지 않음")

	inv.add_item("axe", 1)
	game._update_headman_marker()
	check(tasks(game).has("우디에게 손도끼 보여 주기") and woody_marker(game), "손도끼를 얻으면 우디에게 보여 주기")
	game._open_woody_conversation()
	await process_frame
	heard = await listen(game)
	check(heard[0].begins_with("오, 벌써 만들었네") and heard[-1].contains("필요한 만큼만"), "작은 나무와 필요한 만큼 베기 요령")
	check(greeting.woody == GREETING.Woody.AXE and tasks(game).has("손도끼로 나무 베기"), "다음 할 일은 나무 베기")
	check(greeting._wood_request_line(3).contains("배우셨다면서요"), "베는 요령을 들은 뒤 상점 주인 대사 변경")

	inv.progression.record_action("chop", "young_tree", "axe")
	game._update_headman_marker()
	check(tasks(game).has("우디에게 목재 보여 주기") and woody_marker(game), "나무를 베면 우디에게 목재 보여 주기")
	game._open_woody_conversation()
	await process_frame
	heard = await listen(game)
	check(heard[0].begins_with("제법인데?") and heard[-1].contains("가게 작업대"), "목재 쓰임새와 상점 작업대 복선")
	check(greeting.woody == GREETING.Woody.WOOD and not tasks(game).has("우디에게 목재 보여 주기") and not woody_marker(game), "요령을 다 들으면 우디 할 일 정리")
	check(inv.progression.level("logging") == 1, "우디 대화만으로 숙련도가 오르지 않음")

	game._open_woody_conversation()
	await process_frame
	heard = await listen(game)
	check(heard == ["필요한 게 생기면 언제든 말해. 같이 만들어 보자."], "이후에는 평소 인사")

	check(game._save_game(), "우디 진행 저장")
	await close_farm()
	game = await open_farm()
	greeting = game.get_node("FirstGreeting")
	inv = game.inventory
	check(greeting.woody == GREETING.Woody.WOOD and greeting.feast == GREETING.Feast.ACTIVE, "재접속해도 우디 진행 복원")

	# 상점에 목재를 전달한 뒤에는 수리 이야기를 한 번 한다.
	inv.credit_request_rewards({GREETING.ShopOrder.WOOD_MISSION: 10} as Dictionary[String, int])
	check(greeting.woody_has_news(inv), "목재 전달 뒤 우디에게 새 이야기")
	game._open_woody_conversation()
	await process_frame
	heard = await listen(game)
	check(heard.size() == 3 and heard[0].begins_with("이 목재 네가 구한 거라며?"), "작업대 수리 이야기")
	check(greeting.woody_repair_remarked and not greeting.woody_has_news(inv), "수리 이야기는 한 번만")

	# 이미 나무를 벤 농부는 첫 만남에서 바로 목재 이야기로 넘어간다.
	greeting.woody = GREETING.Woody.INTRODUCED
	game._open_woody_conversation()
	await process_frame
	heard = await listen(game)
	check(heard.has("벌써 나무도 베어 봤구나? 손이 제법 야무진데.") and not heard.any(func(line): return line.contains("손도끼부터")), "나무를 벤 농부는 손도끼 단계 건너뜀")
	check(greeting.woody == GREETING.Woody.WOOD, "건너뛰어도 요령을 모두 들은 상태")
	await close_farm()

	for file in [path, path + ".bak", path + ".tmp", path + ".legacy"]:
		DirAccess.remove_absolute(file)
	print("우디 요령 검사 %d개, 실패 %d개" % [checks, failures])
	quit(1 if failures > 0 else 0)
