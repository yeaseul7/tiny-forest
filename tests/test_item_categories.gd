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
		counts[group][3] += 1
		if recipe.listed_in_shop and recipe.available:
			counts[group][0] += 1
	check(counts.values() == [[23, 0, 26, 1], [7, 0, 9, 5], [0, 40, 40, 0], [2, 11, 28, 5], [3, 0, 26, 23], [1, 0, 13, 4]], "구매·판매·가방·제작대 분류별 수량 %s" % str(counts))
	check(inv.unlock_label("sprinkler") == "농사 Lv.4" and inv.unlock_label("chair") == "벌목 Lv.2" and inv.unlock_label("gate") == "설치 Lv.2", "설치물마다 실제 해금 조건 표시")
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
	skills._choose("logging")
	check(skills.get_node("%Rewards/log_pile").route.contains("100개"), "가방에서 통나무 더미 제작")
	skills.turn_page(-1)
	route = skills.get_node("%Rewards/chopping_block").route
	check(route.contains("우디") and route.contains("첫 벌목") and not route.contains("0원"), "장작 받침대의 전수 경로")
	bag.set_inventory_open(false)
	bench.open()
	tabs = bench.get_node("%Tabs")
	tabs.select("설치물")
	check(not tabs.filter_menu.visible and not bench.slots.has("recipe_chair"), "숨은 나무 의자는 분류 수량에서도 제외")
	tabs.select(Groups.ALL)
	check(not bench.selected.is_empty() and not tabs.filter_menu.visible, "제작대 초기화")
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
	check(shop.slots.size() == 36 and not shop.slots.has("watering_can") and not shop.slots.has("felling_axe") and not shop.slots.has("wooden_chest"), "판매 대상 보존")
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
	check(shop.slots.size() == 23 and shop.categories.category == "재배", "세부 분류만 해제")
	shop._open_trade(shop.Page.SELL)
	check(shop.categories.get_child_count() == 3 and not shop.categories.filter_menu.visible, "판매 전환 시 초기화")
	shop.categories.select("수확물")
	check(shop.slots.keys() == ["spinach"] and not shop.detail_view.get_node("%UnlockFact").visible, "보유한 작물 판매에는 해금 조건 생략")
	shop.categories.select(Groups.ALL)
	check(shop.slots.has("wood") and shop.slots.has("spinach"), "전체 판매 목록 복귀")
	shop._back()
	await shop._leave()
	for id in inv.progression.skills:
		inv.progression.xp[id] = inv.progression.skills[id].xp_thresholds[-1]
	inv.progression._resolve(false)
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
	check(by_group.size() == 38 and by_group.all(func(id): return by_group.count(id) == 1), "38개 제작법의 단일 분류")
	tabs.select("설치물")
	check(tabs.filter_menu.visible, "승급 후 설치물 세부 분류 표시")
	tabs.set_subgroup("가구·보관")
	check(bench.slots.recipe_chair.visible and bench.slots.recipe_wooden_chest.visible and not bench.slots.recipe_wooden_fence.visible, "벌목과 설치 가구를 함께 표시")
	bench._select("recipe_chair")
	check(bench.get_node("%Unlock").visible and bench.get_node("%Unlock").text == "벌목 Lv.2", "배운 제작법도 해금 레벨 확인")
	bench.close()
	game.queue_free()
	await process_frame
	print("공통 분류 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
