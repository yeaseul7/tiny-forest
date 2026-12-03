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
	inv.add_item("lettuce", 5)
	var second_stack: int = inv.store.find("lettuce", inv.SLOT_COUNT + inv.bag_index("lettuce") + 1)
	check(inv.transfer(chest.store, true, second_stack, 3), "가방 두 번째 묶음에서 세 개 입고")
	var source: int = inv.store.find("lettuce")
	check(inv.transfer(chest.store, true, source, 48), "나머지 묶음에서 추가 입고")
	check(inv.transfer(chest.store, true, inv.store.find("giant_lettuce"), 1), "희귀 수확물 별도 입고")
	check(chest.store.move_inside(0, 8, 4), "상자 안에서 스택 분할")
	chest.store.tidy()
	check(inv.transfer(chest.store, false, chest.store.find("lettuce"), 2), "인벤토리로 재이동")
	check(inv.sell({"lettuce": 1}), "가방 상추 한 개 판매")
	player.position = grid.cell_center(Vector2i.ZERO)
	game._process(86400.0)
	var world = game.get_node("Farm/Chests")
	check(not game.get_node("Farm/FarmView").visible and world.sprites.is_empty(), "농장 청크 언로드와 월드 표시 해제")
	check(chest.store.total("lettuce") == 49 and chest.store.total("giant_lettuce") == 1 and inv.quantity("lettuce") == 4, "하루가 지나도 가방과 청크 밖 상자의 일반·희귀 수확물 보존")
	player.position = grid.cell_center(anchor)
	game._process(0)
	check(grid.chests[target].id == chest.id and world.sprites.has(target), "재진입 시 같은 상자 복원")
	var data: Dictionary = chest.snapshot()
	check(data.x == target.x and data.y == target.y and data.slots.size() == 12 and data.type == "wooden_chest", "직렬화 가능한 좌표·슬롯 상태")
	check(not grid.remove_chest(target, inv), "수확물이 든 상자는 회수 불가")
	for i in chest.store.slots.size():
		if chest.store.count_at(i) > 0:
			check(inv.transfer(chest.store, false, i, chest.store.count_at(i)), "오래 보관한 수확물 꺼내기")
	check(inv.sell({"lettuce": 53, "giant_lettuce": 1}) and inv.money == 54 * 20 + 100, "보존된 전체 수확물 판매와 희귀 가격 정산")
	check(grid.remove_chest(target, inv) and not grid.remove_chest(target, inv), "내용물을 꺼낸 상자 한 번만 회수")
	game.free()
	await process_frame
	print("보관 상자 장기 보관·분리·판매·청크 왕복 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
