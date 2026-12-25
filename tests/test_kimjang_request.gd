extends SceneTree
# 쪽파 수확으로 승급하고 김장 납품으로 돈을 받는 독립 경로를 검증한다.

const MAIN := preload("res://game/main.tscn")
const GREETING := preload("res://features/greeting/first_greeting.gd")
var checks := 0
var failures := 0
var path := OS.get_temp_dir().path_join("kimjang-%d.save" % OS.get_process_id())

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
			result.append([row.get_node("Body/Goal").text, row.get_node("Mark/Check").is_visible_in_tree()])
	return result

func talk(game: Node) -> void:
	game._open_headman_conversation(false)
	await process_frame

func finish_talk(game: Node) -> void:
	for i in 6:
		if not game.get_node("FirstGreeting/Dialogue").visible:
			return
		key(KEY_SPACE)
		await process_frame

func prepare_level_three() -> void:
	var game = await open_farm()
	check(game._save_game(), "새 농장 저장")
	await close_farm()
	var save := preload("res://game/game_save.gd").new()
	save.path = path
	var data: Dictionary = save.read(path)
	data.erase("first_greeting")
	data.erase("resident_visits")
	data["player_name"] = "나리"
	data["feast_request"] = GREETING.Feast.DELIVERED
	data["fertilizer_lesson"] = GREETING.Lesson.COMPLETE
	data.inventory.progression.levels["farming"] = 3
	data.inventory.progression.farming_xp = 3576
	data["headman_remarks"] = ["fertilizer", "farming_level_3"]
	check(save.write(data), "비료를 제작해 본 농사 Lv.3 농장 준비")

func check_quality_payments() -> void:
	const EXPECTED := [200, 235, 265, 300, 330, 365, 400]
	for rare in EXPECTED.size():
		var inv := preload("res://features/inventory/inventory.gd").new(preload("res://config/initial_inventory.tres"))
		var greeting := GREETING.new()
		greeting.kimjang = GREETING.Kimjang.ACTIVE
		if rare < 6:
			inv.add_item("scallion", 6 - rare, "scallion")
		inv.add_item("rare_scallion", rare + 2, "scallion")
		check(inv.sell({"rare_scallion": 1}), "이미 판매한 희귀 쪽파 제외")
		var sale := inv.sale_quote(inv.harvest_for_delivery("scallion", 6))
		greeting._visit_kimjang(inv)
		var paid := inv.credit_request_rewards(greeting.earned_request_rewards(inv))
		check(paid == EXPECTED[rare] and paid > sale and inv.quantity("rare_scallion") == 1, "희귀 %d단 포함 김장 보상과 잔량" % rare)
		check(inv.credit_request_rewards(greeting.earned_request_rewards(inv)) == 0, "김장 보상은 한 번만 지급")
		greeting.free()

