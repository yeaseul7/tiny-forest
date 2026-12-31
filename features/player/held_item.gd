extends AnimatedSprite2D

var _work_frame: int:
	get: return frame
var _working: bool:
	get: return String(animation).begins_with("work_")
var _direction: int:
	get: return ["down", "left", "right", "up"].find(String(animation).get_slice("_", 1))

var _item: Resource
const Forest := preload("res://features/progression/forest_forage.gd")
const Autumn := preload("res://features/progression/autumn_forage.gd")
const Orchard := preload("res://features/progression/orchard.gd")
# 도끼 작업 시트의 손잡이 접점(x, y)과 상하 반전 후의 회전각(도).
# 들어 올릴 때는 손잡이 축을 따라 뒤집고 내리칠 때는 날이 줄기 쪽을 향하게 한다.
const AXE_CARRY := [Vector3(34, 42, 30), Vector3(21, 42, -30), Vector3(27, 42, 30), Vector3(14, 43, -30)]
const AXE_POSES := {
	&"work_down": [Vector3(22, 39, 38), Vector3(24, 32, -90), Vector3(24, 23, -170), Vector3(21, 51, 86), Vector3(21, 47, 76)],
	&"work_left": [Vector3(21, 38, -31), Vector3(18, 35, 90), Vector3(16, 22, 118), Vector3(17, 51, 12), Vector3(19, 48, 6)],
	&"work_right": [Vector3(24, 37, 31), Vector3(28, 36, -90), Vector3(32, 22, -118), Vector3(32, 51, -24), Vector3(29, 47, -14)],
	&"work_up": [Vector3(28, 37, -42), Vector3(26, 36, -84), Vector3(25, 24, -122), Vector3(24, 43, 20), Vector3(24, 40, 16)],
}
const PICK_SECONDS := 0.42
var _pick_left := 0.0
var _reach := 1
var _pick_direction := Vector2i.ZERO

func pick_fruit(tool: String, distance: int) -> void:
	if _item == null or _item.id != tool:
		return
	_pick_left = PICK_SECONDS
	_reach = distance
	_pick_direction = get_parent().facing

func _physics_process(delta: float) -> void:
	_pick_left = maxf(0.0, _pick_left - delta)

func _orchard_pose(direction: Vector2i, moving: bool, body: AnimatedSprite2D) -> void:
	if moving or direction != _pick_direction:
		_pick_left = 0.0
	var pick := sin(PI * _pick_left / PICK_SECONDS)
	var basket: bool = _item.id in [Orchard.BASKET, Orchard.FORAGE_BASKET]
	animation = &"pick" if _pick_left > 0 else &"carry"
	pause()
	var unit: float = body.display_scale
	var hand := Vector2(6, -11)
	match direction:
		Vector2i.UP: hand.x = -6
		Vector2i.LEFT: hand.x = -1
		Vector2i.RIGHT: hand.x = 1
	if moving and body.frame % 2 == 0:
		hand += Vector2(-direction.x * 5, -1)
	position = body.position + (hand * unit).round()
	if _item.id == Forest.SPADE:
		var side := -1 if direction == Vector2i.LEFT or direction == Vector2i.UP else 1
		scale = Vector2(side if _pick_left > 0 else 1, 1) * unit * 0.74
		offset = Vector2(6, 8) if _pick_left > 0 else Vector2(0, 6)
		rotation = -side * (0.24 - pick * 0.35)
		position += (Vector2(direction) * pick * unit * 11).round()
	elif _item.id == Autumn.RAKE:
		var side := float(direction.x if direction.x != 0 else (1 if direction.y > 0 else -1))
		offset = Vector2(0, 12)
		scale = Vector2.ONE * unit * 0.78
		rotation = -side * (0.42 + pick * 0.48)
		position += (Vector2(direction) * pick * unit * 9).round()
	elif basket:
		offset = Vector2(0 if _item.id == Orchard.FORAGE_BASKET else 2, 11)
		scale = Vector2.ONE * unit * 0.51
		position.y -= roundf(pick * 5 * unit)
	else:
		var side := float(direction.x if direction.x != 0 else -1 if direction.y < 0 else 1)
		rotation = side * lerpf(0.55 if direction.x else 0.28, (1.05 if _reach == 2 else 0.68) if direction.x else 0.12, pick)
		offset = Vector2(0, -23)
		scale = Vector2(unit * 0.7, unit * lerpf(0.64, 1.15 if _reach == 2 else 0.84, pick))
	var actor := get_parent()
	if (get_index() < body.get_index()) != (direction == Vector2i.UP):
		actor.move_child(self, body.get_index())

func sync_visual(item: Resource, direction: Vector2i, moving: bool, working: bool, body: AnimatedSprite2D) -> void:
	var pouring: bool = working and item != null and item.id == "watering_can" and body.frame in [2, 3, 4]
	if not pouring:
		$WaterSplash.clear()
	if item != _item or working:
		_pick_left = 0.0
	rotation = 0.0
	flip_v = false
	_item = item
	visible = item != null
	if not visible:
		stop()
		return
	sprite_frames = item.sprite_frames
	if sprite_frames == null:
		hide()
		return
	if item.id in [Orchard.BASKET, Orchard.POLE, Orchard.FORAGE_BASKET, Autumn.RAKE, Forest.SPADE]:
		if working and item.id == Autumn.RAKE and get_parent().grid.common_field.borrowed:
			_pick_direction = direction
			_pick_left = PICK_SECONDS * (1.0 - get_parent().get_node("Tilling").progress)
			_orchard_pose(direction, false, body)
		elif working:
			hide()
		else:
			_orchard_pose(direction, moving, body)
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
	# 씨앗과 비료 봉투는 이미 앞손을 기준으로 그려졌다.
	if animation == &"walk_right" and frame == 0 and item.kind == item.Kind.TOOL:
		offset += body.art.right_stride_grip * density / body.art.density
	var actor := get_parent()
	var behind := direction == Vector2i.UP
	if (get_index() < body.get_index()) != behind:
		actor.move_child(self, body.get_index())
	if item.tilling_tool != null and item.tilling_tool.axe_grade > 0:
		_axe_pose(texture.get_size(), working)
	if working:
		visible = item.work_texture != null
		if pouring:
			var cell: Vector2i = actor.get_node("Tilling").work_cell
			var center: Vector2 = actor.grid.cell_center(cell)
			var ground: Vector2 = $WaterSplash.contact(center - actor.position, actor.grid.tile_size, direction)
			if behind:
				var grip: Vector2 = $WaterSplash.GRIPS[frame - 2] - item.work_foot
				rotation = $WaterSplash.TILTS[frame - 2]
				position += (grip - grip.rotated(rotation)) * scale
			# 물뿌리개를 기울여도 낙하지점과 중력 방향은 지면을 기준으로 유지한다.
			$WaterSplash.position = transform.affine_inverse() * ground
			$WaterSplash.rotation = -rotation
			$WaterSplash.pour(cell, (ground - body.position) / scale, item.work_foot,
					_direction, frame - 2, body.frame_progress)

func _axe_pose(size: Vector2, working: bool) -> void:
	# 휴대할 때도 날 방향을 유지한다. 마지막 복귀 프레임은 첫 자세와 같다.
	var pose: Vector3 = AXE_CARRY[_direction]
	if working:
		pose = AXE_POSES[animation][0 if frame == 5 else frame]
	var grip := Vector2(pose.x, pose.y) - size * 0.5
	flip_v = true
	rotation = deg_to_rad(pose.z)
	var mirrored := offset + Vector2(grip.x, -grip.y)
	position += (offset + grip - mirrored.rotated(rotation)) * scale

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
