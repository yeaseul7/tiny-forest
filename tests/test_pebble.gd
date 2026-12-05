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
	var common: Array = inv.catalog.values().filter(func(i): return i is ForageItem and i.season.is_empty())
	var seasonal: Array = inv.catalog.values().filter(func(i): return i is ForageItem and not i.season.is_empty())
	check(common.size() == 3 and seasonal.size() == 4, "공통 3종·제철 4종")
	var stones: Array = grid.forage.keys().filter(func(c): return grid.forage[c] == pebble)
	check(stones.size() == 4 and stones.any(func(c): return forage._trail_edges.has(c)) and stones.any(func(c): return forage._clearings.has(c)), "오솔길 가장자리와 공터 각각에 배치")
	check(stones.all(func(c): return not grid.fence_rect().has_point(grid.cell_center(c)) and grid.surface_at(c) == grid.Surface.GRASS), "울타리와 흙길 밖 빈 땅")
	for id in ["twig", "vine"]:
		var near: Array = grid.forage.keys().filter(func(c): return grid.home.has_point(c) and grid.forage[c].id == id)
		check(near.size() >= inv.progression.recipes.recipe_hoe.materials[id], "첫 도구 주변 재료 " + id)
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
	forage._process(grid.layout.forage_respawn_seconds - 1.0)
	check(grid.forage.values().count(pebble) == stones.size() - 2 and not grid.forage.has(first), "계절 전환·청크 재방문 후 대기 보존")
	forage._process(1.0)
	check(grid.forage.values().count(pebble) == stones.size() and grid.forage.size() == grid.layout.forage_limit + grid.layout.seasonal_forage_count, "60초 재생성 후 공통 상한 보존")
	check(inv.transfer(store, false, 0, 1) and inv.quantity("pebble") == 2, "상자에서 가방으로 회수")
	player.position = grid.shop_door
	tap(KEY_SPACE)
	await create_timer(0.8).timeout
	shop.get_node("%SellMenu").pressed.emit()
	shop.slots.pebble.pressed.emit()
	shop.controls.get_node("%Quantity/%More").pressed.emit()
	check(shop.slots.pebble.get_node("Icon").texture == pebble.icon and shop.controls.get_node("%Total").text.contains("6원"), "돌멩이 아이콘과 두 개 판매 견적")
	var before: int = inv.money
	shop.controls.get_node("%Submit").pressed.emit()
	check(inv.money == before + 6 and inv.quantity("pebble") == 0 and not shop.slots.has("pebble"), "상점에서 수량 −2, 소지금 +6원")
	var old_save: Dictionary = forage.snapshot()
	var legacy_count := 0
	for entry in old_save.active:
		if entry.id == "pebble":
			entry.id = "twig" if legacy_count % 2 == 0 else "vine"
			legacy_count += 1
	check(forage.restore_snapshot(old_save, inv.catalog) and grid.forage.values().count(pebble) == stones.size(), "이전 저장의 자연 채집 상한 안에서 돌멩이 도입")
	var migrated: Dictionary = forage.snapshot()
	check(forage.restore_snapshot(migrated, inv.catalog) and forage.snapshot() == migrated, "여러 번 복원해도 추가 배치 없음")
	game.free()
	await create_timer(0.15).timeout
	print("돌멩이 채집·보관·판매 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
