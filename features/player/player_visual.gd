extends AnimatedSprite2D

@export var art: Resource = preload("res://config/art/default_character_art.tres")
const FACING_ROW := {Vector2i.DOWN: 0, Vector2i.LEFT: 1, Vector2i.RIGHT: 2, Vector2i.UP: 3}
## 본체의 논리 픽셀을 도구와 작업 접점의 좌표로 변환한다.
var display_scale: float:
	get: return scale.x * art.density
var _front_alignment := ShaderMaterial.new()

func _ready() -> void:
	_front_alignment.shader = preload("res://features/player/front_alignment.gdshader")
	sprite_frames = art.frames
	frame_changed.connect(_apply_layout)
	animation_changed.connect(_apply_layout)
	_apply_layout()

func configure_display(tile_size: int) -> void:
	preload("res://features/farm/ground_shadow.gd").cast_sun(self, true)
	scale = Vector2.ONE * (tile_size / 32.0 * art.display_scale / art.density)
	var shadow: Sprite2D = get_parent().get_node("Shadow")
	shadow.texture = art.shadow
	shadow.scale = Vector2.ONE * display_scale / art.shadow_density
	shadow.offset = art.shadow.get_size() / 2.0 - art.shadow_foot
	_apply_layout()

func _apply_layout() -> void:
	material = _front_alignment
	if sprite_frames == null or not sprite_frames.has_animation(animation):
		return
	# animation_changed 시점에는 새 애니메이션에 이전 작업의 프레임 번호가 남아 있을 수 있다.
	# frame_changed가 유효한 프레임으로 바뀐 뒤 기준점을 다시 맞춘다.
	if frame >= sprite_frames.get_frame_count(animation):
		return
	var texture := sprite_frames.get_frame_texture(animation, frame)
	if texture == null:
		return
	var working := not (String(animation).begins_with("idle_") or String(animation).begins_with("walk_") or String(animation).begins_with("sit_"))
	offset = texture.get_size() / 2.0 - (art.work_foot if working else art.idle_foot)
	var size := texture.get_size()
	var origin := offset - size / 2.0
	# 수확과 밀기처럼 여러 시트를 섞어 쓰는 동작도 실제 원본 프레임의 기준점을 따른다.
	var anchor: Vector2 = texture.get_meta(&"face_anchor", -origin)
	_front_alignment.set_shader_parameter("face_anchor", origin + anchor)
	_front_alignment.set_shader_parameter("frame_bounds", Vector4(origin.x, origin.y, size.x, size.y))


func update_state(direction: Vector2i, moving: bool, tiles_per_second: float, working: bool = false, work_prefix: StringName = &"hoe") -> void:
	var facing := "down"
	match direction:
		Vector2i.UP: facing = "up"
		Vector2i.LEFT: facing = "left"
		Vector2i.RIGHT: facing = "right"
	var prefix := (String(work_prefix) + "_") if working else ("walk_" if moving else "idle_")
	var next_animation := StringName(prefix + facing)
	speed_scale = tiles_per_second / 5.0 if moving and not working else 1.0
	if working and work_prefix in [&"weed_pull", &"harvest", &"hoe_harvest"]:
		animation = next_animation
		pause()
		return
	if not moving and not working:
		pause()
		animation = next_animation
		frame = sprite_frames.get_frame_count(next_animation) - 1
		return
	if moving and not working and animation != next_animation and String(animation).begins_with("walk_") and is_playing():
		# 방향만 틀었을 때 내딛고 있던 발과 도구의 박자를 이어 간다.
		var step := frame
		var progress := frame_progress
		play(next_animation)
		set_frame_and_progress(step, progress)
	elif animation != next_animation or not is_playing():
		play(next_animation)

func weed_contact(direction: Vector2i) -> Vector2:
	return art.weed_contacts[FACING_ROW[direction]] * display_scale

func weed_recoil(direction: Vector2i) -> Vector2:
	return art.weed_recoils[FACING_ROW[direction]] * display_scale

func pose_tree_grip(direction: Vector2i, tree_foot: Vector2) -> float:
	var stance := Vector2(-direction.x * 16, 3)
	if direction == Vector2i.UP:
		stance = Vector2(0, 11)
	elif direction == Vector2i.DOWN:
		# 뒤에서 잡을 때는 줄기 옆으로 어깨가 보이는 쪽에 선다.
		stance = Vector2(-9 if tree_foot.x > 0 else 9, -2)
	position = (tree_foot + stance * display_scale).round()
	var lean := sin((float(frame) + frame_progress) * PI)
	if direction == Vector2i.LEFT:
		lean = -lean
	skew = lean * 0.018
	return lean
