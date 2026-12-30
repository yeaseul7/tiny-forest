extends SceneTree

const MAIN := preload("res://game/main.tscn")
const Fixture := preload("res://tests/work_fixture.gd")
const OUT := "res://assets/previews/field_weeds/"
var game
var grid
var player
var work
var inv
var cell: Vector2i
var ticket := 25
var rolls := 0
var pickups := 0
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func draw_ticket() -> int:
	rolls += 1
	return ticket

func setup() -> void:
	if is_instance_valid(game):
		game.free()
	game = MAIN.instantiate()
	root.add_child(game)
	game.set_process(false)
	grid = game.grid
	grid.weed_draw = draw_ticket
	player = game.get_node("Farm/Player")
	player.set_physics_process(false)
	work = player.get_node("Tilling")
	inv = game.inventory
	cell = grid.bed_rect.get_center()
	rolls = 0
	pickups = 0
	work.weed_collected.connect(func(_cell, icon): pickups += int(icon == inv.catalog.weed.icon))
	grid.till(cell)
	Fixture.stand_by(player, cell)

func space() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_SPACE
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)

func capture(label: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args():
		return
	game._follow_player()
	game.get_node("Farm/Camera2D").force_update_scroll()
	await process_frame
	RenderingServer.force_draw(false)
	check(root.get_texture().get_image().save_png(OUT + label + ".png") == OK, "실행 캡처 " + label)

func growth() -> void:
	for fed in [false, true]:
		for value in [25, 26]:
			setup()
			ticket = value
			grid.plant(cell, "lettuce_seed")
			grid.advance_growth(1000)
			check(rolls == 0, "급수 전 판정 대기")
			grid.water(cell)
			if fed:
				grid.fertilize(cell)
			var speed := 1.0 / 0.9 if fed else 1.0
			var half: float = grid.current_growth_seconds(cell) * 0.5
			grid.advance_growth((half + 6) / speed)
			check(rolls == 1 and grid.has_weed(cell) == (value == 25), "새싹 경계의 25·26 추첨")
			var expected := half + 6.0 * (0.8 if value == 25 else 1.0)
			check(is_equal_approx(grid._growth_elapsed[cell], expected), "큰 틱 도중 발생한 뒤부터 감속")
			var saved: Dictionary = grid.snapshot()
			check(grid.restore_snapshot(saved, inv.catalog), "포기 상태 복원")
			Fixture.advance_to_season(game, "summer")
			grid.advance_growth(2)
			expected += 2 * speed * (0.8 if value == 25 else 1.0)
			check(is_equal_approx(grid._growth_elapsed[cell], expected) and rolls == 1, "계절·복원 후 감속과 추첨 횟수")
			if grid.has_weed(cell):
				var before_xp: int = inv.progression.xp.foraging
				check(grid.collect_weed(cell, inv) and inv.progression.xp.foraging == before_xp + 1, "잡초 입고 시 채집 경험치 한 번 지급")
			grid.advance_growth(2)
			check(is_equal_approx(grid._growth_elapsed[cell], expected + 2 * speed) and grid.is_fertilized(cell) == fed and grid.is_watered(cell), "제거 후 급수·시비와 누적 성장 보존")
			grid.advance_growth(1000)
			grid.harvest(cell)
			grid.water(cell)
			grid.advance_growth(1000)
			check(rolls == 1 and grid.harvest(cell), "상추 두 회차 동안 한 번 추첨")
			grid.plant(cell, "lettuce_seed")
			grid.water(cell)
			grid.advance_growth(1000)
			check(rolls == 2, "같은 칸 새 포기 재판정")

func interaction() -> void:
	setup()
	ticket = 1
	grid.plant(cell, "spinach_seed")
	grid.water(cell)
	grid.advance_growth(1000)
	inv.select_slot(3)
	var selected: String = inv.selected_id()
	var room: int = inv.available("wood")
	inv.add_item("wood", room)
	space()
	check(not work.is_working() and pickups == 0 and not player.get_node("WorkIndicator").visible and player.get_node("HeldItem").visible, "가방 포화 시 장비·대기·게이지 유지")
	inv.remove_item("wood", 50)
	inv.add_item("weed", 49)
	check(inv.available("weed") == 1 and inv.available("twig") == 0, "빈 칸 없이 기존 스택만 여유")
	space()
	check(work.is_working() and work.active_action == "weed_pull" and not player.get_node("HeldItem").visible, "물뿌리개 선택 상태에서 맨손으로 잡초 우선")
	work.advance(0.5)
	work.cancel()
	check(grid.has_weed(cell) and inv.quantity("weed") == 49 and pickups == 0 and player.get_node("HeldItem").visible, "취소 시 잡초·장비 복원")
	space()
	work.advance(0.9)
	inv.add_item("weed")
	work.advance(0.2)
	check(not work.is_working() and grid.has_weed(cell) and pickups == 0, "작업 중 마지막 자리 소진 시 미지급")
	inv.remove_item("weed", 1)
	space()
	space()
	work.advance(0.99)
	check(grid.has_weed(cell) and pickups == 0, "마지막 프레임 완료 전 중복 입력 무시")
	work.advance(0.01)
	work.advance(1)
	check(not grid.has_weed(cell) and grid.can_harvest(cell) and inv.quantity("weed") == 50 and pickups == 1 and inv.selected_id() == selected, "입고·제거·표시 각 1회")
	var popup = game.get_node("Farm/WeedPickup")
	check(popup.get_child_count() == 2 and popup.get_child(0).texture == inv.catalog.weed.icon and popup.get_child(1).text == "+1" and popup.get_child(1).position.x > popup.get_child(0).position.x, "잡초 아이콘 오른쪽에 +1만 표시")
	inv.remove_item("wood", 50)
	space()
	check(work.active_action == "harvest" and work.is_working(), "다음 Space는 수확")
	work.advance(20)
	check(grid.can_plant(cell), "원래 포기 수확")

func no_focus() -> void:
	setup()
	ticket = 1
	grid.plant(cell, "spinach_seed")
	grid.water(cell)
	grid.advance_growth(60)
	inv.select_slot(0)
	work.update_target()
	check(grid.has_weed(cell) and not grid.can_harvest(cell) and work.selected_cell != cell and work.action_hint() != "클릭 / Space · 잡초 뽑기", "자라는 작물의 잡초는 따로 포커스하지 않음")
	space()
	check(work.is_working() and work.active_action == "weed_pull" and work.work_cell == cell, "포커스 없이도 그 땅에서 Space로 잡초 뽑기")
	work.advance(1)
	check(not grid.has_weed(cell) and inv.quantity("weed") == 1, "뽑은 잡초 입고")

func click_crop(offset: Vector2) -> void:
	var point: Vector2 = game.get_node("Farm").get_global_transform_with_canvas() * (grid.cell_center(cell) + offset)
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = point
		click.pressed = pressed
		root.push_input(click, true)

func harvest_in_place() -> void:
	for where in [Vector2i.ZERO, Vector2i.ONE, Vector2i(-1, 1), Vector2i.UP]:
		setup()
		ticket = 1
		grid.plant(cell, "spinach_seed")
		grid.water(cell)
		grid.advance_growth(1000)
		player.position = grid.cell_center(cell + where)
		game._follow_player()
		var before: Vector2 = player.position
		var produce: String = grid.harvest_id(cell)
		click_crop(Vector2(10, 8))
		check(work.is_working() and work.active_action == "weed_pull" and work.work_cell == cell, "잡초 위치 클릭 " + str(where))
		work.advance(1.0)
		check(inv.quantity("weed") == 1 and grid.can_harvest(cell), "작물 보존 후 잡초 입고")
		click_crop(Vector2(-9, -9))
		check(work.is_working() and work.active_action == "harvest" and work.work_cell == cell, "같은 포기의 반대쪽 클릭으로 수확")
		work.advance(10.0)
		check(inv.quantity(produce) == 1 and player.position == before, "이동 없이 한 포기만 수확")
	setup()
	ticket = 1
	grid.plant(cell, "spinach_seed")
	grid.water(cell)
	grid.advance_growth(60)
	player.position = grid.cell_center(cell + Vector2i.UP * 2)
	game._follow_player()
	click_crop(Vector2.ZERO)
	check(not work.is_working() and grid.has_weed(cell), "두 칸 밖의 잡초는 뽑지 않음")
	player.position = grid.cell_center(cell + Vector2i.LEFT)
	game._follow_player()
	click_crop(Vector2.ZERO)
	check(work.is_working() and work.active_action == "weed_pull", "성장 중에도 마우스로 잡초 뽑기")

func direct_recipe() -> void:
	setup()
	ticket = 1
	grid.plant(cell, "spinach_seed")
	grid.water(cell)
	grid.advance_growth(60)
	space()
	work.advance(1)
	var job = game.get_node("HUD/Workbench").job
	check(not job.start("recipe_fertilizer", 1), "덩굴 부족 시 시작 거절")
	var vine: Variant = grid.forage.find_key(inv.catalog.vine)
	check(vine != null and grid.gather(vine, inv), "덩굴 채집 입고")
	var bench = game.get_node("HUD/Workbench")
	bench.open()
	bench.get_node("%Tabs").select("재배")
	bench._select("recipe_fertilizer")
	for id: String in ["weed", "vine"]:
		var row = bench.get_node("%Materials").get_node(id)
		check(row.get_child(0).texture == inv.catalog[id].icon and row.get_node("Count").text == "1 / 1", "제작대 재료 아이콘과 보유량 " + id)
	await capture("workbench")
	bench.close()
	check(job.start("recipe_fertilizer", 1), "직접 뽑은 잡초로 제작대 시작")
	job.advance(1)
	job.cancel()
	check(inv.quantity("weed") == 1 and inv.quantity("vine") == 1 and inv.quantity("fertilizer") == 0, "제작 취소 시 두 재료 보존")
	check(job.start("recipe_fertilizer", 1), "취소 후 다시 제작")
	job.advance(2)
	check(inv.progression.history.count("craft", "fertilizer") == 1 and inv.quantity("weed") == 0 and inv.quantity("vine") == 0 and inv.quantity("fertilizer") == 1, "밭에서 얻은 재료로 비료를 만들고 제작 이력에 기록")

func seasons() -> void:
	setup()
	var shop = game.get_node("HUD/SeedShop")
	shop.show()
	shop.page = shop.Page.TALK
	shop._open_trade(shop.Page.BUY)
	inv.money = 12
	for season: String in ["spring", "summer", "autumn", "winter"]:
		Fixture.advance_to_season(game, season)
		shop.categories.select("재료")
		check(shop.slots.has("weed"), season + " 잡초 진열")
		shop._select("weed")
		var balance: int = inv.money
		check(inv.purchase("weed") and inv.money == balance - 3, season + " 잡초 3원 구매")
	check(inv.quantity("weed") == 4, "사계절 같은 잡초 스택에 합산")
	await capture("shop")

func poses() -> void:
	for direction: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
		setup()
		ticket = 1
		grid.plant(cell, "spinach_seed")
		grid.water(cell)
		grid.advance_growth(grid.current_growth_seconds(cell) * 0.5)
		Fixture.stand_by(player, cell, direction)
		inv.select_slot(3)
		var foot: Vector2 = player.position
		var label: String = {Vector2i.DOWN:"down", Vector2i.UP:"up", Vector2i.LEFT:"left", Vector2i.RIGHT:"right"}[direction]
		if direction == Vector2i.DOWN:
			await capture("sprout")
		space()
		for frame in 6:
			player.refresh_visual()
			var visual = player.get_node("Visual")
			check(visual.animation == StringName("weed_pull_" + label) and visual.frame == frame and foot == player.position and grid.cell_at(player.displayed_foot) == player.occupied_cell(), "방향·프레임·발 위치 " + label)
			await capture(label + "_" + str(frame + 1))
			work.advance(1.0 / 6)
		check(pickups == 1, "방향별 마지막 프레임 지급")
		if direction == Vector2i.DOWN:
			await capture("pickup")

func reopen(path: String) -> Node:
	var scene = MAIN.instantiate()
	scene.save_path = path
	scene.legacy_calendar_path = path + ".calendar"
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	change_scene_to_node(scene)
	await scene_changed
	return scene

func disk_save() -> void:
	var path := "user://test-field-weeds-%d.save" % OS.get_process_id()
	var session := await reopen(path)
	var model = session.grid
	var center: Vector2i = model.bed_rect.get_center()
	var clear := center + Vector2i.LEFT
	var pending := center + Vector2i.RIGHT
	for plot in [center, clear, pending]:
		model.till(plot)
		model.plant(plot, "lettuce_seed")
	model.weed_draw = func(): return 25
	model.water(center)
	model.advance_growth(model.current_growth_seconds(center) * 0.5)
	model.weed_draw = func(): return 26
	model.water(clear)
	model.advance_growth(model.current_growth_seconds(clear) * 0.5)
	model.water(pending)
	session.inventory.progression.learn_recipe("recipe_fertilizer")
	var saved_states: Dictionary = model.weed_states.duplicate()
	var rng_state: int = model.weed_rng.state
	check(session._save_game(), "실제 저장 파일 기록")
	unload_current_scene()
	await process_frame
	session = await reopen(path)
	model = session.grid
	check(model.weed_states == saved_states and model.weed_rng.state == rng_state and model.has_weed(center) and not model.has_weed(clear), "재실행 후 잡초·미발생·판정 대기와 난수 상태 복원")
	check(session.inventory.progression.learned.has("recipe_fertilizer"), "기존 제작법 습득 상태 보존")
	rolls = 0
	ticket = 1
	model.weed_draw = draw_ticket
	var legacy: Dictionary = model.snapshot()
	legacy.erase("weed_rng")
	for plot: Dictionary in legacy.crops:
		plot.erase("weed_state")
	model.advance_growth(1000)
	check(rolls == 1 and model.has_weed(pending) and not model.has_weed(clear), "재실행 후 아직 새싹 전인 포기만 판정")
	check(model.restore_snapshot(legacy, session.inventory.catalog), "잡초 필드가 없는 구버전 저장 복원")
	rolls = 0
	model.advance_growth(1000)
	check(rolls == 1 and model.has_weed(pending) and not model.has_weed(center) and not model.has_weed(clear), "구버전에서 새싹을 지난 포기는 소급 판정 생략")
	unload_current_scene()
	await process_frame
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(path + suffix)

func run() -> void:
	root.size = Vector2i(704, 448)
	if "--capture" in OS.get_cmdline_user_args():
		DirAccess.make_dir_recursive_absolute(OUT)
	growth()
	interaction()
	no_focus()
	harvest_in_place()
	await direct_recipe()
	await seasons()
	await poses()
	game.free()
	await disk_save()
	print("밭 잡초 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
