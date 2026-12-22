extends "res://features/greeting/walk_in_room.gd"

signal build_requested
const DESK := Rect2(169, 117, 110, 40)
var blueprint := Button.new()

@onready var work_spot := host.position

func _ready() -> void:
	super()
	# 실내에서는 방의 이동·대화 상태와 같은 박자로 몸을 갱신한다.
	host.set_process(false)
	blueprint.theme_type_variation = &"QuantityButton"
	blueprint.text = tr("집 짓기")
	blueprint.position = DESK.position + Vector2(18, 7)
	blueprint.custom_minimum_size = Vector2(66, 23)
	blueprint.hide()
	blueprint.focus_mode = Control.FOCUS_NONE
	layout.add_child(blueprint)

func interact(event: InputEvent) -> void:
	if blueprint.visible and is_physics_processing():
		var click := event as InputEventMouseButton
		if (click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and DESK.has_point(layout.get_global_transform_with_canvas().affine_inverse() * click.position)) or (event.is_action_pressed("use_tool") and DESK.grow(18).has_point(guest.position)):
			build_requested.emit()
			return
	super(event)

func enter() -> void:
	host.stand()
	super()

func _physics_process(delta: float) -> void:
	super(delta)
	if not host.visible:
		return
	if host.position != work_spot:
		if guest.position.distance_to(work_spot) <= 32.0:
			host.face_farmer(guest)
			return
		host.position = host.position.move_toward(work_spot, WALK_SPEED * delta)
		if host.position != work_spot:
			host.walk((host.position.x - work_spot.x) * TAU / 18.0, Vector2i.LEFT)
			return
		host.stand()
	host.advance_idle(delta)

func face_host() -> void:
	super()
	host.start_talking(guest)

func set_woody_present(present: bool) -> void:
	if present and not host.visible:
		host.stand()
		host.position = work_spot
		# 비가 오기 시작할 때 손님이 작업 자리에 서 있으면 우디는 한 걸음 옆에 선다.
		if is_visible_in_tree() and guest.position.distance_to(work_spot) < 18.0:
			host.position.x += 32.0
	host.visible = present
