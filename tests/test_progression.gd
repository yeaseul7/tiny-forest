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
	preload("res://config/farm_weeds.tres").set("chance_percent", 0) # 이 테스트는 잡초 없는 밭을 사용한다.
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
	grid.events.draw = func(): return 100
	inv = game.inventory
	player = game.get_node("Farm/Player")
	work = player.get_node("Tilling")
	bench = game.get_node("HUD/Workbench")
	shop = game.get_node("HUD/SeedShop")
	check(inv.progression.learned.keys() == ["recipe_hoe","recipe_axe","recipe_wooden_fence"] and not inv.progression.recipes.has("recipe_twig"), "기본 도구·울타리 제작법 습득 · 나뭇가지 가공은 장작 받침대로 이전")
	var bag_ui = game.get_node("HUD/Inventory")
	tap(KEY_I)
	check(bag_ui.panel.visible and not bag_ui.skills_panel.visible and not bag_ui.get_node("%SkillsButton").is_visible_in_tree(), "가방은 숙련도 진입점 없이 독립적으로 열림")
	tap(KEY_TAB)
	click(bag_ui.get_node("%SkillsButton"))
	var summary = bag_ui.get_node("%Skills")
	await settle()
	var tabs: HBoxContainer = summary.get_node("%Tabs")
	var tree: VBoxContainer = summary.get_node("%Tree")
	var scroll: ScrollContainer = summary.get_node("%TreeScroll")
	var status = summary.get_node("%Status")
	check(tabs.get_child_count() == inv.progression.skills.size() and tabs.get_child(3).name == &"installation", "등록 순서의 분야 탭과 설치 숙련도")
	for button: Button in tabs.get_children():
		check(button.theme_type_variation == &"CategoryTab", "분야 선택에 공통 목재 버튼 사용")
	var greeting = game.get_node("FirstGreeting")
	greeting.player_name = "나리"
	# 상점 주인이 방문을 마치고 가게에 돌아와 있는 농장에서 거래를 검증한다.
	greeting.shop_intro = greeting.ShopIntro.DONE
	var expected := {
		"farming": [["hoe", "fertilizer", "spinach_seed", "seasonal_seeds_lv1"], ["mattock", "bone_meal", "lettuce_seed", "seasonal_seeds_lv2"], ["bat_guano", "scallion_seed", "iron_hoe"], ["minari_seed", "seasonal_seeds_lv4", "pitchfork"], ["wheel_hoe"]],
		"logging": [["axe"], ["felling_axe", "chopping_block", "logging_power"]],
		"foraging": [["base_inventory", "basic_gather"], ["wooden_chest", "twig_bundle", "bag_row_2"], ["seasonal_gather", "bag_row_3"]],
		"installation": [["wooden_fence"], ["sprinkler"]]
	}
	for id: String in expected:
		click(tabs.get_node(NodePath(id)))
		await settle()
		var skill: Resource = inv.progression.skills[id]
		check(summary.selected_id == id and status.get_node("Icon").texture == skill.icon and status.get_node("Title").text.contains(skill.title), "같은 분야의 아이콘·이름·레벨")
		for tab: Button in tabs.get_children():
			check(tab.button_pressed == (tab.name == StringName(id)), "선택한 분야만 활성")
		var received_count: int = 1 if id == "farming" else visible_goals(inv.progression.active_missions(id))
		var expected_summary := "의뢰 0 / 6" if id == "farming" else "목표 0 / %d" % inv.progression.active_missions(id).size()
		check(summary.get_node("%Rows/Level1/Content/Missions").get_child_count() == received_count and status.get_node("Summary").text == expected_summary, "탭별 목표 목록과 진행도")
		check(tree.get_child_count() == 5, "Lv.1에서 Lv.5까지 순서대로 표시")
		for i in 5:
			var node := tree.get_child(i)
			var leaves := node.get_node("%Rewards")
			var ids: Array = expected[id][i] if i < expected[id].size() else []
			check(node.get_node("Rank").text == "Lv.%d" % (i + 1) and leaves.get_child_count() == ids.size(), "레벨마다 실제 해금만 표시")
			for leaf: Control in leaves.get_children():
				check(String(leaf.name) in ids and not leaf.get_node("Caption").text.is_empty(), "품목·기능을 중복 없이 표시")
				check(leaf.get_node("Icon").size == Vector2(24,24) and leaf.get_node("Lock").visible == (i > 0), "보상 크기와 현재 레벨별 잠금")
				check(leaf.tooltip_text.contains("%s Lv.%d" % [skill.title,i+1]), "잠금 상태에서도 조건을 확인")
				scroll.ensure_control_visible(leaf)
				await process_frame
				check(scroll.get_global_rect().encloses(leaf.get_global_rect()), "모든 보상까지 스크롤")
		match id:
			"farming": check_farming_tooltips(tree)
			"logging":
				var strength := tree.find_child("logging_power",true,false)
				check(strength.tooltip_text.contains("5초에서 4초") and strength.get_node("Icon").texture == preload("res://assets/ui/skill_arm_strength.png"), "팔힘 설명과 전용 아이콘")
			"foraging":
				var leaf := tree.find_child("seasonal_gather",true,false)
				for entry in ["봄 · 냉이","여름 · 산딸기","가을 · 도토리","겨울 · 마른 억새 이삭"]:
					check(leaf.tooltip_text.contains(entry),"제철 채집 상세 " + entry)
				check(tree.find_child("bag_row_2",true,false).tooltip_text.begins_with("소지품 +6칸"),"가방 확장 상세")
	click(tabs.get_node("farming"))
	await settle()
	await capture("tree")
	var initial: Dictionary = inv.progression.snapshot()
	check(not summary.get_node("%Rows/Level1/Content/Missions").has_node("farming_deliver_lettuce"), "잔치 의뢰를 받기 전에는 제작대만 표시")
	var rows: Node = summary.get_node("%Rows/Level1/Content/Missions")
	check(not rows.has_node("receive_request_headman") and not rows.has_node("receive_request_shopkeeper"), "진행 중인 의뢰가 있거나 첫 의뢰 전이면 '의뢰 받기'를 표시하지 않음")
	inv.progression.record_action("place", "workbench")
	await settle()
	rows = summary.get_node("%Rows/Level1/Content/Missions")
	check(rows.get_node("receive_request_headman/Body/Goal").text == "이장님께 의뢰 받기" and not rows.has_node("receive_request_shopkeeper"), "앞 의뢰를 이행하고 다음 의뢰를 받기 전에만 의뢰인별로 안내")
	greeting.feast = greeting.Feast.ACTIVE
	greeting.feast_changed.emit()
	check(status.get_node("Summary").text == "의뢰 1 / 6" and is_equal_approx(status.get_node("Gauge").ratio,1.0 / 6), "제작대 설치로 여섯 의뢰 중 하나 완료")
	check(summary.get_node("%Rows/Level1/Content/Missions/farming_place_workbench/Mark/Check").visible and summary.get_node("%Rows/Level1/Content/Missions/farming_deliver_lettuce/Body/Goal").text.ends_with("0/5"), "제작대 완료와 남은 시금치 전달 목표 표시")
	check(not summary.get_node("%Rows/Level1/Content/Missions").has_node("receive_request_headman"), "다음 의뢰를 받으면 '의뢰 받기' 안내를 지움")
	click(tabs.get_node("foraging"))
	preload("res://tests/mission_fixture.gd").foraging(inv.progression)
	check(status.get_node("Title").text == "채집  Lv.2" and tabs.get_node("foraging").text.ends_with("Lv.2"), "창을 연 상태에서 모든 목표 달성 즉시 현재 레벨과 탭 갱신")
	check(summary.get_node("%Rows/Level1/Content/Missions/foraging_find_twig/Mark/Check").is_visible_in_tree() and not tree.find_child("twig_bundle", true, false).get_node("Lock").visible, "승급 순간 이전 목표의 체크와 새 해금 동시 표시")
	inv.progression.restore(initial)
	click(tabs.get_node("farming"))
	await settle()
	await check_tree_layout(bag_ui)
	tap(KEY_ESCAPE)
	greeting.player_name = ""
	greeting.feast = greeting.Feast.NOT_OFFERED
	var harvest_id := check_farming()
	check_rules(harvest_id)
	# 벌목 Lv.2의 상점 목재 의뢰는 별도 검증하고 여기서는 받은 것으로 둔다.
	inv.progression.complete_request(greeting.ShopOrder.WOOD_MISSION, false)
	var levels_before_trade: Dictionary = inv.progression.levels.duplicate()
	await check_shop()
	await check_bench()
	check(inv.progression.levels == levels_before_trade, "일반 거래와 상위 제작으로 레벨 보존")
	await check_tools()
	check_capacity()
	var ui = game.get_node("HUD/Inventory")
	tap(KEY_K)
	await settle()
	var active_style := tree.get_theme_stylebox("reached_outline","MasteryTree")
	var current_style := tree.get_theme_stylebox("current_outline","MasteryTree")
	for tab: Button in tabs.get_children():
		click(tab)
		await settle()
		var level: int = inv.progression.level(String(tab.name))
		check(level == (1 if tab.name == &"installation" else 2), "기존 승급 결과 보존")
		check(tree.get_child(level-1).get_node("Rank").get_theme_stylebox("normal") == current_style, "현재 레벨의 강조 명패")
		if level > 1:
			check(tree.get_child(0).get_node("Rank").get_theme_stylebox("normal") == active_style, "지난 레벨의 완료 명패")
		for i in 5:
			for leaf: Control in tree.get_child(i).get_node("%Rewards").get_children():
				check(leaf.get_node("Lock").visible == (i >= level), "선택 분야의 레벨로 해금 표시")
	click(tabs.get_node("foraging"))
	check(not summary.get_node("%Empty").visible and not status.get_node("Gauge").visible, "다음 목표가 없어도 받은 목표 기록 유지")
	await capture("skills")
	inv.progression.restore({"levels": {"foraging": 3}})
	check(status.get_node("Summary").text == "MAX" and not tree.find_child("seasonal_gather",true,false).get_node("Lock").visible, "최고 레벨과 해금 슬롯 즉시 갱신")
	var extra: Resource = inv.progression.skills.logging.duplicate(true)
	extra.id = "fixture_crafting"
	extra.title = "제작"
	inv.progression.skills[extra.id] = extra
	inv.progression.levels[extra.id] = 1
	summary.refresh(inv)
	await settle()
	var extra_tab := tabs.get_node(NodePath(extra.id)) as Button
	summary.get_node("%TabScroll").ensure_control_visible(extra_tab)
	await settle()
	click(extra_tab)
	check(summary.selected_id == extra.id and status.get_node("Icon").texture == extra.icon and tree.get_child_count() == 5, "새 분야를 데이터로 등록하면 같은 탭·트리·현재 레벨 패널로 표시")
	check(summary.get_node("%Rows/Level1/Content/Missions").get_child_count() == visible_goals(extra.missions[2]), "새 분야의 목표 목록 바인딩")
	tap(KEY_ESCAPE)
	check(not player.interaction_blocked,"가방 닫고 입력 복구")
	game.free()
	# 씬 해제 후 Dummy 오디오 믹서가 진행 중인 효과음 참조를 정리한다.
	await create_timer(0.15).timeout
	print("숙련도·레시피·제작 검증 %d개, 실패 %d개" % [checks,failed])
	quit(1 if failed else 0)

