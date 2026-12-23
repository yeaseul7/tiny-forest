extends SceneTree

const Fixture := preload("res://tests/work_fixture.gd")
const Progress := preload("res://features/progression/progression.gd")
var game: Node
var actor: Node
var work: Node
var inv: RefCounted
var grid: RefCounted
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	run.call_deferred()

func act(cell: Vector2i, item: String, action: String) -> bool:
	if item.is_empty():
		inv.select_slot(5)
	else:
		if inv.quick_index(item) < 0:
			inv.assign_slot(1, item)
		inv.select_slot(inv.quick_index(item))
	Fixture.stand_by(actor, cell)
	var started: bool = work.try_start() and work.active_action == action
	check(started, "%s 작업 시작 · %s" % [action, item])
	if started:
		work.advance(9)
	return started

func grow(cell: Vector2i, crop: String, rare := false, tool := "") -> String:
	if grid.can_till(cell):
		act(cell, "", "till")
	act(cell, crop + "_seed", "plant")
	act(cell, "watering_can", "water")
	grid.rarity_rng.seed = 7 if rare else 35
	grid.advance_growth(300)
	var id: String = grid.harvest_id(cell)
	return id if act(cell, tool, "harvest") else ""

func run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(704, 448)
	game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.get_node("SeasonMusic").stop()
	game.get_node("HUD/Workbench/Chime").stream = null
	game.get_node("GatherPickup").stream = null
	actor = game.get_node("Farm/Player")
	work = actor.get_node("Tilling")
	work.rare_harvested.disconnect(game.get_node("Farm/FarmView").show_rare_harvest)
	inv = game.inventory
	grid = game.grid
	grid.weed_draw = func(): return 100 # 첫 다섯 포기의 잡초 미발생을 재현한다.
	check(not game.has_node("HUD/Inventory/FieldHUD/FieldNotes"), "새 농장의 필드에 목표 목록 없음")
	game.grid.events.draw = func(): return 100
	inv.progression.level_up.disconnect(game._show_level)
	var notices: Array[String] = []
	inv.progression.level_up.connect(func(skill, _rank): notices.append(skill))
	var cell: Vector2i = grid.bed_rect.get_center()
	var site: Vector2i = grid.bed_rect.end + Vector2i.LEFT
	inv.select_slot(inv.quick_index("workbench"))
	check(grid.place_workbench(site, site + Vector2i.DOWN, inv), "지급받은 제작대 설치")
	check(inv.quantity("spinach_seed") == 6 and inv.progression.farming_xp == 0, "시작 씨앗 여섯 개로 첫 작물 재배 준비")
	var ui = game.get_node("HUD/Inventory")
	var badge: Control = ui.get_node("%SkillsButton/Unread")
	check(not badge.visible and not ui.get_node("%SkillTip").visible, "제작대 설치 후 K 버튼에 농사 승급 알림 없음")
	var saved_progress: Dictionary = inv.snapshot()
	check(inv.restore_snapshot(saved_progress) and not badge.visible, "제작대 설치 직후 저장을 복원해도 승급 알림 없음")
	ui._set_modal(ui.skills_panel)
	var skills = ui.get_node("%Skills")
	var gauge: ProgressBar = skills.get_node("%Status/Gauge")
	check(gauge.ratio == 0.0 and not gauge.show_percentage and skills.reward_level == 2, "농사는 빈 게이지와 다음 보상으로 시작")
	skills.get_node("%Tabs/foraging").pressed.emit()
	check(skills.get_node("%Heading").text == "Lv.2 해금 보상" and skills.has_node("%Rewards/bag_row_2"), "채집 탭에 가방 확장 보상 표시")
	check(not skills.has_node("%Goals") and not skills.has_node("%Status/Summary"), "숙련도에는 목표 목록과 경험치 수치를 표시하지 않음")
	ui._set_modal(null)
	check(not ui.skills_panel.visible and not ui.has_node("%MissionChecklist"), "숙련도 창에서 채집을 선택하고 닫아도 필드에 목표 목록 없음")
	for i in 4:
		check(grow(cell, "spinach") == "spinach" and inv.harvested_quantity("spinach") == i + 1, "실제 파종·급수·수확 후 전달 가능 수량 증가")
	check(grow(cell, "spinach", true) == "red_spinach" and inv.harvested_quantity("red_spinach") == 1, "다섯 번째 씨앗에서 붉은 시금치 수확")
	check(inv.progression.farming_xp == 36 and inv.progression.level("farming") == 1, "한 칸을 갈고 다섯 번 재배해 36 경험치")
	check(inv.harvested_quantity("spinach") == 4 and inv.harvested_quantity("red_spinach") == 1, "수확물 전량 보존")
	check(inv.sell({"spinach": 1}), "수확물 판매로 잡초 구매 자금 마련")
	var greeting = game.get_node("FirstGreeting")
	greeting.woody = greeting.Woody.INTRODUCED
	check(inv.progression.unread_levels.is_empty(), "기본 제작법과 농사 경험치 분리")
	check(inv.restore_snapshot(inv.snapshot()) and inv.progression.farming_xp == 36, "제작법과 농사 경험치 복원")
	var bench = game.get_node("HUD/Workbench")
	bench.open()
	bench.get_node("%Tabs").select("재배")
	check(not bench.slots.recipe_fertilizer.has_node("Slot/Mission"), "첫 비료 제작에 성장 미션 표시 없음")
	bench.close()
	inv.credit_request_rewards(greeting.earned_request_rewards(inv))
	var balance: int = inv.money
	check(inv.purchase("weed") and inv.money == balance - 3, "시금치 다섯 포기에 잡초가 없어도 판매 대금으로 잡초 구매")
	var vine: Variant = grid.forage.find_key(inv.catalog.vine)
	check(vine != null and grid.gather(vine, inv), "덩굴 채집")
	var job = game.get_node("HUD/Workbench").job
	check(job.start("recipe_fertilizer", 1), "기본 비료 제작 시작")
	job.advance(2)
	bench.open()
	check(not bench.slots.recipe_fertilizer.has_node("Slot/Mission"), "첫 제작 후에도 농사 목표 표시 없음")
	bench.close()
	check(inv.progression.level("farming") == 1 and not inv.purchase_lock_reason("bone_meal").is_empty(), "비료 제작 후에도 뼛가루는 잠김")
	var order = greeting.shop_order
	order.accepted = true
	check(inv.fulfill_shop_order(order) == 90 and inv.quantity("red_spinach") == 1 and inv.progression.farming_xp == 36, "일반 시금치 세 포기를 납품하고 희귀 품질과 경험치 보존")
	inv.add_item("hoe")
	check(grow(cell, "spinach", true, "hoe") == "red_spinach", "실제 호미 수확에서 희귀 시금치를 기록")
	inv.add_item("lettuce", 1, "lettuce", "hoe")
	inv.add_item("lettuce", 1, "lettuce", "hoe")
	check(inv.progression.farming_xp == 51, "수확 도구와 작물 종류에 관계없이 포기당 4 경험치")
	inv.add_item("scallion", 6, "scallion")
	check(inv.progression.farming_xp == 75 and greeting.kimjang == greeting.Kimjang.NOT_OFFERED, "쪽파 여섯 단 수확으로 24 경험치")
	inv.progression.record_action("harvest", "spinach", "spinach", 54)
	check(inv.progression.level("farming") == 2 and inv.purchase_lock_reason("bone_meal").is_empty() and inv.progression.unread_levels.keys() == ["farming"], "농사 291점에 뼛가루 해금 및 승급 알림")
	ui._set_modal(ui.skills_panel)
	check(not badge.visible and skills.selected_id == "farming" and skills.reward_level == 3 and is_equal_approx(gauge.ratio, 3.0 / 840.0), "농사 승급 후 다음 보상과 새 레벨 구간 게이지 표시")
	ui._set_modal(null)
	for item in ["twig", "vine", "twig", "pebble", "pebble", "vine", "pebble", "vine", "pebble"]:
		var target: Vector2i = grid.forage.find_key(inv.catalog[item])
		act(target, "", "gather")
	check(inv.progression.level("foraging") == 1 and inv.bag_size() == 18, "열 번 채집해도 기존 가방 유지")
	inv.progression.record_action("gather", "twig", "", 80)
	check(inv.progression.level("foraging") == 2 and inv.bag_size() == 24, "제작 전에 채집만으로 가방 확장")
	check(inv.craft("recipe_axe", 1) and inv.progression.xp.foraging == 90, "손도끼 제작으로 경험치 중복 없음")
	var tree: Vector2i = grid.tree_feet.keys().filter(func(c: Vector2i) -> bool: return grid.tree_at(c).size_class == 1)[0]
	inv.assign_slot(1, "axe")
	inv.select_slot(1)
	actor.position = grid.tree_feet[tree] + Vector2.LEFT * grid.tile_size * 0.75
	work.select_cell(tree)
	check(work.try_start() and work.active_action == "chop", "제작한 손도끼로 벌목 시작")
	work.advance(6)
	check(not inv.progression.levels.has("logging") and inv.quantity("wood") == 3, "벌목으로 목재 세 개 획득")
	check(inv.sell({"wood": 3}) and inv.quantity("wood") == 0, "첫 목재를 판매")
	inv.add_item("wood", 2)
	check(not inv.progression.levels.has("logging") and inv.quantity("wood") == 2, "목재 보유량은 벌목 경험치에 영향 없음")
	inv.progression.record_action("chop", "young_tree", "axe", 2)
	check(not inv.progression.learned.has("recipe_felling_axe"), "벌목 횟수로 제작법 습득 없음")
	check(notices == ["farming", "foraging"], "분야별 승급 알림 횟수")
	var save: Dictionary = inv.snapshot()
	var money: int = inv.money
	check(inv.restore_snapshot(save) and inv.restore_snapshot(save) and inv.snapshot() == save and inv.money == money and notices.size() == 2, "완료 상태 반복 복원 시 보상과 알림 보존")
	check_fence_growth()
	check(notices == ["farming", "foraging"], "제작대와 울타리 배치로 승급 없음")
	check_rules()
	check_crop_deliveries()
	check_mission_separation()
	await Fixture.finish_scene(game)
	print("행동 숙련도 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func check_fence_growth() -> void:
	var initial: Dictionary = inv.progression.xp.duplicate()
	check(not initial.has("installation"), "설치 경험치 없음")
	inv.add_item("wood", 4)
	inv.add_item("twig", 8)
	check(inv.craft("recipe_wooden_fence", 4) and inv.quantity(grid.FENCE_ITEM) == 8, "기본 울타리 제작")
	check(inv.progression.xp == initial, "제작으로는 설치 경험치가 오르지 않음")
	inv.assign_slot(4, grid.FENCE_ITEM)
	inv.select_slot(4)
	var sites: Array[Vector2i] = []
	for y in range(grid.home.position.y, grid.home.end.y):
		for x in range(grid.home.position.x, grid.home.end.x):
			var cell := Vector2i(x, y)
			if grid.fence_placement_error(cell + Vector2i.DOWN, cell).is_empty():
				sites.append(cell)
	var first := sites[0]
	check(grid.install_fence(first, first + Vector2i.DOWN, inv) and not grid.install_fence(first, first + Vector2i.DOWN, inv), "성공한 첫 기둥만 반영")
	inv.select_slot(5)
	check(grid.lift_post(first, first + Vector2i.DOWN, inv), "회수 후 최고 기록 유지")
	var farm_save: Dictionary = grid.snapshot()
	var bag_save: Dictionary = inv.snapshot()
	check(grid.restore_snapshot(farm_save, inv.catalog) and inv.restore_snapshot(bag_save), "철거한 상태로 저장 복원")
	inv.select_slot(4)
	for i in 8:
		var cell := sites[i]
		check(grid.install_fence(cell, cell + Vector2i.DOWN, inv), "울타리 설치 성공")
		check(inv.progression.xp == initial and grid.boundary.peak_posts == i + 1, "최고 규모만 집계하고 경험치 유지")
	check(not inv.progression.levels.has("installation"), "설치 레벨 없음")
	var old: Dictionary = grid.snapshot()
	old.boundary.erase("peak_posts")
	check(grid.restore_snapshot(old, inv.catalog) and grid.boundary.peak_posts == 8, "옛 저장의 기둥 수를 최초 기록으로 복원")

func check_rules() -> void:
	var progress := Progress.new()
	progress.record_action("sell", "spinach")
	progress.record_action("craft", "axe", "", 1, progress.recipes.recipe_axe.materials)
	progress.record_action("chop", "", "felling_axe")
	check(not progress.xp.has("logging") and progress.xp.foraging == 0, "다른 도끼와 출처 없는 재료 구분")
	progress.record_action("harvest", "spinach", "red_spinach")
	progress.record_action("sell", "spinach")
	check(progress.history.count("sell", "spinach", "harvested") == 0, "수확 전 판매와 등급이 다른 품목은 제외")
	progress.record_action("sell", "red_spinach")
	check(progress.history.count("sell", "red_spinach", "harvested") == 1, "직접 수확한 희귀 품목 판매")
	progress.record_action("shake")
	progress.record_action("acquire", "vine")
	check(progress.xp.foraging == 0, "흔들기와 가방 입고만으로는 채집 경험치 없음")
	progress.record_action("gather", "vine", "", 90)
	check(progress.level("foraging") == 2, "한 품목만 주워도 승급")
	progress.record_action("place", "wooden_chest")
	progress.record_action("recover", "wooden_chest")
	progress.restore(progress.snapshot())
	progress.record_action("place", "wooden_chest")
	check(progress.history.count("place", "wooden_chest", "reused") == 1, "회수한 상자를 저장 후 다시 놓아도 경험치 중복 없음")
	progress.record_action("place", "wooden_chest")
	check(progress.history.count("place", "wooden_chest") == 3 and not progress.xp.has("installation"), "새 상자 추가 설치만 집계")

func check_crop_deliveries() -> void:
	var settings := preload("res://config/initial_inventory.tres")
	var inventory := preload("res://features/inventory/inventory.gd").new(settings)
	var goals: Array[Dictionary] = []
	for seed_item in settings.items:
		var crop: Resource = seed_item.crop
		if crop == null or crop.rare_id.is_empty():
			continue
		var id := String(crop.id)
		var rare := String(crop.rare_id)
		var goal := {"id": "test_deliver_" + id, "action": "deliver", "items": [id], "detail": "headman", "goal": 4}
		goals.append(goal)
		inventory.add_item(id, 4, id)
		inventory.add_item(rare, 3, id)
		check(inventory.deliver_harvest(id, 3, "shop") and inventory.quantity(id) == 1 and inventory.quantity(rare) == 3, "%s · 일반 수확물부터 전달" % id)
		check(inventory.progression.delivered_crop_quantity(id, "headman") == 0, "%s · 다른 작물이나 다른 수령인의 전달은 제외" % id)
		var before := inventory.snapshot()
		check(not inventory.deliver_harvest(id, 5, "headman") and inventory.snapshot() == before, "%s · 합계가 모자라면 전량 보존" % id)
		check(inventory.harvest_for_delivery(id, 3) == {id: 1, rare: 2} and inventory.deliver_harvest(id, 3, "headman"), "%s · 일반 하나와 희귀 둘을 함께 전달" % id)
		check(inventory.progression.delivered_crop_quantity(id, "headman") == 3 and inventory.harvested_quantity(rare) == 1, "%s · 희귀 품목 ID를 지정하지 않은 목표에도 혼합 수량 반영" % id)
		check(inventory.deliver_harvest(id, 1, "headman") and inventory.progression.delivered_crop_quantity(id, "headman") == 4, "%s · 남은 희귀 한 개로 목표 달성" % id)
		check(inventory.progression.history.count("deliver", rare, "headman") == 3, "%s · 실제 전달한 품질별 수량 보존" % id)
	var restored := preload("res://features/inventory/inventory.gd").new(settings)
	check(restored.restore_snapshot(inventory.snapshot()), "혼합 전달 기록 불러오기")
	for goal in goals:
		check(restored.progression.delivered_crop_quantity(goal.items[0], "headman") == 4, "%s · 저장된 품질별 기록을 작물별로 복원" % goal.id)
	var distinct := {"id": "test_deliver_kinds", "action": "deliver", "detail": "headman", "distinct": true, "goal": 100}
	check(not goals.is_empty() and restored.progression.history.evaluate(distinct, settings.crops_by_produce()) == goals.size(), "품질이 두 가지여도 전달한 작물 종류는 한 종")

func check_mission_separation() -> void:
	var progress := Progress.new()
	progress.restore({"completed": ["farming_deliver_lettuce", "shop_hoe_lesson", "shop_wood_order", "farming_deliver_scallion", "farming_visit_headman"]})
	check(not progress.snapshot().has("completed") and not progress.xp.has("logging"), "옛 의뢰 완료 표식만으로 숙련도 지급 없음")

	var bag := preload("res://features/inventory/inventory.gd").new(preload("res://config/initial_inventory.tres"))
	bag.add_item("wood", 5)
	check(bag.quantity("wood") == 5 and not bag.progression.levels.has("logging"), "목재 보유만으로 승급하지 않음")
