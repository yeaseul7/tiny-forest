extends "res://features/greeting/walk_in_room.gd"

const MOVE_ACTIONS := [&"move_left", &"move_right", &"move_up", &"move_down"]
# 마지막 전신 프레임에서 베개에 닿는 뒷머리의 중심.
const PILLOW_CONTACT := Vector2(24, 22)

@export var sleeping_bag := Rect2()
@export var pillow_position := Vector2.ZERO

@onready var resting_guest: AnimatedSprite2D = $Layout/Actors/RestingGuest
@onready var sleep_text: Label = $Layout/Actors/RestingGuest/SleepText
@onready var _pose_count := resting_guest.sprite_frames.get_frame_count(&"lie_down")
@onready var _pose_fps := resting_guest.sprite_frames.get_animation_speed(&"lie_down")
@onready var _pose_seconds := _pose_count / _pose_fps
@onready var rest_hint: Label = $RestHint

var _rested_near_bed := false
var _wants_rest := false
var _rest_time := 0.0
var _breath_frame := 0.0
var _approach_seconds := 0.0
var _bedside := Vector2.ZERO
var _seat := Vector2.ZERO

func enter() -> void:
	_rested_near_bed = false
	_wants_rest = false
	_rest_time = 0.0
	_stop_breathing()
	guest.show()
	resting_guest.hide()
	rest_hint.hide()
	super()

func is_resting() -> bool:
	return _wants_rest and _rest_time >= _approach_seconds + _pose_seconds

func _can_stand(foot: Vector2) -> bool:
	return not sleeping_bag.has_point(foot) and super(foot)

func _physics_process(delta: float) -> void:
	if is_resting():
		_advance_breathing(delta)
		return
	if _wants_rest or _rest_time > 0.0:
		var end := _approach_seconds + _pose_seconds if _wants_rest else 0.0
		_rest_time = move_toward(_rest_time, end, delta)
		_draw_rest_pose()
		if is_resting():
			resting_guest.animation = &"breathe"
			sleep_text.show()
			_advance_breathing(0.0)
		return
	# 침낭 옆으로 일어난 직후에는 충분히 떨어질 때까지 다시 눕지 않는다.
	if not sleeping_bag.grow(6).has_point(guest.position):
		_rested_near_bed = false
	var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var next: Vector2 = guest.position + direction * WALK_SPEED * delta
	if not _rested_near_bed and sleeping_bag.has_point(next):
		_begin_rest()
		return
	super(delta)

func interact(event: InputEvent) -> void:
	if _wants_rest or _rest_time > 0.0:
		if _wants_rest and (event.is_action_pressed("use_tool") or MOVE_ACTIONS.any(event.is_action_pressed)):
			_stop_breathing()
			_wants_rest = false
			rest_hint.hide()
		return
	super(event)

func _advance_breathing(delta: float) -> void:
	var frames := resting_guest.sprite_frames
	var count := frames.get_frame_count(&"breathe")
	_breath_frame = fposmod(_breath_frame + delta * frames.get_animation_speed(&"breathe"), count)
	resting_guest.frame = floori(_breath_frame)
	# 숨 한 번에 맞춰 글자가 머리 위로 떠올랐다가 사라진다.
	var progress := _breath_frame / count
	sleep_text.position = Vector2(6, -70) + (Vector2(6, -11) * progress).round()
	sleep_text.visible_characters = mini(3, 1 + floori(progress * 6.0))
	sleep_text.modulate.a = smoothstep(0.0, 0.1, progress) * (1.0 - smoothstep(0.7, 0.96, progress))

func _stop_breathing() -> void:
	_breath_frame = 0.0
	sleep_text.hide()
	if resting_guest.animation == &"breathe":
		resting_guest.animation = &"lie_down"
		resting_guest.frame = _pose_count - 1

func _begin_rest() -> void:
	_bedside = guest.position
	_seat = Vector2(sleeping_bag.get_center().x, sleeping_bag.end.y + 1.0)
	var distance := (_bedside - _seat).abs()
	_approach_seconds = (distance.x + distance.y) / WALK_SPEED
	_rested_near_bed = true
	_wants_rest = true
	$DoorHint.hide()

func _draw_rest_pose() -> void:
	var at_edge := _rest_time > _approach_seconds
	guest.visible = not at_edge
	resting_guest.visible = at_edge
	rest_hint.visible = is_resting()
	if not at_edge:
		# 옆에서 접근해도 침낭의 하단을 돌아 마루를 따라 움직인다.
		var corner := Vector2(_bedside.x, _seat.y)
		var distance := _rest_time * WALK_SPEED
		var foot := _bedside.move_toward(corner, distance)
		if foot.is_equal_approx(corner):
			foot = corner.move_toward(_seat, maxf(0.0, distance - _bedside.distance_to(corner)))
		var motion: Vector2 = foot - guest.position
		if not motion.is_zero_approx():
			_face(motion)
		guest.position = foot
		guest.update_state(facing, _rest_time > 0.0, 3.0)
		return
	guest.position = _seat
	guest.pause()
	# 눕는 도중에도 같은 전신 자세에서 되짚어 일어날 수 있다.
	var pose_time := _rest_time - _approach_seconds
	resting_guest.frame = mini(floori(pose_time * _pose_fps), _pose_count - 1)
	var recline := smoothstep(1.0 / _pose_fps, _pose_seconds, pose_time)
	var pillow_offset := (resting_guest.offset + PILLOW_CONTACT) * resting_guest.scale
	resting_guest.position = _seat.lerp(pillow_position - pillow_offset, recline)
