extends Node

signal changed
signal started
signal finished(was_event: bool)
signal completed
signal speech(text: String)
signal gift_given
signal marked
signal strolled

const GOAL := 4
const CHANCE := 30
const WALK_CHANCE := 25
const WALK_MARK_CHANCE := 33
const PoppyMark := preload("res://features/greeting/poppy_mark.gd")
# 기존 저장의 단계 번호를 유지한다.
enum Stage { WAIT, DUE, BITTEN, FENCE, DONE, AT_FENCE }
enum Motion { HOME, ENTER, NIBBLE, SNIFF, MARK, CHASE, TALK, LEAVE, WALK, WALK_SNIFF, WALK_MARK, SIT, RETURN }

var stage := Stage.WAIT
var chances := 0
var last_day := -1
var motion := Motion.HOME
var _grid: RefCounted
var _clock: RefCounted
var _dialogue: CanvasLayer
var _residents: Node
var _affinity: RefCounted
var _dog: Sprite2D
var _mark: PoppyMark
var _mark_on_walk := false
var _cell: Vector2i
var _start: Vector2
var _stop: Vector2
var _side := 1.0
var _time := 0.0
var _retry := 0.0
var _walk_roll_day := -1
var _walk_today := false
@onready var _player = $"../Player"
@onready var _grandma = $"../Sundeok"
@onready var _grass: Sprite2D = $"../PoppyGrass"

func setup(grid: RefCounted, clock: RefCounted, dialogue: CanvasLayer, residents: Node, affinity: RefCounted, data: Dictionary) -> void:
	_grid = grid
	_clock = clock
	_dialogue = dialogue
	_residents = residents
	_affinity = affinity
	_dog = $"../FarmView".visiting_dog()
	if _dog != null:
		_mark = PoppyMark.new(_dog)
	_grass.scale = Vector2.ONE * grid.tile_size / 32.0
	stage = data.get("stage", Stage.WAIT)
	chances = data.get("chances", 0)
	last_day = data.get("day", -1)
	grid.boundary_changed.connect(_check_fences)

func snapshot() -> Dictionary:
	return {"stage": stage, "chances": chances, "day": last_day}

static func valid(data: Variant, today: int, relationships: Dictionary) -> bool:
	if not data is Dictionary or not data.get("stage") is int or data.stage not in Stage.values():
		return false
	if not data.get("day") is int or data.day < -1 or data.day > today:
		return false
	if not data.get("chances") is int or data.chances < 1 or data.chances > 3:
		return false
	if data.day < 1 or (data.stage == Stage.WAIT and data.chances == 3):
		return false
	var answered: bool = relationships.get("answers", {}).has("poppy")
	var completed_once: bool = relationships.get("deliveries", {}).has("poppy")
	if (data.stage == Stage.DONE) != completed_once:
		return false
	return data.stage in [Stage.BITTEN, Stage.AT_FENCE] or answered == (data.stage in [Stage.FENCE, Stage.DONE])

func active() -> bool:
	return motion >= Motion.ENTER and motion <= Motion.LEAVE

func walking() -> bool:
	return motion >= Motion.WALK

func fence_count() -> int:
	return _grid.boundary.posts.size()

func _check_fences() -> void:
	if stage != Stage.FENCE:
		return
	if fence_count() >= GOAL:
		_complete()
		completed.emit()
	changed.emit()

func _complete() -> void:
	stage = Stage.DONE
	last_day = _clock.elapsed_days
	_affinity.complete_delivery("poppy")

# 플레이어가 아침에 실내에 있어도 날짜당 추첨은 한 번이다. 다른 방문이 끝나야 연출을 시작한다.
func eligible(day: int, hour: float, clear: bool) -> bool:
	if day < 1 or not clear or hour < 9.0 or stage == Stage.FENCE:
		return false
	if stage in [Stage.DUE, Stage.BITTEN, Stage.AT_FENCE]:
		return true
	if stage == Stage.DONE:
		if day <= last_day:
			return false
		if _walk_roll_day != day:
			_walk_roll_day = day
			_walk_today = _roll(day, "poppy_walk", WALK_CHANCE)
		return _walk_today
	if day <= last_day:
		return false
	last_day = day
	chances += 1
	if chances >= 3 or _roll(day, "poppy", CHANCE):
		stage = Stage.DUE
	return stage == Stage.DUE

func _roll(day: int, key: String, percent: int) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_grid.world_seed, day, key])
	return rng.randi_range(1, 100) <= percent

