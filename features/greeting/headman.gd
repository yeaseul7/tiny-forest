extends Node2D

# 승인된 원화의 두 장화를 번갈아 내딛고, 멈추면 한 장의 정지 원화로 돌아간다.
func walk(step: float) -> void:
	$Art/Body.animation = &"stride"
	$Art/Boots.show()
	var swing := sin(step)
	$Art/Boots/Near.position = Vector2(roundf(5 * swing), -roundf(3 * maxf(swing, 0)))
	$Art/Boots/Far.position = Vector2(-roundf(5 * swing), -roundf(3 * maxf(-swing, 0)))
	$Art/Body.position.y = -roundf(2 * absf(swing))

func stand() -> void:
	$Art/Boots.hide()
	$Art/Body.animation = &"idle"
	$Art/Body.position = Vector2.ZERO
