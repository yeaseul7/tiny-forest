extends AnimatedSprite2D

@export_range(0.25, 8.0) var art_density: float = 1.0
@export var source_foot := Vector2(16, 24)

@onready var _player = get_parent()
@onready var _work = _player.get_node("Tilling")
@onready var _visual: AnimatedSprite2D = _player.get_node("Visual")
@onready var _dig: AudioStreamPlayer = $DigSound

func _ready() -> void:
	_visual.frame_changed.connect(_on_hoe_frame_changed)
	animation_finished.connect(clear)
	clear()

func _on_hoe_frame_changed() -> void:
	if _visual.frame != 3 or not _work.is_working() or _work.active_action not in ["till", "expand", "common_rake"]:
		return
	var animation_name := String(_visual.animation)
	var hands := animation_name.begins_with("hands_")
	if not (hands or animation_name.begins_with("hoe_") or animation_name.begins_with("push_")):
		return
	_dig.volume_db = -14.0 if hands else -10.0
	_dig.play()
	# 개간과 수동 경운기는 소리만 공유하고 기존 먼지 표시 범위는 유지한다.
	if _work.active_action != "till" or animation_name.begins_with("push_"):
		return
	var direction_index: int = [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP].find(_player.facing)
	var contact: Vector2 = _visual.art.hoe_contacts[maxi(0, direction_index)]
	if hands:
		contact = Vector2(_player.facing) * 6.0
	var pixel_scale: float = _player.grid.tile_size / 32.0
	position = _visual.position + contact * _visual.display_scale
	scale = Vector2.ONE * pixel_scale / art_density
	offset = sprite_frames.get_frame_texture(&"puff", 0).get_size() / 2.0 - source_foot
	stop()
	frame = 0
	show()
	play(&"puff")

func sync_working() -> void:
	if _work.state == _work.State.CANCELLED and _dig.playing:
		_dig.stop()
	if not _work.is_working():
		clear()

func clear() -> void:
	stop()
	frame = 0
	hide()
