extends SceneTree

const MAIN := preload("res://game/main.tscn")
const Grid := preload("res://features/farm/farm_grid.gd")
var failures := 0
var checks := 0
var path := ""
var shots := ""

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func tap(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = pressed
		root.push_input(event, true)

func aim(game: Node, standing: Vector2i, direction: Vector2i) -> void:
	var player = game.get_node("Farm/Player")
	player.position = game.grid.cell_center(standing)
	player.facing = direction
	player.get_node("Tilling").clear_mouse_target()
	player.refresh_visual()

func capture(label: String) -> void:
	if shots.is_empty():
		return
	root.size = Vector2i(704, 448)
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(shots.path_join(label + ".png")) == OK, "게임 화면 기록")

func finish_action(game: Node, seconds: float) -> void:
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	if shots.is_empty():
		work.advance(seconds)
	else:
		player.set_physics_process(true)
		await create_timer(seconds * 0.5).timeout
		check(work.is_working() and work.progress > 0.0 and work.progress < 1.0, "실시간 작업 게이지 진행")
		await create_timer(seconds * 0.5 + 0.2).timeout
		player.set_physics_process(false)
		check(work.state == work.State.COMPLETED, "실시간 작업 게이지 완료")

func open_farm() -> Node:
	var game = MAIN.instantiate()
	game.save_path = path
	game.legacy_calendar_path = path + ".legacy"
	change_scene_to_node(game)
	await scene_changed
	game.get_node("Farm/Player").set_physics_process(false)
	return game

