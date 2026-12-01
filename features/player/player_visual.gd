extends AnimatedSprite2D

@export var art: Resource = preload("res://config/art/default_character_art.tres")
var _display_scale: float = 1.0

func _ready() -> void:
	sprite_frames = art.frames
	frame_changed.connect(_apply_layout)
	animation_changed.connect(_apply_layout)
	_apply_layout()

func configure_display(tile_size: int) -> void:
	_display_scale = tile_size / 32.0
	scale = Vector2.ONE * _display_scale / art.density
	var shadow: Sprite2D = get_parent().get_node("Shadow")
	shadow.texture = art.shadow
	shadow.scale = Vector2.ONE * _display_scale / art.shadow_density
	shadow.offset = art.shadow.get_size() / 2.0 - art.shadow_foot
	_apply_layout()

func _apply_layout() -> void:
	if sprite_frames == null or not sprite_frames.has_animation(animation):
		return
	# animation_changed 시점에는 새 애니메이션에 이전 작업의 프레임 번호가 남아 있을 수 있다.
	# frame_changed가 유효한 프레임으로 바뀐 뒤 기준점을 다시 맞춘다.
	if frame >= sprite_frames.get_frame_count(animation):
		return
	var texture := sprite_frames.get_frame_texture(animation, frame)
	if texture == null:
		return
	var working := not (String(animation).begins_with("idle_") or String(animation).begins_with("walk_"))
	offset = texture.get_size() / 2.0 - (art.work_foot if working else art.idle_foot)


func update_state(direction: Vector2i, moving: bool, tiles_per_second: float, working: bool = false, work_prefix: StringName = &"hoe") -> void:
	var facing := "down"
	match direction:
		Vector2i.UP: facing = "up"
		Vector2i.LEFT: facing = "left"
		Vector2i.RIGHT: facing = "right"
	var prefix := (String(work_prefix) + "_") if working else ("walk_" if moving else "idle_")
	var next_animation := StringName(prefix + facing)
	speed_scale = tiles_per_second / 5.0 if moving and not working else 1.0
	if not moving and not working:
		pause()
		animation = next_animation
		frame = sprite_frames.get_frame_count(next_animation) - 1
		return
	if animation != next_animation or not is_playing():
		play(next_animation)
