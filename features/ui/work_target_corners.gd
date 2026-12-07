extends Node2D

const THEME := preload("res://assets/ui/farm_theme.tres")

func show_target(area: Rect2i, grid: RefCounted) -> void:
	visible = area.has_area() and grid.contains(area.position)
	if visible:
		var bounds := Rect2(Vector2(area.position) * grid.tile_size, Vector2(area.size) * grid.tile_size)
		position = bounds.get_center()
		scale = bounds.size / 32.0
		queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(-16, -16, 32, 32), THEME.get_color(&"preview", &"WorkTarget"))
