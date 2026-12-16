extends SceneTree

var failures := 0
var checks := 0
var game: Node
var player: Node2D
var work: Node
var marker: Node2D
var shots := ""

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func aim(cell: Vector2i, facing: Vector2i) -> void:
	player.position = game.grid.cell_center(cell)
	player.facing = facing
	work.clear_mouse_target()
	player.refresh_visual()
	game._process(0.0)

func screen_at(cell: Vector2i, offset := Vector2.ZERO) -> Vector2:
	return game.get_node("Farm").get_global_transform_with_canvas() * (game.grid.cell_center(cell) + offset)

func hover_cell(cell: Vector2i, offset := Vector2.ZERO) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = screen_at(cell, offset)
	root.push_input(motion, true)

func click(cell: Vector2i, offset := Vector2.ZERO) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = screen_at(cell, offset)
		event.pressed = pressed
		root.push_input(event, true)

func capture(stage: String) -> void:
	if shots.is_empty():
		return
	await process_frame
	RenderingServer.force_draw(false)
	check(root.get_texture().get_image().save_png(shots.path_join(stage + ".png")) == OK, "실행 화면 저장 " + stage)

func check_target(cell: Vector2i, standing: Vector2i, action: String) -> void:
	aim(standing, cell - standing)
	await create_timer(0.25).timeout
	# 데스크톱 창이 처음 포커스를 얻으며 발생시킨 마우스 이동 뒤에 시선 상태를 확인한다.
	work.clear_mouse_target()
	player.refresh_visual()
	check(work.selected_cell == cell and work._action_at(cell) == action, "시선이 가리키는 작업 " + action)
	check(not marker.visible, "자동 선택에는 고정 표시 없음")
	hover_cell(cell)
	check(not marker.visible and work.selected_cell == cell, "커서 미리보기에는 금색 모서리가 없음")
	await capture(action + "-auto")
	# 윗칸에 보이는 기둥 머리를 클릭해도 실제 기둥의 밑동을 잡는다.
	click(cell, Vector2.UP * 19 if action == "lift_post" else Vector2.ZERO)
	var view = game.get_node("Farm/FarmView")
	check(work.work_cell == cell and work.active_action == action and work.is_working(), "클릭한 대상에서 작업 시작 " + action)
	check(not marker.visible and view.work_target == work.NO_CELL and view._target_opacity.is_empty(), "작업 첫 프레임에 대상 표시 숨김")
	await capture(action + "-click")
	work.advance(0.15)
	await capture(action + "-moving")
	hover_cell(standing)
	player.refresh_visual()
	click(standing)
	check(work.work_cell == cell and work.progress > 0.0, "작업 중 다른 칸을 가리키거나 클릭해도 진행 유지")
	check(not marker.visible and view.work_target == work.NO_CELL, "작업 중 커서를 옮겨도 테두리와 미리보기 숨김")
	await capture(action + "-locked")
	player.set_physics_process(false)
	work.advance(3.0)
	check(not marker.visible, "작업이 끝나 대상이 없어지면 고정 해제")

func check_retarget(center: Vector2i) -> void:
	game.inventory.select_slot(5)
	aim(center, Vector2i.RIGHT)
	click(center + Vector2i.RIGHT)
	work.cancel()
	hover_cell(center + Vector2i.UP)
	check(not marker.visible and work.selected_cell == center + Vector2i.UP, "취소 후 커서가 가리킨 칸만 예고")
	click(center + Vector2i.UP)
	check(not marker.visible and work.is_working() and work.work_cell == center + Vector2i.UP, "테두리 없이 두 번째 칸에서 즉시 시작")
	work.cancel()
	click(center + Vector2i.UP * 4)
	check(not marker.visible, "거리 밖 클릭은 표시 해제")
	click(center + Vector2i.RIGHT)
	Input.action_press("move_left")
	player._physics_process(0.01)
	Input.action_release("move_left")
	player._physics_process(0.0)
	check(not marker.visible and work.selected_cell != work.NO_CELL, "이동 후 자동 선택으로 복귀")

