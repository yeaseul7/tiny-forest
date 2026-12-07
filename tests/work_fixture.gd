extends RefCounted

# 기둥을 칸 단위로 기록한 이전 저장을 사용해 울타리 충돌과 전용 모서리 원화를 검증한다.
static func restore_fenced_bed(grid: RefCounted, catalog: Dictionary) -> bool:
	var data: Dictionary = grid.snapshot()
	data.boundary.erase("peak_posts")
	var perimeter: Rect2i = grid.bed_rect.grow(1)
	for y in range(perimeter.position.y, perimeter.end.y):
		for x in range(perimeter.position.x, perimeter.end.x):
			var cell := Vector2i(x, y)
			if not grid.is_farmland(cell) and cell != grid.boundary.gate_cell():
				data.boundary.posts.append(cell)
	return grid.restore_snapshot(data, catalog)

# 밭 외곽에서도 울타리 안에 서도록 대상 중심에서 0.6칸 떨어진 위치를 사용한다.
static func stand_by(player: Node2D, cell: Vector2i, direction := Vector2i.DOWN) -> void:
	player.position = player.grid.cell_center(cell) - Vector2(direction) * player.grid.tile_size * 0.6
	player.facing = direction
	player.is_moving = false
	player.refresh_visual()
	player.get_node("Tilling").select_cell(cell)

static func point_at(game: Node, farm_position: Vector2) -> void:
	game._follow_player()
	var motion := InputEventMouseMotion.new()
	motion.position = game.get_node("Farm").get_global_transform_with_canvas() * farm_position
	game.get_viewport().push_input(motion, true)

# 농사 조작을 시험하는 새 회차는 실제 대화 입력으로 첫 인사를 먼저 마친다.
static func finish_first_greeting(game: Node) -> void:
	var greeting = game.get_node("FirstGreeting")
	if not greeting.visible:
		return
	if greeting.phase == greeting.Phase.APPROACH:
		greeting._process(3.0)
	for page in range(greeting.phase, greeting.Phase.NAME + 1):
		var press := InputEventAction.new()
		press.action = &"use_tool"
		press.pressed = true
		game.get_viewport().push_input(press, true)
		press.pressed = false
		game.get_viewport().push_input(press, true)
