extends Node

## 의뢰를 건넨 뒤의 행동. 어느 쪽이든 보고 전에는 다음 의뢰를 시작하지 않는다.
enum Report { AT_FARM, AT_HOME }
enum Place { HOME, TO_FARM, FARM, TO_HOME }
signal arrived(place: Place)
signal door_changed(open: float)

@export_range(0.1, 10.0) var walk_tiles_per_second := 1.7
## 양발이 한 번씩 땅을 디디는 동안 이동하는 칸 수.
@export_range(0.1, 3.0) var stride_tiles := 0.62
@export_range(0.0, 1.0) var ease_distance_tiles := 0.0
@export_range(0.0, 2.0) var greeting_radius_tiles := 0.0

var place := Place.HOME
var door := Vector2.ZERO
var meeting := Vector2.ZERO
var _road := PackedVector2Array()
var _stops := PackedVector2Array()
var _detour := PackedVector2Array()
var _actor: Node2D
var _residents: Node
var _grid: RefCounted
var _walking_area: Rect2i
var _distance := 0.0
var _retry := 0.0
var _door_time := 0.0
var _guiding := false
var _waiting := false
const DOOR_SECONDS := 0.55

func configure(actor: Node2D, residents: Node, threshold: Vector2, field: Vector2, road: PackedVector2Array) -> void:
	_actor = actor
	_residents = residents
	_grid = residents.grid
	door = threshold
	meeting = field
	_road = road.duplicate()
	_walking_area = _grid.home.expand(_grid.cell_at(door)).expand(_grid.cell_at(meeting))
	_walking_area = _walking_area.grow(1).intersection(Rect2i(Vector2i.ZERO, _grid.size))
	set_physics_process(false)

func wait_at_field(foot: Variant) -> void:
	_guiding = false
	place = Place.FARM
	set_physics_process(false)
	_stops.clear()
	_detour.clear()
	_actor.position = meeting
	_residents.register(_actor, foot)
	_actor.stand()
	_cross_threshold(1.0, Vector2.DOWN)

func wait_at_home() -> void:
	place = Place.HOME
	set_physics_process(false)
	_residents.withdraw(_actor)
	_actor.position = door
	_actor.stand()
	door_changed.emit(0.0)

func approach_from(foot: Vector2) -> void:
	wait_at_field(foot)
	_start(Place.TO_FARM, PackedVector2Array([meeting]))

## 회관 진입로를 거꾸로 걸어 큰길을 따라 밭 입구까지 안내한다.
func guide_to_farm(destination: Vector2, journey: Dictionary) -> void:
	meeting = destination
	_walking_area = _walking_area.merge(_grid.village_hall.lot).grow(1).intersection(Rect2i(Vector2i.ZERO, _grid.size))
	if journey.get("place") == Place.FARM:
		wait_at_field(journey.foot)
		return
	var road: PackedVector2Array = _grid.village_paths.hall.duplicate()
	road.reverse()
	if not road.is_empty():
		road.remove_at(0)
	var gate: PackedVector2Array = _grid.village_paths.gate
	if not gate.is_empty():
		road.append(gate[-1])
	road.append(destination)
	_start(Place.TO_FARM, road)
	_guiding = true
	_waiting = false
	restore_journey(journey)

func come_to_farm() -> void:
	_residents.register(_actor, door)
	_start(Place.TO_FARM, _road)
	_stops.reverse()
	_stops.append(meeting)
	_door_time = DOOR_SECONDS
	_cross_threshold(0.0, Vector2.DOWN)

func mission_given(report: Report) -> void:
	if report == Report.AT_HOME and place == Place.FARM:
		_start(Place.TO_HOME, _road)
		_stops.append(door)

