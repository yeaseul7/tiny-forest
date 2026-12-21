extends AnimatedSprite2D

@export_range(0.25, 8.0) var art_density: float = 1.0
@export var source_foot := Vector2(16, 24)

@onready var _player = get_parent()
@onready var _work = _player.get_node("Tilling")
@onready var _visual: AnimatedSprite2D = _player.get_node("Visual")

func _ready() -> void:
	_visual.frame_changed.connect(_on_hoe_frame_changed)
	animation_finished.connect(clear)
	clear()

func _on_hoe_frame_changed() -> void:
	var animation_name := String(_visual.animation)
	if not _work.is_working() or _work.active_action != "till" or not (animation_name.begins_with("hoe_") or animation_name.begins_with("hands_")) or _visual.frame != 3:
		return
	var direction_index: int = [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP].find(_player.facing)
	var contact: Vector2 = _visual.art.hoe_contacts[maxi(0, direction_index)]
	if animation_name.begins_with("hands_"):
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
	if not _work.is_working():
		clear()

func clear() -> void:
	stop()
	frame = 0
	hide()
