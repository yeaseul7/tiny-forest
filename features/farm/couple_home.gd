extends RefCounted

# 집 그림의 왼쪽 위를 기준으로 문턱, 열린 대문, 앞길을 왕복한다.
const LOT_SIZE := Vector2i(5, 4)
# 마당과 문턱은 고정하고 건물만 확대한다.
const HOUSE_SCALE := Vector2(1.25, 2.0)
const HOUSE_CENTER := Vector2(72, 53)
const ACTOR_SCALE := 1.0
const SEATED_SIZE := Vector2(48, 42)
# 평상의 발선에서 마루 앞으로 내려와 현관 쪽으로 함께 걷는다.
const SEAT := Vector2(56, 58)
const DOOR := Vector2(96, 53)
const HOUSE_FOOT := DOOR + (HOUSE_CENTER - DOOR) * HOUSE_SCALE
const RISE_SECONDS := 0.625
const WALK_SECONDS := 3.15
const TRIP_END := RISE_SECONDS + WALK_SECONDS
const STOPS := [SEAT, SEAT, Vector2(56, 67), Vector2(96, 67), DOOR]
const TIMES := [0.0, RISE_SECONDS, RISE_SECONDS + 0.45, RISE_SECONDS + 2.45, TRIP_END]
const PARTNER_OFFSET := 12.0
const OUTING_SPEED := 42.0
const BENCH_STEP_SECONDS := 0.45
const Calendar := preload("res://game/game_calendar.gd")
var lot := Rect2i()
var origin := Vector2.ZERO
var pixel := 1.0
var time := 0.0
var foot := Vector2.ZERO
var facing: StringName = &"idle"
var indoors: bool:
	get:
		return time >= TRIP_END
var sheltered := false
var expecting_guest := false
var waiting_for_player := false
var outlines: Array[PackedVector2Array] = []
var _walk := Curve2D.new()
var _bench_seat := Vector2.ZERO
var _walk_end := 0.0
var _outing_time := 0.0
var _outing_attempted := false
var _outing_returning := false
var _farm_visit := false

# 동쪽 끝의 주민 집터만 마을 경계 밖까지 허용한다. 대문과 앞길은 마을에 남는다.
func _site_bounds(grid: RefCounted) -> Rect2i:
	var preferred := Rect2i(grid.bed_rect.get_center() + grid.layout.couple_home_offset, LOT_SIZE)
	var world := Rect2i(Vector2i.ZERO, grid.size)
	return grid.home.merge(preferred).intersection(world)

func configure(grid: RefCounted, occupied: Dictionary, preferred: Vector2i, saved_time := 0.0) -> void:
	lot = Rect2i()
	waiting_for_player = false
	outlines.clear()
	_walk.clear_points()
	_farm_visit = false
	_outing_time = 0.0
	_outing_attempted = false
	if grid.home.size.x < 20 or grid.home.size.y < 12:
		return
	var candidates: Array[Vector2i] = []
	var bounds := _site_bounds(grid)
	for y in range(bounds.position.y, bounds.end.y - LOT_SIZE.y + 1):
		for x in range(bounds.position.x, bounds.end.x - LOT_SIZE.x + 1):
			candidates.append(Vector2i(x, y))
	candidates.sort_custom(func(a: Vector2i, b: Vector2i): return a.distance_squared_to(preferred) < b.distance_squared_to(preferred))
	for cell in candidates:
		var site := Rect2i(cell, LOT_SIZE)
		if not can_use_site(grid, site, occupied):
			continue
		lot = site
		pixel = grid.tile_size / 32.0
		origin = Vector2(cell) * grid.tile_size + Vector2(8, 6) * pixel
		# 현관과 두 사람이 지나는 대문 사이에는 충돌체를 두지 않는다.
		for box: Rect2 in [Rect2(16,27,110,25), Rect2(5,51,8,28), Rect2(131,51,8,28),
				Rect2(0,78,53,5), Rect2(91,78,53,5)]:
			outlines.append(grid._rect_walking_outline(Rect2(origin + box.position * pixel, box.size * pixel)))
		_place(clampf(saved_time, 0.0, TRIP_END))
		return

func can_use_site(grid: RefCounted, site: Rect2i, occupied: Dictionary) -> bool:
	if not _site_bounds(grid).encloses(site) or not grid.home.has_point(site.position + Vector2i(2, 3)):
		return false
	if site.intersects(grid.cabin_lot.merge(grid.cabin_front(grid.cabin_lot.position))) or site.intersects(grid.headman_lot) or site.intersects(grid.bed_rect.grow(1)):
		return false
	if site.intersects(grid.farm_meadow) or not grid.is_clear_village_site(site, occupied):
		return false
	for y in range(site.position.y, site.end.y):
		for x in range(site.position.x, site.end.x):
			var cell := Vector2i(x, y)
			if grid.surface_at(cell) != grid.Surface.GRASS or grid.is_woody_site(cell) or grid.is_shop_clearing(cell) or grid.village_paths.has_resident_path(cell) or grid.village_paths.cabin_cells.has(cell) or grid.village_paths.shop_cells.has(cell) or grid.forage.has(cell):
				return false
			for corner in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
				if grid.sprinklers.has(cell + Vector2i(corner)):
					return false
	return true

