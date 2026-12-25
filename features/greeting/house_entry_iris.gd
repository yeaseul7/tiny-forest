extends CanvasLayer

signal finished

@onready var mask: ColorRect = $Mask

func _ready() -> void:
	set_process_input(false)
	get_viewport().size_changed.connect(_fit_mask)

func play(change_location: Callable, on_arrival := Callable(), play_door := false) -> void:
	if mask.visible:
		return
	if play_door:
		$DoorSound.play()
	_fit_mask()
	_set_aperture(1.0)
	mask.show()
	set_process_input(true)
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(_set_aperture, 1.0, 0.0, 0.70)
	tween.tween_callback(change_location)
	tween.tween_interval(0.08)
	tween.tween_method(_set_aperture, 0.0, 1.0, 0.85)
	tween.tween_callback(_finish.bind(on_arrival))

func _fit_mask() -> void:
	var viewport := get_viewport()
	var window_rect := Rect2(Vector2.ZERO, get_window().size)
	var screen := viewport.get_visible_rect().intersection(viewport.get_final_transform().affine_inverse() * window_rect)
	mask.position = screen.position
	mask.size = screen.size
	mask.material.set_shader_parameter("rect_size", screen.size)

func _set_aperture(value: float) -> void:
	mask.material.set_shader_parameter("aperture", value)

func _input(_event: InputEvent) -> void:
	get_viewport().set_input_as_handled()

func _finish(on_arrival: Callable) -> void:
	mask.hide()
	set_process_input(false)
	if on_arrival.is_valid():
		on_arrival.call()
	finished.emit()
