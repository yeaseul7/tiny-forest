extends Control

signal save_and_exit_requested

const UiScale := preload("res://features/ui/ui_scale.gd")
@onready var scale_options: OptionButton = %ScaleOptions
var _scale_index := 0

func _ready() -> void:
	var config := ConfigFile.new()
	if config.load(UiScale.SETTINGS_PATH) == OK:
		_scale_index = clampi(int(config.get_value("display", "ui_scale", 0)), 0, UiScale.OPTIONS.size() - 1)
	_present_scale_options()
	_present_bindings()
	scale_options.item_selected.connect(_set_scale)
	get_viewport().size_changed.connect(_apply_scale, CONNECT_DEFERRED)
	if get_window() != get_viewport():
		get_window().size_changed.connect(_apply_scale, CONNECT_DEFERRED)
	_apply_scale.call_deferred()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_present_scale_options()
		_present_bindings()

func _present_bindings() -> void:
	var table := $Popup/Frame/Bindings
	for child in table.get_children():
		table.remove_child(child)
		child.queue_free()
	var keys := tr($Popup/Frame/Keys.text).split("\n")
	var actions := tr($Popup/Frame/Actions.text).split("\n")
	for i in mini(keys.size(), actions.size()):
		var key := Label.new()
		key.text = keys[i]
		key.theme_type_variation = &"QuickKey"
		key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		table.add_child(key)
		var action := Label.new()
		action.text = actions[i]
		table.add_child(action)

func _present_scale_options() -> void:
	scale_options.clear()
	for option: String in UiScale.OPTIONS:
		scale_options.add_item(tr(option))
	scale_options.select(_scale_index)

func _set_scale(index: int) -> void:
	_scale_index = index
	var config := ConfigFile.new()
	config.load(UiScale.SETTINGS_PATH)
	config.set_value("display", "ui_scale", index)
	if config.save(UiScale.SETTINGS_PATH) != OK:
		show_save_status(tr("설정을 저장할 수 없습니다."))
	_apply_scale()

func _apply_scale() -> void:
	if not is_inside_tree() or get_window() == null:
		return
	var screen := UiScale.safe_area(get_viewport(), get_window())
	if not screen.has_area():
		return
	var zoom := UiScale.factor(_scale_index, screen)
	var hud := get_parent()
	hud.get_node("Inventory").set_ui_scale(zoom)
	var shop := hud.get_node("SeedShop")
	shop.ui_scale = zoom
	shop._fit_dialogue()
	var greeting := hud.get_parent().get_node_or_null("FirstGreeting")
	if greeting != null:
		greeting.ui_scale = zoom
		if greeting.visible:
			greeting._fit_dialogue()
	for panel: Control in [$Popup/Frame, hud.get_node("Workbench/Frame"), hud.get_node("Cooking/Menu"), hud.get_node("Cooking/Frame"), hud.get_node("Storage/Frame"), shop.get_node("%Trade")]:
		UiScale.center(panel, screen, zoom)
	var calendar: Control = hud.get_node("Calendar")
	for control: Control in [$HelpButton, calendar]:
		control.pivot_offset = Vector2(control.size.x, 0)
		control.scale = Vector2.ONE * zoom
	calendar.position.x = floorf($HelpButton.get_global_rect().position.x) - 6.0 - calendar.size.x

func open_help() -> void:
	if get_tree().paused or not is_visible_in_tree():
		return
	$HelpButton.hide()
	$Popup.show()
	_apply_scale()
	get_tree().paused = true
	%Close.grab_focus()

func close_help() -> void:
	if $Popup.visible:
		$Popup.hide()
		$HelpButton.show()
		get_tree().paused = false

func show_web_notice() -> void:
	$Popup/Frame/SaveAndExit.hide()
	$Popup/Frame/WebNotice.show()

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
