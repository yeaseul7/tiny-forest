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
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("res://assets/previews/" + name + ".png") == OK, "상점 인게임 화면 저장")

func run() -> void:
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await create_timer(0.25).timeout
	var grid = scene.grid
	var player = scene.get_node("Farm/Player")
	var shop = scene.get_node("HUD/SeedShop")
	var bag = scene.get_node("HUD/Inventory")
	var work = player.get_node("Tilling")
	var view = scene.get_node("Farm/FarmView")
	var trail: Line2D = scene.get_node("Farm/FarmView/ShopPath")
	var inv = scene.inventory
	var balance: Label = scene.get_node("%Balance")
	check(balance.is_visible_in_tree() and balance.text == "0원", "시작 화면 상단에 소지금 표시")
	tap(KEY_I)
	check(bag.panel.visible and bag.get_node("%Money").text == "0원" and balance.is_visible_in_tree(), "가방을 열어도 소지금 표시")
	tap(KEY_I)
	
	check(grid.shop_bounds.has_area() and grid.shop_door.x < grid.fence_rect().position.x and grid.shop_door.y > grid.fence_rect().end.y, "남서쪽 상점 위치")
	var building_visible := false
	for sprite in view.get_children():
		if sprite is Sprite2D and sprite.texture == preload("res://assets/structures/farm_shop.png"):
			building_visible = sprite.is_visible_in_tree() and grid.shop_bounds.is_equal_approx(sprite.transform * sprite.get_rect())
	check(building_visible, "승인된 건물 PNG가 남서쪽 위치에 표시된다")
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
	for i in range(100):
		scene._frame_bed(1.0 / 60.0)
	scene._process(0.0)
	check(scene.get_node("HUD/WorkStatus").text.contains("농장 상점"), "문 앞 조작 안내")
	await capture("seed_shop_map")
	tap(KEY_SPACE)
	await process_frame
	check(shop.visible and player.shop_open and not work.is_working(), "문 앞 Space로 상점만 열린다")
	await create_timer(0.8).timeout
	check(shop.get_node("%Speech").text.begins_with("처음 보는"), "첫 방문 인사")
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
	await capture("shop_empty")
	click(shop.get_node("%Close"))
	click(shop.get_node("%BuyMenu"))
	check(inv.money == 0 and shop.slots.size() == 4 and shop.get_node("%Funds").text == "0원", "씨앗 4종과 초기 자금")
	check(shop.get_node("%Submit").disabled and not inv.purchase("lettuce_seed"), "첫 수입 전에는 씨앗을 구매할 수 없다")
	await capture("seed_shop_ui")
	# 첫 수확물 한 개의 판매 대금으로 구매 흐름을 검증한다.
	check(inv.add_item("lettuce") and inv.sell({"lettuce": 1}) and inv.money == 20, "첫 상추 판매로 20원 획득")
	click(shop.get_node("%More"))
	click(shop.get_node("%Submit"))
	click(shop.get_node("%Submit"))
	check(inv.money == 0 and inv.quantity("lettuce_seed") == 7, "두 개 구매, 이중 클릭 방지")
	check(balance.is_visible_in_tree() and balance.text == "0원", "구매 직후 상단 잔액 갱신")
	check(shop.get_node("%Status").text == "정성껏 키워 보렴!" and shop.get_node("%CoinEffect").visible, "구매 인사와 금화 효과")
	click(shop.get_node("%Tabs").get_child(1))
	check(shop.slots.keys() == ["fertilizer"], "비료 탭 자동 분류")
	inv.money = 19
	inv.changed.emit()
	check(shop.get_node("%Submit").disabled and shop.get_node("%Status").text.contains("부족"), "1원 부족 안내")
	check(not inv.purchase("fertilizer"), "잔액 부족 거절")
	inv.money = 20
	check(inv.purchase("fertilizer") and inv.money == 0, "가격과 같은 잔액 허용")
	check(not inv.purchase("hoe") and not inv.purchase("lettuce_seed", 0), "비판매 도구와 잘못된 수량 거절")
	tap(KEY_ESCAPE)
	check(shop.page == shop.Page.TALK, "거래 종료 후 선택지")
	click(shop.get_node("%Leave"))
	await create_timer(0.9).timeout
	check(not shop.visible and not player.interaction_blocked, "퇴장 후 입력 복구")
	tap(KEY_SPACE)
	await create_timer(0.8).timeout
	check(shop.get_node("%Speech").text.begins_with("어서 와"), "재방문 인사")
	click(shop.get_node("%SellMenu"))
	inv.add_item("lettuce", 2)
	inv.add_item("spinach", 3)
	inv.assign_slot(1, "spinach")
	check(not inv.sell({"lettuce":1,"spinach":4}) and inv.quantity("lettuce") == 2, "일괄 판매 실패 시 수량 보존")
	check(not inv.sell({"lettuce_seed":1}) and not inv.sell({"lettuce":0}), "씨앗 판매와 0개 판매 거절")
	await process_frame
	await capture("shop_sell")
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
	tap(KEY_ESCAPE)
	click(shop.get_node("%Leave"))
	await create_timer(0.9).timeout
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
		work.advance(4.0)
		var produce := String(item.crop.id)
		check(inv.quantity(produce) == 1 and not grid.can_harvest(cell), "수확 후 보관")
		check(inv.sell({produce: 1}) and inv.purchase(item.id), "판매와 재구매")
		check(inv.money == starting + item.crop.produce_sell_price - item.buy_price * 2, "왕복 거래 잔액")
	check(not inv.purchase("lettuce_seed", 100), "스택 한도 초과 거절")
	# 빈칸이 없는 가방 fixture. 현재 보유 스택은 물건을 더 담을 수 있다.
	inv.consume("pea_seed", inv.quantity("pea_seed"))
	for i in range(inv._bag.size()):
		if inv._bag[i] == "":
			inv._bag[i] = "occupied_fixture"
	check(not inv.purchase("pea_seed") and inv.can_purchase("lettuce_seed"), "가방 만석의 신규/기존 스택")
	scene.free()
	print("농장 상점 검증 %d개, 실패 %d개" % [checks, failures])
	quit(1 if failures else 0)
