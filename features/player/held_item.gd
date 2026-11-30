extends Node2D

var _item: Resource
var _direction: int = 0
var _work_frame: int = 0
var _working: bool = false

func sync_visual(item: Resource, direction: Vector2i, moving: bool, working: bool, body: AnimatedSprite2D) -> void:
	_item = item
	visible = item != null
	if not visible:
		return
	_direction = [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP].find(direction)
	_direction = maxi(0, _direction)
	_working = working
	_work_frame = body.frame
	var pixel_scale: float = get_parent().grid.tile_size / 32.0
	scale = Vector2.ONE * pixel_scale
	z_index = 0 if direction == Vector2i.UP else 2
	if working:
		visible = item.work_texture != null
		position = Vector2.ZERO
	else:
		var hand: Vector2 = [Vector2(7, -5), Vector2(-7, -5), Vector2(7, -5), Vector2(7, -10)][_direction]
		var bob := -1 if moving and body.frame % 2 == 1 else (1 if not moving and body.frame == 2 else 0)
		position = (hand + Vector2(0, bob)) * pixel_scale
	queue_redraw()

func _draw() -> void:
	if _item == null:
		return
	if _working and _item.work_texture != null:
		draw_texture_rect_region(_item.work_texture, Rect2(-24, -36, 48, 48), Rect2(_work_frame * 48, _direction * 48, 48, 48))
	elif not _working and _item.held_texture != null:
		draw_texture_rect_region(_item.held_texture, Rect2(-8, -8, 16, 16), Rect2(_direction * 16, 0, 16, 16))
