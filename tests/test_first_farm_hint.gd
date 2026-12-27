extends SceneTree

const Fixture := preload("res://tests/work_fixture.gd")
const Hint := preload("res://features/greeting/first_farm_hint.gd")
const MAIN := preload("res://game/main.tscn")
var checks := 0
var failures := 0
var path := OS.get_temp_dir().path_join("first-farm-%d.save" % OS.get_process_id())

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	preload("res://config/farm_weeds.tres").set("chance_percent", 0)
	run.call_deferred()

func open_farm() -> Node:
	var scene = MAIN.instantiate()
	scene.save_path = path
	scene.legacy_calendar_path = path + ".legacy"
	change_scene_to_node(scene)
	await scene_changed
	scene.set_process(false)
	scene.grid.events.draw = func(): return 100
	return scene

func check_other_hints(game: Node) -> void:
	var player = game.get_node("Farm/Player")
	var grid = game.grid
	var inv = game.inventory
	var hint = game.farm_hint
	var key: Label = hint.action_key
	var work = player.get_node("Tilling")
	var empty: Vector2 = grid.cell_center(grid.bed_rect.get_center() + Vector2i.DOWN * 4)
	player.position = empty
	check(not game.get_node("FirstGreeting").shopkeeper_returned, "상점 방문 전에도 제작대 안내 가능")
	var cell: Vector2i = grid.bed_rect.get_center()
	check(grid.till(cell) and grid.plant(cell, "spinach_seed") and grid.water(cell), "첫 포기 성장 시작")
	game._process(0)
	game._process(4.1)
	check(hint.visible and hint.text == Hint.TIPS[Hint.Tip.SLOT], "작물이 자라는 동안 제작대 안내")
	inv.assign_slot(4, "")
	game._process(0)
	check(hint.visible and hint.text == Hint.TIPS[Hint.Tip.SLOT] and not key.visible, "제작대를 가방으로 옮기면 빈 칸을 가리키지 않음")
	inv.assign_slot(4, "workbench")
	inv.swap_quick_slots(4, 5)
	game._process(0)
	var moved_slot: Control = game.get_node("HUD/Inventory").quick_slots[5]
	check(key.self_modulate.a == 0 and key.get_node("Arrow").is_visible_in_tree() and absf(key.get_node("Arrow").get_global_rect().get_center().x - moved_slot.get_global_rect().get_center().x) < 1, "제작대를 옮긴 6번 칸에 화살표만 표시")
	inv.select_slot(5)
	game._process(0)
	check(not key.visible and not hint.visible, "설치 안내와 단축키 안내 중복 방지")
	var placement_hint = game.get_node("HUD/Inventory/%PlacementOverlay/WorkbenchHint")
	check(placement_hint.is_visible_in_tree() and not (hint.field_seen & Hint.Tip.SLOT), "제작대 선택만으로는 설치 안내를 완료하지 않음")
	var site: Vector2i = grid.bed_rect.end + Vector2i.LEFT
	check(grid.place_workbench(site, site + Vector2i.DOWN, inv), "제작대 설치")
	inv.select_slot(0)
	Fixture.stand_by(player, site, Vector2i.UP)
	game._process(0)
	check(not placement_hint.visible and hint.field_seen & Hint.Tip.SLOT, "첫 설치 후 배치 안내 종료")
	check(key.visible and key.text == "Space" and hint.text == Hint.TIPS[Hint.Tip.AXE] % [2, 2], "두 칸 제작대 열기 안내")
	check(hint.seen == (Hint.Step.PLANTED | Hint.Step.WATERED), "별도 안내가 첫 농사 진행에 영향 없음")
	var twig: Vector2i = grid.forage.find_key(inv.catalog.twig)
	Fixture.stand_by(player, twig, Vector2i.RIGHT)
	game._process(0)
	check(key.visible and key.text == "Space" and hint.text == Hint.TIPS[Hint.Tip.TWIG], "가지 줍기 대상과 Space 표시")
	game._process(Hint.DURATION + 0.1)
	check(hint.visible and key.visible and not (hint.field_seen & Hint.Tip.TWIG), "기다려도 줍기 안내 유지")
	Fixture._use(game)
	work.advance(0.25)
	check(work.is_working(), "첫 나뭇가지 줍기 시작")
	work.cancel()
	game._process(0)
	check(hint.visible and key.visible and hint.text == Hint.TIPS[Hint.Tip.TWIG] and not (hint.field_seen & Hint.Tip.TWIG), "줍기 취소 후 같은 자리에서 다시 안내")
	Fixture._use(game)
	work.advance(8)
	check(grid.forage.get(twig) == null and hint.field_seen & Hint.Tip.TWIG and not hint.visible, "나뭇가지 획득 성공 시에만 안내 종료")
	check(hint.pending & Hint.Tip.BAG != 0, "첫 채집 후 가방 안내 대기")
	var pebble: Vector2i = grid.forage.find_key(inv.catalog.pebble)
	Fixture.stand_by(player, pebble, Vector2i.RIGHT)
	game._process(0)
	check(key.visible and hint.text == Hint.TIPS[Hint.Tip.STONE] and hint.pending & Hint.Tip.BAG != 0, "돌멩이 조작이 가방보다 우선")
	game._show_level("foraging", 2)
	player.position = empty
	work.clear_mouse_target()
	game._process(0)
	check(key.visible and key.text == "K" and hint.text == Hint.TIPS[Hint.Tip.SKILL], "승급과 가방 안내를 하나씩 표시")
	game._process(4.1)
	check(hint.visible and key.text == "K" and hint.pending & Hint.Tip.SKILL, "시간이 지나도 숙련도 안내 대기")
	var ui = game.get_node("HUD/Inventory")
	ui._set_modal(ui.skills_panel)
	game._process(0)
	check(not hint.visible and hint.field_seen & Hint.Tip.SKILL, "숙련도 창을 열어야 완료")
	ui.set_inventory_open(false)
	game._process(0)
	check(key.visible and key.text == "I" and hint.text == Hint.TIPS[Hint.Tip.BAG], "승급 안내가 끝나면 실제 가방 단축키 표시")
	game._process(5)
	check(hint.visible and hint.pending & Hint.Tip.BAG, "가방을 열기 전까지 유지")
	ui.set_inventory_open(true)
	game._process(0)
	check(not hint.visible and not key.visible and hint.field_seen & Hint.Tip.BAG, "가방을 열면 완료")
	game.get_node("HUD/Inventory").set_inventory_open(false)
	Fixture.stand_by(player, pebble, Vector2i.RIGHT)
	game._process(0)
	check(key.visible and hint.text == Hint.TIPS[Hint.Tip.STONE] and not (hint.field_seen & Hint.Tip.STONE), "지나치고 가방을 열어도 미수집 돌멩이는 다시 안내")
	# 이전 버전에서 문구만 보고 두 가지 모두 완료로 저장한 경우.
	var legacy = Hint.new()
	legacy.restore({"field_hints": hint.field_seen | Hint.Tip.STONE | Hint.Tip.SHAKE | Hint.Tip.CHOP | Hint.Tip.WEED | Hint.Tip.CRAFT}, inv.progression.history)
	check(legacy.field_seen == (Hint.Tip.SLOT | Hint.Tip.TWIG), "구버전에서 실제로 완료한 작업만 복원")
	check(legacy.pending == (Hint.Tip.SKILL | Hint.Tip.BAG), "기존 단축키 안내 복구")
	legacy.free()
	check(hint.field_seen & Hint.Tip.TWIG and not (hint.field_seen & Hint.Tip.STONE), "실제 채집 이력으로 이전 안내 기록 복구")
	for tree in grid.tree_feet:
		if grid.tree_at(tree).id != "young_tree" or not grid.home.has_point(tree):
			continue
		player.position = grid.tree_feet[tree] + Vector2.LEFT * grid.tile_size * 0.8
		player.facing = Vector2i.RIGHT
		work.select_cell(tree)
		game._process(0)
		check(key.visible and hint.text == Hint.TIPS[Hint.Tip.SHAKE], "맨손으로 나무 흔들기 안내")
		game._process(5)
		check(hint.visible and not (hint.field_seen & Hint.Tip.SHAKE), "흔들기 전에는 완료되지 않음")
		Fixture._use(game)
		work.advance(3)
		check(hint.field_seen & Hint.Tip.SHAKE, "나무 흔들기 성공 후 완료")
		inv.add_item("twig", 1)
		inv.add_item("pebble", 2)
		Fixture.stand_by(player, site, Vector2i.UP)
		game._process(0)
		check(key.visible and hint.text == Hint.TIPS[Hint.Tip.CRAFT], "재료가 모이면 제작대 도구 항목 안내")
		game._process(5)
		check(hint.visible and not (hint.field_seen & Hint.Tip.CRAFT), "제작 전에는 제작 안내 유지")
		check(inv.craft("recipe_axe", 1), "안내받은 재료로 손도끼 제작")
		check(hint.field_seen & Hint.Tip.CRAFT and not hint.visible, "손도끼 제작 완료 후 안내 종료")
		player.position = grid.tree_feet[tree] + Vector2.LEFT * grid.tile_size * 0.8
		player.facing = Vector2i.RIGHT
		inv.assign_slot(4, "axe")
		inv.select_slot(4)
		work.select_cell(tree)
		game._process(0)
		check(key.visible and hint.text == Hint.TIPS[Hint.Tip.CHOP], "손도끼 장착 시 벌목 안내로 교체")
		game._process(5)
		check(hint.visible and not (hint.field_seen & Hint.Tip.CHOP), "벌목 전에는 안내 유지")
		Fixture._use(game)
		work.advance(0.2)
		work.cancel()
		game._process(0)
		check(hint.visible and hint.text == Hint.TIPS[Hint.Tip.CHOP] and not (hint.field_seen & Hint.Tip.CHOP), "벌목 취소 후 재안내")
		Fixture._use(game)
		work.advance(12)
		check(hint.field_seen & Hint.Tip.CHOP, "벌목 성공 후 완료")
		break
	inv.select_slot(0)
	player.position = grid.shop_door + Vector2.DOWN * 10
	player.facing = Vector2i.UP
	work.clear_mouse_target()
	game._process(0)
	check(key.visible and hint.text == Hint.TIPS[Hint.Tip.SHOP], "상점 출입문에서 상점 안내")
	game._process(5)
	check(hint.visible and not (hint.field_seen & Hint.Tip.SHOP), "입장 전에는 상점 안내 유지")
	check(not inv.sell({"twig": 100}) and not (hint.field_seen & Hint.Tip.SHOP), "실패한 판매는 미완료")
	inv.add_item("twig", 1)
	check(inv.sell({"twig": 1}) and hint.field_seen & Hint.Tip.SHOP and not hint.visible, "판매 정산 후 상점 안내 완료")

