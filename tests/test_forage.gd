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

func check_level_boundaries() -> void:
	var farm = preload("res://game/main.tscn").instantiate()
	root.add_child(farm)
	var grid = farm.grid
	var inv = farm.inventory
	var player = farm.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var seasonal: Vector2i = grid.forage.find_key(inv.catalog.shepherds_purse)
	var notices: Array[int] = []
	inv.progression.level_up.connect(func(_skill, level): notices.append(level))
	var third: int = inv.progression.skills.foraging.xp_thresholds[2]
	for count in range(1, third + 2):
		if count % 30 == 1 and count > 1:
			player.stamina.rest(90, player.stamina.Rest.BENCH)
		var common: Resource = inv.catalog[["vine", "twig", "pebble"][(count - 1) % 3]]
		var cell: Vector2i = grid.forage.find_key(common)
		Fixture.stand_by(player, cell)
		tap(KEY_SPACE)
		check(work.is_working(), "공통 채집 %d회 시작" % count)
		work.advance(1)
		farm.get_node("Farm/Forage")._process(grid.layout.forage_respawn_seconds)
		if count in [5, 9, 10, 12, 25, 29, 30, 36, 75, 89, 90, 134, 135, 136, third - 1, third, third + 1]:
			if count == 12:
				check(inv.craft("recipe_hoe", 1), "채집한 나뭇가지와 돌멩이로 호미 제작")
			var level := 1 if count < 90 else (2 if count < third else 3)
			Fixture.stand_by(player, seasonal)
			check(inv.progression.history.count("gather") == count and inv.progression.xp.foraging == count and inv.progression.level("foraging") == level and inv.bag_size() == 18 + (level - 1) * 6, "%d회 채집 기록·레벨·가방" % count)
			check(grid.forage.has(seasonal) and work.try_start() and work.active_action == "gather", "%d회 채집 레벨과 무관하게 냉이 채집 시작" % count)
			if count <= third:
				work.cancel()
	work.advance(1)
	work.advance(1)
	check(inv.quantity("shepherds_purse") == 1 and inv.progression.history.count("gather") == third + 2 and notices == [2, 3] and inv.progression.xp.foraging == third + 2, "냉이는 한 번만 집계하고 승급은 기준점을 넘을 때만 발생")
	farm.free()

func check_vine_respawn_sites() -> void:
	var game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	var grid = game.grid
	var forage = game.get_node("Farm/Forage")
	var stream = game.get_node("Farm/WorldStream")
	var player = game.get_node("Farm/Player")
	var vine: Resource = game.inventory.catalog.vine
	var vine_cells: Array = grid.forage.keys().filter(func(c): return grid.forage[c] == vine)
	var details := {}
	for sprite: Sprite2D in game.get_node("Farm/FarmView").ground_details.get_children():
		details[grid.cell_at(sprite.position)] = true
	for cell: Vector2i in vine_cells:
		var clear_ground: bool = not details.has(cell) if grid.home.has_point(cell) else stream.is_open_grass(cell, true)
		check(clear_ground and not stream.tree_covers_ground(cell), "덩굴은 바닥 장식과 나무에 가리지 않는 잔디에 생성")
	for near_home in [false, true]:
		var origin: Vector2i = vine_cells.filter(func(c): return grid.home.has_point(c) == near_home).front()
		check(grid.gather(origin, game.inventory), "덩굴 재생성 검증용 채집")
		var pending: Dictionary = forage.snapshot()
		var before: Array = grid.forage.keys()
		forage._process(grid.layout.vine_respawn_seconds)
		var new_cells: Array = grid.forage.keys().filter(func(c): return not before.has(c))
		check(new_cells.size() == 1 and new_cells[0] != origin and grid.home.has_point(new_cells[0]) == near_home, "같은 구역의 다른 칸에 덩굴 한 개 재생성")
		if not near_home or new_cells.size() != 1:
			continue
		var target: Vector2i = new_cells[0]
		check(forage.restore_snapshot(pending, game.inventory.catalog), "채집 직후 저장 복원")
		forage._bare_home_sites.assign([origin, target])
		grid.bundles[target] = true
		forage._process(grid.layout.vine_respawn_seconds)
		var fallback: Array = grid.forage.keys().filter(func(c): return not before.has(c))
		check(fallback.size() == 1 and not grid.home.has_point(fallback[0]) and grid.forage[fallback[0]] == vine, "농장에 빈자리가 없으면 숲에 덩굴 하나만 재생성")
		check(forage.restore_snapshot(pending, game.inventory.catalog), "나무 가림 검증 전 대기 복원")
		grid.bundles.erase(target)
		grid.regrown_trees[target + Vector2i.DOWN] = 0
		forage._process(grid.layout.vine_respawn_seconds)
		check(not grid.forage.has(target), "이웃 칸에 다시 자란 나무에 가려지는 자리 제외")
		grid.regrown_trees.erase(target + Vector2i.DOWN)
		check(forage.restore_snapshot(pending, game.inventory.catalog), "플레이어 위치 검증 전 대기 복원")
		var player_position: Vector2 = player.position
		player.position = grid.cell_center(target)
		forage._process(grid.layout.vine_respawn_seconds)
		check(not grid.forage.has(target), "플레이어가 서 있는 자리 제외")
		player.position = player_position
		check(forage.restore_snapshot(pending, game.inventory.catalog), "빈자리 검증 전 대기 복원")
		forage._process(grid.layout.vine_respawn_seconds)
		check(grid.forage.get(target) == vine and not grid.forage.has(origin) and grid.forage.values().count(vine) == vine_cells.size(), "자리가 비면 대기 중인 덩굴만 복구")
	game.free()

