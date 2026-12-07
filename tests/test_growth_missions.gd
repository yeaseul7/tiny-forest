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

func grow(cell: Vector2i, crop: String, feed: bool) -> void:
	if grid.can_till(cell):
		act(cell, "", "till")
	act(cell, crop + "_seed", "plant")
	if feed:
		act(cell, "fertilizer", "fertilize")
	act(cell, "watering_can", "water")
	grid.advance_growth(300)
	var id: String = grid.harvest_id(cell)
	if act(cell, "", "harvest"):
		check(inv.sell({id: 1}), "직접 수확한 작물 판매")

func run() -> void:
	game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.get_node("SeasonMusic").stop()
	actor = game.get_node("Farm/Player")
	work = actor.get_node("Tilling")
	work.rare_harvested.disconnect(game.get_node("Farm/FarmView").show_rare_harvest)
	inv = game.inventory
	grid = game.grid
	game.grid.events.draw = func(): return 100
	inv.progression.level_up.disconnect(game._show_level)
	var notices: Array[String] = []
	inv.progression.level_up.connect(func(skill, _rank): notices.append(skill))
	var cell: Vector2i = grid.bed_rect.get_center()
	for i in 3:
		grow(cell, "spinach", false)
	check(inv.progression.progress_for(inv.progression.active_missions("farming")[1]) == 1, "같은 품종은 수확 횟수와 무관하게 한 종류")
	var ui = game.get_node("HUD/Inventory")
	var badge: Control = ui.get_node("%SkillsButton/Unread")
	check(badge.visible and not ui.get_node("%SkillTip").visible, "미션만 완료하면 책에 빨간 알림")
	var saved_progress: Dictionary = inv.snapshot()
	check(inv.restore_snapshot(saved_progress) and badge.visible, "미확인 미션 알림 복원")
	ui._set_modal(ui.skills_panel)
	check(ui.get_node("%Skills/%Status/Summary").text == "목표 2 / 4" and not badge.visible and inv.progression.unread_missions.is_empty(), "숙련도 창을 열면 수확·판매 목표 확인 후 알림 해제")
	ui._set_modal(null)
	check(inv.purchase("fertilizer") and not inv.can_purchase("lettuce_seed") and inv.purchase("young_radish_seed"), "초기 시금치 판매 대금으로 비료·열무 구매와 상추 잠금")
	grow(cell, "young_radish", true)
	check(inv.progression.level("farming") == 2 and grid.season_id == "spring" and inv.purchase("lettuce_seed") and inv.can_purchase("bone_meal"), "다양한 재배와 판매 후 농사 보상")
	for item in ["twig", "vine", "twig"]:
		var target: Vector2i = grid.forage.find_key(inv.catalog[item])
		act(target, "", "gather")
	check(inv.craft("recipe_axe", 1) and inv.progression.level("foraging") == 2 and inv.bag_size() == 24, "채집한 재료로 기본 손도끼 제작")
	var tree: Vector2i = grid.tree_feet.keys()[0]
	inv.assign_slot(1, "axe")
	inv.select_slot(1)
	actor.position = grid.tree_feet[tree] + Vector2.LEFT * grid.tile_size * 0.75
	work.select_cell(tree)
	check(work.try_start() and work.active_action == "chop", "제작한 손도끼로 벌목 시작")
	work.advance(6)
	check(inv.progression.level("logging") == 2 and notices == ["farming", "foraging", "logging"], "세 숙련도별 레벨업이 한 번씩 발생")
	var save: Dictionary = inv.snapshot()
	var money: int = inv.money
	check(inv.restore_snapshot(save) and inv.restore_snapshot(save) and inv.snapshot() == save and inv.money == money and notices.size() == 3, "완료 상태 반복 복원 시 보상과 알림 보존")
	check_fence_growth()
	check(notices == ["farming", "foraging", "logging", "installation"], "울타리 규모 8칸에 설치만 한 번 승급")
	check_rules()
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
	progress.record_action("craft", "axe", "", 1, {"twig": 2, "vine": 1})
	progress.record_action("chop", "", "felling_axe")
	check(progress.level("logging") == 1 and progress.progress_for(progress.active_missions("foraging")[2]) == 0, "다른 도끼와 출처 없는 재료 구분")
	progress.record_action("harvest", "spinach", "red_spinach")
	progress.record_action("sell", "spinach")
	check(progress.progress_for(progress.active_missions("farming")[3]) == 0, "수확 전 판매와 등급이 다른 품목은 제외")
	progress.record_action("sell", "red_spinach")
	check(progress.progress_for(progress.active_missions("farming")[3]) == 1, "직접 수확한 희귀 품목 판매")
	progress.record_action("harvest", "spinach", "spinach")
	check(progress.progress_for(progress.active_missions("farming")[1]) == 1, "같은 품종의 일반·희귀 수확은 한 종류")
	# 이전 3종 목표에서 두 품종까지 마친 저장은 복원 시 새 목표를 충족한다.
	var legacy: Dictionary = progress.snapshot()
	legacy.history["harvest/young_radish/young_radish"] = 1
	legacy.history["fertilize/spinach/planted"] = 1
	var resumed := Progress.new()
	resumed.restore(legacy)
	check(resumed.level("farming") == 2 and resumed.completed.has("farming_crop_variety") and resumed.history.records == legacy.history, "목표 변경 후 이전 기록으로 승급")
	resumed.restore(resumed.snapshot())
	check(resumed.level("farming") == 2 and resumed.history.records == legacy.history, "재접속 후 기존 승급·행동 기록 보존")
	var skill: Resource = progress.skills.foraging.duplicate(true)
	progress.skills.foraging = skill
	skill.missions[3] = [{"id": "test_gather_three", "action": "gather", "goal": 4}]
	preload("res://tests/mission_fixture.gd").foraging(progress)
	check(progress.level("foraging") == 2 and progress.progress_for(progress.active_missions("foraging")[0]) == 3, "테스트용 다음 단계에 이전 채집 3회 반영")
	progress.record_action("gather", "twig")
	check(progress.level("foraging") == 3 and progress.active_missions("foraging").is_empty(), "상한에 도달하면 추가 미션 없음")
