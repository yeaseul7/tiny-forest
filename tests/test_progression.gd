extends SceneTree

const Inventory := preload("res://features/inventory/inventory.gd")
const INITIAL := preload("res://config/initial_inventory.tres")
const Fixture := preload("res://tests/work_fixture.gd")
var checks := 0
var failed := 0
var game
var inv
var player
var grid
var work
var bench
var shop

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		push_error(message)
		failed += 1

func tap(key: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		root.push_input(event,true)

func click(button: Button) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = button.get_global_rect().get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event,true)

func capture(id: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args():
		return
	await process_frame
	await process_frame
	RenderingServer.force_draw(false)
	check(root.get_texture().get_image().save_png("res://assets/previews/mastery_"+id+".png") == OK, "실행 화면 "+id)

func run() -> void:
	root.size = Vector2i(704,448)
	game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	grid = game.grid
	inv = game.inventory
	player = game.get_node("Farm/Player")
	work = player.get_node("Tilling")
	bench = game.get_node("HUD/Workbench")
	shop = game.get_node("HUD/SeedShop")
	check(inv.progression.learned.keys() == ["recipe_hoe","recipe_axe"], "시작 시 기본 도구 제작법만 습득")
	var bag_ui = game.get_node("HUD/Inventory")
	tap(KEY_I)
	check(bag_ui.panel.visible and not bag_ui.skills_panel.visible and not bag_ui.get_node("%SkillsButton").is_visible_in_tree(), "가방은 숙련도 진입점 없이 독립적으로 열림")
	tap(KEY_TAB)
	click(bag_ui.get_node("%SkillsButton"))
	var summary = bag_ui.get_node("%Skills")
	await process_frame
	await process_frame
	var headers: HBoxContainer = summary.get_node("Headers")
	var columns: HBoxContainer = summary.columns
	var scroll: ScrollContainer = bag_ui.get_node("%SkillsScroll")
	check(headers.get_child_count() == 3 and columns.get_child_count() == 3, "세 숙련도 트리를 함께 표시")
	var expected := {
		"farming": [["hoe", "fertilizer", "spinach_seed", "lettuce_seed", "scallion_seed", "seasonal_seeds_lv1"], ["mattock", "bone_meal", "seasonal_seeds_lv2"], ["bat_guano", "sprinkler"], ["seasonal_seeds_lv4"]],
		"logging": [["axe"], ["logging_power", "log_pile_reward"]],
		"foraging": [["base_inventory", "basic_gather"], ["wooden_chest", "twig_bundle", "bag_row_2"], ["seasonal_gather", "bag_row_3"]]
	}
	for column in columns.get_children():
		var header := headers.get_node(NodePath(column.name)) as Control
		check(header.global_position.x == column.global_position.x and header.size.x == column.size.x, "고정 헤더와 트리 열 정렬")
		for i in column.ranks.size():
			check(column.ranks[i].global_position.y == columns.get_node("farming").ranks[i].global_position.y, "세 열의 같은 레벨을 같은 높이에 표시")
			var row: Array = column.rewards[i]
			check(row.size() == expected[String(column.name)][i].size(), "레벨별 실제 해금 품목 수")
			for leaf: Control in row:
				check(String(leaf.name) in expected[String(column.name)][i], "완성품과 인벤토리 확장만 표시")
				check(leaf.get_node("Icon").size == Vector2(24, 24) and leaf.get_child_count() == 2 and leaf.has_node("Lock"), "보상 미리보기에는 아이콘과 잠금 표식만 표시")
				scroll.ensure_control_visible(leaf)
				await process_frame
				check(scroll.get_global_rect().encloses(leaf.get_global_rect()), "각 레벨 보상을 스크롤로 확인")
			for first in range(0, row.size(), column.ITEMS_PER_ROW):
				var last := mini(first + column.ITEMS_PER_ROW - 1, row.size() - 1)
				var midpoint: float = (row[first].get_rect().get_center().x + row[last].get_rect().get_center().x) / 2
				check(is_equal_approx(midpoint, column.size.x / 2), "각 보상 행을 중앙에 배치")
	scroll.scroll_vertical = 0
	await process_frame
	var farm = columns.get_node("farming")
	check(farm.get_node("seasonal_seeds_lv4").tooltip_text.begins_with("제철 씨앗\n"), "제철 씨앗 이름은 호버 시 표시")
	var strength_tip: String = columns.get_node("logging/logging_power").tooltip_text
	check(strength_tip.begins_with("팔힘 증가\n") and strength_tip.contains("손도끼") and strength_tip.contains("5초에서 4초") and strength_tip.contains("벌목 Lv.2"), "팔힘 툴팁에 적용 도구와 단축 시간, 해금 레벨 표시")
	var strength_icon: TextureRect = columns.get_node("logging/logging_power/Icon")
	var strength_lock: TextureRect = columns.get_node("logging/logging_power/Lock")
	check(strength_icon.texture == preload("res://assets/ui/skill_arm_strength.png"), "팔힘 보상에 굽힌 팔 아이콘 표시")
	var arm_bounds := Rect2(strength_icon.texture.get_image().get_used_rect())
	arm_bounds.position += strength_icon.position
	check(not arm_bounds.intersects(strength_lock.get_rect()), "잠금 표식이 팔 실루엣을 가리지 않음")
	for id in ["fertilizer", "bone_meal", "bat_guano"]:
		var item: Resource = inv.catalog[id]
		var tip: String = farm.get_node(NodePath(id)).tooltip_text
		check(tip.contains(item.reduction_text()) and tip.contains("%d%%" % item.rare_percent), "비료별 성장 단축과 희귀 확률")
	var unlock_names: PackedStringArray = inv.unlock_names("farming", 2)
	check(unlock_names.count("제철 씨앗") == 1 and not "완두콩 씨앗" in unlock_names, "레벨업 알림에서도 씨앗 보상을 한 번만 표시")
	var repeat_detail: String = farm.get_node("seasonal_seeds_lv4").tooltip_text
	var starter_detail: String = farm.get_node("seasonal_seeds_lv1").tooltip_text
	var second_detail: String = farm.get_node("seasonal_seeds_lv2").tooltip_text
	for crop in ["열무", "오이", "가을무", "봄동"]:
		check(starter_detail.contains(crop + " 1회") and not second_detail.contains(crop + " 1회"), "Lv.1 제철 씨앗 상세 · " + crop)
	for crop in ["딸기", "애호박", "고구마", "겨울당근"]:
		check(second_detail.contains(crop + " 1회") and not starter_detail.contains(crop + " 1회"), "Lv.2 제철 씨앗 상세 · " + crop)
	for pair in ["봄 · 완두콩 2회, 부추 3회", "여름 · 가지 2회, 방울토마토 3회", "가을 · 브로콜리 2회, 적근대 3회", "겨울 · 겨울대파 2회, 케일 3회"]:
		check(repeat_detail.contains(pair), "농사 보상 상세에서 포기당 수확 횟수 확인")
	var locked = farm.get_node("mattock")
	var mark: TextureRect = locked.get_node("Lock")
	var icon: TextureRect = locked.get_node("Icon")
	check(mark.visible and mark.material == null and mark.get_rect().intersection(icon.get_rect()).get_area() < icon.size.x * icon.size.y / 2, "밝은 자물쇠가 잠긴 아이콘의 절반 미만을 가림")
	check(icon.material.get_shader_parameter("brightness") <= 0.55 and icon.material.get_shader_parameter("saturation") <= 0.2, "잠긴 아이콘의 밝기와 채도 감소")
	check(locked.tooltip_text.contains("농사 Lv.2") and locked.tooltip_text.contains(inv.catalog.mattock.description), "실제 품목 설명과 해금 조건 툴팁")
	check(columns.get_node("foraging/bag_row_2").tooltip_text.begins_with("소지품 +6칸\n"), "인벤토리 확장 보상 이름과 칸 수")
	var active_style: StyleBoxTexture = farm.get_theme_stylebox("reached_outline", "MasteryTree")
	var current_style: StyleBoxTexture = farm.get_theme_stylebox("current_outline", "MasteryTree")
	var inactive_style: StyleBoxTexture = farm.get_theme_stylebox("inactive_outline", "MasteryTree")
	check(not current_style.draw_center and not inactive_style.draw_center and not active_style.draw_center and farm.ranks[0].get_theme_color("font_color") == farm.ranks[1].get_theme_color("font_color"), "모든 목재 명패의 내부와 글자색 통일")
	check(farm.ranks[0].get_theme_stylebox("normal") == current_style and farm.ranks[1].get_theme_stylebox("normal") == inactive_style, "현재 명패와 미달성 명패 구분")
	await capture("tree")
	var initial: Dictionary = inv.progression.snapshot()
	inv.progression.restore({"xp": {"farming": inv.progression.skills.farming.requirements[0]}})
	check(farm.ranks[0].get_theme_stylebox("normal") == active_style and farm.ranks[1].get_theme_stylebox("normal") == current_style and not farm.get_node("mattock/Lock").visible, "농사 Lv.2 달성 경로와 도구 해금")
	check(columns.get_node("logging/logging_power/Lock").visible and columns.get_node("foraging/bag_row_2/Lock").visible, "다른 숙련도의 Lv.2 보상은 계속 잠김")
	await capture("tree_mixed")
	inv.progression.restore(initial)
	await check_tree_layout(bag_ui, scroll)
	check(headers.get_node("foraging/XP").text == "0 / 36 XP", "채집 첫 목표 36 XP")
	var seasonal = columns.get_node("foraging/seasonal_gather")
	check(seasonal.get_node("Lock").visible and seasonal.tooltip_text.contains("채집 Lv.3"), "제철 채집 잠금과 필요 레벨")
	for name in ["봄 · 냉이", "여름 · 산딸기", "가을 · 도토리", "겨울 · 마른 억새 이삭"]:
		check(seasonal.tooltip_text.contains(name), "제철 보상 상세 " + name)
	# 모든 보상이 기본 창에 들어가는 구성에서도 스크롤 입력을 실제로 검증한다.
	root.size = Vector2i(640, 300)
	for frame in 4:
		await process_frame
	scroll.scroll_vertical = 0
	await process_frame
	await process_frame
	var header_pos := headers.global_position
	var title_pos: Vector2 = bag_ui.get_node("%SkillsTitle").global_position
	var original_y: float = farm.global_position.y
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.position = farm.get_node("hoe").get_global_rect().get_center()
	wheel.pressed = true
	root.push_input(wheel, true)
	await process_frame
	check(scroll.scroll_vertical > 0 and farm.global_position.y < original_y, "보상 위에서 휠로 아래 레벨 탐색 · %d, %s → %s" % [scroll.scroll_vertical, original_y, farm.global_position.y])
	check(headers.global_position == header_pos and bag_ui.get_node("%SkillsTitle").global_position == title_pos, "스크롤 중 헤더와 제목 고정")
	scroll.scroll_vertical = 9999
	await process_frame
	var gather_column = columns.get_node("foraging")
	check(farm.ranks.size() == 4 and columns.get_node("logging").ranks.size() == 2 and gather_column.ranks.size() == 3 and scroll.get_global_rect().encloses(farm.ranks[3].get_global_rect()), "농사 Lv.4까지 스크롤, 채집 Lv.3·벌목 Lv.2")
	root.size = Vector2i(704, 448)
	await process_frame
	tap(KEY_ESCAPE)
	check_farming()
	check_rules()
	var xp_before_trade: Dictionary = inv.progression.totals.duplicate()
	await check_shop()
	await check_bench()
	check(inv.progression.totals == xp_before_trade, "거래·제작 경험치 없음")
	await check_tools()
	check_capacity()
	var ui = game.get_node("HUD/Inventory")
	tap(KEY_K)
	var farming = ui.get_node("%Skills").columns.get_node("farming")
	await process_frame
	await process_frame
	check(scroll.is_visible_in_tree() and scroll.get_global_rect().encloses(farming.ranks[1].get_global_rect()) and farming.ranks[1].get_theme_stylebox("normal") == current_style and farming.ranks[0].get_theme_stylebox("normal") == active_style, "다시 열면 현재 레벨이 보이는 위치")
	check(farming.current_level == 2 and ui.get_node("%Skills/Headers/farming/XP").text == "%d / 360 XP" % inv.progression.current_xp("farming"), "농사 Lv.3까지의 경험치 표시")
	for column in columns.get_children():
		check(column.current_level == 2 and column.ranks[0].get_theme_stylebox("normal") == active_style and column.ranks[1].get_theme_stylebox("normal") == current_style, "전체 Lv.2에서 각 열의 현재 위치와 지난 명패")
		for i in column.rewards.size():
			for leaf: Control in column.rewards[i]:
				check(leaf.get_node("Lock").visible == (i >= 2), "Lv.2에서 도달한 보상만 해금")
	check(headers.get_node("foraging/XP").text == "69 / 72 XP", "채집 Lv.2 목표와 현재 XP")
	await capture("skills")
	inv.progression.complete_action("gather:twig")
	check(headers.get_node("foraging/XP").text == "MAX" and not columns.get_node("foraging/seasonal_gather/Lock").visible, "Lv.3 MAX와 제철 잠금 즉시 갱신")
	tap(KEY_ESCAPE)
	check(not player.interaction_blocked,"가방 닫고 입력 복구")
	game.free()
	# 씬 해제 후 Dummy 오디오 믹서가 진행 중인 효과음 참조를 정리한다.
	await create_timer(0.15).timeout
	print("숙련도·레시피·제작 검증 %d개, 실패 %d개" % [checks,failed])
	quit(1 if failed else 0)

func check_tree_layout(ui: Control, scroll: ScrollContainer) -> void:
	var title: Label = ui.get_node("%SkillsTitle")
	var close: Button = ui.get_node("%SkillsClose")
	var skills: Control = ui.get_node("%Skills")
	for resolution in [Vector2i(1280, 720), Vector2i(640, 360), Vector2i(480, 720), Vector2i(1408, 896), Vector2i(704, 448)]:
		root.size = resolution
		for frame in 4:
			await process_frame
		check(scroll.get_v_scroll_bar().visible == (skills.columns.get_combined_minimum_size().y > scroll.size.y), "%s에서 내용 높이에 맞춘 스크롤" % resolution)
		var outer: Rect2 = ui.skills_panel.get_global_rect()
		var viewport := ui.get_global_rect()
		var physical := root.get_final_transform() * outer
		check(Rect2(Vector2.ZERO, resolution).encloses(physical) and physical.size.x <= resolution.x * 0.9 and physical.size.y <= resolution.y * 0.85 + 1, "%s 실제 창에서 숙련도 프레임 잘림 없음" % resolution)
		check(viewport.encloses(outer) and outer.size.x <= viewport.size.x * 0.9 and outer.size.y <= viewport.size.y * 0.85 + 1, "%s 창 크기와 숙련도 창 여백" % resolution)
		check(ui.skills_panel.get_global_rect().encloses(close.get_global_rect()) and not close.get_global_rect().intersects(skills.get_node("Headers").get_global_rect()) and not close.get_global_rect().intersects(title.get_global_rect()), "%s 창 안의 닫기 버튼" % resolution)
		var header_top: Vector2 = skills.get_node("Headers").global_position
		var close_top := close.global_position
		scroll.scroll_vertical = 9999
		await process_frame
		for column in skills.columns.get_children():
			for leaf: Control in column.rewards[-1]:
				scroll.ensure_control_visible(leaf)
				await process_frame
				check(scroll.get_global_rect().encloses(leaf.get_global_rect()), "%s 마지막 보상 %s가 %s 안에 표시" % [resolution, leaf.get_global_rect(), scroll.get_global_rect()])
		check(close.global_position == close_top and skills.get_node("Headers").global_position == header_top and not scroll.get_h_scroll_bar().visible, "%s 고정 헤더·닫기와 세로 스크롤" % resolution)
		scroll.scroll_vertical = 0

func check_farming() -> void:
	var cell: Vector2i = grid.bed_rect.get_center()
	Fixture.stand_by(player,cell)
	check(work.try_start(),"맨손 경작 시작")
	work.advance(1)
	work.cancel()
	work.advance(99)
	check(inv.progression.totals.farming == 0,"취소에 경험치 없음")
	inv.add_item("fertilizer", 1)
	for row in [["",2],["spinach_seed",4],["watering_can",4],["fertilizer",4]]:
		var id: String = row[0]
		var slot := 0
		if id != "":
			inv.assign_slot(1,id)
			slot = 1
		inv.select_slot(slot)
		work.select_cell(cell)
		check(work.try_start(),id+" 작업 시작")
		work.advance(5)
		work.advance(5)
		check(inv.progression.totals.farming == row[1], id+" 완료 1회만 지급")
		check(not work.try_start(), id+" 반복 작업 방지")
	grid.advance_growth(65)
	inv.select_slot(0)
	work.select_cell(cell)
	check(work.try_start(),"수확 시작")
	work.advance(6)
	check(inv.progression.totals.farming == 14 and inv.progression.totals.logging == 0,"한 포기 14 XP")

func check_rules() -> void:
	var progress = inv.progression
	for r in progress.recipes.values():
		var materials := {"twig": 2, "vine": 1} if r.initial else {"wood": 5, "vine": 2}
		if r.id == "recipe_wooden_chest":
			materials = {"wood": 6, "vine": 2}
		elif r.id == "recipe_twig_bundle":
			materials = {"twig": 100}
		check(r.materials == materials, r.id + " 등급별 재료와 수량")
		var fresh := Inventory.new(INITIAL)
		if r.auto_learn:
			fresh.progression.restore({"xp": {"foraging": 36}})
		elif not r.initial:
			fresh.progression.restore({"recipes": [r.id]})
		for id: String in materials:
			fresh.add_item(id, materials[id])
		check(fresh.craft(r.id, 1) and fresh.quantity(r.product.id) == 1, r.id + " 지정한 두 재료만으로 제작")
		for id: String in materials:
			check(fresh.quantity(id) == 0, r.id + " 정확한 재료 차감")
		var cost: int = r.price
		for id: String in r.materials:
			cost += r.materials[id] * inv.catalog[id].sell_price
		var expected_cost := 11 if r.initial else 160
		if r.id == "recipe_mattock":
			expected_cost = 150
		if r.id == "recipe_wooden_chest":
			expected_cost = 70
		if r.id == "recipe_twig_bundle":
			check(cost == 300 and r.product.buy_price == 0, "가지 100개만 묶는 비매품")
		else:
			check(cost == expected_cost and cost < r.product.buy_price, r.id+" 경제성")
	inv.money = 1500
	check(not inv.purchase("mattock") and not inv.purchase("bone_meal") and not inv.purchase("recipe_felling_axe"),"숙련도 미달 구매 거절")
	check(not inv.purchase("bat_guano") and inv.money == 1500, "농사 Lv.1은 박쥐똥 구매 차단과 자금 보존")
	var pea_funds: int = inv.money
	check(not inv.purchase("pea_seed") and inv.money == pea_funds and inv.quantity("pea_seed") == 0, "농사 Lv.1 완두콩 구매 차단과 자금 보존")
	var count := [0]
	progress.level_up.connect(func(_s,_l): count[0] += 1)
	for i in 16: progress.complete_action("harvest")
	check(progress.level("farming") == 1 and progress.totals.farming == 174, "농사 경계 직전")
	progress.complete_action("harvest")
	check(progress.level("farming") == 2 and not progress.learned.has("recipe_mattock") and inv.quantity("mattock") == 0, "레벨업은 구매 자격만 해금")
	check(inv.purchase("strawberry_seed") and inv.money == pea_funds - 24 and not inv.can_purchase("pea_seed"), "농사 Lv.2부터 딸기만 해금, 완두콩은 Lv.4 대기")
	for i in 20: progress.complete_action("harvest")
	check(progress.level("farming") == 2 and progress.current_xp("farming") == 204 and count[0] == 1, "농사 Lv.2 진행과 알림")
	check(game.get_node("HUD/Inventory/%SkillsButton").tooltip_text.contains("뼛가루") and not game.get_node("HUD/Inventory/%SkillsButton").tooltip_text.contains("도끼"),"농사 해금 안내")
	check(inv.purchase("mattock") and not progress.learned.has("recipe_mattock"), "완성품과 제작법 독립")
	var funds: int = inv.money
	check(inv.purchase("bone_meal") and inv.money == funds - 9 and not inv.purchase("felling_axe"), "농사 Lv.2에서 뼛가루 실결제 9원, 벌목 해금은 독립")
	for i in 15: progress.complete_action("chop")
	var logging_notice: String = game.get_node("HUD/Inventory/%SkillsButton").tooltip_text
	check(logging_notice.contains("숙련도 보상 · 팔힘 증가") and not logging_notice.contains("4초"), "벌목 레벨업 알림에는 팔힘 증가를 숙련도 보상으로 표시")
	for i in 35: progress.complete_action("gather:vine" if i%2 else "gather:twig")
	check(progress.totals.logging == 120 and progress.totals.foraging == 105 and count[0] == 3, "벌목·채집 경계 분리")
	check(game.get_node("HUD/Inventory/%SkillsButton").tooltip_text.contains("제작법 습득 · 나무 상자 · 나뭇가지 더미"), "채집 Lv.2 자동 습득 안내")
	check(inv.bag_size() == 24, "채집 Lv.2에 6칸 추가")
	var other := Inventory.new(INITIAL)
	other.progression.restore(progress.snapshot())
	other.progression.restore(progress.snapshot())
	check(other.bag_size() == 24, "복원해도 행 보상 중복 없음")
	check(other.progression.snapshot() == progress.snapshot(), "숙련도·습득 상태 복원")

func check_shop() -> void:
	player.position = grid.shop_door
	tap(KEY_SPACE)
	await create_timer(0.8).timeout
	click(shop.get_node("%BuyMenu"))
	await process_frame
	click(shop.catalog_view.get_node("%Tabs").get_child(3))
	check(shop.slots.size() == 3 and not shop.slots.has("recipe_felling_axe") and not shop.controls.get_node("%Submit").visible,"기본 제작법 습득 표시")
	await process_frame
	var xp: int = inv.progression.totals.farming
	inv.progression.totals.farming = 0
	inv.changed.emit()
	await process_frame
	var locked: Button = shop.slots.recipe_mattock
	locked.grab_focus()
	tap(KEY_ENTER)
	check(shop.selected == "recipe_mattock" and not locked.disabled and locked.get_node("Locked/Mark").is_visible_in_tree() and locked.get_node("Locked/Mark").texture == preload("res://assets/ui/crafting_lock.png"), "키보드로 잠긴 레시피 상세 선택과 공통 황동 자물쇠 PNG")
	check(shop.controls.get_node("%Status").text == "농사 Lv.2 필요", "선택한 제작법의 거래 영역에 필요 숙련도 표시")
	check(shop.detail_view.get_node("%DetailSubtitle").text == "농사 제작법" and shop.controls.get_node("%Submit").disabled, "선택한 잠긴 레시피의 해금 조건")
	inv.progression.totals.farming = xp
	inv.changed.emit()
	await process_frame
	click(shop.slots.recipe_mattock)
	var recipe: Resource = inv.progression.recipes.recipe_mattock
	var ingredients = shop.detail_view.get_node("%Ingredients")
	check(not shop.controls.get_node("%Quantity").visible and ingredients.get_child_count() == recipe.materials.size(), "레시피별 재료 종류 수")
	for material: String in recipe.materials:
		var row: HBoxContainer = ingredients.get_node(material)
		check(row.get_child(0).texture == inv.catalog[material].icon and row.get_child(1).text == "×%d" % recipe.materials[material], "제작 재료 아이콘과 필요 수량")
	check(shop.slots.recipe_mattock.get_node("Price/Coin").texture == preload("res://assets/ui/shop_coin.png"), "해금한 레시피는 금화 표시")
	await capture("shop")
	var stock: int = inv.quantity("mattock")
	inv.money = 89
	inv.changed.emit()
	check(shop.controls.get_node("%Submit").disabled and not inv.purchase("recipe_mattock"), "레시피 잔액 부족")
	inv.money = 90
	inv.changed.emit()
	await process_frame
	click(shop.controls.get_node("%Submit"))
	check(inv.money == 0 and inv.quantity("mattock") == stock and inv.progression.learned.has("recipe_mattock"), "90원 결제·레시피만 습득")
	check(shop.controls.get_node("%LearnedStatus").is_visible_in_tree() and shop.slots.recipe_mattock.get_node("LearnedCheck").visible and not shop.slots.recipe_mattock.get_node("Price").visible and not shop.detail_view.get_node("%SeedPriceFact").visible and not shop.controls.get_node("%Submit").visible and not inv.purchase("recipe_mattock"), "이미 습득한 레시피 중복 구매 차단")
	tap(KEY_ESCAPE)
	tap(KEY_ESCAPE)
	await create_timer(0.85).timeout

func install_bench() -> void:
	check(not grid.bench_bounds.has_area() and inv.quantity(grid.BENCH_ITEM) == 1, "설치 전 목조 제작대 한 개 보유")
	inv.assign_slot(0, grid.BENCH_ITEM)
	inv.select_slot(0)
	player.position = grid.cell_center(grid.bed_rect.get_center())
	player.facing = Vector2i.UP
	tap(KEY_SPACE)
	check(not grid.bench_bounds.has_area() and inv.quantity(grid.BENCH_ITEM) == 1, "밭 안 설치 실패 시 제작대 보존")
	var site := Vector2i(5, 5)
	player.position = grid.cell_center(site + Vector2i.DOWN)
	game._process(0.0)
	check(not game.get_node("Farm/FarmView").visible, "농장 청크를 벗어난 자리에서 설치")
	var preview = game.get_node("Farm/Workbench")
	preview._process(0.0)
	var frames := [preview.texture]
	for i in 4:
		tap(KEY_R)
		preview._process(0.0)
		if i < 3:
			check(not frames.has(preview.texture), "R로 서로 다른 방향 원화 표시")
			frames.append(preview.texture)
	check(preview.texture == frames[0], "네 번 회전하면 처음 방향 복원")
	tap(KEY_R)
	tap(KEY_SPACE)
	check(grid.bench_facing == grid.BenchFacing.WEST and grid.bench_bounds.size == Vector2(32, 64), "설치 후에도 서쪽 방향과 세로 두 칸 유지")
	check(not preview._overlay.is_visible_in_tree() and preview.texture == frames[1], "확정 시 칸 가이드 해제와 방향 보존")
	check(grid.bench_bounds.has_point(grid.cell_center(site)) and inv.quantity(grid.BENCH_ITEM) == 0, "Space로 선택한 칸에 제작대 한 개 설치")
	check(game.get_node("Farm/Workbench").is_visible_in_tree() and not grid.can_move(site + Vector2i.DOWN, site), "농장 밖 제작대 그림과 충돌 유지")
	player.position = grid.cell_center(grid.bed_rect.get_center())
	game._process(0.0)
	player.position = grid.cell_center(site + Vector2i.DOWN)
	game._process(0.0)
	check(grid.at_workbench(player.position), "청크 왕복 후 같은 제작대 이용")

func check_bench() -> void:
	var legacy: Dictionary = inv.progression.snapshot()
	legacy.recipes.erase("recipe_mattock")
	legacy.recipes.append("recipe_felling_axe")
	inv.progression.restore(legacy)
	install_bench()
	player.position = Vector2(grid.bench_bounds.get_center().x,grid.bench_bounds.end.y+8)
	tap(KEY_SPACE)
	check(bench.visible and player.interaction_blocked and not work.try_start(), "제작대 앞 Space와 농사 잠금")
	tap(KEY_I)
	check(not player.inventory_open and bench.visible,"제작 중 가방 입력 차단")
	var known = bench.slots.recipe_hoe
	var offered = bench.slots.recipe_mattock
	var tool: TextureRect = known.get_node("Slot/Tool")
	var learned_light: float = known.get_node("Slot/Paper").self_modulate.get_luminance()
	var available_light: float = offered.get_node("Slot/Paper").self_modulate.get_luminance()
	var available_chroma: float = offered.get_node("Slot/Tool").material.get_shader_parameter("saturation")
	check(tool.texture == inv.catalog.hoe.icon and tool.size == Vector2(32, 32) and not known.has_node("Book"), "중앙에 완성 도구 표시")
	check(known.get_node("Slot/LearnedCheck").visible and not known.get_node("State").visible and learned_light > available_light, "습득 카드의 밝은 바탕과 작은 체크")
	offered.pressed.emit()
	check(available_chroma < tool.material.get_shader_parameter("saturation") and bench.get_node("%RequestRecipe").visible and not bench.get_node("%RequestRecipe").disabled and offered.get_node("State").text == "의뢰 가능" and not bench.job.start("recipe_mattock",1), "해금된 미습득 제작법의 의뢰 가능 상태와 상세 버튼")
	var farming_xp: int = inv.progression.totals.farming
	inv.progression.totals.farming = 0
	inv.progression.changed.emit()
	check(offered.button_pressed and offered.get_node("Slot/Lock").visible and not bench.get_node("%RequestRecipe").visible and offered.get_node("State").text == "농사 Lv.2" and bench.get_node("%Make").disabled, "잠긴 카드 선택 중 자물쇠·필요 레벨과 제작 잠금")
	bench._show_recipe_hint("recipe_mattock")
	check(bench.get_node("%Hint").text.contains("괭이 제작법") and bench.get_node("%Hint").text.contains("농사 Lv.2 필요"), "이름과 필요 숙련도를 상세 툴팁에 표시")
	bench._clear_hint()
	check(offered.get_node("Slot/Paper").self_modulate.get_luminance() < available_light and offered.get_node("Slot/Tool").material.get_shader_parameter("saturation") < available_chroma, "잠긴 카드는 구매 가능 상태보다 어둡고 낮은 채도")
	check(offered.get_node("Slot/Lock").size.y >= 16, "잠긴 카드의 확대된 자물쇠")
	for card in bench.slots.values():
		var socket: Control = card.get_node("Slot")
		check(socket.size == bench.get_node("%Result").size and socket.size.x == socket.size.y, "제작법과 완성품에 같은 정사각 슬롯 적용")
		check(card.custom_minimum_size == Vector2(60, 63) and card.get_node("Name").visible and not card.get_node("State").visible, "아이콘 중심 카드 크기와 이름 표시")
		check(card.get_node("Slot/Selection").visible == (card == offered), "선택한 제작법만 금빛 모서리")
	inv.progression.totals.farming = farming_xp
	inv.progression.changed.emit()
	known.pressed.emit()
	check(bench.get_node("%Make").disabled and not bench.job.start("recipe_hoe",1),"재료 부족")
	bench._category_chosen("보관 시설")
	await process_frame
	bench.slots.recipe_wooden_chest.pressed.emit()
	var wood_count: Label = bench.get_node("%Materials/wood/Count")
	check(wood_count.text == "0 / 6" and wood_count.get_theme_color("font_color") == Color("#973d26") and bench.get_node("%Materials/vine/Count").text == "0 / 2" and bench.get_node("%Status").text.is_empty() and not bench.get_node("%Status").visible, "부족한 재료는 붉은 수량으로 표시")
	await process_frame
	await process_frame
	var list_rect: Rect2 = bench.slots.recipe_wooden_chest.get_global_rect().grow(3)
	var recipe_list: ScrollContainer = bench.catalog.get_node("%ListScroll")
	var offers: GridContainer = bench.catalog.get_node("%Offers")
	check(recipe_list.get_global_rect().encloses(list_rect) and offers.columns == 4, "4열 제작 목록과 포커스 여백")
	check(recipe_list.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "가로 스크롤 없이 제작 목록 확장")
	check(bench.get_node("%Result").global_position.y < bench.get_node("%Materials").global_position.y, "완성품 아래 재료 목록")
	check(wood_count.get_parent().tooltip_text.contains("보유 0 / 필요 6"), "재료 수량과 아이콘 툴팁")
	check(bench.get_node("%Duration").global_position.y >= bench.quantity.global_position.y, "수량 다음에 총 제작 시간")

	inv.add_item("wood",7)
	check(bench.get_node("%Status").text.is_empty() and not bench.get_node("%Status").visible and bench.get_node("%Materials/vine/Count").get_theme_color("font_color") == Color("#973d26"), "수량 색상으로 부족 재료만 구분")
	inv.add_item("twig",1)
	inv.add_item("vine",3)
	await process_frame
	check(bench.get_node("%Status").text.is_empty() and not bench.get_node("%Status").visible and not bench.get_node("%Make").disabled, "재료 충족은 중복 문구 없이 제작 버튼 활성화로 표시")
	var upper = bench.slots.recipe_felling_axe
	var frame: NinePatchRect = upper.get_node("Slot/Frame")
	var background: Color = upper.get_node("Slot/Paper").self_modulate
	check(not frame.draw_center and frame.self_modulate == upper.READY_TINT and upper.get_node("Slot/LearnedCheck").visible, "습득 체크와 제작 가능 프레임을 함께 표시")
	bench._category_chosen("벌목 도구")
	await process_frame
	upper.pressed.emit()
	check(upper.get_node("Slot/Selection").visible and frame.self_modulate == upper.READY_TINT, "제작 가능 프레임과 금빛 모서리 동시 표시")
	check(not bench.quantity.visible and inv.max_craft_batches("recipe_felling_axe") == 1, "도구 제작 수량 조절을 숨기고 한 개로 고정")
	check(frame.self_modulate == upper.READY_TINT and upper.get_node("Slot/Paper").self_modulate == background, "현재 수량의 제작 가능 프레임")
	inv.assign_slot(2,"wood")
	await process_frame
	await process_frame
	bench._category_chosen("농기구")
	await process_frame
	click(bench.slots.recipe_mattock)
	check(bench.get_node("%Make").disabled and bench.get_node("%RequestRecipe").visible and not bench.get_node("%RequestRecipe").disabled, "구매 가능한 제작법 미리보기")
	click(bench.get_node("%RequestRecipe"))
	check(inv.progression.requested_recipe_id == "recipe_mattock" and bench.get_node("%CancelRequest").visible and not bench.get_node("%RequestRecipe").visible, "상세 영역에서 제작법 의뢰 후 의뢰 중단으로 전환")
	click(bench.get_node("%CancelRequest"))
	check(inv.progression.requested_recipe_id.is_empty() and bench.get_node("%RequestRecipe").visible, "의뢰를 취소하면 다시 의뢰 가능")
	bench._category_chosen("벌목 도구")
	await process_frame
	click(bench.slots.recipe_felling_axe)
	await capture("bench")
	click(bench.get_node("%Make"))
	check(not bench.job.start("recipe_axe",1) and not bench.job.recipe_id.is_empty(),"중복 제작 차단")
	bench._process(0.5)
	var cancel: Button = bench.get_node("%CancelCraft")
	check(bench.get_node("%Status").text == "제작 중", "제작 중에는 별도 단축키 안내를 표시하지 않음")
	check(cancel.is_visible_in_tree() and not bench.get_node("%Make").visible and bench.get_node("%Meter").value > 0, "진행 중에만 제작 취소 버튼과 진행률 표시")
	click(cancel)
	bench.job.advance(10)
	check(bench.visible and player.crafting_open and bench.job.recipe_id.is_empty() and not cancel.visible and not bench.get_node("%Meter").visible and bench.get_node("%Make").visible, "마우스로 취소하면 제작대에 머물고 다시 제작 가능")
	check(inv.quantity("wood") == 7 and inv.quantity("vine") == 3 and inv.quantity("felling_axe") == 0, "취소 후 시간이 지나도 재료와 결과 수량 보존")
	click(bench.get_node("%Make"))
	bench.job.advance(0.5)
	tap(KEY_ESCAPE)
	bench.job.advance(10)
	check(not bench.visible and inv.quantity("wood") == 7 and inv.quantity("felling_axe") == 0 and not player.interaction_blocked, "Esc로 제작 취소 및 창 닫기, 재료 보존")
	tap(KEY_SPACE)
	click(bench.get_node("%Make"))
	bench.job.advance(4)
	bench.job.advance(4)
	check(inv.quantity("wood") == 2 and inv.quantity("twig") == 1 and inv.quantity("vine") == 1 and inv.quantity("felling_axe") == 1, "완료 시 한 번만 교환")
	check(frame.texture == upper.WOOD_FRAME and upper.get_node("Slot/LearnedCheck").visible and upper.get_node("Slot/Selection").visible, "제작 완료로 재료 소진 시 선택을 유지하며 즉시 갈색으로 변경")
	check(game.get_node("HUD/Inventory").quick_slots[2].get_node("Count").text == "2" and inv.progression.learned.has("recipe_felling_axe"),"퀵슬롯 반영 및 레시피 유지")
	inv.assign_slot(3,"felling_axe")
	inv.add_item("wood",10)

	inv.add_item("vine",4)
	await process_frame
	click(bench.quantity.get_node("%Max"))
	check(bench.batches == 1 and not bench.quantity.visible and bench.get_node("%Title").text == inv.catalog.felling_axe.display_name, "재료가 충분해도 도구는 수량 선택 없이 한 개 제작")
	check(bench.get_node("%Time").text == "총 3초" and bench.get_node("%Materials/wood").find_child("Count", true, false).text == "12 / 5", "도구 한 개의 제작 시간과 필요 재료")
	click(bench.get_node("%Make"))
	bench._process(1.5)
	check(is_equal_approx(bench.get_node("%Meter").value, 0.5), "한 개 제작 중 총 시간의 절반 표시")
	await capture("batch")
	bench.job.advance(1.6)
	check(inv.quantity("felling_axe") == 2 and game.get_node("HUD/Inventory").quick_slots[3].get_node("Count").text == "" and inv.bag_index("felling_axe") >= 0, "제작한 도구 한 개는 장착한 도구와 별도 칸에 보관")
	check(bench.get_node("%Chime").playing and bench.get_node("%Acquired").visible,"제작 획득 피드백")
	tap(KEY_ESCAPE)

func check_capacity() -> void:
	var capped := Inventory.new(INITIAL)
	capped.add_item("axe")
	check(capped.add_item("twig", 4) and capped.add_item("vine", 2), "도구 중복 제작 재료 준비")
	check(capped.max_craft_batches("recipe_axe") == 1 and not capped.craft("recipe_axe", 2) and capped.craft("recipe_axe", 1) and capped.craft("recipe_axe", 1) and capped.quantity("axe") == 3, "기존 도구가 있어도 한 개씩 반복 제작 가능")
	var limited := Inventory.new(INITIAL)
	var recipe: Resource = limited.progression.recipes.recipe_hoe.duplicate()
	recipe.product = limited.catalog.wood
	recipe.output_count = 2
	recipe.batch_limit = 3
	limited.progression.recipes[recipe.id] = recipe
	limited.add_item("twig", 12)
	limited.add_item("vine", 6)
	check(limited.max_craft_batches(recipe.id) == 3 and not limited.craft_error(recipe.id, 4).is_empty(), "레시피별 묶음 한도와 복수 완성품")
	var changed_bag := Inventory.new(INITIAL)
	changed_bag.add_item("wood",2)
	changed_bag.add_item("twig",2)
	changed_bag.add_item("vine",1)
	var test_job := preload("res://features/crafting/craft_job.gd").new()
	test_job.inventory = changed_bag
	check(test_job.start("recipe_hoe",1), "제작 시작 시 재료 충족")
	changed_bag.sell({"vine":1})
	test_job.advance(2.1)
	check(changed_bag.quantity("wood") == 2 and changed_bag.quantity("twig") == 2 and changed_bag.quantity("hoe") == 0, "완료 직전 재료 변동 시 부분 차감 없음")
	var bag := Inventory.new(INITIAL)
	bag.progression.restore({"xp":{},"recipes":["recipe_felling_axe"]})
	for id in ["wood","twig","vine"]:
		bag.add_item(id,10)
	for id in bag.catalog:
		if bag.bag_index("") < 0: break
		if id != "felling_axe" and bag.quantity(id) == 0:
			bag.add_item(id)
	check(bag.max_craft_batches("recipe_felling_axe") == 0, "목재 한 칸을 비워도 도구 두 개를 담을 두 칸이 필요하다")
	check(not bag.craft("recipe_felling_axe",1) and bag.quantity("wood") == 10,"가방 포화 시 재료 보존")
	bag.assign_slot(0,"wood")
	check(bag.craft("recipe_felling_axe",1) and bag.progression.level("logging") == 1,"습득한 제작법은 숙련도 재검사 없이 제작")

func check_tools() -> void:
	for id in ["mattock", "felling_axe"]:
		inv.assign_slot(1,id)
		inv.select_slot(1)
		var cell: Vector2i
		var duration: float
		var skill: String
		if id == "mattock":
			cell = grid.bed_rect.position
			Fixture.stand_by(player,cell)
			duration = 1.3
			skill = "farming"
		else:
			cell = grid.tree_feet.keys()[0]
			player.position = grid.tree_feet[cell] + Vector2.LEFT * grid.tile_size * 0.8
			duration = 4.0
			skill = "logging"
		work.select_cell(cell)
		var xp: int = inv.progression.totals[skill]
		var wood: int = inv.quantity("wood")
		check(work.try_start(),id+" 장비 작업")
		work.advance(duration-0.02)
		check(work.is_working() and inv.progression.totals[skill] == xp, "완료 직전 경험치 보류")
		player.get_node("Visual").frame = 3
		player.refresh_visual()
		check(player.get_node("HeldItem").sprite_frames == inv.catalog[id].sprite_frames, "상위 도구 전용 작업 시트")
		if "--capture" in OS.get_cmdline_user_args():
			player.set_physics_process(false)
			await capture(id)
			player.set_physics_process(true)
		work.advance(0.03)
		var gained := 2 if skill == "farming" else 8
		check(not work.is_working() and inv.progression.totals[skill] == xp+gained,"작업 시간과 고정 XP")
		if skill == "logging":
			check(inv.quantity("wood") == wood+3 and grid.felled_cells.has(cell), "벌목용 도끼도 목재 세 개")
