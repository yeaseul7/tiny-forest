extends SceneTree

var failures := 0
var checks := 0
var game
var grid
var stream
var player

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func visit(cell: Vector2i) -> void:
	player.position = grid.cell_center(cell)
	game._follow_player()
	stream.update_focus(player.position, Vector2.ZERO)
	while not stream._queue.is_empty():
		stream._build_rows(stream._queue.front(), stream.chunk_size)

# 월드 전체의 실제 나무를 모아 청크 경계 너머의 이웃까지 검사한다.
func check_forest_layout() -> void:
	var feet: Dictionary[Vector2i, Vector2] = {}
	var nearest := INF
	for y in range(0, grid.size.y, stream.chunk_size):
		for x in range(0, grid.size.x, stream.chunk_size):
			visit(Vector2i(x, y))
			feet.merge(grid.tree_feet, true)
	for clearing: Vector2 in grid.layout.clearings:
		var center := Vector2(grid.size) * clearing
		var radius: Vector2 = Vector2(grid.size) * grid.layout.clearing_radius
		for cell: Vector2i in feet:
			check(((Vector2(cell) + Vector2(0.5, 0.5) - center) / radius).length() > 0.65, "공터 중심 통행 공간")
	for cell: Vector2i in feet:
		for y in range(cell.y - 3, cell.y + 4):
			for x in range(cell.x - 3, cell.x + 4):
				var other := Vector2i(x, y)
				if other > cell and feet.has(other):
					nearest = minf(nearest, feet[cell].distance_to(feet[other]))
	check(is_finite(nearest) and nearest >= grid.tile_size * 3, "청크 경계를 포함한 모든 나무의 최소 수관 간격")
	# 모든 청크를 조사한 뒤 실제 줄기·울타리·건물 충돌을 가진 같은 크기의 모델에서 탐색한다.
	var model := preload("res://features/farm/farm_grid.gd").new(grid.size, grid.tile_size)
	for cell: Vector2i in feet:
		model.register_tree(feet[cell], 0)
	var queue: Array[Vector2i] = [grid.bed_rect.get_center()]
	var reached := {queue[0]: true}
	var cursor := 0
	while cursor < queue.size():
		var here := queue[cursor]
		cursor += 1
		for direction: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			var next := here + direction
			if not reached.has(next) and model.can_move(here, next):
				reached[next] = true
				queue.append(next)
	var missed: Array[Vector2i] = []
	for y in grid.size.y:
		for x in grid.size.x:
			var cell := Vector2i(x, y)
			if reached.has(cell) or feet.has(cell):
				continue
			if not grid.shop_bounds.has_point(grid.cell_center(cell)):
				missed.append(cell)
	check(missed.is_empty(), "농장에서 실제 장애물 외 전역으로 통행 " + str(missed))
	print("전체 나무 %d그루, 가장 가까운 두 나무 %.2fpx" % [feet.size(), nearest])

func check_tree_activation() -> void:
	var key := Vector2i(0, 0)
	stream._queue.push_front(key)
	stream._build_rows(key, stream.chunk_size / 2)
	var chunk = stream.chunks[key]
	check(chunk.ground.get_cell_alternative_tile(Vector2i.ZERO) == 0, "월드 모서리에도 원래 밝기의 지형을 표시")
	var tree: Sprite2D = chunk.props.front()
	var cell: Vector2i = grid.cell_at(tree.position)
	var view = game.get_node("Farm/FarmView")
	check(tree.self_modulate.is_equal_approx(view.art.tree_tint * view.art.background_tint), "월드 외곽의 나무도 같은 팔레트를 사용")
	check(not tree.is_inside_tree() and not grid.tree_feet.has(cell) and not view.forest_trees.has(cell), "생성 중인 나무의 충돌과 벌목 대상 비활성")
	stream._build_rows(key, stream.chunk_size / 2)
	check(tree.is_visible_in_tree() and grid.tree_feet.has(cell) and view.forest_trees[cell] == tree, "표시 프레임에 줄기 충돌과 벌목 대상 활성")
	var foot := tree.position
	var pixel: float = grid.tile_size / 32.0
	var start := foot + Vector2(-18, -6) * pixel
	var end := foot + Vector2(18, -6) * pixel
	check(grid.walk_to(start, end).x < foot.x, "불투명한 밑동에서 이동 정지")
	var shadow := Vector2(0, 9) * pixel
	check(grid.walk_to(start + shadow, end + shadow).is_equal_approx(end + shadow), "밑동 앞 그림자 위로 통행")
	stream._unload(key)
	check(not is_instance_valid(tree) and not grid.tree_feet.has(cell) and not view.forest_trees.has(cell), "언로드 시 충돌과 표시 동시 제거")

