extends Node2D

const ALLOWED := Color("#86ce65")
const BLOCKED := Color("#e76550")

var bounds := Rect2()
var allowed := false

# 동일한 월드 좌표를 사용하므로 스프라이트의 회전·픽셀 배율에 영향받지 않는다.
func present(tiles: Rect2i, tile_size: float, valid: bool) -> void:
	top_level = true
	global_transform = Transform2D(0, Vector2(tiles.position) * tile_size)
	bounds = Rect2(Vector2.ZERO, Vector2(tiles.size) * tile_size)
	allowed = valid
	show()
	queue_redraw()

func _draw() -> void:
	var color := ALLOWED if allowed else BLOCKED
	draw_rect(bounds, Color(color, 0.42))
	draw_rect(bounds.grow(-1), color, false, 2)
