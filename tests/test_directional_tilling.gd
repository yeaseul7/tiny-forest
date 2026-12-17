extends SceneTree

const Main := preload("res://game/main.tscn")
const Fixture := preload("res://tests/work_fixture.gd")
var game: Node
var player: Node2D
var work: Node
var view: Node2D
var grid: RefCounted
var checks := 0
var failures := 0

func _initialize() -> void:
	preload("res://config/farm_weeds.tres").set("chance_percent", 0) # 이 테스트는 잡초 없는 밭을 사용한다.
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func tap(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		root.push_input(event, true)

func open_field(length: int) -> void:
	if is_instance_valid(game):
		game.free()
	game = Main.instantiate()
	root.add_child(game)
	grid = game.grid
	player = game.get_node("Farm/Player")
	work = player.get_node("Tilling")
	view = game.get_node("Farm/FarmView")
	player.set_physics_process(false)
	var id: String = ["iron_hoe", "pitchfork", "wheel_hoe"][length - 1]
	var inv = game.inventory
	inv.progression.restore({"levels": {"farming": inv.required_level(id)}})
	inv.money = inv.catalog[id].buy_price
	check(inv.purchase(id) and inv.assign_slot(0, id), "상점에서 산 실제 도구를 퀵슬롯에 장착 · " + id)

func aim(offset: Vector2i, facing: Vector2i) -> void:
	var cell: Vector2i = grid.bed_rect.position + offset
	Fixture.stand_by(player, cell, facing)
	Fixture.point_at(game, grid.cell_center(cell))
	work.update_target()

func check_preview_and_cancellation() -> void:
	open_field(3)
	var bed: Vector2i = grid.bed_rect.position
	for facing: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var start := Vector2i.ONE - facing
		aim(start, facing)
		check(view.till_row == [bed + start, bed + start + facing, bed + start + 2 * facing] and view.tillable_cells.is_empty(), "네 방향에서 실제 경작할 세 칸만 표시 · %s" % facing)
		Fixture.point_at(game, grid.cell_center(bed + start + 2 * facing))
		check(work.selected_cell == work.NO_CELL and view.till_row.is_empty(), "줄 끝을 첫 칸 선택 거리 밖에서 직접 겨냥할 수 없음")

	var start := bed + Vector2i.DOWN
	aim(Vector2i.DOWN, Vector2i.RIGHT)
	# 캐릭터 시선과 마우스로 선택한 첫 칸의 방향이 다른 경우에도 미리보기 그대로 시작한다.
	player.facing = Vector2i.UP
	player.refresh_visual()
	var upright := [start, start + Vector2i.UP]
	check(view.till_row == upright, "같은 첫 칸에서 시선만 바꾸면 줄 방향 변경")
	tap(KEY_SPACE)
	Fixture.point_at(game, grid.cell_center(bed + Vector2i.ONE))
	work.advance(0.75)
	check(player.facing == Vector2i.UP and work.work_cell == start and view.till_row == upright and is_equal_approx(work.progress, 0.5), "작업 중 마우스를 옮겨도 시선과 범위를 고정하고 게이지 하나만 진행")
	tap(KEY_4)
	work.advance(2.0)
	check(work.state == work.State.CANCELLED and work.progress == 0.0 and upright.all(grid.can_till) and view.till_row.is_empty(), "장비 교체로 줄 전체 취소")
	tap(KEY_1)
	aim(Vector2i.DOWN, Vector2i.RIGHT)
	tap(KEY_SPACE)
	work.advance(1.49)
	tap(KEY_I)
	work.advance(2.0)
	check(work.state == work.State.CANCELLED and view.till_row.is_empty() and [start, start + Vector2i.RIGHT, start + Vector2i.RIGHT * 2].all(grid.can_till), "완료 직전 가방을 열면 세 칸 모두 미경작")
	tap(KEY_I)

	aim(Vector2i.DOWN, Vector2i.RIGHT)
	tap(KEY_SPACE)
	grid.till(start + Vector2i.RIGHT)
	work.advance(1.5)
	check(work.state == work.State.CANCELLED and grid.can_till(start) and grid.can_till(start + 2 * Vector2i.RIGHT), "작업 도중 막힌 칸이 생기면 남은 칸만 부분 경작하지 않는다")
	aim(Vector2i.DOWN, Vector2i.RIGHT)
	check(view.till_row == [start], "이미 간 흙을 건너뛰지 않고 첫 칸만 표시")
	var middle := start + Vector2i.RIGHT
	grid.plant(middle, "spinach_seed")
	grid.water(middle)
	grid.advance_growth(600)
	check(grid.can_harvest(middle) and view.till_row == [start], "중간에 작물이 있는 줄은 작물 앞까지만 표시")
	aim(Vector2i.ONE, Vector2i.RIGHT)
	tap(KEY_SPACE)
	check(not work.is_working() and view.work_target == work.NO_CELL and view.till_row.is_empty() and grid.can_harvest(middle), "첫 칸의 작물을 표시하거나 건너뛰거나 맨손 수확으로 대체하지 않는다")
	aim(Vector2i.DOWN, Vector2i.RIGHT)
	tap(KEY_SPACE)
	work.advance(1.49)
	check(work.is_working() and grid.can_till(start), "한 칸만 가는 경우에도 원래 작업 시간 적용")
	work.advance(0.01)
	check(work.state == work.State.COMPLETED and not grid.can_till(start) and grid.can_harvest(middle) and grid.can_till(start + 2 * Vector2i.RIGHT), "가로막힌 한 칸만 경작하고 나머지 흙·작물 보존")
	tap(KEY_SPACE)
	check(not work.is_working(), "이미 간 첫 칸에서 작업 재시작 불가")

func check_keyboard_and_locked_commit() -> void:
	open_field(3)
	var first: Vector2i = grid.bed_rect.position + Vector2i.DOWN
	Fixture.stand_by(player, first, Vector2i.RIGHT)
	work.clear_mouse_target()
	player.refresh_visual()
	var row := [first, first + Vector2i.RIGHT, first + 2 * Vector2i.RIGHT]
	check(view.till_row == row, "마우스 없이 캐릭터 바로 앞 칸부터 줄 표시")
	tap(KEY_SPACE)
	var other := first + Vector2i.UP
	Fixture.point_at(game, grid.cell_center(other))
	work.advance(1.5)
	check(work.state == work.State.COMPLETED and row.all(func(cell): return not grid.can_till(cell)) and grid.can_till(other), "커서를 다른 줄로 옮겨도 시작할 때의 세 칸만 완료")
	work.clear_mouse_target()
	player.refresh_visual()
	tap(KEY_SPACE)
	check(not work.is_working() and view.till_row.is_empty(), "키보드로 막힌 첫 칸 너머의 다른 밭을 자동 선택하지 않는다")
	var outside: Vector2i = grid.bed_rect.position - Vector2i.ONE
	Fixture.stand_by(player, outside, Vector2i.RIGHT)
	tap(KEY_SPACE)
	check(not work.is_working() and view.till_row.is_empty(), "밭 밖의 첫 칸에서 경작 시작 불가")

func check_bed(length: int, mix_directions: bool, expected_uses: int, expected_seconds: float) -> void:
	open_field(length)
	var starts: Array[Vector2i] = []
	var directions: Array[Vector2i] = []
	for y in 3:
		starts.append(Vector2i(0, y))
		directions.append(Vector2i.RIGHT)
		if length == 2 and not mix_directions:
			starts.append(Vector2i(2, y))
			directions.append(Vector2i.RIGHT)
	if mix_directions:
		starts.append_array([Vector2i(2, 0), Vector2i(2, 2)])
		directions.append_array([Vector2i.DOWN, Vector2i.DOWN])
	var initial_xp: int = game.inventory.progression.farming_xp
	var committed: Array[Vector2i] = []
	var expected_row: Array[Vector2i] = []
	grid.tile_updated.connect(func(cell: Vector2i):
		check(expected_row.has(cell) and expected_row.all(func(target: Vector2i): return not grid.can_till(target)), "첫 칸 갱신 신호에서 줄 전체가 이미 경작됨")
		committed.append(cell))
	var total_ticks := 0
	var uses := 0
	for i in starts.size():
		aim(starts[i], directions[i])
		expected_row.assign(view.till_row)
		tap(KEY_SPACE)
		check(not expected_row.is_empty() and work.is_working(), "미리 본 줄에서 한 번의 Space로 시작")
		var previous_count := committed.size()
		var ticks := 0
		var kept_soil := true
		while work.is_working() and ticks < 2 * Engine.physics_ticks_per_second:
			kept_soil = kept_soil and expected_row.all(grid.can_till)
			work.advance(1.0 / Engine.physics_ticks_per_second)
			ticks += 1
		check(kept_soil, "게이지 완료 전에는 모든 칸 미경작")
		total_ticks += ticks
		uses += int(work.state == work.State.COMPLETED)
		check(committed.slice(previous_count) == expected_row, "미리 본 각 칸에 한 번씩 갱신")
	check(committed.size() == 9 and uses == expected_uses and total_ticks == roundi(expected_seconds * Engine.physics_ticks_per_second), "3×3 밭 경작 횟수·시간")
	print("길이 %d · 방향 혼합 %s · 완료 %d회 · %d틱 · %.1f초" % [length, mix_directions, uses, total_ticks, float(total_ticks) / Engine.physics_ticks_per_second])
	# 쇠스랑으로 두 칸씩 갈아도 실제 경작한 아홉 칸만큼 지급한다.
	if length == 2:
		check(game.inventory.progression.farming_xp == initial_xp + 9, "줄 경작 경험치는 작업 횟수와 무관하게 칸 수로 집계")

func capture(length: int, folder: String) -> void:
	open_field(length)
	aim(Vector2i.DOWN, Vector2i.RIGHT)
	for i in 15:
		await process_frame
	# 창 포커스와 카메라가 자리 잡은 뒤 같은 첫 칸을 가리키고 그려진 프레임을 읽는다.
	for i in 3:
		Fixture.point_at(game, grid.cell_center(grid.bed_rect.position + Vector2i.DOWN))
		work.update_target()
		await process_frame
	await RenderingServer.frame_post_draw
	var id: String = game.inventory.selected_id()
	check(view.till_row.size() == length or (length == 1 and work.selected_cell != work.NO_CELL), "촬영 직전 경작 대상 확인")
	tap(KEY_SPACE)
	work.advance(0.4)
	player.refresh_visual()
	await RenderingServer.frame_post_draw
	check(player.get_node("HeldItem").visible and work.is_working(), "작업 중 실제 장착 스프라이트 확인")
	check(root.get_texture().get_image().save_png(folder.path_join(id + "_tilling.png")) == OK, "장착·경작 화면 저장")

func check_iron_hoe() -> void:
	open_field(1)
	var bed: Vector2i = grid.bed_rect.position
	for y in 3:
		for x in 3:
			var offset := Vector2i(x, y)
			aim(offset, Vector2i.RIGHT)
			tap(KEY_SPACE)
			work.advance(0.99)
			check(work.is_working() and grid.can_till(bed + offset), "철제 괭이 완료 직전까지 미경작")
			work.advance(0.01)
			check(work.state == work.State.COMPLETED and not grid.can_till(bed + offset), "철제 괭이 1초에 한 칸 완료")

func run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(704, 448)
	check_iron_hoe()
	check_preview_and_cancellation()
	check_keyboard_and_locked_commit()
	check_bed(2, true, 5, 6.0)
	check_bed(2, false, 6, 7.2)
	check_bed(3, false, 3, 4.5)
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--capture":
		for length in [1, 2, 3]:
			await capture(length, args[1])
	game.free()
	print("방향성 경작 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
