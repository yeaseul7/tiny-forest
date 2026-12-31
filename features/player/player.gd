extends Node2D

signal weed_grip_changed(cell: Vector2i, standing: Vector2i)
signal tree_grip_changed(cell: Vector2i, lean: float)

signal tile_changed(cell: Vector2i)
signal door_entered(door: StringName)

const MOVE_ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down"]
const Stamina := preload("res://features/player/stamina.gd")

var current_cell: Vector2i:
	get: return occupied_cell()
var is_moving := false
var displayed_foot: Vector2:
	get: return position + $Visual.position
var grid: RefCounted
var tiles_per_second: float
var facing := Vector2i.DOWN
var diagonal_aim := Vector2i.ZERO
var inventory_open := false
var crafting_open := false
var storage_open := false
var shop_open := false
var greeting_open := false
# 농장 안내 중에는 대화 잠금을 유지하고 걷기만 허용한다.
var following_headman := false
var menu_or_dialogue_open: bool:
	get: return storage_open or inventory_open or shop_open or crafting_open or greeting_open
var _bench_approach := Vector2.INF
const NO_FIRE := Vector2i(-1, -1)
var _rest_fire := NO_FIRE
var on_ground := false
var by_fire: bool:
	get: return _rest_fire != NO_FIRE
var is_seated: bool:
	get: return on_ground or by_fire or _bench_approach.is_finite()
var standing_position: Vector2:
	get: return _bench_approach if _bench_approach.is_finite() else position
var standing_facing: Vector2i:
	get: return occupied_cell() - grid.cell_at(_bench_approach) if _bench_approach.is_finite() else facing
var interaction_blocked: bool:
	get: return menu_or_dialogue_open or is_seated
var stamina := Stamina.new()
var walking_speed: float:
	get: return tiles_per_second * Stamina.EXHAUSTED_SPEED_RATIO if stamina.exhausted else tiles_per_second
var inventory: RefCounted
var placement: Node
var residents: Node
var bare_hands_tool: Resource = preload("res://config/bare_hands.tres")
var _gripping_tree := false
var _equipped_id: String = ""
var _held_move_keys: Dictionary[Key, StringName] = {}
var _pending_direction := Vector2i.ZERO

func _ready() -> void:
	# 주민이 가까이 온 농부를 바라볼 때 찾는다.
	add_to_group(&"farmer")
	get_window().focus_exited.connect(_clear_movement_input)
	$Visual.frame_changed.connect(_sync_held_item)
	$Visual.frame_changed.connect($Tilling.on_work_frame_changed)

func configure(farm_grid: RefCounted, speed: float, start_cell: Vector2i, equipment: Resource = null) -> void:
	assert(speed > 0.0 and farm_grid.contains(start_cell))
	if grid != farm_grid:
		residents = null
	grid = farm_grid
	tiles_per_second = speed
	_bench_approach = Vector2.INF
	_rest_fire = NO_FIRE
	on_ground = false
	is_moving = false
	_pending_direction = Vector2i.ZERO
	position = grid.cell_center(start_cell)
	diagonal_aim = Vector2i.ZERO
	facing = Vector2i.DOWN
	$Tilling.configure(self, grid, equipment if equipment != null else selected_equipment())
	$Visual.configure_display(grid.tile_size)
	$FireSeat.scale = Vector2.ONE * grid.tile_size / 40.0
	$WorkIndicator.scale = Vector2.ONE * grid.tile_size / 32.0
	refresh_visual()
	tile_changed.emit(current_cell)

func bind_inventory(model: RefCounted, bare_hands: Resource) -> void:
	inventory = model
	bare_hands_tool = bare_hands
	inventory.changed.connect(_sync_equipment)
	_sync_equipment()

func selected_equipment() -> Resource:
	if inventory == null or inventory.selected_id().is_empty():
		return bare_hands_tool
	return inventory.selected_item().tilling_tool

func _sync_equipment() -> void:
	var id: String = inventory.selected_id()
	if id != _equipped_id or $Tilling.tool != selected_equipment():
		if id != _equipped_id:
			$Tilling.cancel()
		$Tilling.set_tool(selected_equipment())
		_equipped_id = id
	refresh_visual()

func face_guide(foot: Vector2) -> void:
	_clear_movement_input()
	is_moving = false
	var offset := foot - position
	facing = Vector2i(signf(offset.x), 0) if absf(offset.x) >= absf(offset.y) else Vector2i(0, signf(offset.y))
	diagonal_aim = Vector2i.ZERO
	refresh_visual()

