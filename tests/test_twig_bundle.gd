extends SceneTree

const MAIN := preload("res://game/main.tscn")
const Fixture := preload("res://tests/work_fixture.gd")
const BUNDLE := "twig_bundle"
const RECIPE := "recipe_twig_bundle"
const CHEST := "recipe_wooden_chest"
var path := ""
var game: Node
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func tap(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = pressed
		root.push_input(event, true)

func click(button: Button) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = button.get_global_rect().get_center()
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)

func open_farm() -> void:
	game = MAIN.instantiate()
	game.save_path = path
	game.legacy_calendar_path = path + ".legacy"
	change_scene_to_node(game)
	await scene_changed
	preload("res://tests/work_fixture.gd").finish_first_greeting(game)
	await process_frame

func check_partial_stacks() -> void:
	var inv = game.inventory.get_script().new(game.settings.inventory_settings)
	var grid = game.grid
	var target: Vector2i = grid.home.position + Vector2i(3, 2)
	inv.add_item(BUNDLE)
	inv.assign_slot(1, BUNDLE)
	inv.select_slot(1)
	check(grid.place_bundle(target, target + Vector2i.LEFT, inv), "회수 경계 검증용 더미 설치")
	inv.add_item("twig", 75)
	inv.assign_slot(0, "twig")
	inv.store.take_at(0, 25)
	inv.add_item("wood", inv.available("wood"))
	inv.sell({"wood": 50})
	check(inv.available("twig") == 100 and inv.quantity("twig") == 50, "퀵슬롯 여유 25 + 가방 묶음 여유 25 + 빈 한 칸 50")
	check(grid.unpack_bundle(target, inv) and inv.quantity("twig") == 150, "기존 두 묶음의 빈자리까지 채워 100개 전부 회수")

func check_chest_shop() -> void:
	var farm := MAIN.instantiate()
	root.add_child(farm)
	var inv = farm.inventory
	var shop = farm.get_node("HUD/SeedShop")
	inv.money = 150
	await shop._enter()
	shop._open_trade(shop.Page.BUY)
	shop.categories.select("설치물")
	shop._select("camp_bed")
	await process_frame
	var buy: Button = shop.find_child("Submit", true, false)
	check(not shop.slots.has("wooden_chest") and not shop.slots.has(RECIPE), "설치물 탭에서 나무 상자와 더미 제작법 제외")
	check(shop.selected == "camp_bed" and not buy.disabled, "간이 침대 구매 가능")
	click(buy)
	check(inv.quantity("camp_bed") == 1 and inv.money == 0, "간이 침대 150원 결제")
	check(not shop.get_node("RecipePopup").visible, "일반 상품은 제작법 팝업을 표시하지 않음")
	preload("res://tests/mission_fixture.gd").foraging(inv.progression)
	shop.categories.select("재료")
	await process_frame
	click(shop.slots[RECIPE])
	check(not inv.progression.learned.has(RECIPE) and not buy.disabled and shop.detail_view.get_node("%SeedPrice").text == "0원", "잔액 0원에서도 더미 제작법을 직접 선택해 습득 가능")
	while Time.get_ticks_msec() < shop.next_trade_ms:
		await process_frame
	click(buy)
	check(inv.progression.learned.has(RECIPE) and inv.progression.learned.has(CHEST) and inv.money == 0, "상점에서 선택한 더미 제작법만 습득")
	var popup = shop.get_node("RecipePopup")
	check(popup.is_visible_in_tree() and popup.get_node("%RecipeReward/Well/Product").texture == inv.catalog.twig_bundle.icon, "무료 제작법도 같은 습득 팝업에 표시")
	tap(KEY_ENTER)
	check(not popup.visible and shop.selected == RECIPE and shop.controls.get_node("%LearnedStatus").is_visible_in_tree(), "Enter로 확인 후 습득한 더미 제작법으로 복귀")
	farm.free()

func capture(label: String) -> void:
	if "--capture" in OS.get_cmdline_user_args():
		await process_frame
		RenderingServer.force_draw(false)
		check(root.get_texture().get_image().save_png(path.get_base_dir().path_join(label + ".png")) == OK, label + " 화면 기록")

