extends SceneTree

const Inventory = preload("res://features/inventory/inventory.gd")
const Setup = preload("res://config/initial_inventory.tres")
var checks := 0
var failures := 0

func check(result: bool, label: String) -> void:
	checks += 1
	if not result:
		failures += 1
		push_error(label)

func _initialize() -> void:
	for count: int in [49, 50, 51, 100, 120]:
		var inventory := Inventory.new(Setup)
		check(inventory.add_item("wood", count), "목재 입고 %d" % count)
		var remaining := count
		for i in inventory.bag_size():
			if inventory.bag_item(i) == "wood":
				var expected := mini(remaining, 50)
				check(inventory.store.count_at(i + inventory.SLOT_COUNT) == expected, "분할 수량")
				remaining -= expected
		check(remaining == 0 and inventory.quantity("wood") == count, "총량 보존")
	var inv := Inventory.new(Setup)
	check(inv.add_item("wood", inv.available("wood") - 1), "마지막 칸까지 사용")
	check(not inv.can_store("twig", 1) and not inv.add_item("wood", 2), "빈칸 없는 입고 거절")
	check(inv.can_store("wood", 1) and inv.add_item("wood"), "기존 묶음의 마지막 한 개")
	check(not inv.assign_slot(3, "") and inv.slot_item(3) == "watering_can" and inv.bag_size() == 18, "포화 시 퀵슬롯 유지")
	check(inv.grant_reward("fertilizer", 3) == 3, "포화 상태의 보상 대기")
	check(inv.sell({"wood": 50}) and inv.quantity("fertilizer") == 3, "다른 품목의 자리에도 대기 보상 지급")
	check(inv.sell({"wood": 50}) and inv.quantity("fertilizer") == 3, "대기 보상 중복 지급 방지")
	var equipped := Inventory.new(Setup)
	equipped.add_item("lettuce_seed", 48)
	equipped.consume("lettuce_seed")
	check(equipped.store.count_at(2) == 49, "장착한 묶음의 수량이 먼저 감소")
	equipped.consume("lettuce_seed", 49)
	check(equipped.slot_item(2) == "lettuce_seed" and equipped.store.count_at(2) == 3, "같은 품목이 남으면 퀵슬롯 등록 유지")
	equipped.add_item("lettuce", 50)
	equipped.assign_slot(0, "lettuce")
	equipped.advance_storage(10)
	equipped.add_item("lettuce", 2)
	equipped.advance_storage(290)
	check(equipped.slot_item(0) == "lettuce" and equipped.store.count_at(0) == 2 and equipped.remaining_fresh_seconds("lettuce") == 10, "부패 후 신선한 묶음의 등록과 기한 보존")
	var bench := Inventory.new(Setup)
	bench.add_item("twig", 2)
	bench.add_item("vine", 1)
	bench.add_item("wood", bench.available("wood"))
	check(bench.craft("recipe_hoe", 1) and bench.quantity("hoe") == 1, "재료가 비운 슬롯에 제작 완료")
	print("인벤토리 스택 경계 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
