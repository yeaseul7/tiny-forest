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
	preload("res://tests/work_fixture.gd").finish_first_greeting(game)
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
	var inside := center + Vector2i(-1, 1)
	var added := inside + Vector2i.LEFT
	var outside := added + Vector2i.LEFT
	check(grid.bed_rect.size == Vector2i(3, 3) and grid.boundary.posts.is_empty() and grid.fence_segments().is_empty(), "새 밭은 울타리와 충돌벽 없이 3×3으로 시작")
	check(inv.quantity(grid.FENCE_ITEM) == 0 and grid.boundary.drops.is_empty(), "시작 가방과 바닥에 무료 울타리가 없음")
	for side: Vector2i in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		check(grid.can_move(center + side, center + side * 2) and grid.can_move(center + side * 2, center + side), "빈 밭의 네 방향으로 드나들 수 있음")
	# 첫 밭의 남서쪽 칸에서 집 앞을 지나 평지 안쪽까지 연속 개간한다.
	var meadow_grid := Grid.new(grid.size, grid.tile_size)
	var farmer = preload("res://features/inventory/inventory.gd").new(preload("res://config/initial_inventory.tres"))
	farmer.add_item("mattock")
	farmer.assign_slot(0, "mattock")
	farmer.select_slot(0)
	var from_cell := Vector2i(center.x - 1, center.y + 1)
	for i in 6:
		var next := from_cell + Vector2i.LEFT
		check(meadow_grid.expand_field(next, from_cell, farmer), "마을길을 건너지 않고 서쪽으로 여섯 칸 개간")
		from_cell = next
	check(meadow_grid.farm_meadow.has_point(from_cell), "개간한 밭이 확장 평지 안으로 연결된다")
	await capture("00-new-farm")
	inv.money = 240
	check(not inv.purchase("mattock"), "농사 Lv.1에는 괭이 구매 불가")
	inv.progression.levels.farming = 2
	check(inv.purchase("mattock"), "농사 Lv.2 괭이 상점 구매")
	inv.assign_slot(0, "mattock")
	check(inv.purchase(grid.FENCE_ITEM, 3), "첫 울타리는 상점에서 구매")
	inv.assign_slot(4, grid.FENCE_ITEM)
	inv.select_slot(4)
	aim(game, inside, Vector2i.LEFT)
	tap(KEY_SPACE)
	work.advance(1.0)
	check(grid.boundary.posts.size() == 1 and grid.boundary.posts.has(added) and inv.quantity(grid.FENCE_ITEM) == 2, "첫 수동 설치가 한 칸에 기둥 한 개만 생성")
	for neighbor: Vector2i in [added + Vector2i.UP, added + Vector2i.UP * 2]:
		check(grid.install_fence(neighbor, neighbor + Vector2i.RIGHT, inv), "연결과 회수를 검증할 이웃 기둥 설치")
	var original_count: int = grid.boundary.posts.size()
	inv.select_slot(0)
	check(grid.till(center) and grid.plant(center, "spinach_seed") and grid.water(center), "기존 밭 작물 준비")
	aim(game, inside, Vector2i.LEFT)
	work.update_target()
	tap(KEY_SPACE)
	check(not work.is_working() and not grid.expand_field(added, inside, inv) and grid.boundary.posts.has(added), "기둥이 있으면 괭이로 개간하거나 회수할 수 없음")
	check(grid.crosses_fence(grid.cell_center(inside), grid.cell_center(added)), "직접 설치한 울타리와 충돌")
	await capture("01-before")
	tap(KEY_B)
	tap(KEY_SPACE)
	var editor = game.get_node("HUD/Inventory/%StructureEditor")
	check(editor.visible and editor.item_id == grid.FENCE_ITEM and editor.source == added, "B 편집 모드에서 Space로 기둥 선택")
	tap(KEY_B)
	check(not grid.boundary.posts.has(added) and inv.quantity(grid.FENCE_ITEM) == 1, "선택 후 B로 기둥 한 개 보관")
	tap(KEY_ESCAPE)
	# 이전 저장에서 바닥에 남은 울타리를 재현한다.
	check(inv.consume(grid.FENCE_ITEM), "바닥 드롭 준비")
	grid.boundary.drops[added] = 1
	aim(game, inside, Vector2i.LEFT)
	work.update_target()
	tap(KEY_SPACE)
	check(work.is_working() and work.active_action == "expand", "기둥을 치운 뒤 개간 시작")
	var dig: AudioStreamPlayer = game.get_node("Farm/Player/HoeDust/DigSound")
	game.get_node("Farm/Player/Visual").frame = 3
	check(dig.playing, "개간할 때 괭이가 땅에 닿으면 흙 파는 소리가 난다")
	work.advance(1.5)
	tap(KEY_ESCAPE)
	check(not dig.playing, "개간을 취소하면 흙 파는 소리가 멈춘다")
	check(not grid.is_farmland(added) and grid.boundary.drops.has(added) and inv.quantity("wooden_fence") == 0, "취소 시 땅과 바닥 드롭 보존")
	check(inv.add_item("wood", inv.available("wood")) and inv.available("wooden_fence") == 0, "가방 가득 채우기")
	tap(KEY_SPACE)
	await finish_action(game, 3.0)
	check(grid.boundary.extra.size() == 1 and grid.can_till(added) and not grid.is_farmland(outside), "정확히 한 칸만 마른 농지로 개간")
	check(grid.boundary.posts.size() == original_count - 1 and not grid.boundary.posts.has(added) and not grid.boundary.posts.has(outside), "개간 후 이웃 기둥 보존")
	check(grid.can_move(inside, added) and grid.boundary.drops.get(added) == 1 and inv.quantity("wooden_fence") == 0, "기존 드롭 유지")
	check(grid.planted_crop(center) != null and grid.is_watered(center), "기존 작물과 물 보존")
	await capture("02-drop")
	check(game._save_game(), "확장 직후 실제 저장")
	unload_current_scene()
	await process_frame
	game = await open_farm()
	grid = game.grid
	inv = game.inventory
	work = game.get_node("Farm/Player/Tilling")
	check(grid.boundary.extra.has(added) and grid.boundary.drops.get(added) == 1 and not grid.boundary.posts.has(added), "재접속 후 농지, 빠진 울타리, 드롭 복원")
	check(inv.quantity("mattock") == 1 and inv.available("wooden_fence") == 0, "재접속 후 가방 상태 일치")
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
	check(work.is_working() and work.active_action == "place_fence", "바라보는 칸에 기둥 설치 시작 · " + work.action_hint())
	await finish_action(game, 1.0)
	check(inv.quantity("wooden_fence") == 0 and grid.boundary.posts.has(outside) and not grid.can_move(added, outside), "울타리 1개 소비, 설치한 기둥에 충돌")
	await capture("03-installed")
	check(inv.purchase("wooden_fence"), "추가 울타리 상점 구매")
	inv.assign_slot(4, "wooden_fence")
	inv.select_slot(4)
	tap(KEY_SPACE)
	check(not work.is_working() and inv.quantity("wooden_fence") == 1, "중복 설치 차단")
	inv.select_slot(0)
	aim(game, inside, Vector2i.LEFT)
	work.update_target()
	check(work.action_hint().contains("땅 갈기"), "개간된 칸은 같은 괭이로 경작 안내")
	tap(KEY_SPACE)
	check(work.is_working() and work.active_action == "till", "같은 괭이로 두 번째 입력에서 경작")
	work.advance(1.49)
	check(grid.can_till(added), "괭이 경작 1.5초 전에는 땅 보존")
	work.advance(0.02)
	check(grid.plant(added, "spinach_seed") and grid.water(added), "확장한 칸 경작·파종·급수")
	check(game._save_game(), "울타리 설치 후 실제 저장")
	unload_current_scene()
	await process_frame
	game = await open_farm()
	grid = game.grid
	inv = game.inventory
	check(grid.planted_crop(added) != null and grid.is_watered(added) and grid.boundary.posts.has(outside) and not grid.can_move(added, outside), "확장 칸 작물·새 울타리·충돌 재접속 복원")
	inv.select_slot(0)
	check(grid.remove_structure(grid.FENCE_ITEM, outside, inv, true) and grid.expand_field(outside, added, inv) and inv.quantity("wooden_fence") == 2 and grid.boundary.drops.is_empty(), "기둥 보관 후 개간해도 중복 지급 없음")
	check(not grid.expand_field(outside, added, inv) and inv.quantity("wooden_fence") == 2, "재시도 중복 회수 차단")
	# 오목한 칸이어도 기둥 하나와 자동 연결 난간의 수량은 독립적이다.
	var corner := added + Vector2i.UP
	var top := inside + Vector2i.UP
	var neighbors: Array[Vector2i] = grid.boundary.connections(corner)
	check(grid.boundary.posts.has(corner) and neighbors.has(Vector2i.UP), "개간 전 이웃 기둥과 연결")
	check(grid.remove_structure(grid.FENCE_ITEM, corner, inv, true) and grid.expand_field(corner, top, inv) and inv.quantity("wooden_fence") == 3 and not grid.boundary.drops.has(corner), "한 칸의 기둥 한 개만 회수")
	check(not grid.boundary.connections(corner + Vector2i.UP).has(Vector2i.DOWN), "개간 직후 이웃 난간 갱신")
	check(grid.has_sprinkler_plots(inside) and not grid.has_sprinkler_plots(outside + Vector2i.UP), "비정형 농지의 실제 네 칸으로 스프링클러 범위 확인")
	var diagonal := corner + Vector2i(-1, -1)
	check(not grid.expand_field(diagonal, corner, inv) and not grid.is_farmland(diagonal), "대각선의 빈칸은 개간할 수 없음")
	var gate: Vector2i = grid.boundary.gate_cell()
	var inside_gate := gate + Vector2i.LEFT
	check(grid.expansion_error(gate, inside_gate) == "밭 출입구는 비워 두세요." and not grid.expand_field(gate, inside_gate, inv), "동쪽 출입구에서 괭이로 개간해도 거절")
	check(not grid.is_farmland(gate) and grid.can_move(inside_gate, gate), "개간 시도 뒤에도 출입구로 걸어 나갈 수 있음")
	await check_post_building(game)
	var snapshot: Dictionary = grid.snapshot()
	var fresh = Grid.new(grid.size, grid.tile_size)
	var corrupted := snapshot.duplicate(true)
	corrupted.boundary.cells.append(grid.home.position)
	check(not fresh.restore_snapshot(corrupted, inv.catalog) and fresh.boundary.extra.is_empty(), "떨어져 있는 농지 저장 거절")
	var old: Dictionary = fresh.snapshot()
	old.erase("boundary")
	check(fresh.restore_snapshot(old, inv.catalog) and fresh.boundary.extra.is_empty() and fresh.boundary.posts.is_empty(), "울타리 기록이 없는 저장은 열린 3×3으로 복원")
	check_edge_migration(grid, inv, center)
	unload_current_scene()
	await process_frame
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(path + suffix)
	print("한 칸 개간·울타리 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))


func check_post_building(game: Node) -> void:
	var grid = game.grid
	var inv = game.inventory
	var work = game.get_node("Farm/Player/Tilling")
	var view = game.get_node("Farm/FarmView")
	var site := Vector2i(-1, -1)
	for y in range(grid.home.position.y + 2, grid.home.end.y - 2):
		for offset in range(grid.home.size.x - 4):
			var x: int = grid.home.position.x + 2 + posmod(grid.home.size.x / 2 - 2 + offset, grid.home.size.x - 4)
			var candidate := Vector2i(x, y)
			var free := true
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var cell := candidate + Vector2i(dx, dy)
					if not grid.fence_placement_error(cell + Vector2i.UP, cell).is_empty() or not grid.boundary.connections(cell).is_empty():
						free = false
			if free:
				site = candidate
				break
		if site.x >= 0:
			break
	check(site.x >= 0, "독립 기둥과 네 방향 이웃의 빈 자리")
	if site.x < 0:
		return
	inv.money = 100
	check(inv.purchase("wooden_fence", 7), "연속 설치할 기둥 구매")
	inv.assign_slot(4, "wooden_fence")
	inv.select_slot(4)
	var count: int = inv.quantity("wooden_fence")
	aim(game, site + Vector2i.DOWN, Vector2i.UP)
	tap(KEY_SPACE)
	work.advance(0.5)
	tap(KEY_ESCAPE)
	check(not grid.boundary.posts.has(site) and inv.quantity("wooden_fence") == count, "설치 취소 시 기둥·난간·소비 없음")
	check(not game.get_node("StructurePlacement").active(), "Esc로 진행 중 울타리 작업과 설치 모드를 함께 종료")
	tap(KEY_5)
	for dir: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.UP, Vector2i.LEFT, Vector2i.DOWN]:
		var cell := site + dir
		var approach := dir if dir != Vector2i.ZERO else Vector2i.DOWN
		aim(game, cell + approach, -approach)
		game._process(0)
		check(view.fence_preview == cell and view._preview_allowed, "미리보기 칸 일치")
		check(view._fence_ghost.get_child_count() == 1 + grid.boundary.connections(cell).size(), "예상 난간과 기둥 표시")
		if dir == Vector2i.UP:
			await capture_layout(game, site, "06-preview", true)
		tap(KEY_SPACE)
		work.advance(1)
		if dir != Vector2i.ZERO:
			check(grid.boundary.connections(site).has(dir) and grid.boundary.connections(cell).has(-dir), "양 끝에서 같은 난간 연결")
		else:
			check(grid.boundary.connections(site).is_empty(), "첫 칸에는 기둥 하나")
			await capture_layout(game, site, "04-single")
		count -= 1
		check(inv.quantity("wooden_fence") == count and not grid.can_move(cell + approach, cell), "기둥당 한 개 소비와 충돌")
		if dir != Vector2i.ZERO:
			var label: String = {Vector2i.RIGHT: "05-line", Vector2i.UP: "07-corner", Vector2i.LEFT: "08-tee", Vector2i.DOWN: "09-cross"}[dir]
			await capture_layout(game, site, label)
	var rail_mid: Vector2 = grid.cell_center(site) + Vector2.RIGHT * grid.tile_size * 0.5
	check(grid.crosses_fence(rail_mid - Vector2.DOWN * 8, rail_mid + Vector2.DOWN * 8), "기둥 사이 가로대 통과 차단")
	inv.select_slot(0)
	aim(game, site + Vector2i.RIGHT * 2, Vector2i.LEFT)
	tap(KEY_SPACE)
	check(not work.is_working() and grid.boundary.connections(site).size() == 4, "괭이로 기둥 철거 불가")
	inv.select_slot(5)
	tap(KEY_SPACE)
	check(inv.selected_id().is_empty() and not work.is_working() and grid.boundary.connections(site).size() == 4, "맨손 Space로 기둥 철거 불가")
	tap(KEY_B)
	tap(KEY_SPACE)
	tap(KEY_B)
	tap(KEY_ESCAPE)
	check(grid.boundary.connections(site).size() == 3 and inv.quantity("wooden_fence") == count + 1, "철거 후 T자 모양과 아이템 보존")
	await capture_layout(game, site, "10-lift")
	check(not grid.crosses_fence(rail_mid - Vector2.DOWN * 8, rail_mid + Vector2.DOWN * 8), "떼어 낸 가로대의 통행 복원")
	inv.select_slot(4)
	var diagonal := site + Vector2i(1, -1)
	check(grid.install_fence(diagonal, diagonal + Vector2i.RIGHT, inv), "모서리 이웃 기둥 설치")
	check(not grid.boundary.connections(site).has(Vector2i(1, -1)) and grid.boundary.connections(site).size() == 3, "대각선으로 난간이 늘지 않음")
	check(grid.boundary.connections(site + Vector2i.UP).size() == 2, "꺾인 두 방향 연결")

