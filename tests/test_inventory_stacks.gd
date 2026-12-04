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
	equipped.add_item("spinach_seed", 48)
	equipped.consume("spinach_seed")
	check(equipped.store.count_at(2) == 49, "장착한 묶음의 수량이 먼저 감소")
	equipped.consume("spinach_seed", 49)
	check(equipped.slot_item(2) == "spinach_seed" and equipped.store.count_at(2) == 3, "같은 품목이 남으면 퀵슬롯 등록 유지")
	equipped.add_item("lettuce", 50)
	equipped.assign_slot(0, "lettuce")
	equipped.add_item("lettuce", 2)
	check(equipped.sell({"lettuce": 50}) and equipped.store.count_at(0) == 2 and equipped.slot_item(0) == "lettuce", "수확물 한 묶음 판매 후 다음 묶음이 등록 슬롯을 채운다")
	var bench := Inventory.new(Setup)
	bench.add_item("twig", 2)
	bench.add_item("vine", 1)
	bench.add_item("wood", bench.available("wood"))
	check(bench.craft("recipe_hoe", 1) and bench.quantity("hoe") == 1, "재료가 비운 슬롯에 제작 완료")
	var lv2 := Inventory.new(Setup)
	lv2.progression.restore({"xp": {"foraging": 36, "logging": 120}})
	check(lv2.bag_size() == 24 and lv2.pack_twigs(-1) == false, "채집 Lv.2에서 소지품 24칸, 선택 가방 슬롯 없으면 묶기 거절")
	var xp_before: Dictionary = lv2.progression.totals.duplicate()
	check(lv2.add_item("twig", 5) and lv2.pack_twigs(lv2.bag_index("twig")), "나뭇가지 5개 묶기")
	check(lv2.quantity("twig") == 0 and lv2.quantity("twig_bundle_5") == 1, "나뭇가지 묶음 수량 보존")
	check(lv2.unpack_twigs(lv2.bag_index("twig_bundle_5")) and lv2.quantity("twig") == 5 and lv2.quantity("twig_bundle_5") == 0, "나뭇가지 묶음 풀기 5개 환급")
	var full_wood := Inventory.new(Setup)
	full_wood.progression.restore({"xp": {"logging": 120}})
	check(full_wood.add_item("wood", 100) and full_wood.add_item("vine", 800), "나무 Lv.2 포화 가방 준비")
	check(full_wood.bag_item(0) == "wood" and full_wood.bag_item(1) == "wood" and full_wood.bag_size() == 18, "목재 두 스택을 가방에 분리")
	var selected_wood := full_wood.bag_index("wood")
	check(full_wood.pack_wood(selected_wood), "가방이 가득 차도 목재 50+50을 더미 하나로 묶기")
	check(full_wood.quantity("wood") == 0 and full_wood.quantity("log_pile") == 1, "포화 상태에서 목재 100개를 더미로 교환")
	check(full_wood.unpack_wood(full_wood.bag_index("log_pile")) and full_wood.quantity("wood") == 100 and full_wood.quantity("log_pile") == 0, "더미를 풀어 두 슬롯에 목재 100개 복구")
	var short_wood := Inventory.new(Setup)
	short_wood.progression.restore({"xp": {"logging": 120}})
	short_wood.add_item("wood", 99)
	var before_short: Array = short_wood.store.slots.duplicate(true)
	check(not short_wood.pack_wood(short_wood.bag_index("wood")) and short_wood.store.slots == before_short, "목재 50+49에서는 묶기 거절·수량 보존")
	var full_twigs := Inventory.new(Setup)
	full_twigs.progression.restore({"xp": {"foraging": 36}})
	check(full_twigs.add_item("twig", 5) and full_twigs.add_item("vine", 1150), "포화 가방의 나뭇가지 입력 준비")
	check(full_twigs.pack_twigs(full_twigs.bag_index("twig")) and full_twigs.quantity("twig_bundle_5") == 1, "빈 슬롯이 없어도 가지 5개를 묶음으로 교환")
	check(full_twigs.unpack_twigs(full_twigs.bag_index("twig_bundle_5")) and full_twigs.quantity("twig") == 5, "포화 상태에서 가지 묶음 풀기")
	check(lv2.progression.totals == xp_before, "묶기·풀기로 경험치가 생기지 않는다")
	var split := Inventory.new(Setup)
	split.progression.restore({"xp": {"logging": 120}})
	# 목재 26+25, 더미 1개, 나머지는 꽉 찬 슬롯이다. 풀면 99개만 들어간다.
	split.store.put_at(4, "wood", 26)
	split.store.put_at(5, "wood", 25)
	split.store.put_at(6, "log_pile", 1)
	for slot in range(7, split.store.slots.size()):
		split.store.put_at(slot, "vine", 50)
	var before_split: Array = split.store.slots.duplicate(true)
	check(not split.bag_conversion(2).enabled and not split.unpack_wood(2) and split.store.slots == before_split, "99개만 담을 수 있으면 전체 취소")
	split.store.take_at(4, 1)
	check(split.bag_conversion(2).enabled and split.unpack_wood(2) and split.quantity("wood") == 150, "기존 두 목재 스택의 여유 50개와 더미가 비운 한 칸에 전량 복구")
	var twigs := Inventory.new(Setup)
	twigs.progression.restore({"xp": {"foraging": 36}})
	twigs.store.put_at(4, "twig", 46)
	twigs.store.put_at(5, "twig_bundle_5", 2)
	for slot in range(6, twigs.store.slots.size()):
		twigs.store.put_at(slot, "vine", 50)
	var before_twigs: Array = twigs.store.slots.duplicate(true)
	check(not twigs.unpack_twigs(1) and twigs.store.slots == before_twigs, "두 묶음 중 하나를 풀 때 네 자리만 남으면 전체 취소")
	twigs.store.take_at(4, 1)
	check(twigs.unpack_twigs(1) and twigs.quantity("twig") == 50 and twigs.quantity("twig_bundle_5") == 1, "기존 가지 스택의 빈 다섯 자리에 전량 복구")
	var bundles := Inventory.new(Setup)
	bundles.progression.restore({"xp": {"logging": 120, "foraging": 36}})
	for row in [["twig", "twig_bundle_5", 5], ["wood", "log_pile", 100]]:
		check(bundles.add_item(row[0], row[2] * 2), "두 묶음 재료 준비")
		for turn in 2:
			var index := bundles.bag_index(row[0])
			check(bundles.apply_bag_conversion(index, bundles.bag_conversion(index).action), "같은 품목 연속 묶기")
		var bundle_slot := bundles.SLOT_COUNT + bundles.bag_index(row[1])
		check(bundles.store.count_at(bundle_slot) == 2 and bundles.sale_quote({row[1]: 1}) <= bundles.catalog[row[0]].sell_price * row[2], "묶음 중첩과 판매 차익 방지")
	print("인벤토리 스택 경계 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