func settle() -> void:
	for frame in 4:
		await process_frame

func check_farming_tooltips(tree: Control) -> void:
	var unlock_names: PackedStringArray = inv.unlock_names("farming",2)
	check(unlock_names.count("제철 씨앗") == 1 and not "완두콩 씨앗" in unlock_names, "씨앗을 레벨별 한 묶음으로 표시")
	for id in ["fertilizer","bone_meal","bat_guano"]:
		var item: Resource = inv.catalog[id]
		var tip: String = tree.find_child(id,true,false).tooltip_text
		check(tip.contains(item.reduction_text()) and tip.contains("%d%%" % item.rare_percent), "비료별 시간과 희귀 확률")
	var starter: String = tree.find_child("seasonal_seeds_lv1",true,false).tooltip_text
	var second: String = tree.find_child("seasonal_seeds_lv2",true,false).tooltip_text
	for crop in ["열무","오이","가을무","봄동"]:
		check(starter.contains(crop+" 1회") and not second.contains(crop+" 1회"), "Lv.1 계절 작물 " + crop)
	for crop in ["딸기","애호박","고구마","겨울당근"]:
		check(second.contains(crop+" 1회") and not starter.contains(crop+" 1회"), "Lv.2 계절 작물 " + crop)
	var detail: String = tree.find_child("seasonal_seeds_lv4",true,false).tooltip_text
	for entry in ["봄 · 완두콩 2회, 부추 3회","여름 · 가지 2회, 방울토마토 3회","가을 · 브로콜리 2회, 적근대 3회","겨울 · 겨울대파 2회, 케일 3회"]:
		check(detail.contains(entry),"계절별 반복 수확 상세 " + entry)
	var locked := tree.find_child("mattock",true,false)
	var brass := preload("res://assets/ui/crafting_lock.png")
	for lock: TextureRect in [tree.get_node("Level2/Rank/Lock"), locked.get_node("Lock")]:
		check(lock.texture == brass and lock.size == brass.get_size(), "잠긴 명패와 품목에 원본 크기의 황동 자물쇠 표시")
	check(locked.tooltip_text.contains(inv.catalog.mattock.description) and locked.get_node("Lock").visible, "잠긴 도구의 실제 상세 설명")
	check(locked.tooltip_text.contains("제작법 구매 · %d원" % inv.progression.product_recipes.mattock.price), "완성품 슬롯에서 해금되는 제작법 확인")
	check(locked.get_node("Icon").material.get_shader_parameter("brightness") <= 0.55, "잠긴 보상의 명도")