func run() -> void:
	game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	grid = game.grid
	stream = game.get_node("Farm/WorldStream")
	player = game.get_node("Farm/Player")
	var view = game.get_node("Farm/FarmView")
	var bed: Vector2i = grid.bed_rect.get_center()
	check(grid.size == Vector2i(64, 64) and grid.bed_rect.size == Vector2i(3, 3), "월드와 농지 크기")
	check(grid.home.size == Vector2i(20, 12) and grid.at_shop_door(grid.shop_door), "농장과 상점 진입점")
	check(stream.chunks.size() == 9, "시작 시 인접한 3×3청크만 로드")
	var home_ground: TileMapLayer = stream.chunks[bed / stream.chunk_size].ground
	check(home_ground.get_used_cells().size() == 256 and stream.chunk_size == 16, "청크마다 실제 TileMapLayer 16×16칸")
	check_tree_activation()
	check_forest_layout()
	visit(bed)
	var door: Vector2 = grid.shop_door
	grid.till(bed)
	grid.plant(bed, "lettuce_seed")
	grid.water(bed)
	visit(Vector2i(3, 3))
	var key := Vector2i.ZERO
	var chunk = stream.chunks[key]
	check(not view.visible and view.ground_details.get_child_count() == 0 and not stream.chunks.has(bed / stream.chunk_size), "원거리 농장 청크·장식 해제")
	var original: Array = chunk.tree_cells.duplicate()
	check(original.size() > 1, "숲 청크에 벌목 가능한 나무 군집")
	if original.is_empty():
		quit(1)
		return
	var cut: Vector2i = original[0]
	var survivor: Vector2i = original[-1]
	var foot: Vector2 = grid.tree_feet[survivor]
	var ground: PackedByteArray = chunk.ground.tile_map_data
	var detail: PackedByteArray = chunk.details.tile_map_data
	check(grid.fell_tree(cut, player.position), "탐험 중 벌목")
	visit(grid.size - Vector2i.ONE)
	check(not stream.chunks.has(key) and not grid.tree_feet.has(survivor), "먼 청크의 줄기 충돌도 해제")
	check(not stream.chunks.has(grid.size / stream.chunk_size), "월드 밖 청크 제외")
	game._process(60.0)
	check(grid.can_harvest(bed) and view._ripe_glints.is_empty(), "농장 밖에서도 성장, 미로드 작물 효과 생략")
	visit(Vector2i(3, 3))
	chunk = stream.chunks[key]
	check(grid.tree_feet[survivor] == foot and not grid.tree_feet.has(cut), "재진입 시 줄기 위치·벌목 이력 보존")
	check(not view.forest_trees.has(cut) and chunk.tree_cells.size() == original.size() - 1, "베어낸 나무의 시각·충돌 복구 방지")
	check(chunk.props.any(func(prop: Sprite2D): return prop.position == grid.felled_cells[cut] and prop.texture == view.FallingTree.STUMP), "숲에 다시 진입하면 같은 발밑 위치에 그루터기 복원")
	check(ground == chunk.ground.tile_map_data and detail == chunk.details.tile_map_data, "로드 순서와 무관한 원본 지형·덤불 재현")
	var near_edge := Vector2i(stream.chunk_size - 2, 3)
	player.position = grid.cell_center(near_edge)
	for frame in 100:
		stream.update_focus(player.position, Vector2.RIGHT)
	check(stream.chunks.has(Vector2i(2, 0)) and stream.chunks[Vector2i(2, 0)].is_inside_tree(), "경계 진입 전에 이동 방향 앞 청크 완성")
	visit(bed)
	check(view.visible and view._ripe_glints.has(bed) and grid.can_harvest(bed) and grid.shop_door == door, "돌아오면 작물 단계와 상점 복원")
	if "--bench" in OS.get_cmdline_user_args():
		await benchmark()
	if "--soak" in OS.get_cmdline_user_args():
		await soak(300.0)
	elif "--soak-hour" in OS.get_cmdline_user_args():
		await soak(3600.0)
	print("월드 검증 %d개, 실패 %d개" % [checks, failures])
	game.free()
	quit(int(failures > 0))

