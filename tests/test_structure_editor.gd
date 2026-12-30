extends "res://tests/test_mouse_placement.gd"

const Grid := preload("res://features/farm/farm_grid.gd")
var editor: PanelContainer
var shots := ""

func button(control: Button) -> void:
	await process_frame
	var at := control.get_global_rect().get_center()
	hover(at)
	click(at)
	await process_frame

func point_use(cell: Vector2i) -> void:
	hover(screen_at(cell))
	click(screen_at(cell))

func capture(label: String) -> void:
	if shots.is_empty():
		return
	await process_frame
	RenderingServer.force_draw(false)
	check(root.get_texture().get_image().save_png(shots.path_join(label + ".png")) == OK, "화면 캡처 " + label)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	shots = args[0] if not args.is_empty() else ""
	root.size = Vector2i(704, 448) * (int(args[1]) if args.size() > 1 else 1)
	start_game()
	await process_frame
	await create_timer(0.4).timeout
	var inv = game.inventory
	var grid = game.grid
	var standing: Vector2i = grid.home.position + Vector2i(4, 12)
	var old := standing + Vector2i.LEFT
	var dest := standing + Vector2i.UP
	stand(standing)
	equip(grid.Chest.ITEM, 2)
	check(grid.place_chest(old, standing, inv), "상자 설치")
	var chest = grid.chests[old]
	inv.add_item("chest_upgrade", 1)
	check(chest.expand(inv), "편집 전 24칸 확장")
	chest.store.put("wood", 3)
	editor = game.get_node("HUD/Inventory/%StructureEditor")
	var shortcut: Button = game.get_node("HUD/Inventory/%EditButton")
	await button(shortcut)
	check(editor.visible and not game.get_node("HUD/Inventory/%QuickSlotFrame").visible, "편집 단추로 열고 퀵슬롯 교체")
	hover(screen_at(old))
	editor._process(0)
	check(editor._feedback.visible and editor._feedback.hint.text == "나무 상자", "집기 전 대상 이름 표시")
	point_use(old)
	var original: AnimatedSprite2D = farm.get_node("Chests").sprites[old]
	check(editor.step == editor.Step.MOVE and editor.ghost.visible and is_equal_approx(original.modulate.a, 0.35), "첫 클릭부터 이동하며 흐린 원본 위에 집은 상자 표시")
	check(editor.item_id == grid.Chest.ITEM and not player.storage_open and editor.get_node("%Store").disabled and editor.get_node("%Discard").disabled, "내용물이 있는 상자는 이동만 허용")
	key(KEY_ESCAPE)
	check(editor.step == editor.Step.SELECTED and original.modulate.a == 1.0, "취소 즉시 원본과 선택 메뉴 복구")
	await process_frame
	var footprint: Rect2 = editor.guide.get_global_transform_with_canvas() * editor.guide.bounds
	var menu := editor.get_global_rect()
	check(absf(menu.get_center().x - footprint.get_center().x) <= 1 and absf(menu.position.y - footprint.end.y - 6) <= 1, "선택한 구조물 바로 아래에 편집 메뉴 정렬")
	check(editor.get_node("%Move").icon != null and editor.get_node("%Discard").icon != null, "이동과 폐기 아이콘")
	key(KEY_DELETE)
	check(editor.step == editor.Step.SELECTED, "비활성 폐기를 단축키로도 실행하지 않음")
	# 카메라가 대상에서 멀어질 때도 선택 메뉴는 보이는 농장 HUD 안에 둔다.
	var guide_position: Vector2 = editor.guide.position
	editor.guide.position += Vector2(5000, 5000)
	editor._process(0)
	check(editor.get_parent().get_global_rect().encloses(editor.get_global_rect()), "화면 모서리에서 편집 메뉴가 잘리지 않음")
	editor.guide.position = guide_position
	editor._process(0)
	await capture("selected")
	await button(editor.get_node("%Move"))
	hover(screen_at(dest))
	key(KEY_R)
	editor._process(0)
	check(editor.facing_index == 1 and editor.guide.allowed and editor.ghost.visible and grid.chests.has(old), "회전된 미리보기와 원본 상자 유지")
	var expanded := preload("res://assets/structures/chest_expanded_frames.tres")
	check(editor.ghost.texture == expanded.get_frame_texture(&"open_west", 0), "회전 미리보기에서 철띠 유지")
	var preview_save: Dictionary = grid.snapshot()
	check(preview_save.chests[0].x == old.x and preview_save.chests[0].facing == 0, "미리보기 중 저장은 기존 위치·방향")
	await process_frame
	var lattice = game.get_node("Farm/PlacementGround/Grid")
	check(not game.get_node("HUD/Inventory/%PlacementOverlay").is_visible_in_tree() and lattice.visible and lattice.modulate.a < 1.0, "이동 시 상단 제목과 범례 없이 옅은 격자만 표시")
	check(not editor.get_node("%Title").visible and not editor.warning.visible, "놓을 수 있는 자리에서는 하단 조작만 표시")
	check(editor.get_node("%MoveHere").theme_type_variation == &"MovePlay" and editor.get_node("%Rotate").theme_type_variation == &"MoveTab", "메인 화면과 동일한 놓기·회전 판자")
	check(not editor.get_node("%Store").is_visible_in_tree() and not editor.get_node("%Discard").is_visible_in_tree(), "보관·폐기는 더보기 안에만 표시")
	check(editor._feedback.arrow.visible and editor._feedback.arrow.text == "◀", "회전한 상자의 앞면 표시")
	var tools := editor.get_global_rect()
	for action in ["%MoveHere", "%Rotate", "%Cancel", "%More"]:
		var button_rect: Rect2 = editor.get_node(action).get_global_rect()
		check(tools.encloses(button_rect) and absf(tools.get_center().y - button_rect.get_center().y) <= 1, "조작 한 줄 정렬 " + action)
	await capture("move")
	key(KEY_ESCAPE)
	await process_frame
	check(not game.get_node("Farm/PlacementGround/Grid").visible, "이동 취소 후 선택 메뉴에서 격자 숨김")
	check(editor.step == editor.Step.SELECTED and grid.chests[old] == chest and chest.facing == 0, "이동 취소")
	await button(editor.get_node("%Move"))
	point_use(standing)
	await process_frame
	check(editor.step == editor.Step.MOVE and grid.chests.has(old), "막힌 자리 확정 거절")
	check(editor.warning.visible and editor.get_node("%MoveHere").disabled and tools == editor.get_global_rect(), "불가 사유를 표시해도 하단 조작 위치 고정")
	check(not editor.warning.get_global_rect().intersects(tools), "불가 사유와 조작 줄 분리")
	await capture("blocked")
	hover(screen_at(dest))
	key(KEY_R)
	key(KEY_SPACE)
	check(grid.chests.has(dest) and not grid.chests.has(old), "Space로 새 위치 확정")
	check(not editor.warning.visible, "이동 완료 시 불가 사유 제거")
	if not grid.chests.has(dest):
		game.free()
		quit(1)
		return
	check(grid.chests[dest] == chest and chest.facing == 1 and chest.store.total("wood") == 3 and editor.step == editor.Step.PICK, "상자 ID·내용물과 편집 모드 보존")
	var restored := Grid.new(grid.size, grid.tile_size)
	check(restored.restore_snapshot(grid.snapshot(), inv.catalog) and restored.chests[dest].snapshot() == chest.snapshot(), "이동한 상자의 저장 왕복")
	check(editor.get_node("%Undo").visible, "이동 직후 되돌리기")
	await capture("placed")
	player.position = grid.cell_center(old)
	await button(editor.get_node("%Undo"))
	check(grid.chests.has(dest) and editor.warning.visible, "원래 위치를 점유하면 되돌리기를 막고 이동 유지")
	player.position = grid.cell_center(standing)
	await button(editor.get_node("%Undo"))
	check(grid.chests.get(old) == chest and chest.facing == 0 and chest.store.total("wood") == 3 and not editor.get_node("%Undo").visible, "되돌리기로 위치·방향·내용물 복구")
	point_use(old)
	hover(screen_at(dest))
	var right := InputEventMouseButton.new()
	right.position = screen_at(dest)
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	root.push_input(right, true)
	check(editor.facing_index == 1 and editor.step == editor.Step.MOVE, "우클릭으로 한 번 회전")
	right.pressed = false
	root.push_input(right, true)
	point_use(dest)
	check(grid.chests.get(dest) == chest and chest.facing == 1, "클릭으로 이동 확정")
	point_use(dest)
	check(editor.step == editor.Step.MOVE and editor.ghost.visible, "이동한 상자를 클릭하면 바로 다시 이동")
	hover(screen_at(dest))
	key(KEY_R)
	check(editor.ghost.visible, "제자리에서도 회전 방향이 바뀌면 새 미리보기 표시")
	hover(screen_at(dest))
	key(KEY_ENTER)
	check(chest.facing == 2 and chest.cell == dest, "제자리 회전")
	var moved: AnimatedSprite2D = game.get_node("Farm/Chests").sprites[dest]
	check(moved.sprite_frames == expanded and moved.animation == &"open_north", "이동과 제자리 회전 후 철띠 유지")
	point_use(dest)
	editor._process(0.2)
	hover(screen_at(standing))
	editor._process(0.01)
	await button(editor.get_node("%Rotate"))
	check(editor.facing_index == 3 and editor.target == dest, "회전 버튼 클릭 시 대상 칸 유지")
	await button(editor.get_node("%MoveHere"))
	check(editor.step == editor.Step.PICK and chest.facing == 3 and chest.cell == dest, "놓기 버튼 클릭으로 제자리 회전 확정")
	var undo_key := InputEventKey.new()
	undo_key.keycode = KEY_Z
	undo_key.ctrl_pressed = true
	undo_key.pressed = true
	root.push_input(undo_key, true)
	check(chest.cell == dest and chest.facing == 2 and not editor.get_node("%Undo").visible, "Ctrl+Z로 마지막 제자리 회전만 되돌림")
	undo_key.pressed = false
	root.push_input(undo_key, true)
	chest.store.take("wood", 3)
	point_use(dest)
	await button(editor.get_node("%More"))
	check(editor.get_node("%Discard").is_visible_in_tree(), "더보기에서 폐기 선택")
	await button(editor.get_node("%Discard"))
	check(moved.modulate.a == 1.0 and not editor.ghost.visible, "폐기 확인 동안 이동 미리보기 해제")
	check(editor.step == editor.Step.DISCARD and editor.get_node("%Title").text.contains("나무 상자"), "폐기 전 대상 이름 확인")
	await capture("discard")
	await button(editor.get_node("%Cancel"))
	check(grid.chests.has(dest) and editor.step == editor.Step.SELECTED, "폐기 취소로 원본 유지")
	var count: int = inv.quantity(grid.Chest.ITEM)
	await button(editor.get_node("%Store"))
	check(not grid.chests.has(dest) and inv.quantity(grid.Chest.ITEM) == count + 1 and inv.bag_index(grid.Chest.ITEM) >= 0, "같은 상자가 퀵슬롯에 있어도 가방으로 회수")
	inv.assign_slot(0, grid.Chest.ITEM)
	inv.select_slot(0)
	check(grid.place_chest(old, standing, inv), "회수한 상자 다시 설치")
	inv.add_item("wood", inv.available("wood"))
	point_use(old)
	check(inv.available(grid.Chest.ITEM) > 0 and editor.get_node("%Store").disabled and not grid.remove_structure(grid.Chest.ITEM, old, inv, true) and grid.chests.has(old), "가방 가득 찼을 때 상자 보존")
	await button(editor.get_node("%More"))
	check(editor.get_node("%Discard").is_visible_in_tree(), "더보기에서 폐기 선택")
	await button(editor.get_node("%Discard"))
	await button(editor.get_node("%Confirm"))
	check(not grid.chests.has(old) and inv.quantity(grid.Chest.ITEM) == count and editor.visible, "폐기 한 번만 실행하고 편집 계속")
	var start: Vector2 = player.position
	Input.action_press("move_right")
	player._physics_process(0.1)
	Input.action_release("move_right")
	player._physics_process(0.0)
	check(player.position != start, "편집 중 보행")
	key(KEY_B)
	check(not editor.visible and game.get_node("HUD/Inventory/%QuickSlotFrame").visible, "B로 종료")
	key(KEY_K)
	check(player.inventory_open and not editor.visible, "K 숙련도 화면 유지")
	key(KEY_ESCAPE)
	key(KEY_B)
	check(editor.visible, "B로 다시 진입")
	await button(editor.get_node("%Done"))
	check(not editor.visible, "완료 단추로 종료")
	game.free()
	check_other_structures()
	await process_frame
	print("설치물 편집 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func check_other_structures() -> void:
	var grid := Grid.new(Vector2i(64, 64), 32)
	var inv := preload("res://features/inventory/inventory.gd").new(preload("res://config/initial_inventory.tres"))
	var standing := grid.home.position + Vector2i(4, 12)
	var start := standing + Vector2i.UP
	var end := standing + Vector2i.RIGHT
	inv.assign_slot(0, grid.BENCH_ITEM)
	inv.select_slot(0)
	check(grid.place_workbench(start, standing, inv), "목조 제작대 설치")
	var history := inv.progression.history.count("place", grid.BENCH_ITEM)
	check(not grid.remove_structure(grid.BENCH_ITEM, start, inv, false), "제작대 폐기 차단")
	var beside := start + Vector2i.LEFT
	check(grid.move_structure(grid.BENCH_ITEM, start, start, beside, 1, inv) and grid.bench_bounds.size == Vector2(32, 64), "원래 점유 칸과 겹쳐도 제작대 회전")
	check(grid.move_structure(grid.BENCH_ITEM, start, end, standing, 0, inv) and grid.can_move(standing, start) and not grid.can_move(standing, end), "제작대 이동 후 옛 충돌 해제")
	var overlap := end + Vector2i.RIGHT
	check(grid.move_structure(grid.BENCH_ITEM, end, overlap, overlap + Vector2i.DOWN, 0, inv) and grid.structure_kind_at(end).is_empty(), "두 칸 제작대를 기존 점유 칸에 걸쳐 한 칸 밀기")
	check(inv.progression.history.count("place", grid.BENCH_ITEM) == history and grid.remove_structure(grid.BENCH_ITEM, overlap, inv, true) and grid.can_move(standing, end), "설치 기록 중복 없이 제작대 보관")
	check(inv.assign_slot(0, grid.BENCH_ITEM) and grid.place_workbench(start, standing, inv), "보관한 제작대 재설치")
	check(not inv.progression.xp.has("installation") and grid.remove_structure(grid.BENCH_ITEM, start, inv, true), "이동과 보관 후 재설치로 경험치 중복 없음")
	for id: String in [grid.BUNDLE_ITEM, grid.FENCE_ITEM]:
		inv.add_item(id)
		inv.assign_slot(0, id)
		inv.select_slot(0)
		if id == grid.BUNDLE_ITEM:
			check(grid.place_bundle(start, standing, inv), "더미 설치")
		else:
			check(grid.install_fence(start, standing, inv), "기둥 설치")
			inv.add_item(id)
			inv.assign_slot(0, id)
			inv.select_slot(0)
			check(grid.install_fence(start + Vector2i.UP, start, inv) and not grid.boundary.connections(start).is_empty(), "인접 기둥 설치와 난간 연결")
		check(grid.move_structure(id, start, end, standing, 0, inv) and grid.structure_kind_at(start).is_empty(), "위치 변경 " + id)
		if id == grid.FENCE_ITEM:
			check(grid.boundary.connections(start + Vector2i.UP).is_empty() and grid.boundary.peak_posts == 2, "옛 난간 해제와 기록 유지")
		check(grid.remove_structure(id, end, inv, true) and inv.quantity(id) == 1, "하나로 보관 " + id)
	var plot := grid.bed_rect.get_center()
	inv.progression.levels.farming = 4
	inv.add_item(grid.SPRINKLER_ITEM)
	inv.assign_slot(0, grid.SPRINKLER_ITEM)
	inv.select_slot(0)
	for cell: Vector2i in [plot + Vector2i.LEFT, plot + Vector2i.RIGHT]:
		grid.till(cell)
	check(grid.place_sprinkler(plot, plot, inv) and grid.is_watered(plot + Vector2i.LEFT), "스프링클러 기존 급수")
	var vertex := plot + Vector2i.RIGHT
	check(grid.move_structure(grid.SPRINKLER_ITEM, plot, vertex, plot, 0, inv) and grid.is_watered(plot + Vector2i.RIGHT) and grid.is_watered(plot + Vector2i.LEFT), "이전 물기 유지와 새 범위 급수")
	check(grid.remove_structure(grid.SPRINKLER_ITEM, vertex, inv, true) and grid.sprinklers.is_empty(), "스프링클러 보관")
