extends SceneTree
# 이장님이 아직 이야기하지 않은 성과에 한 번씩 반응하고, 없으면 평소 이야기를 하는지 검증한다.

const MAIN := preload("res://game/main.tscn")
const GREETING := preload("res://features/greeting/first_greeting.gd")
var checks := 0
var failures := 0
var path := OS.get_temp_dir().path_join("headman-remarks-%d.save" % OS.get_process_id())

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

## 이장님에게 말을 걸어 첫 대사를 돌려주고 대화를 닫는다.
func chat(game: Node) -> String:
	game._open_headman_conversation(false)
	await process_frame
	var line := speech(game)
	for i in 6:
		if not game.get_node("FirstGreeting/Dialogue").visible:
			break
		key(KEY_SPACE)
		await process_frame
	return line

func prepare(remarks: Variant) -> void:
	for file in [path, path + ".bak", path + ".legacy"]:
		DirAccess.remove_absolute(file)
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
	data["feast_held"] = true
	data["kimjang_request"] = GREETING.Kimjang.DELIVERED
	data["fertilizer_lesson"] = GREETING.Lesson.ASSIGNED
	if remarks == null:
		data.erase("headman_remarks")
	else:
		data["headman_remarks"] = remarks
	check(save.write(data), "비료 제작법을 배운 농장 준비")

func run() -> void:
	await prepare([])
	var game = await open_farm()
	var greeting = game.get_node("FirstGreeting")
	var inv = game.inventory
	check(await chat(game) in GREETING.idle_lines(game.grid.season_id), "구버전 첫 거름 의뢰가 남아 있어도 평소 대화")
	inv.add_item("weed")
	inv.add_item("vine")
	check(inv.craft("recipe_fertilizer", 1), "소똥 비료를 만들어 제작 성과를 기록")
	check(await chat(game) in GREETING.idle_lines(game.grid.season_id), "비료를 만든 뒤 별도 칭찬 대사 없음")
	inv.progression.history.record("expand")
	inv.progression.history.record("harvest", "spinach", "red_spinach")
	check(await chat(game) == GREETING.REMARK_LINES.rare_harvest, "다음에는 희귀 수확을 우선해 이야기")
	check(game._save_game(), "이야기한 성과 저장")
	await close_farm()
	game = await open_farm()
	greeting = game.get_node("FirstGreeting")
	check(greeting.headman_remarks == ["rare_harvest"], "재접속해도 이야기한 성과를 기억")
	check(await chat(game) == GREETING.REMARK_LINES.farm_expanded, "남은 개간 성과를 이어서 한 번 이야기")
	for i in 3:
		check(await chat(game) in GREETING.idle_lines(game.grid.season_id), "성과를 다 이야기하면 평소 이야기 · %d" % (i + 1))
	check(GREETING.idle_lines("winter").has("이런 날에는 따뜻한 차 한잔이 제일이지.") and not GREETING.idle_lines("winter").has("가을에는 바구니가 아무리 많아도 모자란다네."), "평소 이야기에는 그 계절 이야기만 섞음")
	game.grid.season_id = "winter"
	var previous := ""
	var repeated := false
	var off_season := false
	for i in 8:
		var line: String = await chat(game)
		repeated = repeated or line == previous
		off_season = off_season or line not in GREETING.idle_lines("winter")
		previous = line
	check(not repeated and not off_season, "겨울에는 겨울 이야기를 섞고 같은 이야기를 연달아 하지 않음")
	game.grid.season_id = "spring"
	game.inventory.progression.levels["farming"] = 2
	check(await chat(game) == GREETING.REMARK_LINES.farming_level and greeting.headman_remarks.has("farming_level_2"), "새로 오른 농사 레벨을 한 번 칭찬")
	check(await chat(game) in GREETING.idle_lines(game.grid.season_id), "같은 레벨은 다시 칭찬하지 않음")
	for day in range(1, 7):
		game.affinity.daily("headman", "talk", day)
	game.inventory.progression.levels.farming = 10
	check(game.affinity.level("headman") >= 3 and await chat(game) == GREETING.REMARK_LINES.farming_level and greeting.headman_remarks.has("farming_level_10"), "전용 대사가 없는 최고 레벨에서 공통 칭찬 사용")
	await close_farm()

	# 성과 반응이 생기기 전 저장은 이미 이룬 성과를 들은 것으로 본다.
	await prepare(null)
	var save := preload("res://game/game_save.gd").new()
	save.path = path
	var data: Dictionary = save.read(path)
	data["fertilizer_lesson"] = GREETING.Lesson.COMPLETE
	check(save.write(data), "성과 기록이 없는 이전 저장 준비")
	game = await open_farm()
	check(game.get_node("FirstGreeting").headman_remarks.is_empty(), "이전 저장도 비료 칭찬을 추가하지 않음")
	check(await chat(game) in GREETING.idle_lines(game.grid.season_id), "이전 저장에서는 지난 성과를 늦게 꺼내지 않음")
	await close_farm()
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".bak")
	DirAccess.remove_absolute(path + ".legacy")
	print("이장님 성과 반응 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
