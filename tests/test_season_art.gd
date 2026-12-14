extends SceneTree

const MAIN := preload("res://game/main.tscn")
const SPRING := preload("res://config/art/default_farm_art.tres")
const FALL := preload("res://features/farm/falling_tree.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	preload("res://config/farm_weeds.tres").set("chance_percent", 0) # 이 테스트는 잡초 없는 밭을 사용한다.
	run.call_deferred()

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func states(game: Node) -> Array:
	var forage: Dictionary = game.get_node("Farm/Forage").snapshot()
	for key in ["active", "pending"]:
		forage[key] = forage[key].filter(func(entry): return entry.id in ["vine", "twig", "pebble"])
	return [game.grid.snapshot(), game.grid.tree_feet.duplicate(), game.grid._trunk_walls.duplicate(true),
		game.inventory.snapshot(), forage]

func check_world(game: Node, season: String) -> void:
	var view = game.get_node("Farm/FarmView")
	var stream = game.get_node("Farm/WorldStream")
	var forage = game.get_node("Farm/Forage")
	var art: Resource = view.art
	var settings: Dictionary = SPRING.seasonal_textures[season]
	for field: String in settings:
		check(art.get(field) == settings[field] and ("/seasons/%s/" % season) in settings[field].resource_path, season + " 원화 " + field)
	check(art.tilled == SPRING.tilled and art.wet_tilled == SPRING.wet_tilled, "마른·젖은 고랑 원본")
	check(view._footpath.texture == art.footpath and view._shop_path.texture == art.footpath and view._headman_path.texture == art.footpath and view._bed_rim.texture == art.bed_rim, "농장 경계와 상점·이장님 댁 계절 길")
	check(stream._tiles.get_source(0).texture == art.terrain and stream._tiles.get_source(1).texture == art.meadow_details and stream._tiles.get_source(2).texture == art.spring_flowers and not stream._tiles.has_source(3), "숲 공용 아틀라스와 제거된 장식")
	for chunk in stream.chunks.values():
		check(chunk.ground.tile_set == stream._tiles and chunk.details.tile_set == stream._tiles, "부분·완성 청크의 지면과 장식")
		for tree: Sprite2D in chunk.props:
			var cell: Vector2i = game.grid.cell_at(tree.position)
			check(tree.texture == view.tree_texture(cell), "숲 수종·좌표")
		for node in chunk.get_children():
			if node is Line2D:
				check(node.texture == art.footpath, "바깥 숲길")
	for cell in view._trees:
		var expected: Texture2D = view.tree_texture(cell)
		check(view._trees[cell].texture == expected, "농장 수종·좌표")
	for cell in forage._sprites:
		var item: Resource = game.grid.forage[cell]
		check(forage._sprites[cell].texture == (art.ground_vine if item.id == "vine" else item.world_texture), "덩굴·나뭇가지 지면 표시")
	check(game.inventory.catalog.vine.icon == preload("res://assets/items/vine.png"), "가방 덩굴 원본")

func home_cover(game: Node) -> Dictionary:
	var result := {}
	for sprite: Sprite2D in game.get_node("Farm/FarmView").ground_details.get_children():
		if sprite.visible:
			result[sprite.position] = [sprite.texture.resource_path, sprite.region_rect, sprite.offset]
	return result

func open_farm(path: String) -> Node:
	var game = MAIN.instantiate()
	game.save_path = path
	game.legacy_calendar_path = path + ".legacy"
	game.process_mode = Node.PROCESS_MODE_DISABLED
	change_scene_to_node(game)
	await scene_changed
	return game

func run() -> void:
	var path := OS.get_temp_dir().path_join("season-art-%d.save" % OS.get_process_id())
	var game = await open_farm(path)
	var grid = game.grid
	var view = game.get_node("Farm/FarmView")
	var stream = game.get_node("Farm/WorldStream")
	var forage = game.get_node("Farm/Forage")
	var cell: Vector2i = grid.bed_rect.get_center()
	grid.till(cell)
	grid.plant(cell, "spinach_seed")
	grid.water(cell)
	grid.fertilize(cell)
	grid.advance_growth(2.0)
	var key := Vector2i.ZERO
	stream._queue.push_front(key)
	stream._build_rows(key, stream.chunk_size / 2)
	var chunk = stream.chunks[key]
	var partial_tree: Sprite2D = chunk.props.front()
	var foot := partial_tree.position
	var crown := FALL.standing_body(partial_tree)
	var before := states(game)
	var duration: int = game.calendar.DAY_SECONDS * game.calendar.DAYS_PER_SEASON
	game.calendar.advance(duration - 0.25)
	check(view.art == SPRING, "경계 직전 봄")
	game.calendar.advance(0.25)
	check(states(game) == before, "계절 경계에서 성장·수분·비료·충돌·수량·재생성 타이머·난수 보존")
	check_world(game, "summer")
	check(crown.texture == partial_tree.texture and partial_tree.position == foot, "흔들린 나무의 수관·접지")
	stream._build_rows(key, stream.chunk_size)
	var tree_cell: Vector2i = grid.cell_at(foot)
	stream._unload(key)
	stream._queue.push_front(key)
	stream._build_rows(key, stream.chunk_size)
	check(view.forest_trees[tree_cell].position == foot and view.forest_trees[tree_cell].texture == view.tree_texture(tree_cell), "재방문한 청크의 나무")
	var sample_vine: Vector2i = grid.forage.find_key(game.inventory.catalog.vine)
	check(grid.gather(sample_vine, game.inventory), "기존 덩굴 채집")
	game.calendar.advance(duration)
	forage._process(grid.layout.forage_respawn_seconds)
	check(forage._pending.is_empty(), "다음 계절에 덩굴 재생성")
	check_world(game, "autumn")
	# 마을 부지에 두 수종이 모두 남는다는 보장이 없으므로 로드된 숲도 검사한다.
	var standing: Dictionary = view._trees.duplicate()
	standing.merge(view.forest_trees)
	standing.erase(tree_cell) # 아래 청크 재생성 검증에 사용한다.
	var cut: Array[Vector2i] = []
	for texture: Texture2D in [view.art.trees, view.art.cherry_trees]:
		for site in standing:
			if standing[site].texture == texture and grid.fell_tree(site, foot):
				cut.append(site)
				break
	check(cut.size() == 2, "일반 나무와 벚나무 벌목 시작")
	game.calendar.advance(duration)
	for site in cut:
		var fall = view._falling[site]
		var tree: Texture2D = view.tree_texture(site)
		check(fall.body.texture == tree and fall.get_node("Leaves").texture == (view.art.cherry_leaf if tree == view.art.cherry_trees else view.art.oak_leaf), "넘어지는 중 겨울 수관과 눈 조각 갱신")
		fall._impact()
		check(fall.landed and fall.get_node("Leaves").emitting, "착지할 때 계절 파티클 방출")
	check_world(game, "winter")
	# 화면 밖에서 재생시킨 나무를 실제 청크 재생성 경로로 다시 불러온다.
	var regrowth_time: float = grid.tree_at(tree_cell).regrowth_seconds
	check(grid.fell_tree(tree_cell, foot), "숲 나무 벌목")
	stream.advance_regrowth(regrowth_time, cell)
	var regrown := false
	for site: Vector2i in grid.regrown_trees:
		if site / int(stream.chunk_size) == key:
			regrown = true
			check(view.forest_trees[site].texture == view.tree_texture(site), "재생한 겨울 숲 나무")
	check(regrown, "숲에 대체 나무 생성")
	await process_frame
	var winter_cover := home_cover(game)
	var inside: Vector2i = grid.bed_rect.get_center() + Vector2i.LEFT
	var added := inside + Vector2i.LEFT
	game.inventory.add_item("mattock")
	game.inventory.assign_slot(0, "mattock")
	game.inventory.select_slot(0)
	check(grid.expand_field(added, inside, game.inventory), "겨울 밭 한 칸 개간")
	for position: Vector2 in winter_cover.keys():
		if grid.cell_at(position) == added:
			winter_cover.erase(position)
	check(home_cover(game) == winter_cover, "개간한 칸 바깥의 기존 장식 유지")
	check(game._save_game(), "개간한 겨울 농장 저장")
	unload_current_scene()
	await process_frame
	game = await open_farm(path)
	check(game.calendar.season_id == "winter", "저장된 겨울 날짜 복원")
	check_world(game, "winter")
	var restored_cover := home_cover(game)
	for position: Vector2 in winter_cover.keys():
		if not restored_cover.has(position) and game.grid.tree_feet.has(game.grid.cell_at(position)):
			winter_cover.erase(position)
	check(restored_cover == winter_cover and not winter_cover.is_empty(), "나무가 들어선 자리 외에는 복원 후에도 겨울 장식이 같다")
	game.calendar.advance(duration)
	check(game.get_node("Farm/FarmView").art == SPRING, "다음 해 봄 원본 복귀")
	unload_current_scene()
	await process_frame
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	print("계절 원화 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
