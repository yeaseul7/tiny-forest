extends SceneTree

const MAIN := preload("res://game/main.tscn")
const Events := preload("res://features/farm/crop_events.gd")
const Fixture := preload("res://tests/work_fixture.gd")
const OUT := "res://assets/previews/field_events/"
var game
var grid
var events
var player
var bird
var inv
var work
var cell: Vector2i
var ticket := 100
var draws := 0
var checks := 0
var failures := 0

func _initialize() -> void:
	preload("res://config/farm_weeds.tres").set("chance_percent", 0) # 이 테스트는 잡초 없는 밭을 사용한다.
	run.call_deferred()

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func draw_ticket() -> int:
	draws += 1
	return ticket

func setup() -> void:
	if is_instance_valid(game):
		game.free()
	game = MAIN.instantiate()
	root.add_child(game)
	game.set_process(false)
	grid = game.grid
	events = grid.events
	player = game.get_node("Farm/Player")
	player.set_physics_process(false)
	bird = game.get_node("Farm/FieldSparrow")
	inv = game.inventory
	work = player.get_node("Tilling")
	cell = grid.bed_rect.get_center()
	player.position = grid.cell_center(cell + Vector2i.DOWN * 2)
	player.refresh_visual()
	events.draw = draw_ticket
	ticket = 100
	draws = 0

func sow(target: Vector2i, id: String, water := true) -> void:
	grid.till(target)
	check(grid.plant(target, id + "_seed"), id + " 파종")
	if events.trigger_stages.has(target):
		events.trigger_stages[target] = 2
	if water:
		grid.water(target)

func sprout(id: String) -> void:
	sow(cell, id)
	grid.advance_growth(grid.current_growth_seconds(cell) * 0.5)

func ripen() -> void:
	grid.advance_growth(200.0)

func restore() -> void:
	var data: Dictionary = grid.snapshot()
	check(grid.restore_snapshot(data, inv.catalog), "밭 상태 복원")
	check(grid.snapshot() == data, "밭 저장 왕복 일치")

func check_rolls() -> void:
	for type in ["protected", "ordinary", "fruit", "first_strawberry"]:
		for value in [1, 2, 3, 7, 8, 10, 11, 100]:
			var rules := Events.new()
			rules.first_harvest = type != "protected"
			rules.strawberry_planted = type == "fruit"
			rules.plant(cell, &"spinach" if type == "ordinary" else &"strawberry")
			rules.draw = draw_ticket
			ticket = value
			var before := draws
			rules.roll(cell)
			rules.roll(cell)
			var waiting: bool = value in [8, 10] and type == "fruit"
			check(draws == before + int(type == "fruit") and (rules.states[cell] == Events.State.BIRD_WAIT) == waiting, "%s 경계값 %d" % [type, value])

func check_random_stages() -> void:
	setup()
	grid.season_id = "summer"
	events.first_harvest = true
	events.rng.seed = 133
	ticket = 8
	var seen := {}
	for trial in 20:
		grid.till(cell)
		grid.plant(cell, "cherry_tomato_seed")
		grid.water(cell)
		var stage: int = events.trigger_stages[cell]
		seen[stage] = true
		var trigger: float = grid.current_growth_seconds(cell) * stage / 4.0
		grid.advance_growth(trigger - 0.25)
		restore()
		check(events.trigger_stages[cell] == stage, "참새 추첨 직전 저장 복원")
		grid.advance_growth(100)
		check(events.states[cell] == Events.State.BIRD_WAIT and grid.can_harvest(cell), "예정된 단계에서 참새 추첨 후 정상 성숙")
		grid.remove_crop(cell)
	check(seen.size() == 3 and draws == 20, "세 성장 단계 중 한 번만 참새 추첨")

