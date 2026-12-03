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
	check(inv.progression.learned.keys() == ["recipe_hoe","recipe_axe","recipe_wooden_chest"], "기본 도구와 나무 상자 제작법")
	var bag_ui = game.get_node("HUD/Inventory")
	tap(KEY_I)
	check(bag_ui.get_node("%InventoryTab").button_pressed and not bag_ui.get_node("%Skills").visible, "기본 인벤토리 책갈피")
	click(bag_ui.get_node("%SkillsTab"))
	var summary = bag_ui.get_node("%Skills")
	await process_frame
	await process_frame
	var headers: HBoxContainer = summary.get_node("Headers")
	var columns: HBoxContainer = summary.columns
	var scroll: ScrollContainer = bag_ui.get_node("%SkillsScroll")
	check(headers.get_child_count() == 3 and columns.get_child_count() == 3, "세 숙련도 트리를 함께 표시")
	var expected := {
		"farming": [["hoe", "fertilizer"], ["mattock", "bone_meal"]],
		"logging": [["axe"], ["felling_axe"]],
		"foraging": [["base_inventory", "wooden_chest"], ["bag_row"]]
	}
	for column in columns.get_children():
		var header := headers.get_node(NodePath(column.name)) as Control
		check(header.global_position.x == column.global_position.x and header.size.x == column.size.x, "고정 헤더와 트리 열 정렬")
		for i in column.ranks.size():
			check(column.ranks[i].global_position.y == columns.get_child(0).ranks[i].global_position.y, "세 열의 같은 레벨을 같은 높이에 표시")
			var row: Array = column.rewards[i]
			check(row.size() == expected[String(column.name)][i].size(), "레벨별 실제 해금 품목 수")
			for leaf: Control in row:
				check(String(leaf.name) in expected[String(column.name)][i], "완성품과 인벤토리 확장만 표시")
				check(leaf.get_node("Icon").size == Vector2(24, 24) and leaf.get_child_count() == 3 and leaf.has_node("Lock") and leaf.has_node("Caption"), "보상 노드는 동일 크기 아이콘·이름·잠금 표식으로 구성")
				check(scroll.get_global_rect().encloses(leaf.get_global_rect()), "기본 해상도에서 보상 전체 표시")
			if not row.is_empty():
				var midpoint: float = (row.front().get_rect().get_center().x + row.back().get_rect().get_center().x) / 2
				check(is_equal_approx(midpoint, column.size.x / 2), "보상 하나는 중앙, 둘은 좌우 대칭")
	var farm = columns.get_node("farming")
	var locked = farm.get_node("mattock")
	var mark: TextureRect = locked.get_node("Lock")
	var icon: TextureRect = locked.get_node("Icon")
	check(mark.visible and mark.material == null and mark.get_rect().intersection(icon.get_rect()).get_area() < icon.size.x * icon.size.y / 2, "밝은 자물쇠가 잠긴 아이콘의 절반 미만을 가림")
	check(icon.material.get_shader_parameter("brightness") <= 0.55 and icon.material.get_shader_parameter("saturation") <= 0.2, "잠긴 아이콘의 밝기와 채도 감소")
	check(locked.tooltip_text.contains("농사 Lv.2") and locked.tooltip_text.contains(inv.catalog.mattock.description), "실제 품목 설명과 해금 조건 툴팁")
	check(columns.get_node("foraging/bag_row/Caption").text == "인벤토리 +6칸", "인벤토리 확장 보상 이름과 칸 수")
	var active_style: StyleBoxTexture = farm.get_theme_stylebox("reached_outline", "MasteryTree")
	var current_style: StyleBoxTexture = farm.get_theme_stylebox("current_outline", "MasteryTree")
	var inactive_style: StyleBoxTexture = farm.get_theme_stylebox("inactive_outline", "MasteryTree")
	check(not current_style.draw_center and not inactive_style.draw_center and not active_style.draw_center and farm.ranks[0].get_theme_color("font_color") == farm.ranks[1].get_theme_color("font_color"), "모든 목재 명패의 내부와 글자색 통일")
	check(farm.ranks[0].get_theme_stylebox("normal") == current_style and farm.ranks[1].get_theme_stylebox("normal") == inactive_style, "현재 명패와 미달성 명패 구분")
	await capture("tree")
	var initial: Dictionary = inv.progression.snapshot()
	inv.progression.restore({"xp": {"farming": inv.progression.skills.farming.requirements[0]}})
	check(farm.ranks[0].get_theme_stylebox("normal") == active_style and farm.ranks[1].get_theme_stylebox("normal") == current_style and not farm.get_node("mattock/Lock").visible, "농사 Lv.2 달성 경로와 도구 해금")
	check(columns.get_node("logging/felling_axe/Lock").visible and columns.get_node("foraging/bag_row/Lock").visible, "다른 숙련도의 Lv.2 보상은 계속 잠김")
	await capture("tree_mixed")
	inv.progression.restore(initial)
	await check_tree_layout(bag_ui, scroll)
	var original_cap: int = inv.progression.RULES.level_cap
	inv.progression.RULES.level_cap = 5
	summary.refresh(inv)
	await process_frame
	await process_frame
	var header_pos := headers.global_position
	var tab_pos: Vector2 = bag_ui.get_node("%SkillsTab").global_position
	var original_y: float = farm.global_position.y
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.position = farm.get_node("hoe").get_global_rect().get_center()
	wheel.pressed = true
	root.push_input(wheel, true)
	await process_frame
	check(scroll.scroll_vertical > 0 and farm.global_position.y < original_y, "보상 위에서 휠로 아래 레벨 탐색")
	check(headers.global_position == header_pos and bag_ui.get_node("%SkillsTab").global_position == tab_pos, "스크롤 중 헤더와 책갈피 고정")
	scroll.scroll_vertical = 9999
	await process_frame
	var last_rank: Control = farm.get_node("Level5")
	check(farm.ranks.size() == 5 and scroll.get_global_rect().encloses(last_rank.get_global_rect()), "Lv.5 확장 시 마지막 레벨까지 스크롤")
	inv.progression.RULES.level_cap = original_cap
	summary.refresh(inv)
	tap(KEY_ESCAPE)
	check_farming()
	check_rules()
	await check_shop()
	await check_bench()
	await check_tools()
	check_capacity()
	var ui = game.get_node("HUD/Inventory")
	tap(KEY_I)
	click(ui.get_node("%SkillsTab"))
	var farming = ui.get_node("%Skills").columns.get_node("farming")
	await process_frame
	await process_frame
	check(scroll.is_visible_in_tree() and scroll.get_global_rect().encloses(farming.ranks[1].get_global_rect()) and farming.ranks[1].get_theme_stylebox("normal") == current_style and farming.ranks[0].get_theme_stylebox("normal") == active_style, "다시 열면 현재 레벨이 보이는 위치")
	check(farming.current_level == 2 and ui.get_node("%Skills/Headers/farming/XP").text == "MAX", "달성 레벨과 상한 표시")
	for column in columns.get_children():
		check(column.current_level == 2 and column.ranks[0].get_theme_stylebox("normal") == active_style and column.ranks[1].get_theme_stylebox("normal") == current_style, "전체 Lv.2에서 각 열의 현재 위치와 지난 명패")
		for row in column.rewards:
			for leaf: Control in row:
				check(not leaf.get_node("Lock").visible, "전체 Lv.2의 모든 품목 해금")
	await capture("skills")
	tap(KEY_ESCAPE)
	check(not player.interaction_blocked,"가방 닫고 입력 복구")
	game.free()
	# 씬 해제 후 Dummy 오디오 믹서가 진행 중인 효과음 참조를 정리한다.
	await create_timer(0.15).timeout
	print("숙련도·레시피·제작 검증 %d개, 실패 %d개" % [checks,failed])
	quit(1 if failed else 0)