func check_tree_layout(ui: Control) -> void:
	var panel = ui.get_node("%Skills")
	var scroll: ScrollContainer = panel.get_node("%TreeScroll")
	var goals: ScrollContainer = panel.get_node("%Goals")
	var first = panel.get_node("%Tree/Level1")
	var ids: Array[String] = []
	for id: String in inv.catalog:
		if inv.catalog[id].icon != null:
			ids.append(id)
		if ids.size() == 24:
			break
	first.present(inv, inv.progression.skills.farming,1,1,ids,false,panel.get_node("%Tree")._unlocked_icon)
	var missions: Array = []
	for i in 20:
		var mission: Dictionary = inv.progression.active_missions("farming")[0].duplicate()
		mission.id = "fixture_%d" % i
		mission.complete = false
		mission.value = 0
		missions.append(mission)
	goals.present(inv, {1: missions}, game.get_node("FirstGreeting").request_reward_amounts())
	var original_locale := TranslationServer.get_locale()
	for resolution in [Vector2i(400,300),Vector2i(480,720),Vector2i(640,360),Vector2i(704,448),Vector2i(1280,720),Vector2i(1408,896)]:
		root.size = resolution
		await settle()
		var outer: Rect2 = root.get_final_transform() * ui.skills_panel.get_global_rect()
		check(Rect2(Vector2.ZERO,resolution).encloses(outer) and outer.size.x <= resolution.x*0.9 and outer.size.y <= resolution.y*0.85+1,"화면 안의 목재 프레임 %s" % resolution)
		check(not scroll.get_global_rect().intersects(goals.get_global_rect()) and not scroll.get_h_scroll_bar().visible, "트리와 목표 독립 영역")
		check(panel.get_node("%Rows").get_global_rect().end.x <= goals.get_v_scroll_bar().global_position.x - 2, "목표 문구와 스크롤 손잡이 사이 여백")
		check(not ui.get_node("%SkillsClose").get_global_rect().intersects(panel.get_node("%TabScroll").get_global_rect()), "고정 탭과 닫기 위치")
		var title: Label = panel.get_node("%Status/Title")
		var title_font := title.get_theme_font("font")
		check(title.text.ends_with("Lv.1") and title_font.get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, title.get_theme_font_size("font_size")).x <= title.size.x, "좁은 창에도 현재 레벨 숫자 표시")
		var previous := Rect2()
		for leaf: Control in first.get_node("%Rewards").get_children():
			var bounds := leaf.get_global_rect()
			check(not previous.intersects(bounds) and bounds.end.x <= scroll.get_global_rect().end.x, "늘어난 보상 줄바꿈")
			previous = bounds
		var header_pos: Vector2 = panel.get_node("%Tabs").global_position
		scroll.ensure_control_visible(panel.get_node("%Tree/Level5/Rank"))
		goals.ensure_control_visible(panel.get_node("%Rows/Level1/Content/Missions").get_child(-1))
		await settle()
		check(scroll.scroll_vertical > 0 and goals.scroll_vertical > 0 and panel.get_node("%Tabs").global_position == header_pos,"트리와 20개 목표를 독립적으로 스크롤")
		check(scroll.get_global_rect().encloses(panel.get_node("%Tree/Level5/Rank").get_global_rect()) and goals.get_global_rect().encloses(panel.get_node("%Rows/Level1/Content/Missions").get_child(-1).get_global_rect()), "마지막 레벨과 목표까지 확인 %s · %s / %s" % [resolution, goals.get_global_rect(), panel.get_node("%Rows/Level1/Content/Missions").get_child(-1).get_global_rect()])
		scroll.scroll_vertical = 0
		goals.scroll_vertical = 0
	root.size = Vector2i(704,448)
	for locale in ["en","ja","zh_CN","ko"]:
		TranslationServer.set_locale(locale)
		panel.refresh(inv)
		await settle()
		check(not scroll.get_h_scroll_bar().visible and goals.get_global_rect().encloses(panel.get_node("%Rows/Level1/Content/Rank").get_global_rect()),"번역 목표 행과 트리 너비 · " + locale)
	TranslationServer.set_locale(original_locale)
	click(panel.get_node("%Tabs/logging"))
	click(panel.get_node("%Tabs/farming"))
	await settle()