func try_start(clear: bool, free: bool, delta: float) -> void:
	if _dog == null or motion != Motion.HOME:
		return
	_retry = maxf(0.0, _retry - delta)
	if _retry > 0.0 or not eligible(_clock.elapsed_days, _clock.hour, clear) or not free:
		return
	var player_cell: Vector2i = _grid.cell_at(_player.position)
	if not _grid.home.has_point(player_cell) or player_cell.distance_to(_grid.bed_rect.get_center()) > 7.0:
		return
	# 추첨과 실제 방문 사이에 설치하거나 회수한 기둥까지 반영한다.
	var resume := stage in [Stage.BITTEN, Stage.AT_FENCE]
	var fenced := stage == Stage.AT_FENCE or (stage == Stage.DUE and fence_count() >= GOAL)
	if not _find_destination(fenced):
		_retry = 1.0
		return
	_grid.grandmother_home.dog_away = true
	_dog.position = _start
	_dog.modulate.a = 0.0
	_dog.show()
	if stage == Stage.DONE:
		last_day = _clock.elapsed_days
		_move(Motion.WALK)
		return
	_player.greeting_open = true
	_player.face_guide(_stop)
	started.emit()
	_residents.withdraw(_grandma)
	_grandma.prepare_chase(_start, _grid.tile_size)
	if fenced:
		stage = Stage.AT_FENCE
	if resume:
		_dog.position = _stop
		_dog.modulate.a = 1.0
		_meet()
	else:
		if not fenced:
			_grass.position = _grid.weed_base(_cell)
			_grass.visible = not _grid.wild_weeds.has(_cell)
		_move(Motion.ENTER)
		speech.emit("멍! 멍!")

func _find_destination(fenced: bool) -> bool:
	if stage != Stage.DONE:
		return _find_fence_lane() if fenced else _find_lane()
	# 산책 당첨 여부와 별도로 추첨한다. 가까운 기둥이 없으면 원래 산책을 이어간다.
	_mark_on_walk = false
	if fence_count() > 0 and _roll(_clock.elapsed_days, "poppy_mark", WALK_MARK_CHANCE):
		_mark_on_walk = _find_fence_lane()
		return _mark_on_walk or _find_lane()
	return _find_lane() or _find_fence_lane()

# 기둥 옆에서 멈춘다. 난간이 가로로 이어진 곳에서는 앞이나 뒤로 평행하게 접근한다.
func _find_fence_lane() -> bool:
	var posts: Array = _grid.boundary.posts.keys()
	var near: Vector2i = _grid.cell_at(_player.position)
	posts.sort_custom(func(a: Vector2i, b: Vector2i): return a.distance_squared_to(near) < b.distance_squared_to(near))
	var feet: PackedVector2Array = _residents.blocking_feet(_dog)
	var fallback := Vector2.INF
	var fallback_post := Vector2i.ZERO
	var fallback_side := 0.0
	for offset: Vector2 in [Vector2(-0.65, 0.18), Vector2(0.65, 0.18), Vector2(0, 0.7), Vector2(0, -0.7)]:
		for cell: Vector2i in posts:
			var stop: Vector2 = _grid.cell_center(cell) + offset * _grid.tile_size
			var spot: Vector2i = _grid.cell_at(stop)
			if not _grid.home.has_point(spot) or _grid.is_farmland(spot) or _grid.installation_at(stop) or _grid.workbench_cell_occupied(spot):
				continue
			for side: float in [-1.0, 1.0]:
				if offset.x * side < 0.0 or not _try_lane(cell, stop, side, feet):
					continue
				if not _behind_tree(stop) and not _behind_tree(stop + Vector2.RIGHT * side * _grid.tile_size):
					return true
				if not fallback.is_finite():
					fallback = stop
					fallback_post = cell
					fallback_side = side
	return fallback.is_finite() and _try_lane(fallback_post, fallback, fallback_side, feet)

func _behind_tree(foot: Vector2) -> bool:
	var cell: Vector2i = _grid.cell_at(foot)
	for y in range(4):
		for x in range(-2, 3):
			var tree: Vector2 = _grid.tree_feet.get(cell + Vector2i(x, y), Vector2.INF)
			var gap := (tree - foot) / float(_grid.tile_size)
			if gap.y > 0 and gap.y < 3.2 and absf(gap.x) < 1.4:
				return true
	return false

