extends Control

const WOOD := Color("#805334")
const STROKE := 2.0

var result: Control
var materials: Array[Control] = []

func setup(product: Control, rows: Array[Control]) -> void:
	result = product
	materials = rows
	for endpoint in [result] + materials:
		if not endpoint.item_rect_changed.is_connected(queue_redraw):
			endpoint.item_rect_changed.connect(queue_redraw)
	queue_redraw()

func _draw() -> void:
	if not is_instance_valid(result) or materials.is_empty():
		return
	var local := get_global_transform().affine_inverse()
	var product := local * result.get_global_rect()
	var end := Vector2(product.position.x, product.get_center().y).round()
	var join := end - Vector2(22, 0)
	for row in materials:
		var rect := local * row.get_global_rect()
		var start := Vector2(rect.end.x + 3, rect.get_center().y).round()
		var points := PackedVector2Array([join])
		var step := join
		while step.y != start.y:
			step.x = move_toward(step.x, start.x, 3)
			points.append(step)
			step.y = move_toward(step.y, start.y, 2)
			points.append(step)
		points.append(start)
		draw_polyline(points, WOOD, STROKE)
	draw_line(join, end, WOOD, STROKE)
