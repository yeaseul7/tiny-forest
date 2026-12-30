extends "res://features/greeting/walk_in_room.gd"

signal build_requested
signal shop_requested
const COUNTER := Rect2(30, 56, 64, 45)
const DESK := Rect2(178, 114, 87, 46)

var blueprint: Sprite2D
@onready var work_spot := host.position

func _ready() -> void:
	super()
	blueprint = furnishings.get_node("Bench/Plan")
	# 실내에서는 방의 이동·대화 상태와 같은 박자로 몸을 갱신한다.
	host.set_process(false)
	$ShopSign.pressed.connect(shop_requested.emit)
	$ShopSign/Hint.minimum_size_changed.connect(_fit_sign)

func _fit_room() -> void:
	super()
	_fit_sign()

func _fit_sign() -> void:
	if visible:
		var sign := $ShopSign as Button
		sign.custom_minimum_size = $ShopSign/Hint.get_combined_minimum_size() + Vector2(14, 8)
		sign.reset_size()
		sign.position = (layout.position + Vector2(COUNTER.get_center().x, 14) * layout.scale - Vector2(sign.size.x / 2, 0)).round()

func _near_counter() -> bool:
	return COUNTER.grow(18).has_point(guest.position)

func explore() -> void:
	super()
	$ShopSign.visible = _near_counter()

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
	# 우디와 작업대가 모두 닿는 자리에서도 E는 거래, Space는 대화로 구분한다.
	if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_E or event.physical_keycode == KEY_E) and _near_counter():
		shop_requested.emit()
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
		if _near_counter() and not (host.visible and _near_host()):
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
	$ShopSign.visible = is_physics_processing() and _near_counter()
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
