extends SceneTree

const Main := preload("res://game/main.tscn")
const Model := preload("res://features/festivals/spring_festivals.gd")
const Event := Model.Event
const CLEAR := preload("res://config/weather/clear.tres")
const RAIN := preload("res://config/weather/rain.tres")
var path := "user://test-festivals-%d.save" % OS.get_process_id()
var game
var sites
var panel
var player
var model: Model
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		push_error(message)
		failures += 1

func start(fresh: bool) -> void:
	game = Main.instantiate()
	game.save_path = path
	game.legacy_calendar_path = path + ".legacy"
	change_scene_to_node(game)
	await scene_changed
	if fresh:
		preload("res://tests/work_fixture.gd").finish_first_greeting(game)
		game.poppy.stage = game.poppy.Stage.FENCE
	game.set_process(false)
	player = game.get_node("Farm/Player")
	player.set_physics_process(false)
	sites = game.spring_sites
	panel = game.get_node("SpringPanel")
	model = game.festivals

func day(number: int, seconds := 220, weather := CLEAR) -> void:
	game.calendar.played_seconds = (number - 1) * 900 + seconds
	game.weather = weather
	sites.refresh()

func key(code: Key) -> void:
	for down in [true,false]:
		var input := InputEventKey.new()
		input.physical_keycode = code
		input.keycode = code
		input.pressed = down
		root.push_input(input,true)

