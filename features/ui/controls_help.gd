extends Control

signal save_and_exit_requested

func open_help() -> void:
	if get_tree().paused or not is_visible_in_tree():
		return
	$HelpButton.hide()
	$Popup.show()
	get_tree().paused = true
	%Close.grab_focus()

func close_help() -> void:
	if $Popup.visible:
		$Popup.hide()
		$HelpButton.show()
		get_tree().paused = false

func show_save_status(message: String) -> void:
	$Popup/Frame/SaveStatus.text = message
	$Popup/Frame/SaveStatus.show()

func _on_save_and_exit_pressed() -> void:
	$Popup/Frame/SaveStatus.hide()
	save_and_exit_requested.emit()

func _input(event: InputEvent) -> void:
	if $Popup.visible and event.is_action_pressed("cancel_work"):
		get_viewport().set_input_as_handled()
		close_help()

func _exit_tree() -> void:
	close_help()