# 일반 게임 씬에서 카메라와 렌더링을 켜고 동서 오솔길을 왕복한다.
func benchmark() -> void:
	var samples: Array[float] = []
	var crossing: Array[float] = []
	var low := INF
	var high := 0.0
	var peak_chunks := 0
	var boundaries := 0
	var missing := 0
	var frames_since_border := 100
	var margin := 2
	var distance: int = grid.size.x - 2 * margin
	var first: Vector2 = grid.trail_point(1, margin)
	visit(Vector2i(first))
	for i in 40:
		await process_frame
	player.set_physics_process(false)
	var previous_chunk: Vector2i = player.occupied_cell() / stream.chunk_size
	var before := Time.get_ticks_usec()
	var start := before
	for i in range(4 * distance + 1):
		var x := margin + distance - absf(distance - i * 0.5)
		var forward := i <= 2 * distance
		if i == 0 or i == 2 * distance + 1:
			Input.action_release("move_right")
			Input.action_press("move_right" if forward else "move_left")
		player.position = grid.trail_point(1, x) * grid.tile_size
		await process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - before) / 1000.0
		samples.append(ms)
		before = now
		var coord: Vector2i = player.occupied_cell() / stream.chunk_size
		if coord != previous_chunk:
			boundaries += 1
			frames_since_border = 0
			previous_chunk = coord
		if frames_since_border <= 3:
			crossing.append(ms)
		frames_since_border += 1
		peak_chunks = maxi(peak_chunks, stream.chunks.size())
		var visible_area: Rect2 = game.get_viewport_rect()
		var transform: Transform2D = game.get_node("Farm").get_global_transform_with_canvas().affine_inverse()
		for corner: Vector2 in [visible_area.position, visible_area.end, Vector2(visible_area.end.x, 0), Vector2(0, visible_area.end.y)]:
			var cell: Vector2i = grid.cell_at(transform * corner)
			if grid.contains(cell):
				var key: Vector2i = cell / stream.chunk_size
				if not stream.chunks.has(key) or not stream.chunks[key].is_inside_tree() or stream.chunks[key].ground.get_cell_source_id(cell) < 0:
					missing += 1
		var mib := OS.get_static_memory_usage() / 1048576.0
		low = minf(low, mib)
		high = maxf(high, mib)
	Input.action_release("move_left")
	samples.sort()
	crossing.sort()
	check(missing == 0 and boundaries >= 2 * (grid.size.x / stream.chunk_size - 1), "왕복 경계에서 화면에 미로드 타일 없음")
	print("프레임 %d, 경계 %d회, 평균 %.1f FPS, 전체 p95/p99/최대 %.2f/%.2f/%.2f ms, 경계 p95/최대 %.2f/%.2f ms, 엔진 정적 메모리 %.1f~%.1f MiB, 최대 청크 %d, 빈 모서리 %d" % [
		samples.size(), boundaries, samples.size() * 1000000.0 / (before - start),
		samples[floori(samples.size() * 0.95)], samples[floori(samples.size() * 0.99)], samples.back(),
		crossing[floori(crossing.size() * 0.95)], crossing.back(), low, high, peak_chunks, missing])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			var folder := arg.trim_prefix("--capture-dir=")
			for entry in [["farm", grid.bed_rect.get_center()], ["trail", Vector2i(grid.trail_point(1, grid.size.x * 0.7))], ["forest", Vector2i(14, 12)]]:
				visit(entry[1])
				await process_frame
				await RenderingServer.frame_post_draw
				check(root.get_texture().get_image().save_png(folder.path_join(entry[0] + ".png")) == OK, "월드 실행 화면 저장")

# 동일한 출발점으로 돌아온 뒤에만 수치를 비교한다. 공유 아틀라스는 월드 수명이 끝날 때까지 유지한다.
func soak(duration: float) -> void:
	var start_cell := Vector2i(grid.trail_point(1, 2))
	visit(start_cell)
	player.set_physics_process(false)
	var start_ms := Time.get_ticks_msec()
	var simulated := 0.0
	var trips := 0
	var previous_report := -1
	while simulated < duration:
		var home_chunk: Node = stream.chunks[start_cell / stream.chunk_size]
		var old_chunk: WeakRef = weakref(home_chunk)
		var old_ground: WeakRef = weakref(home_chunk.ground)
		var distance: int = grid.size.x - 4
		for step in range(1, 4 * distance + 1):
			var x := 2.0 + distance - absf(distance - step * 0.5)
			player.position = grid.trail_point(1, x) * grid.tile_size
			await process_frame
			simulated += game.get_process_delta_time()
			if step == 2 * distance:
				check(old_chunk.get_ref() == null and old_ground.get_ref() == null, "반대편 도착 후 이전 청크와 지면 노드 해제")
		visit(start_cell)
		for frame in 8:
			await process_frame
			simulated += game.get_process_delta_time()
		trips += 1
		var seconds := (Time.get_ticks_msec() - start_ms) / 1000.0
		var report := floori(simulated / 30)
		if report != previous_report or simulated >= duration:
			previous_report = report
			print("복귀 게임 %.1f초 · 실제 %.1f초 · %d회 · 노드 %d · 리소스 %d · 고아 노드 %d · 정적 메모리 %.2f MiB" % [
				simulated, seconds, trips, get_node_count(), int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
				int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), OS.get_static_memory_usage() / 1048576.0])
