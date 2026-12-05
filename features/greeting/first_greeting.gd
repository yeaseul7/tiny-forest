extends CanvasLayer

signal finished

# 저장에 진행 중인 단계만 기록한다. 이 필드가 없는 기존 농장은 인사를 마친 상태다.
enum Phase { DONE, APPROACH, WELCOME, FARMING, NAME }
const LINES := ["어서 오시게. 나는 이 마을 이장일세.", "이 마을에서 농사를 짓겠다고?", "당신 이름을 알려주겠나?"]

var phase := Phase.DONE
var _headman: Node2D
var _destination: Vector2
var _tile: float

func _ready() -> void:
	set_process(false)
	set_process_input(false)

func begin(player: Node2D, headman: Node2D, from_phase: Phase) -> void:
	phase = from_phase
	_headman = headman
	_tile = player.grid.tile_size
	player.position = player.grid.cell_center(player.grid.boundary.gate_cell()) + Vector2(0.22, 0.19) * _tile
	player.facing = Vector2i.LEFT
	player.greeting_open = true
	player.refresh_visual()
	_destination = player.position + Vector2.LEFT * 1.125 * _tile
	_headman.scale = Vector2.ONE * _tile / 32.0
	_headman.position = _destination
	_headman.show()
	show()
	set_process_input(true)
	if phase == Phase.APPROACH:
		_headman.position += Vector2(-3.5, 0.3) * _tile
		set_process(true)
	else:
		_show_line()

func _process(delta: float) -> void:
	_headman.position = _headman.position.move_toward(_destination, delta * _tile * 1.7)
	if _headman.position == _destination:
		set_process(false)
		phase = Phase.WELCOME
		_show_line()
	else:
		var remaining := _headman.position.distance_to(_destination)
		_headman.walk(remaining / (_tile * 0.62) * TAU)

func _show_line() -> void:
	_headman.stand()
	$Dialogue/Speech.text = LINES[phase - Phase.WELCOME]
	$Dialogue/Hint.text = "클릭 / Space · 닫기" if phase == Phase.NAME else "클릭 / Space · 다음"
	$Dialogue.show()

func _input(event: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	if phase == Phase.APPROACH or event.is_echo():
		return
	var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	if not click and not event.is_action_pressed("ui_accept") and not event.is_action_pressed("use_tool"):
		return
	if phase < Phase.NAME:
		phase += 1
		_show_line()
	else:
		phase = Phase.DONE
		set_process_input(false)
		hide()
		var fade := _headman.create_tween()
		fade.tween_property(_headman, "modulate:a", 0.0, 0.3)
		fade.tween_callback(_headman.hide)
		finished.emit()