func capture_layout(game: Node, site: Vector2i, label: String, preview := false) -> void:
	if shots.is_empty():
		return
	var inv = game.inventory
	var equipped: int = inv.selected_slot
	if not preview:
		inv.select_slot(5)
		aim(game, site + Vector2i(2, 1), Vector2i.LEFT)
	game._process(0.0)
	game.set_process(false)
	var camera: Camera2D = game.get_node("Farm/Camera2D")
	camera.position = game.grid.cell_center(site) + Vector2.UP * 8
	camera.force_update_scroll()
	game.get_node("Farm/FarmView").queue_redraw()
	await create_timer(0.25).timeout
	await capture(label)
	game.set_process(true)
	inv.select_slot(equipped)

func check_edge_migration(grid: RefCounted, inv: RefCounted, center: Vector2i) -> void:
	var fresh := Grid.new(grid.size, grid.tile_size)
	var old := fresh.snapshot()
	var added: Vector2i = center + Vector2i.LEFT * 2
	var outside: Vector2i = added + Vector2i.UP
	# 오목한 한 칸에 맞닿은 옛 가로·세로 울타리 두 개.
	old.boundary = {"cells": [added], "fences": [Vector3i(added.x, added.y, 0), Vector3i(outside.x + 1, outside.y, 1)], "drops": {added: 1}}
	check(fresh.restore_snapshot(old, inv.catalog), "변 단위 옛 저장 마이그레이션")
	var total := fresh.boundary.posts.size()
	for amount: int in fresh.boundary.drops.values():
		total += amount
	check(fresh.boundary.posts.has(outside) and total == 3, "겹친 울타리와 기존 드롭 수량 보존")
	fresh.clear_legacy_post_conflicts(fresh.cell_center(outside), [])
	check(not fresh.boundary.posts.has(outside) and fresh.boundary.drops.has(center), "예전 플레이어 위치와 겹친 기둥을 회수 가능하게 보존")
	var restored := fresh.snapshot()
	check(restored.boundary.has("posts") and not restored.boundary.has("fences") and fresh.restore_snapshot(restored, inv.catalog) and fresh.snapshot().boundary == restored.boundary, "두 번째 로드에서도 같은 칸과 수량")
