extends SceneTree

const MAIN := preload("res://game/main.tscn")
const GREETING := preload("res://features/greeting/first_greeting.gd")
var checks := 0
var failures := 0
var path := OS.get_temp_dir().path_join("first-greeting-%d.save" % OS.get_process_id())

func _initialize() -> void:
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

func key(code: Key, echo := false) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = pressed
		event.echo = pressed and echo
		root.push_input(event, true)

func click() -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = Vector2(300, 360)
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)

func check_marker_sizes(game: Node) -> void:
	var field: Sprite2D = game.get_node("Farm/Headman/RequestMarker")
	var room = game.get_node("FirstGreeting/Interior")
	var indoors: Sprite2D = room.request_marker
	room.fit(Rect2(Vector2.ZERO, Vector2(704, 448)))
	var field_bounds := field.get_global_transform_with_canvas() * field.get_rect()
	var room_bounds := indoors.get_global_transform_with_canvas() * indoors.get_rect()
	check(field.texture == preload("res://assets/ui/skill_unread_bubble.png") and indoors.texture == field.texture, "밭과 실내에서 같은 느낌표 말풍선 사용")
	check(field_bounds.size.round() == Vector2(16, 19) and room_bounds.size.round() == Vector2(14, 17), "기본 화면에서 승인된 밭·실내 말풍선 크기")
	check(not field.visible and not indoors.visible, "첫 인사 전에는 두 말풍선을 숨김")

func run() -> void:
	root.size = Vector2i(704, 448)
	var game = await open_farm()
	check_marker_sizes(game)
	var intro = game.get_node("FirstGreeting")
	var npc = game.get_node("Farm/Headman")
	var player = game.get_node("Farm/Player")
	var foot: Vector2 = player.position
	var start: Vector2 = npc.position
	var slot: int = game.inventory.selected_slot
	check(player.occupied_cell() == game.grid.boundary.gate_cell() and not game.grid.is_farmland(player.occupied_cell()), "밭 밖 입구에서 시작")
	check(intro.phase == GREETING.Phase.APPROACH and npc.visible and player.facing == Vector2i.LEFT and not intro.get_node("Dialogue").visible, "마주 볼 이장님 접근")
	key(KEY_SPACE)
	key(KEY_I)
	key(KEY_3)
	key(KEY_K)
	Input.action_press("move_right")
	player._physics_process(0.25)
	Input.action_release("move_right")
	click()
	check(intro.phase == GREETING.Phase.APPROACH and player.position == foot and not game.get_node("HUD").visible, "접근 연출 중 이동·조기 대화·가방 차단")
	check(slot == game.inventory.selected_slot and not player.get_node("Tilling").is_working() and not game.get_node("HUD/Inventory").panel.visible, "연출 입력으로 장비·농지 유지")
	intro._process(0.4)
	check(start.x < npc.position.x and npc.position.x < foot.x and npc.get_node("Art/Boots").visible, "이장님 보행 거리와 장화 걸음")
	intro._process(3)
	check(intro.phase == GREETING.Phase.WELCOME and intro.get_node("Dialogue/Speech").text == GREETING.LINES[0] and not npc.get_node("Art/Boots").visible, "플레이어 앞에 멈춰 첫 인사")
	key(KEY_SPACE, true)
	check(intro.phase == GREETING.Phase.WELCOME, "키 자동 반복은 대사를 넘기지 않음")
	key(KEY_SPACE)
	check(intro.get_node("Dialogue/Speech").text == GREETING.LINES[1], "Space로 두 번째 대사")
	click()
	check(intro.get_node("Dialogue/Speech").text == GREETING.LINES[2] and player.interaction_blocked, "클릭으로 이름 질문")
	check(game._save_game(), "대화 중 저장")
	game = await open_farm()
	intro = game.get_node("FirstGreeting")
	check(intro.phase == GREETING.Phase.NAME and intro.get_node("Dialogue").visible and game.get_node("Farm/Headman").visible, "재실행 시 이름 질문에서 이어짐")
	click()
	check(not intro.visible and not game.get_node("Farm/Player").interaction_blocked and game.get_node("HUD").visible, "마지막 질문 확인 후 조작 복귀")
	check(not game.get_node("Farm/Player/Tilling").is_working(), "마지막 클릭은 농사 입력에서 제외")
	key(KEY_I)
	check(game.get_node("HUD/Inventory").panel.visible, "대화 후 가방 열기")
	key(KEY_I)
	game.get_node("Farm/Player").position = game.grid.cell_center(game.grid.bed_rect.get_center())
	var saved_foot: Vector2 = game.get_node("Farm/Player").position
	check(game._save_game(), "인사 후 농장 저장")
	var snapshot: Dictionary = preload("res://game/game_save.gd").new().read(path)
	check(not snapshot.has("first_greeting"), "완료 시 구버전 농장과 같은 저장 형식")
	game = await open_farm()
	check(not game.get_node("FirstGreeting").visible and not game.get_node("Farm/Headman").visible and game.get_node("Farm/Player").position == saved_foot, "일반 저장은 기존 위치에서 재개")
	unload_current_scene()
	await process_frame
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	print("이장님 첫 인사 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
