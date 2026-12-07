extends HBoxContainer

@export var action: StringName
@export var caption: String
@export var icon: Texture2D
@export var mouse_alternative := false

func _ready() -> void:
	$Icon.texture = icon
	$Icon.visible = icon != null
	$Or.visible = mouse_alternative
	var binding := InputMap.action_get_events(action)
	for event in binding:
		if event is InputEventKey:
			var code: Key = event.physical_keycode if event.physical_keycode else event.keycode
			$Key.text = "ESC" if code == KEY_ESCAPE else OS.get_keycode_string(code)
			$Key.custom_minimum_size.x = maxf(19, $Key.get_minimum_size().x + 6)
			break
	_localize()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_localize()

func _localize() -> void:
	$Caption.visible = not caption.is_empty()
	if $Caption.visible:
		$Caption.text = tr(caption, "placement_command") if action == &"use_tool" else tr(caption)