func check_tree_layout(ui: Control, scroll: ScrollContainer) -> void:
	var tab: Button = ui.get_node("%SkillsTab")
	var close: Button = ui.get_node("%Close")
	var skills: Control = ui.get_node("%Skills")
	for resolution in [Vector2i(1280, 720), Vector2i(640, 360), Vector2i(480, 720), Vector2i(1408, 896), Vector2i(704, 448)]:
		root.size = resolution
		for frame in 4:
			await process_frame
		check(not scroll.get_v_scroll_bar().visible, "%s에서 기본 두 레벨을 스크롤 없이 표시" % resolution)
		var outer: Rect2 = ui.panel.get_global_rect().merge(tab.get_global_rect())
		var viewport := ui.get_global_rect()
		var physical := root.get_final_transform() * outer
		check(Rect2(Vector2.ZERO, resolution).encloses(physical) and physical.size.x <= resolution.x * 0.9 and physical.size.y <= resolution.y * 0.85 + 1, "%s 실제 창에서 책갈피와 프레임 잘림 없음" % resolution)
		check(viewport.encloses(outer) and outer.size.x <= viewport.size.x * 0.9 and outer.size.y <= viewport.size.y * 0.85 + 1, "%s 창 크기와 책갈피 여백" % resolution)
		check(ui.panel.get_global_rect().encloses(close.get_global_rect()) and not close.get_global_rect().intersects(skills.get_node("Headers").get_global_rect()) and not close.get_global_rect().intersects(tab.get_global_rect()), "%s 창 안의 닫기 버튼" % resolution)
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
	for row in [["",2],["lettuce_seed",4],["watering_can",6],["fertilizer",6]]:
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
	check(inv.progression.totals.farming == 12 and inv.progression.totals.logging == 0,"한 포기 12 XP")

