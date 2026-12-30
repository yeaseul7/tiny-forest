extends "res://features/greeting/walk_in_room.gd"

const WINDOW_SPOT := Vector2(141, 101)
const WINDOW_LEFT := Vector2(119, 101)
const WINDOW_FRONT := Vector2(144, 130)
const CoupleMotion := preload("res://features/greeting/couple_motion.gd")
@onready var couple: CoupleMotion = $Layout/Actors/Host/Couple
var table_vase: Sprite2D
var dining := false
var _dialogue_scale := 1.0
var _quiet := false
var _talking := false

func _ready() -> void:
	super()
	table_vase = furnishings.get_node("Dining/Vase")
	visibility_changed.connect(_refresh_window_pose)
	_refresh_window_pose()

func begin_dinner(dialogue_scale := 1.0) -> void:
	dining = true
	_dialogue_scale = dialogue_scale
	_talking = false
	_quiet = false
	host.position = Vector2(73, 122)
	host.show()
	guest.position = Vector2(132, 140)
	facing = Vector2i.LEFT
	stop_walking()
	show()
	_fit_room()
	_refresh_window_pose()

func _fit_room() -> void:
	if not dining:
		super()
		return
	# 대화창 위에 식탁과 세 사람을 함께 담는다.
	var screen := preload("res://features/ui/ui_scale.gd").safe_area(get_viewport(), get_window())
	var available := minf(screen.size.y * 0.64, screen.size.y - 155.0 * _dialogue_scale - 15.0)
	var factor := minf(screen.size.x / 150.0, maxf(available, 80.0) / 98.0)
	layout.scale = Vector2.ONE * factor
	var left := maxf(0, (screen.size.x - 288 * factor) * 0.5)
	layout.position = (screen.position + Vector2(left, available * 0.47 - 121 * factor)).round()

func sit_for_dinner() -> void:
	guest.position = Vector2(96, 165)
	guest.play(&"sit_down")

func end_dinner() -> void:
	hide()
	dining = false
	host.position = WINDOW_SPOT

func fit(screen: Rect2) -> void:
	super(screen)
	# 창가의 작은 눈이 한쪽만 두꺼워지지 않도록 가까운 정수 배율에 맞춘다.
	var pixel := layout.scale.x * host.scale.x / CoupleMotion.DENSITY
	if pixel > 0.0:
		var ratio := roundf(pixel) / pixel
		couple.scale = Vector2.ONE / CoupleMotion.DENSITY * (ratio if absf(ratio - 1.0) <= 0.1 else 1.0)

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
	couple.finish_speech(false)
	_talking = false
	_refresh_window_pose()
	explore()

func finish_couple_speech(ambient: bool) -> void:
	couple.finish_speech(ambient)
	if dining and not ambient:
		_refresh_window_pose()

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