func run() -> void:
	check_quality_payments()
	await prepare_level_three()
	var game = await open_farm()
	var greeting = game.get_node("FirstGreeting")
	var inv = game.inventory
	check(inv.progression.level("farming") == 3 and greeting.kimjang == GREETING.Kimjang.NOT_OFFERED, "Lv.3 농장에서 김장 의뢰 전 상태")
	for season in ["spring", "summer", "winter", "autumn"]:
		game.grid.season_id = season
		var allowed: bool = season in ["autumn", "winter"]
		check(greeting.can_offer_kimjang(inv) == allowed and greeting.is_request_ready(inv) == allowed, "김장 제안 계절 · " + season)
	check(not tasks(game).has(["이장님 찾아가기", false]), "받기 전 김장 의뢰는 패널에 미리 표시하지 않음")
	check(not inv.can_purchase("minari_seed"), "Lv.4 작물은 아직 잠김")
	await talk(game)
	greeting.get_node("%SkipOffer").pressed.emit()
	check(speech(game).contains("쪽파 여섯 단") and greeting.get_node("%DeclineOffer").is_visible_in_tree(), "김장 의뢰 건너뛰기는 부탁 내용과 선택지를 표시")
	var initial_affinity: int = game.affinity.score("headman")
	greeting.get_node("%DeclineOffer").pressed.emit()
	check(speech(game).contains("자네 밭부터") and game.affinity.answer_for("kimjang") == "decline", "정중한 거절에 이장님이 응답")
	key(KEY_SPACE)
	check(greeting.can_offer_kimjang(inv) and not greeting.get_node("Dialogue").is_visible_in_tree(), "김장 의뢰를 거절한 뒤 다시 받을 수 있음")
	await talk(game)
	check(speech(game) == "올해도 이웃과 김장을 나눠 먹을 참이라네.", "김장 부탁 첫 대사")
	key(KEY_SPACE)
	check(speech(game).contains("쪽파가 모자라지 뭔가"), "김장에 쪽파가 필요한 사연")
	key(KEY_SPACE)
	check(speech(game).contains("쪽파 여섯 단"), "세 번째 대사에 김장 부탁을 담고 수량은 의뢰창에 표시")
	check(greeting.kimjang == GREETING.Kimjang.NOT_OFFERED, "대사를 끝까지 듣기 전에는 의뢰를 받지 않음")
	await finish_talk(game)
	check(game.affinity.score("headman") == initial_affinity, "거절 후 재수락은 중립 유지")
	var to_house := "이장님께 쪽파 전달"
	check(greeting.kimjang == GREETING.Kimjang.ACTIVE and tasks(game).has([to_house + "  0/6", false]) and not tasks(game).has(["이장님 찾아가기", false]), "대화를 마치면 김장 준비 목표 표시")
	check(not inv.progression.snapshot().has("completed"), "김장 의뢰가 농사 목표에 생기지 않음")
	check(inv.progression.level("farming") == 3, "의뢰 수락만으로는 Lv.4가 되지 않음")
	check(game._save_game(), "의뢰 진행 중 저장")
	await close_farm()
	game = await open_farm()
	greeting = game.get_node("FirstGreeting")
	inv = game.inventory
	check(greeting.kimjang == GREETING.Kimjang.ACTIVE and not greeting.can_offer_kimjang(inv), "재접속해도 진행 중인 김장 의뢰 복원")
	inv.add_item("scallion", 6)
	check(not greeting.can_report_request(inv), "직접 수확하지 않은 쪽파로는 전달할 수 없음")
	inv.add_item("scallion", 5, "scallion")
	check(not greeting.can_report_request(inv) and tasks(game).has([to_house + "  5/6", false]) and game.active_request.get_node("Content/Title").text == "이장님 · 김장 준비", "직접 수확한 쪽파 다섯 단은 준비 중으로 표시")
	await talk(game)
	check(speech(game).begins_with("쪽파는 뿌리만 남겨 두면 또 올라온다네."), "쪽파가 모자라면 다시 자라는 작물임을 안내")
	await finish_talk(game)
	check(greeting.kimjang == GREETING.Kimjang.ACTIVE and inv.quantity("scallion") == 11 and inv.paid_request_amount(GREETING.KIMJANG_REWARD) == 0, "모자라면 수량과 의뢰를 유지하고 지급하지 않음")
	inv.add_item("rare_scallion", 1, "scallion")
	check(inv.harvest_for_delivery("scallion", 6) == {"scallion": 5, "rare_scallion": 1} and greeting.can_report_request(inv), "일반·희귀 쪽파 여섯 단을 납품할 수 있음")
	check(tasks(game).has([to_house + "  6/6", false]) and game.active_request.get_node("Content/Title").text == "이장님 · 김장 준비 완료", "다른 의뢰와 함께 표시돼도 김장 준비 완료가 보임")
	check(inv.progression.level("farming") == 4, "납품 전에 쪽파 수확으로 Lv.4 달성")
	check(game._save_game(), "김장 준비 완료 상태 저장")
	await close_farm()
	game = await open_farm()
	greeting = game.get_node("FirstGreeting")
	inv = game.inventory
	check(greeting.can_report_request(inv) and game.active_request.get_node("Content/Title").text == "이장님 · 김장 준비 완료", "준비한 일반·희귀 쪽파와 준비 완료 표시를 다시 불러옴")
	var player = game.get_node("Farm/Player")
	player.position = game.grid.headman_door
	player.facing = Vector2i.UP
	player.get_node("Tilling").clear_mouse_target()
	var iris = game.get_node("HouseEntry")
	key(KEY_SPACE)
	check(iris.mask.visible, "준비한 쪽파를 들고 이장님 댁에 입장")
	if iris.mask.visible:
		await iris.finished
	var room = greeting.get_node("Interior")
	check(room.is_visible_in_tree() and room.request_marker.is_visible_in_tree(), "실내 이장님 머리 위에 납품 안내 표시")
	var money: int = inv.money
	key(KEY_SPACE)
	await process_frame
	check(speech(game).contains("자네 덕에 맛있겠어"), "전달하면 감사 인사")
	check(greeting.kimjang == GREETING.Kimjang.DELIVERED and inv.harvested_quantity("scallion") == 0 and inv.quantity("rare_scallion") == 0 and inv.quantity("scallion") == 6, "직접 수확한 일반 다섯 단과 희귀 한 단만 전달하고 받은 쪽파는 보존")
	check(inv.progression.level("farming") == 4 and inv.progression.farming_xp == 3600, "김장 납품 후에도 수확 경험치 유지")
	check(game.affinity.score("headman") == initial_affinity + 2, "품질을 섞어 전달해도 한 번만 +2")
	var reward := 235
	check(inv.money == money + reward and inv.paid_request_amount(GREETING.KIMJANG_REWARD) == reward, "일반 5단과 희귀 1단의 판매가 154원에 50%를 더하고 5원 단위로 올림")
	var receipt: Control = game.get_node("RequestPayment/Receipt")
	check(game.get_node("RequestPayment/RewardSound").playing, "김장 보상 지급과 함께 금화 소리 재생")
	check(receipt.visible and receipt.get_node("Coin").visible and receipt.get_node("Amount").text == "이벤트 보상 +%d원" % reward, "전달 순간 금화와 보상 금액 표시")
	check(inv.purchase_lock_reason("minari_seed").is_empty() and inv.purchase_lock_reason("chives_seed").is_empty(), "Lv.4 반복 수확 씨앗 해금")
	await finish_talk(game)
	room.guest.position = room.doorway.get_center()
	key(KEY_SPACE)
	if iris.mask.visible:
		await iris.finished
	await process_frame
	check(not tasks(game).any(func(row): return row[0].begins_with(to_house)) and not tasks(game).has(["이장님 찾아가기", false]), "전달 후 김장 목표 숨김")
	check(game._save_game(), "전달 완료 저장")
	var balance: int = inv.money
	await close_farm()
	game = await open_farm()
	greeting = game.get_node("FirstGreeting")
	inv = game.inventory
	money = inv.money
	check(not game.get_node("RequestPayment/RewardSound").playing, "이미 받은 보상은 불러올 때 무음")
	check(money == balance and inv.paid_request_amount(GREETING.KIMJANG_REWARD) == reward, "불러온 지갑과 김장 지급 기록 보존")
	check(greeting.kimjang == GREETING.Kimjang.DELIVERED and inv.progression.level("farming") == 4 and not greeting.is_request_ready(inv), "재접속해도 Lv.4와 완료 상태 유지")
	await talk(game)
	check(speech(game) == GREETING.REMARK_LINES.farming_level and greeting.headman_remarks.has("farming_level_4"), "완료 뒤 Lv.4가 된 밭을 한 번 칭찬")
	await finish_talk(game)
	await talk(game)
	check(speech(game) in GREETING.idle_lines(game.grid.season_id) or speech(game) in GREETING.REMARK_LINES.values(), "이후에는 남은 성과나 평소 이야기")
	await finish_talk(game)
	check(inv.money == money, "보상 중복 지급 없음")
	check(game.affinity.score("headman") == initial_affinity + 3 and game.affinity.complete_delivery("kimjang").is_empty(), "전달 보너스 +2 복원 후 여러 번 대화해도 일상 인사 +1만 추가")
	await close_farm()
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".legacy")
	print("김장 의뢰 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
