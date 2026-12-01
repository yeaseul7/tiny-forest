extends SceneTree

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
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = key
		e.pressed = down
		root.push_input(e, true)

func click(button: Control) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = button.get_global_rect().get_center()
		e.button_index = MOUSE_BUTTON_LEFT
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		e.pressed = down
		root.push_input(e, true)

func run() -> void:
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var pests = scene.get_node("HUD/PestGame")
	var actor = scene.get_node("Farm/Player")
	var bag = scene.get_node("HUD/Inventory")
	var work = actor.get_node("Tilling")
	var grid = scene.grid
	var cell: Vector2i = grid.bed_rect.get_center()
	var next := cell + Vector2i.RIGHT
	var last := cell + Vector2i.DOWN
	pests.encounter_chance = 1.0
	pests.rng.seed = 23
	check(pests.beetle_texture == preload("res://assets/pests/leaf_beetle.png"), "기본 게임에 승인된 딱정벌레 PNG 연결")
	grid.till(cell)
	grid.plant(cell, "lettuce_seed")
	grid.advance_growth(60)
	pests._process(0)
	check(not pests.visible and pests.pending_cell == pests.NO_CELL, "마른 칸은 해충 추첨 대상에서 제외")
	grid.water(cell)
	grid.advance_growth(29)
	pests._process(0)
	check(not pests.visible, "새싹 전에는 미니게임이 열리지 않는다")
	bag.set_inventory_open(true)
	grid.advance_growth(1)
	pests._process(0)
	check(not pests.visible and pests.pending_cell == cell, "가방을 열었다면 발생을 보류")
	bag.set_inventory_open(false)
	work.select_cell(last)
	check(work.try_start(), "농사 작업 시작")
	pests._process(0)
	check(not pests.visible and work.is_working(), "농사 작업 도중에는 열리지 않는다")
	work.cancel()
	actor.shop_open = true
	pests._process(0)
	check(not pests.visible, "상점 이용 도중에는 열리지 않는다")
	actor.shop_open = false
	actor.position = grid.shop_door
	pests._process(0)
	check(not pests.visible, "밭을 벗어나면 보류")
	actor.position = grid.cell_center(cell)
	pests._process(0)
	check(pests.visible and actor.interaction_blocked and pests.bugs.size() == 3, "밭에 돌아오면 세 마리 등장")
	if "--play" in OS.get_cmdline_user_args():
		return
	tap(KEY_I)
	tap(KEY_3)
	tap(KEY_SPACE)
	Input.action_press("move_right")
	actor._physics_process(0.2)
	Input.action_release("move_right")
	check(not bag.panel.visible and scene.inventory.selected_slot == 0 and not work.is_working() and actor.position == grid.cell_center(cell), "미니게임 중 이동·농사·가방·퀵슬롯 입력 차단")
	var first_position: Vector2 = pests.bugs[0].position
	pests._process(0.25)
	check(first_position != pests.bugs[0].position, "벌레가 잎 위에서 이동한다")
	if "--capture" in OS.get_cmdline_user_args():
		await process_frame
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("res://assets/previews/pest_game.png") == OK, "실제 미니게임 화면 캡처")
	for bug in pests.bugs:
		var before: int = pests.caught
		click(bug)
		check(pests.caught == before + 1, "벌레 위치를 클릭하면 한 마리 포획")
		pests._catch(bug)
		check(pests.caught == before + 1, "이미 잡은 벌레의 입력은 무시")
	check(pests.caught == 3 and pests.showing_result and pests.get_node("%Title").text.contains("모두"), "움직이는 벌레 클릭·중복 포획 방지·성공")
	pests._process(2)
	check(not pests.visible and not actor.interaction_blocked and grid.planted_seed(cell) == "lettuce_seed" and scene.inventory.money == 0, "성공 후 밭 복귀와 재배·소지금 보존")
	grid.till(next)
	grid.plant(next, "spinach_seed")
	grid.water(next)
	grid.advance_growth(30)
	pests._process(0)
	check(not pests.visible and pests.pending_cell == pests.NO_CELL, "재발생 대기 중 다른 작물은 추첨하지 않는다")
	pests._process(pests.cooldown_seconds)
	grid.harvest(cell)
	grid.plant(cell, "lettuce_seed")
	grid.water(cell)
	grid.advance_growth(30)
	pests._process(0)
	check(pests.visible, "재파종한 작물에서 새 이벤트 발생")
	pests._process(pests.round_seconds)
	check(pests.showing_result and pests.get_node("%Title").text.contains("도망"), "시간 초과 결과")
	tap(KEY_ESCAPE)
	check(not actor.interaction_blocked and grid.is_watered(cell), "시간 초과 뒤에도 물과 작물 보존")
	grid.advance_growth(30)
	grid.harvest(cell)
	pests._process(pests.cooldown_seconds)
	grid.plant(cell, "lettuce_seed")
	grid.water(cell)
	grid.advance_growth(30)
	pests._process(0)
	click(pests.get_node("%Dismiss"))
	check(not pests.visible and not actor.interaction_blocked, "진행 중 건너뛰기")
	pests._process(pests.cooldown_seconds)
	grid.till(last)
	grid.plant(last, "pea_seed")
	grid.water(last)
	bag.set_inventory_open(true)
	grid.advance_growth(60)
	check(pests.pending_cell == last, "완두콩도 성장률에 맞춰 출현")
	grid.advance_growth(60)
	bag.set_inventory_open(false)
	pests._process(0)
	check(pests.pending_cell == pests.NO_CELL and not pests.visible, "이미 성숙한 작물의 대기 이벤트 폐기")
	grid.harvest(last)
	grid.plant(last, "pea_seed")
	grid.water(last)
	pests.encounter_chance = 0
	grid.advance_growth(60)
	pests._process(0)
	check(not pests.visible, "확률이 0이면 발생하지 않는다")
	scene.free()
	print("해충 미니게임 검증 %d개, 실패 %d개" % [checks, failures])
	quit(1 if failures else 0)
