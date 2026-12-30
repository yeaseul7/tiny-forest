extends Node

const ARROW := "res://assets/ui/cursor_arrow.png"
const HAND := "res://assets/ui/cursor_hand.png"
const ARROW_TIP := Vector2(1, 0)
const FINGERTIP := Vector2(11, 0)

func _ready() -> void:
	get_tree().node_added.connect(_set_button_cursor)
	if DisplayServer.get_name() == "headless":
		return
	# 첫 임포트 때는 자동 로드 스크립트가 텍스처보다 먼저 검사된다.
	Input.set_custom_mouse_cursor(load(ARROW), Input.CURSOR_ARROW, ARROW_TIP)
	Input.set_custom_mouse_cursor(load(HAND), Input.CURSOR_POINTING_HAND, FINGERTIP)

func _exit_tree() -> void:
	# 렌더러가 종료되기 전에 디스플레이 서버의 커서 텍스처 참조를 해제한다.
	if DisplayServer.get_name() != "headless":
		Input.set_custom_mouse_cursor(null, Input.CURSOR_POINTING_HAND)
		Input.set_custom_mouse_cursor(null, Input.CURSOR_ARROW)

func _set_button_cursor(node: Node) -> void:
	# 동적으로 추가되는 버튼도 같은 손 모양을 쓰되 별도 지정된 커서는 유지한다.
	if node is BaseButton and node.mouse_default_cursor_shape == Control.CURSOR_ARROW:
		node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
