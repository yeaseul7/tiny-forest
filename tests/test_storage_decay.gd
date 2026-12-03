extends SceneTree

var checks := 0
var failures := 0

func check(result: bool, label: String) -> void:
	checks += 1
	if not result:
		failures += 1
		push_error(label)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var game := preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	var inv = game.inventory
	var grid = game.grid
	var player = game.get_node("Farm/Player")
	var anchor: Vector2i = grid.home.position + Vector2i(2, 2)
	var target := anchor + Vector2i.RIGHT
	inv.add_item("wooden_chest")
	inv.assign_slot(0, "wooden_chest")
	check(grid.place_chest(target, anchor, inv), "유효한 위치에 상자 배치")
	var chest = grid.chests[target]
	inv.add_item("lettuce", 49)
	inv.add_item("giant_lettuce", 1)
	inv.advance_storage(60, grid.chests)
	inv.add_item("lettuce", 5)
	var newer: int = inv.store.find("lettuce", inv.SLOT_COUNT + inv.bag_index("lettuce") + 1)
	check(inv.transfer(chest.store, true, newer, 3), "다른 묶음을 선택해도 오래된 작물 세 개 이동")
	var source: int = inv.store.oldest("lettuce")
	check(inv.transfer(chest.store, true, source, 48), "두 수확 시각의 작물 합산")
	check(inv.transfer(chest.store, true, inv.store.find("giant_lettuce"), 1), "희귀 수확물 별도 입고")
	check(chest.store.move_inside(0, 8, 4), "분리한 스택의 기한 보존")
	chest.store.tidy()
	check(inv.transfer(chest.store, false, chest.store.find("lettuce"), 2), "인벤토리로 재이동")
	check(inv.sell({"lettuce": 1}), "먼저 캔 수확물부터 판매")
	player.position = grid.cell_center(Vector2i.ZERO)
	game._process(239.5)
	var world = game.get_node("Farm/Chests")
	check(not game.get_node("Farm/FarmView").visible and world.sprites.is_empty(), "농장 청크 언로드와 월드 표시 해제")
	check(chest.store.total("lettuce") == 49 and chest.store.total("giant_lettuce") == 1, "만료 전 수량 보존")
	game._process(0.5)
	check(chest.store.total("lettuce") == 2 and chest.store.total("giant_lettuce") == 0 and inv.quantity("lettuce") == 3, "월드 언로드 중 만료된 개체만 제거")
	player.position = grid.cell_center(anchor)
	game._process(0)
	check(grid.chests[target].id == chest.id and world.sprites.has(target), "재진입 시 같은 상자 복원")
	check(inv.remaining_fresh_seconds("lettuce", chest.store) == 60, "새 개체의 잔여 시간 보존")
	var data: Dictionary = chest.snapshot()
	check(data.x == target.x and data.y == target.y and data.slots.size() == 12 and data.type == "wooden_chest", "직렬화 가능한 좌표·슬롯 상태")
	game._process(60)
	check(chest.store.total("lettuce") == 0 and inv.quantity("lettuce") == 0, "두 번째 만료")
	check(grid.remove_chest(target, inv) and not grid.remove_chest(target, inv), "부패로 비워진 상자 한 번만 회수")
	game.free()
	await process_frame
	print("보관 상자 선입선출·분리·부패·청크 왕복 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