# 대화 연출이 발 위치를 정하는 동안에도 평소와 같은 이동 프레임과 타일 신호를 사용한다.
func walk_with_guide(foot: Vector2) -> void:
	var previous := occupied_cell()
	var direction := foot - position
	if direction.is_zero_approx():
		return
	position = foot
	is_moving = true
	_face_movement(Vector2i(signf(direction.x), 0) if absf(direction.x) > absf(direction.y) else Vector2i(0, signf(direction.y)))
	if occupied_cell() != previous:
		tile_changed.emit(occupied_cell())
	refresh_visual()

func finish_dialogue() -> void:
	_clear_movement_input()
	greeting_open = false

func _can_rest_in_field() -> bool:
	if interaction_blocked or is_moving or $Tilling.is_working() or placement == null or placement.editing or placement.active():
		return false
	return true

func can_rest_at(cell: Vector2i) -> bool:
	return grid.campfires.get(cell, 0.0) > 0.0 and not grid.raining and occupied_cell().distance_squared_to(cell) == 1 and not grid.crosses_fence(position, grid.cell_center(cell))

func nearby_fire() -> Vector2i:
	if not _can_rest_in_field() or grid.campfires.is_empty():
		return NO_FIRE
	for direction: Vector2i in [facing, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var cell := occupied_cell() + direction
		if can_rest_at(cell):
			return cell
	return NO_FIRE

func sit_by_fire(cell := NO_FIRE) -> bool:
	if cell == NO_FIRE:
		cell = nearby_fire()
	if not _can_rest_in_field() or cell == NO_FIRE or not can_rest_at(cell):
		return false
	_rest_fire = cell
	_begin_rest()
	return true

func sit_on_ground() -> bool:
	if not _can_rest_in_field():
		return false
	on_ground = true
	$Visual.speed_scale = 1.0
	$Visual.play(&"sit_ground")
	_begin_rest()
	return true

func _begin_rest() -> void:
	_clear_movement_input()
	$Tilling.clear_mouse_target()
	refresh_visual()

func advance_rest(delta: float, sleeping: bool) -> void:
	var mode := Stamina.Rest.NONE
	if by_fire:
		if not can_rest_at(_rest_fire):
			stand_up()
			return
		# 마지막 프레임에는 남은 연료 시간만 회복에 반영한다.
		delta = minf(delta, grid.campfires[_rest_fire])
		mode = Stamina.Rest.FIRE
	elif sleeping:
		mode = Stamina.Rest.BED
	elif on_ground:
		mode = Stamina.Rest.GROUND
	elif is_seated:
		mode = Stamina.Rest.BENCH
	elif _can_rest_in_field():
		mode = Stamina.Rest.STANDING
	stamina.rest(delta, mode)

func holds_skewer(cell: Vector2i) -> bool:
	return by_fire and _rest_fire == cell and cell.y == occupied_cell().y and grid.meals.has(cell) and not grid.meals[cell].ready

func check_fire() -> void:
	if by_fire and not can_rest_at(_rest_fire):
		stand_up()

func can_sit_on_bench() -> bool:
	if not _can_rest_in_field():
		return false
	var cell := occupied_cell() + facing
	if grid.yard_props.get(cell, "") != "bench" and not grid.field_life.seat(cell):
		return false
	if cell == grid.village_bench_cell and grid.couple_home.at_village_bench():
		return false
	var center: Vector2 = grid.cell_center(cell)
	if position.distance_to(center) > grid.tile_size * 1.35 or grid.crosses_fence(position, center):
		return false
	var edge: Vector2 = center - Vector2(facing) * (grid.tile_size * 0.52)
	return residents.walk_actor(self, position, edge).is_equal_approx(edge)

func sit_on_bench() -> void:
	var cell := occupied_cell() + facing
	_bench_approach = position
	# 의자보다 앞에 그려지도록 장화 끝을 벤치의 발선 바로 아래에 둔다.
	position = grid.yard_prop_foot(cell) + Vector2.DOWN * grid.tile_size / 32.0
	facing = Vector2i.DOWN
	diagonal_aim = Vector2i.ZERO
	_begin_rest()
	tile_changed.emit(occupied_cell())

func stand_up() -> void:
	stamina.rest(0.0, Stamina.Rest.NONE)
	if not _bench_approach.is_finite():
		if on_ground and $Visual.frame > 0:
			$Visual.play_backwards(&"sit_ground")
		_rest_fire = NO_FIRE
		on_ground = false
		refresh_visual()
		return
	facing = standing_facing
	position = _bench_approach
	_bench_approach = Vector2.INF
	refresh_visual()
	tile_changed.emit(occupied_cell())

func _clear_movement_input() -> void:
	_held_move_keys.clear()
	_pending_direction = Vector2i.ZERO
	for action in MOVE_ACTIONS:
		Input.action_release(action)

func _input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if not event.pressed:
		_held_move_keys.erase(key)
		return
	var can_walk := following_headman or not menu_or_dialogue_open
	for action in MOVE_ACTIONS:
		if event.is_action(action):
			if not event.echo and can_walk:
				if is_seated:
					stand_up()
				_held_move_keys[key] = action
				var direction := input_direction()
				if placement != null and placement.active():
					# 설치 중에는 짧은 탭으로 위치를 옮기지 않고 방향만 바꾼다.
					_pending_direction = Vector2i.ZERO
					if not is_moving and not $Tilling.is_working() and direction != Vector2i.ZERO:
						_face_movement(direction)
						refresh_visual()
				elif action == &"move_left" or action == &"move_right":
					_pending_direction.x = direction.x
				else:
					_pending_direction.y = direction.y
			elif event.echo and (not _key_down(key) or (can_walk and not _held_move_keys.has(key))):
				# Godot은 키를 뗀 뒤 도착한 반복 이벤트로도 액션을 켠다.
				# 이장님 안내를 포함한 필드 이동은 걷기가 허용된 뒤 새로 누른 키만 반복한다.
				Input.action_release(action)
			return

func _key_down(key: Key) -> bool:
	return Input.is_physical_key_pressed(key) or (key in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN] and Input.is_key_pressed(key))

