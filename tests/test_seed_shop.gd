extends SceneTree

var checks := 0
var failures := 0

func _initialize() -> void:
	preload("res://config/farm_weeds.tres").set("chance_percent", 0) # 이 테스트는 잡초 없는 밭을 사용한다.
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func tap(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		root.push_input(event, true)

func click(button: Button) -> void:
	if button.theme_type_variation == &"OfferSlot":
		var scroll := button.get_parent().get_parent().get_parent() as ScrollContainer
		if scroll != null:
			scroll.ensure_control_visible(button)
	click_at(button.get_global_rect().get_center())

func click_at(point: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		root.push_input(event, true)

func capture(name: String) -> void:
	if "--capture" in OS.get_cmdline_user_args():
		await process_frame
		RenderingServer.force_draw(false)
		var args := OS.get_cmdline_user_args()
		var index := args.find("--capture-dir")
		var folder := args[index + 1] if index >= 0 and index + 1 < args.size() else "res://assets/previews"
		check(root.get_texture().get_image().save_png(folder.path_join(name + ".png")) == OK, "상점 인게임 화면 저장")

func check_speech_layout(portrait: TextureRect, bubble: Control, line: Label) -> void:
	var bounds := bubble.get_global_rect()
	var pixels := portrait.texture.get_image()
	var nearby := bounds.grow(4).intersection(portrait.get_global_rect())
	if nearby.has_area():
		var density := Vector2(pixels.get_size()) / portrait.size
		var overlap := Rect2i((nearby.position - portrait.global_position) * density, nearby.size * density)
		check(not pixels.get_region(overlap).get_used_rect().has_area(), "말풍선과 초상화의 불투명 픽셀 사이 여백")
	check(bounds.grow(-5).encloses(line.get_global_rect()), "줄바꿈된 대사가 말풍선 안쪽 여백에 들어간다")

func check_tillage_offers(shop: Control, inv: RefCounted) -> void:
	var before: Dictionary = inv.snapshot()
	var previous_level: int = inv.progression.level("farming")
	var previous_lock: String = inv.purchase_lock_reason("iron_hoe")
	for tier: Array in [["iron_hoe", 3, 350], ["pitchfork", 4, 550], ["wheel_hoe", 5, 850]]:
		var id: String = tier[0]
		var level: int = tier[1]
		var price: int = tier[2]
		var tool: Resource = inv.catalog[id].tilling_tool
		inv.money = price
		inv.progression.levels.farming = level - 1
		inv.changed.emit()
		await process_frame
		shop.catalog_view.get_node("%ListScroll").ensure_control_visible(shop.slots[id])
		await process_frame
		click(shop.slots[id])
		var submit: Button = shop.controls.get_node("%Submit")
		check(shop.selected == id and shop.slots[id].get_node("Locked").visible and submit.disabled, "필요 레벨 직전 실제 상점 카드·구매 버튼 잠금 · " + id)
		check(shop.detail_view.get_node("%Unlock").text == "농사 Lv.%d" % level and not inv.purchase(id) and inv.money == price, "구매 잠금 및 차감 방지 · " + id)
		# Lv.5는 게임의 승급 상한을 바꾸지 않고 구매 경계만 검증한다.
		inv.progression.levels.farming = level
		inv.changed.emit()
		await process_frame
		check(not submit.disabled and not shop.slots[id].get_node("Locked").visible and shop.detail_view.get_node("%SeedPrice").text == "%d원" % price, "해금 시 카드·실제 판매가 · " + id)
		check(shop.detail_view.get_node("%Growth").text == tool.duration_text() and shop.detail_view.get_node("%Reach").text == tool.range_text(), "상점 상세와 경작 설정 일치 · " + id)
		if id == "pitchfork":
			await capture("pitchfork_shop")
		click(submit)
		check(inv.quantity(id) == 1 and inv.money == 0, "구매 후 한 개 지급·한 번 차감 · " + id)
		while Time.get_ticks_msec() < shop.next_trade_ms:
			await process_frame
		if level <= inv.progression.skills.farming.level_cap:
			inv.assign_slot(0, id)
			inv.select_slot(0)
			var purchased: Dictionary = inv.snapshot()
			check(inv.restore_snapshot(purchased) and inv.selected_id() == id and inv.required_level(id) == inv.progression.level("farming"), "저장한 장착과 해금 레벨 복원 · " + id)
	# 전 품종 거래를 마친 가방은 Lv.10이고 판매액에 따라 철제 괭이를 살 수도 있다.
	check(inv.restore_snapshot(before) and inv.quantity("wheel_hoe") == 0 and inv.money == before.money, "경작 도구 구매 전 소지품과 잔액 복원")
	check(inv.progression.level("farming") == previous_level and inv.purchase_lock_reason("iron_hoe") == previous_lock, "저장한 농사 레벨과 해금 상태 복원")
	var starter := preload("res://features/inventory/inventory.gd").new(preload("res://config/initial_inventory.tres"))
	starter.money = starter.purchase_price("iron_hoe")
	var saved := starter.snapshot()
	starter.progression.levels.farming = 3
	check(starter.can_purchase("iron_hoe") and starter.restore_snapshot(saved) and not starter.can_purchase("iron_hoe"), "잔액이 충분해도 초기 저장 복원 시 철제 괭이 잠금")

func check_hoe_purchase(scene: Node) -> void:
	var inv = scene.inventory
	var grid = scene.grid
	var player = scene.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var view = scene.get_node("Farm/FarmView")
	var shop = scene.get_node("HUD/SeedShop")
	var bag = scene.get_node("HUD/Inventory")
	var hoe: Resource = inv.catalog.hoe
	check(inv.remove_item("hoe", 1), "기본 호미를 비우고 재구매 검증")
	await preload("res://tests/work_fixture.gd").visit_shop(scene)
	click(shop.get_node("%BuyMenu"))
	await process_frame
	var tabs = shop.categories.get_children()
	check(tabs.map(func(tab): return tab.text) == ["전체", "재배", "도구", "재료", "설치물", "음식"], "구매 분류와 순서")
	click(tabs[2])
	check(shop.slots.hoe.tooltip_text == hoe.display_name, "농기구 카드에 실제 이름을 연결")
	check(not shop.detail_view.has_node("%DetailSubtitle") and not shop.detail_view.has_node("%Info"), "거래 상세에 부제와 설명을 표시하지 않음")
	check(shop.detail_view.get_node("%DetailName").text == hoe.display_name and shop.detail_view.get_node("%Reduction").text == "50%", "호미 이름과 수확 시간 단축률 표시")
	check(shop.slots.keys() == ["hoe", "axe", "mattock", "recipe_mattock", "iron_hoe", "pitchfork", "wheel_hoe"] and inv.quantity("hoe") == 0, "도구 탭에서 괭이 바로 아래에 제작법 진열")
	check(shop.slots.recipe_mattock.get_node("Icon").texture == inv.progression.recipes.recipe_mattock.icon, "완성품과 제작법 아이콘 구분")
	check(shop.detail_view.get_node("%Growth").text == hoe.tilling_tool.duration_text() and shop.detail_view.get_node("%Reach").text == hoe.tilling_tool.range_text() and shop.detail_view.get_node("%SeedPrice").text == "%d원" % hoe.buy_price, "호미 상세 시간·범위·단가")
	await check_tillage_offers(shop, inv)
	await process_frame
	click(tabs[4])
	check(shop.slots.keys() == ["sprinkler", "bamboo_stake", "grape_trellis", "bird_net", "advanced_sprinkler", "wooden_fence", "camp_bed"], "설치물 탭에 스프링클러와 울타리, 침대 진열")
	await process_frame
	click(shop.slots.wooden_fence)
	check(shop.selected == "wooden_fence" and shop.detail_view.get_node("%DetailName").text == inv.catalog.wooden_fence.display_name and shop.detail_view.get_node("%SeedPrice").text == "10원", "울타리 이름과 추가 구매 가격")
	check(not shop.categories.filter_menu.visible and shop.slots.has("camp_bed"), "짧은 설치물 목록에서 세부 분류 없이 침대 표시")
	click(tabs[5])
	check(shop.slots.keys() == ["snack"], "음식 탭에 간단한 간식 진열")
	click(tabs[2])
	await process_frame
	click(shop.slots.mattock)
	check(shop.selected == "mattock" and shop.detail_view.get_node("%SeedPrice").text == "200원" and shop.detail_view.get_node("%Reduction").text == "62.5%" and shop.detail_view.get_node("%Growth").text == "1.5초", "괭이 구매 전 가격·단축률·경작 시간 확인")
	for id in ["hoe", "mattock"]:
		var slot: Button = shop.slots[id]
		var tool: Resource = inv.catalog[id].tilling_tool
		var tip: Control = slot._make_custom_tooltip(slot.tooltip_text)
		var words := tip.find_children("*", "Label", true, false).map(func(label): return label.text)
		check(tool.purpose in words and ("%d등급까지" % tool.harvest_grade) in words, "도구 툴팁에 용도와 수확 등급 유지 · " + id)
		tip.free()
	click(shop.slots.hoe)
	inv.money = hoe.buy_price - 1
	inv.changed.emit()
	check(shop.controls.get_node("%Submit").disabled and shop.controls.get_node("%Status").text.contains("부족") and not inv.purchase("hoe") and inv.quantity("hoe") == 0, "잔액 부족 시 호미 구매 차단")
	inv.money = hoe.buy_price
	inv.changed.emit()
	await process_frame
	click(shop.slots["hoe"])
	await capture("hoe_shop")
	click(shop.controls.get_node("%Submit"))
	check(inv.money == 0 and inv.quantity("hoe") == 1 and inv.bag_index("hoe") >= 0, "상점 구매로 가방에 한 개 지급")
	inv.money = hoe.buy_price
	inv.changed.emit()
	check(not shop.controls.get_node("%Submit").disabled and not shop.controls.get_node("%Status").text.contains("한도") and inv.can_purchase("hoe") and inv.money == hoe.buy_price, "호미 보유 중에도 빈칸이 있으면 재구매 가능")
	tap(KEY_ESCAPE)
	tap(KEY_ESCAPE)
	await create_timer(0.9).timeout
	await preload("res://tests/work_fixture.gd").leave_shop_room(scene)
	tap(KEY_I)
	await process_frame
	click(bag.bag_slots[inv.bag_index("hoe")])
	tap(KEY_2)
	tap(KEY_ESCAPE)
	tap(KEY_2)
	check(inv.selected_id() == "hoe" and work.tool == hoe.tilling_tool and inv.quantity("hoe") == 1, "구매한 호미를 가방에서 2번에 등록하고 장착")
	var cell: Vector2i = grid.bed_rect.position
	preload("res://tests/work_fixture.gd").stand_by(player, cell, Vector2i.LEFT)
	check(cell in view.tillable_cells and work.selected_cell == cell, "호미 후보 표시와 선택 대상 일치")
	await create_timer(0.2).timeout
	await capture("hoe_range")
	check(not player.interaction_blocked and work.selected_cell == cell, "가방을 닫은 뒤 호미 작업 대상과 입력 유지")
	check(work.try_start() and view.tillable_cells.is_empty(), "작업 중에는 선택한 대상만 표시")
	work.advance(1.0)
	tap(KEY_ESCAPE)
	work.advance(2.0)
	check(work.progress == 0 and grid.can_till(cell) and cell in view.tillable_cells, "취소 후 땅과 범위 복구")
	check(work.try_start(), "호미 재시작")
	work.advance(1.99)
	check(grid.can_till(cell), "2초 직전까지 미경작")
	work.advance(0.01)
	check(not grid.can_till(cell) and work.state == work.State.COMPLETED and cell not in view.tillable_cells, "2초 완료 후 한 칸 경작 및 후보 제외")
	for id in ["lettuce", "spinach", "young_radish"]:
		grid.remove_crop(cell)
		check(grid.plant(cell, id + "_seed"), "도구 검증용 포기 파종 " + id)
		grid.water(cell)
		grid.advance_growth(120)
		inv.select_slot(3)
		work.select_cell(cell)
		tap(KEY_SPACE)
		check(work.is_working() and work.active_tool == player.bare_hands_tool and inv.selected_slot == 3, "물뿌리개 선택 중 맨손 수확 대체·호미 자동 장착 방지")
		tap(KEY_2)
		work.select_cell(cell)
		var seconds: float = grid.planted_crop(cell).harvest_seconds * 0.5
		var produce_id: String = grid.harvest_id(cell)
		var before: int = inv.quantity(produce_id)
		tap(KEY_SPACE)
		check(work.is_working() and work.active_action == "harvest" and work.work_animation == &"hoe_harvest" and player.get_node("HeldItem").visible, "직접 선택한 호미로 수확 " + id)
		player._physics_process(seconds * 0.5)
		check(player.get_node("WorkIndicator/%Meter").value == 0.5, "호미 수확 중간 진행률 " + id)
		tap(KEY_ESCAPE)
		check(grid.can_harvest(cell) and not player.get_node("WorkIndicator").visible, "호미 수확 취소 즉시 표시 제거, 작물 보존")
		check(work.try_start(), "취소 후 호미 수확 재시작")
		work.advance(seconds - 0.01)
		check(grid.can_harvest(cell) and inv.quantity(produce_id) == before, "호미 수확 직전까지 작물 보존 " + id)
		work.advance(0.011)
		check(not grid.can_harvest(cell) and inv.quantity(produce_id) == before + 1 and inv.quantity("hoe") == 1, "절반 시간에 한 개 수확하고 호미 보존 " + id)
		check(inv.sell({produce_id: 1}), "수확물 한 개 판매 " + id)
	tap(KEY_4)
	check(work.tool == inv.catalog.watering_can.tilling_tool, "물뿌리개로 전환하면 호미 장착 해제")

func check_first_day(first_purchase: String = "") -> void:
	var game := preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	var grid = game.grid
	grid.events.draw = func(): return 100
	var inv = game.inventory
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var cell: Vector2i = grid.bed_rect.get_center()
	preload("res://tests/work_fixture.gd").stand_by(player, cell)
	check(work.try_start() and work.active_tool == player.bare_hands_tool, "새 게임 첫 맨손 경작")
	work.advance(3.0)
	for i in (5 if first_purchase.is_empty() else 1):
		for slot in [2, 3]:
			inv.select_slot(slot)
			work.select_cell(cell)
			check(work.try_start(), "시작 시금치 파종·급수")
			work.advance(1.0)
		grid.rarity_rng.seed = 35
		grid.advance_growth(60)
		inv.select_slot(0)
		work.select_cell(cell)
		check(grid.harvest_id(cell) == "spinach" and work.try_start(), "일반 시금치 맨손 수확")
		work.advance(3.0)
	if not first_purchase.is_empty():
		check(inv.sell({"spinach": 1}) and inv.money == 20, "첫 일반 시금치 한 포기 20원")
		if first_purchase == "strawberry_seed":
			check(inv.purchase_error(first_purchase).contains("Lv.2") and not inv.purchase(first_purchase) and inv.money == 20, "첫날 딸기 씨앗은 농사 Lv.2 잠금")
		else:
			check(inv.purchase(first_purchase) and inv.quantity(first_purchase) == 1 and inv.money == 6, "첫 수입으로 열무 씨앗 구매")
			# 제철 씨앗은 지정 계절에만 판다. 봄에는 여름 오이·가을 무·겨울 봄동이 잠긴다.
			var Calendar := preload("res://game/game_calendar.gd")
			for off_season: Array in [["cucumber_seed", "여름"], ["autumn_radish_seed", "가을"], ["bomdong_seed", "겨울"]]:
				check(inv.purchase_error(off_season[0]).contains(off_season[1] + "에만 판매") and not inv.purchase(off_season[0]) and inv.money == 6, "봄에는 제철이 아닌 씨앗 구매 잠금 · " + off_season[0])
			game.calendar.advance(Calendar.DAY_SECONDS * Calendar.DAYS_PER_SEASON)
			inv.money += 14
			check(inv.season_id == "summer" and inv.purchase_lock_reason("cucumber_seed").is_empty() and inv.purchase("cucumber_seed") and inv.money == 6, "여름이 되면 오이 씨앗 구매")
			check(inv.purchase_lock_reason(first_purchase).contains("봄에만 판매") and inv.quantity(first_purchase) == 1, "계절이 지나면 열무 씨앗 판매를 닫고 보유분은 보존")
			check(inv.purchase_lock_reason("spinach_seed").is_empty(), "사계절 시금치 씨앗은 여름에도 판매")
		game.free()
		return
	check(inv.quantity("spinach_seed") == 1 and inv.quantity("spinach") == 5, "시작 씨앗 여섯 개 중 다섯 포기 수확")
	check(inv.sell({"spinach": 5}) and inv.money == 100, "다섯 포기 판매 대금")
	check(inv.purchase("spinach_seed", 5) and inv.quantity("spinach_seed") == 6 and inv.money == 50, "씨앗 다섯 개 재구매 후 50원")
	check(inv.can_purchase("axe") and inv.can_purchase("hoe") and inv.purchase("axe") and inv.money == 0, "남은 돈으로 손도끼 또는 호미 한 개 구매 가능")
	game.free()

func check_starter_field_economy() -> void:
	var game := preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	var grid = game.grid
	var inv = game.inventory
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	grid.rarity_rules = grid.rarity_rules.duplicate()
	grid.rarity_rules.unfertilized_percent = 0
	game.grid.events.draw = func(): return 100
	grid.weed_draw = func(): return 100
	check(inv.money == 0 and inv.quantity("spinach_seed") == 6, "첫 작기의 시작 자금과 씨앗")
	for plot_count: int in [5, 9, 9, 9, 9]:
		player.stamina.restore()
		var cells: Array[Vector2i] = []
		for i in plot_count:
			var cell: Vector2i = grid.bed_rect.position + Vector2i(i % 3, floori(i / 3.0))
			cells.append(cell)
			preload("res://tests/work_fixture.gd").stand_by(player, cell)
			if grid.can_till(cell):
				inv.select_slot(0)
				work.select_cell(cell)
				check(work.try_start() and work.active_action == "till", "새 칸 맨손 경작")
				work.advance(3.0)
			for slot in [2, 3]:
				inv.select_slot(slot)
				work.select_cell(cell)
				check(work.try_start() and work.active_action == ("plant" if slot == 2 else "water"), "시금치 파종과 급수")
				work.advance(1.0)
		grid.advance_growth(60)
		inv.select_slot(0)
		for cell in cells:
			preload("res://tests/work_fixture.gd").stand_by(player, cell)
			check(work.try_start() and work.active_action == "harvest", "잘 익은 시금치 맨손 수확")
			work.advance(3.0)
		check(inv.sell({"spinach": plot_count}), "한 작기의 일반 시금치 전량 판매")
		if plot_count == 5:
			check(inv.money == 100 and inv.progression.history.count("harvest") == 5 and inv.progression.level("farming") == 1 and not inv.can_purchase("strawberry_seed"), "다섯 포기 재배 후 100원, 딸기는 아직 잠김")
			check(inv.purchase("spinach_seed", 9) and inv.assign_slot(2, "spinach_seed") and inv.money == 10, "시금치 아홉 칸에 재투자")
		elif inv.progression.history.count("harvest") < 41:
			check(inv.progression.level("farming") == 1 and not inv.can_purchase("strawberry_seed"), "네 번째 작기까지 농사 Lv.1 유지")
			check(inv.purchase("spinach_seed", 9) and inv.assign_slot(2, "spinach_seed"), "다음 작기 시금치 재구매")
		else:
			check(inv.money == 460 and inv.progression.level("farming") == 2, "한 품종만 집중 재배해도 다섯 번째 작기에 승급")
			check(inv.purchase("strawberry_seed") and inv.purchase("spinach_seed", 2) and inv.money == 416, "해금된 딸기와 시금치 두 봉지 결제")
	game.free()

func check_pea_unlock() -> void:
	var game := preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	var shop = game.get_node("HUD/SeedShop")
	var inv = game.inventory
	inv.money = 80
	await shop._enter()
	shop._open_trade(shop.Page.BUY)
	var selection_sound: AudioStreamPlayer = shop.get_node("SelectionSound")
	check(not selection_sound.playing, "상품이 자동 선택될 때 효과음은 재생되지 않는다")
	shop.slots.pea_seed.pressed.emit()
	check(selection_sound.playing and shop.selected == "pea_seed", "상품을 선택하면 선택 효과음이 재생된다")
	selection_sound.stop()
	shop._refresh()
	check(not selection_sound.playing, "선택한 상품의 목록 갱신은 효과음을 재생하지 않는다")
	check(shop.controls.get_node("%Submit").disabled and not inv.purchase("pea_seed") and inv.money == 80, "자금이 충분해도 농사 Lv.1은 완두콩 구매 불가")
	var unlock: Label = shop.detail_view.get_node("%Unlock")
	var harvest_tool: HBoxContainer = shop.detail_view.get_node("%HarvestTool")
	var theme := preload("res://assets/ui/farm_theme.tres")
	var red := theme.get_color("font_color", &"UnmetRequirement")
	var ink := theme.get_color("font_color", &"Label")
	check(red != ink and unlock.text == "농사 Lv.4" and unlock.get_theme_color("font_color") == red, "구매 레벨이 부족하면 필요 레벨만 빨간색으로 표시")
	check(harvest_tool.has_node("mattock") and harvest_tool.get_node("mattock").self_modulate == red, "도구가 없으면 필요한 괭이 PNG를 붉은색으로 표시")
	shop._select("spinach_seed")
	check(shop.catalog_view.slots["spinach_seed"].get_node("Icon").texture == inv.catalog.spinach_seed.icon, "상점 목록과 가방 그림 일치 · spinach_seed")
	check(shop.detail_view.get_node("%DetailIcon").texture == inv.catalog.spinach_seed.icon, "상점 상세와 가방 그림 일치 · spinach_seed")
	check(harvest_tool.has_node("hands") and harvest_tool.get_node("hands").self_modulate == Color.WHITE, "맨손 작물로 전환하면 손 PNG를 원래 색으로 표시")
	shop._select("pea_seed")
	inv.add_item("mattock")
	check(harvest_tool.get_node("mattock").self_modulate == Color.WHITE and unlock.get_theme_color("font_color") == red and shop.controls.get_node("%Submit").disabled, "괭이를 가방에 얻으면 수확 준비 상태만 갱신")
	inv.progression.restore({"levels": {"farming": 3}})
	inv.progression.restore({"levels": {"farming": 4}})
	await process_frame
	var card: Button = shop.slots.pea_seed
	check(shop.selected == "pea_seed" and card.get_node("Price/Value").text == "80원" and not card.get_node("LearnedCheck").visible and not card.get_node("Locked").visible, "열린 상점에서 농사 Lv.4가 되면 완두콩 잠금이 가격으로 교체")
	check(not shop.controls.get_node("%Submit").disabled and unlock.text == "농사 Lv.4" and unlock.get_theme_color("font_color") == ink, "해금된 완두콩의 레벨과 구매 가능 상태 표시")
	var submit: Button = shop.controls.get_node("%Submit")
	click(submit)
	check(inv.quantity("pea_seed") == 1 and inv.money == 0, "봄에 완두콩 씨앗 한 개를 80원에 구매")
	check(not inv.purchase("pea_seed", 2) and inv.quantity("pea_seed") == 1 and inv.money == 0, "잔액 부족 시 추가 구매 거절")
	var seasons := preload("res://tests/work_fixture.gd")
	seasons.advance_to_season(game, "summer")
	inv.money = 80
	await process_frame
	check(shop.selected == "pea_seed" and shop.slots.pea_seed.get_node("Locked").visible and submit.disabled and inv.purchase_error("pea_seed").contains("봄에만 판매"), "여름에는 해금한 봄 씨앗도 판매하지 않음")
	check(not inv.purchase("pea_seed") and inv.quantity("pea_seed") == 1 and inv.money == 80, "비제철 구매 거절 시 돈과 보유 씨앗 보존")
	inv.money = 0
	seasons.advance_to_season(game, "spring")
	await process_frame
	check(not shop.slots.pea_seed.get_node("Locked").visible and submit.disabled, "봄에도 해금 상태를 유지하고 잔액에 따라 구매 버튼 갱신")
	game.free()

func check_bat_guano_unlock() -> void:
	var game := preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	var inv = game.inventory
	var shop = game.get_node("HUD/SeedShop")
	inv.progression.restore({"levels": {"farming": 2}})
	inv.money = 16
	await shop._enter()
	shop._open_trade(shop.Page.BUY)
	await process_frame
	click(shop.categories.get_child(1))
	shop.categories.set_subgroup("비료·약제")
	await process_frame
	if not shop.slots.has("bat_guano"):
		check(false, "재배 탭에 상급 비료가 표시되어야 한다")
		game.free()
		return
	click(shop.slots.bat_guano)
	var submit: Button = shop.controls.get_node("%Submit")
	check(shop.selected == "bat_guano" and submit.disabled and shop.controls.get_node("%Status").text == "농사 Lv.3 필요", "농사 Lv.2에서 상급 비료 구매 잠금")
	check(not inv.purchase("bat_guano") and inv.money == 16 and inv.quantity("bat_guano") == 0, "해금 전 자금과 수량 보존")
	inv.progression.restore({"levels": {"farming": 3}})
	await process_frame
	check(inv.progression.level("farming") == 3 and not submit.disabled and not shop.slots.bat_guano.get_node("Locked").visible, "농사 Lv.3 도달 즉시 상급 비료 구매 가능")
	check(inv.unlock_names("farming", 3).has("박쥐똥 비료") and not inv.unlock_names("farming", 3).has("농약 제작법") and not inv.unlock_names("farming", 3).has("스프링클러"), "농사 Lv.3 비료 해금 안내")
	click(submit)
	check(inv.money == 0 and inv.quantity("bat_guano") == 1, "박쥐똥 비료 1개에 16원 결제")
	tap(KEY_ESCAPE)
	await shop._leave()
	var cell: Vector2i = game.grid.bed_rect.get_center()
	game.grid.till(cell)
	inv.assign_slot(0, "bat_guano")
	var player = game.get_node("Farm/Player")
	preload("res://tests/work_fixture.gd").stand_by(player, cell)
	tap(KEY_SPACE)
	player.get_node("Tilling").advance(1.0)
	check(inv.quantity("bat_guano") == 0 and game.grid.rare_chance_percent(cell) == 30, "구매한 상급 비료 시비 완료와 희귀 확률 적용")
	game.free()

func check_delivery_prices() -> void:
	const Order := preload("res://features/greeting/shop_order.gd")
	for season: String in ["spring", "summer", "autumn", "winter"]:
		for rare in range(Order.QUANTITY + 1):
			var inv := preload("res://features/inventory/inventory.gd").new(preload("res://config/initial_inventory.tres"))
			var order := Order.new()
			inv.season_id = season
			order.accepted = true
			var crop: Resource = inv.catalog.spinach_seed.crop
			if rare < Order.QUANTITY:
				inv.add_item(crop.id, Order.QUANTITY - rare, crop.id)
			if rare > 0:
				inv.add_item(crop.rare_id, rare, crop.id)
			var sale := inv.sale_quote(order.basket(inv))
			var paid := inv.fulfill_shop_order(order)
			check(paid == [90, 120, 150, 180][rare] and paid > sale, "%s 첫 납품 희귀 %d개 포함 시 품질별 판매가에 할증" % [season, rare])

func run() -> void:
	check_delivery_prices()
	await check_pea_unlock()
	await check_bat_guano_unlock()
	check_first_day()
	check_starter_field_economy()
	check_first_day("young_radish_seed")
	check_first_day("strawberry_seed")
	root.size = Vector2i(704, 448)
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await create_timer(0.25).timeout
	var grid = scene.grid
	grid.events.draw = func(): return 100
	grid.rarity_rng.seed = 42
	var player = scene.get_node("Farm/Player")
	var shop = scene.get_node("HUD/SeedShop")
	var bag = scene.get_node("HUD/Inventory")
	var work = player.get_node("Tilling")
	var view = scene.get_node("Farm/FarmView")
	var trail: Line2D = scene.get_node("Farm/FarmView/ShopPath")
	var inv = scene.inventory
	var balance: Label = shop.header.get_node("%Funds")
	var purchase_sound: AudioStreamPlayer = shop.get_node("%PurchaseSound")
	var trade_chime: AudioStreamPlayer = shop.get_node("%Chime")
	check(not balance.is_visible_in_tree() and not scene.has_node("HUD/Wallet"), "농장 HUD에 소지금을 표시하지 않는다")
	tap(KEY_I)
	check(bag.panel.visible and not bag.has_node("%Money") and not balance.is_visible_in_tree(), "가방에도 소지금을 표시하지 않는다")
	tap(KEY_I)
	
	check(grid.shop_bounds.has_area() and grid.cell_at(grid.shop_door) == grid.bed_rect.get_center() + grid.layout.shop_door_offset, "주민 마당 동쪽 상점 위치")
	var buildings := 0
	var keepers := 0
	for sprite in view.get_children():
		if sprite is Sprite2D and sprite.texture == preload("res://assets/structures/seed_shop.png"):
			buildings += 1
			check(sprite.is_visible_in_tree() and grid.shop_bounds.is_equal_approx(sprite.transform * sprite.get_rect()), "첨부한 건물이 동쪽 입구와 일치한다")
		if sprite is Sprite2D and sprite.texture == preload("res://assets/npcs/shopkeeper.png"):
			keepers += 1
	check(buildings == 1 and keepers == 1, "상점 건물 한 채와 상점 주인 한 명")
	check(trail.get_point_count() > 3 and trail.points[1] == grid.shop_door and trail.texture != null, "상점 계단·문 앞과 메인 길 사이에 PNG 흙길을 연결한다")
	work.select_cell(player.current_cell + Vector2i.DOWN)
	tap(KEY_SPACE)
	check(not shop.visible and work.is_working(), "밭에서 Space는 농사 작업을 시작한다")
	work.cancel()
	var gate: Vector2 = grid.cell_center(grid.boundary.gate_cell())
	player.position = grid.walk_to(player.position, gate)
	player.position = grid.walk_to(player.position, trail.points[-1])
	check(player.position.is_equal_approx(trail.points[-1]), "밭 입구에서 마을길로 이동한다")
	for i in range(trail.points.size() - 2, 0, -1):
		player.position = grid.walk_to(player.position, trail.points[i])
	check(grid.at_shop_door(player.position), "건물 앞까지 걸어서 접근할 수 있다")
	var blocked: Vector2 = grid.walk_to(player.position, player.position + Vector2.UP * 180)
	check(blocked.y > grid.shop_bounds.position.y + 110 * grid.shop_scale, "문 앞에서 건물을 가로지르지 않는다")
	scene._process(0.0)
	check(scene.get_node("HUD/WorkStatus").text.contains("농장 상점"), "문 앞 조작 안내")
	await capture("seed_shop_map")
	var side := Vector2(grid.shop_bounds.end.x + grid.tile_size, grid.shop_door.y)
	player.position = side + Vector2.RIGHT * grid.tile_size * 2
	tap(KEY_SPACE)
	check(not shop.visible, "대화 범위 밖에서는 상점이 열리지 않는다")
	work.cancel()
	player.position = side
	player.facing = Vector2i.RIGHT
	work.clear_mouse_target()
	scene._process(0.0)
	var room = scene.get_node("HUD/ShopRoom")
	var bell: AudioStreamPlayer = scene.get_node("ShopDoorBell")
	var bell_stream := bell.stream as AudioStreamWAV
	var bell_crossings: Array[bool] = []
	var note_crossing := func():
		if bell.playing:
			bell_crossings.append(room.visible)
	room.visibility_changed.connect(note_crossing)
	check(bell_stream != null and bell_stream.resource_path == "res://assets/audio/shop_door_bell.wav" and bell_stream.loop_mode == AudioStreamWAV.LOOP_DISABLED, "상점 현관의 문종 원본을 한 번만 재생")
	tap(KEY_SPACE)
	check(not shop.visible and not room.visible and not player.interaction_blocked, "건물 옆에서는 대화나 입장 불가")
	check(not bell.playing and bell_crossings.is_empty(), "입장에 실패하면 문종 재생 없음")
	work.cancel()
	player.position = grid.shop_door
	Input.action_press("move_up")
	scene._process(1.0 / 60.0)
	Input.action_release("move_up")
	check(not player.greeting_open and not room.visible and not scene.get_node("HouseEntry").mask.visible, "현관에서 위로 걸어도 Space 없이는 들어가지 않음")
	tap(KEY_SPACE)
	check(player.greeting_open and not shop.visible, "현관을 누르면 대화 대신 실내로 전환")
	await scene.get_node("HouseEntry").finished
	check(room.visible and room.is_physics_processing() and not shop.visible, "남쪽 출입문에서 탐색 시작")
	var ambient: Control = room.get_node("AmbientBubble")
	scene._update_resident_ambient(2.0)
	check(not ambient.visible, "상점에 들어서면 혼잣말을 잠시 기다린다")
	scene._update_resident_ambient(0.6)
	check(ambient.visible and ambient.mouse_filter == Control.MOUSE_FILTER_IGNORE, "혼잣말 말풍선이 입력을 막지 않고 표시된다")
	var first_remark: String = ambient.get_node("Line").text
	check(first_remark in room.AMBIENT_LINES or first_remark == room.AMBIENT_SEASONS[scene.calendar.season_id], "상점 일상과 제철 이야기만 표시")
	scene._update_resident_ambient(5.0)
	check(not ambient.visible, "잠시 뒤 혼잣말 말풍선이 저절로 사라진다")
	check(room.get_node_or_null("Layout/Actors/Workbench") == null and room._can_stand(Vector2(48, 143)), "상점 왼쪽 제작대의 표시와 충돌을 제거한다")
	check(bell_crossings == [true], "상점 안으로 바뀌는 순간 문종 재생")
	for control in ["Controls", "Position", "WorkStatus", "Inventory"]:
		check(not scene.get_node("HUD/" + control).is_visible_in_tree(), "상점 입장 중 HUD 숨김 " + control)
	tap(KEY_SPACE)
	check(not shop.visible, "계산대에서 멀 때에는 대화 불가")
	Input.action_press("move_up")
	for step in 80:
		room._physics_process(1.0 / 60.0)
	Input.action_release("move_up")
	check(room._near_host() and not room._can_stand(room.guest.position + Vector2.UP * 2), "계산대에 다가가고 가구 앞에서 정지")
	room.host._until_action = 0.0
	room._physics_process(0.01)
	check(room.host.is_acting(), "상점 주인이 손님을 기다리며 계산대에서 먼지를 턴다")
	scene._update_resident_ambient(14.0)
	check(ambient.visible and ambient.get_node("Line").text != first_remark, "사장님의 직전 혼잣말은 다시 뽑지 않는다")
	tap(KEY_SPACE)
	check(not room.host.is_acting(), "말을 걸면 먼지 털기를 멈추고 정면을 본다")
	scene._update_resident_ambient(20.0)
	check(not ambient.visible and scene._resident_bubble == null, "말을 걸면 혼잣말과 다음 말풍선 대기를 멈춘다")
	await create_timer(0.8).timeout
	check(shop.get_node("%Speech").text == "처음 뵙네요! 여기서 농사를 시작하셨나요?", "첫 방문 인사")
	check_speech_layout(shop.get_node("%Portrait"), shop.get_node("%GreetingBubble"), shop.get_node("%Speech"))
	# 긴 대사 다음 짧은 대사로 바뀌어도 이전 높이가 남아 글자가 말풍선 테두리에 겹치지 않는다.
	var first_line: String = shop.get_node("%Speech").text
	for locale in ["ko", "en", "ja", "zh_CN"]:
		TranslationServer.set_locale(locale)
		for line in ["직접 기르신 시금치 세 포기만 가져다주실래요? 값은 넉넉히 쳐 드릴게요!", shop.DAILY_LINES[2], "다음에 또 들러 주세요!"]:
			shop._say(tr(line).replace("%s", "나리"), shop.Mood.NEUTRAL)
			await process_frame
			var bubble_rect: Rect2 = shop.get_node("%GreetingBubble").get_global_rect()
			var label: Label = shop.get_node("%Speech")
			check(bubble_rect.grow(-5).encloses(label.get_global_rect()) and label.size.y == label.get_minimum_size().y, "말풍선 크기에 맞춘 대사 높이 · %s · %s" % [locale, line.left(12)])
	TranslationServer.set_locale("ko")
	shop._say(first_line, shop.Mood.SURPRISED)
	await process_frame
	var buy: Button = shop.get_node("%BuyMenu")
	var sell: Button = shop.get_node("%SellMenu")
	var leave: Button = shop.get_node("%Leave")
	var visible_choices := buy.get_parent().get_children().filter(func(choice: Control): return choice.is_visible_in_tree())
	check(buy.size == sell.size and visible_choices == [buy, sell], "일반 상점 대화 하단에는 같은 크기의 구매·판매 선택지만 표시")
	check(not shop.has_node("Dialogue/ChoiceHint") and buy.has_focus(), "선택 안내 없이 구매하기에 키보드 포커스")
	var panel: Control = shop.get_node("%Dialogue")
	check(leave.text == "×" and leave.position.x > panel.size.x - 50 and leave.get_rect().end.y <= 40, "인사 화면 우상단 퇴장 버튼")
	check(buy.has_focus() and buy.get_theme_stylebox("normal") == sell.get_theme_stylebox("normal") and sell.get_theme_stylebox("normal") != leave.get_theme_stylebox("normal"), "구매·판매의 동일한 강조와 보조 나가기 버튼")
	var close_skin := leave.get_theme_stylebox("normal") as StyleBoxTexture
	check(close_skin != null and close_skin.texture == preload("res://assets/ui/nameplate.png") and shop.header.get_node("%Close").get_theme_stylebox("normal") == close_skin, "인사·거래 닫기 버튼에 같은 목조 명패 그래픽 사용")
	check(panel.get_global_rect().end - sell.get_global_rect().end == Vector2(22, 18), "판매하기 행을 양피지 안쪽 하단에 정렬")
	check(buy.position.x == sell.position.x and sell.position.y - buy.get_rect().end.y == 4, "대화 선택지를 세로로 4px 간격으로 정렬")
	check(buy.get_theme_stylebox("normal") is StyleBoxEmpty and buy.get_node("Cursor").visible and not sell.get_node("Cursor").visible, "배경 없이 현재 선택한 구매하기에만 화살표 표시")
	var hover := InputEventMouseMotion.new()
	hover.position = sell.get_global_rect().get_center()
	root.push_input(hover, true)
	check(sell.has_focus() and sell.get_node("Cursor").visible and not buy.get_node("Cursor").visible, "마우스를 올리면 판매하기로 화살표 이동")
	tap(KEY_UP)
	check(buy.has_focus() and not sell.get_node("Cursor").visible, "마우스가 판매하기 위에 있어도 방향키로 구매하기 선택")
	hover.position = Vector2.ZERO
	root.push_input(hover, true)
	await capture("shop_dialogue")
	var foot: Vector2 = player.position
	Input.action_press("move_right")
	player._physics_process(0.2)
	Input.action_release("move_right")
	tap(KEY_I)
	tap(KEY_3)
	check(player.position == foot and not bag.panel.visible and inv.selected_slot == 0, "상점 입력 잠금")
	click(shop.get_node("%SellMenu"))
	check(shop.get_node("%Empty").visible, "빈 판매 목록")
	check(shop.get_node("%EmptyHint").is_visible_in_tree() and shop.get_node("%EmptyIcon").is_visible_in_tree(), "빈 판매 화면의 대사와 픽셀아트")
	await process_frame
	check(not shop.get_node("%Portrait").is_visible_in_tree(), "빈 판매 화면에 초상화 숨김")
	for control in ["Quantity", "SellAll", "Submit", "Total"]:
		check(not shop.controls.get_node("%" + control).is_visible_in_tree(), "빈 판매 화면 거래 조작 숨김 " + control)
	await capture("shop_empty")
	click(shop.get_node("%ReturnToBuy"))
	check(shop.slots.size() == 55 and shop.slots.has("peach_sapling"), "구매 전체에 실물 53종과 제작법 2종 표시")
	shop.categories.select("재배")
	shop.categories.set_subgroup("씨앗·모종")
	var seed_count := 0
	for item in inv.catalog.values():
		if (item.kind == item.Kind.SEED or item.id.ends_with("_sapling")) and shop.CATALOG.offers(item):
			seed_count += 1
	check(inv.money == 0 and shop.slots.size() == seed_count and shop.header.get_node("%Funds").text == "0원", "등록된 씨앗·묘목 전체와 초기 자금")
	await process_frame
	var frame: Rect2 = shop.get_node("%Trade").get_global_rect()
	var header: Rect2 = shop.get_node("%Header").get_global_rect()
	var content: Rect2 = shop.get_node("%Content").get_global_rect()
	var scroll: Rect2 = shop.catalog_view.get_node("%ListScroll").get_global_rect()
	var details: Rect2 = shop.get_node("%Details").get_global_rect()
	check(shop.catalog_view.get_node("%Offers").columns == 1 and root.get_visible_rect().encloses(frame), "화면 안에 들어오는 씨앗 목록")
	var strip: Rect2 = shop.categories.get_global_rect()
	var shelf: Rect2 = shop.get_node("%ListCard").get_global_rect()
	var paper: Rect2 = shop.get_node("%DetailCard").get_global_rect()
	check(frame.grow(-10).encloses(header) and strip.position.y - header.end.y == 7 and content.position.y - strip.end.y == 7, "헤더·분류·본문 사이의 공통 간격")
	check(paper.position.x - shelf.end.x == 10 and shelf.position.x == header.position.x and paper.end.x == header.end.x, "두 카드의 바깥쪽은 헤더 양끝과 정렬하고 사이에 10px 확보")
	check(shelf.encloses(scroll) and paper.encloses(details) and scroll.position.y == details.position.y, "목록과 상세 카드 안쪽 시작점 정렬")
	for id in shop.slots:
		var slot: Button = shop.slots[id]
		shop.catalog_view.get_node("%ListScroll").ensure_control_visible(slot)
		await process_frame
		var locked: bool = not inv.purchase_lock_reason(id).is_empty()
		check(slot.size.y == 32 and absf(slot.size.x - shop.slots.values()[0].size.x) <= 1, "카드 크기 통일 " + id)
		check(slot.tooltip_text == inv.catalog[id].display_name and slot.get_node("Price/Value").text == "%d원" % inv.catalog[id].buy_price, "상품명 툴팁과 단가 " + id)
		check(slot.get_node("Locked").visible == locked and scroll.encloses(slot.get_global_rect()), "잠금 상태와 슬롯 배치 " + id)
		for path in ["Price", "Icon", "Locked/Mark"]:
			check(slot.get_global_rect().encloses(slot.get_node(path).get_global_rect()), "카드 내부에 표시 " + id + "/" + path)
	shop.catalog_view.get_node("%ListScroll").scroll_vertical = 0
	await process_frame
	click(shop.slots["lettuce_seed"])
	check(shop.get_node("%Trade").get_global_rect().get_center().is_equal_approx(root.get_visible_rect().get_center()), "상점 패널 화면 중앙 정렬")
	check(shop.slots["lettuce_seed"].get_node("Price/Value").text == "%d원" % inv.catalog.lettuce_seed.buy_price, "슬롯 바로 아래 구매 단가")
	check(shop.controls.get_node("%Submit").disabled and not inv.purchase("lettuce_seed"), "첫 수입 전에는 씨앗을 구매할 수 없다")
	shop._submit()
	check(not purchase_sound.playing, "거절된 거래에는 구매음이 울리지 않음")
	check(not shop.get_node("%Portrait").is_visible_in_tree() and scroll.end.y == content.end.y - 8, "상품 목록이 대화 영역까지 확장")
	check(shop.controls.get_node("%Status").text == "농사 Lv.2 필요", "Lv.1 상추 잠금 사유")
	var submit_rect: Rect2 = shop.controls.get_node("%Submit").get_global_rect()
	check(shop.detail_view.get_node("%Growth").text == shop.detail_view.growth_time(inv.catalog.lettuce_seed.crop.growth_seconds) and shop.detail_view.get_node("%SeedPrice").text == "%d원" % inv.catalog.lettuce_seed.buy_price and shop.detail_view.get_node("%HarvestPrice").text == "%d원" % inv.catalog.lettuce.sell_price, "상추 재배 시간과 양쪽 거래 단가")
	await capture("seed_shop_ui")
	var list: ScrollContainer = shop.catalog_view.get_node("%ListScroll")
	var bar := list.get_v_scroll_bar()
	var visible_cards := 0
	for slot: Button in shop.slots.values():
		if scroll.encloses(slot.get_global_rect()):
			visible_cards += 1
	check(visible_cards >= 7 and visible_cards < seed_count, "기본 해상도에서 상품 목록 일부 표시 및 스크롤 사용")
	var fixtures: Array[String] = []
	for index in 24:
		var extra: Resource = inv.catalog.spinach_seed.duplicate()
		extra.id = "layout_seed_%d" % index
		extra.buy_price = 4999
		extra.display_name = "아주 긴 이름을 가진 농장 상점 진열 검사용 상추 씨앗 %d" % index
		inv.catalog[extra.id] = extra
		fixtures.append(extra.id)
	shop._refresh()
	await process_frame
	await process_frame
	check(shop.slots.size() == seed_count + fixtures.size() and bar.visible and bar.size.x >= 10, "상품 24종 추가 후 스크롤바 공간 확보")
	var last: Button = shop.slots.values().back()
	for pressed in [true, false]:
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
		wheel.position = shop.slots.values()[0].get_global_rect().get_center()
		wheel.pressed = pressed
		root.push_input(wheel, true)
	check(list.scroll_vertical > 0, "씨앗 카드 위에서 휠로 목록 이동")
	last.grab_focus()
	await process_frame
	await process_frame
	check(scroll.encloses(last.get_global_rect()) and last.get_global_rect().end.x <= bar.global_position.x, "마지막 씨앗과 스크롤바에 포커스로 접근 %s / %s / %s" % [last.get_global_rect(), scroll, bar.global_position])
	click(last)
	check(shop.detail_view.get_node("%DetailName").text == last.tooltip_text, "마지막 씨앗 선택 시 상세에 이름 표시")
	check(details.encloses(shop.detail_view.get_node("%DetailName").get_global_rect()) and shop.controls.get_node("%Submit").get_global_rect() == submit_rect, "긴 이름 줄바꿈과 고정 하단 거래 버튼")
	inv.money = 987654321
	inv.changed.emit()
	click(shop.controls.get_node("%Quantity/%Max"))
	await process_frame
	await process_frame
	check(header.encloses(shop.header.get_node("%Close").get_global_rect()) and header.encloses(shop.header.get_node("%Funds").get_global_rect()), "긴 잔액과 세부 분류를 함께 표시해도 헤더 안에 배치")
	var total_label: Label = shop.controls.get_node("%Total")
	check(shop.amount > 100 and total_label.text.contains(str(shop.amount * 4999)) and not total_label.get_global_rect().intersects(submit_rect) and details.encloses(shop.controls.get_global_rect()), "대량 구매 견적도 상세 열 안에 표시")
	await capture("shop_long_catalog")
	inv.money = 0
	for id in fixtures:
		inv.catalog.erase(id)
	shop._refresh()
	list.scroll_vertical = 0
	await process_frame
	click(shop.slots["young_radish_seed"])
	check(shop.detail_view.get_node("%Growth").text == shop.detail_view.growth_time(inv.catalog.young_radish_seed.crop.growth_seconds) and shop.detail_view.get_node("%SeedPrice").text == "%d원" % inv.catalog.young_radish_seed.buy_price and shop.detail_view.get_node("%HarvestPrice").text == "%d원" % inv.catalog.young_radish.sell_price, "열무의 분·초 및 실제 품목 단가")
	list.ensure_control_visible(shop.slots["pea_seed"])
	await process_frame
	click(shop.slots["pea_seed"])
	check(shop.detail_view.get_node("%Growth").text == shop.detail_view.growth_time(inv.catalog.pea_seed.crop.growth_seconds) and shop.detail_view.get_node("%HarvestTool").has_node("mattock") and shop.detail_view.get_node("%PlantingSeasons").has_node("spring"), "완두콩 성장 시간·필요 도구 표시")
	check(shop.controls.get_node("%Status").text == "농사 Lv.4 필요", "완두콩 선택 시 구매 조건")
	await capture("shop_locked")
	list.ensure_control_visible(shop.slots["cucumber_seed"])
	await process_frame
	click(shop.slots["cucumber_seed"])
	check(shop.slots["cucumber_seed"].get_node("Locked").visible and shop.controls.get_node("%Status").text == "여름에만 판매" and shop.controls.get_node("%Submit").disabled, "봄 상점에서 오이 씨앗은 여름에만 판매 잠금")
	await capture("shop_off_season")
	list.ensure_control_visible(shop.slots["lettuce_seed"])
	await process_frame
	click(shop.slots["lettuce_seed"])
	inv.progression.levels.farming = 2
	# 상추 두 포기의 판매 대금으로 수량 선택과 중복 입력을 검증한다.
	check(inv.add_item("lettuce", 2) and inv.sell({"lettuce": 2}) and inv.money == 2 * inv.catalog.lettuce.sell_price, "일반 상추 두 포기 판매 대금")
	await process_frame
	click(shop.slots["lettuce_seed"])
	click(shop.controls.get_node("%Quantity/%More"))
	check(shop.controls.get_node("%Quantity/%Count").text == "2개" and not shop.controls.get_node("%Submit").disabled, "수량 두 개 선택 후 구매 버튼 활성")
	check(shop.controls.get_node("%Submit").get_global_rect() == submit_rect, "잔액과 수량 변경 후 거래 버튼 고정")
	await capture("shop_buy_ready")
	click(shop.controls.get_node("%Submit"))
	check(purchase_sound.stream.resource_path == "res://assets/audio/buy.wav" and purchase_sound.playing and not trade_chime.playing, "두 개를 한 번에 구매해도 구매음만 재생")
	purchase_sound.stop()
	click(shop.controls.get_node("%Submit"))
	check(not purchase_sound.playing, "이중 클릭으로 차단된 구매는 소리를 다시 재생하지 않음")
	check(inv.money == 2 * (inv.catalog.lettuce.sell_price - inv.catalog.lettuce_seed.buy_price) and inv.quantity("lettuce_seed") == 2, "두 개 구매, 이중 클릭 방지")
	check(balance.is_visible_in_tree() and balance.text == "%d원" % inv.money, "구매 직후 상점 잔액 갱신")
	check(shop.controls.get_node("%Status").text.is_empty() and shop.header.get_node("%CoinEffect").visible, "구매 성공 후 금화 효과")
	inv.progression.levels.farming = 1
	click(shop.categories.get_child(1))
	shop.categories.set_subgroup("비료·약제")
	check(shop.slots.keys() == ["fertilizer", "bone_meal", "bat_guano"], "재배의 비료·약제에 비료만 진열")
	await process_frame
	for id in ["bat_guano", "bone_meal", "fertilizer"]:
		var feed = inv.catalog[id]
		var offer = shop.slots[id]
		click(offer)
		check(shop.detail_view.get_node("%SeedPrice").text == "%d원" % feed.buy_price and shop.detail_view.get_node("%DetailName").text == feed.display_name, "선택한 비료의 이름과 가격")
		var tip: Control = offer._make_custom_tooltip(offer.tooltip_text)
		var words := tip.find_children("*", "Label", true, false).map(func(label): return label.text)
		for word in [feed.display_name, feed.grade, feed.reduction_text(), "%d%%" % feed.rare_percent, "%d원" % feed.buy_price]:
			check(word in words, "비료 카드 툴팁 · " + word)
		var level: int = inv.required_level(id)
		check(("농사 Lv.%d" % level in words) == (level > 1), "잠긴 비료만 필요 숙련도 표시")
		check(not shop.detail_view.get_node("%ReductionFact").visible, "비료는 농기구 전용 행 숨김")
		tip.free()
		if id == "bone_meal":
			await capture("fertilizer_shop")
	check(not shop.detail_view.get_node("%GrowthFact").visible and not shop.detail_view.get_node("%HarvestPriceFact").visible and shop.detail_view.get_node("%SeedPrice").text == "%d원" % inv.catalog.fertilizer.buy_price, "비료에는 성장 시간과 판매가 없이 구매가 표시")
	inv.money = inv.catalog.fertilizer.buy_price - 1
	inv.changed.emit()
	check(shop.controls.get_node("%Submit").disabled and shop.controls.get_node("%Status").text.contains("부족"), "1원 부족 안내")
	check(not inv.purchase("fertilizer"), "잔액 부족 거절")
	inv.money = inv.catalog.fertilizer.buy_price
	check(inv.purchase("fertilizer") and inv.money == 0, "가격과 같은 잔액 허용")
	check(not inv.purchase("watering_can") and not inv.purchase("lettuce_seed", 0), "비판매 도구와 잘못된 수량 거절")
	click(shop.categories.get_child(2))
	var blueprint: Resource = inv.progression.recipes.recipe_mattock
	var card: Button = shop.slots[blueprint.id]
	var recipe_tip: Control = card._make_custom_tooltip(card.tooltip_text)
	var recipe_words := recipe_tip.find_children("*", "Label", true, false).map(func(label): return label.text)
	check(blueprint.product.display_name + " 제작법" in recipe_words and "%d원" % blueprint.price in recipe_words and "%d원" % blueprint.product.buy_price not in recipe_words, "제작법 툴팁은 제작법 이름과 실제 제작법 가격 표시")
	recipe_tip.free()
	tap(KEY_ESCAPE)
	check(shop.page == shop.Page.TALK, "거래 종료 후 선택지")
	click(shop.get_node("%Leave"))
	check(shop.get_node("%Speech").text == "다음에 또 들러 주세요!", "퇴장할 때 존댓말로 배웅")
	await create_timer(0.9).timeout
	check(not shop.visible and room.is_physics_processing() and player.interaction_blocked, "대화를 닫으면 계산대 앞에서 실내 보행 재개")
	check(not bag.quick_bar.is_visible_in_tree() and not balance.is_visible_in_tree(), "실내에 머무는 동안 필드 HUD 숨김")
	click_at(room.host.get_global_transform_with_canvas() * Vector2(0, -48))
	await create_timer(0.8).timeout
	check(shop.get_node("%Speech").text in shop.revisit_lines(), "재방문 인사는 기본 인사나 평소 이야기")
	check(shop.revisit_lines().all(func(line: String) -> bool: return not line.contains("작업대")), "재방문 인사에 작업대 수리 대사가 없음")
	click(shop.get_node("%BuyMenu"))
	click(shop.trade_tabs.get_node("%SellTab"))
	click(shop.trade_tabs.get_node("%BuyTab"))
	check(shop.page == shop.Page.BUY, "거래 취소 없이 구매 탭 전환")
	click(shop.trade_tabs.get_node("%SellTab"))
	inv.add_item("lettuce", 2)
	inv.add_item("spinach", 3)
	inv.assign_slot(1, "spinach")
	check(not inv.sell({"lettuce":1,"spinach":4}) and inv.quantity("lettuce") == 2, "일괄 판매 실패 시 수량 보존")
	check(not inv.sell({"lettuce_seed":1}) and not inv.sell({"lettuce":0}), "씨앗 판매와 0개 판매 거절")
	await process_frame
	check(shop.slots["spinach"].get_node("Price/Value").text == "%d원" % inv.catalog.spinach.sell_price, "판매 슬롯에도 금화 단가 표시")
	check(shop.detail_view.get_node("%SeedPrice").text == "%d원" % inv.catalog.lettuce_seed.buy_price and shop.detail_view.get_node("%HarvestPrice").text == "%d원" % inv.catalog.lettuce.sell_price and shop.detail_view.get_node("%Growth").text == shop.detail_view.growth_time(inv.catalog.lettuce_seed.crop.growth_seconds), "수확물 상세에도 연결된 씨앗 가격과 성장 시간 표시")
	check(shop.detail_view.get_node("%DetailName").text == inv.catalog.lettuce.display_name and shop.detail_view.get_node("%Owned").text == "보유 2개", "판매 상세에 이름과 보유량 유지")
	await capture("shop_sell")
	while Time.get_ticks_msec() <= shop.next_trade_ms:
		await process_frame
	click(shop.controls.get_node("%Submit"))
	check(inv.money == inv.catalog.lettuce.sell_price and inv.quantity("lettuce") == 1 and inv.quantity("spinach") == 3, "선택한 품목만 한 개 판매")
	check(trade_chime.playing and not purchase_sound.playing, "판매 성공에는 금화 소리 재생")
	check(shop.controls.get_node("%Status").text.is_empty(), "판매 성공 후 상태 초기화")
	click(shop.slots.spinach)
	click(shop.controls.get_node("%SellAll"))
	check(shop.selected == "spinach" and shop.detail_view.is_visible_in_tree() and shop.slots.spinach.button_pressed, "전체 판매에서도 선택한 시금치 상세를 유지")
	check(not shop.controls.get_node("%Quantity").is_visible_in_tree() and shop.controls.get_node("%SaleCount").text == "판매 수량  3개" and shop.controls.get_node("%Total").text == "합계   %d원" % (3 * inv.catalog.spinach.sell_price), "선택한 시금치 전량만 견적에 포함")
	check(inv.money == inv.catalog.lettuce.sell_price and inv.quantity("spinach") == 3, "전체 판매 견적은 재고와 잔액 보존")
	click(shop.controls.get_node("%SellAll"))
	check(shop.amount == 1 and shop.controls.get_node("%Submit").text == "판매하기", "전체 판매 취소 시 한 개 판매로 복귀")
	click(shop.controls.get_node("%SellAll"))
	click(shop.slots.lettuce)
	check(shop.amount == 1 and not shop.selling_all and shop.controls.get_node("%Submit").text == "판매하기", "다른 품목을 고르면 전량 선택 해제")
	click(shop.header.get_node("%Close"))
	click(shop.get_node("%SellMenu"))
	await process_frame
	click(shop.slots.spinach)
	click(shop.controls.get_node("%SellAll"))
	check(shop.controls.get_node("%Submit").text == "판매하기", "전체 판매 수량 확인 후 정산")
	while Time.get_ticks_msec() <= shop.next_trade_ms:
		await process_frame
	click(shop.controls.get_node("%Submit"))
	click(shop.controls.get_node("%Submit"))
	check(inv.money == inv.catalog.lettuce.sell_price + 3 * inv.catalog.spinach.sell_price and inv.quantity("spinach") == 0 and inv.slot_item(1) == "" and inv.quantity("lettuce") == 1, "선택한 시금치만 한 번 전량 정산하고 상추 보존")
	check(shop.selected == "lettuce" and not shop.selling_all, "품절 후 다음 품목을 한 개 판매로 표시")
	while Time.get_ticks_msec() <= shop.next_trade_ms:
		await process_frame
	click(shop.controls.get_node("%Submit"))
	check(inv.money == 2 * inv.catalog.lettuce.sell_price + 3 * inv.catalog.spinach.sell_price, "남은 상추 단일 판매 정산")
	check(balance.text == "%d원" % inv.money, "판매 직후 상단 잔액 갱신")
	check(shop.get_node("%Empty").visible, "마지막 수확물 판매 후 빈 목록")
	check(shop.get_node("%EmptyHint").is_visible_in_tree() and not shop.controls.get_node("%Submit").is_visible_in_tree(), "마지막 정산 직후 빈 상태 복구")
	tap(KEY_ESCAPE)
	tap(KEY_ESCAPE)
	await create_timer(0.9).timeout
	check(not shop.visible and room.is_physics_processing(), "Esc로 계산대 대화 마침")
	await preload("res://tests/work_fixture.gd").leave_shop_room(scene)
	check(not room.visible and not player.interaction_blocked and bag.quick_bar.is_visible_in_tree(), "남쪽 문을 걸어 나와 농장 조작과 퀵슬롯 복구")
	check(bell_crossings == [true, false], "계산대 대화와 구분해 상점 현관을 나설 때 문종 재생")
	room.visibility_changed.disconnect(note_crossing)
	# 모든 품종을 등록된 데이터에서 가져와 구매·파종·성장·괭이 수확·판매·재구매한다.
	var cell: Vector2i = grid.bed_rect.get_center()
	player.position = grid.cell_center(cell + Vector2i.UP)
	grid.till(cell)
	inv.add_item("mattock")
	inv.assign_slot(1, "mattock")
	inv.progression.levels.farming = inv.progression.skills.farming.level_cap
	inv.money = 200
	for item in inv.catalog.values():
		if item.crop == null:
			continue
		player.stamina.restore()
		grid.remove_crop(cell) # 반복 수확 작물도 다음 품종의 시험과 분리한다.
		preload("res://tests/work_fixture.gd").advance_to_season(scene, item.crop.seasons[0])
		inv.money = maxi(inv.money, item.buy_price * 2)
		var starting: int = inv.money
		var cultivar: bool = not item.crop.parent_crop.is_empty()
		if cultivar:
			check(not inv.purchase(item.id) and inv.money == starting, "연구 전용 씨앗 구매 차단")
			check(inv.add_item(item.id), item.display_name + " 연구 결과 준비")
		else:
			check(inv.purchase(item.id), item.display_name + " 구매")
		inv.assign_slot(2, item.id)
		inv.select_slot(2)
		work.select_cell(cell)
		check(work.try_start(), "파종 시작")
		work.advance(1.0)
		inv.select_slot(3)
		work.select_cell(cell)
		check(work.try_start() and work.active_action == "water", "물 주기 시작")
		work.advance(1.0)
		grid.rarity_rng.seed = 35 # 첫 눈금 61로 일반 수확 경로 고정
		grid.advance_growth(item.crop.growth_seconds)
		inv.select_slot(1)
		work.select_cell(cell)
		check(work.try_start() and work.active_action == "harvest", "괭이 수확 시작")
		var seconds: float = item.crop.harvest_seconds * 0.375
		player._physics_process(seconds * 0.5)
		check(player.get_node("WorkIndicator/%Meter").value == 0.5, item.display_name + " 괭이 수확 시간의 절반")
		work.advance(seconds * 0.5 - 0.01)
		check(grid.can_harvest(cell), "괭이 수확 완료 직전 보존")
		work.advance(0.011)
		var produce := String(item.crop.id)
		check(inv.quantity(produce) == 1 and not grid.can_harvest(cell), "수확 후 보관")
		if cultivar:
			check(inv.sell({produce: 1}) and not inv.purchase(item.id), "개량종 수확물만 판매")
			check(inv.money == starting + item.crop.produce_sell_price, "개량종 판매 대금")
			continue
		check(inv.sell({produce: 1}) and inv.purchase(item.id), "판매와 재구매")
		check(inv.money == starting + item.crop.produce_sell_price - item.buy_price * 2, "왕복 거래 잔액")
		if item.id != "lettuce_seed":
			inv.consume(item.id, 1)
	check(not inv.purchase("lettuce_seed", inv.available("lettuce_seed") + 1), "인벤토리 전체 공간 초과 거절")
	preload("res://tests/work_fixture.gd").advance_to_season(scene, "spring")
	# 여러 계절을 건너뛴 뒤 농장에 돌아갈 때 주민 방문이 거래·경작 입력을 가로채지 않게 한다.
	scene._visit_gap_remaining = scene.RESIDENT_VISIT_GAP
	await check_hoe_purchase(scene)
	inv.add_item("spinach", 2)
	inv.add_item("pea", 1)
	if shop.page == shop.Page.CLOSED:
		await shop._enter()
	shop._open_trade(shop.Page.SELL)
	shop._select("spinach")
	check(shop.catalog_view.slots["spinach"].get_node("Icon").texture == inv.catalog.spinach.icon, "상점 목록과 가방 그림 일치 · spinach")
	check(shop.detail_view.get_node("%DetailIcon").texture == inv.catalog.spinach.icon, "상점 상세와 가방 그림 일치 · spinach")
	shop.controls.get_node("%SellAll").pressed.emit()
	var quote: int = 2 * inv.catalog.spinach.sell_price
	var funds: int = inv.money
	scene._process(86400.0)
	check(inv.quantity("spinach") == 2 and inv.quantity("pea") == 1, "상점에서 하루가 지나도 수확물 수량 유지")
	check(shop.slots.has("spinach") and shop.slots.has("pea") and shop.selling_all and shop.controls.get_node("%Total").text == "합계   %d원" % quote, "장시간 열린 상점에서 시금치 두 개의 견적 유지")
	while Time.get_ticks_msec() <= shop.next_trade_ms:
		await process_frame
	shop.controls.get_node("%Submit").pressed.emit()
	check(inv.quantity("spinach") == 0 and inv.quantity("pea") == 1 and inv.money == funds + quote, "선택한 시금치 두 개만 견적 그대로 정산")
	await check_crop_bargaining(scene, shop)
	await check_sale_choices(scene, shop)
	# 빈칸이 없는 가방 fixture. 현재 보유 스택은 물건을 더 담을 수 있다.
	if inv.quantity("pea_seed") > 0:
		inv.consume("pea_seed", inv.quantity("pea_seed"))
	inv.money = maxi(inv.money, inv.catalog.pea_seed.buy_price)
	inv.add_item("wood", inv.available("wood"))
	check(not inv.purchase("pea_seed") and inv.can_purchase("lettuce_seed"), "가방 만석의 신규/기존 스택")
	# 하루를 넘긴 뒤 판매하므로 새날 알림과 금화 소리가 함께 재생된다.
	var day_jingle: AudioStreamPlayer = scene.get_node("NewDayJingle")
	for sound: AudioStreamPlayer in [day_jingle, trade_chime]:
		if sound.playing:
			await sound.finished
	scene.queue_free()
	await process_frame
	print("농장 상점 검증 %d개, 실패 %d개" % [checks, failures])
	quit(1 if failures else 0)

func drag_offer(start: Vector2, finish: Vector2) -> void:
	var press := InputEventMouseButton.new()
	press.position = start
	press.button_index = MOUSE_BUTTON_LEFT
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.pressed = true
	root.push_input(press, true)
	var motion := InputEventMouseMotion.new()
	motion.position = finish
	motion.relative = finish - start
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	var release := InputEventMouseButton.new()
	release.position = finish
	release.button_index = MOUSE_BUTTON_LEFT
	root.push_input(release, true)

func check_crop_bargaining(scene: Node, shop: Control) -> void:
	var inv = scene.inventory
	var order := preload("res://features/greeting/shop_order.gd").new()
	order.accepted = true
	inv.add_item("young_radish", 3)
	check(not order.ready_to_deliver(inv) and inv.bargain_crop({"young_radish": 1}).is_empty(), "선물은 첫 주문과 흥정에 쓰지 못함")
	inv.add_item("young_radish", 3, "young_radish")
	check(inv.bargain_crop({"young_radish": 4}).is_empty() and inv.bargain_crop({"wood": 1}).is_empty(), "선물 혼합 수량과 자원은 흥정 불가")
	check(not order.ready_to_deliver(inv), "직접 기른 열무는 시금치 납품에서 제외")
	inv.add_item("spinach", 3)
	check(not order.ready_to_deliver(inv), "선물로 받은 시금치는 납품에서 제외")
	inv.add_item("spinach", 3, "spinach")
	var basket := order.basket(inv)
	var base := order.price(inv, basket)
	check(inv.offer_total(320, 1) == 324 and inv.offer_total(320, 20) == 384, "전체 판매액에 인상률 적용 후 올림")
	check(inv.effective_markup(32, 3) == 1 and inv.effective_markup(base, 10, true) == 6, "올림 가격이 같은 제안은 한 조건으로 판정")
	var original: Dictionary = inv.snapshot()
	var legacy := original.duplicate(true)
	legacy["bargain_day"] = scene.calendar.elapsed_days
	legacy["bargains"] = {"young_radish": 0}
	check(inv.restore_snapshot(legacy) and not inv.snapshot().has("bargains"), "이전 저장의 정산 내역은 보존하고 일일 제한은 해제")
	var default_roll: Callable = inv.bargain_roll
	var starting: int = inv.money
	var income: int = inv.sale_income
	inv.bargain_roll = func(): return 199
	for sample in [[0, 1000], [1, 980], [5, 980], [6, 970], [10, 970], [11, 950], [15, 950], [16, 900], [20, 900]]:
		inv.add_item("spinach", 47, "spinach")
		var actual: int = inv.settle_shop_sale({"spinach": 50}, sample[0])
		check(actual == sample[1] and inv.money == starting + actual and inv.sale_income == income + actual,
			"일반 판매 인상률 %d에서 묶음 차감 후 지급액과 누적 수입 일치" % sample[0])
		check(inv.restore_snapshot(original), "일반 흥정 구간 검증 후 복원")
	check(inv.settle_shop_sale({"young_radish": 1}, 11) == 31, "열무 36원 제안은 최소 인상률 10%로 판정해 1원 차감")
	check(inv.restore_snapshot(original), "소액 흥정 후 복원")
	inv.add_item("red_spinach", 2, "spinach")
	check(inv.settle_shop_sale({"spinach": 1, "red_spinach": 2}, 6) == 97, "일반과 희귀를 합친 100원에 한 번만 3% 차감")
	check(inv.restore_snapshot(original), "희귀 작물 흥정 후 복원")
	var catalog = shop.CATALOG
	var original_cap: int = catalog.max_markup_percent
	catalog.max_markup_percent = 25
	shop._begin_sale({"young_radish": 1}, false)
	var bar_control: HSlider = shop.get_node("%PriceSlider")
	bar_control.value = bar_control.max_value
	check(shop.get_node("%MaxPrice").text == "40원" and shop._offer_price == 40, "최대 인상률 25%에서 열무 32원 → 40원")
	shop._cancel_sale()
	inv.bargain_roll = func(): return 0
	check(inv.settle_shop_sale({"young_radish": 1}, 26) == 0 and inv.settle_shop_sale({"young_radish": 1}, 25) == 40, "화면과 동일한 최고가로 정산하고 초과 제안 차단")
	check(inv.restore_snapshot(original), "인상률 조정 전 판매 수량과 금액 복원")
	catalog.max_markup_percent = 10
	check(inv.settle_shop_sale(basket, 11, order) == 0, "낮춘 상한도 첫 납품에 적용")
	catalog.max_markup_percent = 30
	for roll in [4, 5]:
		inv.bargain_roll = func(): return roll
		check(inv.settle_shop_sale({"young_radish": 3}, 30) == (125 if roll == 4 else 86), "30% 인상에서도 성공 확률 2.5%와 최대 차감률 10% 유지")
		check(inv.restore_snapshot(original), "인상률 상한 검증 후 인벤토리 복원")
	catalog.max_markup_percent = original_cap
	check(inv.settle_shop_sale(basket, 21) == 0 and inv.settle_shop_sale(basket, -1) == 0, "범위를 벗어난 흥정 차단")
	check(inv.settle_shop_sale({"young_radish": 4}, 10) == 0 and inv.money == starting, "선물 섞인 주문 흥정 거부")
	# 첫 납품 90원 → 100원의 최소 인상률은 6%, 성공 경계는 156/200이다.
	inv.bargain_roll = func(): return 189
	check(inv.settle_shop_sale(basket, 1, order) == 95, "첫 납품 최소 인상은 95% 성공 경계에서 95원 정산")
	check(inv.restore_snapshot(original), "최소 인상 검증 후 복원")
	for roll in [156, 155]:
		inv.bargain_roll = func(): return roll
		var paid: int = inv.settle_shop_sale(basket, 10, order, 15 if roll == 156 else -20)
		check(paid == (90 if roll == 156 else 100), "첫 납품은 관계와 반복 보정을 무시하고 78%로 판정")
		check(inv.money == starting + paid and inv.harvested_quantity("spinach") == 0 and inv.quantity("spinach") == 3, "첫 납품 수량과 대금 반영")
		check(inv.paid_request_amount(order.RECEIPT) == paid and inv.settle_shop_sale(basket, 10, order) == 0, "첫 납품 중복 지급 차단")
		check(inv.restore_snapshot(original), "납품 전으로 복원")
	inv.add_item("red_spinach", 1, "spinach")
	check(inv.bargain_crop({"red_spinach": 1}) == "spinach", "직접 기른 희귀 품질도 같은 품종 흥정")
	var slider: HSlider = shop.get_node("%PriceSlider")
	var trade: Button = shop.get_node("%AcceptPrice")
	var cancel: Button = shop.get_node("%CancelSale")
	var total: Label = shop.get_node("%OfferTotal")
	var coin: TextureRect = shop.get_node("%Coin")
	var initial_affinity: int = scene.affinity.score("shopkeeper")
	var expected_score := initial_affinity
	var seen := {}
	var first_day: int = scene.calendar.elapsed_days
	for attempt in 3:
		var accepted := attempt == 1
		var boundary: int = 100 + 10 * (scene.affinity.level("shopkeeper") - 2 - attempt)
		inv.bargain_roll = func(): return boundary - 1 if accepted else boundary
		shop.next_trade_ms = 0
		shop._select("young_radish")
		shop.controls.get_node("%Bargain").pressed.emit()
		await process_frame
		check(shop.page == shop.Page.BARGAIN and slider.is_visible_in_tree() and scene.calendar.elapsed_days == first_day, "같은 날 같은 품종으로 매번 다시 흥정")
		check(scene.life.bargains_today() == attempt and shop.get_node("%Reaction").text == scene.life.bargain_opening(), "정산된 거래 수에 맞춰 시작 대사 표시")
		check(trade.get_parent().get_child_count() == 2 and trade.text == "거래하기" and cancel.text == "취소", "흥정 하단에 거래하기와 취소만 표시")
		check(trade.is_visible_in_tree() and cancel.is_visible_in_tree() and trade.size == cancel.size, "거래하기와 취소의 크기 일치")
		if attempt == 0:
			check(slider.value == 0 and shop.get_node("%AcceptPrice").visible, "시작 가격으로 바로 판매 가능")
			check(not shop.get_node("%Extra").visible and not shop.get_node("%BasePrice").visible, "기본가에서는 총액만 표시")
			check(shop.get_node("%MinPrice").text == "32원" and shop.get_node("%MaxPrice").text == "39원", "바 양 끝에 기본가와 최고 제안가 표시")
			check(slider.tick_count == 8 and slider.max_value == 7, "32원부터 39원까지 서로 다른 금액에 눈금 표시")
			check(shop.get_node("%Reaction").get_parent().size.x < shop.get_node("%BargainChoices").size.x / 2, "짧은 흥정 대사에 맞춘 말풍선")
			var initial_coin := coin.get_global_rect()
			check(initial_coin.position.x - shop.get_node("%CropName").get_global_rect().end.x <= 24, "상품과 제안가 사이에 구분선과 짧은 간격만 유지")
			var bar := slider.get_global_rect()
			var left := Vector2(bar.position.x + 2, bar.get_center().y)
			var right := Vector2(bar.end.x - 2, left.y)
			var initial_y := total.get_global_rect().get_center().y
			click_at(left.lerp(right, 0.25))
			await process_frame
			var price_y := total.get_global_rect().get_center().y
			check(total.get_theme_font_size("font_size") == 16 and absf(coin.get_global_rect().get_center().y - price_y) <= 1.0, "동전과 16px 금액의 세로 중심 정렬")
			check(price_y == initial_y and coin.get_global_rect() == initial_coin and shop.get_node("%Extra").get_global_rect().position.x >= total.get_global_rect().end.x, "상품과 금액 위치를 유지하고 추가 수익은 오른쪽에 표시")
			check(total.text == "34원" and shop.get_node("%Extra").text == "+2원", "가격 바를 클릭하면 총액과 차액 갱신")
			check(trade.text == "거래하기" and not shop.has_node("%Markup") and not shop.has_node("%Steps"), "퍼센트 문구와 조절 버튼 없이 금액만 표시")
			tap(KEY_RIGHT)
			check(shop._offer_price == 35, "오른쪽 방향키로 다음 금액 선택")
			drag_offer(right, left)
			check(shop._offer_price == 32 and shop.get_node("%AcceptPrice").visible, "왼쪽 끝으로 끌면 기본가 복원")
			drag_offer(left, right)
			check(shop._offer_price == 39 and slider.value == slider.max_value, "오른쪽 끝으로 끌면 최고 제안가")
			var faces := {}
			for index in range(int(slider.max_value) + 1):
				slider.value = index
				check(shop._offer_price == 32 + index, "올림 후 같은 가격은 한 칸으로 통합")
				faces[shop.get_node("%Portrait").texture.region.position.x] = true
				check(not shop.get_node("%Reaction").text.contains("%"), "표정과 대사에 확률을 노출하지 않음")
			check(faces.size() == 4, "가격 구간별 표정 네 가지")
			tap(KEY_ESCAPE)
			check(scene.life.bargains_today() == 0, "가격 변경과 취소로 당일 횟수가 늘지 않음")
			check(shop.page == shop.Page.SELL and inv.money == starting and inv.harvested_quantity("young_radish") == 3, "거래 전 취소는 돈과 수량에 영향 없음")
			shop._select("young_radish")
			shop.controls.get_node("%Bargain").pressed.emit()
			await process_frame
		click_at(slider.get_global_rect().get_center())
		await process_frame
		check(shop._offer_price == 36 and inv.money == starting, "가격 조절 중에는 미정산")
		check(shop.get_node("%Receipt").is_visible_in_tree() and shop.get_node("%Receipt").text == "실패 시 31원", "확정 전에 실패 시 실수령액 표시")
		click(trade)
		await process_frame
		var paid := 36 if accepted else 31
		starting += paid
		check(shop.page == shop.Page.BARGAIN_REPLY and shop._offer_price == paid, "흥정 성공과 실패 모두 바로 답변 선택")
		check(not trade.is_visible_in_tree() and not cancel.is_visible_in_tree() and not slider.is_visible_in_tree(), "정산 후 거래·취소·가격 조절 숨김")
		check(shop.get_node("%SaleDone").is_visible_in_tree() and total.text == "%d원" % paid and shop.get_node("%Extra").visible, "실제 지급액과 차액 표시")
		check(shop.get_node("%BasePrice").visible == (not accepted), "차감이 있을 때만 비교용 기본가 표시")
		check(shop.get_node("%Extra").text == ("+4원" if accepted else "-1원"), "성공 시 추가 수익, 실패 시 실제 차감액")
		check(shop.get_node("%Receipt").text == ("흥정 성공" if accepted else "흥정 실패") and shop.get_node("%SaleDone/Check").is_visible_in_tree() == accepted, "흥정 성공에만 체크를 표시하고 거절과 구분")
		check(inv.money == starting and inv.harvested_quantity("young_radish") == 2 - attempt, "한 번 눌러 즉시 정산")
		check(scene.affinity.score("shopkeeper") == expected_score, "성공 여부로 호감도가 바뀌지 않음")
		var reaction: Label = shop.get_node("%Reaction")
		var line := reaction.text
		var lines: Array = shop.SUCCESS_LINES if accepted else shop.REFUSAL_LINES
		check(line in lines and line != seen.get(accepted, ""), "성공·거절별 직전 대사 반복 방지")
		seen[accepted] = line
		shop._fit_dialogue()
		check(reaction.text == line, "같은 흥정 결과를 다시 표시해도 대사 유지")
		var double_click := InputEventMouseButton.new()
		double_click.position = shop.get_node("%ComplaintReply").get_global_rect().get_center()
		double_click.button_index = MOUSE_BUTTON_LEFT
		double_click.pressed = true
		double_click.double_click = true
		root.push_input(double_click, true)
		double_click.pressed = false
		double_click.double_click = false
		root.push_input(double_click, true)
		trade.pressed.emit()
		cancel.pressed.emit()
		check(shop.page == shop.Page.BARGAIN_REPLY and inv.money == starting and inv.harvested_quantity("young_radish") == 2 - attempt, "정산 후 중복 입력과 취소 차단")
		check(scene.life.bargains_today() == attempt + 1, "성공·거절 모두 답변 전 한 번만 기록")
		if accepted:
			await capture("shop_crop_bargain")
		var reply: Button = shop.get_node(["%ThanksReply", "%ComplaintReply", "%NeutralReply"][attempt])
		check(reply.is_visible_in_tree(), "매 거래에서 답변 선택 가능")
		click(reply)
		reply.pressed.emit()
		expected_score += [1, -1, 0][attempt]
		check(shop.page == shop.Page.BARGAIN_FEEDBACK and scene.affinity.score("shopkeeper") == expected_score, "답변당 호감도 한 번만 적용")
		check(scene.affinity.restore(scene.affinity.snapshot()) and scene.affinity.score("shopkeeper") == expected_score, "반복 답변의 호감도 저장 복원")
		await create_timer(1.2).timeout
		check(shop.page == shop.Page.SELL, "답변 후 판매 목록으로 자동 복귀")
	shop._begin_sale({"spinach": 1}, false)
	shop._confirm_sale()
	check(scene.life.bargains_today() == 3, "일반 시금치 기본가 판매는 누적에서 제외")
	shop._begin_sale({"spinach": 2}, false)
	check(shop.get_node("%Reaction").text == "저도 장사는 해야 하는데 말이죠…", "작물 변경 후에도 네 번째 흥정 대사")
	slider.value = 1
	inv.bargain_roll = func(): return 0
	shop._confirm_sale()
	check(scene.life.bargains_today() == 4, "일반 시금치 두 포기 묶음 판매도 흥정 한 번")
	shop.get_node("%ThanksReply").pressed.emit()
	check(scene.affinity.score("shopkeeper") == expected_score, "같은 날 두 번째 감사 답변은 점수 없이 반응만 표시")
	await create_timer(1.2).timeout
	inv.bargain_roll = default_roll
	var affinity = preload("res://features/greeting/affinity.gd").new()
	for answer in ["thanks", "complaint"]:
		for repeat in 5:
			affinity.reply_to_bargain(answer, 0)
		check(affinity.restore(affinity.snapshot(), 0) and affinity.score("shopkeeper") == (1 if answer == "thanks" else -4), "감사 하루 한 번과 불평 매회 반영 후 정상 복원")
	check(affinity.reply_to_bargain("thanks", 0, true) == {"shopkeeper": 1}, "첫 납품 감사는 당일 일반 판매와 독립")
	check(affinity.reply_to_bargain("thanks", 1) == {"shopkeeper": 1} and affinity.reply_to_bargain("neutral", 1).is_empty(), "다음 날 감사 +1, 무난한 인사 0")
	check(not affinity.restore(affinity.snapshot(), 0), "미래 날짜의 감사 기록 거절")
	check(affinity.restore({}) and affinity.score("shopkeeper") == 0, "흥정 답변이 없는 이전 저장 복원")

func check_sale_choices(scene: Node, shop: Control) -> void:
	var inv = scene.inventory
	var before: Dictionary = inv.snapshot()
	var roll: Callable = inv.bargain_roll
	var offer: Button = shop.controls.get_node("%Bargain")
	var sell: Button = shop.controls.get_node("%Submit")
	var funds: int = inv.money
	var attempts: int = scene.life.bargains_today()
	inv.add_item("wood")
	inv.add_item("twig", 3)
	inv.add_item("raspberry_jam", 2)
	inv.add_item("apple_juice")
	inv.add_item("lettuce", 1, "lettuce")
	await process_frame
	check(not inv.can_bargain({"wood": 1}) and not inv.can_bargain({"twig": 1, "apple_juice": 1}), "원목과 혼합 품목은 흥정 제외")
	shop._select("wood")
	check(not offer.visible and sell.visible, "원목은 판매하기만 표시")
	shop._select("lettuce")
	shop.next_trade_ms = 0
	await process_frame
	check(offer.is_visible_in_tree() and offer.text == "흥정하기", "직접 수확분은 판매와 흥정 선택")
	click(sell)
	funds += inv.catalog.lettuce.sell_price
	check(shop.page == shop.Page.SELL and inv.money == funds and scene.life.bargains_today() == attempts, "직접 수확분 기본가 즉시 거래")
	shop._select("twig")
	shop.next_trade_ms = 0
	shop.controls.get_node("%SellAll").pressed.emit()
	await process_frame
	var count: int = inv.quantity("twig")
	check(offer.is_visible_in_tree() and not offer.get_global_rect().intersects(sell.get_global_rect()), "채집물 두 버튼 분리")
	await capture("shop_sell_choices")
	click(offer)
	check(shop.page == shop.Page.BARGAIN and shop._base_price == inv.catalog.twig.sell_price * count, "채집물 전량 견적")
	tap(KEY_ESCAPE)
	check(shop.page == shop.Page.SELL and inv.quantity("twig") == count and inv.money == funds, "채집물 흥정 취소 보존")
	check(inv.can_bargain({"apple_juice": 1}) and not inv.can_bargain({"apple_juice": 2}), "가공 재료는 보유량 이내 흥정")
	shop._select("raspberry_jam")
	await process_frame
	offer.grab_focus()
	tap(KEY_ENTER)
	await process_frame
	check(shop.page == shop.Page.BARGAIN and shop.get_node("%CropIcon").texture == inv.catalog.raspberry_jam.icon, "키보드로 잼 흥정 진입")
	inv.bargain_roll = func(): return 0
	shop.get_node("%PriceSlider").value = 1
	var price: int = shop._offer_price
	shop._confirm_sale()
	check(price > inv.catalog.raspberry_jam.sell_price and inv.money == funds + price and inv.quantity("raspberry_jam") == 1 and scene.life.bargains_today() == attempts + 1, "잼 흥정 성공 한 번 정산")
	shop.get_node("%NeutralReply").pressed.emit()
	await create_timer(1.2).timeout
	inv.bargain_roll = roll
	check(inv.restore_snapshot(before), "판매 선택 검증 후 복원")
