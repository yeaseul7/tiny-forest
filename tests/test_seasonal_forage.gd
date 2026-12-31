extends SceneTree

const MAIN := preload("res://game/main.tscn")
const Fixture := preload("res://tests/work_fixture.gd")
const ITEMS := ["shepherds_purse", "wild_raspberry", "acorn", "silvergrass"]
const PRICES := [6, 6, 5, 5]
const CROPS := ["scallion", "young_radish", "spinach", "lettuce", "strawberry"]
var failures := 0
var checks := 0

func _initialize() -> void:
	preload("res://config/farm_weeds.tres").set("chance_percent", 0) # 이 테스트는 잡초 없는 밭을 사용한다.
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func capture(game: Node, name: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args():
		return
	game._process(0)
	game.get_node("HUD/Calendar").present(game.calendar)
	await process_frame
	await RenderingServer.frame_post_draw
	var path := "res://assets/previews/seasons/" + name + ".png"
	check(root.get_texture().get_image().save_png(path) == OK, name + " 실행 화면 저장")

func run() -> void:
	root.size = Vector2i(704, 448)
	var game = MAIN.instantiate()
	root.add_child(game)
	game.set_process(false)
	var grid = game.grid
	var inv = game.inventory
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var forage = game.get_node("Farm/Forage")
	var stream = game.get_node("Farm/WorldStream")
	forage.set_process(false)
	player.set_physics_process(false)
	game.grid.events.draw = func(): return 100
	for i in CROPS.size():
		var plot: Vector2i = grid.bed_rect.position + Vector2i(i % 3, i / 3)
		grid.till(plot)
		grid.plant(plot, CROPS[i] + "_seed")
		grid.water(plot)
	grid.advance_growth(120)
	game.calendar.advance(15 * game.calendar.DAY_SECONDS)
	for index in ITEMS.size():
		var id: String = ITEMS[index]
		var item: Resource = inv.catalog[id]
		var label: String = item.display_name + " · "
		var cells: Array = grid.forage.keys().filter(func(c): return grid.forage[c] == item)
		check(cells.size() == item.count_for_term(game.calendar.term_index) and cells.size() >= 2, label + "제철 배치")
		check(grid.forage.values().all(func(other): return other.season in ["", grid.season_id]), label + "이전 계절 품목 제거")
		for common in ["twig", "vine"]:
			check(grid.forage.keys().any(func(c): return grid.home.has_point(c) and grid.forage[c].id == common), label + "농장 주변 공통 채집물 " + common)
		if cells.size() < 2:
			break
		var density := {}
		for pos: Vector2i in grid.forage:
			var chunk: Vector2i = pos / grid.layout.chunk_size
			density[chunk] = density.get(chunk, 0) + 1
		check(density.size() == 16 and density.values().max() <= 4, label + "기본 맵의 16구역에 고르게 분포")
		var regions := {}
		for site: Vector2i in cells:
			regions[site / grid.layout.chunk_size] = true
		check(regions.size() == cells.size(), label + "서로 다른 구역으로 분산")
		for site: Vector2i in cells:
			var clear: bool = forage._bare_home_sites.has(site) if grid.home.has_point(site) else stream.is_open_grass(site, true)
			check(clear and not stream.tree_covers_ground(site), label + "바닥 장식과 수관을 피해 생성")
			var glint = forage._sprites[site].get_node_or_null("GatherGlint")
			check(glint != null and glint.is_playing() and glint.animation == &"twinkle", label + "제철 채집물 반짝임")
		player.position = grid.cell_center(grid.bed_rect.get_center() + Vector2i.DOWN * 2)
		player.refresh_visual()
		await capture(game, grid.season_id + "_crops")
		var cell: Vector2i = cells[0]
		var prompt = game.field_view.prompt
		player.position = grid.cell_center(cell + Vector2i.RIGHT * 2)
		game._process(0)
		Fixture.point_at(game, grid.cell_center(cell))
		work.update_target()
		if index == 0:
			game.field_view._process(0)
			check(game.farm_hint.visible and not prompt.visible, "첫 수확 안내 중에는 접근 안내 숨김")
			game.farm_hint.completed("harvest", false)
			game.farm_hint.advance(0, player, true)
		if game.farm_hint.visible:
			game.field_view._process(0)
			check(not prompt.visible, label + "첫 채집 후 가방 안내와 접근 안내를 겹치지 않게 표시")
			# 가방 안내는 시간이 지나도 유지되므로 실제로 가방을 열고 닫는다.
			game.get_node("HUD/Inventory").set_inventory_open(true)
			game.get_node("HUD/Inventory").set_inventory_open(false)
			work.update_target()
		game.field_view._process(0)
		check(prompt.visible and prompt.text == "%s · 가까이 다가가세요." % item.display_name and not work.try_start(), label + "먼 채집물은 이름과 접근 안내만 표시")
		# 칸 중심에서 한 칸 옆으로 이동한 뒤 4px 비껴 서면 예전 중심점 판정에서는 실패했다.
		player.position = grid.cell_center(cell + Vector2i.RIGHT) + Vector2.DOWN * 4
		player.facing = Vector2i.LEFT
		work.clear_mouse_target()
		player.refresh_visual()
		game._process(0)
		game.field_view._process(0)
		check(prompt.visible and prompt.text == "클릭 / Space · %s 줍기" % item.display_name, label + "한 칸 옆에서 줍기 안내가 필드에 보임")
		var key := InputEventKey.new()
		key.physical_keycode = KEY_SPACE
		key.pressed = true
		root.push_input(key, true)
		key.pressed = false
		root.push_input(key, true)
		check(work.is_working() and work.work_cell == cell and work.active_action == "gather", label + "중심에서 비껴 서도 시선으로 Space 채집")
		work.cancel()
		Fixture.stand_by(player, cell)
		game._process(0)
		await capture(game, grid.season_id + "_forage")
		player.facing = Vector2i.DOWN
		work.clear_mouse_target()
		work.update_target()
		check(inv.progression.level("foraging") == 1 and work.selected_cell == cell and work.action_hint() == "클릭 / Space · %s 줍기" % item.display_name, label + "채집 Lv.1부터 시선으로 줍기 안내")
		var click := InputEventMouseButton.new()
		click.position = game.get_node("Farm").get_global_transform_with_canvas() * grid.cell_center(cell)
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		root.push_input(click, true)
		check(work.is_working() and work.selected_cell == cell, label + "클릭 채집")
		work.cancel()
		var prior_count: int = inv.progression.history.count("gather")
		var start := InputEventAction.new()
		start.action = "use_tool"
		start.pressed = true
		root.push_input(start, true)
		check(work.is_working() and work.active_action == "gather", label + "맨손 채집 시작")
		work.advance(0.5)
		check(not work.try_start(), label + "진행 중 중복 입력 거절")
		work.cancel()
		check(grid.forage.has(cell) and inv.quantity(id) == 0 and inv.progression.history.count("gather") == prior_count, label + "취소 시 필드 보존")
		check(work.try_start(), label + "재시도")
		var filled: int = inv.available("wood")
		inv.add_item("wood", filled)
		work.advance(1)
		check(grid.forage.has(cell) and not work.is_working() and inv.quantity(id) == 0, label + "가방 포화 시 필드 보존")
		work.update_target()
		game.field_view._process(0)
		check(prompt.visible and prompt.text.contains("인벤토리 공간이 부족해요.") and forage._sprites[cell].has_node("GatherGlint"), label + "가방 포화 안내와 채집물 표시 유지")
		inv.sell({"wood": filled})
		for picked: Vector2i in [cell, cells[1]]:
			Fixture.stand_by(player, picked)
			check(work.try_start(), label + "채집")
			work.advance(1)
			work.advance(1)
		check(inv.progression.history.count("gather") == prior_count + 2 and inv.quantity(id) == 2, label + "두 번 완료하면 두 개와 채집 기록 두 건")
		work.update_target()
		game.field_view._process(0)
		check(not forage._sprites.has(cell) and not prompt.visible, label + "채집한 자리의 표시와 줍기 안내 해제")
		if id == "wild_raspberry":
			check(forage._bushes.has(cell) and forage._bushes[cell].texture == item.picked_texture, label + "빈 덤불 유지")
			check(not forage._bushes[cell].has_node("GatherGlint"), "열매가 없을 때는 반짝임 없음")
		var cash: int = inv.money
		check(inv.sell({id: 2}) and inv.money == cash + 2 * PRICES[index] and inv.purchase("spinach_seed") and inv.money == cash + 2 * PRICES[index] - inv.catalog.spinach_seed.buy_price, label + "두 개 판매 후 시금치 씨앗 구매")
		forage._process(grid.layout.seasonal_respawn_seconds)
		check(grid.forage.values().count(item) == cells.size(), label + "제철 재생성")
		for site: Vector2i in grid.forage:
			if grid.forage[site] == item:
				check(forage._sprites[site].has_node("GatherGlint"), label + "재생성 후 반짝임 복원")
		if id == "wild_raspberry":
			check(not grid.forage.has(cell) and not forage._bushes.has(cell), label + "새 자리에 열매 복원 후 빈 덤불 정리")
		var pending_cell: Vector2i = grid.forage.find_key(item)
		check(grid.gather(pending_cell, inv), label + "계절 경계 재생성 예약")
		game.calendar.advance(game.calendar.DAY_SECONDS * game.calendar.DAYS_PER_SEASON)
		stream.update_focus(grid.cell_center(Vector2i.ZERO), Vector2.ZERO)
		stream.update_focus(grid.cell_center(pending_cell), Vector2.ZERO)
		forage._process(grid.layout.seasonal_respawn_seconds)
		check(not grid.forage.values().has(item) and forage._pending.all(func(r): return r.item != item), label + "계절 경계·청크 왕복 후 지난 품목 없음")
		cash = inv.money
		check(inv.sell({id: 1}) and inv.money == cash + PRICES[index], label + "다음 계절에도 같은 가격에 판매")
	check(inv.progression.level("foraging") == 1 and inv.progression.xp.foraging == 12, "네 계절에 세 번씩 채집하면 12점으로 Lv.1 유지")
	# 분산 배치 이전 저장에서 재생성 대기와 나무를 흔들어 얻은 가지는 자리를 유지한다.
	var saved: Dictionary = forage.snapshot()
	saved.erase("spread")
	var drop: Vector2i = forage._bare_home_sites.filter(func(pos): return not grid.forage.has(pos) and not grid.has_ground_object(pos)).front()
	var branch := {"id": "twig", "cell": [drop.x, drop.y]}
	saved.active.append(branch)
	saved.shake_drops.append({"cell":branch.cell, "count":2})
	var vine: Dictionary = saved.active.filter(func(entry): return entry.id == "vine").front()
	saved.active.erase(vine)
	vine.remaining = 8.0
	saved.pending.append(vine)
	check(forage.restore_snapshot(saved, inv.catalog), "이전 채집물 배치 복원")
	var migrated: Dictionary = forage.snapshot()
	check(migrated.active.size() == saved.active.size() and migrated.pending == saved.pending and migrated.shake_drops == saved.shake_drops, "분산 이관 시 총량·대기·가지 드롭 보존")
	check(migrated.active.has(branch) and migrated.active != saved.active, "떨어진 가지는 보존하고 자연 생성분만 분산")
	check(forage.restore_snapshot(migrated, inv.catalog) and forage.snapshot() == migrated, "재접속 시 위치와 대기 시간이 다시 바뀌지 않음")
	await Fixture.finish_scene(game)
	print("사계절 채집·경제 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