func _move_pressed(action: StringName) -> bool:
	if Input.is_action_pressed(action):
		return true
	# 같은 방향에 묶인 다른 키가 해제되어도 아직 누르고 있는 키는 유효하다.
	for key in _held_move_keys:
		if _held_move_keys[key] == action and _key_down(key):
			return true
	return false

func input_direction() -> Vector2i:
	if menu_or_dialogue_open and not following_headman:
		return Vector2i.ZERO
	var horizontal := int(_move_pressed(&"move_right")) - int(_move_pressed(&"move_left"))
	var vertical := int(_move_pressed(&"move_down")) - int(_move_pressed(&"move_up"))
	return Vector2i(horizontal, vertical)

func _face_movement(direction: Vector2i) -> void:
	$Tilling.clear_mouse_target()
	diagonal_aim = direction if direction.x != 0 and direction.y != 0 else Vector2i.ZERO
	if diagonal_aim == Vector2i.ZERO:
		facing = direction
	elif Vector2i(direction.x, 0) != facing and Vector2i(0, direction.y) != facing:
		facing = Vector2i(direction.x, 0)

func _physics_process(delta: float) -> void:
	if grid == null:
		return
	var direction := Vector2i.ZERO
	if (following_headman or not menu_or_dialogue_open) and not ($Tilling.is_working() and $Tilling.active_action == "weed_pull"):
		direction = input_direction()
		# 한 축을 누른 채 다른 축을 짧게 탭해도 한 프레임 반영한다. 반대 키 동시 입력은 정지한다.
		if _pending_direction.x != 0 and not _move_pressed(&"move_left") and not _move_pressed(&"move_right"):
			direction.x = _pending_direction.x
		if _pending_direction.y != 0 and not _move_pressed(&"move_up") and not _move_pressed(&"move_down"):
			direction.y = _pending_direction.y
	_pending_direction = Vector2i.ZERO
	if direction != Vector2i.ZERO:
		if is_seated:
			stand_up()
		if $Tilling.is_working():
			$Tilling.cancel()
		_face_movement(direction)
	var before := position
	var previous_cell := occupied_cell()
	if direction != Vector2i.ZERO:
		var destination: Vector2 = position + Vector2(direction).normalized() * walking_speed * grid.tile_size * delta
		position = residents.walk_actor(self, position, destination) if residents != null else grid.walk_to(position, destination)
	is_moving = not position.is_equal_approx(before)
	if occupied_cell() != previous_cell:
		tile_changed.emit(occupied_cell())
	# 벽에 닿아 실제 이동량이 0이어도 문 안쪽을 향해 걸었다면 진입한다.
	if direction.y < 0 and placement != null and not interaction_blocked:
		var door: StringName = placement.walk_in_door()
		if door != &"":
			door_entered.emit(door)
	if $Tilling.is_working():
		$Tilling.advance(delta)
	refresh_visual()