func check_tree() -> void:
	var view = game.get_node("Farm/FarmView")
	var grid = game.grid
	var cell: Vector2i = view._trees.keys().filter(func(c: Vector2i) -> bool: return grid.tree_at(c).size_class == 1)[0]
	var tree: Sprite2D = view._trees[cell]
	var foot: Vector2 = grid.tree_feet[cell]
	var trunk: Vector2 = foot - grid.cell_center(cell)
	var leaves: Vector2 = trunk + Vector2.UP * grid.tile_size * 1.6
	player.position = foot + Vector2.LEFT * grid.tile_size * 0.8
	player.facing = Vector2i.LEFT
	work.clear_mouse_target()
	player.refresh_visual()
	game._follow_player()
	check(work.selected_cell != cell, "혼자 있는 나무라도 등 뒤에서는 자동 선택하지 않는다")
	hover_cell(cell, trunk)
	check(work.selected_cell == cell and tree.modulate != Color.WHITE and not marker.visible, "줄기 위에서는 나무 자체를 밝힌다")
	hover_cell(cell, leaves)
	check(work.selected_cell == cell and not view._target_opacity.has(cell), "다른 칸에 그려진 잎도 같은 나무를 표시한다")
	await capture("tree-canopy")
	hover_cell(cell, trunk + Vector2(1.4, -3.1) * grid.tile_size)
	check(work.selected_cell != cell and tree.modulate == Color.WHITE, "잎 주변의 투명한 여백은 나무를 선택하지 않는다")
	click(cell, leaves)
	check(work.is_working() and work.active_action == "shake" and work.work_cell == cell, "잎을 직접 눌러 해당 나무 흔들기")
	work.advance(0.4)
	player.refresh_visual()
	check(not marker.visible and tree.modulate == Color.WHITE and view.work_target == work.NO_CELL, "흔드는 동안 밑동 테두리와 나무 강조 숨김")
	await capture("tree-working")
	work.cancel()
	hover_cell(cell, leaves)
	check(work.selected_cell == cell and tree.modulate != Color.WHITE, "흔들기 취소 후에도 움직이는 수관을 다시 선택한다")
	game.inventory.add_item("axe")
	game.inventory.assign_slot(0, "axe")
	game.inventory.select_slot(0)
	var use := InputEventAction.new()
	use.action = &"use_tool"
	use.pressed = true
	root.push_input(use, true)
	use.pressed = false
	root.push_input(use, true)
	check(work.is_working() and work.active_action == "chop" and not marker.visible and tree.modulate == Color.WHITE, "Space 벌목도 같은 나무에서 테두리 없이 시작한다")
	await capture("tree-chop")
	work.cancel()
	player.position = foot + Vector2.LEFT * grid.tile_size * 3.0
	game._follow_player()
	hover_cell(cell, leaves)
	check(work.selected_cell != cell and tree.modulate == Color.WHITE, "잎을 가리켜도 밑동이 멀면 작업할 수 없다")

