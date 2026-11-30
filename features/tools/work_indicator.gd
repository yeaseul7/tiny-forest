extends Node2D

var _perimeter := make_perimeter()

func make_perimeter() -> PackedVector2Array:
	var points := PackedVector2Array()
	for x in range(0, 15):
		points.append(Vector2(x, -16))
	for y in range(-15, 15):
		points.append(Vector2(14, y))
	for x in range(13, -17, -1):
		points.append(Vector2(x, 14))
	for y in range(13, -17, -1):
		points.append(Vector2(-16, y))
	for x in range(-15, 0):
		points.append(Vector2(x, -16))
	return points

func progress_outline(progress: float) -> PackedVector2Array:
	return _perimeter.slice(0, roundi(clampf(progress, 0.0, 1.0) * _perimeter.size()))

func _draw() -> void:
	var work = get_parent().get_node("Tilling")
	if not work.is_working():
		return
	draw_rect(Rect2(-16, -16, 32, 32), Color("986e4e"), false, 1.0)
	for point in progress_outline(work.progress):
		draw_rect(Rect2(point, Vector2(2, 2)), Color("f0d797"))
