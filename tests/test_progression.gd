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
	check(inv.progression.learned.keys() == ["recipe_hoe","recipe_axe"], "기본 두 제작법")
	var bag_ui = game.get_node("HUD/Inventory")
	tap(KEY_I)
	click(bag_ui.get_node("%SkillsTab"))
	var summary = bag_ui.get_node("%Skills")
	check(summary.expanded.is_empty() and not summary.details.farming.is_visible_in_tree(), "숙련도 기본 화면은 모두 접힌 요약")
	await capture("start")
	await process_frame
	await process_frame
	click(summary.rows.farming)
	check(summary.details.farming.is_visible_in_tree() and not summary.details.logging.visible, "선택한 농사만 펼치기")
	var farming_icons: Array = summary.details.farming.find_children("*", "TextureRect", true, false)
	check(farming_icons.any(func(icon): return icon.modulate == summary.LOCKED_TINT) and farming_icons.any(func(icon): return icon.modulate == Color.WHITE), "잠김과 해금 아이콘 명도 구분")
	await capture("unlocks")
	await process_frame
	await process_frame
	click(summary.rows.logging)
	check(not summary.details.farming.visible and summary.details.logging.visible, "다른 숙련도를 열면 이전 항목 접기")
	await process_frame
	await process_frame
	click(summary.rows.logging)
	check(summary.expanded.is_empty(), "같은 항목을 다시 누르면 접기")
	await process_frame
	await process_frame
	click(summary.rows.foraging)
	check(summary.details.foraging.get_child(0).text == "해금 품목 없음", "채집에 미구현 보상 미표시")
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
	check(ui.get_node("%SkillsScroll").is_visible_in_tree() and ui.get_node("%Skills").get_child_count() >= 6, "가방 안의 숙련도 탭")
	check(ui.get_node("%Skills").expanded.is_empty() and ui.get_node("%Skills").rows.farming.get_node("XP").text == "MAX", "다시 열면 접힘·최대 레벨 요약")
	await capture("skills")
	tap(KEY_ESCAPE)
	check(not player.interaction_blocked,"가방 닫고 입력 복구")
	game.free()
	print("숙련도·레시피·제작 검증 %d개, 실패 %d개" % [checks,failed])
	quit(1 if failed else 0)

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
		check(cost == (11 if r.initial else 160) and cost < r.product.buy_price, r.id+" 경제성")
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
	var other := Inventory.new(INITIAL)
	other.progression.restore(progress.snapshot())
	check(other.progression.snapshot() == progress.snapshot(), "숙련도·습득 상태 복원")

func check_shop() -> void:
	player.position = grid.shop_door
	tap(KEY_SPACE)
	await create_timer(0.8).timeout
	click(shop.get_node("%BuyMenu"))
	click(shop.get_node("%Tabs").get_child(3))
	check(shop.slots.size() == 4 and not shop.get_node("%Submit").visible,"기본 제작법 습득 표시")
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
	check(bench.get_node("%Grid").get_child_count() == 3 and not bench.job.start("recipe_mattock",1),"미습득 레시피 제외")
	check(bench.get_node("%Make").disabled and not bench.job.start("recipe_hoe",1),"재료 부족")
	inv.add_item("wood",7)
	inv.add_item("twig",1)
	inv.add_item("vine",3)
	inv.assign_slot(2,"wood")
	click(bench.get_node("%Grid").get_child(2))
	await capture("bench")
	click(bench.get_node("%Make"))
	check(not bench.job.start("recipe_axe",1) and not bench.job.recipe_id.is_empty(),"중복 제작 차단")
	bench.job.advance(0.5)
	tap(KEY_ESCAPE)
	bench.job.advance(10)
	check(inv.quantity("wood") == 7 and inv.quantity("felling_axe") == 0 and not player.interaction_blocked,"취소 후 재료 보존")
	tap(KEY_SPACE)
	click(bench.get_node("%Make"))
	bench.job.advance(4)
	bench.job.advance(4)
	check(inv.quantity("wood") == 2 and inv.quantity("twig") == 1 and inv.quantity("vine") == 1 and inv.quantity("felling_axe") == 1, "완료 시 한 번만 교환")
	check(game.get_node("HUD/Inventory").quick_slots[2].get_node("Count").text == "2" and inv.progression.learned.has("recipe_felling_axe"),"퀵슬롯 반영 및 레시피 유지")
	inv.assign_slot(3,"felling_axe")
	inv.add_item("wood",10)

	inv.add_item("vine",4)
	await process_frame
	click(bench.get_node("%More"))
	check(bench.batches == 2 and bench.get_node("%Count").text == "2개", "제작 수량 선택")
	click(bench.get_node("%Make"))
	bench.job.advance(6.1)
	check(inv.quantity("felling_axe") == 3 and game.get_node("HUD/Inventory").quick_slots[3].get_node("Count").text == "3", "이미 장착한 제작품 두 개를 같은 슬롯에 합산")
	check(bench.get_node("%Chime").playing and bench.get_node("%Acquired").visible,"제작 획득 피드백")
	check(inv.progression.totals.logging == 120 and inv.progression.totals.foraging == 105 and inv.progression.totals.farming == 900,"거래·제작 경험치 없음")
	tap(KEY_ESCAPE)

func check_capacity() -> void:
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
