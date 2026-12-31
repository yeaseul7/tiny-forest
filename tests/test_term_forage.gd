extends SceneTree

const Main := preload("res://game/main.tscn")
const Fixture := preload("res://tests/work_fixture.gd")
const NEW_ITEMS := ["dallae", "mugwort", "honeysuckle", "purslane", "kudzu_flower", "wild_chrysanthemum", "cocklebur", "winter_mushroom"]
const TOTALS := [8,9,11,12,11,8, 8,9,10,12,11,10, 8,8,9,10,12,9, 8,9,10,9,9,9]
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	root.size = Vector2i(704, 448)
	var game = Main.instantiate()
	root.add_child(game)
	game.set_process(false)
	game._save_enabled = false
	var player = game.get_node("Farm/Player")
	player.set_physics_process(false)
	var grid = game.grid
	var inv = game.inventory
	var clock = game.calendar
	var forage = game.get_node("Farm/Forage")
	var items: Array = inv.forage_unlocks(1, true)
	check(items.size() == 12, "채집 Lv.1 제철 12종")
	var common := {}
	for pos in grid.forage:
		if grid.forage[pos].season.is_empty():
			common[pos] = grid.forage[pos]
	check(common.size() == 32, "공통 재료 32곳")
	# 매 절기마다 같은 저장을 다시 읽어도 배치와 공통 재료 난수열이 달라지지 않는다.
	for index in TOTALS.size():
		if index > 0:
			clock.advance(clock.DAYS_PER_TERM * clock.DAY_SECONDS)
		var label: String = clock.term + " · "
		var regions := {}
		var nearest := 128
		var card := preload("res://features/progression/skill_reward.tscn").instantiate()
		card.present(inv, inv.progression.skills.foraging, 1, "seasonal_gather")
		check(inv.term_index == index and card.route.contains(clock.term), label + "숙련도 절기")
		for item: Resource in items:
			var count: int = item.count_for_term(index)
			check(grid.forage.values().count(item) == count, label + item.display_name + " 수량")
			check(card.route.contains(item.display_name) == (count > 0), label + item.display_name + " 표시")
			check(game.requests._eligible(item.id) == (count > 0), label + item.display_name + " 공고")
		card.free()
		check(grid.forage.size() == 32 + TOTALS[index], label + "제철 총수")
		for cell: Vector2i in grid.forage:
			var plant: Resource = grid.forage[cell]
			if plant.season.is_empty():
				check(common.get(cell) == plant, label + "공통 재료 위치 유지")
				continue
			var offset: Vector2i = (cell - grid.bed_rect.get_center()).abs()
			nearest = mini(nearest, offset.x + offset.y)
			regions[cell / grid.layout.chunk_size] = true
			check(not grid.is_farmland(cell) and not grid.common_field.reserved(cell) and not grid.village_hall.lot.grow_side(SIDE_TOP, 1).has_point(cell), label + "부지·지붕 회피")
			check(forage._has_approach(cell) and forage._sprites[cell].get_node("GatherGlint").is_playing(), label + "접근·반짝임")
			check(grid.forage.keys().all(func(other): return cell == other or cell.distance_squared_to(other) >= 4), label + "군락 한 칸 이상 간격")
		check(nearest <= 10 and regions.size() >= 7, label + "시작 밭 주변과 맵 전역 분산")
		var state: Dictionary = forage.snapshot()
		check(forage.restore_snapshot(state, inv.catalog) and state == forage.snapshot(), label + "저장 복원")
	clock.advance(clock.DAYS_PER_TERM * clock.DAY_SECONDS)
	check(clock.year == 2 and grid.forage.values().count(inv.catalog.shepherds_purse) == 8, "새해 입춘")
	check_harvest(game, forage, player)
	check_boundaries(game, forage, player)
	await Fixture.finish_scene(game)
	print("24절기 채집 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func check_harvest(game: Node, forage: Node, player: Node2D) -> void:
	var inv = game.inventory
	var clock = game.calendar
	var grid = game.grid
	var work = player.get_node("Tilling")
	clock.advance(10 * clock.DAY_SECONDS)
	for i in NEW_ITEMS.size():
		if i > 0 and i % 2 == 0:
			clock.advance(clock.DAYS_PER_SEASON * clock.DAY_SECONDS)
		var id: String = NEW_ITEMS[i]
		var plant: Resource = inv.catalog[id]
		var cell = grid.forage.find_key(plant)
		check(cell != null and plant.icon.get_size() == Vector2(32,32) and plant.world_texture.get_size() == Vector2(32,32), id + " 필드와 가방 원화")
		if cell == null:
			continue
		var previous: Array = grid.forage.keys()
		Fixture.stand_by(player, cell)
		check(work.try_start() and work.active_action == "gather", id + " 맨손 채집")
		work.advance(1.0)
		check(inv.quantity(id) == 1 and inv.progression.history.count("gather", id) == 1, id + " 채집 기록")
		forage._process(119.0)
		var state: Dictionary = forage.snapshot()
		check(not grid.forage.has(cell) and state.pending.size() == 1 and is_equal_approx(state.pending[0].remaining, 1.0), id + " 119초 대기")
		check(forage.restore_snapshot(state, inv.catalog), id + " 대기 복원")
		forage._process(1.0)
		check(forage._pending.is_empty() and not grid.forage.has(cell) and grid.forage.keys().any(func(pos): return pos not in previous and grid.forage[pos] == plant), id + " 120초 뒤 새 위치")
		var cash: int = inv.money
		check(inv.sell({id:1}) and inv.money == cash + (6 if i < 4 else 5), id + " 판매")

func check_boundaries(game: Node, forage: Node, player: Node2D) -> void:
	var clock = game.calendar
	var grid = game.grid
	var inv = game.inventory
	var board = game.requests
	clock.advance((clock.DAYS_PER_SEASON - clock.day + 24) * clock.DAY_SECONDS)
	check(clock.day == 24 and board._eligible("shepherds_purse"), "냉이 마지막 수락일")
	clock.advance(clock.DAY_SECONDS)
	check(not board._eligible("shepherds_purse") and board._eligible("mugwort"), "마감 전에 사라지는 냉이 공고 제외")
	var plant: Resource = inv.catalog.shepherds_purse
	var cell: Vector2i = grid.forage.find_key(plant)
	Fixture.stand_by(player, cell)
	var work = player.get_node("Tilling")
	check(work.try_start() and work.active_action == "gather", "절기 직전 냉이 채집 시작")
	clock.advance(clock.DAY_SECONDS)
	check(grid.forage.get(cell) == plant, "절기 경계 작업 보호")
	work.advance(1.0)
	forage._process(1.0)
	check(inv.quantity(plant.id) == 1 and forage._pending.all(func(entry): return entry.item != plant), "마지막 한 포기 채집 후 대기 제거")
	board.cards.append({"id":"shepherds_purse", "who":"sundeok", "qty":2, "level":1, "until":clock.elapsed_days + 1})
	board.changed.emit()
	check(grid.forage.values().count(plant) == 1, "구버전 수락 의뢰 부족분 한 자리 보장")
	clock.advance(clock.DAY_SECONDS)
	board.cards.clear()
	board.changed.emit()
	check(forage._order_items.is_empty(), "마감 후 예외 해제")
