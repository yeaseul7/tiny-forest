extends SceneTree

const MAIN := preload("res://game/main.tscn")
const Fixture := preload("res://tests/work_fixture.gd")
const BLOCK := "chopping_block"
const RECIPE := "recipe_chopping_block"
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

func open_farm() -> void:
	game = MAIN.instantiate()
	game.save_path = path
	game.legacy_calendar_path = path + ".legacy"
	change_scene_to_node(game)
	await scene_changed
	Fixture.finish_first_greeting(game)
	await process_frame

func capture(label: String) -> void:
	if "--capture" in OS.get_cmdline_user_args():
		await process_frame
		RenderingServer.force_draw(false)
		check(root.get_texture().get_image().save_png(path.get_base_dir().path_join(label + ".png")) == OK, label + " 화면 기록")

func status() -> String:
	game._process(0)
	return game.get_node("HUD/WorkStatus").text

func check_recipe() -> void:
	var inv = game.inventory
	var recipe: Resource = inv.progression.recipes[RECIPE]
	check(not inv.progression.recipes.has("recipe_twig") and not inv.progression.learned.has("recipe_twig"), "목조 제작대의 나뭇가지 가공 제작법 폐지")
	check(recipe.skill.is_empty() and recipe.price == 0 and recipe.materials == {"wood": 3}, "무료 · 목재 3개")
	check(not recipe.initial and not recipe.listed_in_shop and not recipe.learning_hint.is_empty(), "장작 받침대는 우디에게 전수")
	check(not inv.purchase(RECIPE) and not inv.progression.learned.has(RECIPE), "상점에서 구매 불가")
	var greeting = game.get_node("FirstGreeting")
	inv.progression.record_action("chop", "young_tree", "axe")
	game._open_woody_conversation()
	for i in 18:
		if not greeting.talking_to_woody: break
		tap(KEY_SPACE)
	check(not greeting.talking_to_woody and inv.money == 0 and inv.progression.learned.has(RECIPE), "우디에게 무료 습득")
	inv.add_item("wood", 3)
	check(inv.craft(RECIPE, 1) and inv.quantity(BLOCK) == 1 and inv.quantity("wood") == 0, "목재 3개로 장작 받침대 1개 제작")

func place_block() -> Vector2i:
	var inv = game.inventory
	var grid = game.grid
	var player = game.get_node("Farm/Player")
	var world = game.get_node("Farm/Chests")
	inv.assign_slot(0, BLOCK)
	tap(KEY_1)
	player.position = grid.cell_center(grid.bed_rect.get_center())
	player.facing = Vector2i.UP
	Fixture.point_at(game, grid.cell_center(player.occupied_cell() + player.facing))
	tap(KEY_SPACE)
	check(grid.blocks.is_empty() and inv.quantity(BLOCK) == 1, "농지에는 설치하지 않고 소비하지 않음")
	player.position = grid.cell_center(grid.bed_rect.end + Vector2i(1, 3))
	player.facing = Vector2i.RIGHT
	var target: Vector2i = player.occupied_cell() + player.facing
	# 월드 생성에 따라 생긴 채집물을 치워 빈 칸에서 설치를 검증한다.
	grid.forage.erase(target)
	game._process(0)
	Fixture.point_at(game, grid.cell_center(target))
	world._process(0)
	check(world.preview.visible and world.preview.texture == world.BLOCK and world._guide.allowed, "밭 밖 빈 칸의 받침대 미리보기")
	tap(KEY_SPACE)
	check(grid.blocks.size() == 1 and grid.blocks.has(target) and inv.quantity(BLOCK) == 0 and world.block_sprites.has(target), "Space로 한 칸에 설치하고 그림 표시")
	check(not grid.can_move(player.occupied_cell(), target) and grid.structure_kind_at(target) == BLOCK, "받침대는 통과할 수 없는 설치물")
	return target