# 밭의 작물과 잡초는 건드리지 않는다. 마당 풀이 없을 때는 빈 잔디 위에 연출용 한 포기만 놓는다.
func _find_lane() -> bool:
	var candidates: Array = _grid.wild_weeds.keys() if stage == Stage.DUE else []
	var center: Vector2i = _grid.bed_rect.get_center()
	for radius in range(2, 6):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) == radius:
					candidates.append(center + Vector2i(x, y))
	var feet: PackedVector2Array = _residents.blocking_feet(_dog)
	for cell: Vector2i in candidates:
		if not _grid.home.has_point(cell) or _grid.is_farmland(cell):
			continue
		if _grid.surface_at(cell) != _grid.Surface.GRASS or _grid.installation_at(_grid.cell_center(cell)):
			continue
		if not _grid.wild_weeds.has(cell) and not _grid.resident_can_stand(cell):
			continue
		for side: float in [-1.0, 1.0]:
			var stop: Vector2 = _grid.weed_base(cell) + Vector2.RIGHT * side * _grid.tile_size * 0.34
			if _try_lane(cell, stop, side, feet):
				return true
	return false

func _try_lane(cell: Vector2i, stop: Vector2, side: float, feet: PackedVector2Array) -> bool:
	if _grid.is_farmland(_grid.cell_at(stop)) or _grid.overlaps_actor(stop, feet):
		return false
	if stage == Stage.DONE and stop.distance_to(_player.position) > _grid.tile_size * 3.0:
		return false
	var step := Vector2.RIGHT * side * float(_grid.tile_size)
	var length := 0
	for i in range(1, 5):
		var point := stop + step * i
		var next: Vector2i = _grid.cell_at(point)
		if not _grid.home.has_point(next) or _grid.is_farmland(next) or _grid.has_ground_object(next) or _grid.forage.has(next):
			break
		if not _grid.walk_to(stop, point, Rect2i(), feet).is_equal_approx(point):
			break
		length = i
	if length < 2:
		return false
	_cell = cell
	_start = stop + step * length
	_stop = stop
	_side = side
	return true

func focus() -> Vector2:
	if _grid.boundary.posts.has(_cell):
		return _stop + Vector2(0.3 * _side, -0.1) * _grid.tile_size
	return _stop.lerp(_player.position, 0.24) + Vector2.UP * _grid.tile_size * 0.45

func dog_anchor() -> Vector2:
	return _dog.get_global_transform_with_canvas().origin + Vector2.UP * 20 * _dog.get_viewport().get_camera_2d().zoom.y

func _move(next: Motion) -> void:
	motion = next
	_time = 0.0

func _pose(column: int, left := false, lift := 0.0) -> void:
	var size := _dog.region_rect.size
	_dog.region_rect = Rect2(column * size.x, 0, size.x, size.y)
	_dog.flip_h = left
	_dog.offset.y = size.y * (-21.0 + lift) / 24.0

