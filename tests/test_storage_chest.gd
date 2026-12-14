extends SceneTree

const Inventory := preload("res://features/inventory/inventory.gd")
const Setup := preload("res://config/initial_inventory.tres")
const Grid := preload("res://features/farm/farm_grid.gd")
var checks := 0
var failures := 0

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func _initialize() -> void:
	var inv := Inventory.new(Setup)
	var grid := Grid.new(Vector2i(64, 64), 32)
	var recipe: Resource = inv.progression.recipes.recipe_wooden_chest
	inv.money = 150
	check(not inv.purchase("wooden_chest") and not inv.progression.learned.has(recipe.id), "Lv.1 상자 잠김")
	preload("res://tests/mission_fixture.gd").foraging(inv.progression)
	check(not inv.can_purchase("wooden_chest") and not inv.can_purchase(recipe.id), "채집 Lv.2만 달성한 경우 상자와 제작법은 잠김")
	inv.progression.record_action("expand_fence", "wooden_fence", "", 8)
	check(not inv.progression.learned.has(recipe.id) and inv.purchase(recipe.id) and inv.money == 150, "설치 Lv.2가 된 뒤 상자 제작법을 0원에 직접 습득")
	inv.add_item("wood", 12)
	inv.add_item("vine", 4)
	check(inv.craft(recipe.id, 2) and inv.quantity("wooden_chest") == 2 and inv.quantity("wood") == 0, "같은 상자 2개 제작")
	inv.money = 150
	check(inv.purchase("wooden_chest") and inv.money == 0, "완성품 150원 구매")
	inv.assign_slot(0, "wooden_chest")
	var standing := grid.home.position + Vector2i(2, 2)
	var a := standing + Vector2i.RIGHT
	var b := standing + Vector2i.UP
	check(grid.can_place_chest(a, a + Vector2i(15, 0)), "직선 거리 15칸인 잔디에 상자 설치 가능")
	check(grid.can_place_chest(a, a + Vector2i(12, 9)), "대각선 거리 15칸인 잔디에 상자 설치 가능")
	check(grid.can_place_chest(a, a - Vector2i(12, 9)), "농장 밖에서도 반경 안에 있는 농장 잔디에 상자 설치 가능")
	check(not grid.place_chest(a, a + Vector2i(15, 1), inv) and not grid.place_chest(a, a + Vector2i(16, 0), inv) and inv.quantity("wooden_chest") == 3, "반경을 초과하면 설치와 소비 차단")
	check(not grid.can_place_chest(standing, standing) and not grid.can_place_chest(grid.bed_rect.get_center(), standing), "플레이어와 농지 보호")
	check(grid.place_chest(a, standing, inv) and grid.place_chest(b, standing, inv), "같은 상자를 여러 곳에 설치")
	if grid.chests.size() == 2:
		var first := grid.chests[a]
		var second := grid.chests[b]
		check(first.id != second.id and first.store.slots.size() == 12, "상자별 ID와 용량")
		check(not grid.can_move(standing, a) and not grid.place_chest(a, standing, inv), "충돌과 중복 설치 차단")
		check(first.store.put("wood", 600) and not first.store.put("wood", 1) and second.store.total("wood") == 0, "상자별 독립·600개 상한")
		check(not grid.remove_chest(a, inv) and grid.remove_chest(b, inv), "빈 상자만 회수")
		inv.assign_slot(0, "")
		inv.add_item("wooden_chest", inv.available("wooden_chest"))
		first.store.take("wood", 600)
		check(not grid.remove_chest(a, inv) and grid.chests.has(a), "인벤토리 포화 시 철거 보류")
	check(inv.progression.level("foraging") == 2, "상자 조작 행동 기록 없음")
	var isolated := Grid.new(Vector2i(64, 64), 32)
	var installer := Inventory.new(Setup)
	installer.assign_slot(0, isolated.BENCH_ITEM)
	var bench_cell := isolated.home.position + Vector2i(4, 2)
	var standing_cell := bench_cell + Vector2i.DOWN
	var far_cell := bench_cell + Vector2i.RIGHT
	isolated.forage[far_cell] = installer.catalog.twig
	check(not isolated.place_workbench(bench_cell, standing_cell, installer) and installer.quantity(isolated.BENCH_ITEM) == 1, "두 번째 칸만 막혀도 설치와 소비 차단")
	isolated.forage.erase(far_cell)
	check(not isolated.can_place_workbench(Vector2i(isolated.size.x - 1, 4), Vector2i(isolated.size.x - 1, 5)), "두 번째 칸이 월드 밖이면 설치 차단")
	for facing in 4:
		for approach: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var footprint := isolated.workbench_footprint(standing_cell + approach, standing_cell, facing)
			check(footprint.get_area() == 2 and not footprint.has_point(standing_cell), "회전·접근 방향별 점유 칸 2개와 플레이어 공간 보존")
	check(isolated.place_workbench(bench_cell, bench_cell + Vector2i.DOWN, installer), "농장 공터에 제작대 직접 설치")
	check(not isolated.can_move(far_cell + Vector2i.DOWN, far_cell) and not isolated.can_place_chest(far_cell, far_cell + Vector2i.DOWN), "두 번째 점유 칸도 이동·상자 설치 차단")
	check(not isolated.can_place_chest(bench_cell, bench_cell + Vector2i.DOWN), "설치한 제작대와 상자 겹침 차단")
	var corner := isolated.home.position
	var inside := corner + Vector2i.ONE
	for cell: Vector2i in [inside + Vector2i.UP, inside + Vector2i.LEFT, inside + Vector2i.DOWN]:
		isolated.chests[cell] = isolated.Chest.new(10, cell, 12, 50)
	check(not isolated.can_place_chest(inside + Vector2i.RIGHT, inside), "마지막 통로를 막아 시설에 갈 수 없는 배치 차단")
	var edge: Vector2i = grid.bed_rect.get_center() + Vector2i.DOWN
	var target := edge + Vector2i.DOWN
	for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
		var neighbor := target + side
		grid.chests[neighbor] = grid.Chest.new(100, neighbor, 12, 50)
	check(not grid.can_place_chest(target, edge), "상자를 농지 쪽에서만 열 수 있게 되는 배치 차단")
	grid.chests.erase(target + Vector2i.RIGHT)
	check(grid.can_place_chest(target, edge), "잔디에서 접근할 수 있으면 농지 옆에 상자 설치 가능")
	for blocked: Vector2i in [isolated.cell_at(isolated.shop_door), isolated.bed_rect.get_center(), corner - Vector2i.ONE]:
		check(not isolated.can_place_chest(blocked, blocked + Vector2i.LEFT), "시설·농지·농장 밖 배치 제한")
	print("나무 상자 제작·구매·설치·철거 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
