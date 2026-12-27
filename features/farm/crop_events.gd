extends RefCounted

signal bird_left(ground: Vector2)

# 파종 시 확정한 추첨 범위와 추첨 후 결과를 같은 포기 상태로 저장한다.
enum State { FRUIT = 2, DONE = 3, BIRD_WAIT = 5, APPROACH = 6, RECOVERY = 7 }
# 이전 저장에서 일반 작물의 추첨 대기(0·1)와 잡초(4)를 완료 상태로 읽는다.
const OLD_PENDING := [0, 1]
const OLD_WEED := 4
const APPROACH_SECONDS := 5.0
const RECOVERY_SECONDS := 15.0
const Crop = preload("res://config/crops/crop_definition.gd")
const PECK_SECONDS := 1.5
const NO_CELL := Vector2i(-1, -1)
var pecking_cell := NO_CELL
var first_harvest := false
var strawberry_planted := false
var states: Dictionary[Vector2i, int] = {}
var trigger_stages: Dictionary[Vector2i, int] = {}
var remaining: Dictionary[Vector2i, float] = {}
var rng := RandomNumberGenerator.new()
var draw: Callable = rng.randi_range.bind(1, 100)

func plant(cell: Vector2i, crop_id: StringName) -> void:
	var fruit := crop_id == &"cherry_tomato" or (crop_id == &"strawberry" and strawberry_planted)
	states[cell] = State.DONE
	if first_harvest and fruit:
		states[cell] = State.FRUIT
		trigger_stages[cell] = rng.randi_range(Crop.Stage.GERMINATING, Crop.Stage.GROWING)
	if crop_id == &"strawberry":
		strawberry_planted = true

func roll(cell: Vector2i) -> void:
	if states.get(cell) != State.FRUIT:
		return
	trigger_stages.erase(cell)
	var ticket: int = draw.call()
	states[cell] = State.BIRD_WAIT if ticket >= 8 and ticket <= 10 else State.DONE

func recovering(cell: Vector2i) -> bool:
	return states.get(cell) == State.RECOVERY

func grow_berry(cell: Vector2i, delta: float) -> bool:
	remaining[cell] = maxf(0.0, remaining[cell] - delta)
	if remaining[cell] > 0.0:
		return false
	states[cell] = State.DONE
	remaining.erase(cell)
	return true

func active_bird() -> Vector2i:
	var cell: Variant = states.find_key(State.APPROACH)
	return NO_CELL if cell == null else Vector2i(cell)

func landing_point(grid: RefCounted, target: Vector2i) -> Vector2:
	var shortest := INF
	var point: Vector2 = grid.cell_center(target)
	for direction: Vector2i in [Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN]:
		var edge := target
		while grid.is_farmland(edge + direction):
			edge += direction
		var distance := edge.distance_squared_to(target)
		if distance < shortest:
			shortest = distance
			point = grid.cell_center(edge) + Vector2(direction) * grid.tile_size * 0.5
	return point

func bird_ground(grid: RefCounted, cell: Vector2i) -> Vector2:
	var start := landing_point(grid, cell)
	var center: Vector2 = grid.cell_center(cell)
	var side := -1.0 if start.x <= center.x else 1.0
	# 부리 끝이 열매에 닿도록 몸은 포기 옆에 멈춘다.
	var perch: Vector2 = center + Vector2(side * 9, 3) * grid.tile_size / 32.0
	if cell == pecking_cell:
		return perch
	var elapsed := APPROACH_SECONDS - remaining[cell]
	return start.lerp(perch, smoothstep(0.50, APPROACH_SECONDS - PECK_SECONDS, elapsed))

func finish(grid: RefCounted, cell: Vector2i) -> void:
	trigger_stages.erase(cell)
	if cell == pecking_cell or states.get(cell) == State.APPROACH:
		bird_left.emit(bird_ground(grid, cell))
		pecking_cell = NO_CELL
	states[cell] = State.DONE
	remaining.erase(cell)

func advance_bird(grid: RefCounted, foot: Vector2, delta: float) -> void:
	if pecking_cell != NO_CELL:
		var perch := bird_ground(grid, pecking_cell)
		if foot.distance_to(perch) <= grid.tile_size:
			pecking_cell = NO_CELL
			bird_left.emit(perch)
		return
	var cell := active_bird()
	if cell == NO_CELL:
		for target in states:
			if states[target] == State.BIRD_WAIT and grid.can_harvest(target) and grid.nearby_plot_item(target, "bird_net") == NO_CELL and foot.distance_to(grid.cell_center(target)) <= grid.tile_size * 4:
				cell = target
				states[cell] = State.APPROACH
				remaining[cell] = APPROACH_SECONDS
				delta = 0.0
				break
	if cell == NO_CELL:
		return
	var start := bird_ground(grid, cell)
	remaining[cell] = maxf(0.0, remaining[cell] - delta)
	var end := bird_ground(grid, cell)
	var closest := start if start.is_equal_approx(end) else Geometry2D.get_closest_point_to_segment(foot, start, end)
	if foot.distance_to(closest) <= grid.tile_size:
		finish(grid, cell)
	elif remaining[cell] <= 0 and grid.can_harvest(cell):
		var id: String = grid.planted_crop(cell).id
		states[cell] = State.DONE
		remaining.erase(cell)
		if id == "strawberry":
			states[cell] = State.RECOVERY
			remaining[cell] = RECOVERY_SECONDS
			grid.notify_tile_updated(cell)
		else:
			grid.harvest(cell)
		if grid.planted_crop(cell) != null:
			pecking_cell = cell
		else:
			bird_left.emit(end)

func valid_plot(entry: Dictionary, crop: Resource) -> bool:
	if not entry.get("pecking", false) is bool:
		return false
	if entry.get("pecking", false) and (entry.get("event") not in [State.DONE, State.RECOVERY] or crop.id not in [&"strawberry", &"cherry_tomato"]):
		return false
	if entry.has("event_stage"):
		var stage: Variant = entry.event_stage
		if not stage is int or stage < Crop.Stage.GERMINATING or stage > Crop.Stage.GROWING or (entry.get("event") != State.FRUIT and entry.get("event") not in OLD_PENDING):
			return false
	if not entry.has("event"):
		return not entry.has("event_seconds")
	var state: Variant = entry.event
	var time: Variant = entry.get("event_seconds", 0.0)
	if not state is int or state < 0 or state > State.RECOVERY or typeof(time) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(time) or time < 0:
		return false
	if state in [State.BIRD_WAIT, State.APPROACH, State.FRUIT] and crop.id not in [&"strawberry", &"cherry_tomato"]:
		return false
	if state == State.APPROACH:
		return time > 0 and time <= APPROACH_SECONDS
	if state == State.RECOVERY:
		return crop.id == &"strawberry" and time > 0 and time <= RECOVERY_SECONDS
	return time == 0

func restore_plot(cell: Vector2i, entry: Dictionary) -> void:
	if entry.get("pecking", false):
		pecking_cell = cell
	states[cell] = entry.get("event", State.DONE)
	if states[cell] == OLD_WEED or states[cell] in OLD_PENDING:
		states[cell] = State.DONE
	elif states[cell] == State.FRUIT:
		trigger_stages[cell] = entry.get("event_stage", Crop.Stage.SPROUT)
	if states[cell] in [State.APPROACH, State.RECOVERY]:
		remaining[cell] = float(entry.event_seconds)
