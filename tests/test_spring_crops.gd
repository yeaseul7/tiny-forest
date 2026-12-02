extends SceneTree

const Fixture = preload("res://tests/work_fixture.gd")

const CROPS := ["lettuce", "spinach", "young_radish", "pea"]
const SECONDS := [60, 60, 90, 120]
var failures := 0
var checks := 0

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	var inv = scene.inventory
	var grid = scene.grid
	var player = scene.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var ui = scene.get_node("HUD/Inventory")
	var args := OS.get_cmdline_user_args()
	for i in range(CROPS.size()):
		var seed: String = CROPS[i] + "_seed"
		check(inv.quantity(seed) == (5 if i == 0 else 0), seed + " 기본 수량")
		if i > 0:
			inv.add_item(seed, 5)
		else:
			inv.assign_slot(2, "")
		ui.set_inventory_open(true)
		ui.bag_slots[inv.bag_index(seed)].pressed.emit()
		ui._shortcut(i)
		ui.set_inventory_open(false)
		check(inv.slot_item(i) == seed, seed + " 가방에서 퀵슬롯 등록")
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
		check(crop.id == StringName(CROPS[i]) and crop.growth_seconds == SECONDS[i], seed + " 설정")
		check(not work.try_start(), seed + " 미경작 칸 거절")
		grid.till(cell)
		if i == 0:
			grid.water(cell)
		check(work.try_start(), seed + " 작업 시작")
		work.advance(0.5)
		check(is_equal_approx(work.progress, 0.5) and grid.planted_seed(cell).is_empty(), seed + " 중간에 심지 않음")
		inv.select_slot((i + 1) % 4)
		inv.select_slot(i)
		check(work.state == work.State.CANCELLED and inv.quantity(seed) == 5, seed + " 씨앗 전환 즉시 취소")
		work.advance(2.0)
		check(grid.planted_seed(cell).is_empty() and work.progress == 0, seed + " 취소 후 늦은 완료 방지")
		check(work.try_start(), seed + " 재시작")
		work.advance(0.99)
		check(grid.planted_crop(cell) == null and inv.quantity(seed) == 5, seed + " 1초 직전 보존")
		work.advance(0.02)
		check(grid.planted_crop(cell) == crop and grid.planted_seed(cell) == seed, seed + " 작물 일치")
		work.advance(5.0)
		check(not work.try_start(), seed + " 중복 파종 거절")
		for j in range(CROPS.size()):
			check(inv.quantity(CROPS[j] + "_seed") == (4 if j <= i else 5), seed + " 독립 수량")
	# 물을 먼저 준 상추만 발아한 뒤 나머지 세 작물에 물을 준다.
	scene._process(15.0)
	var start: Vector2i = grid.bed_rect.position
	check(grid.growth_stage(start) == 1, "파종 전에 물을 준 상추가 15초에 발아한다")
	for i in range(1, CROPS.size()):
		var cell := start + Vector2i(i % 3, floori(i / 3.0))
		check(grid.growth_stage(cell) == 0, "마른 흙에서 기다린 시간은 성장 시간에 포함하지 않는다")
		grid.water(cell)
	var elapsed := 0.0
	for target: float in [15.0, 22.5, 30.0, 44.99, 45.0, 59.99, 60.0, 67.5, 89.99, 90.0, 119.99, 120.0]:
		scene._process(target - elapsed)
		elapsed = target
		for i in range(CROPS.size()):
			var cell := start + Vector2i(i % 3, floori(i / 3.0))
			var age := target + 15.0 if i == 0 else target
			var expected := mini(4, floori(4.0 * age / SECONDS[i]))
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
	grid.advance_growth(30.0)
	grid.fertilize(late)
	check(grid.growth_stage(late) == 2 and grid.growth_stage(early) == 2, "비료 이전의 경과 시간은 기본 배율이다")
	grid.advance_growth(17.5)
	check(view._ripe_glints.is_empty(), "성숙 전에는 반짝임이 없다")
	grid.advance_growth(0.5)
	check(grid.growth_stage(early) == 4 and grid.growth_stage(plain) == 3, "처음부터 비료를 준 상추만 48초에 성숙한다")
	var glint: AnimatedSprite2D = view._ripe_glints[early]
	check(glint.is_playing() and glint.sprite_frames.get_animation_loop(glint.animation), "성숙 반짝임이 반복 재생된다")
	check(glint.position.y < grid.cell_center(early).y, "반짝임은 작물 위에 놓인다")
	grid.advance_growth(5.5)
	check(grid.growth_stage(late) == 3, "성장 도중 비료를 주면 남은 시간에만 적용된다")
	grid.advance_growth(0.5)
	check(grid.growth_stage(late) == 4 and view._ripe_glints.size() == 2, "30초에 비료를 준 상추는 54초에 성숙한다")
	view.configure(original)
	check(view._ripe_glints.size() == CROPS.size(), "이미 성숙한 밭을 다시 표시해도 작물마다 한 번만 표시한다")
