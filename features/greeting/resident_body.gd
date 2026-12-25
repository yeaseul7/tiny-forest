extends Sprite2D

signal hammer_struck

const GroundShadow := preload("res://features/farm/ground_shadow.gd")
## 필드에서 얼굴의 눈과 안경테가 구분되는 표시 배율. 발의 원점은 그대로 둔다.
const FIELD_SCALE := 1.125
const STAND_FRAME := {&"down": 0, &"left": 1, &"right": 2, &"up": 3}

@export var stride_frames: SpriteFrames
@export var stride_height := 105.0
@export var display_scale := FIELD_SCALE
@export var threshold_travel := 6.0
## 정면 `idle`(반복)과 `action`(1회) 동작. 칸 크기와 발 기준점은 정면 대기 원화와 같다.
@export var pose_frames: SpriteFrames
## 장소별 작업은 첫 프레임에서 도구를 준비하고 같은 동작을 한 번씩 재생한다.
@export var action_animation: StringName = &"action"
## 가끔 하는 행동 사이의 무작위 간격(초).
@export var action_interval := Vector2(8.0, 15.0)
## 플레이어를 바라보기 시작하는 거리(칸).
@export var notice_tiles := 1.6
## 별도 서기 자세가 없는 주민이 농부를 바라볼 때 쓰는 걷기 시트의 프레임.
@export var facing_frames: Dictionary[StringName, int] = {}
var _walk := AnimatedSprite2D.new()
var _pose := Sprite2D.new()
var _boots: Sprite2D
var _moving := false
var _stride_phase := 0.0
var _acting := false
var _frame := 0
var _frame_time := 0.0
var _until_action := 0.0
var _rng := RandomNumberGenerator.new()
const Speech := preload("res://features/greeting/speech_motion.gd")
var _talk_motion: Node
var _ambient := false
var _hammer: Sprite2D
var _peg: Sprite2D
var _grip: Callable
const HAMMER_POSES := [0, 0, 1, 1, 2, 2, 2, 3, 4, 4, 4, 5, 5, 5, 0, 0]
const CHIP_SPEEDS := [Vector2(-22, -72), Vector2(24, -56), Vector2(13, -90)]
var _chips: Array[Sprite2D] = []

func equip_hammer(source: Node) -> void:
	if _hammer:
		return
	_hammer = source.get_node("Build/Hammer").duplicate()
	_peg = source.get_node("Build/Peg").duplicate()
	_pose.add_child(_hammer)
	_pose.add_child(_peg)
	for i in CHIP_SPEEDS.size():
		var chip := Sprite2D.new()
		chip.texture = preload("res://assets/effects/wood_chip.png")
		chip.hide()
		_peg.add_child(chip)
		_chips.append(chip)
	_grip = source.position_hammer
	_hammer.hide()
	_peg.hide()


func _ready() -> void:
	scale *= display_scale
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
	# 우디는 대화할 때 상체만 움직이도록 같은 방향의 장화를 분리한다.
	if pose_frames != null and pose_frames.has_animation(&"boots"):
		_boots = Sprite2D.new()
		_boots.texture = pose_frames.get_frame_texture(&"boots", 0)
		_boots.offset.y = -_boots.texture.get_height() * 0.5
		_boots.show_behind_parent = true
		_pose.add_child(_boots)
	# 게임에서는 전역 난수가 실행마다 달라지고, 테스트가 전역 시작값을 고정하면 행동 간격도 고정된다.
	_rng.seed = randi()
	_until_action = _next_interval()
	if pose_frames != null:
		_show_pose(&"idle", 0)

func enable_sun_shadow() -> void:
	# 부모는 기준 위치만 제공한다. 현재 표시 중인 자세의 원화와 발선을 사용한다.
	GroundShadow.cast_sun(_walk, true)
	GroundShadow.cast_sun(_pose, true)
	if _boots != null:
		GroundShadow.cast_sun(_boots, true)

func walk(step: float, direction := Vector2.DOWN) -> void:
	stop_talking()
	_moving = true
	_acting = false
	_show_stride(_facing(direction), posmod(floori(step / TAU * 4), 4))

# 우디의 농장 방문과 텐트 안내는 실제 이동한 1.25칸마다 두 걸음을 재생한다.
func walk_by(motion: Vector2, tile_size: float) -> float:
	if not motion.is_zero_approx():
		_stride_phase = fposmod(_stride_phase + motion.length() * TAU / (tile_size * 1.25), TAU)
		walk(_stride_phase, motion)
	return _stride_phase

func stand() -> void:
	_stride_phase = 0.0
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
	if pose_frames == null or _moving or _talk_motion != null or not is_visible_in_tree():
		return
	var farmer := _nearby_farmer()
	if farmer != null and (not _acting or farmer.get("interaction_blocked")):
		face_farmer(farmer)
		return
	advance_idle(delta)

func advance_idle(delta: float, allow_action := true) -> void:
	if _talk_motion != null:
		return
	if _acting:
		_advance(action_animation, delta)
		if _ambient and not _acting:
			start_remark()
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
	if animation == &"hammer":
		_advance_hammer(delta)
		return
	_frame_time += delta
	var speed := pose_frames.get_animation_speed(animation)
	var length := pose_frames.get_frame_duration(animation, _frame) / speed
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
		length = pose_frames.get_frame_duration(animation, _frame) / speed
	_show_pose(animation, _frame)