func check_weed_hint(game: Node, cell: Vector2i) -> void:
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var grid = game.grid
	var hint = game.farm_hint
	player.set_physics_process(false)
	player.position = grid.cell_center(cell + Vector2i.DOWN * 4)
	work.clear_mouse_target()
	grid.weed_rules.chance_percent = 100
	grid.plant(cell, "spinach_seed")
	grid.water(cell)
	grid.advance_growth(60)
	grid.weed_rules.chance_percent = 0
	game._process(0)
	check(grid.has_weed(cell) and not (hint.field_seen & Hint.Tip.WEED), "멀리서 잡초가 나도 안내는 대기")
	game.inventory.select_slot(3)
	Fixture.stand_by(player, cell, Vector2i.RIGHT)
	var ui = game.get_node("HUD/Inventory")
	ui.set_inventory_open(true)
	game._process(0)
	check(not hint.visible and not (hint.field_seen & Hint.Tip.WEED), "가방을 열어 둔 채 잡초를 바라봐도 안내를 소진하지 않음")
	ui.set_inventory_open(false)
	player.stamina.restore(0)
	game._process(0)
	check(not (hint.field_seen & Hint.Tip.WEED), "잡초를 뽑을 기력이 없으면 안내 대기")
	player.stamina.restore(100)
	game._process(0)
	check(work.selected_cell != cell and work.weed_target() == cell, "일반 선택이 없는 새싹도 실제 Space 대상 확인")
	check(hint.is_visible_in_tree() and hint.text == Hint.TIPS[Hint.Tip.WEED] and hint.action_key.is_visible_in_tree() and hint.action_key.text == "Space", "첫 수확 이후에도 잡초에 키와 문구 표시")
	check(hint.seen == Hint.ALL and game._save_game(), "첫 농사 진행과 별개로 잡초 안내 저장")
	game._process(4.1)
	check(hint.visible and not (hint.field_seen & Hint.Tip.WEED), "잡초를 뽑기 전까지 문구 유지")
	player.facing = Vector2i.LEFT
	game._process(0)
	check(not hint.action_key.visible, "잡초에서 시선을 돌리면 키도 숨김")
	player.facing = Vector2i.RIGHT
	game._process(0)
	check(hint.visible and hint.action_key.visible, "같은 잡초를 다시 바라보면 재안내")

