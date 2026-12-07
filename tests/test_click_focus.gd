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

func hover_cell(cell: Vector2i) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = screen_at(cell)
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
	check(work.selected_cell == cell and marker.visible and marker.position == game.grid.cell_center(cell), "직접 클릭한 대상의 위치")
	var style = work.FocusStyle.WORK_POST if action == "lift_post" else work.FocusStyle.WORK_CELL
	check(marker._style == style and marker._elapsed == 0.0 and marker.is_processing(), "작업 종류에 맞는 모양과 모임 시작")
	player.set_physics_process(true)
	await capture(action + "-click")
	await create_timer(0.075).timeout
	await capture(action + "-moving")
	await create_timer(0.2).timeout
	check(marker.visible and not marker.is_processing() and marker._elapsed == marker.SETTLE_SECONDS, "모서리가 자리 잡으면 애니메이션 정지")
	var hover := InputEventMouseMotion.new()
	hover.position = screen_at(standing)
	root.push_input(hover, true)
	player.refresh_visual()
	check(marker.visible and marker.position == game.grid.cell_center(cell) and not marker.is_processing(), "마우스를 옮겨도 원래 대상에 고정")
	await capture(action + "-locked")
	click(cell)
	check(marker._elapsed == marker.SETTLE_SECONDS and not marker.is_processing(), "작업 중 재클릭은 연출과 진행을 재시작하지 않는다")
	check(work.is_working() and work.active_action == action, "선택한 대상에서 실제 작업 시작 " + action)
	click(standing)
	check(marker.visible and marker.position == game.grid.cell_center(cell), "작업 중 다른 클릭은 원래 대상에 고정")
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
	check(marker.visible and marker.position == game.grid.cell_center(center + Vector2i.UP), "두 번째로 클릭한 칸으로 즉시 이동")
	work.cancel()
	click(center + Vector2i.UP * 4)
	check(not marker.visible, "거리 밖 클릭은 표시 해제")
	click(center + Vector2i.RIGHT)
	Input.action_press("move_left")
	player._physics_process(0.01)
	Input.action_release("move_left")
	player._physics_process(0.0)
	check(not marker.visible and work.selected_cell != work.NO_CELL, "이동 후 자동 선택으로 복귀")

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
	game.free()
	print("클릭 대상 검증 %d개, 실패 %d개" % [checks, failures])
	quit(1 if failures else 0)