func run() -> void:
	path = OS.get_temp_dir().path_join("tiny-field-%d.save" % OS.get_process_id())
	var args := OS.get_cmdline_user_args()
	if args.size() == 1:
		shots = args[0]
	root.size = Vector2i(704, 448)
	var game = await open_farm()
	var grid = game.grid
	var inv = game.inventory
	var work = game.get_node("Farm/Player/Tilling")
	var center: Vector2i = grid.bed_rect.get_center()
	var inside := center + Vector2i.LEFT
	var added := inside + Vector2i.LEFT
	var outside := added + Vector2i.LEFT
	var shared := Grid.Boundary.edge(inside, added)
	var new_edge := Grid.Boundary.edge(added, outside)
	var original_count: int = grid.boundary.fences.size()
	inv.money = 110
	check(inv.purchase("clearing_mattock"), "개간괭이 상점 구매")
	inv.assign_slot(0, "clearing_mattock")
	inv.select_slot(0)
	check(grid.till(center) and grid.plant(center, "spinach_seed") and grid.water(center), "기존 밭 작물 준비")
	aim(game, inside, Vector2i.LEFT)
	check(grid.boundary.fences.has(shared) and grid.crosses_fence(grid.cell_center(inside), grid.cell_center(added)), "초기 울타리와 충돌")
	await capture("01-before")
	tap(KEY_SPACE)
	check(work.is_working() and work.active_action == "expand", "울타리 안에서 Space로 개간 시작")
	work.advance(1.5)
	tap(KEY_ESCAPE)
	check(not grid.is_farmland(added) and grid.boundary.fences.has(shared) and inv.quantity("wooden_fence") == 0, "취소 시 땅과 울타리 보존")
	check(inv.add_item("wood", inv.available("wood")) and inv.available("wooden_fence") == 0, "가방 가득 채우기")
	tap(KEY_SPACE)
	await finish_action(game, 3.0)
	check(grid.boundary.extra.size() == 1 and grid.can_till(added) and not grid.is_farmland(outside), "정확히 한 칸만 마른 농지로 개간")
	check(grid.boundary.fences.size() == original_count - 1 and not grid.boundary.fences.has(shared) and not grid.boundary.fences.has(new_edge), "사이 울타리만 제거, 새 외곽은 비어 있음")
	check(grid.can_move(inside, added) and grid.boundary.drops.get(added) == 1 and inv.quantity("wooden_fence") == 0, "빈 자리 없으면 새 칸에 울타리 드롭")
	check(grid.planted_crop(center) != null and grid.is_watered(center), "기존 작물과 물 보존")
	await capture("02-drop")
	check(game._save_game(), "확장 직후 실제 저장")
	unload_current_scene()
	await process_frame
	game = await open_farm()
	grid = game.grid
	inv = game.inventory
	work = game.get_node("Farm/Player/Tilling")
	check(grid.boundary.extra.has(added) and grid.boundary.drops.get(added) == 1 and not grid.boundary.fences.has(shared), "재접속 후 농지, 빠진 울타리, 드롭 복원")
	check(inv.quantity("clearing_mattock") == 1 and inv.available("wooden_fence") == 0, "재접속 후 가방 상태 일치")
	inv.select_slot(4)
	aim(game, added, Vector2i.LEFT)
	tap(KEY_SPACE)
	check(grid.boundary.drops.get(added) == 1 and not work.is_working(), "가방이 꽉 차면 줍기 보류")
	check(inv.sell({"wood": 50}), "가방 한 칸 비우기")
	tap(KEY_SPACE)
	check(work.is_working() and work.active_action == "collect_fence", "발밑 울타리 줍기 입력")
	work.advance(1.0)
	check(grid.boundary.drops.is_empty() and inv.quantity("wooden_fence") == 1, "드롭 회수 후 중복 지급 없음")
	inv.assign_slot(4, "wooden_fence")
	inv.select_slot(4)
	aim(game, added, Vector2i.LEFT)
	tap(KEY_SPACE)
	check(work.is_working() and work.active_action == "place_fence", "바라보는 변에 울타리 설치 시작 · " + work.action_hint())
	await finish_action(game, 1.0)
	check(inv.quantity("wooden_fence") == 0 and grid.boundary.fences.has(new_edge) and not grid.can_move(added, outside), "울타리 1개 소비, 설치한 변에 충돌")
	await capture("03-installed")
	check(inv.purchase("wooden_fence"), "추가 울타리 상점 구매")
	inv.assign_slot(4, "wooden_fence")
	inv.select_slot(4)
	tap(KEY_SPACE)
	check(not work.is_working() and inv.quantity("wooden_fence") == 1, "중복 설치 차단")
	check(grid.till(added) and grid.plant(added, "spinach_seed") and grid.water(added), "확장한 칸 경작·파종·급수")
	check(game._save_game(), "울타리 설치 후 실제 저장")
	unload_current_scene()
	await process_frame
	game = await open_farm()
	grid = game.grid
	inv = game.inventory
	check(grid.planted_crop(added) != null and grid.is_watered(added) and grid.boundary.fences.has(new_edge) and not grid.can_move(added, outside), "확장 칸 작물·새 울타리·충돌 재접속 복원")
	inv.select_slot(0)
	check(grid.expand_field(outside, added, inv) and inv.quantity("wooden_fence") == 2 and grid.boundary.drops.is_empty(), "직접 설치한 울타리도 재개간 시 즉시 가방으로 회수")
	check(not grid.expand_field(outside, added, inv) and inv.quantity("wooden_fence") == 2, "재시도 중복 회수 차단")
	# 오목한 모서리를 메우면 밭 두 칸과 동시에 변을 공유한다.
	var corner := added + Vector2i.UP
	var top := inside + Vector2i.UP
	inv.select_slot(4)
	check(grid.install_fence(corner, added, inv), "오목한 모서리 두 번째 울타리 설치")
	check(inv.add_item("wooden_fence", 48), "등록 스택에 울타리 49개 준비")
	check(inv.add_item("wood", inv.available("wood")), "나머지 가방 칸 채우기")
	inv.select_slot(0)
	check(grid.expand_field(corner, top, inv) and inv.quantity("wooden_fence") == 50 and grid.boundary.drops.get(corner) == 1, "두 변 중 하나만 기존 스택에 넣고 나머지 하나는 드롭")
	check(grid.has_sprinkler_plots(added + Vector2i.RIGHT) and not grid.has_sprinkler_plots(outside + Vector2i.UP), "비정형 농지의 실제 네 칸으로 스프링클러 범위 확인")
	check(not grid.expand_field(corner + Vector2i.ONE, corner, inv) and not grid.expand_field(grid.boundary.gate_cell(), center + Vector2i.DOWN, inv), "대각선 개간 및 출입구 흙길 개간 방지")
	var snapshot: Dictionary = grid.snapshot()
	var fresh = Grid.new(grid.size, grid.tile_size)
	var corrupted := snapshot.duplicate(true)
	corrupted.boundary.cells.append(grid.home.position)
	check(not fresh.restore_snapshot(corrupted, inv.catalog) and fresh.boundary.extra.is_empty(), "떨어져 있는 농지 저장 거절")
	var old: Dictionary = fresh.snapshot()
	old.erase("boundary")
	check(fresh.restore_snapshot(old, inv.catalog) and fresh.boundary.extra.is_empty() and fresh.boundary.fences.size() == original_count, "구버전 저장 기본 3×3과 울타리 복원")
	unload_current_scene()
	await process_frame
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(path + suffix)
	print("한 칸 개간·울타리 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
