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
	check(recipe.seconds == 3 and inv.progression.learned.has(recipe.id), "기본 상자 제작법")
	inv.add_item("wood", 12)
	inv.add_item("vine", 4)
	check(inv.craft(recipe.id, 2) and inv.quantity("wooden_chest") == 2 and inv.quantity("wood") == 0, "같은 상자 2개 제작")
	inv.money = 150
	check(inv.purchase("wooden_chest") and inv.money == 0, "완성품 150원 구매")
	inv.assign_slot(0, "wooden_chest")
	var standing := grid.home.position + Vector2i(2, 2)
	var a := standing + Vector2i.RIGHT
	var b := standing + Vector2i.UP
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
	check(inv.progression.totals.foraging == 0, "상자 조작 경험치 없음")
	var isolated := Grid.new(Vector2i(64, 64), 32)
	var corner := isolated.home.position
	var inside := corner + Vector2i.ONE
	for cell: Vector2i in [inside + Vector2i.UP, inside + Vector2i.LEFT, inside + Vector2i.DOWN]:
		isolated.chests[cell] = isolated.Chest.new(10, cell, 12, 50)
	check(not isolated.can_place_chest(inside + Vector2i.RIGHT, inside), "마지막 통로를 막아 시설에 갈 수 없는 배치 차단")
	for blocked: Vector2i in [isolated.cell_at(isolated.shop_door), isolated.cell_at(isolated.bench_bounds.get_center()), isolated.bed_rect.get_center(), corner - Vector2i.ONE]:
		check(not isolated.can_place_chest(blocked, blocked + Vector2i.LEFT), "시설·농지·농장 밖 배치 제한")
	print("나무 상자 제작·구매·설치·철거 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
