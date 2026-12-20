extends SceneTree

const Fixture = preload("res://tests/work_fixture.gd")

const CROPS := ["lettuce", "spinach", "young_radish", "pea"]
var failures := 0
var checks := 0
var game_instance := 0

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func _initialize() -> void:
	preload("res://config/farm_weeds.tres").set("chance_percent", 0) # 이 테스트는 잡초 없는 밭을 사용한다.
	call_deferred("run")

func key_event(key: Key, pressed: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = pressed
	event.echo = echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func new_test_game() -> Node:
	game_instance += 1
	var game = preload("res://game/main.tscn").instantiate()
	var path := "user://test-spring-%d-%d.save" % [OS.get_process_id(), game_instance]
	game.save_path = path
	game.legacy_calendar_path = path + ".legacy"
	root.add_child(game)
	game._save_enabled = false
	game.grid.events.draw = func(): return 100
	return game

func check_harvest_grade(id: String, slot: int, seconds: float, rare: bool) -> void:
	var game = new_test_game()
	var grid = game.grid
	var inv = game.inventory
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var cell: Vector2i = grid.bed_rect.get_center()
	var neighbor := cell + Vector2i.RIGHT
	var label := "%s · %d등급 · %s" % [id, slot, "희귀" if rare else "일반"]
	inv.add_item("hoe")
	inv.add_item("mattock")
	if slot > 0:
		inv.assign_slot(slot, ["", "hoe", "mattock"][slot])
	var prior_count: int = inv.progression.history.count("harvest")
	grid.season_id = inv.catalog[id + "_seed"].crop.seasons[0]
	for tile in [cell, neighbor]:
		grid.till(tile)
		grid.plant(tile, id + "_seed")
		grid.water(tile)
		grid.fertilize(tile)
	# 첫 성숙 판정은 시드 7에서 4, 시드 35에서 61이다.
	grid.rarity_rng.seed = 7 if rare else 35
	grid.advance_growth(120)
	Fixture.stand_by(player, cell)
	var crop: Resource = grid.planted_crop(cell)
	var produce := String(crop.rare_id if rare else crop.id)
	check(grid.harvest_id(cell) == produce, label + " · 성숙 때 결정한 수확물")
	inv.select_slot(slot)
	work.clear_mouse_target()
	work.update_target()
	check(work.selected_cell == cell, label + " · 시선으로 한 포기 선택")
	key_event(KEY_SPACE, true)
	check(inv.selected_slot == slot and work.is_working() == (seconds > 0), label + " · 직접 선택한 슬롯과 Space 판정")
	if seconds == 0:
		key_event(KEY_SPACE, false)
		game._process(0)
		check(game.get_node("HUD/WorkStatus").text == "%s 수확 · %s 필요" % [grid.planted_crop(cell).display_name, grid.planted_crop(cell).harvest_requirement()], label + " · 필드 도구 안내")
		work.advance(10)
		check(grid.harvest_id(cell) == produce and inv.quantity(produce) == 0 and inv.progression.history.count("harvest") == prior_count, label + " · 실패 시 작물·보상 보존")
	else:
		player._physics_process(seconds / 2)
		check(is_equal_approx(player.get_node("WorkIndicator/%Meter").value, 0.5), label + " · 실제 수확 시간의 절반")
		var hand = player.get_node("CropInHand")
		var field = game.get_node("Farm/FarmView")
		var prefix := "harvest_" if slot == 0 else "hoe_harvest_"
		check(String(player.get_node("Visual").animation).begins_with(prefix) and not hand.visible, label + " · 수확 전용 자세로 접근")
		player._physics_process(seconds * 0.34)
		check(hand.visible and hand.texture == inv.catalog[produce].icon and not player.get_node("HeldItem").visible, label + " · 실제 수확물을 양손에 표시")
		check(field._harvest_cell == cell and not field._ripe_glints[cell].visible and inv.quantity(produce) == 0, label + " · 들어 올리는 동안 밭에서만 숨김")
		key_event(KEY_SPACE, false)
		key_event(KEY_4, true)
		check(not hand.visible and field._harvest_cell != cell and field._ripe_glints[cell].visible, label + " · 취소 시 밭에 복원")
		key_event(KEY_4, false)
		work.advance(10)
		check(work.state == work.State.CANCELLED and work.progress == 0 and grid.can_harvest(cell) and grid.harvest_id(cell) == produce and grid.is_watered(cell) and grid.is_fertilized(cell), label + " · 도구 교체 시 작물 상태 보존")
		check(inv.quantity(produce) == 0 and inv.progression.history.count("harvest") == prior_count, label + " · 취소 후 지급 없음")
		inv.select_slot(slot)
		work.select_cell(cell)
		key_event(KEY_SPACE, true)
		player._physics_process(seconds - 0.01)
		check(work.is_working() and inv.quantity(produce) == 0, label + " · 완료 직전")
		player._physics_process(0.010001)
		check(not hand.visible and field._harvest_cell != cell, label + " · 완료 시 손과 밭 표시 정리")
		var after_harvest: bool = (grid.harvest_count(cell) == 1 and grid.can_water(cell)) if crop.harvests_per_plant > 1 else grid.can_plant(cell)
		check(work.state == work.State.COMPLETED and after_harvest, label + " · 지정 시간에 완료")
		Fixture.stand_by(player, neighbor)
		key_event(KEY_SPACE, true, true)
		player._physics_process(10)
		key_event(KEY_SPACE, false)
		check(not work.is_working() and grid.can_harvest(neighbor), label + " · 계속 눌러도 옆 포기는 보존")
		check(inv.quantity(produce) == 1 and inv.progression.history.count("harvest") == prior_count + 1, label + " · 한 포기와 행동 기록 한 번 지급")
		var funds: int = inv.money
		var price: int = crop.produce_sell_price * (2 if rare else 1)
		check(inv.sell({produce: 1}) and inv.money == funds + price, label + " · 수확물 판매 대금")
	if id == "pea" and slot == 0 and not rare:
		inv.add_item("axe")
		for item_id in ["spinach_seed", "watering_can", "axe"]:
			inv.assign_slot(3, item_id)
			inv.select_slot(3)
			work.select_cell(cell)
			key_event(KEY_SPACE, true)
			key_event(KEY_SPACE, false)
			game._process(0)
			check(not work.is_working() and inv.selected_id() == item_id and grid.can_harvest(cell) and inv.progression.history.count("harvest") == prior_count and game.get_node("HUD/WorkStatus").text == "완두콩 수확 · 괭이 필요", item_id + " · 도구 안내와 실패 상태 보존")
	game.free()

func check_seasonal_planting() -> void:
	var game = new_test_game()
	game.set_process(false)
	var grid = game.grid
	var inventory = game.inventory
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	player.set_physics_process(false)
	var cell: Vector2i = grid.bed_rect.get_center()
	grid.till(cell)
	inventory.progression.levels.farming = 4
	inventory.add_item("pea_seed")
	inventory.assign_slot(0, "pea_seed")
	inventory.select_slot(0)
	Fixture.stand_by(player, cell)
	game.calendar.advance(game.calendar.DAY_SECONDS * game.calendar.DAYS_PER_SEASON)
	game._process(0.0)
	var prior_count: int = inventory.progression.history.count("harvest")
	check(work.selected_cell == cell and work.action_hint() == "완두콩은 봄에 심을 수 있어요.", "비제철에도 밭을 대상으로 안내한다")
	check(not work.try_start(), "비제철 파종 시작 거절")
	game._process(0.0)
	check(game.get_node("HUD/WorkStatus").text == "완두콩은 봄에 심을 수 있어요.", "필드 작업 안내에 계절 안내 표시")
	check(inventory.quantity("pea_seed") == 1 and grid.planted_crop(cell) == null and inventory.progression.history.count("harvest") == prior_count, "비제철 거절은 씨앗·작물·행동 기록 보존")
	grid.season_id = "spring"
	check(work.try_start(), "제철 파종 시작")
	work.advance(0.99)
	grid.season_id = "summer"
	work.advance(0.02)
	check(not work.is_working() and grid.planted_crop(cell) == null and inventory.quantity("pea_seed") == 1 and inventory.progression.history.count("harvest") == prior_count, "파종 중 계절 경계에서 완료 거절")
	grid.season_id = "spring"
	check(grid.plant(cell, "pea_seed"), "봄에는 완두콩을 심는다")
	grid.season_id = "winter"
	check(grid.water(cell), "이미 심은 작물은 계절과 무관하게 물을 준다")
	grid.advance_growth(120.0)
	check(grid.can_harvest(cell) and grid.harvest_id(cell) in ["pea", "golden_pea"], "봄에 심은 완두콩은 겨울에도 일반 또는 희귀 완두콩으로 성숙한다")
	game.free()

func run() -> void:
	check_seasonal_planting()
	if "--play" not in OS.get_cmdline_user_args():
		var times := {
			"minari": [3.0, 1.5, 1.125], "scallion": [3.0, 1.5, 1.125], "spinach": [3.0, 1.5, 1.125],
			"bomdong": [3.0, 1.5, 1.125], "cucumber": [3.0, 1.5, 1.125],
			"lettuce": [4.0, 2.0, 1.5], "young_radish": [4.0, 2.0, 1.5],
			"autumn_radish": [5.0, 2.5, 1.875], "pea": [0.0, 0.0, 1.875],
			"strawberry": [3.0, 1.5, 1.125], "zucchini": [4.0, 2.0, 1.5],
			"sweet_potato": [5.0, 2.5, 1.875], "winter_carrot": [4.0, 2.0, 1.5],
		}
		for id: String in times:
			for slot in 3:
				for rare: bool in [false, true]:
					check_harvest_grade(id, slot, times[id][slot], rare)
	var scene = new_test_game()
	var inv = scene.inventory
	var grid = scene.grid
	var player = scene.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var ui = scene.get_node("HUD/Inventory")
	var args := OS.get_cmdline_user_args()
	inv.progression.levels.farming = 4
	var seconds: Array[int] = []
	var starting_seeds: Array[int] = []
	for id: String in CROPS:
		seconds.append(inv.catalog[id + "_seed"].crop.growth_seconds)
	for i in range(CROPS.size()):
		var seed: String = CROPS[i] + "_seed"
		check(inv.quantity(seed) == (6 if seed == "spinach_seed" else 0), seed + " 기본 수량")
		if seed != "spinach_seed":
			inv.add_item(seed, 5)
		else:
			inv.assign_slot(2, "")
		ui.set_inventory_open(true)
		ui.bag_slots[inv.bag_index(seed)].pressed.emit()
		ui._shortcut(i)
		ui.set_inventory_open(false)
		check(inv.slot_item(i) == seed, seed + " 가방에서 퀵슬롯 등록")
		starting_seeds.append(inv.quantity(seed))
	if "--play" in args:
		# 퀵슬롯을 하나 해제하면 맨손 경작도 확인할 수 있다.
		return
	player.set_physics_process(false)
	for i in range(CROPS.size()):
		var seed: String = CROPS[i] + "_seed"
		var cell: Vector2i = grid.bed_rect.position + Vector2i(i % 3, floori(i / 3.0))
		Fixture.stand_by(player, cell)
		inv.select_slot(i)
		var crop = inv.selected_item().crop
		check(crop.id == StringName(CROPS[i]) and crop.growth_seconds == seconds[i], "%s 설정 · id=%s growth=%d expected=%d" % [seed, crop.id, crop.growth_seconds, seconds[i]])
		check(inv.selected_item().buy_price > 0 and inv.catalog[CROPS[i]].sell_price == crop.produce_sell_price, seed + " 거래 단가")
		check(work.try_start() and work.active_action == "till" and work.active_tool == player.bare_hands_tool and inv.selected_slot == i, seed + " 미경작 칸은 선택 슬롯 유지 후 맨손 경작")
		work.cancel()
		check(grid.can_till(cell) and inv.quantity(seed) == starting_seeds[i], seed + " 맨손 경작 취소 후 씨앗 보존")
		grid.till(cell)
		if i == 0:
			grid.water(cell)
		check(work.try_start(), seed + " 작업 시작")
		work.advance(0.5)
		check(is_equal_approx(work.progress, 0.5) and grid.planted_seed(cell).is_empty(), seed + " 중간에 심지 않음")
		inv.select_slot((i + 1) % 4)
		inv.select_slot(i)
		check(work.state == work.State.CANCELLED and inv.quantity(seed) == starting_seeds[i], seed + " 씨앗 전환 즉시 취소")
		work.advance(2.0)
		check(grid.planted_seed(cell).is_empty() and work.progress == 0, seed + " 취소 후 늦은 완료 방지")
		check(work.try_start(), seed + " 재시작")
		work.advance(0.99)
		check(grid.planted_crop(cell) == null and inv.quantity(seed) == starting_seeds[i], seed + " 1초 직전 보존")
		work.advance(0.02)
		check(grid.planted_crop(cell) == crop and grid.planted_seed(cell) == seed, seed + " 작물 일치")
		work.advance(5.0)
		check(not work.try_start(), seed + " 중복 파종 거절")
		for j in range(CROPS.size()):
			check(inv.quantity(CROPS[j] + "_seed") == starting_seeds[j] - int(j <= i), seed + " 독립 수량")
	# 급수한 상추의 첫 성장 경계를 바로 전과 도달 시점에서 비교한다.
	var start: Vector2i = grid.bed_rect.position
	var first_stage: float = seconds[0] * 0.25
	scene._process(first_stage - 0.01)
	check(grid.growth_stage(start) == 0, "상추는 첫 성장 경계 직전까지 파종 상태")
	scene._process(0.01)
	check(grid.growth_stage(start) == 1, "상추는 성장 시간의 25%에서 발아")
	for i in range(1, CROPS.size()):
		var cell := start + Vector2i(i % 3, floori(i / 3.0))
		check(grid.growth_stage(cell) == 0, "마른 흙에서 기다린 시간은 성장 시간에 포함하지 않는다")
		grid.water(cell)
	var elapsed := first_stage
	for target: float in [15.0, 27.5, 30.0, 35.0, 41.25, 45.0, 52.49, 52.5, 54.99, 55.0, 59.99, 60.0, 69.99, 70.0, 119.99, 120.0, 134.99, 135.0, 137.5]:
		if target <= elapsed:
			continue
		scene._process(target - elapsed)
		elapsed = target
		for i in range(CROPS.size()):
			var cell := start + Vector2i(i % 3, floori(i / 3.0))
			var age := target if i == 0 else target - first_stage
			var expected := mini(4, floori(4.0 * age / seconds[i]))
			check(grid.growth_stage(cell) == expected, "%s 경과 %.2f초 단계 %d" % [CROPS[i], age, expected])
	var updates: Array[Vector2i] = []
	grid.tile_updated.connect(func(cell: Vector2i): updates.append(cell))
	scene._process(300.0)
	check(updates.is_empty(), "성숙한 작물은 마지막 단계를 유지한다")
	var view = scene.get_node("Farm/FarmView")
	check(view._ripe_glints.size() == CROPS.size(), "비료 없이 성숙한 네 작물에도 반짝임이 표시된다")
	check_fertilizer(view, grid)
	if "--capture" in args:
		player.configure(grid, 3.0, grid.bed_rect.end - Vector2i.ONE)
		await process_frame
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("res://assets/previews/spring_crops_game.png") == OK, "실행 화면 저장")
	var planting_sound: AudioStreamPlayer = scene.get_node("PlantingSound")
	if planting_sound.playing:
		await planting_sound.finished
	print("봄 작물 검증 %d개, 실패 %d개" % [checks, failures])
	quit(1 if failures else 0)

