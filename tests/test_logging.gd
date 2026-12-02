extends SceneTree

var checks := 0
var failures := 0
var impacts := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	run.call_deferred()

func tap(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = down
		root.push_input(event, true)

func capture(name: String) -> void:
	if "--capture" in OS.get_cmdline_user_args():
		RenderingServer.force_draw(false)
		check(root.get_texture().get_image().save_png("res://assets/previews/" + name + ".png") == OK, "실행 화면 캡처")

func capture_sequence(tree: Node2D) -> void:
	if "--sequence" not in OS.get_cmdline_user_args():
		return
	var directory := OS.get_environment("TF_LOGGING_FRAMES")
	if directory.is_empty():
		return
	for i in 39:
		for frame in 3:
			await process_frame
		RenderingServer.force_draw(false)
		var image := root.get_texture().get_image()
		var foot := tree.get_global_transform_with_canvas().origin
		var display_scale := Vector2(image.get_size()) / root.get_visible_rect().size
		var center := Vector2i(foot * display_scale)
		var area := Rect2i(center - Vector2i(200, 330), Vector2i(560, 400)).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
		image.get_region(area).save_png(directory.path_join("%02d.png" % i))

func check_tooltip(slot: Button) -> void:
	var tip: Control = slot._make_custom_tooltip(slot.tooltip_text)
	var words := tip.find_children("*", "Label", true, false).map(func(label): return label.text)
	for word in ["도끼", "인접한 나무 벌목", "5초", "1칸 거리"]:
		check(word in words, "도끼 툴팁 " + word)
	tip.free()

func run() -> void:
	var game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var player = game.get_node("Farm/Player")
	var grid = game.grid
	var view = game.get_node("Farm/FarmView")
	var work = player.get_node("Tilling")
	var inv = game.inventory
	var shop = game.get_node("HUD/SeedShop")
	var bag = game.get_node("HUD/Inventory")
	var tool = inv.catalog.axe.tilling_tool
	var amount: int = tool.yield_quantity
	var cell: Vector2i = grid.tree_feet.keys()[0]
	var bed_center: Vector2 = grid.cell_center(grid.bed_rect.get_center())
	for candidate: Vector2i in grid.tree_feet:
		if bed_center.distance_to(grid.tree_feet[candidate]) < bed_center.distance_to(grid.tree_feet[cell]):
			cell = candidate
	work.axe_struck.connect(func(_cell, _origin): impacts += 1)

	player.position = grid.shop_door
	tap(KEY_SPACE)
	await create_timer(0.8).timeout
	shop.get_node("%BuyMenu").pressed.emit()
	shop.get_node("%Tabs").get_child(2).pressed.emit()
	shop.slots.axe.pressed.emit()
	check(shop.get_node("%Submit").disabled and not inv.purchase("axe"), "잔액 부족")
	inv.money = 50
	inv.changed.emit()
	await process_frame
	check(shop.get_node("%DetailSubtitle").text == tool.purpose and shop.get_node("%SeedPrice").text == "50원", "농기구 목록과 가격")
	check_tooltip(shop.slots.axe)
	await capture("axe_shop")
	shop.get_node("%Submit").pressed.emit()
	check(inv.money == 0 and inv.quantity("axe") == 1 and inv.bag_index("axe") >= 0, "구매·가방 지급")
	tap(KEY_ESCAPE)
	tap(KEY_ESCAPE)
	await create_timer(0.9).timeout
	if "--sequence" in OS.get_cmdline_user_args():
		var clearing: Vector2 = grid.cell_center(grid.home.position - Vector2i(12, 3))
		for candidate: Vector2i in grid.tree_feet:
			if clearing.distance_to(grid.tree_feet[candidate]) < clearing.distance_to(grid.tree_feet[cell]):
				cell = candidate
	var foot: Vector2 = grid.tree_feet[cell]
	var approach: Vector2 = foot + Vector2.LEFT * grid.tile_size * 0.8
	player.position = approach
	player.refresh_visual()
	await create_timer(0.8).timeout
	check(not work.try_start() and grid.tree_feet.has(cell), "빈손으로 벌목 불가")
	tap(KEY_I)
	await process_frame
	var slot: Button = bag.bag_slots[inv.bag_index("axe")]
	check_tooltip(slot)
	slot.pressed.emit()
	tap(KEY_2)
	tap(KEY_ESCAPE)
	tap(KEY_2)
	check(inv.selected_id() == "axe" and player.get_node("HeldItem").visible, "퀵슬롯 장착·손 도끼")
	player.position = foot + Vector2.LEFT * grid.tile_size * 2
	player.refresh_visual()
	check(not work.try_start(), "먼 거리에서 벌목 불가")
	player.position = approach
	player.facing = Vector2i.RIGHT
	player.refresh_visual()
	check(not grid.walk_to(approach, foot).is_equal_approx(foot), "벌목 전 줄기 충돌")
	tap(KEY_SPACE)
	check(work.is_working() and work.active_action == "chop", "인접한 나무에서 Space 시작")
	work.advance(2.5)
	player.refresh_visual()
	check(is_equal_approx(player.get_node("WorkIndicator/%Meter").value, 0.5) and is_equal_approx(work.progress, 0.5), "5초 작업의 중간 진행률")
	await create_timer(0.43).timeout
	check(impacts > 0 and player.get_node("WorkIndicator").visible and player.get_node("HeldItem")._working, "타격·손 애니메이션·공통 게이지 표시")
	await capture("axe_chop")
	tap(KEY_ESCAPE)
	check(not work.is_working() and work.progress == 0.0 and not player.get_node("WorkIndicator").visible, "ESC 취소와 진행률 초기화")
	work.advance(10)
	check(grid.tree_feet.has(cell) and inv.quantity("wood") == 0, "취소 후 나무와 보상 상태 보존")
	tap(KEY_SPACE)
	work.advance(4.99)
	check(work.is_working() and inv.quantity("wood") == 0, "5초 직전 보상 없음")
	work.advance(0.02)
	work.advance(5)
	check(not grid.tree_feet.has(cell) and inv.quantity("wood") == amount and inv.quantity("axe") == 1, "목재 한 번 획득·도끼 보존")
	check(grid.walk_to(approach, foot).is_equal_approx(foot), "벌목한 위치 통행")
	var fall = view._falling[cell]
	var stump: Sprite2D = fall.get_parent()
	var body: Sprite2D = fall.get_node("Projection/Body")
	var shadow: Sprite2D = fall.get_node("GroundShadow")
	var pivot := body.global_position
	var initial_shadow := shadow.scale
	check(stump.texture == view.FallingTree.STUMP and stump.position == foot and is_zero_approx(stump.rotation), "독립된 그루터기 위치")
	check(pivot.is_equal_approx(foot + Vector2.UP * 8 * grid.tile_size / 32.0), "밑동 회전축")
	capture_sequence(stump)
	await create_timer(0.29).timeout
	var early_angle := absf(body.rotation)
	check(early_angle < 0.2 and not fall.landed, "천천히 기울기 시작")
	await create_timer(0.35).timeout
	check(absf(body.rotation) > early_angle + 0.4 and body.global_position.is_equal_approx(pivot), "고정 회전축에서 낙하 가속")
	check(is_zero_approx(shadow.global_rotation) and shadow.scale.x > initial_shadow.x and shadow.scale.y < initial_shadow.y, "지면 그림자 길이와 폭 변화")
	check(not game.has_node("Farm/WoodPickup"), "착지 전 목재 표시 대기")
	await capture("axe_fall")
	await create_timer(0.23).timeout
	check(fall.landed and fall.get_node("Dust").visible, "착지 충격과 흙먼지")
	check(body.global_position.is_equal_approx(pivot), "착지한 줄기가 밑동에서 미끄러지지 않는다")
	await capture("axe_land")
	await fall.converted
	await process_frame
	check(game.has_node("Farm/WoodPickup") and inv.quantity("wood") == amount, "착지 후 목재 전환과 중복 지급 방지")
	var pickup: Node2D = game.get_node("Farm/WoodPickup")
	var log_icon := pickup.get_child(0) as Sprite2D
	var count := pickup.get_child(1) as Label
	check(is_equal_approx(log_icon.texture.get_width() * log_icon.scale.x, 10.0) and count.text == "+%d" % amount, "10px 통나무와 실제 획득 수량")
	var initial_scale := log_icon.global_scale
	var start_y := pickup.position.y
	await capture("axe_wood")
	await create_timer(0.19).timeout
	check(pickup.position.y < start_y and log_icon.global_scale.is_equal_approx(initial_scale), "통나무가 확대 없이 위로 떠오른다")
	await create_timer(0.65).timeout
	check(is_instance_valid(stump) and not is_instance_valid(fall), "연출 정리 뒤 그루터기 유지")
	check(not view._trees.has(cell) and not work.try_start(), "제거된 나무 재작업 불가")
	var next_cell: Vector2i = grid.tree_feet.keys()[0]
	for candidate: Vector2i in grid.tree_feet:
		if foot.distance_to(grid.tree_feet[candidate]) < foot.distance_to(grid.tree_feet[next_cell]):
			next_cell = candidate
	player.position = grid.tree_feet[next_cell] + Vector2.LEFT * grid.tile_size * 0.8
	player.refresh_visual()
	tap(KEY_SPACE)
	check(work.is_working(), "다른 나무 벌목 시작")
	tap(KEY_1)
	check(not work.is_working() and grid.tree_feet.has(next_cell), "장비 교체 취소")
	inv.add_item("wood", inv.catalog.wood.max_quantity - inv.quantity("wood"))
	tap(KEY_2)
	check(not work.try_start() and grid.tree_feet.has(next_cell), "목재 포화 시 나무 보존")
	game.free()
	print("벌목 검증 %d개, 실패 %d개" % [checks, failures])
	quit(1 if failures else 0)
