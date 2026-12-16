extends "res://features/greeting/headman_room.gd"

@export var entry_position := Vector2.ZERO

func _ready() -> void:
	super()
	resized.connect(_fit_room)

func enter() -> void:
	guest.position = entry_position
	facing = Vector2i.UP
	show()
	_fit_room()
	stop_walking()

func _fit_room() -> void:
	if visible:
		fit(Rect2(Vector2.ZERO, size))

func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and is_physics_processing() and not event.is_echo():
		interact(event)
		get_viewport().set_input_as_handled()