func check_farming() -> String:
	var cell: Vector2i = grid.bed_rect.get_center()
	Fixture.stand_by(player,cell)
	check(work.try_start(),"맨손 경작 시작")
	work.advance(1)
	work.cancel()
	work.advance(99)
	check(inv.progression.history.records.is_empty(),"취소에 행동 기록 없음")
	inv.add_item("vine")
	check(inv.quantity("fertilizer") == 0 and not inv.purchase("recipe_fertilizer") and not bench.job.start("recipe_fertilizer", 1), "새 농장은 덩굴이 있어도 전수 전에는 비료 제작·제작법 구매 불가")
	inv.progression.learn_recipe("recipe_fertilizer")
	check(not bench.job.start("recipe_fertilizer", 1), "잡초가 부족하면 제작 불가")
	inv.add_item("weed")
	check(bench.job.start("recipe_fertilizer", 1), "습득한 제작법으로 소똥 비료 제작 시작")
	bench.job.advance(1.0)
	bench.job.cancel()
	check(inv.quantity("weed") == 1 and inv.quantity("vine") == 1 and inv.quantity("fertilizer") == 0, "비료 제작 취소 시 재료와 완제품 수량 보존")
	check(bench.job.start("recipe_fertilizer", 1), "비료 제작 재시작")
	bench.job.advance(2.0)
	check(inv.quantity("weed") == 0 and inv.quantity("vine") == 0 and inv.quantity("fertilizer") == 1, "잡초·덩굴로 2초 후 소똥 비료 완성")
	for row in [["","till"],["spinach_seed","plant"],["watering_can","water"],["fertilizer","fertilize"]]:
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
		check(inv.progression.history.count(row[1]) == 1, id+" 완료 1회만 지급")
		check(not work.try_start(), id+" 반복 작업 방지")
	check(grid.is_fertilized(cell) and inv.quantity("fertilizer") == 0, "제작한 비료로 밭에 시비하고 한 개만 소비")
	grid.advance_growth(65)
	var harvest_id: String = grid.harvest_id(cell)
	inv.select_slot(0)
	work.select_cell(cell)
	check(work.try_start(),"수확 시작")
	work.advance(6)
	check(inv.progression.history.count("harvest") == 1 and inv.progression.history.count("chop") == 0,"수확 한 건 기록")
	return harvest_id