## 밭에 마중 나온 주민이 농부 곁의 빈자리로 걸어간다. 원래 약속 장소는 경로 끝에 남긴다.
func approach_farmer(foot: Vector2) -> void:
	if place not in [Place.FARM, Place.TO_FARM]:
		return
	if not _stops.is_empty() and (_road.has(_stops[0]) or _stops[0].distance_to(foot) <= _grid.tile_size * 1.1):
		return
	var toward: Vector2 = (_actor.position - foot).normalized()
	for offset: Vector2 in [toward, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var next: Vector2 = foot + offset * _grid.tile_size
		if not _walking_area.has_point(_grid.cell_at(next)) or not _grid.walk_to(foot, next).is_equal_approx(next):
			continue
		var route := _route_to(next)
		if not route.is_empty():
			if place == Place.FARM:
				_start(Place.TO_FARM, PackedVector2Array())
			_stops = PackedVector2Array([next, meeting])
			_detour = route
			_retry = 0.0
			return

func _start(direction: Place, road: PackedVector2Array) -> void:
	_guiding = false
	place = direction
	_stops = road.duplicate()
	_detour.clear()
	_retry = 0.0
	_door_time = 0.0
	_distance = 0.0
	set_physics_process(true)

func snapshot() -> Dictionary:
	var data := {"place": place, "foot": _actor.position}
	if place in [Place.TO_FARM, Place.TO_HOME]:
		data["stops"] = _stops.duplicate()
		data["door_time"] = _door_time
		data["walk_distance"] = _distance
	return data

func restore_place(foot: Variant, data: Dictionary) -> void:
	match data.get("place", Place.FARM):
		Place.HOME:
			wait_at_home()
		Place.TO_FARM:
			come_to_farm()
			restore_journey(data)
		Place.TO_HOME:
			wait_at_field(foot)
			mission_given(Report.AT_HOME)
			restore_journey(data)
		_:
			wait_at_field(foot)

func restore_journey(data: Dictionary) -> void:
	var state: Variant = data.get("place")
	var foot: Variant = data.get("foot")
	var stops: Variant = data.get("stops")
	if state != place or not foot is Vector2 or not foot.is_finite() or not _walking_area.has_point(_grid.cell_at(foot)):
		return
	if not stops is PackedVector2Array or stops.size() > 2 * _walking_area.get_area() + 3:
		return
	for point: Vector2 in stops:
		if not point.is_finite() or not _walking_area.has_point(_grid.cell_at(point)):
			return
	var expected := door if place == Place.TO_HOME else meeting
	if not stops.is_empty() and not stops[-1].is_equal_approx(expected):
		return
	if stops.is_empty() and not foot.is_equal_approx(expected):
		return
	_residents.register(_actor, foot)
	_stops = stops.duplicate()
	var walked: Variant = data.get("walk_distance")
	_distance = walked if walked is float and is_finite(walked) and walked >= 0.0 else 0.0
	_door_time = clampf(data.get("door_time", 0.0), 0.0, DOOR_SECONDS) if data.get("door_time") is float else 0.0
	if _door_time > 0.0:
		_show_door_step()
	else:
		_cross_threshold(1.0, Vector2.DOWN)
		_update_near_door()

func _physics_process(delta: float) -> void:
	advance(delta)

func advance(delta: float) -> void:
	# 청크가 화면 밖으로 사라져도 걷는다. 설치 모드로 주민 자체를 숨긴 동안만 멈춘다.
	if place not in [Place.TO_HOME, Place.TO_FARM] or not _actor.visible or _residents.displacing(_actor):
		return
	if _guiding:
		var gap: float = _actor.position.distance_to(_residents.player.position) / _grid.tile_size
		if gap >= 3.0 and not _waiting:
			_waiting = true
			_actor.stand()
		if _waiting and gap > 2.0:
			return
		_waiting = false
	if _door_time > 0.0:
		var elapsed := minf(_door_time, delta)
		_door_time -= elapsed
		delta -= elapsed
		if place == Place.TO_HOME and _door_time == 0.0:
			wait_at_home()
			arrived.emit(place)
			return
		_show_door_step()
		if _door_time > 0.0:
			return
	_retry = maxf(0, _retry - delta)
	if _retry > 0:
		return
	var budget: float = delta * _grid.tile_size * walk_tiles_per_second
	if ease_distance_tiles > 0.0:
		var destination := meeting if place == Place.TO_FARM else door
		if place == Place.TO_FARM and not _stops.is_empty() and not _road.has(_stops[0]):
			destination = _stops[0]
		var distance := minf(_distance, _actor.position.distance_to(destination))
		if place == Place.TO_FARM and greeting_radius_tiles > 0.0:
			var to_farmer := _actor.position.distance_to(_residents.player.position)
			distance = minf(distance, maxf(0.0, to_farmer - greeting_radius_tiles * _grid.tile_size))
		var pace := smoothstep(0.0, ease_distance_tiles * _grid.tile_size, distance)
		budget *= lerpf(0.5, 1.0, pace)
	while budget > 0 and not _stops.is_empty():
		var goal := _stops[0] if _detour.is_empty() else _detour[0]
		var start := _actor.position
		var next := start.move_toward(goal, budget)
		var at: Vector2 = _residents.walk_actor(_actor, start, next)
		_residents.track_step(_actor, at)
		var moved := start.distance_to(at)
		budget -= moved
		if moved > 0.001:
			_distance += moved
			_actor.walk(_distance / (_grid.tile_size * stride_tiles) * TAU, at - start)
		if not at.is_equal_approx(next):
			_detour = _route_to(_stops[0])
			if _detour.is_empty():
				if _stops.size() > 1:
					_stops.remove_at(0)
				_retry = 0.25
				_actor.stand()
			break
		if not at.is_equal_approx(goal):
			break
		if not _detour.is_empty():
			_detour.remove_at(0)
		else:
			_stops.remove_at(0)
	_update_near_door()
	if _stops.is_empty():
		_actor.stand()
		if place == Place.TO_HOME:
			_door_time = DOOR_SECONDS
		else:
			place = Place.FARM
			set_physics_process(false)
			arrived.emit(place)

func _show_door_step() -> void:
	var progress := 1.0 - _door_time / DOOR_SECONDS if place == Place.TO_FARM else _door_time / DOOR_SECONDS
	_cross_threshold(smoothstep(0.35, 1.0, progress), Vector2.DOWN if place == Place.TO_FARM else Vector2.UP)
	door_changed.emit(minf(progress * 2.0, 1.0))

func _update_near_door() -> void:
	door_changed.emit(clampf(1.0 - _actor.position.distance_to(door) / (_grid.tile_size * 0.75), 0.0, 1.0))

func _cross_threshold(outside: float, direction: Vector2) -> void:
	if _actor.has_method("cross_threshold"):
		_actor.cross_threshold(outside, direction)

func _route_to(goal: Vector2) -> PackedVector2Array:
	var blockers: PackedVector2Array = _residents.blocking_feet(_actor)
	# 목적지를 다른 사람이 차지한 동안에는 어느 길로 가도 도착할 수 없다.
	if _grid.overlaps_actor(goal, blockers):
		return PackedVector2Array()
	var origin: Vector2i = _grid.cell_at(_actor.position)
	var queue: Array[Vector2i] = [origin]
	var previous: Dictionary[Vector2i, Vector2i] = {origin: origin}
	var index := 0
	while index < queue.size():
		var here := queue[index]
		index += 1
		var foot: Vector2 = _actor.position if here == origin else _grid.cell_center(here)
		if _grid.walk_to(foot, goal, Rect2i(), blockers).is_equal_approx(goal):
			var route := PackedVector2Array([goal])
			while here != origin:
				route.append(_grid.cell_center(here))
				here = previous[here]
			route.reverse()
			return route
		for dir: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
			var cell := here + dir
			if previous.has(cell) or not _walking_area.has_point(cell):
				continue
			var center: Vector2 = _grid.cell_center(cell)
			if _grid.walk_to(foot, center, Rect2i(), blockers).is_equal_approx(center):
				previous[cell] = here
				queue.append(cell)
	return PackedVector2Array()
