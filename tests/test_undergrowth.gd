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
	root.add_child(game)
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
		check(visible_count < 48 * 48 and kinds.size() >= 25, season + "에 빈 곳과 다양한 원화가 모두 있다")
		check(not kinds.has(11), "뿌리는 실제 나무 밑에만 배치한다")
		check(season != "summer" or not kinds.has(19), "여름 물가 전용 수초를 일반 초지에서 제외한다")
	check(counts.summer > counts.spring and counts.spring > counts.autumn and counts.autumn > counts.winter, "같은 후보에서 여름은 무성하고 겨울은 성기다")
	print("2,304개 동일 후보에서 계절별 표시 수 ", counts)
	check(not stream._tiles.has_source(3), "제거한 장식 시트는 숲 타일셋에 등록되지 않는다")
	for chunk in stream.chunks.values():
		check(not chunk.details.collision_enabled and not chunk.details.navigation_enabled, "숲 장식은 이동·충돌 대상이 아니다")
		for cell: Vector2i in chunk.details.get_used_cells():
			check(chunk.details.get_cell_source_id(cell) != 3, "제거한 장식 시트의 타일을 표시하지 않는다")
	for tree in view._trees.values():
		check(tree.get_node_or_null("RootCover") == null, "나무 밑동에 제거한 장식 오버레이가 없다")
	game.inventory.progression.restore({"levels": {"foraging": 3}})
	view.cover_obstacles_changed.connect(func(): cover_refreshes += 1)
	var duration: int = game.calendar.DAY_SECONDS * game.calendar.DAYS_PER_SEASON
	for i in 4:
		if i > 0:
			game.calendar.advance(duration)
		await process_frame
		await check_gathering(game)
	game.free()
	print("계절 자연 장식 실패 ", failures)
	quit(int(failures > 0))

func check_gathering(game: Node) -> void:
	var view = game.get_node("Farm/FarmView")
	var forage = game.get_node("Farm/Forage")
	var grid = game.grid
	var season: String = grid.season_id
	for item: Resource in [game.inventory.catalog.twig, game.inventory.catalog.vine, forage._season_items[season]]:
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
		forage._process(maxi(grid.layout.vine_respawn_seconds, grid.layout.forage_respawn_seconds) + 1.0)
		await process_frame
		await process_frame
		check(forage._pending.is_empty() and cover_refreshes == before + 1, item.id + " 재생성 시 배경 갱신 없음")
		check(candidate.visible and candidate.region_rect == original, item.id + " 재생성 후 이웃 장식 유지")