func check_rules(harvest_id: String) -> void:
	var progress = inv.progression
	for r in progress.recipes.values():
		var materials := {"wood": 5, "vine": 2}
		if r.id == "recipe_hoe":
			materials = {"twig": 2, "pebble": 1}
		elif r.id == "recipe_axe":
			materials = {"twig": 2, "pebble": 2}
		elif r.id == "recipe_wooden_chest":
			materials = {"wood": 6, "vine": 2}
		elif r.id == "recipe_twig_bundle":
			materials = {"twig": 100}
		elif r.id == "recipe_wooden_fence":
			materials = {"wood": 1, "twig": 2}
		elif r.id == "recipe_fertilizer":
			materials = {"weed": 1, "vine": 1}
		elif r.id == "recipe_chopping_block":
			materials = {"wood": 3}
		check(r.materials == materials, r.id + " 등급별 재료와 수량")
		var fresh := Inventory.new(INITIAL)
		if r.learn_on_level:
			fresh.progression.restore({"levels": {r.skill: r.required_level}})
		elif not r.initial:
			fresh.progression.restore({"recipes": [r.id]})
		for id: String in materials:
			fresh.add_item(id, materials[id])
		var output := 2 if r.id == "recipe_wooden_fence" else 1
		var job := preload("res://features/crafting/craft_job.gd").new()
		job.inventory = fresh
		check(job.start(r.id, 1), r.id + " 지정한 재료로 제작 시작")
		job.advance(1.99)
		check(job.recipe_id == r.id and fresh.quantity(r.product.id) == 0, r.id + " 2초 전에 완성품을 지급하지 않는다")
		job.advance(0.01)
		check(job.recipe_id.is_empty() and fresh.quantity(r.product.id) == output, r.id + " 2초에 한 회분 완성")
		for id: String in materials:
			check(fresh.quantity(id) == 0, r.id + " 정확한 재료 차감")
		var cost: int = r.price
		for id: String in r.materials:
			cost += r.materials[id] * inv.catalog[id].sell_price
		var expected_cost := 160
		if r.id == "recipe_hoe":
			expected_cost = 9
		elif r.id == "recipe_axe":
			expected_cost = 12
		if r.id == "recipe_mattock":
			expected_cost = 150
		if r.id == "recipe_wooden_chest":
			expected_cost = 70
		if r.id == "recipe_twig_bundle":
			check(cost == 300 and r.product.buy_price == 0, "가지 100개만 묶는 비매품")
		elif r.id == "recipe_wooden_fence":
			check(cost == 16 and r.product.buy_price == 10, "울타리 두 개의 재료 가치와 상점 가격")
		elif r.id == "recipe_fertilizer":
			check(cost == 5 and r.product.buy_price == 3, "소똥 비료 재료 가치 5원, 상점 가격 3원")
		elif r.id == "recipe_chopping_block":
			check(r.skill == "logging" and r.required_level == 2 and r.price == 30 and r.listed_in_shop and r.product.buy_price == 0, "장작 받침대는 벌목 Lv.2 제작법 구매 30원 · 완성품은 비매품")
		else:
			check(cost == expected_cost and cost < r.product.buy_price, r.id+" 경제성")
	inv.money = 1500
	check(not inv.purchase("mattock") and not inv.purchase("bone_meal") and not inv.purchase("recipe_felling_axe"),"숙련도 미달 구매 거절")
	check(not inv.purchase("bat_guano") and inv.money == 1500, "농사 Lv.1은 박쥐똥 구매 차단과 자금 보존")
	var pea_funds: int = inv.money
	check(not inv.purchase("pea_seed") and inv.money == pea_funds and inv.quantity("pea_seed") == 0, "농사 Lv.1 완두콩 구매 차단과 자금 보존")
	var count := [0]
	progress.level_up.connect(func(_s,_l): count[0] += 1)
	progress.record_action("place", "workbench")
	var harvests_before: int = progress.history.count("harvest", "spinach")
	inv.add_item("spinach", 5, "spinach")
	progress.record_action("sell", harvest_id)
	check(progress.level("farming") == 1 and progress.history.count("harvest", "spinach") == harvests_before + 5, "직접 수확한 시금치는 전달 전까지 승급 대기")
	check(inv.deliver_harvest("spinach", 5, "headman"), "이장님께 다섯 포기 전달")
	check(progress.level("farming") == 1 and count[0] == 0, "의뢰 수락 전 제작한 비료로는 승급하지 않음")
	var greeting = game.get_node("FirstGreeting")
	greeting.lesson = greeting.Lesson.ASSIGNED
	progress.complete_request(greeting.VISIT_MISSION)
	inv.add_item("weed")
	inv.add_item("vine")
	check(bench.job.start(greeting.FERTILIZER_RECIPE, 1), "수락한 첫 비료 제작 의뢰 시작")
	bench.job.advance(2)
	check(progress.level("farming") == 1 and count[0] == 0, "이장님 의뢰 네 개만 완료하면 Lv.1")
	progress.complete_request(greeting.ShopOrder.RECEIPT)
	check(progress.level("farming") == 1, "다섯 번째 의뢰 완료 후에도 Lv.1")
	progress.complete_request(greeting.ShopOrder.HOE_MISSION)
	check(progress.level("farming") == 2 and not progress.learned.has("recipe_mattock") and inv.quantity("mattock") == 0, "레벨업은 구매 자격만 해금")
	check(inv.purchase("strawberry_seed") and inv.money == pea_funds - 24 and not inv.can_purchase("pea_seed"), "농사 Lv.2부터 딸기만 해금, 완두콩은 Lv.4 대기")
	for i in 20: progress.record_action("harvest", "young_radish", "young_radish")
	check(progress.level("farming") == 2 and progress.active_missions("farming")[0].id == "farming_harvest_lettuce" and count[0] == 1, "열무 수확으로는 상추 목표가 진행되지 않음")
	check(inv.unlock_names("farming", 2).has("뼛가루 비료") and not inv.unlock_names("farming", 2).has("도끼"), "농사 보상의 해금 품목")
	check(inv.purchase("mattock") and not progress.learned.has("recipe_mattock"), "완성품과 제작법 독립")
	var funds: int = inv.money
	check(inv.purchase("bone_meal") and inv.money == funds - 6 and not inv.purchase("felling_axe"), "농사 Lv.2에서 뼛가루 실결제 6원, 벌목 해금은 독립")
	progress.record_action("craft", "axe")
	progress.record_action("chop", "", "axe")
	check(progress.level("logging") == 1, "상점 목재 의뢰 전에는 벌목 Lv.1 유지")
	progress.complete_request(greeting.ShopOrder.WOOD_MISSION)
	check(inv.unlock_names("logging", 2).has("팔힘 증가") and not inv.unlock_names("logging", 2).has("통나무 더미 묶기"), "벌목 레벨업 보상에 팔힘 증가 포함, 통나무 더미는 주요 보상에서 제외")
	preload("res://tests/mission_fixture.gd").foraging(progress)
	check(progress.level("logging") == 2 and progress.level("foraging") == 2 and count[0] == 3, "벌목·채집 경계 분리")
	var unlocks: PackedStringArray = inv.unlock_names("foraging", 2)
	check(unlocks.has("나무 상자 제작법") and unlocks.has("나뭇가지 더미 제작법"), "채집 Lv.2에서 구매 가능해진 제작법")
	check(inv.bag_size() == 24, "채집 Lv.2에 6칸 추가")
	var other := Inventory.new(INITIAL)
	other.progression.restore(progress.snapshot())
	other.progression.restore(progress.snapshot())
	check(other.bag_size() == 24, "복원해도 행 보상 중복 없음")
	check(other.progression.snapshot() == progress.snapshot(), "숙련도·습득 상태 복원")

