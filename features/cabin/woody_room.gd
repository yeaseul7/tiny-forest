extends "res://features/greeting/walk_in_room.gd"

@onready var work_spot := host.position

func _ready() -> void:
	super()
	# 실내에서는 방의 이동·대화 상태와 같은 박자로 몸을 갱신한다.
	host.set_process(false)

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
