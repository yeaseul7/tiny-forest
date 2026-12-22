extends SceneTree
# 구버전 농장의 목공 요령과 상점 첫 주문이 독립적으로 진행되는지 검증한다.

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

func check_portrait(game: Node, mood: int) -> void:
	var portrait: AtlasTexture = game.get_node("FirstGreeting/Dialogue/Portrait").texture as AtlasTexture
	check(portrait != null and portrait.atlas == GREETING.WOODY_PORTRAITS and portrait.region == Rect2(128 * mood, 0, 128, 133), "우디 대사에 맞는 표정 한 칸 표시 · " + speech(game))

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
	check(heard.size() <= 3, "한 번의 대화는 세 페이지 이내")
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

	game._open_headman_conversation(false)
	await process_frame
	var heard := await listen(game)
	check(heard.size() == 1 and not heard[0].contains("우디"), "옛 농장도 이장님 재소개 없음")
	check(not greeting.can_offer_shop_order(inv) and not woody_marker(game), "이장님 대화 후 주문과 우디 느낌표 없음")
	check(not str(tasks(game)).contains("우디"), "우디 소개 패널 없음")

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
	var woodcutter = game.get_node("Farm/FarmView/Woody")
	await create_timer(0.4).timeout
	var motion: ShaderMaterial = woodcutter._pose.material
	check(motion != null and float(motion.get_shader_parameter(&"phase")) > 0.0 and not woodcutter.is_acting(), "마당에서 장작 패기를 멈추고 대화 동작을 이어 간다")
	check(speech(game).begins_with("응? 새로 왔구나"), "우디 첫 만남 대사")
	check_portrait(game, GREETING.WoodyMood.HAPPY)
	heard = await listen(game)
	var hatchet_steps := [
		"손도끼엔 나뭇가지 2개랑 돌멩이 2개가 필요해. 풀밭에서 주워 와.",
		"목조 제작대를 열고 ‘도구’에서 손도끼를 골라 만들어 봐.",
	]
	check(heard.size() == 3 and heard.slice(1) == hatchet_steps, "첫 만남에서 재료와 제작대 메뉴를 안내")
	check(greeting.woody == GREETING.Woody.MET and not greeting.talking_to_woody and not player.menu_or_dialogue_open, "대화를 마치면 조작 복귀")
	check(woodcutter._pose.material == null and woodcutter._talk_motion == null, "대화가 끝나면 마당의 대화 동작을 정리한다")
	check(tasks(game).has("손도끼 제작") and not woody_marker(game), "다음 할 일은 손도끼 제작")

	game._open_woody_conversation()
	await process_frame
	heard = await listen(game)
	check(heard == hatchet_steps, "손도끼가 없으면 재료와 제작 방법을 다시 안내")
	check(greeting.woody == GREETING.Woody.MET, "손도끼 전에는 다음 단계로 넘어가지 않음")

	inv.add_item("axe", 1)
	game._update_headman_marker()
	check(tasks(game).has("우디와 손도끼 이야기하기") and woody_marker(game), "손도끼를 얻으면 우디에게 보여 주기")
	game._open_woody_conversation()
	await process_frame
	check_portrait(game, GREETING.WoodyMood.SURPRISED)
	heard = await listen(game)
	check(heard[0].begins_with("오, 벌써 손도끼가 있네") and heard[-1].contains("필요한 만큼만"), "작은 나무와 필요한 만큼 베기 요령")
	check(greeting.woody == GREETING.Woody.AXE and tasks(game).has("손도끼로 나무 베기"), "다음 할 일은 나무 베기")

	inv.progression.record_action("chop", "young_tree", "axe")
	game._update_headman_marker()
	check(tasks(game).has("우디와 벌목 이야기하기") and woody_marker(game), "나무를 베면 우디와 벌목 이야기하기")
	game._open_woody_conversation()
	await process_frame
	check_portrait(game, GREETING.WoodyMood.HAPPY)
	heard = await listen(game)
	check(heard == [GREETING.WOODY_PRAISE] and not woody_marker(game), "벌목 칭찬으로 대화 종료")
	inv.add_item("wood", 5)
	var wallet: int = inv.money
	var wood: int = inv.quantity("wood")
	check(game._save_game(), "우디 진행 저장")
	await close_farm()
	var save := preload("res://game/game_save.gd").new()
	save.path = path
	for stage in [3, 4, 4]:
		var legacy: Dictionary = save.read(path)
		legacy["shop_wood_request"] = stage
		check(save.write(legacy), "이전 수리 의뢰 저장 준비")
		game = await open_farm()
		greeting = game.get_node("FirstGreeting")
		inv = game.inventory
		check(greeting.woody == GREETING.Woody.WOOD and inv.progression.learned.has("recipe_fertilizer"), "우디 진행 및 제작법 복원")
		game._open_woody_conversation()
		await process_frame
		heard = await listen(game)
		check(heard.size() == 1 and heard[0] in GREETING.WOODY_DAILY_LINES + [game.life.Lines["woody.chop"]], "이전 수리 의뢰가 있어도 첫 벌목 반응 또는 일상 대화")
		check(inv.quantity("wood") == wood and inv.money == wallet + (75 if stage == 4 else 0), "목재 보존, 납품 완료 사례는 한 번만 정산")
		check(game._save_game() and not save.read(path).has("shop_wood_request"), "수리 의뢰 상태 제거")
		await close_farm()
	game = await open_farm()
	greeting = game.get_node("FirstGreeting")

	# 이미 나무를 벤 농부는 첫 만남에서 바로 목재 이야기로 넘어간다.
	greeting.woody = GREETING.Woody.INTRODUCED
	game._open_woody_conversation()
	await process_frame
	heard = await listen(game)
	check(heard.has("벌써 나무도 베어 봤구나? 손이 제법 야무진데.") and not heard.any(func(line): return line.contains("목조 제작대를 열고")), "나무를 벤 농부는 손도끼 단계 건너뜀")
	check(greeting.woody == GREETING.Woody.WOOD, "건너뛰어도 요령을 모두 들은 상태")
	await close_farm()

	for file in [path, path + ".bak", path + ".tmp", path + ".legacy"]:
		DirAccess.remove_absolute(file)
	print("우디 요령 검사 %d개, 실패 %d개" % [checks, failures])
	quit(1 if failures > 0 else 0)