func visible_goals(missions: Array) -> int:
	# 받기 전 의뢰는 숨기되, 다음 행동 안내 문구(preview)가 있으면 그 문구로 보인다.
	return missions.filter(func(mission: Dictionary) -> bool: return not mission.get("on_request", false) or mission.has("preview")).size()

func check_shop() -> void:
	var legacy := inv.snapshot() as Dictionary
	legacy.progression.requested_recipe = "recipe_mattock"
	legacy.money = inv.progression.recipes.recipe_mattock.price + 10
	check(inv.restore_snapshot(legacy) and not inv.snapshot().progression.has("requested_recipe"), "이전 저장의 의뢰가 새 저장에 남지 않는다")
	await preload("res://tests/work_fixture.gd").visit_shop(game)
	check(shop.page == shop.Page.TALK and shop.get_node("%BuyMenu").is_visible_in_tree() and shop.get_node("%SellMenu").is_visible_in_tree(), "이전 저장으로 방문해도 일반 거래 선택지 표시")
	check(inv.money == legacy.money and not inv.progression.learned.has("recipe_mattock"), "상점 입장만으로 제작법 구매나 차감 없음")
	click(shop.get_node("%BuyMenu"))
	await process_frame
	click(shop.catalog_view.get_node("%Tabs").get_child(3))
	check(shop.slots.size() == 7 and shop.slots.has_all(["recipe_wooden_chest", "recipe_twig_bundle", "recipe_felling_axe", "recipe_chopping_block"]) and not shop.controls.get_node("%Submit").visible, "기본 제작법 습득 표시와 직접 배울 수 있는 제작법 목록")
	await process_frame
	var prior_count: int = inv.progression.levels.farming
	inv.progression.levels.farming = 1
	inv.changed.emit()
	await process_frame
	var locked: Button = shop.slots.recipe_mattock
	locked.grab_focus()
	tap(KEY_ENTER)
	check(shop.selected == "recipe_mattock" and not locked.disabled and locked.get_node("Locked/Mark").is_visible_in_tree() and locked.get_node("Locked/Mark").texture == preload("res://assets/ui/crafting_lock.png"), "키보드로 잠긴 레시피 상세 선택과 공통 황동 자물쇠 PNG")
	check(shop.controls.get_node("%Status").text == "농사 Lv.2 필요", "선택한 제작법의 거래 영역에 필요 숙련도 표시")
	check(shop.detail_view.get_node("%DetailSubtitle").text == "농사 제작법" and shop.controls.get_node("%Submit").disabled, "선택한 잠긴 레시피의 해금 조건")
	inv.progression.levels.farming = prior_count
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
	await preload("res://tests/work_fixture.gd").leave_shop_room(game)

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
	Fixture.point_at(game, grid.cell_center(site))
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
	check(known.get_node("Slot/LearnedCheck").visible and learned_light > available_light, "습득 카드의 밝은 바탕과 작은 체크")
	offered.pressed.emit()
	check(available_chroma < tool.material.get_shader_parameter("saturation") and bench.get_node("%Make").is_visible_in_tree() and bench.get_node("%Make").disabled and not bench.get_node("%Status").visible and not bench.job.start("recipe_mattock",1), "미습득 제작법은 상세에서 확인할 수 있고 제작은 잠겨 있다")
	offered.mouse_entered.emit()
	check(not bench.get_node("%Hint").visible, "해금된 미습득 제작법의 호버는 버튼 위에 중복 안내를 띄우지 않는다")
	var farming_xp: int = inv.progression.levels.farming
	inv.progression.levels.farming = 1
	inv.progression.changed.emit()
	check(offered.button_pressed and offered.get_node("Slot/Lock").visible and bench.get_node("%Status").text == "농사 Lv.2 필요" and bench.get_node("%Make").disabled, "잠긴 카드 선택 중 자물쇠·필요 레벨과 제작 잠금")
	for source: Control in [offered, bench.get_node("%Result")]:
		var tip: Control = source._make_custom_tooltip(source.tooltip_text)
		var words := tip.find_children("*", "Label", true, false).map(func(label): return label.text)
		for value in ["괭이", "경작 시간", "1.5초", "수확 가능 등급", "2등급까지", "작업 범위", "농사 Lv.2 필요"]:
			check(words.has(value), "잠긴 괭이의 카드와 완성품 툴팁에 표시 · " + value)
		for omitted in ["수확 시간 단축", "완두콩 수확", "제작법 미습득", inv.progression.recipes.recipe_mattock.description]:
			check(not words.has(omitted), "제작대 툴팁에서 생략 · " + omitted)
		tip.free()
	bench._show_recipe_hint("recipe_mattock")
	check(bench.get_node("%Hint").text.contains("괭이 제작법") and bench.get_node("%Hint").text.contains("농사 Lv.2 필요"), "이름과 필요 숙련도를 상세 툴팁에 표시")
	known.mouse_entered.emit()
	check(not bench.get_node("%Hint").is_visible_in_tree(), "배운 제작법 카드로 옮기면 제작 버튼 위 안내가 사라짐")
	check(offered.get_node("Slot/Paper").self_modulate.get_luminance() < available_light and offered.get_node("Slot/Tool").material.get_shader_parameter("saturation") < available_chroma, "잠긴 카드는 구매 가능 상태보다 어둡고 낮은 채도")
	check(offered.get_node("Slot/Lock").size.y >= 16, "잠긴 카드의 확대된 자물쇠")
	for card in bench.slots.values():
		var socket: Control = card.get_node("Slot")
		check(socket.size == bench.get_node("%Result").size and socket.size.x == socket.size.y, "제작법과 완성품에 같은 정사각 슬롯 적용")
		check(card.custom_minimum_size.x == 74 and card.custom_minimum_size.y >= 63 and card.get_node("Name").visible, "아이콘 중심 카드 크기와 이름 표시")
		check(card.get_node("Slot/Selection").visible == (card == offered), "선택한 제작법만 금빛 모서리")
	inv.progression.levels.farming = farming_xp
	inv.progression.changed.emit()
	known.pressed.emit()
	var result = bench.get_node("%Result")
	var hoe_tip: Control = result._make_custom_tooltip(result.tooltip_text)
	var hoe_words := hoe_tip.find_children("*", "Label", true, false).map(func(label): return label.text)
	check(["호미", "2초", "습득 완료"].all(func(value): return hoe_words.has(value)) and not hoe_words.has("수확 시간 단축"), "선택을 바꾸면 완성품 툴팁의 효과와 습득 상태도 바뀐다")
	hoe_tip.free()
	check(bench.get_node("%Make").disabled and not bench.job.start("recipe_hoe",1),"재료 부족")
	bench._category_chosen("보관 시설")
	await process_frame
	bench.slots.recipe_wooden_chest.pressed.emit()
	check(inv.purchase("recipe_wooden_chest"), "상자 제작법을 직접 배운 뒤 제작 재료 표시")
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
	check(not bench.get_node("%Meter").visible, "제작 대기 중에는 진행 막대 숨김")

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
	bench._category_chosen("벌목 도구")
	await process_frame
	click(bench.slots.recipe_felling_axe)
	await capture("bench")
	click(bench.get_node("%Make"))
	check(not bench.job.start("recipe_axe",1) and not bench.job.recipe_id.is_empty(),"중복 제작 차단")
	bench._process(0.5)
	var cancel: Button = bench.get_node("%CancelCraft")
	check(not bench.get_node("%Status").visible, "제작 중에는 상태 문구가 공간을 차지하지 않음")
	check(cancel.is_visible_in_tree() and not bench.get_node("%Make").visible and bench.get_node("%Meter").is_visible_in_tree() and bench.get_node("%Meter").value > 0, "진행 중에만 제작 취소 버튼과 진행률 표시")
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
	check(bench.get_node("%Materials/wood").find_child("Count", true, false).text == "12 / 5", "도구 한 개에 필요한 목재 표시")
	click(bench.get_node("%Make"))
	bench._process(1.0)
	check(is_equal_approx(bench.get_node("%Meter").value, 0.5), "한 개 제작 중 총 시간의 절반 표시")
	await capture("batch")
	bench.job.advance(1.6)
	check(inv.quantity("felling_axe") == 2 and game.get_node("HUD/Inventory").quick_slots[3].get_node("Count").text == "" and inv.bag_index("felling_axe") >= 0, "제작한 도구 한 개는 장착한 도구와 별도 칸에 보관")
	check(bench.get_node("%Chime").playing and bench.get_node("%Acquired").visible,"제작 획득 피드백")
	bench._category_chosen("자원 가공품")
	await settle()
	check(not bench.slots.has("recipe_twig"), "목조 제작대에는 나뭇가지 가공 제작법이 없음")
	tap(KEY_ESCAPE)

