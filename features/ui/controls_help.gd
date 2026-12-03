extends Control

func open_help() -> void:
	if get_tree().paused:
		return
	$Popup.show()
	get_tree().paused = true
	%Close.grab_focus()

func close_help() -> void:
	if $Popup.visible:
		$Popup.hide()
		get_tree().paused = false

func _input(event: InputEvent) -> void:
	if $Popup.visible and event.is_action_pressed("cancel_work"):
		get_viewport().set_input_as_handled()
		close_help()

func _exit_tree() -> void:
	close_help()
