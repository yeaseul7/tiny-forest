extends "res://features/greeting/headman_room.gd"

# 원화의 계산대와 매대, 벤치가 차지하는 바닥 영역.
const COUNTER := Rect2(83, 98, 91, 44)
const PRODUCE_STAND := Rect2(177, 99, 95, 31)
const BENCH := Rect2(234, 119, 44, 77)
const SERVICE_AREA := Rect2(103, 141, 58, 20)

func _ready() -> void:
	super()
	resized.connect(_fit_room)

func enter() -> void:
	guest.position = Vector2(140, 198)
	facing = Vector2i.UP
	show()
	_fit_room()
	stop_walking()

func _fit_room() -> void:
	if visible:
		fit(Rect2(Vector2.ZERO, size))

func set_repaired(repaired: bool) -> void:
	$Layout/Actors/RepairedBench.visible = repaired
	$Layout/Actors/BrokenBench.visible = not repaired

func _can_stand(foot: Vector2) -> bool:
	# 부서진 작업대도 같은 자리를 차지한다.
	if Rect2(27, 131, 42, 18).has_point(foot):
		return false
	return super(foot) and not (COUNTER.has_point(foot) or PRODUCE_STAND.has_point(foot) or BENCH.has_point(foot))

func _near_host() -> bool:
	return SERVICE_AREA.has_point(guest.position)

func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and is_physics_processing() and not event.is_echo():
		interact(event)
		get_viewport().set_input_as_handled()
