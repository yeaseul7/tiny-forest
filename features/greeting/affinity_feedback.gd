extends CanvasLayer

const HEART := preload("res://assets/ui/affinity_heart.png")
const DROP := preload("res://assets/ui/affinity_drop.png")

func react(anchor: CanvasItem, offset: Vector2, change: int) -> Sprite2D:
	if change == 0:
		return null
	var icon := Sprite2D.new()
	icon.texture = HEART if change > 0 else DROP
	icon.position = (anchor.get_global_transform_with_canvas() * offset + Vector2.UP * 5).round()
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(icon)
	var motion := icon.create_tween()
	motion.tween_method(func(progress: float):
		var point := anchor.get_global_transform_with_canvas() * offset
		icon.position = (point + Vector2.UP * (5 + 10 * progress)).round()
		icon.modulate.a = 1.0 - smoothstep(0.5, 1.0, progress)
	, 0.0, 1.0, 0.8)
	motion.tween_callback(icon.queue_free)
	return icon