func check_rules() -> void:
	var progress = inv.progression
	for r in progress.recipes.values():
		var materials := {"twig": 2, "vine": 1} if r.initial else {"wood": 5, "vine": 2}
		if r.id == "recipe_wooden_chest":
			materials = {"wood": 6, "vine": 2}
		check(r.materials == materials, r.id + " 등급별 재료와 수량")
		var fresh := Inventory.new(INITIAL)
		if not r.initial:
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
		if r.id == "recipe_wooden_chest":
			expected_cost = 70
		check(cost == expected_cost and cost < r.product.buy_price, r.id+" 경제성")
	inv.money = 1500
	check(not inv.purchase("mattock") and not inv.purchase("bone_meal") and not inv.purchase("recipe_felling_axe"),"숙련도 미달 구매 거절")
	check(not inv.purchase("bat_guano") and inv.catalog.has("bat_guano"), "박쥐똥 데이터만 유지")
	var count := [0]
	progress.level_up.connect(func(_s,_l): count[0] += 1)
	for i in 37: progress.complete_action("harvest")
	check(progress.level("farming") == 1 and progress.totals.farming == 234, "농사 경계 직전")
	progress.complete_action("harvest")
	check(progress.level("farming") == 2 and not progress.learned.has("recipe_mattock") and inv.quantity("mattock") == 0, "레벨업은 구매 자격만 해금")
	for i in 110: progress.complete_action("harvest")
	check(progress.level("farming") == 2 and progress.current_xp("farming") == 660 and count[0] == 1, "최대 레벨 이후 초과 XP와 알림")
	check(game.get_node("HUD/LevelNotice/Text").text.contains("뼛가루") and not game.get_node("HUD/LevelNotice/Text").text.contains("도끼"),"농사 해금 안내")
	check(inv.purchase("mattock") and not progress.learned.has("recipe_mattock"), "완성품과 제작법 독립")
	check(inv.purchase("bone_meal") and not inv.purchase("felling_axe"),"숙련도별 상품 제한")
	for i in 15: progress.complete_action("chop")
	for i in 35: progress.complete_action("gather:vine" if i%2 else "gather:twig")
	check(progress.totals.logging == 120 and progress.totals.foraging == 105 and count[0] == 3, "벌목·채집 경계 분리")
	check(not game.get_node("HUD/LevelNotice/Text").text.contains("상점"), "채집의 미구현 해금 안내 생략")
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
	click(shop.get_node("%Tabs").get_child(3))
	check(shop.slots.size() == 5 and not shop.get_node("%Submit").visible,"기본 제작법 습득 표시")
	await process_frame
	var xp: int = inv.progression.totals.logging
	inv.progression.totals.logging = 0
	inv.changed.emit()
	await process_frame
	var locked: Button = shop.slots.recipe_felling_axe
	locked.grab_focus()
	tap(KEY_ENTER)
	check(shop.selected == "recipe_felling_axe" and not locked.disabled and locked.get_node("Price/Coin").texture == preload("res://assets/ui/recipe_lock.png"), "키보드로 잠긴 레시피 상세 선택")
	check(shop.get_node("%DetailSubtitle").text.contains("Lv.2 필요") and shop.get_node("%Submit").disabled, "선택한 잠긴 레시피의 해금 조건")
	inv.progression.totals.logging = xp
	inv.changed.emit()
	await process_frame
	click(shop.slots.recipe_felling_axe)
	var recipe: Resource = inv.progression.recipes.recipe_felling_axe
	var ingredients = shop.get_node("%Ingredients")
	check(not shop.get_node("%Quantity").visible and ingredients.get_child_count() == recipe.materials.size(), "레시피별 재료 종류 수")
	for material: String in recipe.materials:
		var row: HBoxContainer = ingredients.get_node(material)
		check(row.get_child(0).texture == inv.catalog[material].icon and row.get_child(1).text == "×%d" % recipe.materials[material], "제작 재료 아이콘과 필요 수량")
	check(shop.slots.recipe_felling_axe.get_node("Price/Coin").texture == preload("res://assets/ui/shop_coin.png"), "해금한 레시피는 금화 표시")
	await capture("shop")
	var stock: int = inv.quantity("felling_axe")
	inv.money = 99
	inv.changed.emit()
	check(shop.get_node("%Submit").disabled and not inv.purchase("recipe_felling_axe"), "레시피 잔액 부족")
	inv.money = 100
	inv.changed.emit()
	await process_frame
	click(shop.get_node("%Submit"))
	check(inv.money == 0 and inv.quantity("felling_axe") == stock and inv.progression.learned.has("recipe_felling_axe"), "100원 결제·레시피만 습득")
	check(shop.get_node("%LearnedStatus").is_visible_in_tree() and shop.slots.recipe_felling_axe.get_node("LearnedCheck").visible and not shop.slots.recipe_felling_axe.get_node("Price").visible and not shop.get_node("%SeedPriceFact").visible and not shop.get_node("%Submit").visible and not inv.purchase("recipe_felling_axe"), "이미 습득한 레시피 중복 구매 차단")
	tap(KEY_ESCAPE)
	tap(KEY_ESCAPE)
	await create_timer(0.85).timeout