func _advance_hammer(delta: float) -> void:
	# 두 번 내려친 뒤 잠시 쉰다. 타격음과 파편은 같은 접촉 시점을 사용한다.
	var previous := _frame_time
	_frame_time += delta
	for hit in [0.4, 1.2]:
		if previous < hit and _frame_time >= hit:
			hammer_struck.emit()
	var tick := floori(_frame_time * 20)
	_frame = HAMMER_POSES[tick % HAMMER_POSES.size()]
	if tick >= 2 * HAMMER_POSES.size():
		_acting = false
		_until_action = 0.4
		_frame = 0
	_show_pose(&"hammer", _frame)
	var elapsed := _frame_time - (1.2 if _frame_time >= 1.2 else 0.4)
	for i in _chips.size():
		var chip := _chips[i]
		chip.visible = elapsed >= 0 and elapsed < 0.3
		if chip.visible:
			chip.position = Vector2(7, 0) + CHIP_SPEEDS[i] * elapsed + Vector2.DOWN * 300 * elapsed * elapsed
			chip.rotation = elapsed * (i + 1) * 4

func face_farmer(farmer: Node2D) -> void:
	face_direction(farmer.global_position - global_position)

func face_direction(direction: Vector2) -> void:
	_moving = false
	_stride_phase = 0.0
	_acting = false
	var facing := _facing(direction)
	_frame = 0
	_frame_time = 0.0
	if facing == &"down":
		_show_pose(&"idle", 0)
	elif pose_frames.has_animation(&"stand"):
		_show_pose(&"stand", STAND_FRAME[facing])
		if _boots != null:
			_boots.texture = pose_frames.get_frame_texture(&"boots", STAND_FRAME[facing])
	else:
		_show_stride(facing, facing_frames.get(facing, 0))

## 실내 이동과 작업이 멈춘 동안에도 대화 상대의 상체만 움직인다.
func start_talking(farmer: Node2D) -> void:
	stop_talking()
	face_farmer(farmer)
	if _pose.visible and _pose.texture == pose_frames.get_frame_texture(&"idle", 0):
		_start_front_motion()
	else:
		_talk_motion = Speech.begin(_pose if _pose.visible else _walk)

func _start_front_motion() -> void:
	var kind := Speech.Kind.TALK
	if pose_frames == preload("res://assets/npcs/woody_poses.tres"):
		kind = Speech.Kind.SCRATCH
	elif pose_frames == preload("res://assets/npcs/shopkeeper_poses.tres"):
		kind = Speech.Kind.WAVE
	elif pose_frames == preload("res://assets/npcs/village_headman_poses.tres"):
		kind = Speech.Kind.ELDER
	_talk_motion = Speech.begin(_pose, kind)

func start_front_talking() -> void:
	if _talk_motion != null and not _ambient:
		return
	stop_talking()
	stand()
	_start_front_motion()

func start_remark() -> void:
	if _moving or _talk_motion != null:
		return
	_ambient = true
	# 도끼나 대패를 쓰고 있으면 마지막 작업 프레임 뒤에 손을 든다.
	if not _acting:
		stand()
		_start_front_motion()

func finish_remark() -> void:
	if _ambient:
		stop_talking()

func stop_talking() -> void:
	_ambient = false
	if _talk_motion == null:
		return
	_talk_motion.finish()
	_talk_motion = null
	if pose_frames != null and _pose.visible and not _acting:
		stand()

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
	if _boots != null:
		_boots.visible = animation == &"stand"
		_boots.self_modulate = Color(self_modulate, 1)
	_pose.texture = pose_frames.get_frame_texture(animation, index)
	# 작업 셀은 긴 도구의 여백만 넓다. 정면 원화와 아래쪽 중앙 발선을 맞춘다.
	_pose.offset = offset + (texture.get_size() - _pose.texture.get_size()) * Vector2(0.5, 1.0)
	if _hammer:
		_hammer.visible = animation == &"hammer"
		# 공사 중인 집의 왼쪽 기둥을 향한다. 대화와 공방 작업에는 원래 기준점을 쓴다.
		_pose.transform = Transform2D(Vector2.LEFT, Vector2.DOWN, Vector2(-18, -6)) if _hammer.visible else Transform2D.IDENTITY
		_peg.visible = _hammer.visible
		if not _hammer.visible or index == 0:
			for chip in _chips:
				chip.hide()
		if _hammer.visible:
			if index == 4:
				_pose.offset.x -= 6
			_grip.call(_hammer, _peg, index)
	_pose.self_modulate = Color(self_modulate, 1)
	self_modulate.a = 0
	_pose.show()

func _show_stride(facing: StringName, index: int) -> void:
	_pose.hide()
	# 문턱을 넘을 때의 높이는 cross_threshold가 해당 프레임에만 적용한다.
	_walk.position.y = 0.0
	_walk.animation = facing
	_walk.frame = index
	_walk.self_modulate = Color(self_modulate, 1)
	self_modulate.a = 0
	_walk.show()

func _facing(direction: Vector2) -> StringName:
	if absf(direction.x) > absf(direction.y):
		return &"left" if direction.x < 0 else &"right"
	return &"up" if direction.y < 0 else &"down"

func _next_interval() -> float:
	return _rng.randf_range(action_interval.x, action_interval.y)