func check_first_harvest() -> void:
	setup()
	for y in 3:
		for x in 3:
			sow(grid.bed_rect.position + Vector2i(x,y), "spinach", false)
	ticket = 3
	grid.water(cell)
	ripen()
	Fixture.stand_by(player, cell)
	check(work.try_start(), "첫 맨손 수확 시작")
	work.cancel()
	check(not events.first_harvest and inv.progression.history.count("harvest") == 0, "수확 취소는 첫 수확이 아니다")
	check(work.try_start(), "첫 수확 재시작")
	work.advance(3)
	check(events.first_harvest and inv.progression.history.count("harvest") == 1, "수확물 입고 시 최초 수확")
	for target in events.states:
		grid.water(target)
	restore()
	grid.advance_growth(30)
	check(draws == 0 and events.trigger_stages.is_empty(), "시금치 아홉 포기에 밭 사건이 발생하지 않음")
	sprout("spinach")
	ripen()
	check(grid.can_harvest(cell) and draws == 0, "첫 수확 뒤에도 시금치가 중단 없이 성숙")

func capture(label: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(OUT + label + ".png") == OK, "실제 화면 " + label)

func check_birds() -> void:
	for id in ["strawberry", "cherry_tomato"]:
		setup()
		events.first_harvest = true
		ticket = 10
		if id == "cherry_tomato":
			grid.season_id = "summer"
		else:
			sprout(id)
			check(events.states[cell] == Events.State.DONE, "첫 딸기 새 면제")
			grid.remove_crop(cell)
			restore()
		sprout(id)
		check(events.states[cell] == Events.State.BIRD_WAIT, "새 당첨은 성숙까지 대기")
		restore()
		grid.rarity_rules = grid.rarity_rules.duplicate()
		grid.rarity_rules.unfertilized_percent = 0
		ripen()
		var far: Vector2 = grid.cell_center(cell + Vector2i.DOWN * 6)
		bird.advance(grid, far, 20, false)
		check(not bird.visible, "멀리 있는 플레이어에게 착지하지 않음")
		bird.advance(grid, player.position, 0, false)
		bird.advance(grid, player.position, 2, false)
		restore()
		game.get_node("HUD/Inventory").set_inventory_open(true)
		game._process(10)
		check(is_equal_approx(events.remaining[cell], 3), "가방 열면 접근 정지")
		game.get_node("HUD/Inventory").set_inventory_open(false)
		for modal in ["shop_open", "crafting_open"]:
			player.set(modal, true)
			game._process(10)
			check(is_equal_approx(events.remaining[cell], 3), modal + " 도중 접근 정지")
			player.set(modal, false)
		await capture("approach_" + id)
		var before: Dictionary = grid.snapshot()
		bird.advance(grid, events.bird_ground(grid, cell) + Vector2.DOWN * grid.tile_size, 0, false)
		check(grid.can_harvest(cell) and events.states[cell] == Events.State.DONE and bird.animation == &"fly", "한 칸 옆으로 접근하면 빈 부리로 이륙")
		if id == "strawberry":
			bird.advance(grid, far, 0.2, false)
			await capture("scared_sparrow")
		bird.advance(grid, far, 1, false)
		grid.restore_snapshot(before, inv.catalog)
		# 같은 프레임에 수확이 먼저 끝난 경우.
		check(grid.harvest(cell), "새보다 먼저 수확")
		bird.advance(grid, far, 5, false)
		check(events.pecking_cell == Events.NO_CELL and not events.recovering(cell), "이미 수확된 열매는 빼앗지 않음")
		grid.restore_snapshot(before, inv.catalog)
		var count: int = inv.progression.history.count("harvest")
		var produce_id: String = grid.harvest_id(cell)
		bird.advance(grid, player.position, 1.5, false)
		for i in 15:
			bird.advance(grid, player.position, 0.1, false)
			if i == 1 or i == 3:
				check(bird.animation == &"peck" and bird.frame == int(i == 1) and grid.can_harvest(cell), "열매에 닿고 다시 들기 전에는 피해 없음")
		bird.advance(grid, player.position, 0.00001, false)
		check(events.pecking_cell == cell and not grid.harvest(cell) and inv.quantity(produce_id) == 0 and inv.progression.history.count("harvest") == count, "새 피해가 먼저면 플레이어 보상·수확 불가")
		var changes := 0
		var last_frame: int = bird.frame
		for i in 20:
			bird.advance(grid, player.position, 0.1, false)
			check(bird.visible and bird.animation == &"peck" and bird.flight_left == 0, "피해 후 자리를 지키며 쪼기")
			if bird.frame != last_frame:
				changes += 1
				last_frame = bird.frame
			if id == "strawberry" and OS.has_environment("TF_PECK_FRAMES") and "--capture" in OS.get_cmdline_user_args():
				await process_frame
				await RenderingServer.frame_post_draw
				var frame_path := OS.get_environment("TF_PECK_FRAMES").path_join("bite-%02d.png" % i)
				check(root.get_texture().get_image().save_png(frame_path) == OK, "피해 후 반복 쪼기 캡처")
		check(changes >= 7, "2초간 머리를 내리고 드는 동작 반복")
		await capture("pecking_" + id)
		if id == "strawberry":
			grid.advance_growth(6)
			bird.advance(grid, far, 1, false)
			bird.advance(grid, events.bird_ground(grid, cell), 0, false)
			check(events.pecking_cell == Events.NO_CELL and events.recovering(cell) and bird.animation == &"fly", "쪼는 참새를 쫓아도 딸기 회복은 계속됨")
			bird.advance(grid, far, 1, false)
			await capture("green_strawberry")
			restore()
			grid.advance_growth(8.99)
			check(not grid.can_harvest(cell), "풋딸기가 15초 전에는 익지 않음")
			grid.advance_growth(0.011)
			check(grid.can_harvest(cell) and grid.harvest_id(cell) == produce_id and not grid.is_rare(cell), "재급수 없이 같은 일반 등급으로 회복")
			Fixture.stand_by(player, cell)
			check(work.try_start(), "회복한 딸기 수확")
			work.advance(5)
			check(grid.can_plant(cell) and inv.quantity(produce_id) == 1, "최종 딸기 한 개 보장")
		else:
			check(grid.harvest_count(cell) == 1 and not grid.is_watered(cell), "방울토마토 한 회차만 차감")
			var previous := draws
			for cycle in 2:
				grid.water(cell)
				ripen()
				check(grid.harvest(cell) and events.pecking_cell == Events.NO_CELL, "남은 토마토 수확 시 참새가 떠남")
			check(draws == previous and grid.can_plant(cell), "재성장 중 새 피해 중복 없음")

