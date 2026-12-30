extends HBoxContainer

@export var action: StringName
@export var caption: String
@export var caption_context: StringName
@export var icon: Texture2D
@export var icon_color := Color.WHITE
@export var mouse_alternative := false
@export var key_width := 22

func _ready() -> void:
	_refresh()

func present(binding: StringName, command: String, with_click: bool) -> void:
	action = binding
	caption = command
	mouse_alternative = with_click
	icon = preload("res://assets/ui/placement_mouse.png") if with_click else null
	_refresh()

func _refresh() -> void:
	$Icon.texture = icon
	$Icon.self_modulate = icon_color
	$Icon.visible = icon != null
	$Key.hide()
	for event in InputMap.action_get_events(action) if not action.is_empty() else []:
		if event is InputEventKey:
			var code: Key = event.physical_keycode if event.physical_keycode else event.keycode
			$Key.text = "ESC" if code == KEY_ESCAPE else OS.get_keycode_string(code)
			$Key.custom_minimum_size.x = maxf(key_width, $Key.get_minimum_size().x + 6)
			$Key.show()
			break
	$Or.visible = mouse_alternative and $Key.visible
	_localize()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_localize()

func _localize() -> void:
	$Caption.visible = not caption.is_empty()
	if $Caption.visible:
		$Caption.text = tr(caption, caption_context)
