extends "res://features/greeting/walk_in_room.gd"

const WINDOW_SPOT := Vector2(141, 83)
const WINDOW_LEFT := Vector2(110, 86)
const WINDOW_FRONT := Vector2(144, 107)
@onready var couple: AnimatedSprite2D = $Layout/Actors/Host/Couple
var _quiet := false
var _talking := false

func _ready() -> void:
	super()
	visibility_changed.connect(_refresh_window_pose)
	_refresh_window_pose()

func set_couple_present(present: bool, quiet: bool) -> void:
	if present == host.visible and quiet == _quiet:
		return
	if present and not host.visible:
		host.position = WINDOW_SPOT
		if visible and guest.position.distance_to(WINDOW_SPOT) < 26.0:
			# 손님이 창 앞에 있으면 주방 쪽 조리대를 피하고 빈 마루에 선다.
			host.position = WINDOW_LEFT if guest.position.distance_squared_to(WINDOW_LEFT) > guest.position.distance_squared_to(WINDOW_FRONT) else WINDOW_FRONT
	host.visible = present
	_quiet = quiet
	_refresh_window_pose()
	_refresh_door_hint()

func start_conversation() -> void:
	_talking = true
	face_host()
	_refresh_window_pose()

func finish_conversation() -> void:
	_talking = false
	_refresh_window_pose()
	explore()

func _refresh_window_pose() -> void:
	if is_visible_in_tree() and host.visible and not _quiet and not _talking:
		couple.play(&"window_tea")
	else:
		couple.stop()

func _points_at_host(target: Vector2) -> bool:
	var cel := couple.sprite_frames.get_frame_texture(couple.animation, couple.frame)
	return Rect2(couple.offset, cel.get_size()).has_point(couple.to_local(target))

func _refresh_door_hint() -> void:
	super()
	$TalkHint.visible = is_physics_processing() and host.visible and _near_host()

func stop_walking() -> void:
	super()
	$TalkHint.hide()

func _can_stand(foot: Vector2) -> bool:
	var couple_bounds := Rect2(host.position - Vector2(19, 5), Vector2(38, 10))
	return super(foot) and not (host.visible and couple_bounds.has_point(foot))