func run() -> void:
	root.size = root.content_scale_size
	check_vine_respawn_sites()
	check_level_boundaries()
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
	check(count == grid.layout.forage_limit + inv.catalog.shepherds_purse.count_for_term(0), "월드 전체 초기 생성 상한")
	var vines: int = grid.forage.values().count(inv.catalog.vine)
	check(vines == 12 and grid.forage.values().count(inv.catalog.twig) == 4 and grid.forage.values().count(inv.catalog.pebble) == 16, "공통 자연 생성 32자리에는 덩굴 12개·가지 4개·돌멩이 16개")
	var start_field: Rect2i = grid.bed_rect.grow(grid.layout.start_field_clearance)
	check(grid.layout.start_field_clearance == 2 and not grid.forage.keys().any(func(cell: Vector2i) -> bool: return start_field.has_point(cell)), "시작 밭 둘레 2칸에는 채집물이 생기지 않음")
	check(not forage._home_sites.any(func(cell: Vector2i) -> bool: return start_field.has_point(cell)), "다시 자라는 채집물도 시작 밭 둘레 2칸을 피함")
	var nearby := {}
	for cell: Vector2i in grid.forage:
		var item: Resource = grid.forage[cell]
		check(item.id in ["vine", "twig", "pebble", "shepherds_purse"] and item.world_texture != item.icon, "봄 채집물의 월드·가방 원화 구분")
		var glint := forage._sprites[cell].get_node_or_null("GatherGlint") as AnimatedSprite2D
		check(glint != null and glint.is_playing() and glint.animation == &"twinkle", item.display_name + " 채집 가능 표시")
		check(grid.surface_at(cell) == grid.Surface.GRASS and not grid.at_shop_door(grid.cell_center(cell)) and not grid.tree_feet.has(cell), "농지·흙길·출입문·줄기 제외")
		if grid.home.has_point(cell):
			check(game.get_node("Farm/FarmView").is_open_meadow(cell), "농장 진입로와 구조물 외부")
			# 주민 옆에서는 대화가 우선되므로 채집 입력은 대화 범위 밖에서 시험한다.
			Fixture.stand_by(player, cell, Vector2i.RIGHT)
			if player.placement.resident_in_talk_range().is_empty():
				nearby[item.id] = cell
	check(nearby.has("vine") and nearby.has("twig"), "농장 주변에서 두 종류를 발견 가능")
	for id in ["vine", "twig"]:
		var previous_count: int = inv.progression.history.count("gather")
		var cell: Vector2i = nearby[id]
		Fixture.stand_by(player, cell, Vector2i.RIGHT)
		inv.select_slot(3)
		work.select_cell(cell)
		if id == "twig":
			inv.assign_slot(0, "vine")
			inv.add_item("hoe")
			inv.assign_slot(1, "hoe")
			inv.assign_slot(4, "workbench")
			inv.add_item("axe")
			inv.assign_slot(5, "axe")
			for id_to_equip in ["iron_hoe", "pitchfork", "wheel_hoe", "felling_axe"]:
				inv.add_item(id_to_equip)
				inv.assign_slot(inv.first_empty_slot(), id_to_equip)
			check(inv.first_empty_slot() < 0, "빈 퀵슬롯 없이 채집")
		work.update_target()
		check(work.selected_cell == cell and work.action_hint() == "클릭 / Space · %s 줍기" % grid.forage[cell].display_name, "도구를 든 상태로 채집 대상 선택")
		tap(KEY_SPACE)
		check(inv.selected_slot == 3 and not player.get_node("HeldItem").visible, "채집 중 물뿌리개를 잠시 내려놓고 슬롯 유지")
		check(work.is_working() and work.active_action == "gather" and player.get_node("Visual").animation == &"plant_right", "Space로 맨손 줍기 동작 시작")
		check(player.facing != Vector2i.ZERO, "발밑 채집 시 바라보는 방향 보존")
		work.advance(0.5)
		tap(KEY_ESCAPE)
		work.advance(1.0)
		check(grid.forage.has(cell) and inv.quantity(id) == 0 and inv.selected_id() == "watering_can" and player.get_node("HeldItem").visible, "취소하면 채집물을 보존하고 원래 도구 복귀")
		var mark := forage._sprites[cell].get_node("GatherGlint") as AnimatedSprite2D
		check(mark.is_visible_in_tree() and mark.is_playing(), "채집을 취소하면 반짝임 유지")
		tap(KEY_SPACE)
		work.advance(0.99)
		check(work.is_working() and grid.forage.has(cell) and inv.quantity(id) == 0, "완료 전 변경 없음")
		if id == "vine":
			player.refresh_visual()
			player.get_node("Visual").frame = 3
			await capture("world")
		work.advance(0.02)
		work.advance(1.0)
		check(inv.selected_id() == "watering_can" and player.get_node("HeldItem").visible, "채집 완료 후 물뿌리개 복귀")
		check(inv.progression.history.count("gather") == previous_count + 1 and inv.progression.history.count("chop") == 0, "자연 채집 성공 한 건 기록")
		check(grid.cleared_meadow.has(cell), "채집을 마친 마을 부지는 자연 재생성에서 제외")
		check(not grid.forage.has(cell) and inv.quantity(id) == 1 and inv.bag_index(id) >= 0, "완료 시 정확히 한 개 채집")
		check(not mark.is_visible_in_tree(), "채집이 끝나면 반짝임도 즉시 숨김")
	forage.set_process(false)
	check(grid.forage.size() == count - 2, "두 개를 채집하면 월드 개수가 두 개 줄어든다")
	# 구버전의 덩굴 여덟 자리(이 중 한 자리는 재생성 대기)를 복원한다.
	var legacy: Dictionary = forage.snapshot()
	var surplus := 4
	for entry in legacy.active.duplicate():
		if entry.id == "vine" and surplus > 0:
			legacy.active.erase(entry)
			surplus -= 1
	for entry in legacy.pending:
		if entry.id == "vine":
			entry.remaining = 60.0
	var home_sites: Array[Vector2i] = forage._bare_home_sites.duplicate()
	forage._bare_home_sites.clear()
	check(forage.restore_snapshot(legacy, inv.catalog) and grid.forage.values().count(inv.catalog.vine) == vines - 1, "기존 저장에서 빠진 덩굴만 보충하고 대기 한 자리는 유지")
	var restored_home_vines: int = grid.forage.keys().filter(func(c): return grid.home.has_point(c) and grid.forage[c].id == "vine").size()
	var saved_home_vines: int = legacy.active.filter(func(e): return e.id == "vine" and grid.home.has_point(Vector2i(e.cell[0], e.cell[1]))).size()
	check(restored_home_vines == saved_home_vines, "농장 주변 후보가 없으면 기존 덩굴은 유지하고 늘어난 덩굴은 숲에 배치")
	forage._bare_home_sites.assign(home_sites)
	var updated: Dictionary = forage.snapshot()
	check(forage.restore_snapshot(updated, inv.catalog) and forage.snapshot() == updated, "반복 복원 시 수량과 대기 시간 보존")
	var before: Array = grid.forage.keys()
	forage._process(grid.layout.vine_respawn_seconds - 1)
	check(grid.forage.size() == count - 2, "덩굴도 재생성 1초 전까지 대기")
	forage._process(1.0)
	check(grid.forage.size() == count - 1 and grid.forage.values().count(inv.catalog.vine) == vines, "30초에는 덩굴만 재생성")
	forage._process(grid.layout.forage_respawn_seconds - grid.layout.vine_respawn_seconds)
	check(grid.forage.size() == count, "상한까지 재생성")
	check(grid.forage.keys().all(func(c): return forage._sprites[c].has_node("GatherGlint")), "저장 복원과 재생성 후 채집물마다 반짝임 유지")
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
	inv.add_item("wood", 62)
	inv.add_item("lettuce", 1)
	await preload("res://tests/work_fixture.gd").visit_shop(game)
	shop.get_node("%SellMenu").pressed.emit()
	check(shop.slots.size() == 4 and not inv.can_purchase("vine") and not inv.can_purchase("twig"), "수확물과 보유 재료만 판매 목록에 표시")
	shop.slots.twig.pressed.emit()
	await capture("sale")
	check(shop.detail_view.get_node("%HarvestPrice").text == "%d원" % inv.catalog.twig.sell_price and not shop.detail_view.get_node("%GrowthFact").visible, "재료의 실제 단가 표시")
	shop.slots.wood.pressed.emit()
	var owned_vines: int = inv.quantity("vine")
	var twigs: int = inv.quantity("twig")
	var expected: int = 62 * inv.catalog.wood.sell_price
	shop.controls.get_node("%SellAll").pressed.emit()
	check(shop.amount == 62 and shop.controls.get_node("%Total").text == "합계   %d원" % expected, "두 칸에 나뉜 목재 62개의 전체 판매 견적")
	shop.controls.get_node("%Submit").pressed.emit()
	shop.controls.get_node("%Submit").pressed.emit()
	check(inv.money == before_sales + expected and inv.quantity("wood") == 0 and inv.quantity("vine") == owned_vines and inv.quantity("twig") == twigs and inv.quantity("lettuce") == 1 and inv.quantity("fertilizer") == 1, "목재만 한 번 정산하고 다른 자원·수확물·비료 보존")
	await Fixture.finish_scene(game)
	print("자연 채집·자원 판매 검증 %d개, 실패 %d개" % [checks, failures])
	quit(1 if failures else 0)
