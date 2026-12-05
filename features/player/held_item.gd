extends AnimatedSprite2D

var _work_frame: int:
	get: return frame
var _working: bool:
	get: return String(animation).begins_with("work_")
var _direction: int:
	get: return ["down", "left", "right", "up"].find(String(animation).get_slice("_", 1))

var _item: Resource

func sync_visual(item: Resource, direction: Vector2i, moving: bool, working: bool, body: AnimatedSprite2D) -> void:
	_item = item
	visible = item != null
	if not visible:
		stop()
		return
	sprite_frames = item.sprite_frames
	if sprite_frames == null:
		hide()
		return
	var facing := "down"
	match direction:
		Vector2i.LEFT: facing = "left"
		Vector2i.RIGHT: facing = "right"
		Vector2i.UP: facing = "up"
	var state := "work" if working else "walk" if moving else "idle"
	animation = StringName(state + "_" + facing)
	# 본체만 재생 시간을 관리하고 도구는 같은 프레임을 표시한다.
	pause()
	set_frame_and_progress(body.frame, body.frame_progress)
	var pixel_scale: float = get_parent().grid.tile_size / 32.0
	var density: float = item.held_density if not working and item.held_density > 0 else item.art_density
	scale = Vector2.ONE * pixel_scale / density
	position = body.position
	var texture := sprite_frames.get_frame_texture(animation, frame)
	offset = texture.get_size() / 2.0 - (item.work_foot if working else item.held_foot)
	var actor := get_parent()
	var behind := direction == Vector2i.UP
	if (get_index() < body.get_index()) != behind:
		actor.move_child(self, body.get_index())
	if working:
		visible = item.work_texture != null
