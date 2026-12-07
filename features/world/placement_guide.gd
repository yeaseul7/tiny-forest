extends Node2D

const ALLOWED := Color("#86ce65")
const BLOCKED := Color("#e76550")

var bounds := Rect2()
var allowed := false
var _tile_size := 0.0

# 월드 좌표의 발자국은 개별 스프라이트의 원점과 배율에 영향받지 않는다.
func present(tiles: Rect2i, tile_size: float, valid: bool) -> void:
	top_level = true
	global_transform = Transform2D(0, Vector2(tiles.position) * tile_size)
	bounds = Rect2(Vector2.ZERO, Vector2(tiles.size) * tile_size)
	_tile_size = tile_size
	allowed = valid
	show()
	queue_redraw()

func _draw() -> void:
	if not bounds.has_area():
		return
	var color := ALLOWED if allowed else BLOCKED
	draw_rect(bounds, Color(color, 0.25))
	draw_rect(bounds.grow(-1), color, false, 2)
	var tile := roundi(_tile_size)
	for x in range(tile, roundi(bounds.size.x), tile):
		draw_line(Vector2(x, 1), Vector2(x, bounds.size.y - 1), Color(color, 0.72))
	for y in range(tile, roundi(bounds.size.y), tile):
		draw_line(Vector2(1, y), Vector2(bounds.size.x - 1, y), Color(color, 0.72))