func refresh_visual() -> void:
	if grid == null:
		return
	$Tilling.update_target()
	var roasting := holds_skewer(_rest_fire)
	$CookingPose.visible = roasting
	$Visual.visible = not roasting
	if roasting:
		$CookingPose.scale = $Visual.scale
		# 조리 원화의 손은 왼쪽을 향한다.
		$CookingPose.flip_h = _rest_fire.x > occupied_cell().x
	$FireSeat.visible = by_fire and not roasting
	$Shadow.visible = not _bench_approach.is_finite()
	# 일어나는 중에도 이동과 작업은 즉시 시작할 수 있다.
	var rising: bool = $Visual.animation == &"sit_ground" and $Visual.get_playing_speed() < 0.0
	if is_seated or (rising and not is_moving and not $Tilling.is_working() and not menu_or_dialogue_open):
		if is_seated and not on_ground:
			$Visual.pause()
			$Visual.animation = &"sit_fire" if by_fire else &"sit_down"
		$HeldItem.hide()
		$WorkIndicator.hide()
		return
	var work = $Tilling
	var prefix: StringName = work.work_animation if work.is_working() else &"hands"
	$Visual.update_state(facing, is_moving, walking_speed, work.is_working(), prefix)
	if work.is_working() and work.active_action == "harvest":
		$CropInHand.present(work.work_cell, work.progress)
	else:
		$CropInHand.clear()
	if prefix == &"weed_pull":
		$Visual.frame = mini(5, floori(work.progress * 6))
		var unit: float = grid.tile_size / 32.0
		var standing := occupied_cell()
		var base: Vector2 = grid.weed_base(work.work_cell, standing)
		var grip := base - Vector2(0, 4) * unit
		var stance: Vector2 = grip - $Visual.weed_contact(facing)
		var bounds := Rect2(Vector2(standing) * grid.tile_size, Vector2.ONE * grid.tile_size).grow(-unit)
		$Visual.position = (stance.clamp(bounds.position, bounds.end) - position).round()
		var stalk := $WeedInHand as Sprite2D
		stalk.visible = true
		stalk.scale = Vector2.ONE * 0.55 * unit
		var lift := clampf((work.progress - 0.60) / 0.24, 0, 1)
		var recoil: Vector2 = $Visual.weed_recoil(facing) * lift
		var rooted: Vector2 = grid.weed_base(work.work_cell)
		var grasp := smoothstep(0.0, 0.30, work.progress)
		stalk.position = (rooted.lerp(base, grasp) - position + recoil).round()
		stalk.rotation = sin(PI * clampf((work.progress - 0.20) / 0.60, 0, 1)) * (0.26 if facing.x <= 0 else -0.26)
		weed_grip_changed.emit(work.work_cell, standing)
	else:
		$WeedInHand.hide()
		weed_grip_changed.emit(Vector2i(-1, -1), occupied_cell())
		if not _gripping_tree:
			$Visual.position = Vector2.ZERO
	if prefix == &"shake" and grid.tree_feet.has(work.work_cell):
		var lean: float = $Visual.pose_tree_grip(facing, grid.tree_feet[work.work_cell] - position)
		_gripping_tree = true
		tree_grip_changed.emit(work.work_cell, lean)
	elif _gripping_tree:
		_gripping_tree = false
		$Visual.position = Vector2.ZERO
		$Visual.skew = 0.0
		tree_grip_changed.emit(work.work_cell, 0.0)
	$Shadow.position = $Visual.position
	$WorkIndicator.position = $Visual.position + Vector2(0, -42 * $Visual.display_scale).round()
	_sync_held_item()
	$HoeDust.sync_working()
	$WorkIndicator.sync_progress(work.is_working(), work.state == work.State.COMPLETED, work.progress)

func _sync_held_item() -> void:
	if grid == null:
		return
	if $Visual.animation == &"sit_ground":
		$HeldItem.hide()
		return
	var item: Resource = inventory.selected_item() if inventory != null else null
	if $Tilling.is_working() and ($Tilling.active_tool == bare_hands_tool or $CropInHand.visible):
		item = null
	if grid.common_field.borrowed and (not $Tilling.is_working() or $Tilling.active_action == "common_rake"):
		item = inventory.catalog["rake"]
	$HeldItem.sync_visual(item, facing, is_moving, $Tilling.is_working(), $Visual)

func occupied_cell() -> Vector2i:
	return grid.cell_at(position)
