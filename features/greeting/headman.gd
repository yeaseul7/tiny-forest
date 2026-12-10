extends Node2D

var threshold_travel := 6.0

func walk(step: float, direction := Vector2.DOWN) -> void:
	$Art/Body.walk(step, direction)

func stand() -> void:
	$Art/Body.stand()

# 문을 넘는 동안 시각 원점만 옮기고 발의 월드 충돌 위치는 문턱에 유지한다.
func cross_threshold(outside: float, direction: Vector2) -> void:
	$Art.visible = outside > 0.12
	$Shadow.visible = outside >= 0.7
	$Art.position.y = -roundf(threshold_travel * (1.0 - outside))
	if outside < 1.0 and $Art.visible:
		walk(TAU * outside, direction)
