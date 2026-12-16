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
	check(grid.place_workbench(site, site + Vector2i.DOWN, inv), "지급받은 제작대를 설치해 첫 목표 달성")
	check(inv.quantity("spinach_seed") == 6 and inv.progression.completed_count("farming") == 1, "시작 씨앗 여섯 개로 잔치 작물 재배 준비")
	var ui = game.get_node("HUD/Inventory")
	var badge: Control = ui.get_node("%SkillsButton/Unread")
	check(not badge.visible and not ui.get_node("%SkillTip").visible, "제작대 설치로 목표 하나만 달성하면 K 버튼의 승급 알림은 꺼져 있음")
	var saved_progress: Dictionary = inv.snapshot()
	check(inv.restore_snapshot(saved_progress) and not badge.visible, "승급 없이 완료한 미션을 복원해도 느낌표는 숨김")
	game.get_node("FirstGreeting").feast = game.get_node("FirstGreeting").Feast.ACTIVE
	ui._set_modal(ui.skills_panel)
	var skill_rows := ui.get_node("%Skills/%Rows") as VBoxContainer
	var rows := skill_rows.get_node("Level1/Content/Missions")
	check(rows.get_child_count() == 3 and not rows.has_node("farming_deliver_lettuce"), "숙련도는 세 기본 미션만 표시")
	check(rows.get_node("farming_harvest_spinach/Body/Goal").text.ends_with("0/3"), "수확 미션의 진행도")
	var fertilizer_goal := rows.get_node("farming_make_fertilizer/Body")
	check(not inv.progression.learned.has("recipe_fertilizer") and fertilizer_goal.get_node("Goal").text == "소똥 비료 만들기" and fertilizer_goal.get_node("../Mark/Lock").visible and fertilizer_goal.get_node("Hint").text == "이장님께 시금치 전달", "제작법 습득 전에는 잠금과 시금치 전달 안내 표시")
	check(ui.get_node("%Skills/%Status/Summary").text == "목표 1 / 3", "기본 미션 게이지")
	var goal_heading := ui.get_node("%Skills/Body/Right/Heading") as Label
	ui.get_node("%Skills/%Tabs/foraging").pressed.emit()
	check(goal_heading.is_visible_in_tree() and goal_heading.text == "성장 목표", "채집 탭으로 전환하면 성장 목표 제목 표시")
	var twig_goal := skill_rows.get_node("Level1/Content/Missions/foraging_find_twig/Body")
	check(twig_goal.get_node("Goal").is_visible_in_tree() and twig_goal.get_child_count() == 1, "채집 미션에도 목표만 표시")
	ui._set_modal(null)
	check(not ui.skills_panel.visible and not ui.has_node("%MissionChecklist"), "숙련도 창에서 채집을 선택하고 닫아도 필드에 목표 목록 없음")
	for i in 4:
		check(grow(cell, "spinach") == "spinach" and inv.harvested_quantity("spinach") == i + 1, "실제 파종·급수·수확 후 전달 가능 수량 증가")
	check(grow(cell, "spinach", true) == "red_spinach" and inv.harvested_quantity("red_spinach") == 1, "다섯 번째 씨앗에서 붉은 시금치 수확")
	check(inv.progression.level("farming") == 1, "시금치를 다섯 포기 수확한 직후에는 농사 Lv.1")
	check(inv.deliver_harvest("spinach", 3, "headman") and inv.progression.level("farming") == 1 and not inv.purchase_lock_reason("bone_meal").is_empty(), "시금치 전달만 마친 시점에는 농사 Lv.1")
	check(inv.harvested_quantity("spinach") == 1 and inv.harvested_quantity("red_spinach") == 1, "다섯 포기를 길러도 세 포기만 건네고 남은 두 포기는 보존")
	var greeting = game.get_node("FirstGreeting")
	greeting.feast = greeting.Feast.DELIVERED
	greeting.lesson = greeting.Lesson.ASSIGNED
	inv.progression.learn_recipe(greeting.FERTILIZER_RECIPE)
	check(badge.visible and inv.progression.unread_goal_skill() == "farming", "제작법을 배우면 농사 미션 알림")
	check(inv.restore_snapshot(inv.snapshot()) and badge.visible, "제작법과 미확인 목표 복원")
	ui._set_modal(ui.skills_panel)
	var active_goal := skill_rows.get_node("Level1/Content/Missions/farming_make_fertilizer")
	check(not badge.visible and not active_goal.get_node("Mark/Lock").visible and not active_goal.has_node("Body/Hint") and active_goal.get_node("Body/Goal").text.ends_with("0/1"), "농사 탭을 열면 알림 해제 및 제작 목표 활성화")
	ui._set_modal(null)
	var bench = game.get_node("HUD/Workbench")
	bench.open()
	bench._category_chosen("자원 가공품")
	check(bench.slots.recipe_fertilizer.get_node("Slot/Mission").visible, "첫 제작 전 제작법 알림")
	bench.close()
	inv.credit_request_rewards(greeting.earned_request_rewards(inv))
	var balance: int = inv.money
	check(inv.purchase("weed") and inv.money == balance - 3, "시금치 다섯 포기에 잡초가 없어도 보상으로 잡초 구매")
	var vine: Variant = grid.forage.find_key(inv.catalog.vine)
	check(vine != null and grid.gather(vine, inv), "덩굴 채집")
	var job = game.get_node("HUD/Workbench").job
	check(job.start(greeting.FERTILIZER_RECIPE, 1), "농사 Lv.1에서 비료 제작 시작")
	job.advance(2)
	bench.open()
	check(not bench.slots.recipe_fertilizer.get_node("Slot/Mission").visible, "첫 제작 후 제작법 알림 해제")
	bench.close()
	check(inv.progression.level("farming") == 2 and inv.purchase_lock_reason("bone_meal").is_empty(), "비료를 만들면 상점 주문과 무관하게 농사 Lv.2")
	var order = greeting.shop_order
	order.season = "spring"
	order.accepted = true
	inv.add_item("young_radish", 3)
	check(inv.fulfill_shop_order(order) == 145 and inv.progression.level("farming") == 2, "주문은 보상을 지급하고 승급하지 않음")
	check(order.start_hoe_lesson(inv) and not order.can_deliver_hoe_crop(inv), "호미 의뢰 수락 후 전달할 작물이 필요")
	inv.add_item("hoe")
	check(grow(cell, "spinach", true, "hoe") == "red_spinach", "실제 호미 수확에서 희귀 시금치를 기록")
	check(order.deliver_hoe_crop(inv) and order.hoe_harvests == 1 and inv.progression.level("farming") == 2, "첫 호미 수확에서 희귀 작물 전달 가능")
	inv.add_item("lettuce", 1, "lettuce", "hoe")
	inv.add_item("lettuce", 1, "lettuce", "hoe")
	check(inv.progression.level("farming") == 3, "상추 2회와 호미 수확 3회로 농사 Lv.3")
	inv.add_item("scallion", 6, "scallion")
	check(inv.progression.level("farming") == 4 and greeting.kimjang == greeting.Kimjang.NOT_OFFERED, "쪽파 6단 수확만으로 농사 Lv.4")
	for item in ["twig", "vine", "twig", "pebble", "pebble"]:
		var target: Vector2i = grid.forage.find_key(inv.catalog[item])
		act(target, "", "gather")
	check(inv.craft("recipe_axe", 1) and inv.progression.level("foraging") == 2 and inv.bag_size() == 24, "채집한 재료로 기본 손도끼 제작")
	var tree: Vector2i = grid.tree_feet.keys().filter(func(c: Vector2i) -> bool: return grid.tree_at(c).size_class == 1)[0]
	inv.assign_slot(1, "axe")
	inv.select_slot(1)
	actor.position = grid.tree_feet[tree] + Vector2.LEFT * grid.tile_size * 0.75
	work.select_cell(tree)
	check(work.try_start() and work.active_action == "chop", "제작한 손도끼로 벌목 시작")
	work.advance(6)
	check(inv.progression.level("logging") == 1 and inv.quantity("wood") == 3, "벌목으로 목재 세 개 획득")
	check(inv.sell({"wood": 3}) and inv.quantity("wood") == 0, "첫 목재를 판매")
	inv.add_item("wood", 2)
	check(inv.progression.level("logging") == 2 and inv.quantity("wood") == 2, "목재 누적 획득 5개로 벌목 Lv.2")
	check(notices == ["farming", "farming", "farming", "foraging", "logging"], "분야별 승급 알림 횟수")
	var save: Dictionary = inv.snapshot()
	var money: int = inv.money
	check(inv.restore_snapshot(save) and inv.restore_snapshot(save) and inv.snapshot() == save and inv.money == money and notices.size() == 5, "완료 상태 반복 복원 시 보상과 알림 보존")
	check_fence_growth()
	check(notices == ["farming", "farming", "farming", "foraging", "logging", "installation"], "울타리 규모 8칸에 설치만 한 번 승급")
	check_rules()
	check_crop_deliveries()
	check_mission_separation()
	await create_timer(0.3).timeout
	game.free()
	await process_frame
	print("성장 미션 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func check_fence_growth() -> void:
	var mission: Dictionary = inv.progression.active_missions("installation")[0]
	inv.add_item("wood", 4)
	inv.add_item("twig", 8)
	check(inv.craft("recipe_wooden_fence", 4) and inv.quantity(grid.FENCE_ITEM) == 8, "설치 Lv.1에서 울타리 제작")
	check(inv.progression.progress_for(mission) == 0, "제작으로는 설치 목표가 오르지 않음")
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
		check(inv.progression.progress_for(mission) == i + 1, "재설치 중복 없이 최고 규모만 집계")
	check(inv.progression.level("installation") == 2, "설치 레벨 2 달성")
	var old: Dictionary = grid.snapshot()
	old.boundary.erase("peak_posts")
	check(grid.restore_snapshot(old, inv.catalog) and grid.boundary.peak_posts == 8, "옛 저장의 기둥 수를 최초 기록으로 복원")

func check_rules() -> void:
	var progress := Progress.new()
	progress.record_action("sell", "spinach")
	progress.record_action("craft", "axe", "", 1, progress.recipes.recipe_axe.materials)
	progress.record_action("chop", "", "felling_axe")
	check(progress.level("logging") == 1 and progress.progress_for(progress.active_missions("foraging")[2]) == 0, "다른 도끼와 출처 없는 재료 구분")
	progress.record_action("harvest", "spinach", "red_spinach")
	progress.record_action("sell", "spinach")
	check(progress.history.count("sell", "spinach", "harvested") == 0, "수확 전 판매와 등급이 다른 품목은 제외")
	progress.record_action("sell", "red_spinach")
	check(progress.history.count("sell", "red_spinach", "harvested") == 1, "직접 수확한 희귀 품목 판매")
	var skill: Resource = progress.skills.foraging.duplicate(true)
	progress.skills.foraging = skill
	skill.missions[3] = [{"id": "test_gather_five", "action": "gather", "goal": 5}]
	skill.level_cap = 3
	skill.missions.erase(4)
	skill.missions.erase(5)
	check(progress.goal_timeline("foraging").keys() == [1], "받기 전의 다음 레벨 목표는 기록에 표시하지 않음")
	preload("res://tests/mission_fixture.gd").foraging(progress)
	check(progress.level("foraging") == 2 and progress.progress_for(progress.active_missions("foraging")[0]) == 4, "테스트용 다음 단계에 이전 채집 4회 반영")
	var groups := progress.goal_timeline("foraging")
	check(groups.keys() == [1, 2] and groups[1].all(func(entry): return entry.complete) and groups[2][0].value == 4 and not groups[2][0].complete, "승급 이후 지난 목표와 현재 진행도를 레벨 순서로 조회")
	progress.record_action("gather", "twig")
	check(progress.level("foraging") == 3 and progress.active_missions("foraging").is_empty(), "상한에 도달하면 추가 미션 없음")
	check(progress.goal_timeline("foraging")[2][0].complete, "최대 레벨에서도 마지막 목표의 완료 표시 유지")
	progress.restore({"levels": {"foraging": 3}})
	check(progress.goal_timeline("foraging").is_empty(), "레벨만 남은 옛 저장에 완료 기록을 만들어 내지 않음")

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
		check(inventory.progression.progress_for(goal) == 0, "%s · 다른 작물이나 다른 수령인의 전달은 제외" % id)
		var before := inventory.snapshot()
		check(not inventory.deliver_harvest(id, 5, "headman") and inventory.snapshot() == before, "%s · 합계가 모자라면 전량 보존" % id)
		check(inventory.harvest_for_delivery(id, 3) == {id: 1, rare: 2} and inventory.deliver_harvest(id, 3, "headman"), "%s · 일반 하나와 희귀 둘을 함께 전달" % id)
		check(inventory.progression.progress_for(goal) == 3 and inventory.harvested_quantity(rare) == 1, "%s · 희귀 품목 ID를 지정하지 않은 목표에도 혼합 수량 반영" % id)
		check(inventory.deliver_harvest(id, 1, "headman") and inventory.progression.progress_for(goal) == 4, "%s · 남은 희귀 한 개로 목표 달성" % id)
		check(inventory.progression.history.count("deliver", rare, "headman") == 3, "%s · 실제 전달한 품질별 수량 보존" % id)
	var restored := preload("res://features/inventory/inventory.gd").new(settings)
	check(restored.restore_snapshot(inventory.snapshot()), "혼합 전달 기록 불러오기")
	for goal in goals:
		check(restored.progression.progress_for(goal) == 4, "%s · 저장된 품질별 기록을 작물별로 복원" % goal.id)
	var distinct := {"id": "test_deliver_kinds", "action": "deliver", "detail": "headman", "distinct": true, "goal": 100}
	check(not goals.is_empty() and restored.progression.progress_for(distinct) == goals.size(), "품질이 두 가지여도 전달한 작물 종류는 한 종")

func check_rooted_crops() -> void:
	var bag := preload("res://features/inventory/inventory.gd").new(preload("res://config/initial_inventory.tres"))
	var order := preload("res://features/greeting/shop_order.gd").new()
	var chest := preload("res://features/inventory/stack_store.gd").new(6, 50)
	bag.credit_request_rewards({order.RECEIPT: 145} as Dictionary[String, int])
	check(order.start_hoe_lesson(bag), "호미 의뢰 수락")
	bag.add_item("spinach", 1, "spinach", "hoe")
	order.record_harvest("hoe", "spinach", bag.progression.history)
	check(bag.sell({"spinach": 1}), "호미 수확물 판매")
	bag.add_item("spinach", 1, "spinach")
	check(not order.can_deliver_hoe_crop(bag), "판매한 뒤 맨손으로 다시 거둔 같은 품목은 호미 수확물이 아님")
	bag.add_item("red_spinach", 1, "spinach", "hoe")
	order.record_harvest("hoe", "red_spinach", bag.progression.history)
	check(bag.transfer(chest, true, bag.store.find("red_spinach"), 1), "호미 수확물을 상자에 보관")
	bag.add_item("red_spinach", 1, "spinach")
	check(not order.can_deliver_hoe_crop(bag), "상자에 둔 호미 수확물을 맨손 수확물로 대체하지 않음")
	check(bag.restore_snapshot(bag.snapshot()) and bag.transfer(chest, false, chest.find("red_spinach"), 1), "재접속 후 상자에서 호미 수확물 꺼내기")
	check(order.deliver_hoe_crop(bag) and bag.quantity("spinach") == 1 and bag.quantity("red_spinach") == 1, "일반이 맨손 수확이면 호미로 거둔 희귀만 전달")
	check(not order.deliver_hoe_crop(bag) and bag.progression.history.count("harvest_tool", "", "hoe") == 2, "호미 기록은 유지하고 의뢰 중복 납품 차단")

func check_mission_separation() -> void:
	check_rooted_crops()
	var progress := Progress.new()
	for skill in progress.skills.values():
		for group: Array in skill.missions.values():
			for mission: Dictionary in group:
				check(not mission.has("giver") and not mission.has("on_request") and not mission.has("reward_steps"), "기본 미션에 의뢰 데이터 없음")
	progress.restore({"completed": ["farming_deliver_lettuce", "shop_hoe_lesson", "shop_wood_order", "farming_deliver_scallion", "farming_visit_headman"]})
	for id in ["farming_harvest_spinach", "farming_harvest_with_hoe", "logging_collect_wood", "farming_harvest_scallion"]:
		check(progress.completed.has(id), "이전 의뢰 완료를 새 기본 미션으로 이관 · " + id)

	var bag := preload("res://features/inventory/inventory.gd").new(preload("res://config/initial_inventory.tres"))
	var order := preload("res://features/greeting/shop_order.gd").new()
	order.wood = order.Wood.WOODY
	bag.add_item("wood", 5)
	check(order.hand_wood_to_woody(bag) and bag.quantity("wood") == 0 and order.repair_payment_pending(bag), "우디에게 목재를 전달하고 수리 사례 수령 대기")
	check(not order.hand_wood_to_woody(bag) and bag.progression.level("logging") == 1, "우디에게 중복 납품할 수 없고 승급은 기본 미션으로만 가능")