func outside() -> bool:
	return lot.has_area() and not indoors

func resident_feet() -> PackedVector2Array:
	if not outside():
		return PackedVector2Array()
	var offset := Vector2.RIGHT * PARTNER_OFFSET * pixel
	return PackedVector2Array([foot - offset, foot + offset])

func door_foot() -> Vector2:
	return origin + DOOR * pixel

func gate_foot() -> Vector2:
	return origin + Vector2(72, 82) * pixel

func at_door() -> bool:
	return outside() and time >= TRIP_END - 0.62

func at_village_bench() -> bool:
	return not _farm_visit and _walk.point_count > 0 and _outing_time >= _walk_end

func at_farm_gate() -> bool:
	# 플레이어가 마지막 한 칸에 서 있으면 부딪히기 전에 멈춘 자리에서 인사한다.
	var remaining := (_walk_end - _outing_time) * OUTING_SPEED
	return _farm_visit and not _outing_returning and (remaining <= 0.0 or (waiting_for_player and remaining <= 32.0))

func visit_progress() -> float:
	return _outing_time if _farm_visit and not _outing_returning else 0.0

func prepare_dinner() -> void:
	# 손님이 먼저 문에 도착해도 화면이 닫힌 사이에 주인이 식탁으로 이동한다.
	_walk.clear_points()
	_farm_visit = false
	_outing_time = 0.0
	waiting_for_player = false
	_place(TRIP_END)

func rise_progress() -> float:
	if at_village_bench():
		return 1.0 - clampf((_outing_time - _walk_end - BENCH_STEP_SECONDS) / RISE_SECONDS, 0.0, 1.0)
	return (_outing_time if _walk.point_count > 0 else time) / RISE_SECONDS

func wants_village_bench(elapsed_days: int, period: Calendar.Period, clear: bool) -> bool:
	# 첫날은 마을 안내와 동선이 겹치지 않도록 저녁 초대 전까지 평상에 머문다.
	return clear and elapsed_days > 0 and elapsed_days % 3 == 0 \
		and period == Calendar.Period.MORNING

func _place(at: float) -> void:
	time = at
	var segment := 1
	while segment < TIMES.size() - 1 and time > TIMES[segment]:
		segment += 1
	var from: Vector2 = STOPS[segment - 1]
	var to: Vector2 = STOPS[segment]
	foot = origin + from.lerp(to, inverse_lerp(TIMES[segment - 1], TIMES[segment], time)) * pixel
	if time == 0.0:
		facing = &"seated"
	elif time <= RISE_SECONDS:
		facing = &"rise"
	elif indoors:
		facing = &"idle"
	else:
		var motion := to - from if sheltered or expecting_guest else from - to
		if absf(motion.x) > absf(motion.y):
			facing = &"right" if motion.x > 0 else &"left"
		else:
			facing = &"down" if motion.y > 0 else &"up"

func set_weather(stay_inside: bool, settle := false) -> void:
	sheltered = stay_inside
	if settle and lot.has_area() and _walk.point_count == 0:
		_place(TRIP_END if sheltered or expecting_guest else 0.0)

func advance(delta: float, player_foot: Vector2, grid: RefCounted = null, visit_square := false, visit_farm := false) -> void:
	waiting_for_player = false
	if not lot.has_area():
		return
	if not visit_square and not visit_farm:
		_outing_attempted = false
	if (visit_square or visit_farm) and not sheltered and not expecting_guest and time == 0.0 and not _outing_attempted and _walk.point_count == 0:
		_outing_attempted = true
		if visit_farm:
			var outside_gate := Vector2i.RIGHT if grid.boundary.east_gate else Vector2i.DOWN
			var gate: Vector2i = grid.boundary.gate_cell()
			for goal in [gate + outside_gate, gate + outside_gate * 2, gate]:
				_plan_walk(grid, goal)
				if _walk.point_count > 0:
					_farm_visit = true
					break
		elif grid.home.has_point(grid.village_bench_cell):
			_plan_walk(grid, grid.village_bench_cell + Vector2i.DOWN)
			_bench_seat = grid.yard_prop_foot(grid.village_bench_cell) + Vector2.DOWN * pixel
	if _walk.point_count > 0:
		_advance_outing(delta, player_foot, grid, (visit_farm if _farm_visit else visit_square) and not sheltered and not expecting_guest)
		return
	var target := TRIP_END if sheltered or expecting_guest else 0.0
	while delta > 0.0 and time != target:
		var previous_time := time
		var previous := foot
		var step := minf(delta, 0.1)
		delta -= step
		_place(move_toward(time, target, step))
		for partner in resident_feet():
			var toward := partner - player_foot
			if absf(toward.x) < 16 * pixel and absf(toward.y) < 9 * pixel \
					and (previous_time >= TRIP_END or toward.length_squared() < (toward - foot + previous).length_squared()):
				_place(previous_time)
				waiting_for_player = outside()
				if time > RISE_SECONDS and not indoors:
					facing = &"idle"
				return

