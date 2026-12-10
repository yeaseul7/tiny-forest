extends Sprite2D

## 필드에서 얼굴의 눈과 안경테가 구분되는 표시 배율. 발의 원점은 그대로 둔다.
const FIELD_SCALE := 1.125

@export var stride_frames: SpriteFrames
@export var stride_height := 105.0
@export var threshold_travel := 6.0
@export var mirror_second_front_step := false
## 정면 `idle`(반복)과 `action`(1회) 동작. 칸 크기와 발 기준점은 정면 대기 원화와 같다.
@export var pose_frames: SpriteFrames
## 장소별 작업은 첫 프레임에서 도구를 준비하고 같은 동작을 한 번씩 재생한다.
@export var action_animation: StringName = &"action"
## 가끔 하는 행동 사이의 무작위 간격(초).
@export var action_interval := Vector2(8.0, 15.0)
## 플레이어를 바라보기 시작하는 거리(칸).
@export var notice_tiles := 1.6
## 농부를 바라볼 때 쓰는 걷기 시트의 발 모은 프레임. 없는 방향은 0번이고,
## -1이면 그 방향에 서 있는 프레임이 없어 정면 대기 첫 자세를 유지한다.
@export var facing_frames: Dictionary[StringName, int] = {}
var _walk := AnimatedSprite2D.new()
var _pose := Sprite2D.new()
var _moving := false
var _acting := false
var _frame := 0
var _frame_time := 0.0
var _until_action := 0.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	scale *= FIELD_SCALE
	_walk.sprite_frames = stride_frames
	_walk.centered = false
	_walk.offset = Vector2(-32, -106)
	_walk.scale = Vector2.ONE * stride_height / 103.0
	_walk.hide()
	add_child(_walk)
	_pose.centered = false
	_pose.offset = offset
	_pose.hide()
	add_child(_pose)
	# 게임에서는 전역 난수가 실행마다 달라지고, 테스트가 전역 시작값을 고정하면 행동 간격도 고정된다.
	_rng.seed = randi()
	_until_action = _next_interval()
	if pose_frames != null:
		_show_pose(&"idle", 0)

func walk(step: float, direction := Vector2.DOWN) -> void:
	_moving = true
	_acting = false
	_show_stride(_facing(direction), posmod(floori(step / TAU * 4), 4))

func stand() -> void:
	_moving = false
	_acting = false
	_frame = 0
	_frame_time = 0.0
	_walk.hide()
	self_modulate.a = 1
	if pose_frames != null:
		_show_pose(&"idle", 0)

func cross_threshold(outside: float, direction: Vector2) -> void:
	if outside >= 1.0:
		_walk.position.y = 0.0
		stand()
	else:
		walk(TAU * outside, direction)
		_walk.position.y = -roundf(threshold_travel * (1.0 - outside) / FIELD_SCALE)
		_walk.visible = outside > 0.12

## 가끔 하는 행동을 지금 한 번 재생한다. 수리 장면처럼 정해진 순간에도 쓴다.
func play_action() -> void:
	if pose_frames == null or _moving:
		return
	_acting = true
	_frame = 0
	_frame_time = 0.0
	_show_pose(action_animation, 0)

func is_acting() -> bool:
	return _acting

## 화면 갱신에서만 동작을 고른다. 게임 상태는 바꾸지 않는다.
func _process(delta: float) -> void:
	if pose_frames == null or _moving or not is_visible_in_tree():
		return
	var farmer := _nearby_farmer()
	if farmer != null and (not _acting or farmer.get("interaction_blocked")):
		face_farmer(farmer)
		return
	advance_idle(delta)

func advance_idle(delta: float, allow_action := true) -> void:
	if _acting:
		_advance(action_animation, delta)
		return
	var resting := not allow_action or _weather_calms()
	if resting or action_animation == &"action":
		_advance(&"idle", delta)
	else:
		_show_pose(action_animation, 0)
	if resting:
		return
	_until_action -= delta
	if _until_action <= 0.0:
		_until_action = _next_interval()
		play_action()

func _advance(animation: StringName, delta: float) -> void:
	_frame_time += delta
	var length := 1.0 / pose_frames.get_animation_speed(animation)
	while _frame_time >= length:
		_frame_time -= length
		_frame += 1
		if _frame >= pose_frames.get_frame_count(animation):
			if animation == action_animation:
				_acting = false
				_frame = 0
				_frame_time = 0.0
				_show_pose(&"idle" if action_animation == &"action" else action_animation, 0)
				return
			_frame = 0
	_show_pose(animation, _frame)

func face_farmer(farmer: Node2D) -> void:
	_acting = false
	var facing := _facing(farmer.global_position - global_position)
	_frame = 0
	_frame_time = 0.0
	var index: int = facing_frames.get(facing, 0)
	if facing == &"down" or index < 0:
		_show_pose(&"idle", 0)
	else:
		_show_stride(facing, index)

func _nearby_farmer() -> Node2D:
	var farmer := get_tree().get_first_node_in_group(&"farmer") as Node2D
	if farmer == null or not farmer.is_visible_in_tree():
		return null
	var grid: Variant = farmer.get("grid")
	var tile: float = grid.tile_size if grid != null else 32.0
	var space := farmer.get_parent() as Node2D
	var here: Vector2 = space.to_local(global_position) if space != null else global_position
	return farmer if farmer.position.distance_to(here) <= tile * notice_tiles else null

## 뇌우·태풍처럼 주민이 쉬는 날씨에는 새 행동을 시작하지 않는다. 진행 중인 행동은 마친다.
func _weather_calms() -> bool:
	var view := get_tree().get_first_node_in_group(&"weather_view")
	var weather: Resource = view.get("weather") if view != null else null
	return weather != null and weather.get("calms_residents") == true

func _show_pose(animation: StringName, index: int) -> void:
	_walk.hide()
	_pose.texture = pose_frames.get_frame_texture(animation, index)
	# 작업 셀은 긴 도구의 여백만 넓다. 정면 원화와 아래쪽 중앙 발선을 맞춘다.
	_pose.offset = offset + (texture.get_size() - _pose.texture.get_size()) * Vector2(0.5, 1.0)
	_pose.self_modulate = Color(self_modulate, 1)
	self_modulate.a = 0
	_pose.show()

func _show_stride(facing: StringName, index: int) -> void:
	_pose.hide()
	_walk.animation = facing
	_walk.frame = index
	# 두 번째 디딤만 반전한다. 발을 모은 프레임까지 뒤집으면 얼굴이 좌우로 깜빡인다.
	_walk.flip_h = mirror_second_front_step and facing == &"down" and index == 2
	_walk.self_modulate = Color(self_modulate, 1)
	self_modulate.a = 0
	_walk.show()

func _facing(direction: Vector2) -> StringName:
	if absf(direction.x) > absf(direction.y):
		return &"left" if direction.x < 0 else &"right"
	return &"up" if direction.y < 0 else &"down"

func _next_interval() -> float:
	return _rng.randf_range(action_interval.x, action_interval.y)
