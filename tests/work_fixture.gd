extends RefCounted

# 위치를 직접 지정하는 방문 테스트에서 마지막 이동 프레임과 정지를 구분한다.
static func finish_walk(game: Node) -> void:
	var player = game.get_node("Farm/Player")
	player.is_moving = true
	game._process(0.0)
	player.is_moving = false

# 희귀 수확처럼 연출과 함께 사라지는 노드도 포함한다. 반복 음악은 기다리지 않는다.
static func finish_scene(game: Node) -> void:
	var tree := game.get_tree()
	for sound in game.find_children("*", "AudioStreamPlayer", true, false):
		if not is_instance_valid(sound):
			continue
		if sound.stream is AudioStreamWAV:
			if sound.stream.loop_mode != AudioStreamWAV.LOOP_DISABLED:
				continue
		elif not sound.stream is AudioStreamMP3 or sound.stream.loop:
			continue
		while is_instance_valid(sound) and sound.playing and not sound.stream_paused:
			await tree.process_frame
	game.queue_free()
	await tree.process_frame

static func advance_to_season(game: Node, season_id: String) -> void:
	var calendar = game.calendar
	var ids: Array = calendar.SeasonCatalog.SEASONS.map(func(entry): return entry.id)
	assert(season_id in ids)
	var steps := posmod(ids.find(season_id) - ids.find(calendar.season_id), ids.size())
	calendar.advance(steps * calendar.DAYS_PER_SEASON * calendar.DAY_SECONDS)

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

# 회관 앞에서 먼저 기다려 주는 이장님을 따라 실제 이동 입력으로 입구에 도착한다.
static func follow_headman(game: Node) -> void:
	var greeting = game.get_node("FirstGreeting")
	var player = game.get_node("Farm/Player")
	var elder = game.get_node("Farm/Headman")
	var visit = elder.get_node("Visit")
	var gate: Vector2 = greeting.meeting_foot(game.grid)
	for frame in 120:
		visit.advance(1.0 / 60)
	for frame in 650:
		if greeting.phase != greeting.Phase.GUIDE:
			break
		var target: Vector2 = gate if elder.position.distance_to(gate) < game.grid.tile_size * 2 else elder.position
		var offset: Vector2 = (target - player.position) / game.grid.tile_size
		for action in player.MOVE_ACTIONS:
			Input.action_release(action)
		if absf(offset.x) > 0.35:
			Input.action_press("move_left" if offset.x < 0 else "move_right")
		if absf(offset.y) > 0.25:
			Input.action_press("move_up" if offset.y < 0 else "move_down")
		player._physics_process(1.0 / 60)
		visit.advance(1.0 / 60)
		greeting._process(1.0 / 60)
	for action in player.MOVE_ACTIONS:
		Input.action_release(action)

# 농사 조작을 시험하는 새 회차는 실제 대화 입력으로 첫 인사를 먼저 마친다.
static func finish_first_greeting(game: Node) -> void:
	var greeting = game.get_node("FirstGreeting")
	if not greeting.visible:
		return
	if greeting.phase == greeting.Phase.APPROACH:
		for frame in 300:
			if greeting.phase != greeting.Phase.APPROACH:
				break
			game.get_node("Farm/Headman/Visit").advance(0.1)
	for page in greeting.LINES.size():
		if not greeting.visible:
			break
		if greeting.phase == greeting.Phase.REASON:
			greeting.get_node("%OwnFarm").pressed.emit()
			continue
		if greeting.phase == greeting.Phase.GUIDE:
			follow_headman(game)
			continue
		if greeting.phase == greeting.Phase.LOOK:
			greeting._process(greeting.LOOK_SECONDS)
			continue
		if greeting.phase == greeting.Phase.IMPRESSION:
			greeting.get_node("%Eager").pressed.emit()
			continue
		if greeting.phase == greeting.Phase.NAME:
			greeting.name_field.text = "나리"
			greeting.name_field.text_submitted.emit("나리")
			continue
		var press := InputEventAction.new()
		press.action = &"use_tool"
		press.pressed = true
		game.get_viewport().push_input(press, true)
		press.pressed = false
		game.get_viewport().push_input(press, true)

	finish_small_home(game)

static func finish_small_home(game: Node, option := "Sleep") -> void:
	var event = game.get_node("Farm/SmallHome")
	var greeting = game.get_node("FirstGreeting")
	for tick in 300:
		if not event.active():
			return
		if greeting.get_node("%TentReplies").is_visible_in_tree():
			greeting.get_node("%" + option).pressed.emit()
		elif greeting.visible:
			greeting.get_node("%Next").pressed.emit()
		else:
			event._process(0.1)

# 실제 문 입력으로 입장하고, 실내 이동과 계산대 대화 입력을 순서대로 보낸다.
static func visit_shop(game: Node) -> void:
	var player = game.get_node("Farm/Player")
	player.position = game.grid.shop_door
	player.get_node("Tilling").clear_mouse_target()
	player.is_moving = false
	_use(game)
	await game.get_node("HouseEntry").finished
	var room = game.get_node("HUD/ShopRoom")
	Input.action_press("move_up")
	for step in 48:
		room._physics_process(1.0 / 60.0)
	Input.action_release("move_up")
	_use(game)
	await game.get_tree().create_timer(0.8).timeout

static func leave_shop_room(game: Node) -> void:
	var room = game.get_node("HUD/ShopRoom")
	Input.action_press("move_down")
	for step in 75:
		if not room.is_physics_processing():
			break
		room._physics_process(1.0 / 60.0)
	Input.action_release("move_down")
	_use(game)
	await game.get_node("HouseEntry").finished

static func _use(game: Node) -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = &"use_tool"
		event.pressed = pressed
		game.get_viewport().push_input(event, true)
