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

func grow(cell: Vector2i, crop: String, rare := false) -> String:
	if grid.can_till(cell):
		act(cell, "", "till")
	act(cell, crop + "_seed", "plant")
	act(cell, "watering_can", "water")
	grid.rarity_rng.seed = 7 if rare else 35
	grid.advance_growth(300)
	var id: String = grid.harvest_id(cell)
	return id if act(cell, "", "harvest") else ""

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
	check(inv.quantity("spinach_seed") == 5 and inv.progression.completed_count("farming") == 1, "시작 씨앗 다섯 개로 잔치 작물 재배 준비")
	var ui = game.get_node("HUD/Inventory")
	var badge: Control = ui.get_node("%SkillsButton/Unread")
	check(not badge.visible and not ui.get_node("%SkillTip").visible, "제작대 설치로 목표 하나만 달성하면 K 버튼의 승급 알림은 꺼져 있음")
	var saved_progress: Dictionary = inv.snapshot()
	check(inv.restore_snapshot(saved_progress) and not badge.visible, "승급 없이 완료한 미션을 복원해도 느낌표는 숨김")
	game.get_node("FirstGreeting").feast = game.get_node("FirstGreeting").Feast.ACTIVE
	ui._set_modal(ui.skills_panel)
	var skill_rows := ui.get_node("%Skills/%Rows") as VBoxContainer
	check(skill_rows.get_node("Level1/Content/Missions/farming_place_workbench/Mark/Check").is_visible_in_tree() and not skill_rows.get_node("Level1/Content/Missions/farming_deliver_lettuce/Mark/Check").visible, "숙련도 창에 제작대와 잔치 의뢰 표시")
	check(skill_rows.get_node("Level1/Content/Missions/farming_deliver_lettuce/Body/Goal").text.ends_with("0/3"), "숙련도 창에 실제 전달한 시금치 수 표시")
	var goal_heading := ui.get_node("%Skills/Body/Right/Heading") as Label
	check(not goal_heading.visible and ui.get_node("%Skills/%Status/Summary").text == "의뢰 1 / 6" and not badge.visible and inv.progression.unread_missions.is_empty(), "농사 탭에서 별도 의뢰 제목 없이 진행 수와 제작대 설치 목표 표시")
	var delivery := skill_rows.get_node("Level1/Content/Missions/farming_deliver_lettuce/Body/Reward/Amount") as Label
	check(delivery.is_visible_in_tree() and delivery.text == "29원", "시금치 전달 보상을 한 줄로 표시")
	var current: Dictionary = inv.snapshot()
	var old_payment := current.duplicate(true)
	old_payment.paid_request_rewards["headman_workbench"] = 37
	old_payment.paid_request_rewards["feast_prepare_lettuce"] = 5
	check(inv.restore_snapshot(old_payment) and skill_rows.get_node("Level1/Content/Missions/farming_place_workbench/Body/Reward/Amount").text == "37원", "이전 저장에서 실제로 받은 보상 금액만 표시")
	var reward_path := "Level1/Content/Missions/farming_deliver_lettuce/Body/Reward/Amount"
	check(skill_rows.get_node(reward_path).text == "24원", "준비금이 있는 이전 저장에는 받을 차액만 표시")
	var payment: Dictionary[String, int] = {"feast_deliver_lettuce": 29}
	inv.credit_request_rewards(payment)
	check(skill_rows.get_node(reward_path).text == "29원", "정산되면 실제 받은 전체 금액만 한 줄로 표시")
	check(inv.restore_snapshot(current), "보상 표시 검사 후 현재 의뢰 복원")
	ui.get_node("%Skills/%Tabs/foraging").pressed.emit()
	check(goal_heading.is_visible_in_tree() and goal_heading.text == "성장 목표", "채집 탭으로 전환하면 성장 목표 제목 표시")
	var twig_goal := skill_rows.get_node("Level1/Content/Missions/foraging_find_twig/Body")
	check(twig_goal.get_node("Goal").is_visible_in_tree() and not twig_goal.get_node("Reward").visible, "보상이 없는 채집 미션에는 목표만 표시")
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
	inv.progression.complete_request(greeting.VISIT_MISSION)
	inv.credit_request_rewards(greeting.earned_request_rewards(inv))
	var balance: int = inv.money
	check(inv.purchase("weed") and inv.money == balance - 3, "시금치 다섯 포기에 잡초가 없어도 보상으로 잡초 구매")
	var vine: Variant = grid.forage.find_key(inv.catalog.vine)
	check(vine != null and grid.gather(vine, inv), "덩굴 채집")
	var job = game.get_node("HUD/Workbench").job
	check(job.start(greeting.FERTILIZER_RECIPE, 1), "농사 Lv.1에서 제작 의뢰 시작")
	job.advance(2)
	check(inv.progression.level("farming") == 1 and inv.progression.completed_count("farming") == 4, "이장님 의뢰 완료 후 상점 의뢰 대기")
	var order = greeting.shop_order
	order.season = "spring"
	order.accepted = true
	inv.add_item("young_radish", 3)
	check(inv.fulfill_shop_order(order) > 0 and inv.progression.completed_count("farming") == 5, "주문 납품으로 다섯 번째 의뢰 완료")
	check(order.start_hoe_lesson(inv), "호미 수확 의뢰 수락")
	inv.add_item("spinach", 3, "spinach")
	var spinach: int = inv.quantity("spinach")
	order.record_harvest("hoe", "spinach")
	order.record_harvest("hoe", "spinach")
	var goals: Array = inv.progression.goal_timeline("farming", greeting.growth_goal_states(inv), greeting.growth_goal_captions(inv))[1]
	check(goals[-1].label == "호미로 작물 수확하기 2/3" and not goals[-1].complete and inv.progression.level("farming") == 1, "두 번 수확하면 숙련도에도 2/3으로 표시")
	order.record_harvest("hoe", "spinach")
	check(inv.progression.level("farming") == 1 and not order.hoe_delivered, "세 번 거둬도 이장님께 전달하기 전에는 승급하지 않음")
	check(order.deliver_hoe_crop(inv) and inv.quantity("spinach") == spinach - 1, "호미로 거둔 시금치 하나를 이장님께 전달")
	check(inv.progression.level("farming") == 2 and inv.purchase_lock_reason("bone_meal").is_empty(), "호미 수확물을 전달하면 여섯 의뢰가 완료되어 승급")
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
	check(inv.progression.level("logging") == 1 and inv.quantity("wood") == 3, "상점 목재 의뢰 전에는 벌목 목표 두 개만으로 승급하지 않음")
	check(order.expect_wood_request() and not order.wood_active(inv), "이장님께 호미 수확물을 전달하면 상점 주인이 목재 의뢰를 준비")
	order.accept_wood_request()
	check(inv.fulfill_wood_request(order) == 0 and inv.quantity("wood") == 3, "목재가 모자라면 건네지 않음")
	inv.add_item("wood", 2)
	check(inv.fulfill_wood_request(order) == 75 and inv.quantity("wood") == 0, "목재 다섯 개를 건네고 75원 보상")
	check(inv.progression.level("logging") == 2 and notices == ["farming", "foraging", "logging"], "세 숙련도별 레벨업이 한 번씩 발생")
	var save: Dictionary = inv.snapshot()
	var money: int = inv.money
	check(inv.restore_snapshot(save) and inv.restore_snapshot(save) and inv.snapshot() == save and inv.money == money and notices.size() == 3, "완료 상태 반복 복원 시 보상과 알림 보존")
	check_fence_growth()
	check(notices == ["farming", "foraging", "logging", "installation"], "울타리 규모 8칸에 설치만 한 번 승급")
	check_rules()
	check_crop_deliveries()
	check_request_order()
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
	check(progress.goal_timeline("foraging", {}).keys() == [1], "받기 전의 다음 레벨 목표는 기록에 표시하지 않음")
	preload("res://tests/mission_fixture.gd").foraging(progress)
	check(progress.level("foraging") == 2 and progress.progress_for(progress.active_missions("foraging")[0]) == 4, "테스트용 다음 단계에 이전 채집 4회 반영")
	var groups := progress.goal_timeline("foraging", {})
	check(groups.keys() == [1, 2] and groups[1].all(func(entry): return entry.complete) and groups[2][0].value == 4 and not groups[2][0].complete, "승급 이후 지난 목표와 현재 진행도를 레벨 순서로 조회")
	progress.record_action("gather", "twig")
	check(progress.level("foraging") == 3 and progress.active_missions("foraging").is_empty(), "상한에 도달하면 추가 미션 없음")
	check(progress.goal_timeline("foraging", {})[2][0].complete, "최대 레벨에서도 마지막 목표의 완료 표시 유지")
	progress.restore({"levels": {"foraging": 3}})
	check(progress.goal_timeline("foraging", {}).is_empty(), "레벨만 남은 옛 저장에 완료 기록을 만들어 내지 않음")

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

