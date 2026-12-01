extends Node2D

# 정수 픽셀 8점의 밝기만 바꿔 회전시킨다. 작업 진행률과는 독립적인 표시다.
const DOTS := [Vector2(0, -4), Vector2(3, -3), Vector2(4, 0), Vector2(3, 3),
	Vector2(0, 4), Vector2(-3, 3), Vector2(-4, 0), Vector2(-3, -3)]
const STEP_SECONDS := 0.10
var _elapsed := 0.0
var spin_frame: int = 0

func _ready() -> void:
	position = Vector2(0, -46)
	z_index = 5
	sync_working()

func sync_working() -> void:
	var working: bool = get_parent().get_node("Tilling").is_working()
	if not working:
		_elapsed = 0.0
		spin_frame = 0
	visible = working
	set_process(working)
	queue_redraw()

func _process(delta: float) -> void:
	_elapsed += maxf(delta, 0.0)
	spin_frame = floori(_elapsed / STEP_SECONDS) % DOTS.size()
	queue_redraw()

func _draw() -> void:
	if not visible:
		return
	for index in range(DOTS.size()):
		var age := posmod(spin_frame - index, DOTS.size())
		var color := Color("f0d797") if age == 0 else Color("dcba72") if age <= 2 else Color("79563d")
		draw_rect(Rect2(DOTS[index], Vector2(2, 2)), Color("3d4941"))
		draw_rect(Rect2(DOTS[index], Vector2.ONE), color)
