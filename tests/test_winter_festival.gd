extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)

func capture(game: Node, center: Vector2, filename: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	var camera: Camera2D = game.get_node("Farm/Camera2D")
	camera.position = center
	camera.zoom = Vector2.ONE * 2
	camera.force_update_scroll()
	game.get_node("Farm/WorldStream").update_focus(center, Vector2.ZERO)
	await process_frame
	await process_frame
	RenderingServer.force_draw(false)
	check(root.get_texture().get_image().save_png(args[0].path_join(filename)) == OK, "겨울 미리보기 저장")

func run() -> void:
	root.size = root.content_scale_size
	var game := preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.get_node("HUD").hide()
	var actor = game.get_node("Farm/Player")
	actor.set_physics_process(false)
	var view = game.get_node("Farm/FarmView")
	var stream = game.get_node("Farm/WorldStream")
	var grid = game.grid
	var winter: Resource = view.art.for_season("winter")
	var snowman: Sprite2D = view.get_node("WinterSnowman")
	var duration: int = game.calendar.DAY_SECONDS * game.calendar.DAYS_PER_SEASON
	for _i in 3:
		view.set_local_month(12)
		check(not snowman.visible and not view._december_trees, "봄·여름·가을에는 실제 12월이어도 겨울 장식을 숨긴다")
		game.calendar.advance(duration)
	check(view._december_trees == (int(Time.get_date_dict_from_system().month) == 12), "겨울 진입 시 기기 로컬 월을 읽는다")
	# 아래 경계 검증에서는 OS 시계를 바꾸지 않고 읽힌 월만 주입한다.
	view._winter_clock.stop()
	await process_frame
	var winter_position := snowman.position
	var trunks: Dictionary = grid.tree_feet.duplicate()
	for month in [11, 12, 1, 12]:
		view.set_local_month(month)
		check(snowman.is_visible_in_tree() and snowman.texture == winter.snowman and snowman.position == winter_position, "눈사람은 겨울 내내 같은 자리에 있다")
		check(not view.cover_blocked(grid.cell_at(snowman.position)) and not grid.is_farmland(grid.cell_at(snowman.position)), "눈사람이 채집·농지·시설을 가리지 않는다")
		var n := 0
		for tree: Sprite2D in view._trees.values():
			if tree.texture == winter.christmas_trees:
				n += 1
		check(n == (1 if month == 12 else 0), "기본 농장의 크리스마스 트리는 실제 12월에만 한 그루")
	check(trunks == grid.tree_feet, "월 변경으로 줄기 위치와 개체 수가 바뀌지 않는다")
	# 부분 생성된 숲 청크도 날짜 변경과 재방문 때 제자리의 같은 원화를 고른다.
	var forest := Vector2i(-1, -1)
	for y in grid.size.y:
		for x in grid.size.x:
			var candidate := Vector2i(x, y)
			if not grid.home.has_point(candidate) and view.tree_texture(candidate) == winter.christmas_trees and stream.has_standing_tree(candidate):
				forest = candidate
				break
		if forest.x >= 0:
			break
	check(forest.x >= 0, "숲의 기존 나무 중에서도 트리를 선택한다")
	if forest.x >= 0:
		var key: Vector2i = forest / int(stream.chunk_size)
		if stream.chunks.has(key):
			stream._unload(key)
		stream._queue.erase(key)
		stream._queue.push_front(key)
		stream._build_rows(key, forest.y % int(stream.chunk_size) + 1)
		var forest_tree: Sprite2D
		for candidate: Sprite2D in stream.chunks[key].props:
			if grid.cell_at(candidate.position) == forest:
				forest_tree = candidate
		if forest_tree != null:
			view.set_local_month(1)
			check(forest_tree.texture != winter.christmas_trees, "부분 청크에서 1월 장식을 해제한다")
			view.set_local_month(12)
			check(forest_tree.texture == winter.christmas_trees, "부분 청크에서도 12월 트리가 복귀한다")
		else:
			check(false, "해당 숲 나무가 부분 청크에 있다")
		if not stream.chunks[key].is_inside_tree():
			stream._build_rows(key, stream.chunk_size)
		stream._unload(key)
		stream._queue.push_front(key)
		stream._build_rows(key, stream.chunk_size)
		check(view.forest_trees[forest].texture == winter.christmas_trees, "다시 로드한 숲 트리는 같은 외형이다")
	var cell := Vector2i(-1, -1)
	for site: Vector2i in view._trees:
		if view._trees[site].texture == winter.christmas_trees:
			cell = site
			break
	if cell.x < 0:
		check(false, "동작을 검증할 농장 트리가 있다")
		game.free()
		quit(1)
		return
	var tree: Sprite2D = view._trees[cell]
	var foot: Vector2 = grid.tree_feet[cell]
	var work = actor.get_node("Tilling")
	var inv = game.inventory
	var approach: Vector2 = foot + Vector2.LEFT * grid.tile_size * 0.8
	actor.position = approach
	actor.facing = Vector2i.RIGHT
	actor.refresh_visual()
	work.select_cell(cell)
	await capture(game, (foot + winter_position) * 0.5 + Vector2.UP * 34, "winter_festival.png")
	check(work.try_start() and work.active_action == "shake", "맨손으로 트리 흔들기")
	work.advance(0.5)
	actor.refresh_visual()
	var crown: Sprite2D = tree.get_node("StandingBody")
	check(crown.texture == winter.christmas_trees, "움직이는 수관에도 별과 장식이 붙는다")
	view.set_local_month(1)
	check(crown.texture != winter.christmas_trees and tree.texture == crown.texture, "흔드는 도중 1월로 넘어가도 밑동과 수관이 함께 바뀐다")
	view.set_local_month(12)
	work.advance(0.51)
	check(grid.shake_seconds_left(cell) > 0 and grid.tree_feet.has(cell), "흔들기 완료와 공통 재사용 대기")
	inv.add_item("axe")
	inv.assign_slot(0, "axe")
	inv.select_slot(0)
	work.select_cell(cell)
	check(not grid.walk_to(approach, foot).is_equal_approx(foot), "기존 줄기 충돌 유지")
	var wood: int = inv.quantity("wood")
	check(work.try_start() and work.active_action == "chop", "도끼를 들면 같은 트리를 벌목한다")
	work.advance(5.01)
	check(inv.quantity("wood") == wood + grid.tree_definition.yield_quantity and grid.pending_tree_regrowth.has(cell), "기존 목재 수량과 재생 예약")
	if view._falling.has(cell):
		var fall = view._falling[cell]
		check(fall.body.texture == winter.christmas_trees and fall.get_parent().texture == view.FallingTree.STUMP, "장식 수관이 기존 절단점에서 넘어지고 그루터기가 남는다")
		view.set_local_month(1)
		check(fall.body.texture != winter.christmas_trees, "낙하 중에도 1월 외형으로 돌아간다")
	else:
		check(false, "벌목 낙하 애니메이션이 시작된다")
	check(not grid.tree_feet.has(cell), "날짜가 바뀌어도 벤 나무를 다시 만들지 않는다")
	game.calendar.advance(duration)
	check(not snowman.visible and view._winter_clock.is_stopped(), "다음 봄에는 눈사람과 겨울 시계가 정리된다")
	game.free()
	print("겨울 장식·날짜 경계·나무 동작 검증 · 실패 ", failures)
	quit(int(failures > 0))