func unlock_and_craft() -> void:
	var inv = game.inventory
	var grid = game.grid
	var player = game.get_node("Farm/Player")
	var bench = game.get_node("HUD/Workbench")
	if "--capture" in OS.get_cmdline_user_args():
		tap(KEY_K)
		await capture("mastery")
		tap(KEY_ESCAPE)
	var site: Vector2i = grid.home.position + Vector2i(4, 2)
	player.position = grid.cell_center(site + Vector2i.DOWN)
	player.facing = Vector2i.UP
	Fixture.point_at(game, grid.cell_center(site))
	tap(KEY_5)
	tap(KEY_SPACE)
	check(grid.bench_bounds.has_area(), "시작 제작대 설치")
	tap(KEY_SPACE)
	check(bench.visible, "필드 입력으로 제작대 열기")
	await process_frame
	if not bench.visible:
		return
	bench.get_node("%Tabs").select("재료")
	await process_frame
	click(bench.slots[RECIPE])
	check(bench.get_node("%Status").text.contains("채집 Lv.2") and bench.get_node("%Make").disabled, "Lv.1 제작대에서 무료 해금 조건 확인")
	inv.money = 150
	check(not inv.can_purchase("wooden_chest") and inv.progression.learned.has(CHEST), "Lv.1부터 나무 상자는 제작 전용")
	inv.progression.record_action("gather", "twig")
	check(inv.bag_size() == 18 and not inv.progression.learned.has(RECIPE), "Lv.2 직전")
	preload("res://tests/mission_fixture.gd").foraging(inv.progression)
	check(inv.progression.learned.has(CHEST) and not inv.progression.learned.has(RECIPE) and inv.bag_size() == 24, "Lv.2 승급 직후 가방은 늘고 더미 제작법은 미습득")
	check(not inv.purchase(CHEST) and inv.purchase(RECIPE) and inv.money == 150, "기본 상자 도안은 재구매 불가, 더미 도안은 무료 습득")
	check(inv.add_item("twig", 99) and inv.assign_slot(0, "twig"), "퀵슬롯 50개와 가방 49개")
	check(not bench.job.start(RECIPE, 1) and inv.quantity("twig") == 99, "가지 99개일 때 제작 거절")
	inv.add_item("twig")
	inv.add_item("wood", inv.available("wood"))
	check(inv.store.count_at(0) == 50 and inv.store.count_at(inv.SLOT_COUNT + inv.bag_index("twig")) == 50 and inv.available(BUNDLE) == 0, "소지품 포화 · 가지 50+50")
	click(bench.get_node("%Make"))
	bench.job.advance(0.5)
	click(bench.get_node("%CancelCraft"))
	check(bench.job.recipe_id.is_empty() and inv.quantity("twig") == 100 and inv.quantity(BUNDLE) == 0, "취소 시 가지 보존")
	click(bench.get_node("%Make"))
	check(bench.job.recipe_id == RECIPE and inv.quantity("twig") == 100, "제작 시작 시 재료 보존")
	await capture("craft")
	await create_timer(2.2).timeout
	check(inv.quantity("twig") == 0 and inv.quantity(BUNDLE) == 1 and inv.progression.level("foraging") == 2, "제작 완료 때 100개만 소비하고 한 더미 지급")
	tap(KEY_ESCAPE)
	var bagged: Dictionary = inv.snapshot()
	var copy = inv.get_script().new(game.settings.inventory_settings)
	check(copy.restore_snapshot(bagged) and copy.progression.learned.has_all([CHEST, RECIPE]) and copy.quantity(BUNDLE) == 1, "배운 제작법과 가방 속 더미 저장 복원")
	bagged.progression.recipes.erase(CHEST)
	bagged.progression.recipes.erase(RECIPE)
	check(copy.restore_snapshot(bagged) and copy.progression.learned.has(CHEST) and not copy.progression.learned.has(RECIPE), "이전 저장에 기본 상자 도안만 복원하고 미습득 더미 도안은 보존")
	bagged.progression.levels.foraging = 1
	bagged.progression.levels.installation = 1
	bagged.progression.history.clear()
	bagged.progression.erase("foraging_xp")
	bagged.progression.erase("installation_xp")
	bagged.slots = bagged.slots.slice(0, 4) + bagged.slots.slice(inv.SLOT_COUNT, inv.SLOT_COUNT + 18)
	bagged.erase("quick_slot_count")
	bagged.selected_slot = 0 # 네 칸짜리 예전 저장에는 5번 제작대 슬롯이 없다.
	bagged.slots[4] = {"id": "wooden_chest", "count": 1}
	bagged.progression.recipes.append(CHEST)
	check(copy.restore_snapshot(bagged) and copy.quantity("wooden_chest") == 1 and copy.progression.learned.has(CHEST), "이전 Lv.1 저장의 상자 보유량 보존")
	copy.store.take("wood", copy.quantity("wood"))
	copy.add_item("wood", 6)
	copy.add_item("vine", 2)
	check(copy.craft(CHEST, 1), "이전 저장에서 배운 제작법은 설치 Lv.1에서도 사용 가능")
	var gathering = inv.get_script().new(game.settings.inventory_settings)
	preload("res://tests/mission_fixture.gd").foraging(gathering.progression)
	gathering.progression.record_action("gather", "vine", "", 155)
	gathering.progression.record_action("gather", "pebble", "", 10)
	check(gathering.progression.level("foraging") == 3 and gathering.quantity(BUNDLE) == 0 and not gathering.progression.learned.has(RECIPE), "더미 제작법 습득·제작 없이 채집 Lv.3 도달")

