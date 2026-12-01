extends SceneTree

const Fixture = preload("res://tests/work_fixture.gd")

const Grid = preload("res://features/farm/farm_grid.gd")
const Work = preload("res://features/tools/tilling.gd")
var checks := 0
var failures := 0
var updates: Array[Vector2i] = []

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	var player = scene.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var held = player.get_node("HeldItem")
	var body = player.get_node("Visual")
	var dust = player.get_node("HoeDust")
	var ui = scene.get_node("HUD/Inventory")
	var inventory = scene.inventory
	var grid = scene.grid
	player.set_physics_process(false)
	var cell: Vector2i = player.current_cell
	Fixture.stand_by(player, cell)
	grid.tile_updated.connect(func(changed_cell: Vector2i): updates.append(changed_cell))
	check(inventory.quantity("fertilizer") == 9 and inventory.slot_item(1).is_empty(), "비료는 가방에만 초기 지급한다")
	for action in ["water", "fertilize"]:
		check(not grid.call(action, Vector2i(-1, -1)), "맵 밖 작업 거절")
		check(not grid.call(action, Vector2i(4, 4)), "밭 밖 흙 작업 거절")
		check(not grid.call(action, cell), "경작 전 작업 거절")
	check(not grid.is_watered(cell) and not grid.is_fertilized(cell), "초기에는 마르고 비료 없는 흙이다")
	inventory.select_slot(3)
	check(not work.try_start(), "물뿌리개는 경작 전에 사용할 수 없다")
	inventory.assign_slot(1, "fertilizer")
	inventory.select_slot(1)
	check(not work.try_start() and inventory.quantity("fertilizer") == 9, "실패한 비료 사용은 소비하지 않는다")
	check(grid.till(cell), "경작 준비")
	updates.clear()
	check(work.try_start(), "비료 작업 시작")
	player._physics_process(0.5)
	check(work.is_working() and is_equal_approx(work.progress, 0.5), "비료는 1초 작업이다")
	check(not grid.is_fertilized(cell) and inventory.quantity("fertilizer") == 9, "완료 전 지형과 수량 유지")
	for i in range(10):
		check(not work.try_start(), "중복 입력은 기존 작업을 유지한다")
	work.cancel()
	work.advance(100.0)
	check(not grid.is_fertilized(cell) and inventory.quantity("fertilizer") == 9 and updates.is_empty(), "취소 후 늦은 완료와 소비가 없다")
	check(work.try_start(), "비료 재시작")
	inventory.select_slot(3)
	check(work.state == Work.State.CANCELLED, "장비 변경 시 비료 작업 취소")
	work.advance(100.0)
	check(inventory.quantity("fertilizer") == 9, "장비 변경은 비료를 소비하지 않는다")
	check(work.try_start(), "물 주기 시작")
	check(body.animation == &"water_down" and body.sprite_frames.get_animation_speed(body.animation) == 6.0, "물 주기는 1초짜리 전용 잡기·기울이기 자세를 사용한다")
	body.pause()
	body.frame = 3
	check(held.visible and held._working and held._work_frame == 3, "물뿌리개 작업 자세와 본체 프레임 동기화")
	check(not dust.visible, "물 주기는 흙먼지를 만들지 않는다")
	player._physics_process(0.5)
	ui.set_inventory_open(true)
	check(work.state == Work.State.CANCELLED and not grid.is_watered(cell), "가방 열기는 물 주기를 취소한다")
	check(not work.try_start(), "가방이 열렸으면 작업 불가")
	ui.set_inventory_open(false)
	# 실제 Space 입력으로 물 주기를 끝낸다.
	var event := InputEventKey.new()
	event.physical_keycode = KEY_SPACE
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	check(work.is_working() and work.active_action == "water", "Space로 물 주기를 시작한다")
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	player._physics_process(1.0)
	check(work.state == Work.State.COMPLETED and grid.is_watered(cell), "물 주기 완료")
	check(inventory.quantity("watering_can") == 1 and not grid.is_fertilized(cell), "물뿌리개는 유지되고 비료 상태와 독립적이다")
	check(not work.try_start() and updates == [cell], "이미 젖은 흙은 중복 작업하지 않는다")
	work.advance(100.0)
	check(updates.size() == 1, "완료 상태는 재반영하지 않는다")
	inventory.select_slot(1)
	check(work.try_start(), "젖은 흙에도 비료를 줄 수 있다")
	body.pause()
	body.frame = 3
	check(held.visible and not dust.visible, "비료는 별도 봉투와 알갱이를 표시하고 흙먼지는 숨긴다")
	player._physics_process(1.0)
	check(grid.is_fertilized(cell) and grid.is_watered(cell), "물과 비료 상태가 공존한다")
	check(inventory.quantity("fertilizer") == 8 and ui.quick_slots[1].get_node("Count").text == "8", "비료 완료 시 한 개만 소비하고 UI 갱신")
	check(not work.try_start() and inventory.quantity("fertilizer") == 8, "비료 중복 사용 거절")
	work.advance(100.0)
	check(inventory.quantity("fertilizer") == 8 and updates.size() == 2, "비료 재소비 방지")
	var second: Vector2i = cell + Vector2i.LEFT
	grid.till(second)
	Fixture.stand_by(player, second)
	check(work.try_start(), "두 번째 칸 비료 시작")
	player.position = grid.cell_center(cell)
	player._physics_process(1.0)
	check(work.state == Work.State.CANCELLED and not grid.is_fertilized(second), "외부 위치 변경 시 기존 대상 취소")
	Fixture.stand_by(player, second)
	inventory.consume("fertilizer", 7)
	check(inventory.quantity("fertilizer") == 1 and work.try_start(), "마지막 비료 사용 시작")
	player._physics_process(1.0)
	check(work.state == Work.State.COMPLETED and grid.is_fertilized(second), "마지막 비료도 정상 완료 상태다")
	check(inventory.quantity("fertilizer") == 0 and inventory.slot_item(1).is_empty(), "비료 소진 시 슬롯 해제")
	check(not held.visible and work.tool.tool_name == "맨손" and ui.quick_slots[1].get_node("Count").text.is_empty(), "소진 후 맨손과 UI 동기화")
	inventory.select_slot(3)
	check(work.try_start(), "비료를 먼저 준 칸도 물 주기 가능")
	player._physics_process(1.0)
	check(grid.is_watered(second) and grid.is_fertilized(second), "비료 다음 물 주기 순서도 보존")
	for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var target: Vector2i = cell + Vector2i.UP
		grid.till(target)
		Fixture.stand_by(player, target, direction)
		check(work.try_start(), "방향별 물 주기 시작")
		check(String(body.animation).begins_with("water_") and body.sprite_frames.get_frame_count(body.animation) == 6, "방향별 전용 물 주기 여섯 자세")
		body.pause()
		body.frame = 3
		check(held._direction == [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP].find(direction), "손 아이템 방향 동기화")
		check(held.z_index == (0 if direction == Vector2i.UP else 2), "위쪽 작업은 본체 뒤로 그린다")
		work.cancel()
		check(not held._working and String(body.animation).begins_with("idle_"), "취소 시 기울인 물뿌리개와 물줄기가 즉시 정리된다")
	Fixture.stand_by(player, cell + Vector2i.UP)
	inventory.add_item("fertilizer", 1)
	inventory.assign_slot(1, "fertilizer")
	inventory.select_slot(1)
	check(work.try_start(), "비료 수량 외부 변경 전 시작")
	inventory.consume("fertilizer")
	work.advance(100.0)
	check(work.state == Work.State.CANCELLED and not grid.is_fertilized(cell + Vector2i.UP), "작업 중 비료 소진은 지형을 변경하지 않는다")
	inventory.select_slot(3)
	player.is_moving = true
	check(not work.try_start(), "이동 중 물 주기 거절")
	player.is_moving = false
	check(not grid.is_watered(cell + Vector2i.RIGHT) and grid.can_till(cell + Vector2i.RIGHT), "주변 칸은 변경하지 않는다")
	scene.free()
	print("물·비료 검증: %d개, 실패: %d" % [checks, failures])
	quit(1 if failures else 0)
