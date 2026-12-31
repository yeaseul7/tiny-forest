extends SceneTree

const RULES := preload("res://config/art/undergrowth_rules.tres")
var failures := 0
var cover_refreshes := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, note: String) -> void:
	if not ok:
		failures += 1
		push_error(note)

func run() -> void:
	var game = preload("res://game/main.tscn").instantiate()
	game.save_path = "user://test-cover-%d.save" % OS.get_process_id()
	game.legacy_calendar_path = game.save_path + ".legacy"
	root.add_child(game)
	game._save_enabled = false
	game.set_process(false)
	game.get_node("Farm/Player").set_physics_process(false)
	var view = game.get_node("Farm/FarmView")
	var stream = game.get_node("Farm/WorldStream")
	var grid = game.grid
	var counts := {}
	for season: String in ["spring", "summer", "autumn", "winter"]:
		var kinds := {}
		var visible_count := 0
		for y in 48:
			for x in 48:
				var pos := Vector2i(x, y)
				var patch: float = grid.woodland_noise.get_noise_2d(x * 1.8, y * 1.8)
				var index := RULES.choose(pos, 73, season, patch, x < 12, y < 12)
				if index >= 0:
					visible_count += 1
					kinds[index] = true
		counts[season] = visible_count
		check(kinds.has(RULES.MOSSY_ROCK), season + "의 바위 배치 후보")
		check(visible_count < 48 * 48 and kinds.size() >= 25, season + "에 빈 곳과 다양한 원화가 모두 있다")
		check(not kinds.has(11), "뿌리는 실제 나무 밑에만 배치한다")
		check(season != "summer" or not kinds.has(19), "여름 물가 전용 수초를 일반 초지에서 제외한다")
	check(counts.summer > counts.spring and counts.spring > counts.autumn and counts.autumn > counts.winter, "같은 후보에서 여름은 무성하고 겨울은 성기다")
	print("2,304개 동일 후보에서 계절별 표시 수 ", counts)
	check(not stream._tiles.has_source(3), "제거한 장식 시트는 숲 타일셋에 등록되지 않는다")
	var rocks: TileSetAtlasSource = stream._tiles.get_source(RULES.source(RULES.MOSSY_ROCK))
	check(rocks.texture == view.art.mossy_rock and rocks.has_tile(RULES.coords(RULES.MOSSY_ROCK)), "숲과 농장의 이끼 바위 연결")
	for chunk in stream.chunks.values():
		check(not chunk.details.collision_enabled and not chunk.details.navigation_enabled, "숲 장식은 이동·충돌 대상이 아니다")
		for cell: Vector2i in chunk.details.get_used_cells():
			check(chunk.details.get_cell_source_id(cell) != 3, "제거한 장식 시트의 타일을 표시하지 않는다")
	for tree in view._trees.values():
		check(tree.get_node_or_null("RootCover") == null, "나무 밑동에 제거한 장식 오버레이가 없다")
	game.inventory.progression.restore({"levels": {"foraging": 3}})
	view.cover_obstacles_changed.connect(func(_animate_removals: bool): cover_refreshes += 1)
	var duration: int = game.calendar.DAY_SECONDS * game.calendar.DAYS_PER_SEASON
	for i in 4:
		if i > 0:
			game.calendar.advance(duration)
		await process_frame
		await check_gathering(game)
	game.calendar.advance(duration)
	await check_placement_effect(game)
	game.free()
	print("계절 자연 장식 실패 ", failures)
	quit(int(failures > 0))

