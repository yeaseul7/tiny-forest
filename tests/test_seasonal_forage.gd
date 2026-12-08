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
	for index in ITEMS.size():
		var id: String = ITEMS[index]
		var item: Resource = inv.catalog[id]
		var label: String = item.display_name + " · "
		var cells: Array = grid.forage.keys().filter(func(c): return grid.forage[c] == item)
		check(cells.size() == grid.layout.seasonal_forage_count and cells.size() >= 2, label + "제철 배치")
		check(grid.forage.values().all(func(other): return other.season in ["", grid.season_id]), label + "이전 계절 품목 제거")
		for common in ["twig", "vine"]:
			check(grid.forage.keys().any(func(c): return grid.home.has_point(c) and grid.forage[c].id == common), label + "농장 주변 첫 도구 재료 " + common)
		if cells.size() < 2:
			break
		player.position = grid.cell_center(grid.bed_rect.get_center() + Vector2i.DOWN * 2)
		player.refresh_visual()
		await capture(game, grid.season_id + "_crops")
		var cell: Vector2i = cells[0]
		Fixture.stand_by(player, cell)
		game._process(0)
		work.select_cell(cell)
		await capture(game, grid.season_id + "_forage")
		# 같은 위치에서 시선 선택과 마우스 선택을 각각 거친다.
		for locked_level in [1, 2]:
			inv.progression.restore({"levels": {"foraging": locked_level}})
			player.facing = Vector2i.DOWN
			work.clear_mouse_target()
			work.update_target()
			check(work.selected_cell == cell and work.action_hint() == "%s · 채집 Lv.3 필요" % item.display_name, label + "시선으로 잠금 확인")
			player.facing = Vector2i.UP
			work.update_target()
			var event := InputEventMouseButton.new()
			event.position = game.get_node("Farm").get_global_transform_with_canvas() * grid.cell_center(cell)
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = true
			root.push_input(event, true)
			check(work.selected_cell == cell and player.placement.using_mouse() and not work.is_working(), label + "마우스 입력으로 잠긴 대상 선택")
			var key := InputEventAction.new()
			key.action = "use_tool"
			key.pressed = true
			root.push_input(key, true)
			check(work.selected_cell == cell and not work.is_working() and not grid.gather(cell, inv) and grid.forage[cell] == item and inv.quantity(id) == 0 and inv.progression.history.count("gather") == 0, label + "클릭·Space·직접 획득 모두 잠김")
		inv.progression.restore({"levels": {"foraging": 3}, "unread_levels": {"foraging": 3}})
		check(inv.progression.level("foraging") == 3 and inv.forage_unlocks(3).has(item) and work.action_hint() == "클릭 / Space · %s 줍기" % item.display_name, label + "같은 대상이 레벨 도달 직후 해금")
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
		inv.sell({"wood": filled})
		for picked: Vector2i in [cell, cells[1]]:
			Fixture.stand_by(player, picked)
			check(work.try_start(), label + "채집")
			work.advance(1)
			work.advance(1)
		check(inv.progression.history.count("gather") == prior_count + 2 and inv.quantity(id) == 2, label + "두 번 완료하면 두 개와 채집 기록 두 건")
		if id == "wild_raspberry":
			check(forage._bushes.has(cell) and forage._bushes[cell].texture == item.picked_texture, label + "빈 덤불 유지")
		var cash: int = inv.money
		check(inv.sell({id: 2}) and inv.money == cash + 2 * PRICES[index] and inv.purchase("spinach_seed") and inv.money == cash + 2 * PRICES[index] - inv.catalog.spinach_seed.buy_price, label + "두 개 판매 후 시금치 씨앗 구매")
		forage._process(grid.layout.forage_respawn_seconds)
		check(grid.forage.values().count(item) == cells.size(), label + "제철 재생성")
		if id == "wild_raspberry":
			check(grid.forage.get(cell) == item and not forage._bushes.has(cell), label + "같은 덤불에 열매 복원")
		var pending_cell: Vector2i = grid.forage.find_key(item)
		check(grid.gather(pending_cell, inv), label + "계절 경계 재생성 예약")
		game.calendar.advance(game.calendar.DAY_SECONDS * game.calendar.DAYS_PER_SEASON)
		stream.update_focus(grid.cell_center(Vector2i.ZERO), Vector2.ZERO)
		stream.update_focus(grid.cell_center(pending_cell), Vector2.ZERO)
		forage._process(grid.layout.forage_respawn_seconds)
		check(not grid.forage.values().has(item) and forage._pending.all(func(r): return r.item != item), label + "계절 경계·청크 왕복 후 지난 품목 없음")
		cash = inv.money
		check(inv.sell({id: 1}) and inv.money == cash + PRICES[index], label + "다음 계절에도 같은 가격에 판매")
	var chime: AudioStreamPlayer = game.get_node("HUD/LevelChime")
	if chime.playing:
		await chime.finished
	game.queue_free()
	await create_timer(0.15).timeout
	print("사계절 채집·경제 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