func click(node: Node2D) -> void:
	for down in [true,false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = node.get_global_transform_with_canvas() * Vector2(0,-10)
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = down
		root.push_input(mouse,true)

func button(action: String) -> void:
	var b = panel.get_node("%Actions").get_node_or_null(action)
	check(panel.visible and b != null, "행사 선택지 누락 " + action)
	if panel.visible and b != null:
		b.pressed.emit()

func run() -> void:
	await start(true)
	var camera = game.get_node("Farm/Camera2D")
	var bag = game.inventory
	var original := bag.snapshot() as Dictionary
	var affinity: Dictionary = game.affinity.snapshot()
	for id in 3:
		var first: int = Model.START[id]
		day(first - 1)
		check(sites.hall.visible and not model.begin(id) and not Model.board_text(game.calendar).is_empty(), "전날 깃발·게시판과 접수 차단")
		day(first,179)
		check(not model.can_begin(id), "오전 접수 차단")
		day(first,180)
		check(model.can_begin(id), "낮 접수 시작")
		day(first,570)
		check(not model.can_begin(id), "저녁 일반 접수 종료")
		day(first+2,719)
		check(model.can_begin(id), "마지막 저녁 연장")
		day(first+2,720)
		check(not model.can_begin(id), "밤 종료")
		day(first+3)
		check(not model.can_begin(id) and not sites.hall.visible, "기한 경과")
	day(16,90)
	check(not model.announcement("headman",false).is_empty() and model.announcement("shopkeeper",false).is_empty(), "첫 아침 소식 한 번")
	day(16)
	camera.position = game.grid.village_hall.door
	camera.force_update_scroll()
	player.position = sites.hall.position + Vector2(0,26)
	check(not panel.visible, "접근만으로 열지 않는다")
	await process_frame
	key(KEY_SPACE)
	check(paused and panel.visible and model.record(0).is_empty(), "회관 Space 확인 전 참여하지 않는다")
	var frozen: float = game.calendar.played_seconds
	game.set_process(true)
	await process_frame
	await process_frame
	check(game.calendar.played_seconds == frozen, "선택 도중 시간 정지")
	game.set_process(false)
	button("begin")
	button("left")
	button("leaf")
	button("root")
	button("guess")
	button("radish")
	key(KEY_ESCAPE)
	check(not paused and not panel.visible and model.record(0).get("step") == "greens", "오답 이후 중단")
	var checkpoint := Model.new()
	checkpoint.setup(game.calendar,bag)
	var saved := preload("res://game/game_save.gd").new().read(path)
	check(checkpoint.restore(saved.get("spring_festivals"),15) and checkpoint.record(0).get("root") == true, "실제 저장에 중간 단계 유지")
	click(sites.hall)
	check(panel.visible, "돗자리 클릭")
	button("begin")
	button("guess")
	button("purse")
	button("float")
	button("close")
	check(not model.begin(0) and model.record(0).get("petal") == "float", "꽃잎을 띄운 뒤 중복 참여 차단")
	check(not model.announcement("sundeok",false).is_empty() and model.announcement("eunju",false).is_empty(), "참여한 쪽 주민 인사")
	day(21)
	var before: Vector2 = camera.position
	panel.open("hall")
	button("begin")
	for place in ["hall","wood","shop"]:
		button(place)
		check(sites.preview.visible and camera.position != before, "현장 미리보기")
		if place != "shop": button("place_again")
	button("swap")
	button("confirm")
	button("close")
	check(sites.flowers.visible and sites.flowers.get_child_count() == 6 and camera.position == before and model.record(1).get("tall") == true, "두 줄과 카메라 복귀")
	day(26,220,RAIN)
	check(sites.flowers.visible, "전시 중인 꽃은 비가 와도 보존")
	var room = game.get_node("HUD/ShopRoom")
	room.enter()
	room.explore()
	room.guest.position = Vector2(80,150)
	check(room._can_stand(room.guest.position) and sites.counter.visible and not sites.hall.visible, "비 오는 날 실내에서 접근")
	await process_frame
	key(KEY_SPACE)
	check(panel.visible and panel._indoor, "실제 진열대 Space 입력")
	button("begin")
	button("young_radish_seed")
	button("seed_again")
	button("lettuce_seed")
	button("named")
	button("close")
	room.stop_walking()
	room.hide()
	check(model.waiting() == 0 and model.needs_swap("lettuce_seed") and not model.claim(1,false), "당일 수령 금지")
	check(bag.snapshot() == original and game.affinity.snapshot() == affinity, "인벤토리와 호감도 불변")
	day(27)
	check(model.waiting() == 1 and sites.hall.visible, "이튿날 새싹·수령 표시")
	check(bag.add_item("wood",bag.available("wood")) and bag.available("lettuce_seed") == 0, "가방 포화")
	check(not model.claim(1,false) and model.waiting() == 1, "가방 포화 시 대기")
	day(31)
	check(sites.flowers.visible and sites.flowers.get_child_count() == 1, "여름에는 화분만")
	panel.open("flowers")
	check(panel._page == "note", "화분 쪽지")
	panel.close()
	check(game._save_game(), "저장")
	await start(false)
	bag = game.inventory
	check(model.waiting() == 1 and model.record(0).get("petal") == "float" and model.record(1).get("place") == 1, "재실행 후 봄 선택·미수령 유지")
	day(136)
	check(model.begin(0) and model.choose(0,"right") and model.choose(0,"right") and not model.choose(0,"right") and model.choose(0,"left") and model.choose(0,"seongho") and model.choose(0,"bookmark"), "이듬해 보자기 양쪽과 책갈피")
	day(141,220,RAIN)
	panel.open("shop")
	button("visit")
	button("begin")
	button("wood")
	check(not sites.preview.visible, "우천 배치 그림")
	button("confirm")
	panel.close()
	check(not sites.flowers.visible, "실내에서 새로 확정한 꽃은 보류")
	day(142)
	check(sites.flowers.visible and model.record(1).get("place") == 2, "비가 그치면 새 자리")
	day(146)
	check(model.begin(2) and model.choose(2,"young_radish_seed") and model.choose(2,"anonymous"), "이듬해 익명 팻말")
	day(151)
	check(model.waiting() == 1 and not model.claim(2,true), "이전 보상 우선")
	check(bag.remove_item("wood",100) and model.claim(1,false) and bag.quantity("lettuce_seed") == 1 and not model.claim(1,false), "원본 1개 수령과 중복 방지")
	var count: int = bag.quantity("spinach_seed")
	check(model.needs_swap("young_radish_seed") and model.claim(2,true) and bag.quantity("spinach_seed") == count+1 and model.waiting() == 0, "여름에 시금치 교환")
	var copy := Model.new()
	copy.setup(game.calendar,bag)
	check(copy.restore(model.snapshot(),150) and not copy.claim(1,false) and not copy.claim(2,true), "지급 후 저장 복원")
	var broken := model.snapshot()
	broken.years[1][2].reward = "wood"
	check(not copy.restore(broken,150) and copy.restore({},0), "잘못된 보상 거부 및 예전 저장 호환")
	day(256)
	game.grid.couple_home.expecting_guest = true
	panel.open("hall")
	for action in ["begin","right","left","right","headman","float","close"]:
		button(action)
	check(game.grid.couple_home.expecting_guest and model.record(0).get("left_host") == "headman", "부부의 기존 식사 약속 보존")
	var late := Model.new()
	late.setup(game.calendar,bag)
	day(268,719)
	check(late.begin(2) and late.choose(2,"spinach_seed") and late.choose(2,"anonymous"), "마지막 날 처음 참여한 새싹 교환회")
	day(269)
	var before_claim: int = bag.quantity("spinach_seed")
	check(not late.claim(3,true) and late.claim(3,false) and bag.quantity("spinach_seed") == before_claim+1, "시금치 단독 지급")
	unload_current_scene()
	await create_timer(0.3).timeout
	for suffix in ["",".bak",".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	print("봄 마을 행사 %d건 중 실패 %d건" % [checks,failures])
	quit(1 if failures else 0)
