extends SceneTree

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func tap(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = pressed
		root.push_input(event, true)

func click(button: Button) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = button.get_global_rect().get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		root.push_input(event, true)

func capture(name: String) -> void:
	if "--capture" in OS.get_cmdline_user_args():
		await process_frame
		RenderingServer.force_draw(false)
		check(root.get_texture().get_image().save_png("res://assets/previews/" + name + ".png") == OK, "상점 인게임 화면 저장")

func check_speech_layout(portrait: TextureRect, bubble: Control, line: Label) -> void:
	var bounds := bubble.get_global_rect()
	var pixels := portrait.texture.get_image()
	var nearby := bounds.grow(4).intersection(portrait.get_global_rect())
	if nearby.has_area():
		var density := Vector2(pixels.get_size()) / portrait.size
		var overlap := Rect2i((nearby.position - portrait.global_position) * density, nearby.size * density)
		check(not pixels.get_region(overlap).get_used_rect().has_area(), "말풍선과 초상화의 불투명 픽셀 사이 여백")
	check(bounds.grow(-5).encloses(line.get_global_rect()), "줄바꿈된 대사가 말풍선 안쪽 여백에 들어간다")

func check_hoe_purchase(scene: Node) -> void:
	var inv = scene.inventory
	var grid = scene.grid
	var player = scene.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var view = scene.get_node("Farm/FarmView")
	var shop = scene.get_node("HUD/SeedShop")
	var bag = scene.get_node("HUD/Inventory")
	var hoe: Resource = inv.catalog.hoe
	player.position = grid.shop_door
	tap(KEY_SPACE)
	await create_timer(0.8).timeout
	click(shop.get_node("%BuyMenu"))
	await process_frame
	click(shop.get_node("%Tabs").get_child(2))
	check(shop.slots.hoe.tooltip_text == hoe.display_name, "농기구 카드에 실제 이름을 연결")
	check(shop.get_node("%DetailSubtitle").text == hoe.tilling_tool.purpose and shop.get_node("%Reduction").text == "50%" and not shop.get_node("%Info").visible, "호미 용도·단축률은 한 번만 표시")
	check(shop.slots.keys() == ["hoe", "axe", "mattock", "felling_axe"] and inv.quantity("hoe") == 0, "농기구에는 호미와 도끼를 진열")
	check(shop.get_node("%Growth").text == hoe.tilling_tool.duration_text() and shop.get_node("%Reach").text == hoe.tilling_tool.range_text() and shop.get_node("%SeedPrice").text == "%d원" % hoe.buy_price, "호미 상세 시간·범위·단가")
	inv.money = hoe.buy_price - 1
	inv.changed.emit()
	check(shop.get_node("%Submit").disabled and not inv.purchase("hoe") and inv.quantity("hoe") == 0, "잔액 부족 시 호미 구매 차단")
	inv.money = hoe.buy_price
	inv.changed.emit()
	await process_frame
	click(shop.slots["hoe"])
	await capture("hoe_shop")
	click(shop.get_node("%Submit"))
	check(inv.money == 0 and inv.quantity("hoe") == 1 and inv.bag_index("hoe") >= 0, "상점 구매로 가방에 한 개 지급")
	inv.money = hoe.buy_price
	inv.changed.emit()
	check(shop.get_node("%Submit").disabled and not inv.purchase("hoe") and inv.money == hoe.buy_price, "보유 중 재구매·중복 차감 차단")
	tap(KEY_ESCAPE)
	tap(KEY_ESCAPE)
	await create_timer(0.9).timeout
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
	check(work.try_start() and view.tillable_cells.is_empty(), "작업 중에는 선택한 대상만 표시")
	work.advance(1.0)
	tap(KEY_ESCAPE)
	work.advance(2.0)
	check(work.progress == 0 and grid.can_till(cell) and cell in view.tillable_cells, "취소 후 땅과 범위 복구")
	check(work.try_start(), "호미 재시작")
	work.advance(1.49)
	check(grid.can_till(cell), "1.5초 직전까지 미경작")
	work.advance(0.01)
	check(not grid.can_till(cell) and work.state == work.State.COMPLETED and cell not in view.tillable_cells, "1.5초 완료 후 한 칸 경작 및 후보 제외")
	for id in ["lettuce", "spinach", "pea", "young_radish"]:
		inv.select_slot(3)
		grid.plant(cell, id + "_seed")
		grid.water(cell)
		grid.advance_growth(120)
		work.select_cell(cell)
		if id == "lettuce":
			inv.select_slot(0)
			work.select_cell(cell)
			check(work.try_start() and work.active_tool == player.bare_hands_tool and inv.selected_slot == 0, "빈 슬롯을 직접 선택하면 등록된 호미가 있어도 맨손 수확")
			work.cancel()
			inv.select_slot(3)
		if id == "pea":
			inv.add_item("wooden_chest")
			inv.assign_slot(0, "wooden_chest")
			inv.select_slot(0)
		work.select_cell(cell)
		var seconds: float = grid.planted_crop(cell).harvest_seconds * 0.5
		var produce_id: String = grid.harvest_id(cell)
		var before: int = inv.quantity(produce_id)
		check(work.action_hint().contains("%.1f초" % seconds) and inv.selected_id() != "hoe", "도구 전환 전에 호미 수확 시간 안내 " + id)
		tap(KEY_SPACE)
		check(work.is_working() and work.active_action == "harvest" and inv.selected_slot == 1 and work.work_animation == &"hoe" and player.get_node("HeldItem").visible, "Space로 호미 슬롯 선택과 수확 시작 " + id)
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
	check(view.tillable_cells.is_empty(), "물뿌리개로 전환하면 경작 범위 제거")

func run() -> void:
	root.size = Vector2i(704, 448)
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await create_timer(0.25).timeout
	var grid = scene.grid
	grid.rarity_rng.seed = 42
	var player = scene.get_node("Farm/Player")
	var shop = scene.get_node("HUD/SeedShop")
	var bag = scene.get_node("HUD/Inventory")
	var work = player.get_node("Tilling")
	var view = scene.get_node("Farm/FarmView")
	var trail: Line2D = scene.get_node("Farm/FarmView/ShopPath")
	var inv = scene.inventory
	var balance: Label = shop.get_node("%Funds")
	check(not balance.is_visible_in_tree() and not scene.has_node("HUD/Wallet"), "농장 HUD에 소지금을 표시하지 않는다")
	tap(KEY_I)
	check(bag.panel.visible and not bag.has_node("%Money") and not balance.is_visible_in_tree(), "가방에도 소지금을 표시하지 않는다")
	tap(KEY_I)
	
	check(grid.shop_bounds.has_area() and grid.shop_door.x < grid.fence_rect().position.x and grid.shop_door.y > grid.fence_rect().end.y, "남서쪽 상점 위치")
	var buildings := 0
	var keepers := 0
	for sprite in view.get_children():
		if sprite is Sprite2D and sprite.texture == preload("res://assets/structures/seed_shop.png"):
			buildings += 1
			check(sprite.is_visible_in_tree() and grid.shop_bounds.is_equal_approx(sprite.transform * sprite.get_rect()), "첨부한 건물이 남서쪽 입구와 일치한다")
		if sprite is Sprite2D and sprite.texture == preload("res://assets/npcs/shopkeeper.png"):
			keepers += 1
	check(buildings == 1 and keepers == 1, "상점 건물 한 채와 할아버지 한 명")
	check(trail.get_point_count() == 2 and trail.texture != null, "상점과 메인 길 사이에 PNG 흙길을 연결한다")
	work.select_cell(player.current_cell + Vector2i.DOWN)
	tap(KEY_SPACE)
	check(not shop.visible and work.is_working(), "밭에서 Space는 농사 작업을 시작한다")
	work.cancel()
	var gate_x: float = grid.cell_center(grid.bed_rect.get_center()).x
	var turn := Vector2(gate_x, grid.shop_door.y)
	player.position = grid.walk_to(player.position, turn)
	check(player.position.is_equal_approx(turn), "밭 입구를 지나 남쪽 길까지 이동한다")
	player.position = grid.walk_to(player.position, grid.shop_door)
	check(grid.at_shop_door(player.position), "건물 앞까지 걸어서 접근할 수 있다")
	var blocked: Vector2 = grid.walk_to(player.position, player.position + Vector2.UP * 180)
	check(blocked.y > grid.shop_bounds.position.y + 110, "문 앞에서 건물을 가로지르지 않는다")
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
	scene._process(0.0)
	check(not shop.visible and scene.get_node("HUD/WorkStatus").text.contains("농장 상점"), "가게 옆에 다가가면 Space 안내 표시")
	tap(KEY_SPACE)
	await process_frame
	check(shop.visible and player.shop_open and not work.is_working(), "가게 옆에서 바깥을 바라봐도 Space 한 번에 대화 시작")
	for control in ["Controls", "Position", "WorkStatus", "Inventory"]:
		check(not scene.get_node("HUD/" + control).is_visible_in_tree(), "상점 입장 중 HUD 숨김 " + control)
	await create_timer(0.8).timeout
	check(shop.get_node("%Speech").text.begins_with("처음 보는"), "첫 방문 인사")
	check_speech_layout(shop.get_node("%Portrait"), shop.get_node("%GreetingBubble"), shop.get_node("%Speech"))
	var buy: Button = shop.get_node("%BuyMenu")
	var sell: Button = shop.get_node("%SellMenu")
	var leave: Button = shop.get_node("%Leave")
	check(buy.size == sell.size and buy.get_parent().get_child_count() == 2, "하단에는 같은 크기의 구매·판매 선택지만 표시")
	var panel: Control = shop.get_node("%Dialogue")
	check(leave.text == "×" and leave.position.x > panel.size.x - 50 and leave.get_rect().end.y <= 40, "인사 화면 우상단 퇴장 버튼")
	check(buy.has_focus() and buy.get_theme_stylebox("normal") == sell.get_theme_stylebox("normal") and sell.get_theme_stylebox("normal") != leave.get_theme_stylebox("normal"), "구매·판매의 동일한 강조와 보조 나가기 버튼")
	var close_skin := leave.get_theme_stylebox("normal") as StyleBoxTexture
	check(close_skin != null and close_skin.texture == preload("res://assets/ui/nameplate.png") and shop.get_node("%Close").get_theme_stylebox("normal") == close_skin, "인사·거래 닫기 버튼에 같은 목조 명패 그래픽 사용")
	check(panel.get_global_rect().end - sell.get_global_rect().end == Vector2(16, 16), "판매하기 버튼을 대화창 오른쪽 하단에 고정")
	check(buy.position.y == sell.position.y and sell.position.x - buy.get_rect().end.x == 6, "하단 선택지를 한 줄에 6px 간격으로 정렬")
	check(buy.get_theme_stylebox("normal") is StyleBoxTexture and buy.self_modulate != sell.self_modulate, "목조 선택지의 공통 테두리와 색상 구분")
	var hover := InputEventMouseMotion.new()
	hover.position = sell.get_global_rect().get_center()
	root.push_input(hover, true)
	check(sell.get_draw_mode() == BaseButton.DRAW_HOVER and sell.get_theme_stylebox("hover") != sell.get_theme_stylebox("normal"), "판매 선택지에 마우스를 올리면 호버 표시")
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
	check(shop.get_node("%Status").text == "작물이나 숲에서 모은 재료를 가져오렴." and shop.get_node("%EmptyIcon").is_visible_in_tree(), "빈 판매 화면의 대사와 픽셀아트")
	await process_frame
	check_speech_layout(shop.get_node("%Mood"), shop.get_node("%TradeBubble"), shop.get_node("%Status"))
	var long_bubble_size: Vector2 = shop.get_node("%TradeBubble").size
	for control in ["Less", "Count", "More", "Max", "SellAll", "Submit", "Total"]:
		check(not shop.get_node("%" + control).is_visible_in_tree(), "빈 판매 화면 거래 조작 숨김 " + control)
	await capture("shop_empty")
	click(shop.get_node("%ReturnToBuy"))
	check(inv.money == 0 and shop.slots.size() == 4 and shop.get_node("%Funds").text == "0원", "씨앗 4종과 초기 자금")
	await process_frame
	var frame: Rect2 = shop.get_node("%Trade").get_global_rect()
	var header: Rect2 = shop.get_node("%Header").get_global_rect()
	var content: Rect2 = shop.get_node("%Content").get_global_rect()
	var scroll: Rect2 = shop.get_node("%ListScroll").get_global_rect()
	var details: Rect2 = shop.get_node("%Details").get_global_rect()
	check(shop.get_node("%Offers").columns == 4 and root.get_visible_rect().encloses(frame), "화면 안에 들어오는 4열 상점")
	check(frame.grow(-16).encloses(header) and content.position.y - header.end.y == 16, "프레임과 헤더 안쪽 여백 및 본문 간격")
	check(details.position.x - scroll.end.x == 16 and scroll.position.x == header.position.x + 4, "목록과 상세 사이 간격 및 목록 기준선")
	for id in shop.slots:
		var slot: Button = shop.slots[id]
		var label: Label = slot.get_node("Name")
		var width := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
		check(label.text == inv.catalog[id].display_name and width <= slot.size.x - 8 and scroll.encloses(slot.get_global_rect()), "상품명 전체와 카드 네 모서리 표시 " + id)
	check(shop.get_node("%Trade").get_global_rect().get_center().is_equal_approx(root.get_visible_rect().get_center()), "상점 패널 화면 중앙 정렬")
	check(shop.slots["lettuce_seed"].get_node("Price/Value").text == "10원", "슬롯 바로 아래 구매 단가")
	check(shop.get_node("%Submit").disabled and not inv.purchase("lettuce_seed"), "첫 수입 전에는 씨앗을 구매할 수 없다")
	check(shop.get_node("%Mood").get_global_rect().position.y > shop.get_node("%ListScroll").get_global_rect().end.y, "상품 목록과 상점 주인 사이 여백")
	check(shop.get_node("%TradeBubble").get_global_rect().end.x < shop.get_node("%Details").get_global_rect().position.x, "대화 영역과 상세 정보 사이 여백")
	check(shop.get_node("%Growth").text == "1분" and shop.get_node("%SeedPrice").text == "10원" and shop.get_node("%HarvestPrice").text == "20원", "상추 재배 시간과 양쪽 거래 단가")
	await capture("seed_shop_ui")
	# 실제 품목 데이터는 그대로 두고 다음 줄의 스크롤과 키보드 접근만 검증한다.
	var extra: Button = shop.OFFER.instantiate()
	shop.get_node("%Offers").add_child(extra)
	await process_frame
	var list: ScrollContainer = shop.get_node("%ListScroll")
	check(extra.position.y > shop.slots["pea_seed"].position.y and list.get_v_scroll_bar().visible, "다섯 번째 슬롯부터 다음 줄로 확장")
	check(shop.slots["pea_seed"].get_global_rect().end.x <= list.get_v_scroll_bar().global_position.x, "스크롤바와 네 번째 상품 카드 사이 여백")
	list.ensure_control_visible(extra)
	check(list.scroll_vertical > 0, "아랫줄 상품을 스크롤로 표시")
	extra.free()
	list.scroll_vertical = 0
	await process_frame
	click(shop.slots["young_radish_seed"])
	check(shop.get_node("%Growth").text == "1분 30초" and shop.get_node("%SeedPrice").text == "15원" and shop.get_node("%HarvestPrice").text == "30원", "열무의 분·초 및 실제 품목 단가")
	click(shop.slots["pea_seed"])
	check(shop.get_node("%Growth").text == "2분" and not shop.get_node("%Info").visible, "완두콩의 분 단위 표시와 빈 설명 생략")
	click(shop.slots["lettuce_seed"])
	# 첫 수확물 한 개의 판매 대금으로 구매 흐름을 검증한다.
	check(inv.add_item("lettuce") and inv.sell({"lettuce": 1}) and inv.money == 20, "첫 상추 판매로 20원 획득")
	await process_frame
	click(shop.slots["lettuce_seed"])
	click(shop.get_node("%More"))
	check(shop.get_node("%Count").text == "2개" and not shop.get_node("%Submit").disabled, "수량 두 개 선택 후 구매 버튼 활성")
	var short_bubble_size: Vector2 = shop.get_node("%TradeBubble").size
	check(short_bubble_size.x < long_bubble_size.x and short_bubble_size.y < long_bubble_size.y, "짧은 대사는 말풍선의 폭과 높이가 함께 줄어든다")
	await capture("shop_buy_ready")
	click(shop.get_node("%Submit"))
	click(shop.get_node("%Submit"))
	check(inv.money == 0 and inv.quantity("lettuce_seed") == 7, "두 개 구매, 이중 클릭 방지")
	check(balance.is_visible_in_tree() and balance.text == "0원", "구매 직후 상점 잔액 갱신")
	check(shop.get_node("%Status").text == "정성껏 키워 보렴!" and shop.get_node("%CoinEffect").visible, "구매 인사와 금화 효과")
	click(shop.get_node("%Tabs").get_child(1))
	check(shop.slots.keys() == ["fertilizer", "bone_meal"], "비료 탭에는 농사 1·2단계 품목만 표시")
	await process_frame
	for id in ["bone_meal", "fertilizer"]:
		var feed = inv.catalog[id]
		var offer = shop.slots[id]
		click(offer)
		check(shop.get_node("%SeedPrice").text == "%d원" % feed.buy_price and shop.get_node("%Info").text == "%s · 성장 시간 %s 단축 · 희귀 %d%%" % [feed.grade, feed.reduction_text(), feed.rare_percent], "선택한 비료의 가격·등급·단축률")
		var tip: Control = offer._make_custom_tooltip(offer.tooltip_text)
		var words := tip.find_children("*", "Label", true, false).map(func(label): return label.text)
		for word in [feed.display_name, feed.grade, feed.reduction_text(), "%d%%" % feed.rare_percent, "%d원" % feed.buy_price]:
			check(word in words, "비료 카드 툴팁 · " + word)
		check(("농사 Lv.2" in words) == (id == "bone_meal"), "잠긴 비료만 필요 숙련도 표시")
		check(not shop.get_node("%ReductionFact").visible, "비료는 농기구 전용 행 숨김")
		tip.free()
		if id == "bone_meal":
			await capture("fertilizer_shop")
	check(not shop.get_node("%GrowthFact").visible and not shop.get_node("%HarvestPriceFact").visible and shop.get_node("%SeedPrice").text == "20원" and shop.get_node("%Info").visible, "비료에는 구매가와 실제 효과만 표시")
	inv.money = 19
	inv.changed.emit()
	check(shop.get_node("%Submit").disabled and shop.get_node("%Status").text.contains("부족"), "1원 부족 안내")
	check(not inv.purchase("fertilizer"), "잔액 부족 거절")
	inv.money = 20
	check(inv.purchase("fertilizer") and inv.money == 0, "가격과 같은 잔액 허용")
	check(not inv.purchase("watering_can") and not inv.purchase("lettuce_seed", 0), "비판매 도구와 잘못된 수량 거절")
	click(shop.get_node("%Tabs").get_child(3))
	var blueprint: Resource = inv.progression.recipes.recipe_mattock
	var card: Button = shop.slots[blueprint.id]
	var recipe_tip: Control = card._make_custom_tooltip(card.tooltip_text)
	var recipe_words := recipe_tip.find_children("*", "Label", true, false).map(func(label): return label.text)
	check(blueprint.product.display_name + " 제작법" in recipe_words and "%d원" % blueprint.price in recipe_words and "%d원" % blueprint.product.buy_price not in recipe_words, "제작법 툴팁은 제작법 이름과 실제 제작법 가격 표시")
	recipe_tip.free()
	tap(KEY_ESCAPE)
	check(shop.page == shop.Page.TALK, "거래 종료 후 선택지")
	click(shop.get_node("%Leave"))
	await create_timer(0.9).timeout
	check(not shop.visible and not player.interaction_blocked, "퇴장 후 입력 복구")
	check(bag.quick_bar.is_visible_in_tree() and scene.get_node("HUD/Controls").is_visible_in_tree() and not balance.is_visible_in_tree(), "퇴장 후 HUD와 퀵슬롯만 복구")
	tap(KEY_SPACE)
	await create_timer(0.8).timeout
	check(shop.get_node("%Speech").text.begins_with("어서 와"), "재방문 인사")
	click(shop.get_node("%BuyMenu"))
	click(shop.get_node("%SellTab"))
	click(shop.get_node("%BuyTab"))
	check(shop.page == shop.Page.BUY, "거래 취소 없이 구매 탭 전환")
	click(shop.get_node("%SellTab"))
	inv.add_item("lettuce", 2)
	inv.add_item("spinach", 3)
	inv.assign_slot(1, "spinach")
	check(not inv.sell({"lettuce":1,"spinach":4}) and inv.quantity("lettuce") == 2, "일괄 판매 실패 시 수량 보존")
	check(not inv.sell({"lettuce_seed":1}) and not inv.sell({"lettuce":0}), "씨앗 판매와 0개 판매 거절")
	await process_frame
	check(shop.slots["spinach"].get_node("Price/Value").text == "20원", "판매 슬롯에도 금화 단가 표시")
	check(shop.get_node("%SeedPrice").text == "10원" and shop.get_node("%HarvestPrice").text == "20원" and shop.get_node("%Growth").text == "1분", "수확물 상세에도 연결된 씨앗 가격과 성장 시간 표시")
	await capture("shop_sell")
	while Time.get_ticks_msec() <= shop.next_trade_ms:
		await process_frame
	click(shop.get_node("%Submit"))
	check(inv.money == 20 and inv.quantity("lettuce") == 1 and inv.quantity("spinach") == 3, "선택한 품목만 한 개 판매")
	check(shop.get_node("%Status").text == "싱싱한 작물이네! 잘 키웠구나.", "판매 인사")
	click(shop.get_node("%SellAll"))
	check(inv.money == 20 and shop.get_node("%Total").text.contains("80원"), "남은 수확물의 전량 판매 미리보기")
	click(shop.get_node("%Close"))
	check(shop.page == shop.Page.TALK and inv.quantity("spinach") == 3, "전체 판매 확정 전 닫으면 대화로 복귀")
	click(shop.get_node("%SellMenu"))
	await process_frame
	click(shop.get_node("%SellAll"))
	check(shop.get_node("%Submit").text == "모두 팔기", "다시 연 거래창에서 전체 판매 선택")
	while Time.get_ticks_msec() <= shop.next_trade_ms:
		await process_frame
	click(shop.get_node("%Submit"))
	check(inv.money == 100 and inv.quantity("spinach") == 0 and inv.slot_item(1) == "", "일괄 정산과 빈 슬롯")
	check(balance.text == "100원", "판매 직후 상단 잔액 갱신")
	check(shop.get_node("%Empty").visible, "마지막 수확물 판매 후 빈 목록")
	check(shop.get_node("%Status").text == "작물이나 숲에서 모은 재료를 가져오렴." and not shop.get_node("%Submit").is_visible_in_tree(), "마지막 정산 직후 빈 상태 복구")
	tap(KEY_ESCAPE)
	tap(KEY_ESCAPE)
	await create_timer(0.9).timeout
	check(not shop.visible and not player.interaction_blocked, "인사 화면 Esc로 퇴장")
	# 네 품종을 등록된 데이터에서 가져와 구매·파종·성장·맨손 수확·판매·재구매한다.
	var cell: Vector2i = grid.bed_rect.get_center()
	player.position = grid.cell_center(cell + Vector2i.UP)
	grid.till(cell)
	for item in inv.catalog.values():
		if item.crop == null:
			continue
		var starting: int = inv.money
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
		grid.advance_growth(item.crop.growth_seconds)
		inv.select_slot(0)
		work.select_cell(cell)
		check(work.try_start() and work.active_action == "harvest", "맨손 수확 시작")
		var seconds: float = {"lettuce": 3.0, "spinach": 3.0, "young_radish": 4.0, "pea": 5.0}[item.crop.id]
		player._physics_process(seconds * 0.5)
		check(player.get_node("WorkIndicator/%Meter").value == 0.5, item.display_name + " 맨손 수확 시간의 절반")
		work.advance(seconds * 0.5 - 0.01)
		check(grid.can_harvest(cell), "맨손 수확 완료 직전 보존")
		work.advance(0.011)
		var produce := String(item.crop.id)
		check(inv.quantity(produce) == 1 and not grid.can_harvest(cell), "수확 후 보관")
		check(inv.sell({produce: 1}) and inv.purchase(item.id), "판매와 재구매")
		check(inv.money == starting + item.crop.produce_sell_price - item.buy_price * 2, "왕복 거래 잔액")
	check(not inv.purchase("lettuce_seed", 100), "스택 한도 초과 거절")
	await check_hoe_purchase(scene)
	inv.add_item("spinach", 2)
	inv.add_item("pea", 1)
	if shop.page == shop.Page.CLOSED:
		await shop._enter()
	shop._open_trade(shop.Page.SELL)
	shop._select("spinach")
	shop._prepare_bulk()
	var order: Dictionary = shop.bulk_order.duplicate()
	var quote: int = inv.sale_quote(order)
	var funds: int = inv.money
	scene._process(86400.0)
	check(inv.quantity("spinach") == 2 and inv.quantity("pea") == 1, "상점에서 하루가 지나도 수확물 수량 유지")
	check(shop.slots.has("spinach") and shop.slots.has("pea") and shop.bulk_order == order, "장시간 열린 상점의 목록과 일괄 견적 유지")
	check(quote > 0 and inv.sell(order) and inv.money == funds + quote, "보관한 수확물을 견적 그대로 정산")
	# 빈칸이 없는 가방 fixture. 현재 보유 스택은 물건을 더 담을 수 있다.
	inv.consume("pea_seed", inv.quantity("pea_seed"))
	inv.add_item("wood", inv.available("wood"))
	check(not inv.purchase("pea_seed") and inv.can_purchase("lettuce_seed"), "가방 만석의 신규/기존 스택")
	scene.free()
	print("농장 상점 검증 %d개, 실패 %d개" % [checks, failures])
	quit(1 if failures else 0)
