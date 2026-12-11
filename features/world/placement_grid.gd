extends Node2D

var tile_size := 32
var cells := Rect2i()

func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var view := get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	var first := Vector2i((view.position / tile_size).floor())
	var last := Vector2i((view.end / tile_size).ceil())
	var region := Rect2i(first, last - first)
	if region != cells:
		cells = region
		queue_redraw()

func _draw() -> void:
	var tint := Color(0.83, 0.80, 0.64, 0.20)
	var start := cells.position * tile_size
	var end := cells.end * tile_size
	for x in range(start.x, end.x + 1, tile_size):
		draw_line(Vector2(x, start.y), Vector2(x, end.y), tint, 1.0)
	for y in range(start.y, end.y + 1, tile_size):
		draw_line(Vector2(start.x, y), Vector2(end.x, y), tint, 1.0)