func run() -> void:
	var game = await open_farm()
	var cell: Vector2i = game.grid.bed_rect.get_center()
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var hint = game.farm_hint
	game._process(0)
	check(not hint.visible and hint.seen == 0, "프롤로그에서는 안내하지 않음")
	Fixture.finish_first_greeting(game)
	check(not player.interaction_blocked and not game.active_request.is_visible_in_tree(), "첫인사 종료 후 자유 조작")
	player.set_physics_process(false)
	game._process(0)
	await process_frame
	check(hint.is_visible_in_tree() and hint.text == Hint.SELECT[Hint.Step.SOIL], "첫인사 뒤 호미 안내")
	var slot: Control = game.get_node("HUD/Inventory").quick_slots[1]
	var arrow: Label = hint.action_key.get_node("Arrow")
	check(hint.action_key.self_modulate.a == 0 and arrow.is_visible_in_tree() and arrow.text == "▼", "중복 번호 없이 아래 화살표 표시")
	check(absf(arrow.get_global_rect().get_center().x - slot.get_global_rect().get_center().x) < 1, "호미 칸 중앙을 가리킴")
	player.is_moving = true
	game._process(5)
	check(hint.visible and arrow.is_visible_in_tree() and hint.text == Hint.SELECT[Hint.Step.SOIL], "이동 중에도 호미 안내 유지")
	player.is_moving = false
	Fixture.stand_by(player, cell)
	game.inventory.select_slot(1)
	game._process(0)
	check(hint.is_visible_in_tree() and hint.text == Hint.MESSAGES[Hint.Step.SOIL], "빈 밭에 접근")
	check(hint.mouse_filter == Control.MOUSE_FILTER_IGNORE and not player.interaction_blocked, "입력 유지")
	var key: Label = hint.action_key
	check(key.is_visible_in_tree() and key.self_modulate.a == 1 and key.text == "Space" and key.mouse_filter == Control.MOUSE_FILTER_IGNORE, "경작할 칸에 실제 조작 키 표시")
	game._process(4.1)
	game._process(0)
	check(hint.visible and key.visible and not (hint.seen & Hint.Step.SOIL), "경작 전 문구와 키 유지")
	Fixture._use(game)
	game._process(0)
	check(not key.visible, "작업 중 키 숨김")
	work.advance(0.25)
	work.cancel()
	game._process(0)
	check(hint.visible and key.visible and game.grid.can_till(cell), "경작 취소 후 재안내")
	for step in [Hint.Step.TILLED, Hint.Step.PLANTED, Hint.Step.WATERED]:
		game.inventory.select_slot({Hint.Step.TILLED: 1, Hint.Step.PLANTED: 2, Hint.Step.WATERED: 3}[step])
		Fixture.stand_by(player, cell)
		game._process(0)
		game._process(4.1)
		check(hint.visible and key.visible, "다음 작업에 맞는 칸에서 문구와 키 유지 %s" % step)
		Fixture._use(game)
		check(work.is_working(), "안내 중에도 다음 작업 시작 %s" % step)
		work.advance(3.0)
		game._process(0)
		var next: String = Hint.MESSAGES[step] if step == Hint.Step.WATERED else Hint.SELECT[step]
		check(hint.is_visible_in_tree() and hint.text == next, "작업 성공 시 안내 %s" % step)
	game.inventory.select_slot(0)
	player.position = game.grid.cell_center(cell + Vector2i.DOWN * 4)
	game._process(4.1)
	check(hint.text == Hint.TIPS[Hint.Tip.SLOT], "급수 후 제작대 안내")
	game.get_node("HUD/Inventory").set_inventory_open(true)
	game._process(0)
	check(not hint.visible, "가방을 열면 설치 안내 숨김")
	game.get_node("HUD/Inventory").set_inventory_open(false)
	game._process(0)
	check(hint.visible and hint.text == Hint.TIPS[Hint.Tip.SLOT], "가방을 닫으면 설치 안내 복귀")
	game.grid.advance_growth(300)
	game._process(0)
	check(game.grid.can_harvest(cell) and hint.text == Hint.SELECT[Hint.Step.RIPE], "성숙하면 제작대보다 호미 수확 안내 우선")
	game.inventory.select_slot(1)
	Fixture.stand_by(player, cell)
	game.get_node("HUD/Inventory").set_inventory_open(true)
	game._process(0)
	check(not key.visible and not hint.visible and not (hint.seen & Hint.Step.RIPE), "가방 안에서 안내를 소진하지 않음")
	game.get_node("HUD/Inventory").set_inventory_open(false)
	game._process(0)
	check(key.visible and hint.is_visible_in_tree() and hint.text == Hint.MESSAGES[Hint.Step.RIPE], "성숙한 작물에 접근")
	check(game._save_game(), "안내 이력 저장")
	game = await open_farm()
	hint = game.farm_hint
	Fixture.stand_by(game.get_node("Farm/Player"), cell)
	game._process(0)
	check(hint.visible and hint.text == Hint.MESSAGES[Hint.Step.RIPE] and not (hint.seen & Hint.Step.RIPE), "저장 복원 뒤 첫 수확 재안내")
	hint.completed("plant", false)
	check(hint.text == Hint.MESSAGES[Hint.Step.RIPE], "반복 파종이 수확 안내를 바꾸지 않음")
	game.get_node("GatherPickup").stream = null
	var visit = game.get_node("Farm/NewRegular")
	game._process(12.0)
	check(visit.step == visit.Step.WAIT and visit.elapsed == 0.0, "수확 안내만 보고 기다려도 상점 방문 없음")
	Fixture._use(game)
	work = game.get_node("Farm/Player/Tilling")
	work.advance(3.0)
	game._process(1.0)
	check(hint.visible and hint.text == Hint.TIPS[Hint.Tip.SLOT], "첫 수확 후 설치 안내 재개")
	var site: Vector2i = game.grid.bed_rect.end + Vector2i.LEFT
	game.inventory.select_slot(4)
	check(game.grid.place_workbench(site, site + Vector2i.DOWN, game.inventory), "수확 후 제작대 설치")
	game.inventory.select_slot(0)
	check(game.inventory.progression.history.count("harvest") == 1 and visit.elapsed == 1.0, "첫 수확 완료 후부터 방문 대기")
	check_weed_hint(game, cell)
	game = await open_farm()
	game.get_node("GatherPickup").stream = null
	Fixture.stand_by(game.get_node("Farm/Player"), cell, Vector2i.RIGHT)
	game._process(0)
	check(game.grid.has_weed(cell) and not (game.farm_hint.field_seen & Hint.Tip.WEED) and game.farm_hint.action_key.visible, "재접속 후 미완료 잡초 재안내")
	Fixture._use(game)
	game.get_node("Farm/Player/Tilling").advance(1)
	check(not game.grid.has_weed(cell) and game.inventory.quantity("weed") == 1 and game.farm_hint.field_seen & Hint.Tip.WEED, "실제로 잡초를 뽑으면 완료")
	await clear_farm()
	game = await open_farm()
	Fixture.finish_first_greeting(game)
	game.get_node("Farm/Player").set_physics_process(false)
	check_other_hints(game)
	var shown: int = game.farm_hint.field_seen
	check(game._save_game(), "다른 안내 이력도 저장")
	game = await open_farm()
	check(game.farm_hint.field_seen & Hint.Tip.TWIG and not (game.farm_hint.field_seen & Hint.Tip.STONE), "재접속해도 직접 주운 나뭇가지만 완료")
	check(game.farm_hint.field_seen == shown and game.farm_hint.seen == (Hint.Step.PLANTED | Hint.Step.WATERED), "농사 안내와 다른 안내를 독립적으로 복원")
	await clear_farm()
	for count in range(1, 5):
		await check_early_farming(count)
		await clear_farm()
	await check_early_farming(3, true)
	await clear_farm()
	print("첫 농사 안내 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func clear_farm() -> void:
	unload_current_scene()
	for frame in 3: await process_frame
	for suffix in ["", ".bak", ".tmp", ".legacy"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)

func check_early_farming(count: int, ripe := false) -> void:
	var game = await open_farm()
	game.get_node("GatherPickup").stream = null
	game.get_node("PlantingSound").stream = null
	Fixture.finish_first_greeting(game)
	var player = game.get_node("Farm/Player")
	player.set_physics_process(false)
	var cell: Vector2i = game.grid.bed_rect.get_center()
	var work = player.get_node("Tilling")
	var hint = game.farm_hint
	for index in count:
		if index == 3:
			game.grid.advance_growth(300)
		game.inventory.select_slot([0, 2, 3, 0][index])
		Fixture.stand_by(player, cell)
		game._process(0)
		Fixture._use(game)
		game._process(0)
		check(work.is_working() and not hint.action_key.visible, "작업 도중 슬롯을 가리키지 않음 %d" % index)
		work.advance(3.0)
		check(not (hint.field_seen & Hint.Tip.SLOT), "농사 작업이 설치로 기록되지 않음 %d" % index)
	if count == 2:
		check(game._save_game(), "설치 전 농사 진행 저장")
		var saved: Dictionary = game._save.read(path)
		saved.field_hints |= Hint.Tip.SLOT
		saved.farm_hints = Hint.Step.SOIL | Hint.Step.TILLED | Hint.Step.PLANTED
		check(game._save.write(saved), "구버전의 제작대 시간 만료 기록 재현")
		game = await open_farm()
		player = game.get_node("Farm/Player")
		player.set_physics_process(false)
		hint = game.farm_hint
		game._process(0)
		check(hint.visible and hint.text == Hint.SELECT[Hint.Step.PLANTED] and not (hint.field_seen & Hint.Tip.SLOT), "미급수 저장 복원 후 물뿌리개부터 안내")
	if ripe:
		game.grid.advance_growth(300)
	var site: Vector2i = game.grid.bed_rect.end + Vector2i.LEFT
	game.inventory.select_slot(4)
	check(game.grid.place_workbench(site, site + Vector2i.DOWN, game.inventory), "농사 후 제작대 설치")
	game.inventory.select_slot(0)
	Fixture.stand_by(player, cell)
	game._process(0)
	if count == 4:
		check(game.inventory.progression.history.count("harvest") == 1 and hint.seen == Hint.ALL, "이미 첫 수확을 마치면 농사 안내 생략")
		check(hint.visible and hint.text == Hint.TIPS[Hint.Tip.BAG], "먼저 수확한 경우 설치 중 대기한 가방 안내 재개")
		check(game._save_game(), "가방 미확인 상태 저장")
		game = await open_farm()
		hint = game.farm_hint
		Fixture.stand_by(game.get_node("Farm/Player"), cell)
		game._process(0)
		check(hint.visible and hint.pending & Hint.Tip.BAG, "저장 후에도 가방 안내 대기")
		var ui = game.get_node("HUD/Inventory")
		ui.set_inventory_open(true)
		ui.set_inventory_open(false)
		game._process(0)
		check(hint.visible and hint.text == Hint.TIPS[Hint.Tip.AXE] % [2, 2], "가방 확인 뒤 손도끼 제작 재료 안내")
	elif ripe:
		game._process(0.1)
		check(hint.visible and hint.text == Hint.SELECT[Hint.Step.RIPE] and hint.action_key.visible, "이미 익은 작물은 첫 수확부터 안내")
	else:
		var step: int = [Hint.Step.TILLED, Hint.Step.PLANTED, Hint.Step.WATERED][count - 1]
		var expected: String = Hint.MESSAGES[step] if count == 3 else Hint.SELECT[step]
		check(hint.visible and hint.text == expected, "먼저 작업한 밭의 상태에 맞게 농사 안내 시작 %d" % step)
