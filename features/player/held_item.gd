extends AnimatedSprite2D

# 물뿌리개 원화에서 물줄기가 땅에 닿는 지점. 아래·왼쪽·오른쪽·위 순서.
const WATER_CONTACTS := [Vector2(59, 93), Vector2(9, 84), Vector2(65, 84), Vector2(59, 75)]

var _work_frame: int:
	get: return frame
var _working: bool:
	get: return String(animation).begins_with("work_")
var _direction: int:
	get: return ["down", "left", "right", "up"].find(String(animation).get_slice("_", 1))

var _item: Resource

func sync_visual(item: Resource, direction: Vector2i, moving: bool, working: bool, body: AnimatedSprite2D) -> void:
	$WaterSplash.hide()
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
	var density: float = item.held_density if not working and item.held_density > 0 else item.art_density
	scale = Vector2.ONE * (body.display_scale / density)
	position = body.position
	var texture := sprite_frames.get_frame_texture(animation, frame)
	offset = texture.get_size() / 2.0 - (item.work_foot if working else item.held_foot)
	# 호미와 물뿌리개는 새 손 접점을 원화에 반영했다. 기존 시트는 표시 위치만 보정한다.
	if item.id not in ["hoe", "watering_can"]:
		offset += _grip_shift(body, working) * density
	var actor := get_parent()
	var behind := direction == Vector2i.UP
	if (get_index() < body.get_index()) != behind:
		actor.move_child(self, body.get_index())
	if working:
		visible = item.work_texture != null
		if item.id == "watering_can" and frame >= 2 and frame <= 4:
			# 빗방울 시트의 뒤 두 칸만 사용해 물줄기 끝에서 작게 튀었다 내려오게 한다.
			var phase := body.frame_progress
			$WaterSplash.position = WATER_CONTACTS[_direction] - item.work_foot + Vector2.UP * sin(phase * PI) * 3.0
			$WaterSplash.frame = 2 if phase < 0.3 else 3
			$WaterSplash.show()

func _grip_shift(body: AnimatedSprite2D, working: bool) -> Vector2:
	var art: Resource = body.get("art")
	if art == null:
		return Vector2.ZERO
	var phase := String(body.animation).get_slice("_", 0)
	var shifts: PackedVector2Array = art.work_grip_shifts.get(StringName(phase), PackedVector2Array()) if working else art.carry_grip_shifts
	var index := _direction * (6 if working else 8) + frame
	if phase == "walk":
		index += 4
	return shifts[index] if index >= 0 and index < shifts.size() else Vector2.ZERO