func check_gathering(game: Node) -> void:
	var view = game.get_node("Farm/FarmView")
	var forage = game.get_node("Farm/Forage")
	var grid = game.grid
	var season: String = grid.season_id
	for item: Resource in [game.inventory.catalog.twig, game.inventory.catalog.vine, grid.forage.values().filter(func(it): return it.season == season).front()]:
		var candidate: Sprite2D
		var site: Vector2i
		for sprite: Sprite2D in view.ground_details.get_children():
			site = grid.cell_at(sprite.position) + Vector2i.RIGHT
			if sprite.visible and view.is_open_meadow(site) and not grid.forage.has(site) and not grid.picked_bush_cells.has(site):
				candidate = sprite
				break
		check(candidate != null, season + "에 이웃 칸이 빈 장식이 있다")
		if candidate == null:
			continue
		var original := candidate.region_rect
		var before := cover_refreshes
		forage._place(site, item)
		await process_frame
		await process_frame
		check(cover_refreshes == before, item.id + " 생성 시 배경 갱신 없음")
		view.refresh_cover_obstacles()
		check(candidate.visible and candidate.region_rect == original, item.id + " 옆의 장식 유지")
		check(grid.gather(site, game.inventory), item.id + " 채집 성공")
		await process_frame
		await process_frame
		check(cover_refreshes == before + 1 and candidate.visible, item.id + " 채집 시 이웃 장식 유지")
		forage._process(float(forage._respawn_seconds(item)) + 1.0)
		await process_frame
		await process_frame
		check(cover_refreshes == before + 1, item.id + " 재생성 처리 시 배경 갱신 없음")
		check(candidate.visible and candidate.region_rect == original, item.id + " 재생성 후 이웃 장식 유지")

func check_placement_effect(game: Node) -> void:
	var view = game.get_node("Farm/FarmView")
	var stream = game.get_node("Farm/WorldStream")
	var grid = game.grid
	var targets: Dictionary[Vector2i, Node2D] = {}
	for sprite: Sprite2D in view.ground_details.get_children():
		var cell: Vector2i = grid.cell_at(sprite.position)
		if sprite.visible and grid.can_place_chest(cell, cell + Vector2i.DOWN):
			targets[cell] = sprite
			break
	for chunk in stream.chunks.values():
		if chunk.is_inside_tree():
			for cell: Vector2i in chunk.details.get_used_cells():
				var adjacent := cell + Vector2i.RIGHT
				if adjacent / stream.chunk_size == cell / stream.chunk_size and chunk.details.get_cell_source_id(adjacent) == -1 and grid.can_place_workbench(cell, cell + Vector2i.DOWN):
					targets[cell] = chunk.details
					break
		if targets.size() == 2:
			break
	check(targets.size() == 2, "농장과 청크의 설치 가능한 장식 칸을 찾는다")
	var inventory = game.inventory
	inventory.add_item(grid.Chest.ITEM)
	inventory.assign_slot(0, grid.Chest.ITEM)
	for cell: Vector2i in targets:
		var decoration: Node2D = targets[cell]
		var place: Callable = grid.place_workbench if decoration is TileMapLayer else grid.place_chest
		inventory.select_slot(inventory.quick_index("workbench") if decoration is TileMapLayer else 0)
		check(not place.call(cell, cell, inventory), "플레이어가 선 칸에는 설치하지 않는다")
		await process_frame
		check(get_node_count_in_group("cover_removal_effect") == 0, "설치 실패에는 장식 제거 효과가 없다")
		check(place.call(cell, cell + Vector2i.DOWN, inventory), "장식이 있는 칸에 설치한다")
		await process_frame
		var effect := get_first_node_in_group("cover_removal_effect") as AnimatedSprite2D
		check(get_node_count_in_group("cover_removal_effect") == 1 and effect != null and grid.cell_at(effect.global_position) == cell, "장식이 사라진 칸에만 효과를 한 번 재생한다")
		if decoration is TileMapLayer:
			check(decoration.get_cell_source_id(cell) == -1, "청크 장식이 사라진다")
		else:
			check(not decoration.visible, "농장 장식이 사라진다")
		await create_timer(0.55).timeout
		check(get_node_count_in_group("cover_removal_effect") == 0, "효과가 끝나면 노드를 정리한다")