func check_capacity() -> void:
	var capped := Inventory.new(INITIAL)
	capped.add_item("axe")
	capped.add_item("twig", 4)
	capped.add_item("vine", 2)
	capped.add_item("pebble")
	check(capped.max_craft_batches("recipe_hoe") == 1 and not capped.craft("recipe_axe", 1) and capped.quantity("pebble") == 1 and capped.quantity("twig") == 4, "돌멩이 한 개로 호미만 제작 가능하고 덩굴로 부족한 돌멩이를 대체할 수 없음")
	capped.add_item("pebble", 3)
	check(capped.max_craft_batches("recipe_axe") == 1 and not capped.craft("recipe_axe", 2) and capped.craft("recipe_axe", 1) and capped.craft("recipe_axe", 1) and capped.quantity("axe") == 3, "기존 도구가 있어도 한 개씩 반복 제작 가능")
	var limited := Inventory.new(INITIAL)
	var recipe: Resource = limited.progression.recipes.recipe_hoe.duplicate()
	recipe.product = limited.catalog.wood
	recipe.output_count = 2
	recipe.batch_limit = 3
	limited.progression.recipes[recipe.id] = recipe
	limited.add_item("twig", 12)
	limited.add_item("pebble", 6)
	check(limited.max_craft_batches(recipe.id) == 3 and not limited.craft_error(recipe.id, 4).is_empty(), "레시피별 묶음 한도와 복수 완성품")
	var changed_bag := Inventory.new(INITIAL)
	changed_bag.add_item("wood",2)
	changed_bag.add_item("twig",2)
	changed_bag.add_item("pebble",1)
	var test_job := preload("res://features/crafting/craft_job.gd").new()
	test_job.inventory = changed_bag
	check(test_job.start("recipe_hoe",1), "제작 시작 시 재료 충족")
	changed_bag.sell({"pebble":1})
	test_job.advance(2.1)
	check(changed_bag.quantity("wood") == 2 and changed_bag.quantity("twig") == 2 and changed_bag.quantity("hoe") == 0, "완료 직전 재료 변동 시 부분 차감 없음")
	var bag := Inventory.new(INITIAL)
	bag.progression.restore({"levels":{},"recipes":["recipe_felling_axe"]})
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
			duration = 1.5
			skill = "farming"
		else:
			# 목재 세 개를 주는 기본 크기 나무를 고른다.
			cell = grid.tree_feet.keys().filter(func(foot: Vector2i) -> bool: return grid.tree_at(foot).size_class == 1)[0]
			player.position = grid.tree_feet[cell] + Vector2.LEFT * grid.tile_size * 0.8
			duration = 4.0
			skill = "logging"
		work.select_cell(cell)
		var prior_count: int = inv.progression.history.count("till" if skill == "farming" else "chop")
		var wood: int = inv.quantity("wood")
		check(work.try_start(),id+" 장비 작업")
		work.advance(duration-0.02)
		check(work.is_working() and inv.progression.history.count("till" if skill == "farming" else "chop") == prior_count, "완료 직전 행동 기록 보류")
		player.get_node("Visual").frame = 3
		player.refresh_visual()
		check(player.get_node("HeldItem").sprite_frames == inv.catalog[id].sprite_frames, "상위 도구 전용 작업 시트")
		if "--capture" in OS.get_cmdline_user_args():
			player.set_physics_process(false)
			await capture(id)
			player.set_physics_process(true)
		work.advance(0.03)
		var gained := 1
		check(not work.is_working() and inv.progression.history.count("till" if skill == "farming" else "chop") == prior_count+gained,"작업 시간과 완료 한 건 기록")
		if skill == "logging":
			check(inv.quantity("wood") == wood+3 and grid.felled_cells.has(cell), "벌목용 도끼도 목재 세 개")
