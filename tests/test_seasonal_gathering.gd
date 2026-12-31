extends SceneTree

const MAIN := preload("res://game/main.tscn")
const Fixture := preload("res://tests/work_fixture.gd")
const WILD := ["shepherds_purse", "wild_raspberry", "acorn", "silvergrass"]
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func matches_habitat(game: Node, cell: Vector2i, item: Resource) -> bool:
	var grid = game.grid
	var point := Vector2(cell) + Vector2(0.5, 0.5)
	match item.habitat:
		&"trail":
			return grid.bed_rect.grow(8).has_point(cell) or grid.near_trail(point, 3.5)
		&"clearing":
			var radius: Vector2 = Vector2(grid.size) * grid.layout.clearing_radius
			for spot: Vector2 in grid.layout.clearings:
				if ((point - spot * Vector2(grid.size)) / radius).length() <= 1:
					return true
		&"woodland_edge", &"oak":
			var art = game.get_node("Farm/FarmView").art
			for offset: Vector2i in [Vector2i.UP, Vector2i(-1, -1), Vector2i(1, -1)]:
				var trunk := cell + offset
				if game.get_node("Farm/WorldStream").has_standing_tree(trunk) and (item.habitat != &"oak" or art.tree_texture(trunk - grid.home.position) == art.trees):
					return true
	return false

func run() -> void:
	var game = MAIN.instantiate()
	root.add_child(game)
	game.set_process(false)
	var grid = game.grid
	var forage = game.get_node("Farm/Forage")
	var inv = game.inventory
	var player = game.get_node("Farm/Player")
	var stream = game.get_node("Farm/WorldStream")
	var work = player.get_node("Tilling")
	player.set_physics_process(false)
	inv.add_item("wooden_chest")
	inv.assign_slot(0, "wooden_chest")
	var standing: Vector2i = grid.home.position + Vector2i(2, 2)
	var chest_cell := standing + Vector2i.RIGHT
	check(grid.place_chest(chest_cell, standing, inv), "보관할 나무 상자 설치")
	game.calendar.advance(15 * game.calendar.DAY_SECONDS)
	for index in WILD.size():
		var id: String = WILD[index]
		var item: Resource = inv.catalog[id]
		var reward := preload("res://features/progression/skill_reward.tscn").instantiate()
		reward.present(inv, inv.progression.skills.foraging, 1, "seasonal_gather")
		var representative: Resource = inv.catalog.winter_mushroom if id == "silvergrass" else item
		check(reward.get_node("Icon").texture == representative.world_texture and reward.route.contains("Space") and reward.route.contains(item.display_name), id + " 숙련도 카드에 제철 필드 원화와 조작 안내 표시")
		reward.free()
		var types := {}
		for entry in grid.forage.values():
			types[entry.id] = true
		check(types.has_all(["twig", "vine", "pebble", id]) and WILD.filter(func(candidate): return types.has(candidate)) == [id], id + " 공통 채집물 3종과 해당 계절의 대표 제철 품목")
		for site: Vector2i in grid.forage:
			if grid.forage[site] == item:
				check(matches_habitat(game, site, item), id + " 실제 서식 환경")
		var picked = grid.forage.find_key(item)
		if picked == null:
			check(false, id + " 채집 위치 누락")
			continue
		var cell: Vector2i = picked
		Fixture.stand_by(player, cell, Vector2i.LEFT)
		inv.select_slot(0)
		var prior_count: int = inv.progression.history.count("gather")
		var room: int = inv.available("wood")
		check(inv.add_item("wood", room) and not work.try_start() and grid.forage.get(cell) == item and inv.progression.history.count("gather") == prior_count, id + " 가방 포화 시 바닥과 행동 기록 보존")
		inv.sell({"wood": room})
		check(work.try_start(), id + " 맨손 채집 시작")
		work.advance(1)
		work.advance(1)
		check(inv.quantity(id) == 1 and inv.progression.history.count("gather") == prior_count + 1 and not grid.forage.has(cell), id + " 한 개와 행동 기록 한 번")
		if id == "wild_raspberry":
			check(forage._bushes.has(cell) and forage._bushes[cell].texture == item.picked_texture and grid.workbench_cell_occupied(cell), "열매가 사라진 덤불의 표시와 설치 점유")
			forage._process(grid.layout.seasonal_respawn_seconds)
			check(not grid.forage.has(cell) and not forage._bushes.has(cell), "다른 덤불로 이동")
			Fixture.stand_by(player, grid.forage.find_key(item), Vector2i.LEFT)
			check(work.try_start(), "재생성된 산딸기 채집")
			work.advance(1)
		# 한 개는 실제 보관 슬롯으로 옮기고, 다른 한 개는 가방에서 계절을 넘긴다.
		var second = grid.forage.find_key(item)
		if second != null:
			Fixture.stand_by(player, second, Vector2i.LEFT)
			check(work.try_start(), id + " 추가 1개 채집")
			work.advance(1)
		var chest = grid.chests[chest_cell]
		check(inv.transfer(chest.store, true, inv.SLOT_COUNT + inv.bag_index(id), 1), id + " 상자로 이동")
		var before: int = inv.quantity(id)
		var previous: Dictionary = forage.snapshot()
		var key: Vector2i = cell / int(stream.chunk_size)
		game.calendar.advance(game.calendar.DAY_SECONDS * game.calendar.DAYS_PER_SEASON)
		stream.update_focus(grid.cell_center(Vector2i(1, 1)), Vector2.ZERO)
		stream.update_focus(grid.cell_center(cell), Vector2.ZERO)
		forage._process(grid.layout.seasonal_respawn_seconds + 1)
		check(stream.chunks.has(key) and item not in grid.forage.values() and not forage._bushes.has(cell), id + " 청크 재방문 및 이전 계절 예약 제거")
		check(forage.restore_snapshot(previous, inv.catalog) and item not in grid.forage.values() and forage._pending.all(func(r): return r.item != item), id + " 이전 계절의 활성·예약 스냅샷 복원")
		var state: Dictionary = forage.snapshot()
		check(forage.restore_snapshot(state, inv.catalog) and item not in grid.forage.values() and inv.quantity(id) == before and chest.store.total(id) == 1, id + " 재로드·보관 수량 보존")
		for site: Vector2i in grid.forage:
			if not grid.forage[site].season.is_empty():
				check(forage._sprites[site].get_node("GatherGlint").is_playing(), id + " 다음 계절의 채집물 표시 복원")
		var cash: int = inv.money
		check(inv.sell({id: 1}) and inv.money == cash + item.sell_price, id + " 계절이 지나도 판매")
	await Fixture.finish_scene(game)
	print("계절 채집·보관·재생성 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
