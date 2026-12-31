extends SceneTree

const Main := preload("res://game/main.tscn")
const Field := preload("res://features/festivals/common_field.gd")
const Fixture := preload("res://tests/work_fixture.gd")
const CLEAR := preload("res://config/weather/clear.tres")
var path := "user://common-field-%d.save" % OS.get_process_id()
var game
var site
var field: Field
var player
var work
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func start(fresh: bool) -> void:
	game = Main.instantiate()
	game.save_path = path
	game.legacy_calendar_path = path + ".legacy"
	change_scene_to_node(game)
	await scene_changed
	if fresh:
		Fixture.finish_first_greeting(game)
		game.get_node("Farm/Headman/Visit").wait_at_home()
	game.set_process(false)
	player = game.get_node("Farm/Player")
	player.set_physics_process(false)
	work = player.get_node("Tilling")
	site = game.common_site
	field = game.grid.common_field
	game.weather = CLEAR
	site.advance(0)

func stand(foot: Vector2) -> void:
	player.position = foot
	player.is_moving = false
	player.facing = Vector2i.UP
	player.refresh_visual()
	game._follow_player()
	game.get_node("Farm/Camera2D").force_update_scroll()
	site.advance(0.1)

func use(point := Vector2.INF) -> void:
	for pressed in [true, false]:
		if point == Vector2.INF:
			var key := InputEventKey.new()
			key.physical_keycode = KEY_SPACE
			key.keycode = KEY_SPACE
			key.pressed = pressed
			root.push_input(key, true)
		else:
			var mouse := InputEventMouseButton.new()
			mouse.position = site.get_canvas_transform() * point
			mouse.button_index = MOUSE_BUTTON_LEFT
			mouse.pressed = pressed
			root.push_input(mouse, true)

func borrow(click := false) -> void:
	var box: Vector2 = site.position + Field.CHEST
	stand(box + Vector2(0, 20))
	use(box - Vector2(0, 8) if click else Vector2.INF)
	check(field.borrowed and not site.hook.visible, "현장 갈고리 대여")

func run() -> void:
	await start(true)
	game.calendar.played_seconds = 17 * 900 + 220
	site.advance(0)
	check(not field.started, "봄 18일 이전")
	stand(site.position + Vector2(248, 222))
	game.calendar.played_seconds += 900
	game.weather = preload("res://config/weather/rain.tres")
	site.advance(0)
	check(field.arrival_left > 0 and not site.hook.visible, "현장에서 지켜본 트럭 진입")
	site.advance(3)
	check(site.truck.position == Field.TRUCK and site.crew[0].visible, "주차와 이장님 합류")
	var entry: Vector2 = site.position + Vector2(245, 220)
	check(game.grid.walk_to(entry, entry + Vector2.UP * 45).is_equal_approx(entry + Vector2.UP * 45), "남쪽 출입구 통과")
	var fence: Vector2 = site.position + Vector2(33, 226)
	check(game.grid.walk_to(fence, fence + Vector2.UP * 40).y > fence.y - 40, "바깥 울타리 충돌")
	check(field.started and field.pending.size() == 6 and site.crew.size() == 3, "봄 19일 세 사람과 여섯 칸")
	var forage = game.get_node("Farm/Forage")
	var legacy: Dictionary = forage.snapshot()
	var extras: Array = legacy.active
	var count := extras.size()
	extras.append({"cell": [15, 46], "id": "twig"})
	check(forage.restore_snapshot(legacy, game.inventory.catalog), "기존 채집물 복원")
	check(not game.grid.forage.has(Vector2i(15, 46)) and game.grid.forage.size() == count + 1, "기존 채집물 수량 보존과 부지 이동")
	var original: Dictionary = game.inventory.snapshot()
	var stamina: float = player.stamina.current
	var first: Vector2 = game.grid.cell_center(field.pending[0])
	stand(first + Vector2.DOWN * 28)
	use()
	check(not work.is_working(), "대여 전 작업 차단")
	borrow(true)
	use(first)
	check(not work.is_working(), "먼 칸은 클릭해도 경작하지 않음")
	stand(first + Vector2.DOWN * 28)
	use(first)
	check(work.is_working() and work.active_action == "common_rake", "클릭으로 작업 시작")
	work.advance(0.5)
	check(player.get_node("WorkIndicator").visible and player.get_node("HeldItem").visible, "갈고리와 작업 진행률 표시")
	work.cancel()
	work.advance(2.0)
	check(field.pending.size() == 6 and game.affinity.score("field_plaid") == 0, "취소 보상 없음")
	use()
	work.advance(1.1)
	check(field.pending.size() == 5 and not game.grid.is_farmland(game.grid.cell_at(first)), "첫 칸과 개인 밭 분리")
	use(first)
	work.advance(2)
	for id in Field.VISITORS:
		check(game.affinity.score(id) == 1, "첫 칸 호감도 중복 방지")
	var pending := field.pending.duplicate()
	stand(game.grid.cell_center(Vector2i(30, 42)))
	check(not field.borrowed and site.hook.visible, "이탈 시 반납")
	check(game._save_game(), "중간 저장")
	await start(false)
	check(field.pending == pending and not field.borrowed, "작업 위치 복원")
	game.calendar.played_seconds = 121 * 900 + game.calendar.NIGHT_START
	site.advance(10)
	check(field.resting and field.pending == pending and site.truck.visible, "해넘김과 야간 작업 중단")
	game.calendar.played_seconds += 300
	game.weather = preload("res://config/weather/typhoon.tres")
	site.advance(1)
	check(field.resting and field.pending == pending, "태풍 대기")
	game.weather = CLEAR
	borrow()
	for cell in pending:
		var foot: Vector2 = game.grid.cell_center(cell)
		stand(foot + Vector2.DOWN * 25)
		use(foot)
		work.advance(1.1)
		check(cell not in field.pending, "클릭 경작 " + str(cell))
	check(field.complete and not field.borrowed and site.departing >= 0, "작업 마감과 출발")
	check(game.inventory.snapshot() == original and player.stamina.current == stamina, "가방·숙련도·기력 보존")
	for id in Field.VISITORS:
		check(game.affinity.score(id) == 2, "마지막 칸 보상")
	check(not field.restore({"remaining": [14]}, 125, game.affinity), "보상과 진행 상태 불일치 거부")
	check(not field.restore({"remaining": [14, 14]}, 125, game.affinity), "중복 좌표 거부")
	site.advance(10.0)
	check(site.crew.is_empty() and site.departing < 0, "출발 후 현장 정리")
	await start(false)
	check(field.complete and site.crew.is_empty() and site.truck == null, "퇴장 중 재접속 시 완료 유지")
	for id in Field.VISITORS:
		check(game.affinity.score(id) == 2, "재접속 호감도 중복 없음")
	await Fixture.finish_scene(game)
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	print("공동밭 %d건 중 실패 %d건" % [checks, failures])
	quit(1 if failures else 0)