func _plan_walk(grid: RefCounted, goal: Vector2i) -> void:
	var start: Vector2i = grid.cell_at(gate_foot()) + Vector2i.DOWN
	var entry: Vector2 = grid.cell_center(start)
	if not _can_walk_together(grid, gate_foot(), entry):
		return
	var pending: Array[Vector2i] = [start]
	var previous: Dictionary[Vector2i, Vector2i] = {start: start}
	var index := 0
	while index < pending.size() and not previous.has(goal):
		var current := pending[index]
		index += 1
		for direction in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next: Vector2i = current + direction
			if not grid.home.has_point(next) or previous.has(next) or grid.yard_props.has(next) or grid.is_farmland(next):
				continue
			if _can_walk_together(grid, grid.cell_center(current), grid.cell_center(next)):
				previous[next] = current
				pending.append(next)
	if not previous.has(goal):
		return
	var cells: Array[Vector2i] = [goal]
	while cells[-1] != start:
		cells.append(previous[cells[-1]])
	cells.reverse()
	_walk.bake_interval = pixel
	for point: Vector2 in [SEAT, Vector2(56, 67), Vector2(72, 67)]:
		_walk.add_point(origin + point * pixel)
	_walk.add_point(gate_foot())
	for cell in cells:
		_walk.add_point(grid.cell_center(cell))
	_walk_end = RISE_SECONDS + _walk.get_baked_length() / (OUTING_SPEED * pixel)
	_outing_returning = false

func _can_walk_together(grid: RefCounted, from: Vector2, to: Vector2) -> bool:
	for side in [-1.0, 1.0]:
		var offset: Vector2 = Vector2.RIGHT * PARTNER_OFFSET * pixel * side
		if not grid.walk_to(from + offset, to + offset, Rect2i(), PackedVector2Array(), false).is_equal_approx(to + offset):
			return false
	return true

func _outing_foot(at: float) -> Vector2:
	if at >= _walk_end and not _farm_visit:
		return _walk.get_point_position(_walk.point_count - 1).lerp(
			_bench_seat, clampf((at - _walk_end) / BENCH_STEP_SECONDS, 0.0, 1.0))
	return _walk.sample_baked(maxf(at - RISE_SECONDS, 0.0) * OUTING_SPEED * pixel)

func _advance_outing(delta: float, player_foot: Vector2, grid: RefCounted, stay_out := true) -> void:
	_outing_returning = _outing_returning or not stay_out
	var sit_start := _walk_end + BENCH_STEP_SECONDS
	var target := _walk_end if _farm_visit else sit_start + RISE_SECONDS
	if _outing_returning:
		target = 0.0
	while delta > 0.0 and _outing_time != target:
		var step := minf(delta, 0.1)
		delta -= step
		var next := move_toward(_outing_time, target, step)
		var next_foot := _outing_foot(next)
		var movement := next_foot - foot
		for partner in resident_feet():
			var toward := partner - player_foot + movement
			if absf(toward.x) < 16.0 * pixel and absf(toward.y) < 9.0 * pixel \
					and toward.length_squared() < (toward - movement).length_squared():
				waiting_for_player = true
				if facing not in [&"rise", &"seated"]:
					facing = &"idle"
				return
		if _outing_time < _walk_end and next < _walk_end and not movement.is_zero_approx() \
				and not _can_walk_together(grid, foot, next_foot):
			_outing_returning = true
			facing = &"idle"
			return
		_outing_time = next
		foot = next_foot
		if _outing_time == 0.0:
			_walk.clear_points()
			_farm_visit = false
			_place(0.0)
			return
		if at_farm_gate():
			facing = &"idle"
		elif _outing_time >= sit_start + RISE_SECONDS:
			facing = &"seated"
		elif _outing_time <= RISE_SECONDS or _outing_time >= sit_start:
			facing = &"rise"
		elif absf(movement.x) > absf(movement.y):
			facing = &"right" if movement.x > 0 else &"left"
		else:
			facing = &"down" if movement.y > 0 else &"up"
