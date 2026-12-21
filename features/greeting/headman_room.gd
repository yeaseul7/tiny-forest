extends ColorRect

signal exit_requested
signal talk_requested

# 실내 좌표는 원본 배경을 75%로 줄인 288×192px 방을 기준으로 한다.
const ROOM_SCALE := 0.75
const FLOOR := Rect2(17, 83, 254, 94)
const DOORWAY := Rect2(124, 169, 40, 23)
const VISITOR_START := Vector2(158, 99)
const WALK_SPEED := 80.0

@export var walkable_floor := FLOOR
@export var doorway := DOORWAY
@export var furniture: Array[Rect2] = []
@export_range(0.5, 1.0) var screen_fraction := ROOM_SCALE

@onready var layout: Node2D = $Layout
@onready var background: Sprite2D = $Layout/Background
@onready var guest = $Layout/Actors/Guest
@onready var host: Sprite2D = $Layout/Actors/Host
@onready var request_marker: Sprite2D = $Layout/Actors/Host/RequestMarker
var facing := Vector2i.LEFT

func _ready() -> void:
	guest.scale *= guest.art.display_scale
	background.scale = Vector2.ONE * ROOM_SCALE
	$Layout/Vignette.scale = background.scale * background.texture.get_size() / $Layout/Vignette.texture.get_size()
	host.set_process(false)
	set_physics_process(false)

func fit(screen: Rect2) -> void:
	var room_size := background.texture.get_size() * background.scale
	var factor := minf(screen.size.x / room_size.x, screen.size.y / room_size.y) * screen_fraction
	layout.scale = Vector2.ONE * factor
	layout.position = (screen.get_center() - room_size * factor * 0.5).round()
	_place_door_hint()

func face_host() -> void:
	if not visible:
		guest.position = VISITOR_START
		show()
	var toward: Vector2 = guest.position.direction_to(host.position)
	_face(toward)
	stop_walking()

func explore() -> void:
	set_physics_process(true)
	_refresh_door_hint()

func stop_walking() -> void:
	set_physics_process(false)
	guest.update_state(facing, false, 3.0)
	$DoorHint.hide()

func _can_stand(foot: Vector2) -> bool:
	for obstacle in furniture:
		if obstacle.has_point(foot):
			return false
	var host_feet := Rect2(host.position - Vector2(10, 5), Vector2(20, 10))
	return (walkable_floor.has_point(foot) or doorway.has_point(foot)) and not (host.visible and host_feet.has_point(foot))

func _face(direction: Vector2) -> void:
	if absf(direction.x) > absf(direction.y):
		facing = Vector2i.RIGHT if direction.x > 0 else Vector2i.LEFT
	elif direction.y != 0:
		facing = Vector2i.DOWN if direction.y > 0 else Vector2i.UP

func _physics_process(delta: float) -> void:
	var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var motion := direction * WALK_SPEED * delta
	var before: Vector2 = guest.position
	_face(direction)
	if _can_stand(guest.position + Vector2(motion.x, 0)):
		guest.position.x += motion.x
	if _can_stand(guest.position + Vector2(0, motion.y)):
		guest.position.y += motion.y
	guest.update_state(facing, not before.is_equal_approx(guest.position), 3.0)
	# 문턱에 서도 자동으로 나가지 않고 Space나 클릭으로만 나간다.
	if guest.position != before:
		_refresh_door_hint()

func _near_host() -> bool:
	return guest.position.distance_to(host.position) <= 32.0

func _refresh_door_hint() -> void:
	$DoorHint.visible = doorway.has_point(guest.position)

func _place_door_hint() -> void:
	var hint: Label = $DoorHint
	hint.reset_size()
	var anchor := layout.position + (Vector2(doorway.end.x, doorway.position.y) + Vector2(7, 6)) * layout.scale
	var right: float = layout.position.x + background.texture.get_width() * background.scale.x * layout.scale.x
	hint.position = Vector2(minf(anchor.x, right - hint.size.x - 4), anchor.y).round()

func interact(event: InputEvent) -> void:
	if not is_physics_processing():
		return
	var click := event as InputEventMouseButton
	var point := Vector2.ZERO
	if click:
		if not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
			return
		point = layout.get_global_transform_with_canvas().affine_inverse() * click.position
	elif not event.is_action_pressed("use_tool"):
		return
	if doorway.has_point(guest.position) and (not click or doorway.has_point(point) or $DoorHint.get_global_rect().has_point(click.position)):
		_request_exit()
	elif host.visible and _near_host():
		var target := layout.to_global(point)
		var on_marker := request_marker.is_visible_in_tree() and request_marker.get_rect().has_point(request_marker.to_local(target))
		if not click or on_marker or _points_at_host(target):
			talk_requested.emit()

func _points_at_host(target: Vector2) -> bool:
	return host.get_rect().has_point(host.to_local(target))

func _request_exit() -> void:
	stop_walking()
	exit_requested.emit()
