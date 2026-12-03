extends SceneTree

const Fixture = preload("res://tests/work_fixture.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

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

func capture(name: String) -> void:
	if "--capture" in OS.get_cmdline_user_args():
		await process_frame
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("res://assets/previews/forage_" + name + ".png") == OK, "실행 화면 캡처")

func run() -> void:
	root.size = root.content_scale_size
	var game = load("res://game/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var grid = game.grid
	var inv = game.inventory
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var forage = game.get_node("Farm/Forage")
	var shop = game.get_node("HUD/SeedShop")
	player.set_physics_process(false)
	var count: int = grid.forage.size()
	check(count == grid.layout.forage_limit, "월드 전체 초기 생성 상한")
	var nearby := {}
	for cell: Vector2i in grid.forage:
		var item: Resource = grid.forage[cell]
		check(item.id in ["vine", "twig"] and item.world_texture != item.icon, "두 채집물의 월드·가방 원화 구분")
		check(grid.surface_at(cell) == grid.Surface.GRASS and not grid.at_shop_door(grid.cell_center(cell)) and not grid.tree_feet.has(cell), "농지·흙길·출입문·줄기 제외")
		if grid.home.has_point(cell):
			nearby[item.id] = cell
			check(game.get_node("Farm/FarmView").is_open_meadow(cell), "농장 진입로와 구조물 외부")
	check(nearby.has("vine") and nearby.has("twig"), "농장 주변에서 두 종류를 발견 가능")
	for id in ["vine", "twig"]:
		var before_xp: int = inv.progression.totals.foraging
		var cell: Vector2i = nearby[id]
		Fixture.stand_by(player, cell, Vector2i.RIGHT)
		inv.select_slot(3)
		work.select_cell(cell)
		if id == "vine":
			tap(KEY_SPACE)
			check(not work.is_working() and inv.selected_slot == 3, "도구를 들면 덩굴은 줍지 않는다")
			inv.select_slot(0)
		else:
			check(work.selected_cell == cell and inv.selected_slot == 3, "나뭇가지를 겨냥하는 동안 물뿌리개 선택 유지")
			tap(KEY_SPACE)
			check(work.is_working() and inv.selected_slot == 0 and inv.slot_item(3) == "watering_can", "Space 한 번으로 빈 슬롯 선택 후 나뭇가지 줍기")
			tap(KEY_ESCAPE)
			inv.assign_slot(0, "vine")
			inv.add_item("hoe")
			inv.assign_slot(1, "hoe")
			inv.select_slot(0)
			player.position = grid.cell_center(cell)
			work.clear_mouse_target()
			work.update_target()
			tap(KEY_SPACE)
			check(not work.is_working() and inv.selected_id() == "vine" and grid.forage.has(cell) and "비워" in work.action_hint(), "퀵슬롯이 꽉 차면 선택과 나뭇가지를 보존")
			inv.assign_slot(1, "")
		work.update_target()
		check(work.selected_cell == cell and work.action_hint() == "Space · %s 줍기" % grid.forage[cell].display_name, "채집 대상과 줍기 안내")
		tap(KEY_SPACE)
		if id == "twig":
			check(inv.selected_slot == 1 and inv.slot_item(0) == "vine", "작업 도구가 없는 재료를 든 상태에서도 실제 빈 슬롯으로 전환")
		check(work.is_working() and work.active_action == "gather" and player.get_node("Visual").animation == &"plant_right", "Space로 맨손 줍기 동작 시작")
		check(player.facing != Vector2i.ZERO, "발밑 채집 시 바라보는 방향 보존")
		work.advance(0.5)
		tap(KEY_ESCAPE)
		work.advance(1.0)
		check(grid.forage.has(cell) and inv.quantity(id) == 0, "취소하면 월드와 가방 보존")
		tap(KEY_SPACE)
		work.advance(0.99)
		check(work.is_working() and grid.forage.has(cell) and inv.quantity(id) == 0, "완료 전 변경 없음")
		if id == "vine":
			player.refresh_visual()
			player.get_node("Visual").frame = 3
			await capture("world")
		work.advance(0.02)
		work.advance(1.0)
		check(inv.progression.totals.foraging == before_xp + 3 and inv.progression.totals.logging == 0, "자연 채집 성공 시 독립 3 XP")
		check(not grid.forage.has(cell) and inv.quantity(id) == 1 and inv.bag_index(id) >= 0, "완료 시 정확히 한 개 채집")
	forage.set_process(false)
	check(grid.forage.size() == count - 2, "두 개를 채집하면 월드 개수가 두 개 줄어든다")
	forage._process(grid.layout.forage_respawn_seconds - 1)
	check(grid.forage.size() == count - 2, "재생성 대기 시간 준수")
	var before: Array = grid.forage.keys()
	forage._process(1.0)
	check(grid.forage.size() == count, "상한까지 재생성")
	var regrown := {}
	for cell: Vector2i in grid.forage:
		if not before.has(cell):
			regrown[grid.forage[cell].id] = cell
	for id in ["vine", "twig"]:
		check(regrown.has(id) and regrown[id] != nearby[id], "같은 자원이 새로운 위치에 재생성")
	var full_cell: Vector2i = regrown.vine
	Fixture.stand_by(player, full_cell)
	tap(KEY_SPACE)
	check(work.is_working(), "가방 용량 변경 검증을 위한 시작")
	inv.add_item("vine", inv.available("vine"))
	work.advance(1.0)
	check(grid.forage.has(full_cell) and not work.is_working(), "작업 중 스택이 차도 채집물 보존")
	check(inv.sell({"vine": inv.quantity("vine") - 1}), "판매 테스트용 공간 확보")
	var before_sales: int = inv.money
	var plain := Vector2i.ZERO
	while grid.forage.has(plain) or grid.surface_at(plain) != grid.Surface.GRASS:
		plain.x += 1
	Fixture.stand_by(player, plain)
	tap(KEY_SPACE)
	check(not work.is_working(), "일반 잔디에서 채집 불가")
	inv.add_item("fertilizer", 1)
	inv.add_item("wood", 2)
	inv.add_item("lettuce", 1)
	player.position = grid.shop_door
	tap(KEY_SPACE)
	await create_timer(0.8).timeout
	shop.get_node("%SellMenu").pressed.emit()
	check(shop.slots.size() == 4 and not inv.can_purchase("vine") and not inv.can_purchase("twig"), "수확물과 보유 재료만 판매 목록에 표시")
	shop.slots.twig.pressed.emit()
	await capture("sale")
	check(shop.get_node("%HarvestPrice").text == "%d원" % inv.catalog.twig.sell_price and not shop.get_node("%GrowthFact").visible, "재료의 실제 단가 표시")
	var order := {"lettuce": 1, "wood": 2, "vine": inv.quantity("vine"), "twig": 1}
	var expected := 0
	for id in order:
		expected += order[id] * inv.catalog[id].sell_price
	shop.get_node("%SellAll").pressed.emit()
	check(shop.get_node("%Total").text.contains("%d원" % expected), "혼합 일괄 판매 견적")
	shop.get_node("%Submit").pressed.emit()
	shop.get_node("%Submit").pressed.emit()
	check(inv.money == before_sales + expected and shop.slots.is_empty() and inv.quantity("fertilizer") == 1, "일괄 판매 한 번 정산, 비판매 재고 보존")
	game.free()
	# 씬 해제 후 Dummy 오디오 믹서가 진행 중인 효과음 참조를 정리한다.
	await create_timer(0.15).timeout
	print("자연 채집·자원 판매 검증 %d개, 실패 %d개" % [checks, failures])
	quit(1 if failures else 0)