func check_bench() -> void:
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
	check(tool.texture == inv.catalog.hoe.icon and tool.size == Vector2(46, 46) and not known.has_node("Book"), "중앙에 완성 도구 표시")
	check(known.get_node("Slot/LearnedCheck").visible and not known.get_node("State").visible and learned_light > available_light, "습득 카드의 밝은 바탕과 작은 체크")
	check(available_chroma < tool.material.get_shader_parameter("saturation") and offered.get_node("RequestRecipe").is_visible_in_tree() and not bench.job.start("recipe_mattock",1), "해금된 미습득 제작법의 낮은 채도와 의뢰 가능 표시")
	var farming_xp: int = inv.progression.totals.farming
	inv.progression.totals.farming = 0
	inv.progression.changed.emit()
	offered.pressed.emit()
	check(offered.button_pressed and offered.get_node("Slot/Lock").visible and not offered.get_node("RequestRecipe").visible and offered.get_node("State").text == "농사 Lv.2" and bench.get_node("%Make").disabled, "잠긴 카드 선택 중 자물쇠·필요 레벨과 제작 잠금")
	check(offered.get_node("Slot/Paper").self_modulate.get_luminance() < available_light and offered.get_node("Slot/Tool").material.get_shader_parameter("saturation") < available_chroma, "잠긴 카드는 구매 가능 상태보다 어둡고 낮은 채도")
	check(offered.get_node("Slot/Lock").size.y >= 16, "잠긴 카드의 확대된 자물쇠")
	for card in bench.slots.values():
		var socket: Control = card.get_node("Slot")
		check(socket.size == bench.get_node("%Result").size and socket.size.x == socket.size.y, "제작법과 완성품에 같은 정사각 슬롯 적용")
		check(card.get_node("Name").position.y >= socket.get_rect().end.y and card.get_node("State").position.y >= card.get_node("Name").position.y, "이름과 조건은 슬롯 아래에 정렬")
		check(card.get_node("Slot/Selection").visible == (card == offered), "선택한 제작법만 금빛 모서리")
	inv.progression.totals.farming = farming_xp
	inv.progression.changed.emit()
	known.pressed.emit()
	check(bench.get_node("%Make").disabled and not bench.job.start("recipe_hoe",1),"재료 부족")
	bench.slots.recipe_wooden_chest.pressed.emit()
	var wood_count: Label = bench.get_node("%Materials/wood/Count")
	check(wood_count.text == "0 / 6" and wood_count.get_theme_color("font_color") == Color("#973d26") and bench.get_node("%Materials/vine/Count").text == "0 / 2" and bench.get_node("%Status").text.is_empty(), "상자 재료는 보유 / 필요 수량으로 표시하고 부족 문구 생략")
	inv.add_item("wood",7)
	inv.add_item("twig",1)
	inv.add_item("vine",3)
	var upper = bench.slots.recipe_felling_axe
	var frame: NinePatchRect = upper.get_node("Slot/Frame")
	var background: Color = upper.get_node("Slot/Paper").self_modulate
	check(not frame.draw_center and frame.self_modulate == upper.READY_TINT and not upper.get_node("Slot/LearnedCheck").visible, "재료 획득 즉시 제작 가능한 미선택 카드의 프레임만 녹색")
	upper.pressed.emit()
	check(upper.get_node("Slot/Selection").visible and frame.self_modulate == upper.READY_TINT, "제작 가능 프레임과 금빛 모서리 동시 표시")
	bench.get_node("%More").pressed.emit()
	check(bench.get_node("%Materials/wood/Count").text == "7 / 10" and bench.get_node("%Materials/vine/Count").text == "3 / 4", "여러 개 제작 시 보유량과 총 필요량 표시")
	check(frame.texture == upper.WOOD_FRAME and upper.get_node("Slot/LearnedCheck").visible and upper.get_node("Slot/Selection").visible and bench.get_node("%Make").disabled, "선택 수량의 재료가 모자라면 갈색 프레임과 체크")
	bench.get_node("%Less").pressed.emit()
	check(frame.self_modulate == upper.READY_TINT and upper.get_node("Slot/Paper").self_modulate == background and not bench.get_node("%Make").disabled, "선택 수량 복구 시 배경을 유지하고 제작 가능 프레임 갱신")
	inv.assign_slot(2,"wood")
	await process_frame
	await process_frame
	click(bench.slots.recipe_mattock)
	check(bench.get_node("%Make").disabled and offered.get_node("RequestRecipe").visible and not offered.get_node("RequestRecipe").disabled, "구매 가능한 제작법 미리보기")
	click(bench.slots.recipe_felling_axe)
	await capture("bench")
	click(bench.get_node("%Make"))
	check(not bench.job.start("recipe_axe",1) and not bench.job.recipe_id.is_empty(),"중복 제작 차단")
	bench._process(0.5)
	var cancel: Button = bench.get_node("%CancelCraft")
	check(bench.get_node("%Status").text.is_empty(), "제작 중에는 별도 단축키 안내를 표시하지 않음")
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
	click(bench.get_node("%More"))
	check(bench.batches == 2 and bench.get_node("%Count").text == "2개", "제작 수량 선택")
	check(bench.get_node("%Time").text == "총 6초" and bench.get_node("%Materials/wood").find_child("Count", true, false).text == "12 / 10", "두 개 제작 시간과 보유/필요 목재")
	click(bench.get_node("%Make"))
	bench._process(3.0)
	check(is_equal_approx(bench.get_node("%Meter").value, 0.5), "두 개 제작 중 총 시간의 절반 표시")
	await capture("batch")
	bench.job.advance(3.1)
	check(inv.quantity("felling_axe") == 3 and game.get_node("HUD/Inventory").quick_slots[3].get_node("Count").text == "3", "이미 장착한 제작품 두 개를 같은 슬롯에 합산")
	check(bench.get_node("%Chime").playing and bench.get_node("%Acquired").visible,"제작 획득 피드백")
	check(inv.progression.totals.logging == 120 and inv.progression.totals.foraging == 105 and inv.progression.totals.farming == 900,"거래·제작 경험치 없음")
	tap(KEY_ESCAPE)

func check_capacity() -> void:
	var capped := Inventory.new(INITIAL)
	capped.add_item("axe")
	check(capped.craft_error("recipe_axe", 1) == capped.PRODUCT_LIMIT, "하나만 가질 수 있는 도구는 중복 제작 차단")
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