func check_split(target: Vector2i) -> void:
	var inv = game.inventory
	check(inv.catalog["split_firewood"].display_name == "장작" and inv.catalog["twig"].display_name == "나뭇가지", "장작과 나뭇가지 이름 구분")
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	Fixture.point_at(game, game.grid.cell_center(target))
	tap(KEY_5)
	check(status() == "도끼를 들고 장작 받침대에서 목재를 쪼개세요.", "맨손이면 도끼 안내")
	tap(KEY_SPACE)
	check(not work.is_working(), "맨손으로는 쪼개지 않음")
	inv.add_item("axe")
	inv.assign_slot(2, "axe")
	tap(KEY_3)
	check(status() == "쪼갤 목재가 없어요.", "목재가 없으면 안내")
	tap(KEY_SPACE)
	check(not work.is_working(), "목재 없이 작업 시작 안 함")
	inv.add_item("wood", 2)
	check(status() == "클릭 / Space · 장작 쪼개기 · 목재 1개 → 장작 4개", "도끼와 목재가 있으면 쪼개기 안내")
	var twigs: int = inv.quantity("twig")
	tap(KEY_SPACE)
	check(work.is_working() and work.active_action == "split" and is_equal_approx(work._duration, 2.0) and work.work_animation == &"hoe", "손도끼로 2초 쪼개기 · 도끼 동작")
	work.advance(1.0)
	check(is_equal_approx(work.progress, 0.5) and inv.quantity("wood") == 2, "진행 중에는 목재 보존")
	await capture("splitting")
	check(work.cancel() and inv.quantity("wood") == 2 and inv.quantity("twig") == twigs and work.progress == 0.0, "취소 시 진행률 초기화와 자원 보존")
	tap(KEY_SPACE)
	work.advance(2.0)
	check(inv.quantity("wood") == 1 and inv.quantity("twig") == twigs and inv.quantity("split_firewood") == 4, "완료 시 목재 1개 → 장작 4개")
	check(inv.progression.history.count("split", "wood") == 1 and inv.progression.history.count("gather", "twig") == 0, "쪼개기 기록과 채집 기록 구분")
	work.advance(1.0)
	check(inv.quantity("wood") == 1 and inv.quantity("twig") == twigs and inv.quantity("split_firewood") == 4, "완료 후 중복 지급 없음")
	inv.add_item("felling_axe")
	inv.assign_slot(3, "felling_axe")
	tap(KEY_4)
	game._process(0)
	tap(KEY_SPACE)
	check(work.is_working() and is_equal_approx(work._duration, 1.5), "벌목용 도끼는 1.5초")
	tap(KEY_3)
	check(not work.is_working() and inv.quantity("wood") == 1, "장비 변경 시 취소")
	# 빈칸을 모두 채워 장작을 담을 수 없게 만든다.
	inv.add_item("pebble", inv.available("pebble"))
	inv.add_item("split_firewood", inv.available("split_firewood"))
	check(status() == "장작을 담을 공간이 부족해요.", "가방이 가득 차면 안내")
	tap(KEY_SPACE)
	check(not work.is_working() and inv.quantity("wood") == 1, "가방이 가득 차면 시작하지 않고 목재 보존")
	inv.sell({"pebble": inv.quantity("pebble")})
	inv.sell({"split_firewood": inv.quantity("split_firewood") - 4})

func check_save(target: Vector2i) -> void:
	check(game._save_game(), "설치된 받침대 저장")
	unload_current_scene()
	await process_frame
	await open_farm()
	var grid = game.grid
	var inv = game.inventory
	check(grid.blocks.size() == 1 and grid.blocks.has(target) and game.get_node("Farm/Chests").block_sprites.has(target), "재실행 후 같은 자리 복원")
	check(inv.quantity("split_firewood") == 4, "재실행 후 장작 수량 복원")
	check(inv.progression.learned.has(RECIPE), "제작법 습득 저장")
	check(grid.remove_structure(BLOCK, target, inv, true) and grid.blocks.is_empty() and inv.quantity(BLOCK) == 1, "회수하면 가방으로 돌아옴")
	var legacy: Dictionary = grid.snapshot()
	legacy.erase("blocks")
	check(grid.validate_snapshot(legacy, inv.catalog), "받침대 항목이 없는 이전 저장 허용")
	var saved: Dictionary = inv.snapshot()
	saved.progression.recipes.append("recipe_twig")
	var copy = inv.get_script().new(game.settings.inventory_settings)
	check(copy.restore_snapshot(saved) and not copy.progression.learned.has("recipe_twig"), "이전 저장의 나뭇가지 가공 제작법은 목록에서 제외")

func run() -> void:
	root.size = Vector2i(704, 448)
	var args := OS.get_cmdline_user_args()
	path = args[1] if args.size() >= 2 else "user://test-chopping-block-%d.save" % OS.get_process_id()
	await open_farm()
	check_recipe()
	var target := place_block()
	if failures == 0:
		await check_split(target)
		await check_save(target)
	unload_current_scene()
	await process_frame
	if args.is_empty():
		for suffix in ["", ".bak"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(path + suffix)
	print("장작 받침대 검증 %d개 · 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
