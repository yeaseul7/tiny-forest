extends SceneTree

var fails := 0
var checks := 0
var game: Node
var actor: Node2D
var panel: Control
var bench: Sprite2D
var inv: RefCounted

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		fails += 1
		push_error(message)

func key(code: Key) -> void:
	for pushed in [true, false]:
		var input := InputEventKey.new()
		input.keycode = code
		input.physical_keycode = code
		input.pressed = pushed
		root.push_input(input, true)

func click(at: Vector2) -> void:
	var hover := InputEventMouseMotion.new()
	hover.position = at
	root.push_input(hover, true)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)

func frames() -> void:
	await process_frame
	await process_frame

func check_ground_pixels() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var guide: Node2D = bench._overlay
	RenderingServer.force_draw(false)
	var with_guide := root.get_texture().get_image()
	guide.hide()
	RenderingServer.force_draw(false)
	var without_guide := root.get_texture().get_image()
	guide.show()
	var pixels := Vector2(with_guide.get_size()) / root.get_visible_rect().size
	var tile: Rect2 = guide.get_global_transform_with_canvas() * guide.bounds
	# 불투명한 제작대 몸통과 그 왼쪽의 드러난 잔디를 같은 지면 영역에서 비교한다.
	var body := Vector2i(tile.get_center() * pixels)
	var grass := Vector2i((tile.position + Vector2(2, tile.size.y * 0.5)) * pixels)
	check(with_guide.get_pixelv(body) == without_guide.get_pixelv(body), "바닥 표시를 켜도 제작대 몸통 픽셀 유지")
	check(with_guide.get_pixelv(grass) != without_guide.get_pixelv(grass), "제작대 옆 잔디에 바닥 표시 렌더링")

func check_alignment(plaque: Control, row: HBoxContainer) -> void:
	var center := Vector2(plaque.get_global_rect().get_center().x, row.get_global_rect().get_center().y)
	var spacing := row.get_theme_constant("separation")
	var first_edge := 0.0
	var last_edge := 0.0
	var first := true
	for group: Control in row.get_children():
		if not group.visible:
			continue
		var rect := group.get_global_rect()
		if first:
			first_edge = rect.position.x
			first = false
		else:
			check(is_equal_approx(rect.position.x - last_edge, spacing), "조작 묶음의 일정한 가로 간격")
		last_edge = rect.end.x
		for element: Control in group.get_children():
			if element.visible:
				check(absf(element.get_global_rect().get_center().y - center.y) <= 0.5, "키캡·아이콘·글자의 세로 중심")
	check(absf((first_edge + last_edge) * 0.5 - center.x) <= 0.5, "첫 키캡과 마지막 문구의 좌우 여백 대칭")

