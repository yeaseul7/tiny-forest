extends SceneTree

const Groups := preload("res://config/item_categories.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	var game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	preload("res://tests/work_fixture.gd").finish_first_greeting(game)
	var inv = game.inventory
	var bag = game.get_node("HUD/Inventory")
	var shop = game.get_node("HUD/SeedShop")
	var bench = game.get_node("HUD/Workbench")
	var counts := {}
	for group: String in Groups.GROUPS:
		counts[group] = [0, 0, 0, 0]
	for item: Resource in inv.catalog.values():
		var group := Groups.group(item)
		check(Groups.subgroup(item) in Groups.GROUPS[group], item.id + "의 세부 분류")
		counts[group][2] += 1
		if inv.SHOP.offers(item):
			counts[group][0] += 1
		if inv.SHOP.accepts_sale(item):
			counts[group][1] += 1
	for recipe: Resource in inv.progression.recipes.values():
		var group := Groups.group(recipe.product)
		counts[group][3] += int(recipe.available)
		if recipe.listed_in_shop and recipe.available:
			counts[group][0] += 1
	check(counts.values() == [[38, 0, 48, 2], [7, 0, 14, 9], [0, 70, 70, 0], [2, 63, 84, 18], [7, 0, 45, 29], [1, 30, 32, 12]], "구매·판매·가방·제작대 분류별 수량 %s" % str(counts))
	check(inv.unlock_label("sprinkler") == "농사 Lv.4" and inv.unlock_label("chair").is_empty() and inv.unlock_label("gate").is_empty(), "설치물마다 실제 해금 조건 표시")
	check(inv.unlock_label("camp_bed").is_empty() and inv.unlock_label("hoe").is_empty(), "기본 물건과 공통 품목은 조건 생략")
	for id in ["axe", "spinach", "wood", "vine"]:
		inv.add_item(id)
	bag.set_inventory_open(true)
	await process_frame
	var tabs = bag.get_node("%BagTabs")
	var before = inv.snapshot()
	tabs.select("재배")
	check(bag._detail_id() == "spinach_seed" and before == inv.snapshot(), "퀵슬롯만 일치해도 장비를 유지하면서 상세 표시")
	tabs.select("도구")
	check(not tabs.filter_menu.visible and bag._detail_id() == "axe", "짧은 도구 목록에는 보조 메뉴가 없음")
	check(bag.quick_slots[2].modulate.a < 1 and bag.quick_slots[3].modulate.a == 1 and bag.bag_slots[bag._bag_cursor].modulate.a == 1, "분야와 상관없이 모든 도구 강조")
	tabs.select("음식")
	check(bag.get_node("%NoMatch").is_visible_in_tree() and not tabs.filter_menu.visible, "빈 카테고리에 필터 숨김")
	bag.set_inventory_open(false)
	check(bag.quick_slots[3].modulate.a == 1 and before == inv.snapshot() and inv.bag_size() == 18, "가방·퀵슬롯·선택·수량 보존")
	bag._set_modal(bag.skills_panel)
	for i in 5:
		await process_frame
	var skills = bag.get_node("%Skills")
	var card = skills.get_node("%Rewards/mattock")
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = card.get_global_rect().get_center()
		event.pressed = pressed
		root.push_input(event, true)
	await process_frame
	var route: String = skills.get_node("%Route").text
	check(skills.get_node("%Source").is_visible_in_tree() and route.contains("200원") and route.contains("90원") and route.contains("도구"), "괭이 카드 한 장에서 두 가격 확인 " + route)
	skills.get_node("%Back").pressed.emit()
	check(skills.get_node("%RewardScroll").visible, "같은 레벨의 목록으로 복귀")
	check(not skills.get_node("%Tabs").has_node("logging"), "벌목 탭 없음")
	bag.set_inventory_open(false)
	bench.open()
	tabs = bench.get_node("%Tabs")
	tabs.select("설치물")
	check(tabs.filter_menu.visible and not bench.slots.has("recipe_chair"), "미습득 설치물은 분류에 포함하고 완성품 전용 나무 의자는 제외")
	tabs.select(Groups.ALL)
	check(not bench.selected.is_empty() and not tabs.filter_menu.visible, "제작대 초기화")
	var craftable: int = inv.progression.recipes.values().filter(func(r): return r.available).size()
	check(bench.slots.size() == craftable, "첫 제작대에 제작 가능한 모든 품목 표시")
	for recipe in inv.progression.recipes.values():
		check(bench.slots.has(recipe.id) == recipe.available, recipe.id + " 제작 가능 여부로 진열")
		if not recipe.available:
			continue
		var slot = bench.slots[recipe.id]
		var locked: bool = not inv.progression.learned.has(recipe.id)
		check(slot.visible and slot.get_node("Slot/Lock").visible == locked, recipe.id + " 습득 여부에 따라 잠금")
		if locked:
			check(not slot.get_node("Slot").source.is_empty(), recipe.id + " 습득 경로 제공")
	check_route(bench, "recipe_mattock", ["농사 Lv.2 필요", "농장 상점", "90원"])
	check_route(bench, "recipe_twig_bundle", ["채집 Lv.2 필요", "농장 상점", "무료 제작법"])
	check_route(bench, "recipe_chopping_block", ["텐트 설치 · 첫 벌목", "목공소에서 우디와 대화"])
	check_route(bench, "recipe_hive", ["채집 Lv.5 필요", "자동 습득"])
	check_route(bench, "recipe_plank", ["우디의 목공소", "50원"])
	check(inv.progression.learn_recipe("recipe_plank"), "목공소 도면 습득")
	var plank = bench.slots.recipe_plank
	check(not plank.get_node("Slot/Lock").visible and plank.get_node("Slot").source.is_empty() and plank.get_node("Slot").price.is_empty(), "습득 즉시 잠금과 구매 안내 제거")
	inv.add_item("twig", 2)
	inv.add_item("pebble")
	tabs.select("도구")
	bench._select("recipe_hoe")
	bench._make()
	check(bench.job.recipe_id == "recipe_hoe" and tabs.filter_menu.disabled and tabs.get_child(0).disabled, "제작 중 탭과 세부 분류 잠금")
	bench._cancel_craft()
	check(not tabs.filter_menu.disabled and not tabs.get_child(0).disabled, "취소하면 필터 잠금 해제")
	bench.close()
	await shop._enter()
	shop._open_trade(shop.Page.BUY)
	var buy_count := 0
	for group: String in counts:
		buy_count += counts[group][0]
	check(shop.slots.size() == buy_count and not shop.slots.has("watering_can") and not shop.slots.has("felling_axe") and not shop.slots.has("wooden_chest"), "판매 대상 보존")
	var all_products: Array = shop.slots.keys()
	var grouped: Array = []
	for group: String in Groups.BUY.slice(1):
		shop.categories.select(group)
		grouped.append_array(shop.slots.keys())
	check(all_products == grouped, "전체 목록과 각 분류의 상품 순서·대상 일치")
	shop.categories.select("재료")
	check(shop.slots.keys() == ["weed", "recipe_twig_bundle"], "잡초와 무료 제작법")
	shop.categories.select("도구")
	check(not shop.categories.filter_menu.visible and shop.slots.size() == 7, "7개 진열 시 세부 메뉴 생략")
	shop._select("mattock")
	check(shop.detail_view.get_node("%Unlock").text == "농사 Lv.2", "구매 조건을 상세에 표시")
	shop.categories.select("재배")
	check(shop.categories.filter_menu.visible and shop.categories.filter_menu.get_popup().item_count == 3, "긴 재배 목록의 두 세부 분류와 전체")
	shop.categories.filter_menu.get_popup().index_pressed.emit(2)
	check(shop.slots.size() == 3 and shop.categories.filter_menu.visible, "분류 선택 후에도 메뉴 유지")
	shop.categories.filter_menu.get_popup().index_pressed.emit(0)
	check(shop.slots.size() == counts["재배"][0] and shop.categories.category == "재배", "세부 분류만 해제")
	check(inv.add_item("raspberry_jam"), "판매용 산딸기 잼 준비")
	shop._open_trade(shop.Page.SELL)
	check(shop.categories.get_child_count() == Groups.SELL.size() and not shop.categories.filter_menu.visible, "판매 전환 시 초기화")
	shop.categories.select("수확물")
	check(shop.slots.keys() == ["spinach"] and not shop.detail_view.get_node("%UnlockFact").visible, "보유한 작물 판매에는 해금 조건 생략")
	shop.categories.select("음식")
	check(shop.slots.keys() == ["raspberry_jam"] and shop.detail_view.get_node("%HarvestPrice").text == "16원", "음식 분류의 산딸기 잼과 판매 단가")
	var before_sale: int = inv.money
	shop.controls.get_node("%Submit").pressed.emit()
	check(inv.quantity("raspberry_jam") == 0 and inv.money == before_sale + 16 and shop.slots.is_empty(), "음식 판매 즉시 정산과 목록 갱신")
	shop.categories.select(Groups.ALL)
	check(shop.slots.has("wood") and shop.slots.has("spinach"), "전체 판매 목록 복귀")
	shop._back()
	await shop._leave()
	for id in inv.progression.skills:
		inv.progression.xp[id] = inv.progression.skills[id].xp_thresholds[-1]
	inv.progression.restore({"levels": {"farming": 5, "foraging": 5, "logging": 5}})
	inv.progression.changed.emit()
	bag.set_inventory_open(true)
	check(inv.bag_size() == 42 and bag.get_node("%BagTabs").category == Groups.ALL, "확장한 가방에서 전체로 복귀")
	tabs = bag.get_node("%BagTabs")
	for id in ["lettuce_seed", "strawberry_seed", "young_radish_seed", "pea_seed", "chives_seed", "cucumber_seed"]:
		inv.add_item(id)
	inv.add_item("lettuce_seed", 50)
	tabs.select("재배")
	check(not tabs.filter_menu.visible, "같은 씨앗이 여러 칸에 있어도 한 종류로 계산")
	inv.add_item("zucchini_seed")
	check(not tabs.filter_menu.visible, "8종이 모두 씨앗일 때 세부 분류 생략")
	inv.add_item("fertilizer")
	check(tabs.filter_menu.visible, "비료를 더하면 세부 분류 표시")
	tabs.set_subgroup("비료·약제")
	check(bag._detail_id() == "fertilizer", "선택한 비료로 이동")
	tabs.set_subgroup("씨앗·모종")
	check(bag._detail_id() == "lettuce_seed", "첫 번째 씨앗으로 이동")
	var stat = bag.get_node("%Stats").get_child(0).get_child(0)
	check(stat.get_child(-1).text == "농사 Lv.2", "가방 상세에 해금 조건 표시")
	bag.set_inventory_open(false)
	bench.open()
	tabs = bench.get_node("%Tabs")
	var by_group: Array = []
	for group: String in Groups.BUY.slice(1):
		tabs.select(group)
		for id in bench.slots:
			if bench.slots[id].visible:
				by_group.append(id)
	check(by_group.size() == craftable and by_group.all(func(id): return by_group.count(id) == 1), "제작 가능한 모든 도면은 한 분류에만 표시")
	tabs.select("설치물")
	check(tabs.filter_menu.visible, "승급 후 설치물 세부 분류 표시")
	tabs.set_subgroup("가구·보관")
	check(not bench.slots.has("recipe_chair") and bench.slots.recipe_wooden_chest.visible and not bench.slots.recipe_wooden_fence.visible, "구매 전용 가구는 승급 후에도 제외")
	bench._select("recipe_wooden_chest")
	check(not bench.get_node("%Unlock").visible, "옛 제작법에 폐지한 레벨을 표시하지 않음")
	bench.close()
	game.queue_free()
	await process_frame
	print("공통 분류 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func check_route(bench: Control, id: String, expected: Array) -> void:
	bench._select(id)
	check(bench.get_node("%Make").disabled and not bench.job.start(id, 1), id + " 미습득 제작 차단")
	for control in [bench.slots[id], bench.get_node("%Result")]:
		var tip: Control = control._make_custom_tooltip(control.tooltip_text)
		var words := tip.find_children("*", "Label", true, false).map(func(label): return label.text)
		check(expected.all(func(word): return words.has(word)), id + " 툴팁 " + str(words))
		tip.free()
