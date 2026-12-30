extends "res://tests/test_mouse_placement.gd"

# 시작 집의 기본 위치(밭 서쪽), 이동 범위, 겹침 거절, 편집기 이동, 저장 왕복을 검증한다.
const Grid := preload("res://features/farm/farm_grid.gd")
var shots := ""

func capture(label: String) -> void:
	if shots.is_empty():
		return
	await process_frame
	RenderingServer.force_draw(false)
	check(root.get_texture().get_image().save_png(shots.path_join(label + ".png")) == OK, "화면 캡처 " + label)

func reachable(grid: RefCounted, from: Vector2i, to: Vector2i) -> bool:
	var seen := {from: true}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var here: Vector2i = queue.pop_front()
		if here == to:
			return true
		for step: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next := here + step
			if not seen.has(next) and grid.home.has_point(next) and grid.can_move(here, next):
				seen[next] = true
				queue.append(next)
	return false

func run() -> void:
	var args := OS.get_cmdline_user_args()
	shots = args[0] if not args.is_empty() else ""
	root.size = Vector2i(704, 448)
	check_grid_rules()
	start_game()
	await process_frame
	await create_timer(0.3).timeout
	var original_door: Vector2 = game.grid.cabin_door
	await check_room(false)
	await check_editor_move()
	check(not original_door.is_equal_approx(game.grid.cabin_door), "집을 옮기면 실제 문 위치도 바뀜")
	await check_room(true)
	await process_frame
	game.free()
	await process_frame
	print("시작 집 배치 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func check_grid_rules() -> void:
	var grid := Grid.new(Vector2i(64, 64), 32)
	var inv = preload("res://features/inventory/inventory.gd").new(preload("res://config/initial_inventory.tres"))
	var lot: Rect2i = grid.cabin_lot
	var bed: Rect2i = grid.bed_rect
	var margin: Vector2i = grid.layout.cabin_move_margin
	check(lot.size == Vector2i(2, 2) and lot.end.x == bed.position.x - 1, "새 게임 시작 집은 잔디 한 칸을 두고 밭 서쪽에 배치")
	check(lot.end.y == bed.position.y - 1, "시작 텐트는 밭 북서쪽에 가까이 배치")
	var front: Rect2i = grid.cabin_front(lot.position)
	check(reachable(grid, front.position, grid.boundary.gate_cell() + Vector2i.DOWN) and reachable(grid, front.position + Vector2i.RIGHT, grid.bed_rect.get_center() + Vector2i(0, 3)), "집 문 앞에서 밭 출입구까지 이어짐")
	var lane: PackedVector2Array = grid.village_paths.cabin
	check(lane.size() > 2 and lane[-1].is_equal_approx(grid.village_paths.junction_at(lane[-1].y)), "텐트 입구에서 큰길까지 연결")
	check(lane[-1].y < bed.position.y * grid.tile_size and not grid.village_paths.cabin_cells.keys().any(func(cell: Vector2i): return grid.is_farmland(cell)), "텐트 진입로가 밭 북쪽으로 우회")
	var route_cell := Vector2i(bed.get_center().x, bed.position.y - 1)
	check(grid.village_paths.cabin_cells.has(route_cell) and not grid.can_place_chest(route_cell, route_cell + Vector2i.DOWN) and not grid.fence_placement_error(route_cell + Vector2i.DOWN, route_cell).is_empty(), "텐트 진입로에는 보관 상자와 울타리를 설치할 수 없음")
	check(not grid.expansion_error(route_cell, route_cell + Vector2i.DOWN).is_empty(), "밭을 확장해도 텐트 진입로는 개간할 수 없음")
	var bed_west := Vector2i(bed.position.x - 1, bed.get_center().y)
	check(not grid.village_paths.cabin_cells.has(bed_west) and grid.surface_at(bed_west) == grid.Surface.GRASS, "집과 밭 사이의 서쪽 한 칸은 풀밭 유지")
	var gate: Vector2i = grid.boundary.gate_cell()
	check(grid.village_paths.gate[0].x == bed.end.x * grid.tile_size and grid.surface_at(gate) == grid.Surface.SOIL and reachable(grid, front.position, gate), "동쪽 샛길에서 밭으로 들어갈 수 있음")
	for i in range(1, lane.size()):
		check(grid.walk_to(lane[i - 1], lane[i]).is_equal_approx(lane[i]), "텐트 진입로를 따라 통행")
	check(not grid.can_move(front.position, front.position + Vector2i.UP), "집 정면 벽 통과 차단")
	check(grid.cabin_range() == bed.grow_individual(margin.x, margin.y, margin.x, margin.y).intersection(grid.home), "이동 범위는 밭 기준 가로·세로 여유 칸")
	var standing := front.position + Vector2i.DOWN * 2
	var source := lot.position
	# 범위 안 빈 풀밭으로 이동.
	var destination := lot.position + Vector2i(-4, 3)
	check(grid.cabin_move_error(source, destination, standing).is_empty(), "범위 안 이동 허용")
	# 범위 밖.
	var bounds: Rect2i = grid.cabin_range()
	var outside := Vector2i(bounds.position.x - 1, lot.position.y)
	check(grid.cabin_move_error(source, outside, standing).contains("%d" % margin.x), "가로 범위 밖 거절")
	var low := Vector2i(lot.position.x, bounds.end.y - 2)
	check(not grid.cabin_move_error(source, low, standing).is_empty(), "문 앞 한 줄이 범위 밖이면 거절")
	# 밭·울타리와 겹침.
	check(not grid.cabin_move_error(source, bed.position, standing).is_empty(), "밭과 겹치는 자리 거절")
	var blocked_entry := bed.position + Vector2i.UP * grid.CABIN_SIZE.y
	check(grid.cabin_move_error(source, blocked_entry, standing) == grid.tr("집 문 앞은 비워 두세요."), "밭이 텐트 입구를 막는 자리 거절")
	var beside := Vector2i(bed.position.x - 2, bed.position.y)
	check(grid.cabin_move_error(source, beside, standing).is_empty(), "울타리가 없는 밭 바로 옆 허용")
	check(not grid.cabin_move_error(source, Vector2i(bed.end.x, bed.position.y + 1), bed.end + Vector2i(0, 2)).is_empty(), "밭 동쪽 중심길 위 집 이동 거절")
	grid.boundary.posts[beside + Vector2i.RIGHT] = true
	check(grid.cabin_move_error(source, beside, standing) == grid.tr("울타리와 겹칩니다."), "설치한 울타리 기둥과 겹치면 거절")
	grid.boundary.posts.clear()
	# 다른 구조물과 겹침.
	check(not grid.cabin_move_error(source, grid.headman_lot.position, standing).is_empty(), "이장님 댁과 겹치는 자리 거절")
	check(grid.woody_lot.has_area() and not grid.woody_lot.intersects(lot.merge(front)), "우디 집은 시작 집과 문 앞을 피함")
	var woody_error: String = grid.cabin_move_error(source, grid.woody_lot.position, standing)
	var woody_front: String = grid.cabin_move_error(source, grid.woody_lot.position + Vector2i(0, -2), standing)
	check(woody_error == grid.tr("우디 집과 출입구는 비워 두세요."), "우디 집과 겹치는 자리 거절")
	check(not woody_front.is_empty(), "문 앞이 우디 집에 걸리는 자리 거절")
	var bench_cell := destination + Vector2i.RIGHT
	grid.bench_bounds = Rect2(Vector2(bench_cell) * 32, Vector2(1, 2) * 32)
	check(grid.cabin_move_error(source, destination, standing) == grid.tr("제작대와 겹칩니다."), "제작대와 겹치는 자리 거절")
	grid.bench_bounds = Rect2()
	check(grid.cabin_move_error(source, destination, destination) == grid.tr("캐릭터가 서 있는 칸은 비워 두세요."), "캐릭터가 선 칸 거절")
	check(not grid.remove_structure(grid.CABIN_ID, source, inv, true) and not grid.remove_structure(grid.CABIN_ID, source, inv, false), "집은 보관·폐기 불가")
	check(grid.structure_kind_at(source + Vector2i.ONE) == grid.CABIN_ID, "집터 칸은 시작 집으로 선택")
	# 실제 이동과 충돌 갱신.
	var moved := [false]
	grid.cabin_moved.connect(func(): moved[0] = true)
	check(grid.move_structure(grid.CABIN_ID, source + Vector2i.RIGHT, destination + Vector2i.RIGHT, standing, 0, inv) and grid.cabin_lot.position == destination and moved[0], "잡은 칸 기준으로 집 이동")
	check(grid.can_move(front.position, front.position + Vector2i.UP) and not grid.can_move(grid.cabin_front(destination).position, grid.cabin_front(destination).position + Vector2i.UP), "이전 집터 통과와 새 집터 충돌")
	check(not grid.move_structure(grid.CABIN_ID, destination, outside, standing, 0, inv) and grid.cabin_lot.position == destination, "범위 밖 이동 시 위치 유지")
	# 한 칸 이동은 원래 집터와 겹쳐도 허용.
	check(grid.move_structure(grid.CABIN_ID, destination, destination + Vector2i.DOWN, standing, 0, inv) and grid.cabin_lot.position == destination + Vector2i.DOWN, "기존 집터와 겹치는 한 칸 이동")
	var placed: Vector2i = grid.cabin_lot.position
	# 저장 왕복.
	var restored := Grid.new(grid.size, grid.tile_size)
	var data: Dictionary = grid.snapshot()
	check(data.cabin_origin == placed and restored.restore_snapshot(data, inv.catalog) and restored.cabin_lot.position == placed, "옮긴 집 위치 저장 복원")
	# 집 이동 기능 이전 저장은 자동 배치였으므로 새 기본 위치로 옮긴다.
	var legacy := data.duplicate(true)
	var default_lot: Rect2i = Grid.new(grid.size, grid.tile_size).cabin_lot
	check(data.cabin_relocated == true, "옮긴 집은 이동 기록 저장")
	legacy.erase("cabin_relocated")
	legacy.cabin_origin = Vector2i(34, 28)
	check(restored.restore_snapshot(legacy, inv.catalog) and restored.cabin_lot == default_lot and not restored.cabin_relocated, "집 이동 기능 이전 저장의 북동쪽 집은 새 기본 위치(밭 서쪽)로 이동")
	var player_cell := default_lot.position
	check(restored.restore_snapshot(legacy, inv.catalog, {}, player_cell) and not restored.cabin_lot.has_point(player_cell) and restored.cabin_lot.end.x <= bed.position.x, "새 기본 위치에 캐릭터가 있으면 옆 빈자리")
	var auto_save: Dictionary = Grid.new(grid.size, grid.tile_size).snapshot()
	auto_save.cabin_origin = destination
	check(auto_save.cabin_relocated == false and restored.restore_snapshot(auto_save, inv.catalog) and restored.cabin_lot.position == destination, "이동 기록 키가 있는 저장은 저장된 자리 유지")
	var old_cabin_site := bed.get_center() + Vector2i(-4, -2)
	auto_save.cabin_origin = old_cabin_site
	check(restored.restore_snapshot(auto_save, inv.catalog) and restored.cabin_lot == default_lot, "이전 자동 시작 집은 텐트의 기본 위치로 갱신")
	check(restored.restore_snapshot(auto_save, inv.catalog, {default_lot.position: true}) and restored.cabin_lot.position == old_cabin_site, "새 텐트 자리를 사용 중이면 기존 터 보존")
	auto_save.cabin_relocated = true
	check(restored.restore_snapshot(auto_save, inv.catalog) and restored.cabin_lot.position == old_cabin_site, "직접 옮긴 시작 주거는 기존 터 보존")
	# 서쪽 옛집을 기본 집으로 이관하는 규칙은 그 집터가 있던 3세대 지도에서 검증한다.
	var older := Grid.new(grid.size, grid.tile_size, bed.size, preload("res://config/initial_inventory.tres"), grid.world_seed, preload("res://config/world_layout_v3.tres"))
	auto_save = older.snapshot()
	var older_default := older.cabin_lot
	var older_front := older.cabin_front(older_default.position)
	var old_site := bed.get_center() + Vector2i(-8, -1)
	auto_save.cabin_origin = old_site
	check(older.restore_snapshot(auto_save, inv.catalog) and older.cabin_lot == older_default, "이전 자동 집은 밭 옆으로 이동")
	check(older.restore_snapshot(auto_save, inv.catalog, {older_default.position: true}) and older.cabin_lot.position == old_site, "새 집터를 이미 쓰면 기존 집 보존")
	check(older.restore_snapshot(auto_save, inv.catalog, {}, older_front.position) and older.cabin_lot.position == old_site, "문 앞에 플레이어가 서 있으면 기존 집 보존")
	auto_save.bundles = [[older_default.position.x, older_default.position.y]]
	check(older.restore_snapshot(auto_save, inv.catalog) and older.cabin_lot.position == old_site and older.bundles.has(older_default.position), "저장된 나뭇가지 더미 위에 집을 놓지 않음")
	auto_save.bundles = []
	auto_save.cabin_relocated = true
	check(older.restore_snapshot(auto_save, inv.catalog) and older.cabin_lot.position == old_site, "사용자가 같은 옛 자리에 직접 옮겨 둔 집 보존")
	legacy.erase("cabin_origin")
	check(restored.restore_snapshot(legacy, inv.catalog) and restored.cabin_lot == default_lot, "위치 없는 저장은 새 기본 위치")
	legacy.cabin_origin = bed.position
	legacy.cabin_relocated = true
	check(restored.restore_snapshot(legacy, inv.catalog) and restored.cabin_lot.has_area() and not restored.cabin_lot.intersects(bed), "밭과 겹친 저장 위치는 가까운 빈자리로 이동")

func check_editor_move() -> void:
	var grid = game.grid
	var editor: PanelContainer = game.get_node("HUD/Inventory/%StructureEditor")
	var view = farm.get_node("FarmView")
	var lot: Rect2i = grid.cabin_lot
	var ground: ShaderMaterial = farm.get_node("WorldStream")._ground_material
	var initial_yard: Vector4 = ground.get_shader_parameter("tent_yard")
	var yard_bounds := Rect2(initial_yard.x, initial_yard.y, initial_yard.z, initial_yard.w)
	check(yard_bounds.has_point(grid.cabin_door / grid.tile_size) and yard_bounds.has_point(grid.village_paths.cabin[1] / grid.tile_size), "흙마당이 문턱과 진입길 첫 굽이를 포함")
	var standing: Vector2i = grid.cabin_front(lot.position).position + Vector2i.DOWN
	stand(standing)
	await capture("cabin_default")
	editor.open()
	click(screen_at(lot.position + Vector2i.ONE))
	await process_frame
	check(editor.item_id == grid.CABIN_ID and editor.step == editor.Step.MOVE and editor.get_node("%Store").disabled and editor.get_node("%Discard").disabled, "집 클릭으로 즉시 이동, 보관·폐기 비활성")
	check(is_equal_approx(view.get_node("StarterCabin").modulate.a, 0.35), "집터의 원래 텐트는 반투명")
	var bad := Vector2i(grid.cabin_range().position.x - 1, lot.position.y) + Vector2i.ONE
	hover(screen_at(bad))
	editor._process(0)
	check(not editor.guide.allowed and editor.ghost.visible and editor.warning.visible and not editor.warning.text.is_empty(), "범위 밖 미리보기 불가 표시")
	check(not editor.get_node("%Rotate").visible, "집을 옮길 때 회전 안내 생략")
	await capture("cabin_blocked")
	click(screen_at(bad))
	await process_frame
	check(grid.cabin_lot == lot and editor.step == editor.Step.MOVE, "불가 자리 확정 거절")
	var destination := lot.position
	var movable: Rect2i = grid.cabin_range()
	for y: int in range(movable.position.y, movable.end.y):
		for x: int in range(movable.position.x, movable.end.x):
			var candidate := Vector2i(x, y)
			if candidate != lot.position and grid.cabin_move_error(lot.position + Vector2i.ONE, candidate + Vector2i.ONE, standing).is_empty():
				destination = candidate
				break
		if destination != lot.position:
			break
	check(destination != lot.position, "새 마을 평지에 옮길 수 있는 집터")
	var target: Vector2i = destination + Vector2i.ONE
	hover(screen_at(target))
	editor._process(0)
	check(editor.guide.allowed, "범위 안 미리보기 허용")
	await capture("cabin_preview")
	click(screen_at(target))
	await process_frame
	var cabin: Sprite2D = view.get_node("StarterCabin")
	check(cabin.modulate.a == 1.0, "옮긴 텐트는 다시 불투명")
	check(grid.cabin_lot.position == destination and cabin.position == Vector2(grid.cabin_lot.position + Vector2i(1, 2)) * grid.tile_size, "편집기로 집 이동과 원화 위치 갱신")
	var shift := destination - lot.position
	var moved_yard: Vector4 = ground.get_shader_parameter("tent_yard")
	check(moved_yard.is_equal_approx(initial_yard + Vector4(shift.x, shift.y, 0, 0)), "텐트를 옮기면 흙마당도 같은 거리만큼 이동")
	editor.close()
	await capture("cabin_moved")

func walk_in_room(room: Control, action: StringName, frames: int) -> void:
	Input.action_press(action)
	for i in frames:
		room._physics_process(1.0 / 60)
	Input.action_release(action)
	room._physics_process(1.0 / 60)

func check_empty_floor(room: Control) -> void:
	var start: Vector2 = room.guest.position
	check(room.furniture.is_empty() and not room.sleeping_bag.has_area(), "기본 가구와 침낭이 없는 텐트")
	player.stamina.restore(50)
	room.guest.position = Vector2(235, 110)
	walk_in_room(room, &"move_up", 24)
	check(room.guest.position.y < 90 and room.guest.visible and not room.is_resting(), "기존 침낭 자리를 서서 통과")
	game._process(1.0)
	check(player.stamina.current == 50 and not room.rest_hint.visible and not room.sleep_text.visible, "빈 바닥에서 취침 안내와 기력 회복 없음")
	walk_in_room(room, &"move_left", 148)
	check(room.guest.position.x < 45 and room.guest.position.y < 82, "기존 등불과 상자 자리까지 통행")
	room.guest.position = start

# 기본 텐트에는 침낭이 없다. 별도 침낭 설정의 기존 휴식 동작은 테스트 안에서만 검증한다.
func check_rest(room: Control) -> void:
	room.sleeping_bag = Rect2(210, 59, 52, 39)
	room.pillow_position = Vector2(232, 55)
	var start: Vector2 = room.guest.position
	room.guest.position = Vector2(189, 109)
	walk_in_room(room, &"move_right", 32)
	check(not room.is_resting() and room.guest.position.x > 225, "침낭 앞을 가로질러 갈 수 있음")
	Input.action_press("move_up")
	var poses: Array[int] = []
	for i in 65:
		room._physics_process(1.0 / 60)
		if room.resting_guest.visible and not room.is_resting() and (poses.is_empty() or poses.back() != room.resting_guest.frame):
			poses.append(room.resting_guest.frame)
			var pose: Texture2D = room.resting_guest.sprite_frames.get_frame_texture(room.resting_guest.animation, room.resting_guest.frame)
			check(pose.get_size() == Vector2(48, 72), "눕는 자세마다 발끝까지 전신 프레임을 표시")
			check(not room.guest.visible and not room.rest_hint.visible and not room.sleep_text.visible, "전환 중에는 침낭 동작만 표시")
	var bedside: Vector2 = room._bedside
	check(room.is_resting() and not room.guest.visible and room.rest_hint.is_visible_in_tree(), "침낭에 다가가면 눕고 이동 키를 계속 눌러도 유지")
	player.stamina.restore(50)
	game._process(1.0)
	check(player.stamina.current == 58 and game.get_node("HUD/Stamina").is_visible_in_tree(), "침낭에서 초당 기력 8 회복과 표시")
	var lying: Vector2 = room.resting_guest.position
	check(poses == [0, 1, 2, 3, 4, 5], "앉아 다리를 펴고 침낭 위에 눕는 전신 동작을 순서대로 표시")
	var contact: Vector2 = room.resting_guest.to_global(room.resting_guest.offset + room.PILLOW_CONTACT)
	check(contact.is_equal_approx(room.layout.to_global(room.pillow_position)), "마지막 프레임에서 머리가 베개 중앙에 닿음")
	Input.action_release("move_up")
	room._physics_process(1.0 / 60)
	check(room.resting_guest.animation == &"breathe" and room.sleep_text.is_visible_in_tree(), "완전히 누우면 호흡과 수면 표시 시작")
	var first_y: float = room.sleep_text.position.y
	var first_frame: int = room.resting_guest.frame
	room._physics_process(1.25)
	check(room.resting_guest.frame != first_frame and room.resting_guest.position == lying, "호흡 중 베개 접점을 고정하고 전신 프레임을 전환")
	check(room.sleep_text.position.y < first_y and room.sleep_text.visible_characters == 3 and room.sleep_text.modulate.a > 0.9, "머리 위로 Zzz 세 글자가 떠오름")
	room._physics_process(1.4)
	check(room.resting_guest.frame == first_frame and room.sleep_text.position.y > first_y - 1, "다음 호흡에 맞춰 수면 표시 반복")
	key(KEY_SPACE)
	check(room.resting_guest.animation == &"lie_down" and room.resting_guest.frame == 5 and not room.sleep_text.visible, "일어나기 시작하면 즉시 수면 표시와 호흡 종료")
	check(not room.is_resting() and not room.rest_hint.visible and room.resting_guest.visible, "Space를 눌러도 누운 자세에서 이어서 일어나기 시작")
	for i in 12:
		room._physics_process(1.0 / 60)
	check(room.resting_guest.visible and room.resting_guest.frame in [3, 4] and room.resting_guest.position.y > lying.y, "일어날 때 중간 자세를 거쳐 침낭 가장자리로 이동")
	for i in 40:
		room._physics_process(1.0 / 60)
	check(not room.is_resting() and not room.rest_hint.visible and room.guest.visible and room.guest.position == bedside, "Space로 침낭 옆에 일어남")
	walk_in_room(room, &"move_up", 8)
	check(not room.is_resting() and room.guest.position == bedside, "일어난 직후에는 다시 눕지 않고 침낭 충돌을 유지")
	walk_in_room(room, &"move_down", 14)
	walk_in_room(room, &"move_up", 65)
	check(room.is_resting(), "침낭에서 멀어졌다가 다가가면 다시 눕기 가능")
	key(KEY_DOWN)
	check(not room.sleep_text.visible and room.resting_guest.animation == &"lie_down", "방향키로 일어나도 수면 효과 종료")
	walk_in_room(room, &"move_down", 65)
	check(not room.is_resting() and room.guest.position.y > bedside.y, "이동 키를 다시 누르면 일어나 걸을 수 있음")
	room.guest.position = Vector2(199, 84)
	walk_in_room(room, &"move_right", 18)
	check(room.guest.visible and room.guest.position.y > 84 and room._can_stand(room.guest.position), "옆에서 접근하면 침낭을 통과하지 않고 마루를 따라 하단으로 이동")
	var side: Vector2 = room._bedside
	key(KEY_SPACE)
	for i in 30:
		room._physics_process(1.0 / 60)
	check(room.guest.visible and room.guest.position == side and not room.rest_hint.visible, "눕는 도중 일어나도 같은 경로로 침낭 옆에 돌아옴")
	room.guest.position = start
	room.sleeping_bag = Rect2()
	room.pillow_position = Vector2.ZERO

func check_room(mouse_entry: bool) -> void:
	var room = game.get_node("HUD/CabinRoom")
	var iris = game.get_node("HouseEntry")
	var grid = game.grid
	var door: Vector2 = grid.cabin_door
	var porch := door + Vector2.DOWN * 16
	game.inventory.select_slot(0)
	player.position = porch
	player.facing = Vector2i.UP
	player.get_node("Tilling").clear_mouse_target()
	game._follow_player()
	if mouse_entry:
		var on_door: Vector2 = farm.get_global_transform_with_canvas() * (door + Vector2.UP * 12)
		hover(on_door)
		click(on_door)
	else:
		key(KEY_SPACE)
	check(iris.mask.visible and player.interaction_blocked, "현관에서 클릭 또는 Space로 입장 시작")
	if not iris.mask.visible:
		return
	await iris.finished
	check(room.visible and room.is_physics_processing() and not room.host.is_visible_in_tree() and not game.get_node("HUD/Inventory").visible, "기본집에서 농장 조작을 잠그고 탐색 시작")
	check(not room.is_resting() and room.guest.visible, "텐트에 들어오면 서 있는 상태로 시작")
	check(room.background.texture == preload("res://assets/structures/starter_tent/interior.png"), "승인된 시작 텐트 실내 표시")
	var start: Vector2 = room.guest.position
	Input.action_press("move_up")
	for i in 34:
		room._physics_process(1.0 / 60)
	Input.action_release("move_up")
	check(room.guest.position.y < start.y - 32 and player.position == porch, "실내 중앙을 걸어도 바깥 캐릭터는 현관에 대기")
	key(KEY_SPACE)
	check(not iris.mask.visible and room.is_physics_processing(), "방 중앙에서 Space를 눌러도 퇴장하지 않음")
	check(room._can_stand(Vector2(47,75)) and room._can_stand(Vector2(240,90)) and not room._can_stand(Vector2(145,60)), "양쪽 바닥은 걸을 수 있고 북쪽 벽은 통과 불가")
	room._physics_process(0.0)
	if not mouse_entry:
		await capture("cabin_interior")
		check_empty_floor(room)
		check_rest(room)
	Input.action_press("move_down")
	for i in 65:
		room._physics_process(1.0 / 60)
		if room.doorway.has_point(room.guest.position):
			break
	Input.action_release("move_down")
	check(room.get_node("DoorHint").is_visible_in_tree() and not iris.mask.visible, "문턱 초입에서 멈추면 수동 퇴장 안내 표시")
	if mouse_entry:
		key(KEY_SPACE)
	else:
		click(room.layout.get_global_transform_with_canvas() * room.doorway.get_center())
	check(iris.mask.visible, "실내 문 클릭 또는 Space로 퇴장 시작")
	if not iris.mask.visible:
		return
	await iris.finished
	check(not room.visible and not player.interaction_blocked and player.position == porch and player.facing == Vector2i.DOWN and game.get_node("HUD/Inventory").visible, "현재 집 현관에서 농장 조작 재개")
