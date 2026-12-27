extends "res://features/greeting/walk_in_room.gd"

signal board_requested
signal inventory_requested

# 원화의 계산대와 매대, 벤치가 차지하는 바닥 영역.
const COUNTER := Rect2(83, 98, 91, 44)
const PRODUCE_STAND := Rect2(177, 99, 95, 31)
const BENCH := Rect2(234, 119, 44, 77)
const SERVICE_AREA := Rect2(103, 141, 58, 20)
# 오른쪽 벽 게시판을 읽을 수 있는 채소 매대 앞 통로.
const BOARD_AREA := Rect2(185, 130, 49, 34)
const AMBIENT_LINES := [
	"진열대도 한 번 닦아야겠네요.",
	"이 씨앗 봉투는 앞에 둬야겠어요.",
	"단골손님 발소리는 금방 알아요!",
	"어라, 연필이 또 귀에 꽂혀 있었네요!",
	"씨앗 봉투가 바스락대는 소리, 참 좋죠?",
	"장부 한 장이 벌써 다 찼네요!",
]
const AMBIENT_SEASONS := {
	"spring": "봄엔 씨앗 고르는 손님이 오래 머무세요.",
	"summer": "여름엔 오이 얘기가 꼭 나와요!",
	"autumn": "가을엔 빈 바구니가 귀해요!",
	"winter": "겨울엔 봄 씨앗 문의가 벌써 와요!",
}

var _board_open := false

func enter() -> void:
	host.stand()
	super()

func _physics_process(delta: float) -> void:
	super(delta)
	host.advance_idle(delta)

func face_host() -> void:
	host.start_front_talking()
	super()

func _can_stand(foot: Vector2) -> bool:
	return super(foot) and not (COUNTER.has_point(foot) or PRODUCE_STAND.has_point(foot) or BENCH.has_point(foot))

func _near_host() -> bool:
	return SERVICE_AREA.has_point(guest.position)

func _near_board() -> bool:
	return $Layout/BoardSign.visible and BOARD_AREA.has_point(guest.position)

func _refresh_door_hint() -> void:
	super()
	_refresh_board_hint()

func set_board_open(open: bool) -> void:
	_board_open = open
	_refresh_board_hint()

func _refresh_board_hint() -> void:
	var hint: Label = $BoardHint
	hint.visible = not _board_open and is_physics_processing() and _near_board()
	if hint.visible:
		var board: Rect2 = $Layout/BoardSign.get_global_rect()
		var arrow: Label = $BoardHint/Arrow
		arrow.position = Vector2(0, hint.size.y - 1)
		hint.global_position = Vector2(board.get_center().x - hint.size.x / 2,
			board.position.y - hint.size.y - arrow.size.y).round()

func _fit_room() -> void:
	super()
	_refresh_door_hint()

func stop_walking() -> void:
	super()
	$BoardHint.hide()

func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and is_physics_processing() and event.is_action_pressed("inventory_toggle"):
		get_viewport().set_input_as_handled()
		inventory_requested.emit()
		return
	if is_visible_in_tree() and is_physics_processing() and $Layout/BoardSign.visible:
		var shortcut: bool = event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_B
		if shortcut or (_near_board() and event.is_action_pressed("use_tool")):
			get_viewport().set_input_as_handled()
			board_requested.emit()
			return
		if event is InputEventMouse and $Layout/BoardSign.get_global_rect().has_point(event.position):
			return
	if not $RequestCorner/ActiveRequest.covers_pointer(event):
		super(event)
