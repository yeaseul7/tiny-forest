extends Node

var grid: RefCounted
var player: Node2D
var _feet: Dictionary[Node2D, Vector2] = {}
var _steps: Dictionary[Node2D, Tween] = {}
var _hidden := false

func blocking_feet(mover: Node2D) -> PackedVector2Array:
	var feet := PackedVector2Array()
	if mover != player:
		feet.append(player.standing_position)
	for actor in _feet:
		if actor == mover or not actor.is_visible_in_tree():
			continue
		feet.append(actor.position)
		if _steps.has(actor):
			feet.append(_feet[actor])
	return feet

func walk_actor(mover: Node2D, start: Vector2, end: Vector2) -> Vector2:
	return grid.walk_to(start, end, Rect2i(), blocking_feet(mover))

func _needs_space(actor: Node2D) -> bool:
	return grid.installation_at(actor.position) or grid.overlaps_actor(actor.position, blocking_feet(actor))

func register(actor: Node2D, saved: Variant = null) -> void:
	if actor == null:
		return
	if _feet.has(actor):
		_stop_step(actor)
	if saved is Vector2 and saved.is_finite() and grid.contains(grid.cell_at(saved)):
		actor.position = saved
	_feet[actor] = actor.position
	if _needs_space(actor):
		_feet[actor] = _nearest_free_foot(actor)
	actor.position = _feet[actor]
	actor.visible = not _hidden

func withdraw(actor: Node2D) -> void:
	if _feet.has(actor):
		_stop_step(actor)
		_feet.erase(actor)
	actor.hide()

func displacing(actor: Node2D) -> bool:
	return _steps.has(actor)

func track_step(actor: Node2D, foot: Vector2) -> void:
	actor.position = foot
	_feet[actor] = foot

func snapshot() -> Dictionary:
	var positions := {}
	for actor in _feet:
		positions[String(actor.name)] = _feet[actor]
	return positions

func set_placing(placing: bool) -> void:
	if _hidden == placing:
		return
	_hidden = placing
	for actor in _feet:
		_stop_step(actor)
		actor.visible = not placing
	if not placing:
		for actor in _feet:
			if _needs_space(actor):
				_feet[actor] = _nearest_free_foot(actor)
				actor.position = _feet[actor]

func placement_finished() -> void:
	_hidden = false
	for actor in _feet:
		_stop_step(actor)
		actor.show()
	for actor in _feet:
		var origin := _feet[actor]
		if not _needs_space(actor):
			continue
		var foot := _nearest_free_foot(actor)
		_feet[actor] = foot
		# 빈자리에서 원래 위치를 향해 닿을 수 있는 만큼만 되짚어 마지막 걸음을 시작한다.
		var approach := foot.move_toward(origin, grid.tile_size * 0.35)
		actor.position = walk_actor(actor, foot, approach)
		if not walk_actor(actor, actor.position, foot).is_equal_approx(foot):
			actor.position = foot
		if actor.position.is_equal_approx(foot):
			continue
		var step := actor.create_tween().set_parallel()
		_steps[actor] = step
		step.tween_method(_advance_step.bind(actor), actor.position, foot, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		if actor.has_method("walk"):
			step.tween_method(actor.walk.bind(foot - actor.position), 0.0, TAU, 0.22)
		step.chain().tween_callback(_stop_step.bind(actor))

func _advance_step(next: Vector2, actor: Node2D) -> void:
	actor.position = walk_actor(actor, actor.position, next)
	if not actor.position.is_equal_approx(next):
		_feet[actor] = actor.position
		_stop_step(actor)

func _stop_step(actor: Node2D) -> void:
	if _steps.has(actor):
		_steps[actor].kill()
		_steps.erase(actor)
		if actor.has_method("stand"):
			actor.stand()
	actor.position = _feet[actor]

func _nearest_free_foot(actor: Node2D) -> Vector2:
	var origin: Vector2i = grid.cell_at(_feet[actor])
	# 방금 발밑에 놓인 설치물에서 나올 경로를 구한다. 주위의 시설과 나무도 걸음마다 검사한다.
	var vacated := Rect2i()
	if grid.bench_bounds.has_point(_feet[actor]):
		vacated = Rect2i(grid.cell_at(grid.bench_bounds.position), Vector2i(grid.bench_bounds.size / grid.tile_size))
	elif grid.has_storage_at(origin) or grid.boundary.posts.has(origin):
		vacated = Rect2i(origin, Vector2i.ONE)
	var occupied := {player.occupied_cell(): true}
	var blockers := blocking_feet(actor)
	for other in _feet:
		if other != actor:
			occupied[grid.cell_at(_feet[other])] = true
	var cells: Array[Vector2i] = [origin]
	var visited := {origin: true}
	var index := 0
	while index < cells.size():
		var cell := cells[index]
		index += 1
		var start: Vector2 = _feet[actor] if cell == origin else grid.cell_center(cell)
		for direction: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
			var next := cell + direction
			if visited.has(next) or not grid.contains(next):
				continue
			var destination: Vector2 = grid.cell_center(next)
			if not grid.walk_to(start, destination, vacated, blockers).is_equal_approx(destination):
				continue
			if not occupied.has(next) and not grid.overlaps_actor(destination, blockers) and grid.resident_can_stand(next):
				return destination
			visited[next] = true
			cells.append(next)
	return _feet[actor]
