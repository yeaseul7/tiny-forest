extends SceneTree

const Inventory = preload("res://features/inventory/inventory.gd")
const Setup = preload("res://config/initial_inventory.tres")
const Store = preload("res://features/inventory/stack_store.gd")
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func verify_stacks(inv: RefCounted) -> void:
	for i in inv.store.slots.size():
		var id: String = inv.store.item(i)
		if not id.is_empty():
			check(inv.store.count_at(i) <= inv.catalog[id].max_stack(Setup.stack_limit), "칸별 중첩 제한: " + id)

func _initialize() -> void:
	var inv := Inventory.new(Setup)
	check(inv.remove_item("hoe", 1), "구매 수량 검증 전 기본 호미 제거")
	var expected_seeds: int = inv.quantity("spinach_seed") + 120
	inv.money = 100000
	check(inv.purchase("hoe", 3) and inv.quantity("hoe") == 3, "동일 도구 여러 개 구매")
	check(inv.purchase_error("hoe").is_empty(), "기존 도구가 있어도 총량 제한 안내 없음")
	inv.assign_slot(0, "hoe")
	check(inv.add_item("hoe", 2) and inv.store.count_at(0) == 1, "추가 도구는 장착한 도구에 합치지 않는다")
	var source: int = inv.bag_index("hoe")
	check(not inv.move_to_bag("hoe", source + 1, -1, source), "두 도구를 같은 칸에 합칠 수 없다")
	check(inv.add_item("spinach_seed", 120) and inv.quantity("spinach_seed") == expected_seeds, "씨앗은 99개 이상 보관하며 여러 칸으로 분리")
	check(inv.add_item("fertilizer", 120) and inv.quantity("fertilizer") == 120, "비료 총량 제한 제거")
	inv.store.tidy()
	verify_stacks(inv)
	check(inv.quantity("hoe") == 5 and inv.quantity("spinach_seed") == expected_seeds, "정렬 후 도구 분리와 총수량 보존")
	var saved := inv.snapshot()
	var restored := Inventory.new(Setup)
	check(restored.restore_snapshot(saved) and restored.quantity("hoe") == 5 and restored.quantity("spinach_seed") == expected_seeds, "복수 도구와 99개 이상 씨앗 저장·복원")
	var invalid := saved.duplicate(true)
	invalid.slots[0].count = 2
	check(not restored.validate_snapshot(invalid), "중첩된 도구 저장 데이터 거절")
	var legacy := Inventory.new(Setup)
	check(legacy.restore_snapshot(invalid) and legacy.quantity("hoe") == 6, "이전 저장의 도구 중첩은 빈칸으로 분리해 수량 보존")
	verify_stacks(legacy)
	var chest := Store.new(8, Setup.stack_limit)
	check(inv.transfer(chest, true, inv.SLOT_COUNT + inv.bag_index("hoe"), 1), "도구 상자 입고")
	check(inv.transfer(chest, true, inv.SLOT_COUNT + inv.bag_index("hoe"), 1, 0), "같은 도구 칸에 놓아도 다른 빈칸에 보관")
	chest.tidy()
	check(chest.total("hoe") == 2 and chest.count_at(0) == 1 and chest.count_at(1) == 1, "상자 정렬도 도구 중첩 금지")
	check(inv.transfer(chest, false, 0, 1) and inv.quantity("hoe") == 4, "상자 출고 총량 보존")
	verify_stacks(inv)
	var full := Inventory.new(Setup)
	check(full.add_item("axe", full.available("axe")) and full.quantity("axe") == full.bag_size(), "빈칸 수만큼 도구 보관")
	full.money = 100000
	var before := full.snapshot()
	check(full.purchase_error("hoe") == "소지품 공간 부족" and not full.purchase("hoe") and full.snapshot() == before, "공간 부족 구매는 돈과 수량 보존")
	check(not full.deposit_all(Store.new(1, 50)) and full.snapshot() == before, "상자 공간 부족 전체 입고는 원자적으로 취소")
	check(full.grant_reward("fertilizer", 3) == 3, "가득 찬 가방의 보상은 대기")
	var pending := Inventory.new(Setup)
	check(pending.restore_snapshot(full.snapshot()) and pending._waiting_rewards.get("fertilizer") == 3, "대기 보상 저장·복원")
	check(pending.transfer(Store.new(1, 50), true, pending.SLOT_COUNT, 1) and pending.quantity("fertilizer") == 3 and pending._waiting_rewards.is_empty(), "도구 한 칸을 비우면 대기 보상을 한 번만 수령")
	var old_chest := Store.new(2, 50, 0, inv.store.item_limits)
	var old_slots: Array = [{"id": "hoe", "count": 2}, {}]
	var split: Array = old_chest.separated_tools(old_slots)
	check(split[0].count == 1 and split[1].count == 1 and old_slots[0].count == 2, "상자 구버전 도구 분리와 원본 보존")
	var crowded: Array = [{"id": "hoe", "count": 2}, {"id": "wood", "count": 50}]
	check(old_chest.separated_tools(crowded) == crowded, "구버전 도구를 풀 공간이 없으면 수량을 버리지 않는다")
	var crafting := Inventory.new(Setup)
	crafting.add_item("hoe", 1)
	crafting.add_item("twig", 6)
	crafting.add_item("pebble", 3)
	var before_craft := crafting.snapshot()
	check(crafting.max_craft_batches("recipe_hoe") == 1 and not crafting.craft("recipe_hoe", 3) and crafting.snapshot() == before_craft, "도구 일괄 제작은 재료·수량 변경 없이 거절")
	var job := preload("res://features/crafting/craft_job.gd").new()
	job.inventory = crafting
	check(not job.start("recipe_hoe", 2), "제작 작업도 복수 도구 제작 시작 차단")
	for turn in 3:
		check(crafting.craft("recipe_hoe", 1), "도구는 한 개씩 반복 제작 가능")
	check(crafting.quantity("hoe") == 5, "한 개씩 제작해도 복수 도구 보유 유지")
	for recipe: Resource in crafting.progression.recipes.values():
		if recipe.product.kind == recipe.product.Kind.TOOL:
			crafting.progression.learned[recipe.id] = true
			check(not crafting.craft_error(recipe.id, 2).is_empty(), "모든 종류의 도구에 단일 제작 적용")
	verify_stacks(crafting)
	var rewards := Inventory.new(Setup)
	check(rewards.grant_reward("fertilizer", 120) == 0 and rewards.quantity("fertilizer") == 120, "99개 초과 보상도 공간이 있으면 즉시 수령")
	print("품목별 중첩 규칙 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
