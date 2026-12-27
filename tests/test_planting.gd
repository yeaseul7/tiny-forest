extends SceneTree

class FrameErrorLog extends Logger:
	var saw_error := false

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		saw_error = true

const Fixture = preload("res://tests/work_fixture.gd")

const Work = preload("res://features/tools/tilling.gd")
const Grid = preload("res://features/farm/farm_grid.gd")
const InitialInventory = preload("res://config/initial_inventory.tres")
var checks := 0
var failures := 0
var updates: Array[Vector2i] = []

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func key(code: Key, pressed: bool = true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tap(code: Key) -> void:
	key(code)
	key(code, false)

func _initialize() -> void:
	preload("res://config/farm_weeds.tres").set("chance_percent", 0) # 이 테스트는 잡초 없는 밭을 사용한다.
	call_deferred("run")

func run() -> void:
	var scene = load("res://game/main.tscn").instantiate()
	var save_path := "user://test-planting-%d.save" % OS.get_process_id()
	scene.save_path = save_path
	scene.legacy_calendar_path = save_path + ".legacy"
	root.add_child(scene)
	scene._save_enabled = false
	scene.set_process(false)
	var player = scene.get_node("Farm/Player")
	player.set_physics_process(false)
	# 작업 검증의 이동 시간은 초당 5칸 fixture로 고정한다.
	player.configure(scene.grid, 5.0, player.current_cell)
	var work = player.get_node("Tilling")
	var grid = scene.grid
	grid.events.draw = func(): return 100
	var inventory = scene.inventory
	var initial_seeds: int = InitialInventory.initial_quantities["spinach_seed"]
	var after_first_seed := initial_seeds - 1
	var ui = scene.get_node("HUD/Inventory")
	var body = player.get_node("Visual")
	var held = player.get_node("HeldItem")
	var dust = player.get_node("HoeDust")
	var planting_sound: AudioStreamPlayer = scene.get_node("PlantingSound")
	check(planting_sound.stream.resource_path == "res://assets/audio/pouring_seeds.mp3" and not planting_sound.stream.loop, "파종에 씨앗 뿌리는 효과음을 연결한다")
	var cell: Vector2i = player.current_cell
	Fixture.stand_by(player, cell)
	grid.tile_updated.connect(func(target: Vector2i): updates.append(target))
	check(inventory.quantity("spinach_seed") == initial_seeds, "초기 씨앗 수량 보존")
	check(not grid.plant(cell, "spinach_seed") and grid.planted_seed(cell).is_empty(), "미경작 흙에는 심지 않는다")
	check(not grid.plant(Vector2i.ZERO, "spinach_seed") and not grid.plant(Vector2i(-1, -1), "spinach_seed"), "밭 밖 파종 거절")
	tap(KEY_3)
	tap(KEY_SPACE)
	check(work.is_working() and work.active_action == "till" and work.active_tool == player.bare_hands_tool and inventory.selected_slot == 2, "씨앗을 든 채 미경작 흙을 맨손으로 경작")
	check(inventory.quantity("spinach_seed") == initial_seeds and not held.visible, "대체 경작 중 씨앗을 소비하지 않고 손 아이템 숨김")
	work.cancel()
	check(held.visible and inventory.selected_id() == "spinach_seed", "취소하면 원래 선택한 씨앗 표시 복귀")
	tap(KEY_4)
	tap(KEY_SPACE)
	check(work.is_working() and work.active_action == "till" and work.active_tool == player.bare_hands_tool and inventory.selected_slot == 3, "물뿌리개를 든 채 미경작 흙을 맨손으로 경작")
	work.cancel()
	check(not grid.is_watered(cell) and inventory.selected_id() == "watering_can", "취소 후 물뿌리개 선택과 밭 상태 보존")
	tap(KEY_1)
	tap(KEY_SPACE)
	player._physics_process(3.0)
	check(grid.surface_at(cell) == Grid.Surface.TILLED and not grid.is_watered(cell), "실제 입력으로 맨손 경작 완료")
	check(scene.get_node("Farm/FarmView").bed_neighbor_mask(cell) == 15, "가운데 한 칸만 경작해도 밭 전체 외곽에만 강한 윤곽을 그린다")
	check(work.selected_cell == work.NO_CELL, "경작이 끝난 칸은 맨손 대상에서 빠진다")
	updates.clear()
	tap(KEY_3)
	tap(KEY_SPACE)
	check(work.is_working() and work.active_action == "plant", "3번 씨앗과 Space로 파종 시작")
	check(body.animation == &"plant_down" and body.sprite_frames.get_frame_count(body.animation) == 6, "파종은 봉투 잡기·몸 숙이기·뿌리기의 전용 본체를 사용한다")
	check(body.sprite_frames.get_animation_speed(body.animation) == 6.0 and not body.sprite_frames.get_animation_loop(body.animation), "파종 여섯 프레임은 1초간 한 번 재생한다")
	body.pause()
	body.frame = 3
	check(held.visible and held._working and held._work_frame == 3 and not dust.visible, "씨앗 봉투는 본체와 동기화하고 흙먼지를 만들지 않는다")
	player._physics_process(0.5)
	check(player.get_node("WorkIndicator/%Meter").value == 0.5, "파종 반초에 게이지 절반")
	check(work.progress == 0.5 and grid.planted_seed(cell).is_empty() and inventory.quantity("spinach_seed") == initial_seeds, "반쯤 작업해도 미리 파종하거나 소비하지 않는다")
	for i in range(10):
		tap(KEY_SPACE)
	check(work.progress == 0.5, "Space 중복 입력은 진행률을 초기화하지 않는다")
	tap(KEY_ESCAPE)
	work.advance(100.0)
	check(work.state == Work.State.CANCELLED and grid.planted_seed(cell).is_empty() and inventory.quantity("spinach_seed") == initial_seeds, "취소는 씨앗과 지형 보존")
	check(updates.is_empty(), "취소 시 모델 변경 신호 없음")
	check(not planting_sound.playing, "중간에 취소한 파종은 효과음을 재생하지 않는다")
	tap(KEY_SPACE)
	player._physics_process(0.999)
	check(work.is_working() and grid.planted_seed(cell).is_empty(), "1초 전에 파종하지 않는다")
	check(not planting_sound.playing, "파종 완료 전에는 효과음을 재생하지 않는다")
	player._physics_process(0.0011)
	check(work.state == Work.State.COMPLETED and grid.planted_seed(cell) == "spinach_seed", "1초 파종 완료")
	check(inventory.quantity("spinach_seed") == after_first_seed and ui.quick_slots[2].get_node("Count").text == str(after_first_seed), "완료 시 씨앗 하나만 소비하고 UI 갱신")
	check(updates == [cell] and not grid.is_watered(cell), "파종은 수분과 독립적이며 한 번만 반영")
	check(planting_sound.playing, "파종이 완료되면 씨앗 뿌리는 효과음을 재생한다")
	planting_sound.stop()
	work.advance(100.0)
	tap(KEY_3)
	tap(KEY_SPACE)
	check(not work.is_working() and not grid.is_watered(cell) and inventory.quantity("watering_can") == 1, "선택한 씨앗으로 물을 줄 수 없으면 다른 슬롯의 물뿌리개를 쓰지 않는다")
	tap(KEY_SPACE)
	check(not work.is_working() and inventory.quantity("spinach_seed") == after_first_seed and updates.size() == 1, "중복 파종·재소비 방지")
	check(not planting_sound.playing, "완료 후 중복 입력은 효과음을 재생하지 않는다")
	tap(KEY_4)
	tap(KEY_SPACE)
	check(work.is_working() and work.active_action == "water", "파종한 칸에 실제 입력으로 물 주기")
	var splash: Sprite2D = held.get_node("WaterSplash")
	for frame in 6:
		body.set_frame_and_progress(frame, 0.5)
		player.refresh_visual()
		check(splash.is_visible_in_tree() == (frame >= 2 and frame <= 4), "물줄기가 보이는 동안만 물방울 표시")
	body.frame = 3
	check(splash.is_visible_in_tree(), "물주기 중 물방울 표시")
	work.cancel()
	check(not splash.is_visible_in_tree() and not grid.is_watered(cell), "물주기 취소 즉시 물방울 제거")
	tap(KEY_SPACE)
	body.frame = 3
	check(splash.is_visible_in_tree(), "다시 물을 주면 물방울도 재생")
	player._physics_process(1.0)
	check(not splash.is_visible_in_tree(), "물주기 완료 즉시 물방울 제거")
	check(grid.is_watered(cell) and grid.planted_seed(cell) == "spinach_seed", "파종 후 물을 줘도 씨앗 상태를 유지한다")
	check(inventory.quantity("watering_can") == 1 and inventory.quantity("spinach_seed") == after_first_seed, "물 주기는 아이템을 소비하지 않는다")
	inventory.add_item("fertilizer")
	inventory.assign_slot(1, "fertilizer")
	inventory.select_slot(3)
	check(not work.try_start() and not grid.is_fertilized(cell) and inventory.quantity("fertilizer") == 1, "물뿌리개를 선택하면 다른 슬롯의 비료를 쓰지 않는다")
	inventory.select_slot(1)
	check(work.try_start() and work.active_action == "fertilize" and inventory.selected_slot == 1, "선택한 비료로만 비료 작업 시작")
	work.advance(1.0)
	check(grid.is_fertilized(cell) and inventory.quantity("fertilizer") == 0 and inventory.selected_slot == 1, "선택한 비료만 작업 완료 때 소비")
	key(KEY_RIGHT)
	player._physics_process(0.2)
	key(KEY_RIGHT, false)
	player._physics_process(0.15)
	var next: Vector2i = cell + Vector2i.RIGHT
	check(player.current_cell == next + Vector2i.UP, "다음 농지 옆으로 이동한다")
	work.select_cell(next)
	tap(KEY_1)
	tap(KEY_SPACE)
	player._physics_process(3.0)
	tap(KEY_4)
	tap(KEY_SPACE)
	player._physics_process(1.0)
	check(grid.is_watered(next) and grid.can_plant(next), "물을 먼저 준 칸에도 파종 가능")
	tap(KEY_3)
	tap(KEY_SPACE)
	player._physics_process(0.5)
	tap(KEY_TAB)
	check(ui.panel.visible and work.state == Work.State.CANCELLED, "가방 열기는 파종 취소")
	check(not work.try_start() and grid.planted_seed(next).is_empty(), "가방이 열리면 파종 불가")
	tap(KEY_TAB)
	tap(KEY_SPACE)
	tap(KEY_4)
	work.advance(100.0)
	check(grid.planted_seed(next).is_empty() and inventory.quantity("spinach_seed") == after_first_seed, "장비 변경은 파종과 소비 취소")
	tap(KEY_3)
	check(work.try_start(), "소진 직전 씨앗 작업 시작")
	inventory.consume("spinach_seed", after_first_seed - 1)
	body.frame = body.sprite_frames.get_frame_count(body.animation) - 1
	var frame_errors := FrameErrorLog.new()
	OS.add_logger(frame_errors)
	player._physics_process(1.0)
	OS.remove_logger(frame_errors)
	check(not frame_errors.saw_error, "마지막 파종 프레임에서 씨앗이 소진돼도 대기 전환 중 오류가 없다")
	check(body.animation == &"idle_down" and body.frame == 3 and not body.is_playing(), "파종 후 같은 방향의 마지막 대기 자세에 멈춘다")
	check(work.state == Work.State.COMPLETED and grid.planted_seed(next) == "spinach_seed", "마지막 씨앗도 정상 완료")
	check(grid.is_watered(next), "물 먼저 주고 파종해도 수분 유지")
	check(inventory.quantity("spinach_seed") == 0 and inventory.slot_item(2).is_empty(), "마지막 씨앗 소비 시 슬롯 해제")
	check(not held.visible and work.tool.tool_name == "맨손", "소진 후 맨손 표시")
	check(not grid.plant(next, "spinach_seed") and not grid.plant(cell, "unknown_seed"), "모델도 중복·알 수 없는 씨앗을 거절한다")
	var other: Vector2i = cell + Vector2i.UP
	grid.till(other)
	grid.fertilize(other)
	Fixture.stand_by(player, other)
	inventory.add_item("spinach_seed", 1)
	inventory.assign_slot(2, "spinach_seed")
	inventory.select_slot(2)
	check(work.try_start(), "비료가 있는 칸에도 파종 시작")
	inventory.consume("spinach_seed")
	work.advance(100.0)
	check(work.state == Work.State.CANCELLED and grid.planted_seed(other).is_empty(), "작업 중 씨앗이 없어진 경우 늦은 파종 방지")
	inventory.add_item("spinach_seed", 1)
	inventory.assign_slot(2, "spinach_seed")
	check(work.try_start(), "재획득한 씨앗으로 재시작")
	player.position = grid.cell_center(cell)
	work.advance(1.0)
	check(work.state == Work.State.CANCELLED and inventory.quantity("spinach_seed") == 1, "위치 변경 시 대상·수량 보존")
	Fixture.stand_by(player, other)
	check(work.try_start(), "원래 칸 재시작")
	player._physics_process(1.0)
	check(grid.planted_seed(other) == "spinach_seed" and grid.is_fertilized(other), "파종 후 비료 상태 보존")
	var independent = Grid.new(Vector2i(20, 12), 32)
	check(independent.planted_seed(cell).is_empty() and not independent.is_watered(cell), "새 밭의 상태는 독립적이다")
	await Fixture.finish_scene(scene)
	print("파종·물 주기 검증: %d개, 실패: %d" % [checks, failures])
	quit(1 if failures else 0)