func check_harvest_race() -> void:
	for player_first in [true, false]:
		setup()
		events.first_harvest = true
		events.strawberry_planted = true
		ticket = 8
		sprout("strawberry")
		ripen()
		# 수확이 닿지만 새를 쫓는 한 칸보다는 먼 거리.
		player.position = grid.cell_center(cell) + Vector2.DOWN * grid.tile_size * 1.15
		work.select_cell(cell)
		var produce: String = grid.harvest_id(cell)
		events.advance_bird(grid, player.position, 0)
		events.advance_bird(grid, player.position, 4)
		check(work.try_start() and work.active_action == "harvest", "새 쪼기 직전 수확 작업 시작")
		if player_first:
			work.advance(3)
			events.advance_bird(grid, player.position, 1)
			check(grid.can_plant(cell) and inv.quantity(produce) == 1 and inv.progression.history.count("harvest") == 1, "같은 틱 수확 우선 시 실물·기록 한 번 지급")
		else:
			events.advance_bird(grid, player.position, 1)
			work.advance(3)
			check(events.recovering(cell) and inv.quantity(produce) == 0 and inv.progression.history.count("harvest") == 0 and not work.is_working(), "같은 틱 새 우선 시 진행 중 수확 취소")

func reopen(path: String) -> Node:
	var session = MAIN.instantiate()
	session.save_path = path
	session.legacy_calendar_path = path + ".calendar"
	session.process_mode = Node.PROCESS_MODE_DISABLED
	change_scene_to_node(session)
	await scene_changed
	return session