func check_blocked_tree() -> void:
	var grid = game.grid
	var view = game.get_node("Farm/FarmView")
	var farm := game.get_node("Farm")
	var cell: Vector2i = view._trees.keys().filter(func(c: Vector2i) -> bool: return grid.tree_at(c).id == "big_tree")[0]
	var tree: Sprite2D = view._trees[cell]
	var foot: Vector2 = grid.tree_feet[cell]
	var trunk: Vector2 = foot - grid.cell_center(cell)
	var leaves: Vector2 = trunk + Vector2.UP * grid.tile_size * 1.6
	player.position = foot + Vector2.LEFT * grid.tile_size * 0.8
	player.facing = Vector2i.RIGHT
	work.clear_mouse_target()
	player.refresh_visual()
	game._process(0.0)
	var blocked_tint: Color = view.FIELD_THEME.get_color(&"tree_blocked", &"WorkTarget")
	check(work.selected_cell == cell and not farm.has_node("BlockedTreeHint") and tree.modulate == blocked_tint, "겨누기만 하면 큰 나무의 색조만 변경")
	check(game.get_node("HUD/WorkStatus").text.is_empty(), "불가 안내를 화면 모서리에 중복 표시하지 않음")
	hover_cell(cell, trunk)
	hover_cell(cell, leaves)
	check(work.selected_cell == cell and not farm.has_node("BlockedTreeHint"), "줄기와 잎에 커서를 옮겨도 안내가 뜨지 않음")
	for down in [true, false]:
		var space := InputEventKey.new()
		space.physical_keycode = KEY_SPACE
		space.pressed = down
		root.push_input(space, true)
	var hint := farm.get_node_or_null("BlockedTreeHint") as Label
	check(is_instance_valid(hint) and hint.is_visible_in_tree() and not work.is_working(), "Space로 벌목을 시도한 순간 안내 한 번 표시")
	if not is_instance_valid(hint):
		return
	var start_y := hint.position.y
	click(cell, leaves)
	check(farm.get_node_or_null("BlockedTreeHint") == hint and grid.tree_feet.has(cell), "같은 나무를 연타하면 기존 안내 하나만 유지")
	await create_timer(0.3).timeout
	check(hint.position.y < start_y, "안내가 나무 위로 떠오름")
	await capture("tree-blocked")
	await create_timer(0.6).timeout
	check(not farm.has_node("BlockedTreeHint"), "같은 나무를 겨누고 있어도 안내가 사라짐")
	click(cell, leaves)
	check(not farm.has_node("BlockedTreeHint") and not work.is_working(), "안내가 사라진 뒤에도 같은 대상을 연타하면 다시 표시하지 않음")
	hover_cell(cell, trunk + Vector2(1.4, -3.1) * grid.tile_size)
	hover_cell(cell, leaves)
	click(cell, leaves)
	check(farm.has_node("BlockedTreeHint") and not work.is_working(), "커서를 뗐다가 다시 겨누고 클릭하면 새 시도 안내 표시")
	game.inventory.add_item("felling_axe")
	game.inventory.assign_slot(5, "felling_axe")
	game.inventory.select_slot(5)
	work.update_target()
	check(work.selected_cell == cell and tree.modulate == view.FIELD_THEME.get_color(&"tree_preview", &"WorkTarget"), "같은 나무에서 벌목용 도끼로 바꾸면 불가 표시 즉시 해제")
	click(cell, leaves)
	check(work.is_working() and work.active_action == "chop", "벌목용 도끼는 같은 잎을 클릭해 벌목 시작")
	work.cancel()
	game.inventory.select_slot(0)
	player.position = foot + Vector2.LEFT * grid.tile_size * 3.0
	game._follow_player()
	hover_cell(cell, leaves)
	check(work.selected_cell != cell and tree.modulate == Color.WHITE, "벌목 거리 밖에서는 큰 나무 선택과 색조 해제")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		shots = args[0]
		DirAccess.make_dir_recursive_absolute(shots)
	root.size = Vector2i(704, 448) * (2 if args.size() > 1 and args[1] == "2" else 1)
	game = load("res://game/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	player = game.get_node("Farm/Player")
	player.set_physics_process(false)
	work = player.get_node("Tilling")
	marker = game.get_node("Farm/ClickFocus")
	var grid = game.grid
	var inv = game.inventory
	var west: Vector2i = grid.bed_rect.get_center() + Vector2i.LEFT * 2
	var post := west + Vector2i.UP
	inv.add_item(grid.FENCE_ITEM)
	inv.assign_slot(4, grid.FENCE_ITEM)
	inv.select_slot(4)
	check(grid.install_fence(post, post + Vector2i.LEFT, inv), "회수할 기둥 직접 설치")
	inv.add_item("mattock")
	inv.assign_slot(0, "mattock")
	inv.select_slot(0)
	await check_target(west, west + Vector2i.RIGHT, "expand")
	check(grid.is_farmland(west), "선택한 칸 개간 완료")
	inv.select_slot(5)
	check(inv.selected_id().is_empty(), "맨손으로 기둥 회수 준비")
	await check_target(post, post + Vector2i.LEFT, "lift_post")
	check(not grid.boundary.posts.has(post) and inv.quantity("wooden_fence") == 1, "선택한 기둥만 회수")
	check_retarget(grid.bed_rect.get_center())
	await check_tree()
	await check_blocked_tree()
	await preload("res://tests/work_fixture.gd").finish_scene(game)
	print("클릭 대상 검증 %d개, 실패 %d개" % [checks, failures])
	quit(1 if failures else 0)
