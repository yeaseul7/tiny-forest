extends AnimatedSprite2D

@onready var _player = get_parent()
@onready var _work = _player.get_node("Tilling")
@onready var _visual: AnimatedSprite2D = _player.get_node("Visual")

func _ready() -> void:
	_visual.frame_changed.connect(_on_hoe_frame_changed)
	animation_finished.connect(clear)
	clear()

func _on_hoe_frame_changed() -> void:
	var animation_name := String(_visual.animation)
	if not _work.is_working() or not (animation_name.begins_with("hoe_") or animation_name.begins_with("hands_")) or _visual.frame != 3:
		return
	var contact := Vector2(11, 5)
	match _player.facing:
		Vector2i.LEFT: contact = Vector2(-12, 5)
		Vector2i.RIGHT: contact = Vector2(14, 0)
		Vector2i.UP: contact = Vector2(11, -8)
	if animation_name.begins_with("hands_"):
		contact = Vector2(_player.facing) * 6.0
	var pixel_scale: float = _player.grid.tile_size / 32.0
	position = contact * pixel_scale
	scale = Vector2.ONE * pixel_scale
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