func check_disk_save() -> void:
	var path := "user://test-field-events-%d.save" % OS.get_process_id()
	var session := await reopen(path)
	var field = session.grid
	var model = field.events
	model.first_harvest = true
	var center: Vector2i = field.bed_rect.get_center()
	var weed := center + Vector2i.LEFT
	var pest := center + Vector2i.UP
	var waiting := center + Vector2i.RIGHT
	field.rarity_rules = field.rarity_rules.duplicate()
	field.rarity_rules.unfertilized_percent = 100
	var foot: Vector2 = field.cell_center(center + Vector2i.DOWN * 3)
	for target in [center, waiting, weed, pest]:
		field.till(target)
	# 첫 딸기 면제는 사용한 뒤의 저장과 사용하기 전의 옛 파일을 각각 확인한다.
	field.plant(center, "strawberry_seed")
	field.remove_crop(center)
	model.draw = func(): return 8
	for target in [center, waiting]:
		field.plant(target, "strawberry_seed")
		field.water(target)
	field.advance_growth(100)
	model.advance_bird(field, foot, 0)
	model.advance_bird(field, foot, 1.25)
	field.plant(weed, "spinach_seed")
	field.plant(pest, "lettuce_seed")
	for target in [weed, pest]:
		field.water(target)
		field.fertilize(target, session.inventory.catalog.fertilizer)
	field.advance_growth(12)
	session.inventory.add_item("pesticide", 2)
	check(session._save_game(), "참새와 성장 중 작물 저장")
	var before: Dictionary = field.snapshot()
	var disk := preload("res://game/game_save.gd").new()
	disk.path = path
	var old := disk.read(path)
	old.inventory.money = 137 # 백업이 아닌 이 파일이 선택됐는지 구분한다.
	for plot in old.farm.crops:
		if plot.cell == [weed.x, weed.y]:
			plot.event = 4 # 이전 저장의 잡초
	old.pest = {"pending_cell": [pest.x, pest.y], "cooldown": 0.0, "seen_intro": true, "rng": "1"}
	old.farm.pesticide = [{"cell": [weed.x, weed.y], "remaining": 70.0}]
	old.inventory.progression.recipes.append("recipe_pesticide")
	unload_current_scene()
	await process_frame
	check(disk.write(old), "이전 잡초·해충·농약 형식의 저장 파일 준비")
	session = await reopen(path)
	field = session.grid
	model = field.events
	check(field.snapshot() == before and model.first_harvest and model.strawberry_planted, "이전 사건을 지우고 작물·급수·비료·성장량 복원")
	check(session.inventory.money == 137 and session.inventory.quantity("pesticide") == 2 and not session.inventory.progression.recipes.has("recipe_pesticide"), "기존 소지품 수량 보존 및 폐지 제작법 정리")
	check(model.active_bird() == center and is_equal_approx(model.remaining[center], 3.75) and model.states[waiting] == Events.State.BIRD_WAIT, "기존 참새 접근·대기 상태 유지")
	check(not session.has_node("HUD/PestGame") and not session.has_node("HUD/WeedGame"), "밭 미니게임 진입점 제거")
	var elapsed: float = field._growth_elapsed[weed]
	field.advance_growth(1)
	check(field._growth_elapsed[weed] > elapsed and field._growth_elapsed[pest] > elapsed, "이전 잡초·해충 작물의 자동 성장 재개")
	check(session._save_game(), "이관한 농장 저장")
	var migrated := disk.read(path)
	check(not migrated.has("pest") and not migrated.farm.has("pesticide") and "recipe_pesticide" not in migrated.inventory.progression.recipes, "재저장 시 폐지 상태 제거")
	model.advance_bird(field, foot, 3.75)
	field.advance_growth(4.5)
	check(model.recovering(center) and session._save_game(), "딸기 회복 도중 종료")
	unload_current_scene()
	await process_frame
	session = await reopen(path)
	field = session.grid
	model = field.events
	check(model.pecking_cell == center and model.recovering(center) and is_equal_approx(model.remaining[center], 10.5), "세션 재시작 후 회복 시간 보존")
	var sparrow = session.get_node("Farm/FieldSparrow")
	sparrow.advance(field, foot, 1, false)
	check(sparrow.visible and sparrow.animation == &"peck" and model.states[waiting] == Events.State.BIRD_WAIT, "재접속 후 같은 칸에서 계속 쪼고 다른 새는 대기")
	field.advance_growth(10.51)
	check(field.can_harvest(center) and field.is_rare(center), "재접속 후에도 원래 희귀 등급으로 회복")
	unload_current_scene()
	await process_frame
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(path + suffix)

func run() -> void:
	root.size = Vector2i(704,448)
	if "--capture" in OS.get_cmdline_user_args():
		DirAccess.make_dir_recursive_absolute(OUT)
	setup()
	check_rolls()
	check_random_stages()
	check_first_harvest()
	check_harvest_race()
	await check_birds()
	game.free()
	await process_frame
	await check_disk_save()
	print("밭 사건 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