func capture(state: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 1 and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var path := args[0].path_join("%s-%d-%s.png" % [TranslationServer.get_locale(), root.size.x, state])
		var screen := root.get_texture().get_image()
		if screen.get_width() > root.size.x or screen.get_height() > root.size.y:
			screen = screen.get_region(Rect2i(Vector2i.ZERO, root.size.min(screen.get_size())))
		check(screen.save_png(path) == OK, "실행 화면 저장")

func run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(704, 448)
	game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	actor = game.get_node("Farm/Player")
	panel = game.get_node("HUD/Inventory/%PlacementPanel")
	bench = game.get_node("Farm/Workbench")
	inv = game.inventory
	await frames()
	check(not panel.is_visible_in_tree(), "맨손으로 시작할 때 설치 패널 숨김")
	key(KEY_2)
	await frames()
	var plaque := panel.get_node("Plaque") as Control
	var frame := game.get_node("HUD/Inventory/%QuickSlotFrame") as Control
	var row := plaque.get_node("Contents/Actions") as HBoxContainer
	check(panel.is_visible_in_tree() and plaque.tooltip_text == tr("밭 밖의 잔디나 흙길에서 빈 두 칸을 선택하세요."), "첫 제작대의 설치 장소를 명패 툴팁에 안내")
	var rotate_icon: TextureRect = row.get_node("Rotate/Icon")
	check(rotate_icon.is_visible_in_tree() and rotate_icon.texture == preload("res://assets/ui/placement_rotate.png") and row.get_node("RotateDivider").visible, "회전 가능한 제작대에 회전 아이콘과 구분선 표시")
	check(row.get_node("Place/Icon").is_visible_in_tree() and row.get_node("Place/Or").is_visible_in_tree(), "Space와 마우스 설치 안내")
	var lattice := game.get_node("Farm/PlacementGround/Grid") as Node2D
	var overlay := game.get_node("HUD/Inventory/%PlacementOverlay") as Control
	check(overlay.is_visible_in_tree() and lattice.visible and lattice.cells.has_area(), "설치 모드 명패·범례·월드 격자 표시")
	var rotating_width := plaque.size.x
	check(row.get_node("Rotate").visible and row.get_node("Rotate/Key").text == "R" and row.get_node("Place/Key").text == "Space" and row.get_node("Cancel/Key").text == "ESC", "회전과 확인·취소 키캡")
	var rotate_caption := row.get_node("Rotate/Caption") as Label
	check(rotate_caption.is_visible_in_tree() and rotate_caption.text == tr("회전"), "R 키캡 옆에 현재 언어의 회전 문구 표시")
	check_alignment(plaque, row)
	check(plaque.get_global_rect().end.y <= frame.global_position.y - 3 and absf(plaque.get_global_rect().get_center().x - frame.get_global_rect().get_center().x) <= 1, "퀵슬롯 바로 위 중앙 정렬")
	check(not game.get_node("HUD/Inventory/%SkillsButton").get_global_rect().intersects(plaque.get_global_rect()), "숙련도 버튼과 설치 안내 분리")
	check(game.get_node("HUD/WorkStatus").text.is_empty(), "설치 중 중복 조작 안내 숨김")
	check(not bench._allowed and not bench._overlay.allowed and bench._overlay.is_visible_in_tree(), "농지에서는 빨간 점유 영역 표시")
	var ground := game.get_node("Farm/PlacementGround") as Node2D
	for guide: Node2D in [bench._overlay, game.get_node("Farm/Chests")._guide, game.get_node("Farm/Sprinklers").guide, game.get_node("Farm/FarmView")._fence_guide]:
		check(guide.get_parent() == ground and not guide.top_level, "모든 설치 영역은 농장 지면 레이어에 표시")
	await capture("blocked")
	Input.action_press("move_left")
	for step in 20:
		actor._physics_process(1.0 / 60.0)
	Input.action_release("move_left")
	actor._physics_process(0)
	await frames()
	check(bench._allowed and bench._overlay.allowed, "빈 잔디에서는 초록색 미리보기")
	check_ground_pixels()
	var footprint: Rect2 = bench._overlay.get_global_transform_with_canvas() * bench._overlay.bounds
	check(not footprint.intersects(plaque.get_global_rect()) and not footprint.intersects(frame.get_global_rect()), "시작 밭 옆의 미리보기와 설치 안내·퀵슬롯 분리")
	await capture("allowed")
	var old_size: Vector2 = bench._overlay.bounds.size
	var old_texture := bench.texture
	key(KEY_R)
	check(bench._overlay.bounds.size == Vector2(old_size.y, old_size.x) and actor.placement.rotation_index == 1 and bench.texture != old_texture, "R 입력 즉시 설치물 그림과 점유 영역 회전")
	check(bench._overlay.find_children("*", "Sprite2D", true, false).is_empty(), "회전 후에도 지면 화살표 없음")
	await frames()
	await capture("rotated")
	click(plaque.get_global_rect().get_center())
	key(KEY_SPACE)
	await frames()
	check(not game.grid.bench_bounds.has_area() and inv.quantity("workbench") == 1 and panel.visible, "가이드 위 입력이 월드 설치로 전달되지 않음")
	actor.get_node("Tilling").clear_mouse_target()
	key(KEY_ESCAPE)
	await frames()
	check(not panel.visible and not bench.is_visible_in_tree() and not bench._overlay.is_visible_in_tree() and inv.quantity("workbench") == 1, "Esc로 아이템을 보존하고 패널·미리보기·지면 안내 해제")
	check(not overlay.visible and not lattice.visible, "설치 취소 시 범례와 격자 숨김")
	key(KEY_SPACE)
	check(not game.grid.bench_bounds.has_area(), "취소한 설치가 이어지지 않음")
	key(KEY_2)
	await frames()
	check(panel.visible and bench.is_visible_in_tree(), "같은 슬롯을 다시 선택해 설치 재개")
	game.get_node("HUD/Controls").open_help()
	check(not panel.is_visible_in_tree() and not bench.is_visible_in_tree(), "도움말로 일시 정지해도 이전 미리보기와 패널 숨김")
	key(KEY_ESCAPE)
	await frames()
	check(panel.visible and bench.visible, "도움말을 닫으면 설치 모드 복귀")
	inv.add_item("wooden_chest")
	inv.assign_slot(4, "wooden_chest")
	key(KEY_5)
	await frames()
	check(panel.visible and rotate_icon.is_visible_in_tree() and plaque.tooltip_text.is_empty(), "상자 설치 가이드에 R 회전 표시")
	check_alignment(plaque, row)
	var chests = game.get_node("Farm/Chests")
	var chest_cell: Vector2i = actor.placement.target_cell()
	for facing in [2, 3, 0, 1]:
		key(KEY_R)
		var animation: StringName = chests.FACING_ANIMATIONS[facing]
		check(chests.preview.visible and chests.preview.texture == chests.FRAMES.get_frame_texture(animation, 0), "R로 상자의 네 방향 미리보기 순환")
		check(chests._guide.bounds.size == Vector2.ONE * game.grid.tile_size and actor.placement.target_cell() == chest_cell, "회전 중 점유 영역과 설치 칸 유지")
	await capture("chest")
	key(KEY_ESCAPE)
	await frames()
	check(not panel.visible and inv.quantity("wooden_chest") == 1, "상자 회전 후 취소 시 수량 보존")
	for id in ["wooden_fence", "sprinkler", "twig_bundle"]:
		inv.add_item(id)
		inv.assign_slot(4, id)
		key(KEY_5)
		await frames()
		check(panel.visible and not row.get_node("Rotate").is_visible_in_tree() and row.get_node("Place").is_visible_in_tree() and row.get_node("Cancel").is_visible_in_tree(), "고정 설치물의 설치·취소 가이드 · " + id)
		check(not rotate_icon.is_visible_in_tree() and not row.get_node("RotateDivider").visible and plaque.size.x < rotating_width, "고정 설치물은 회전 안내 자리까지 접음 · " + id)
		key(KEY_R)
		check(actor.placement.rotation_index == 1, "고정 설치물 회전 방지")
		key(KEY_ESCAPE)
		await frames()
		check(not panel.visible and inv.quantity(id) == 1, "고정 설치물 취소 시 수량 보존")
	game.free()
	await process_frame
	print("설치 패널 검증 %d개, 실패 %d개" % [checks, fails])
	quit(int(fails > 0))