func place() -> void:
	var grid = game.grid
	var inv = game.inventory
	var player = game.get_node("Farm/Player")
	var world = game.get_node("Farm/Chests")
	inv.assign_slot(0, BUNDLE)
	tap(KEY_1)
	player.position = grid.cell_center(grid.bed_rect.get_center())
	player.facing = Vector2i.UP
	Fixture.point_at(game, grid.cell_center(player.occupied_cell() + player.facing))
	world._process(0)
	check(world.preview.visible and world._guide.visible and not world._guide.allowed and world.preview.self_modulate == Color.WHITE, "농지의 붉은 한 칸 바닥 표시")
	tap(KEY_SPACE)
	check(inv.quantity(BUNDLE) == 1 and grid.bundles.is_empty(), "설치 실패 시 소비 없음")
	if "--capture" in OS.get_cmdline_user_args() and not game.get_node("HUD/Notice/Timer").is_stopped():
		await game.get_node("HUD/Notice/Timer").timeout
	player.position = grid.cell_center(grid.bed_rect.end + Vector2i(1, 3))
	player.facing = Vector2i.RIGHT
	var target: Vector2i = player.occupied_cell() + player.facing
	# 월드 생성에 따라 생긴 채집물을 치워 빈 칸에서 설치를 검증한다.
	grid.forage.erase(target)
	game._process(0)
	Fixture.point_at(game, grid.cell_center(target))
	world._process(0)
	check(world._guide.visible and world._guide.allowed and world.preview.self_modulate == Color.WHITE, "빈 칸의 녹색 바닥 표시")
	await capture("placement")
	tap(KEY_SPACE)
	check(grid.bundles.size() == 1 and grid.bundles.has(target) and inv.quantity(BUNDLE) == 0, "Space로 한 개 설치")
	game._process(0)
	check(game.get_node("HUD/WorkStatus").text == "클릭 / Space · 나뭇가지 100개 풀기", "설치 후 회수 안내")
	await capture("bundle")
	# 제작으로 비워진 자리를 채워 회수 공간 부족 상태를 저장한다.
	inv.add_item("wood", inv.available("wood"))
	check(game._save_game(), "설치된 더미와 가방 저장")

func resume_and_unpack() -> void:
	var grid = game.grid
	var inv = game.inventory
	var player = game.get_node("Farm/Player")
	var world = game.get_node("Farm/Chests")
	var target: Vector2i = player.occupied_cell() + player.facing
	check(grid.bundles.size() == 1 and grid.bundles.has(target) and world.bundle_sprites.has(target), "재실행 후 원래 위치의 더미 하나")
	var original: Vector2 = player.position
	player.position = grid.cell_center(Vector2i(3, 3))
	game._process(0)
	check(world.bundle_sprites.is_empty() and grid.bundles.size() == 1, "청크 이탈 시 그림만 제거")
	player.position = original
	game._process(0)
	var drawings: Array = world.get_children().filter(func(node): return node is Sprite2D and node != world.preview and node.texture == world.BUNDLE)
	check(world.bundle_sprites.size() == 1 and world.bundle_sprites.has(target) and drawings.size() == 1, "청크 재방문 시 정확히 하나")
	tap(KEY_SPACE)
	check(grid.bundles.has(target) and inv.quantity("twig") == 0 and game.get_node("HUD/Notice").text.contains("공간"), "공간 부족 시 가지와 더미 보존")
	inv.sell({"wood": 100})
	tap(KEY_SPACE)
	check(grid.bundles.is_empty() and inv.quantity("twig") == 100 and inv.quantity(BUNDLE) == 0 and inv.progression.level("foraging") == 2, "재실행 후 풀기 · 가지 100개, 행동 기록 증가 없음")
	tap(KEY_SPACE)
	check(inv.quantity("twig") == 100, "반복 입력으로 중복 지급 없음")
	print("재실행 후 나뭇가지 ", inv.quantity("twig"), "개 · 설치된 더미 ", grid.bundles.size(), "개")

func run() -> void:
	root.size = Vector2i(704, 448)
	var args := OS.get_cmdline_user_args()
	path = args[1] if args.size() >= 2 else "user://test-bundle-%d.save" % OS.get_process_id()
	if "--resume" not in args:
		await check_chest_shop()
		await open_farm()
		check_partial_stacks()
		await unlock_and_craft()
		if failures == 0:
			await place()
		unload_current_scene()
		await process_frame
	if "--prepare" not in args and failures == 0:
		await open_farm()
		resume_and_unpack()
		await preload("res://tests/work_fixture.gd").finish_scene(game)
	if args.is_empty():
		for suffix in ["", ".bak"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(path + suffix)
	print("가지 더미 검증 %d개 · 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
