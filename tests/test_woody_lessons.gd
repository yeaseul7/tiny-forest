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

	# 시금치를 기다리는 중 이장님께 말을 걸면 우디를 소개한다.
	game._open_headman_conversation(false)
	await process_frame
	var heard := await listen(game)
	check(heard == ["시금치를 거두는 건 어렵지 않다네. 다 자라면 맨손으로 따 보게나.", "마을 위쪽에 우디라는 목수가 살고 있다네.", "가면 도움이 될걸세 한번 들러 보게."], "시금치 안내 뒤 우디 소개 두 문장")
	check(greeting.woody == GREETING.Woody.INTRODUCED and greeting.feast == GREETING.Feast.ACTIVE, "소개를 들어도 시금치 의뢰는 유지")
	var place: String = GREETING.woody_place(grid)
	check(place == "밭 북동쪽", "새 농장의 목공소는 시작 밭 북동쪽")
	check(tasks(game).has("목수 우디 찾아가기\n%s 목공소" % place) and tasks(game).any(func(task): return task.begins_with("시금치 수확하기")), "의뢰 패널에 시금치와 우디 찾아가기를 함께 표시")
	check(woody_marker(game), "우디 머리 위에 느낌표")
	game._open_headman_conversation(false)
	await process_frame
	heard = await listen(game)
	check(heard == ["시금치를 거두는 건 어렵지 않다네. 다 자라면 맨손으로 따 보게나."], "우디 소개는 한 번만")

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
		"목조 제작대를 열고 ‘벌목 도구’에서 손도끼를 골라 만들어 봐.",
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
	key(KEY_SPACE)
	await process_frame
	check_portrait(game, GREETING.WoodyMood.WORRIED)
	greeting.get_node("%SkipOffer").pressed.emit()
	check_portrait(game, GREETING.WoodyMood.NEUTRAL)
	check(greeting.get_node("%DeclineOffer").is_visible_in_tree() and greeting.shop_order.wood == GREETING.ShopOrder.Wood.NONE, "우디의 수리 의뢰 대사만 건너뜀")
	greeting.get_node("%DeclineOffer").pressed.emit()
	check(not greeting.talking_to_woody and greeting.shop_order.wood == GREETING.ShopOrder.Wood.NONE, "평상 수리 의뢰 거절은 수락 상태를 바꾸지 않음")
	game._open_woody_conversation()
	await process_frame
	heard = await listen(game)
	check(heard[0].begins_with("제법인데?") and heard[1] == "마을회관 평상이 부러졌더라. 잔치 전에 고쳐야겠어.", "목재 쓰임새와 마을회관 평상 수리 이야기")
	check(heard[-1] == "목재를 구해다줄래? 5개가 모이면 나한테 가져다줘." and tasks(game).has("우디에게 목재 가져가기 0/5"), "수락 대사와 의뢰 패널에서 목재 5개 안내")
	check(greeting.woody == GREETING.Woody.WOOD and not tasks(game).has("우디와 벌목 이야기하기") and not woody_marker(game), "요령을 다 들으면 우디 할 일 정리")
	check(inv.progression.level("logging") == 1, "우디 대화만으로 숙련도가 오르지 않음")

	game._open_woody_conversation()
	await process_frame
	heard = await listen(game)
	check(heard == ["목재가 5개 모이면 나한테 가져다줘."], "목재가 부족하면 필요한 수량과 납품 대상 안내")

	check(game._save_game(), "우디 진행 저장")
	await close_farm()
	var save := preload("res://game/game_save.gd").new()
	save.path = path
	var legacy: Dictionary = save.read(path)
	legacy["shop_wood_request"] = GREETING.ShopOrder.Wood.ACCEPTED
	check(save.write(legacy), "예전 상점 목재 납품 의뢰가 진행 중인 저장 준비")
	game = await open_farm()
	greeting = game.get_node("FirstGreeting")
	inv = game.inventory
	check(greeting.woody == GREETING.Woody.WOOD and greeting.feast == GREETING.Feast.ACTIVE, "재접속해도 우디 진행 복원")

	# 우디에게 납품하고, 다른 게임 세션에서 상점을 찾아가 사례를 받는다.
	var order = greeting.shop_order
	check(order.woody_active(), "예전 상점 목재 납품을 우디에게 이어서 진행")
	inv.add_item("wood", 5)
	var wallet: int = inv.money
	game._open_woody_conversation()
	await process_frame
	heard = await listen(game)
	check(heard == ["고마워! 이제 수리할 수 있겠어!"], "납품하면 평상을 수리할 수 있다는 감사 인사")
	check(order.repair_payment_pending(inv) and inv.quantity("wood") == 0 and inv.money == wallet, "우디 납품으로 수리 완료, 사례는 상점에서 지급")
	check(game._save_game(), "우디에게 납품하고 사례 받기 전 저장")
	await close_farm()
	game = await open_farm()
	greeting = game.get_node("FirstGreeting")
	inv = game.inventory
	order = greeting.shop_order
	var shop = game.get_node("HUD/SeedShop")
	order.season = "spring"
	order.accepted = true
	await shop._enter("나리")
	check(shop.get_node("%Speech").text.contains("때를 잘 맞추면") and not shop.get_node("%DeliverOrder").is_visible_in_tree(), "수리 보상을 받아도 준비 중인 제철 주문의 대사만 표시")
	check(order.wood_delivered(inv) and inv.money == wallet + 75, "상점 카운터에서 수리 사례 75원")
	await shop._close(0.0)
	await shop._enter("나리")
	check(inv.money == wallet + 75, "재방문해도 수리 사례 중복 지급 없음")
	await shop._close(0.0)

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
