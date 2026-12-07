extends "res://tests/test_progression.gd"

const PICK := "recipe_mattock"

func open_bench() -> void:
	player.position = Vector2(grid.bench_bounds.get_center().x, grid.bench_bounds.end.y + 8)
	Fixture.point_at(game, grid.bench_bounds.get_center())
	tap(KEY_SPACE)
	await process_frame

func visit() -> void:
	player.position = grid.shop_door
	Fixture.point_at(game, grid.shop_door)
	tap(KEY_SPACE)
	await create_timer(0.8).timeout
	check(shop.page == shop.Page.TALK and player.shop_open, "상점 문에서 NPC 대화 열기")

func exit_shop() -> void:
	click(shop.get_node("%ExitRequest"))
	await create_timer(0.85).timeout
	check(shop.page == shop.Page.CLOSED and not player.shop_open, "의뢰 대화에서 나가기")

func run() -> void:
	root.size = Vector2i(704, 448)
	game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	grid = game.grid
	inv = game.inventory
	player = game.get_node("Farm/Player")
	bench = game.get_node("HUD/Workbench")
	shop = game.get_node("HUD/SeedShop")
	var progress = inv.progression
	check(not progress.request_recipe(PICK) and not progress.request_recipe("recipe_hoe") and not progress.request_recipe("unknown"), "잠긴 제작법·습득 제작법·없는 ID 거절")
	progress.restore({"levels": {"logging": 2, "farming": 2}})
	install_bench()
	await open_bench()
	check(not bench.slots.has("recipe_felling_axe") and not progress.request_recipe("recipe_felling_axe"), "벌목 Lv.2에서도 이전 도끼 제작법 의뢰 불가")
	var pick_card: Button = bench.slots[PICK]
	var request_button: Button = bench.get_node("%RequestRecipe")
	check(bench.selected != PICK, "미선택 아이템의 의뢰 버튼을 직접 조작")
	click(pick_card)
	check(request_button.is_visible_in_tree() and not request_button.disabled, "상세 영역에서 소지금 없이 의뢰 가능")
	await capture("request_bench")
	click(request_button)
	check(progress.requested_recipe_id == PICK and bench.selected == PICK and not request_button.visible and bench.slots[PICK].get_node("State").text == "의뢰 중", "제작대에서 의뢰 한 건 등록")
	check(not progress.request_recipe(PICK), "중복 의뢰 방지")
	click(bench.slots[PICK])
	click(bench.get_node("%CancelRequest"))
	check(progress.requested_recipe_id.is_empty() and not progress.learned.has(PICK), "제작대에서 습득 전 의뢰 중단")
	click(pick_card)
	request_button.grab_focus()
	tap(KEY_ENTER)
	check(progress.requested_recipe_id == PICK and bench.selected == PICK, "중단 후 다른 카드 버튼에서 키보드로 의뢰 등록")
	click(bench.get_node("%CancelRequest"))
	click(bench.slots[PICK])
	click(request_button)
	tap(KEY_ESCAPE)
	var restored := Inventory.new(INITIAL)
	restored.progression.restore(progress.snapshot())
	check(restored.progression.requested_recipe_id == PICK, "진행 중인 의뢰 복원")
	restored.progression.restore({})
	check(restored.progression.requested_recipe_id.is_empty(), "기존 숙련도 데이터에는 의뢰 없음")

	var price: int = progress.recipes[PICK].price
	inv.money = price - 7
	await visit()
	var speech: Label = shop.get_node("%Speech")
	var missing: Container = shop.get_node("%MissingMaterials")
	check(not missing.is_visible_in_tree(), "돈이 부족할 때는 재료를 표시하지 않음")
	check(speech.text.contains("7원이 더") and not progress.learned.has(PICK) and inv.money == price - 7, "돈 부족 시 정확한 차액 안내와 잔액 보존")
	check(shop.get_node("%Abandon").is_visible_in_tree() and not shop.get_node("%BuyMenu").is_visible_in_tree(), "일반 인사보다 의뢰 선택지 우선")
	click(shop.get_node("%Browse"))
	check(shop.page == shop.Page.BUY and shop.trade_tabs.get_node("%SellTab").is_visible_in_tree(), "의뢰 대화에서 기존 구매·판매 거래로 진입")
	tap(KEY_ESCAPE)
	await exit_shop()
	check(progress.requested_recipe_id == PICK, "나가면 의뢰 유지")
	await visit()
	click(shop.get_node("%Abandon"))
	check(progress.requested_recipe_id.is_empty() and not progress.learned.has(PICK) and inv.money == price - 7, "돈 부족 상태에서 NPC에게 중단하면 결제·습득 없음")
	tap(KEY_ESCAPE)
	await create_timer(0.85).timeout
	await open_bench()
	click(request_button)
	tap(KEY_ESCAPE)
	inv.money = inv.catalog.mattock.buy_price
	check(inv.purchase("mattock") and progress.requested_recipe_id == PICK and not progress.learned.has(PICK), "완성품 직접 구매는 의뢰 제작 완료와 독립")

	inv.money = price + 13
	inv.add_item("wood", 1)
	await visit()
	check(speech.text.contains("괭이 제작법") and not speech.text.contains("목재") and missing.is_visible_in_tree() and missing.get_child_count() == 2, "수령 대사 아래에 부족한 두 재료만 표시")
	for id in ["wood", "vine"]:
		var row = missing.get_node(id)
		check(row.get_child(0).texture == inv.catalog[id].icon and row.get_child(0).size.x >= 40, "품목 원화로 표시하는 큰 재료 아이콘")
		var count: Label = row.get_node("Count")
		check(count.text == ("×4" if id == "wood" else "×2") and count.get_theme_color("font_color") == Color("#973d26"), "실제 부족 수량을 붉은색으로 표시")
	check(missing.get_global_rect().position.y >= shop.get_node("%GreetingBubble").get_global_rect().end.y and missing.get_global_rect().end.y < shop.get_node("%Browse").global_position.y, "아이콘은 말풍선과 선택 버튼 사이에 배치")
	check(inv.money == 13 and progress.learned.has(PICK) and progress.requested_recipe_id == PICK and not inv.purchase(PICK), "정가로 한 번 습득하고 의뢰 유지")
	await capture("request_shop")
	await exit_shop()
	inv.add_item("wood", 4)
	await visit()
	check(inv.money == 13 and missing.is_visible_in_tree() and missing.get_child_count() == 1 and missing.get_node("vine/Count").text == "×2" and not speech.text.contains("여기 있단다"), "재방문 시 재결제·수령 대사 생략, 부족한 재료만 표시")
	await exit_shop()
	inv.add_item("vine", 2)
	await visit()
	check(speech.text.contains("재료가 다 모였네") and not missing.visible and not shop.get_node("%Abandon").visible and shop.get_node("%Browse").is_visible_in_tree() and inv.money == 13, "재료 충족 시 제작대로 안내")
	await exit_shop()
	await open_bench()
	click(bench.slots[PICK])
	check(bench.slots[PICK].get_node("State").text == "의뢰 중" and not bench.get_node("%Make").disabled, "이미 배운 의뢰도 제작 완료 전까지 표시")
	click(bench.get_node("%Make"))
	tap(KEY_ESCAPE)
	bench.job.advance(10)
	check(progress.requested_recipe_id == PICK and inv.quantity("wood") == 5, "제작 취소는 의뢰와 재료 유지")
	inv.add_item("twig", 2)
	check(inv.craft("recipe_hoe", 1) and progress.requested_recipe_id == PICK, "다른 도구를 제작해도 의뢰 유지")
	inv.add_item("vine", 1)
	await open_bench()
	click(bench.get_node("%Make"))
	bench.job.advance(10)
	check(inv.quantity("mattock") == 2 and progress.requested_recipe_id.is_empty() and progress.learned.has(PICK), "의뢰한 제작품의 실제 완료 시에만 의뢰 해제")
	progress.restore({"levels": {"farming": 2}})
	click(pick_card)
	click(request_button)
	tap(KEY_ESCAPE)
	inv.money = int(progress.recipes[PICK].price)
	check(inv.purchase(PICK) and inv.money == 0, "의뢰 중에도 제작법 직접 구매 가능")
	await visit()
	check(shop.get_node("%Abandon").is_visible_in_tree() and not speech.text.contains("원이 더"), "직접 습득하면 재결제 없이 재료 점검")
	click(shop.get_node("%Abandon"))
	check(progress.requested_recipe_id.is_empty() and progress.learned.has(PICK) and inv.money == 0 and shop.get_node("%BuyMenu").is_visible_in_tree(), "상점 의뢰 중단은 학습과 잔액을 보존하고 일반 대화로 복귀")
	game.free()
	print("제작법 의뢰 검증 %d개, 실패 %d개" % [checks, failed])
	quit(int(failed > 0))