func advance(delta: float) -> void:
	_time += delta
	var speed: float = _grid.tile_size
	match motion:
		Motion.ENTER, Motion.WALK, Motion.RETURN, Motion.LEAVE:
			var leaving := motion in [Motion.RETURN, Motion.LEAVE]
			var target := _start if leaving else _stop
			var pace := 1.3 if walking() else 3.2
			var next := _dog.position.move_toward(target, speed * pace * delta)
			if walking() and not _residents.walk_actor(_dog, _dog.position, next).is_equal_approx(next):
				_go_home()
				return
			_dog.position = next
			_pose(2, (_side < 0) == leaving, -absf(sin(_time * pace * 6.0)) * 1.6)
			_dog.modulate.a = clampf(_dog.position.distance_to(_start) / (0.55 * speed), 0.0, 1.0)
			if motion == Motion.LEAVE:
				_grandma.chase_step(_start, speed * 2.1 * delta)
				_grandma.modulate.a = minf(1.0, _grandma.position.distance_to(_start) / (0.55 * speed))
			if _dog.position.is_equal_approx(target):
				if leaving:
					if motion == Motion.RETURN or _grandma.position.is_equal_approx(_start):
						_go_home()
				elif walking() and _mark_on_walk and _grid.boundary.posts.has(_cell):
					_move(Motion.WALK_SNIFF)
				elif walking():
					strolled.emit()
					_move(Motion.SIT)
					_pose(1)
				elif stage == Stage.AT_FENCE:
					_move(Motion.SNIFF)
					speech.emit("킁킁…")
				else:
					_move(Motion.NIBBLE)
					speech.emit("냠냠…")
		Motion.SIT:
			_pose(1)
			if _time >= 3.5:
				_move(Motion.RETURN)
		Motion.NIBBLE, Motion.SNIFF, Motion.WALK_SNIFF:
			var sniff := motion != Motion.NIBBLE
			if sniff and not _grid.boundary.posts.has(_cell):
				_finish_stop()
				return
			var toward: Vector2 = _grid.cell_center(_cell) - _stop
			var pose := (3 if toward.y < 0 else 0) if sniff and is_zero_approx(toward.x) else 2
			_pose(pose, _side > 0, 2.0 * absf(sin(_time * 8.0)))
			if sniff:
				_dog.position = _stop + toward.normalized() * sin(_time * TAU / 1.1) * 2.0
			if _time >= 1.1:
				_dog.position = _stop
				if sniff:
					if active():
						speech.emit("")
					_move(Motion.WALK_MARK if walking() else Motion.MARK)
				else:
					stage = Stage.BITTEN
					_grass.hide()
					_grid.remove_meadow_weed(_cell)
					_finish_stop()
		Motion.MARK, Motion.WALK_MARK:
			if _time >= 1.5 or not _grid.boundary.posts.has(_cell):
				_finish_stop()
			elif _time < 0.18:
				_pose(3)
			else:
				_pose(2, _side < 0)
				var lift := smoothstep(0.22, 0.5, _time) * (1.0 - smoothstep(1.15, 1.48, _time))
				var toward: Vector2 = _grid.cell_center(_cell) - _stop
				_mark.position = toward * 0.13 * lift / _dog.scale
				_dog.self_modulate.a = 0.0
				_mark.lift(_side < 0, lift)
				if _time - delta < 0.45 and _time >= 0.45:
					marked.emit()
					if active():
						speech.emit("쉬이…")
		Motion.CHASE:
			_pose(1, _side < 0)
			var target := _stop + Vector2.RIGHT * _side * speed
			_grandma.chase_step(target, speed * 2.0 * delta)
			_grandma.modulate.a = minf(1.0, _grandma.position.distance_to(_start) / (0.55 * speed))
			if _grandma.position.is_equal_approx(target):
				_meet()

func _finish_stop() -> void:
	_reset_pose()
	_dog.position = _stop
	if walking():
		_move(Motion.SIT)
		return
	speech.emit("")
	_grandma.show()
	_grandma.modulate.a = 0.0
	_move(Motion.CHASE)

func _reset_pose() -> void:
	_mark.hide()
	_dog.self_modulate.a = 1.0
	_pose(1)

func _meet() -> void:
	_move(Motion.TALK)
	_pose(1)
	_grandma.show()
	_grandma.position = _stop + Vector2.RIGHT * _side * _grid.tile_size
	_grandma.face_farmer(_player.position)
	_dialogue.ask_poppy(_grandma, _affinity.answer_for("poppy"), _offer, stage == Stage.AT_FENCE)

func _offer() -> void:
	if stage == Stage.AT_FENCE:
		_dialogue.guest_dialogue(_grandma.SPEAKER, _grandma.PORTRAIT, PackedStringArray([
			"아침에 나물 무친 김에 도시락을 하나 더 쌌어. 일하다 출출할 때 먹어."
		]), _give, "", true)
		return
	_dialogue.guest_dialogue(_grandma.SPEAKER, _grandma.PORTRAIT, PackedStringArray([
		"참, 우디가 뽀삐 집을 지어 주고 남은 울타리가 좀 있어.",
		"밭 둘레에 몇 개만 세워 봐. 뽀삐도 어딜 돌아가야 할지 알 거여."
	]), _give, "", true)

func _give() -> void:
	if stage not in [Stage.BITTEN, Stage.AT_FENCE]:
		return
	var fenced := stage == Stage.AT_FENCE
	var item := "lunchbox" if fenced else "wooden_fence"
	var amount := 1 if fenced else GOAL
	if fenced:
		_complete()
	else:
		stage = Stage.FENCE
	var waiting: int = _player.inventory.grant_reward(item, amount)
	changed.emit()
	gift_given.emit()
	_dialogue.show_poppy_gift(_grandma, _player.inventory.catalog[item], amount, waiting, _leave)

func _leave() -> void:
	_grandma.finish_talking()
	_move(Motion.LEAVE)

func _go_home() -> void:
	var was_event := active()
	_move(Motion.HOME)
	_grid.grandmother_home.dog_away = false
	_dog.position = _grid.grandmother_home.dog_foot
	_dog.modulate.a = 1.0
	_reset_pose()
	if was_event:
		_residents.withdraw(_grandma)
		_grandma.modulate.a = 1.0
	finished.emit(was_event)

func stop_walk() -> void:
	if walking():
		_go_home()
