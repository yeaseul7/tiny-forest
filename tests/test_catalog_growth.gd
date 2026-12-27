extends SceneTree

var failed := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(label)

func run() -> void:
	root.size = Vector2i(704, 448)
	var game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	var stock = game.inventory
	# 검사용 목록은 모델 인스턴스에만 추가한다.
	for i in 36:
		var recipe: Resource = stock.progression.recipes.recipe_axe.duplicate()
		recipe.id = "test_recipe_%d" % i
		recipe.product = recipe.product.duplicate()
		recipe.product.display_name = "검수용 긴 목조 도구 이름 %d" % i
		recipe.category = "벌목 도구"
		for key: String in ["twig", "pebble", "wood", "spinach_seed", "lettuce_seed", "pea_seed", "watering_can", "hoe"]:
			recipe.materials[key] = 2
		stock.progression.recipes[recipe.id] = recipe
		stock.progression.learned[recipe.id] = true
	var bench = game.get_node("HUD/Workbench")
	bench.show()
	bench._refresh()
	var tabs = bench.get_node("%Tabs")
	var logging_tab: Button
	for tab: Button in tabs.get_children():
		check(tab.icon != null and tab.theme_type_variation == &"CraftTab", "분류 탭마다 아이콘과 목재 버튼 적용")
		if tab.text == "도구":
			logging_tab = tab
	check(tabs.get_child(0).text == "전체" and tabs.get_child(0).button_pressed and bench.slots.recipe_hoe.visible and bench.slots.recipe_axe.visible, "전체 탭에 농기구와 벌목 도구 함께 표시")
	logging_tab.grab_focus()
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_ENTER
		event.keycode = KEY_ENTER
		event.pressed = pressed
		root.push_input(event, true)
	check(logging_tab.button_pressed and tabs.category == "도구", "키보드로 책갈피 전환")
	tabs.set_subgroup("벌목 도구")
	bench._select("test_recipe_35")
	await process_frame
	await process_frame
	var slot: Button = bench.slots.test_recipe_35
	var list: ScrollContainer = bench.get_node("%ListScroll")
	list.ensure_control_visible(slot)
	await process_frame
	check(bench.get_node("%Offers").columns == 4 and list.scroll_vertical > 0, "제작법 36개를 네 열 목록에서 세로로 스크롤")
	check(list.get_global_rect().encloses(slot.get_global_rect()) and not list.get_v_scroll_bar().get_global_rect().intersects(slot.get_global_rect()), "마지막 슬롯과 스크롤바 사이 여백")
	check(not bench.slots.recipe_hoe.visible and bench.slots.recipe_axe.visible, "제작법 분류별 표시")
	check(bench.get_node("%Materials").get_child_count() == 8 and bench.get_node("%MaterialScroll").get_v_scroll_bar().visible, "8종 재료 목록은 독립 스크롤")
	check(bench.get_node("%Detail").get_global_rect().encloses(bench.get_node("%Title").get_global_rect()) and bench.get_node("%Make").is_visible_in_tree(), "긴 완성품 이름과 하단 제작 버튼 영역 분리")
	check(not bench.quantity.visible, "최대 1개 보유 도구의 수량 조작 숨김")
	tabs.select("설치물")
	await process_frame
	check(bench.slots.recipe_chopping_block.visible and bench.slots.recipe_wooden_chest.visible, "설치물 탭에 가공 시설 포함")
	var groups := preload("res://config/item_categories.gd")
	var expected := 0
	for recipe: Resource in stock.progression.recipes.values():
		if recipe.available and groups.group(recipe.product) == "설치물":
			expected += 1
			check(bench.slots.has(recipe.id) and bench.slots[recipe.id].visible, "잠긴 제작법까지 설치물 목록에 표시 " + recipe.id)
	check(bench.get_node("%Offers").get_children().filter(func(node): return node.visible).size() == expected and list.scroll_vertical == 0, "전체 설치물 표시 후 처음으로 스크롤")
	tabs.set_subgroup("가구·보관")
	check(bench.get_node("%Offers").get_children().filter(func(node): return node.visible).size() == 12, "적은 품목은 빈칸을 채워 4열 3행으로 표시")
	game.free()
	await process_frame
	await create_timer(0.25).timeout
	print("제작 목록 확장 검증 %d개, 실패 %d개" % [checks, failed])
	quit(int(failed > 0))
