extends SceneTree

# 각 시선에서 두 번째 칸으로 가는 절대 방향. 순서는 가로 제작대, 세로 제작대다.
const SECOND_STEP := {
	Vector2i.UP: [Vector2i.RIGHT, Vector2i.UP],
	Vector2i.RIGHT: [Vector2i.RIGHT, Vector2i.DOWN],
	Vector2i.DOWN: [Vector2i.LEFT, Vector2i.DOWN],
	Vector2i.LEFT: [Vector2i.LEFT, Vector2i.UP],
}
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for look: Vector2i in SECOND_STEP:
		for rotation in 4:
			check_placement(look, rotation)
	print("제작대 시선 4 × 회전 4 · 실패 %d건" % failures)
	quit(1 if failures else 0)

func tap(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		root.push_input(event, true)

func check_placement(look: Vector2i, rotation: int) -> void:
	var game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	var grid = game.grid
	var inv = game.inventory
	var player = game.get_node("Farm/Player")
	var preview = game.get_node("Farm/Workbench")
	var standing := Vector2i(7, 7)
	player.position = grid.cell_center(standing)
	player.facing = look
	tap(KEY_2)
	check(not player.inventory_open and inv.selected_slot == 1 and inv.selected_id() == grid.BENCH_ITEM, "가방을 열지 않고 숫자 2로 시작 제작대 선택")
	for turn in rotation:
		tap(KEY_R)
	var first := standing + look
	var second: Vector2i = first + SECOND_STEP[look][rotation % 2]
	var area := Rect2i(first.min(second), (first - second).abs() + Vector2i.ONE)
	var bounds := Rect2(Vector2(area.position) * grid.tile_size, Vector2(area.size) * grid.tile_size)
	var side := Vector2i.DOWN if rotation % 2 == 0 else Vector2i.RIGHT
	var label := "시선 %s, 회전 %d · " % [look, rotation]
	for blocked: Vector2i in [first, second]:
		grid.forage[blocked] = inv.catalog.twig
		preview._process(0)
		check(preview._footprint == area and preview.self_modulate == Color(preview.BLOCKED, 0.58), label + "한 칸 막히면 같은 두 칸에 빨간 표시")
		tap(KEY_SPACE)
		check(not game.get_node("HUD/Notice").visible and not grid.bench_bounds.has_area() and inv.quantity(grid.BENCH_ITEM) == 1, label + "설치 거절과 수량 보존")
		grid.forage.erase(blocked)
	preview._process(0)
	check(preview._footprint == area and preview.self_modulate == Color(preview.ALLOWED, 0.58), label + "실제 두 칸에 초록 표시")
	check(preview.position + preview.offset * preview.scale == bounds.get_center() and preview.scale == Vector2.ONE * grid.tile_size / 32.0 * 0.75, label + "그림 중심과 75% 배율")
	check(preview._overlay.global_position == bounds.position and preview._overlay.bounds.size == bounds.size and preview._overlay.global_scale == Vector2.ONE, label + "실제 월드 점유 영역 전체에 가이드 정렬")
	check(preview.position.y == bounds.get_center().y + preview.texture.get_height() * preview.scale.y / 2.0, label + "회전 원화의 다리 끝으로 정렬")
	check(preview.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, label + "Nearest 필터")
	tap(KEY_1)
	preview._process(0)
	check(not preview.visible and inv.quantity(grid.BENCH_ITEM) == 1, label + "슬롯 전환으로 설치 취소·수량 보존")
	tap(KEY_2)
	preview._process(0)
	var frame: Texture2D = preview.texture
	check(frame == preview._views.get_frame_texture(&"default", rotation), label + "R 회전 원화")
	for cell: Vector2i in [first, second]:
		check(grid.can_move(cell + side, cell), label + "설치 전 두 칸에 진입 가능")
	tap(KEY_SPACE)
	check(grid.bench_bounds == bounds and inv.quantity(grid.BENCH_ITEM) == 0, label + "Space 설치 위치와 소비")
	check(inv.slot_item(1).is_empty() and inv.bag_index(grid.BENCH_ITEM) == -1, label + "설치 후 2번 슬롯과 가방에 제작대가 남지 않는다")
	check(preview.texture == frame and preview.position + preview.offset * preview.scale == bounds.get_center() and not preview._overlay.visible, label + "설치 후 원화와 중심 유지")
	for cell: Vector2i in [first, second]:
		check(not grid.can_move(cell + side, cell), label + "설치 후 두 칸에 진입 차단")
	check(grid.can_move(first + side, second + side), label + "제작대 옆 두 칸은 통행 가능")
	game.free()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
