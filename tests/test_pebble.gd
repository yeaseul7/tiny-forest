extends "res://tests/test_forage.gd"

const ForageItem := preload("res://config/forage_item.gd")

func run() -> void:
	root.size = root.content_scale_size
	var game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	var grid = game.grid
	var inv = game.inventory
	var forage = game.get_node("Farm/Forage")
	var stream = game.get_node("Farm/WorldStream")
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var shop = game.get_node("HUD/SeedShop")
	game.set_process(false)
	forage.set_process(false)
	player.set_physics_process(false)
	var pebble: Resource = inv.catalog.pebble
	var common: Array = inv.catalog.values().filter(func(i): return i is ForageItem and i.season.is_empty() and i.habitat != &"dinner")
	var seasonal: Array = inv.catalog.values().filter(func(i): return i is ForageItem and not i.season.is_empty())
	check(common.size() == 3 and seasonal.size() == 12, "공통 3종·제철 12종")
	var stones: Array = grid.forage.keys().filter(func(c): return grid.forage[c] == pebble)
	var near_stones := stones.filter(func(c): return grid.home.has_point(c))
	var forest_stones := stones.filter(func(c): return not grid.home.has_point(c))
	var view = game.get_node("Farm/FarmView")
	check(stones.size() == 16 and not near_stones.is_empty() and not forest_stones.is_empty(), "빈 풀밭이 있는 농장과 바깥 숲에 돌멩이 16개 배치")
	check(near_stones.any(func(c): return not view.near_home_path(c, grid.tile_size * 1.5)), "길에서 떨어진 농장 풀밭에도 배치")
	var clearings: Array = forage._habitat_sites(inv.catalog.silvergrass)
	check(forest_stones.any(func(c): return not grid.near_trail(Vector2(c) + Vector2(0.5, 0.5), 2.5) and not clearings.has(c)), "오솔길과 지정 공터 밖의 숲 풀밭에도 배치")
	check(stones.all(func(c): return not stream.tree_covers_ground(c)), "나무에 가리지 않는 자리에서 발견")
	check(stones.all(func(c): return not grid.fence_rect().has_point(grid.cell_center(c)) and grid.surface_at(c) == grid.Surface.GRASS), "울타리와 흙길 밖 빈 땅")
	var nearby: Array = grid.forage.keys().filter(func(c): return grid.home.has_point(c)).map(func(c): return grid.forage[c].id)
	check(nearby.count("twig") >= 2 and nearby.has("vine"), "농장 주변에서 나뭇가지와 덩굴 채집")
	var axe_materials: Dictionary = inv.progression.recipes.recipe_axe.materials
	for id in axe_materials:
		check(grid.forage.values().count(inv.catalog[id]) >= axe_materials[id], "시작 시 첫 손도끼에 필요한 재료를 채집할 수 있음 · " + id)
	if stones.size() < 2:
		quit(1)
		return
	for i in 4:
		check(stones.all(func(c): return grid.forage.get(c) == pebble), grid.season_id + " 공통 돌멩이 위치 보존")
		game.calendar.advance(game.calendar.DAY_SECONDS * game.calendar.DAYS_PER_SEASON)
	var first: Vector2i = stones[0]
	var second: Vector2i = stones[1]
	Fixture.stand_by(player, first, Vector2i.LEFT)
	game._process(0)
	check(work.action_hint().contains("돌멩이 줍기") and forage._selected == first, "기존 대상 표시와 줍기 안내")
	tap(KEY_SPACE)
	work.advance(0.99)
	check(work.is_working() and inv.quantity("pebble") == 0, "1초 이전 미지급")
	tap(KEY_ESCAPE)
	work.advance(2.0)
	check(grid.forage.get(first) == pebble and inv.progression.history.count("gather") == 0, "취소 시 돌멩이와 행동 기록 보존")
	tap(KEY_SPACE)
	var full: int = inv.available("wood")
	inv.add_item("wood", full)
	work.advance(1)
	check(not work.is_working() and grid.forage.get(first) == pebble and inv.quantity("pebble") == 0 and inv.progression.history.count("gather") == 0, "도중 가방 포화 시 지급·제거 없음")
	check(inv.sell({"wood": full}), "가방 여유 복구")
	for cell: Vector2i in [first, second]:
		Fixture.stand_by(player, cell, Vector2i.LEFT)
		tap(KEY_SPACE)
		check(work.is_working() and work.active_tool == player.bare_hands_tool, "Space로 맨손 줍기")
		work.advance(1.0)
		work.advance(1.0)
	check(inv.quantity("pebble") == 2 and inv.progression.history.count("gather") == 2 and not grid.forage.has(first) and not grid.forage.has(second), "두 번 완료해 두 개와 채집 두 건 기록")
	var standing: Vector2i = grid.home.position + Vector2i(2, 2)
	var chest_cell := standing + Vector2i.RIGHT
	inv.add_item("wooden_chest")
	inv.assign_slot(0, "wooden_chest")
	check(grid.place_chest(chest_cell, standing, inv), "나무 상자 설치")
	var store = grid.chests[chest_cell].store
	check(inv.transfer(store, true, inv.SLOT_COUNT + inv.bag_index("pebble"), 1, 0) and store.total("pebble") == 1 and inv.quantity("pebble") == 1, "돌멩이 한 개씩 상자와 가방 보관")
	game.calendar.advance(game.calendar.DAY_SECONDS * game.calendar.DAYS_PER_SEASON)
	var far: Vector2i = Vector2i.ZERO if first.x >= 32 else grid.size - Vector2i.ONE
	player.position = grid.cell_center(far)
	game._process(0)
	check(not stream.chunks.has(first / int(stream.chunk_size)), "채집한 청크 이탈")
	player.position = grid.cell_center(first)
	game._process(0)
	forage._process(9.0)
	check(grid.forage.values().count(pebble) == stones.size() - 2 and not grid.forage.has(first), "계절 전환·청크 재방문 후 대기 보존")
	forage._process(1.0)
	check(grid.forage.values().count(pebble) == stones.size() and grid.forage.size() == grid.layout.forage_limit + inv.catalog.shepherds_purse.count_for_term(0), "10초 재생성 후 공통 상한 보존")
	check(inv.transfer(store, false, 0, 1) and inv.quantity("pebble") == 2, "상자에서 가방으로 회수")
	await preload("res://tests/work_fixture.gd").visit_shop(game)
	shop.get_node("%SellMenu").pressed.emit()
	shop.slots.pebble.pressed.emit()
	shop.controls.get_node("%SellAll").pressed.emit()
	check(shop.slots.pebble.get_node("Icon").texture == pebble.icon and shop.controls.get_node("%Total").text.contains("6원"), "돌멩이 아이콘과 두 개 판매 견적")
	var before: int = inv.money
	shop.controls.get_node("%Submit").pressed.emit()
	check(inv.money == before + 6 and inv.quantity("pebble") == 0 and not shop.slots.has("pebble"), "상점에서 수량 −2, 소지금 +6원")
	var old_save: Dictionary = forage.snapshot()
	var old_stones: Array = old_save.active.filter(func(entry): return entry.id == "pebble")
	for entry in old_stones.slice(4):
		old_save.active.erase(entry)
	var waiting: Dictionary = old_save.duplicate(true)
	for i in 2:
		var entry: Dictionary = old_stones[i].duplicate()
		waiting.active.erase(entry)
		entry.remaining = 55.0 if i == 0 else 7.0
		waiting.pending.append(entry)
	check(forage.restore_snapshot(waiting, inv.catalog) and grid.forage.values().count(pebble) == 14 and forage._pending.size() == 2, "돌멩이 4자리였던 저장에 새 자리 12개만 보충")
	check(forage._pending[0].remaining == 10.0 and forage._pending[1].remaining == 7.0, "기존 돌멩이의 대기는 10초 이내로 줄이고 짧은 잔여 시간은 보존")
	var updated: Dictionary = forage.snapshot()
	check(forage.restore_snapshot(updated, inv.catalog) and forage.snapshot() == updated, "재생성을 기다리는 중에 다시 불러와도 돌멩이 수량 보존")
	var legacy_count := 0
	for entry in old_save.active:
		if entry.id == "pebble":
			entry.id = "twig" if legacy_count % 2 == 0 else "vine"
			legacy_count += 1
	check(forage.restore_snapshot(old_save, inv.catalog) and grid.forage.values().count(pebble) == stones.size(), "이전 저장의 자연 채집 상한 안에서 돌멩이 도입")
	var migrated: Dictionary = forage.snapshot()
	check(forage.restore_snapshot(migrated, inv.catalog) and forage.snapshot() == migrated, "여러 번 복원해도 추가 배치 없음")
	var outside: Vector2i = grid.forage.keys().filter(func(c): return grid.forage[c] == pebble and not grid.home.has_point(c)).front()
	check(grid.gather(outside, inv), "숲 돌멩이 채집 후 재생성 대기")
	forage._process(1.0)
	for cell: Vector2i in grid.forage.keys():
		if grid.home.has_point(cell) and grid.forage[cell] == pebble:
			grid.gather(cell, inv)
	check(forage.restore_snapshot(forage.snapshot(), inv.catalog), "농장 풀밭이 빈 상태로 저장하고 복원")
	var before_respawn: int = grid.forage.values().count(pebble)
	forage._process(9.0)
	check(grid.forage.values().count(pebble) == before_respawn + 1 and not forage._pending.any(func(entry): return entry.old_cell == outside), "숲에서 주운 돌멩이가 저장 복원 뒤에도 10초에 빈 풀밭으로 재생성")
	await Fixture.finish_scene(game)
	print("돌멩이 채집·보관·판매 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