func receive_rows(progress: RefCounted, level: int, requests := {}) -> Array:
	return progress.goal_timeline("farming", requests).get(level, []).filter(func(entry: Dictionary) -> bool: return entry.get("placeholder", false)).map(func(entry: Dictionary) -> String: return entry.id)

# 의뢰인별 정해진 순서에서 앞 의뢰를 이행했고 다음 의뢰를 아직 받지 않았을 때만 '의뢰 받기'를 안내한다.
func check_request_order() -> void:
	var Progression := preload("res://features/progression/progression.gd")
	var progress = Progression.new()
	check(receive_rows(progress, 1).is_empty(), "첫 의뢰 전에는 의뢰인 안내 없음")
	progress.completed["shop_first_order"] = true
	check(receive_rows(progress, 1).is_empty(), "상점 첫 주문 뒤 상점 주인에게 받을 농사 의뢰는 없음")
	progress.completed["farming_make_fertilizer"] = true
	check(receive_rows(progress, 1) == ["receive_request_headman"], "비료 의뢰 이행 후 이장님께 호미 수업 받기")
	check(receive_rows(progress, 1, {"shop_hoe_lesson": 0}).is_empty(), "다음 의뢰를 받으면 안내를 지움")
	progress.completed["farming_place_workbench"] = true
	check(receive_rows(progress, 1, {"shop_hoe_lesson": 0, "farming_deliver_lettuce": 2}).is_empty(), "앞 의뢰가 진행 중이면 안내하지 않음")
	check(receive_rows(progress, 1, {"shop_hoe_lesson": 0, "farming_deliver_lettuce": 3}) == ["receive_request_headman"], "받은 의뢰 상태로 이행을 판정")
	var later = Progression.new()
	later.levels["farming"] = 3
	check(receive_rows(later, 3).is_empty(), "비료 의뢰 전에는 김장 의뢰를 안내하지 않음")
	later.completed["farming_make_fertilizer"] = true
	later.completed["shop_hoe_lesson"] = true
	check(receive_rows(later, 3) == ["receive_request_headman"], "레벨이 달라도 같은 의뢰인의 앞 의뢰 이행 후 다음 의뢰 안내")
