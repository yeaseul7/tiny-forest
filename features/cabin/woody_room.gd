extends "res://features/greeting/walk_in_room.gd"

signal build_requested
signal shop_requested
const COUNTER := Rect2(25, 47, 73, 34)
const DESK := Rect2(169, 117, 110, 40)

@onready var blueprint: Sprite2D = $Layout/Blueprint
@onready var work_spot := host.position

func _ready() -> void:
	super()
	# 배경 원본의 탁자 좌표와 도면 폭을 실내 좌표로 한 번에 변환한다.
	blueprint.position = Vector2(239, 153) * background.scale
	blueprint.scale = background.scale * (48.0 / blueprint.texture.get_width())
	# 실내에서는 방의 이동·대화 상태와 같은 박자로 몸을 갱신한다.
	host.set_process(false)
	$ShopSign.pressed.connect(shop_requested.emit)

func _fit_room() -> void:
	super()
	if visible:
		var sign := $ShopSign as Button
		sign.reset_size()
		sign.position = (layout.position + Vector2(COUNTER.get_center().x, 14) * layout.scale - Vector2(sign.size.x / 2, 0)).round()

func explore() -> void:
	super()
	$ShopSign.show()

func stop_walking() -> void:
	super()
	$ShopSign.hide()

func _on_desk(point: Vector2) -> bool:
	# 도면의 윗부분은 탁자 충돌 영역보다 조금 위에 놓인다.
	return DESK.has_point(layout.get_global_transform_with_canvas().affine_inverse() * point) \
		or blueprint.get_rect().has_point(blueprint.get_global_transform_with_canvas().affine_inverse() * point)

func _input(event: InputEvent) -> void:
	# 실내의 일반 입력 소비보다 명패 버튼의 호버·누름 처리를 우선한다.
	if event is InputEventMouse and $ShopSign.is_visible_in_tree() and $ShopSign.get_global_rect().has_point(event.position):
		return
	super(event)

func interact(event: InputEvent) -> void:
	if not is_physics_processing():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var point: Vector2 = layout.get_global_transform_with_canvas().affine_inverse() * event.position
		if COUNTER.has_point(point) and not (host.visible and _points_at_host(layout.to_global(point))):
			shop_requested.emit()
			return
		if blueprint.visible and _on_desk(event.position):
			build_requested.emit()
			return
	elif event.is_action_pressed("use_tool"):
		if COUNTER.grow(18).has_point(guest.position) and not (host.visible and _near_host()):
			shop_requested.emit()
			return
		if blueprint.visible and DESK.grow(18).has_point(guest.position):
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