func check_fertilizer(view: Node2D, original: RefCounted) -> void:
	var grid = original.get_script().new(original.size, original.tile_size)
	view.configure(grid)
	check(view._ripe_glints.is_empty(), "새 밭에 이전 밭의 반짝임이 남지 않는다")
	var early: Vector2i = grid.bed_rect.position
	var late := early + Vector2i.RIGHT
	var plain := early + Vector2i.DOWN
	for cell in [early, late, plain]:
		grid.till(cell)
	grid.fertilize(early)
	for cell in [early, late, plain]:
		grid.plant(cell, "lettuce_seed")
	grid.advance_growth(60.0)
	check(grid.growth_stage(early) == 0, "비료가 있어도 마른 칸에서는 성장하지 않는다")
	for cell in [early, late, plain]:
		grid.water(cell)
	var full: float = grid.planted_crop(plain).growth_seconds
	var half := full / 2.0
	grid.advance_growth(half)
	grid.fertilize(late)
	check(grid.growth_stage(late) == 2 and grid.growth_stage(early) == 2, "시비 전의 성장량 유지")
	grid.advance_growth(full * 0.9 - half - 0.01)
	check(view._ripe_glints.is_empty(), "성숙 직전에는 반짝임이 없다")
	grid.advance_growth(0.01001)
	check(grid.can_harvest(early) and not grid.can_harvest(plain), "파종 직후 시비한 상추가 먼저 성숙")
	var glint: AnimatedSprite2D = view._ripe_glints[early]
	check(glint.is_playing() and glint.sprite_frames.get_animation_loop(glint.animation), "성숙 반짝임 반복")
	check(glint.position.y < grid.cell_center(early).y, "작물 위 반짝임 위치")
	grid.advance_growth(half * 0.1 - 0.01)
	check(not grid.can_harvest(late), "성장 도중 시비는 남은 시간에만 적용")
	grid.advance_growth(0.01001)
	check(grid.can_harvest(late) and view._ripe_glints.size() == 2, "중간 시비한 포기 성숙")
	view.configure(original)
	check(view._ripe_glints.size() == CROPS.size(), "이미 성숙한 밭을 다시 표시해도 작물마다 한 번만 표시한다")
