extends Control

signal save_and_exit_requested
signal save_and_title_requested
signal scale_changed

const UiScale := preload("res://features/ui/ui_scale.gd")
const Fonts := preload("res://features/ui/locale_fonts.gd")
const LANGUAGES := ["ko", "en", "ja", "zh_CN"]
const LANGUAGE_NAMES := ["한국어", "English", "日本語", "简体中文"]
const LANGUAGE_LABELS := ["한국어", "영어", "일본어", "중국어 간체"]
const DISPLAY_MODES := ["창 모드", "전체 화면"]
@export var title_mode := false
var settings_path := UiScale.SETTINGS_PATH
var _scale_index := 0
var _config := ConfigFile.new()
@onready var _frame := $Popup/Frame as NinePatchRect
@onready var _normal_height := _frame.size.y

func _ready() -> void:
	%MenuHeader.get_node("%Title").text = "메뉴"
	var close: Button = %MenuHeader.get_node("%Close")
	close.accessibility_name = "닫기"
	close.tooltip_text = "닫기 (Esc)"
	close.pressed.connect(close_help)
	_config.load(settings_path)
	_scale_index = clampi(int(_config.get_value("display", "ui_scale", 0)), 0, UiScale.OPTIONS.size() - 1)
	$HelpButton.visible = not title_mode
	%Back.visible = title_mode
	%SaveAndTitle.visible = not title_mode
	$Popup/Frame/SaveAndExit.visible = not title_mode
	if title_mode:
		var saved_locale := String(_config.get_value("display", "language", ""))
		if saved_locale in LANGUAGES:
			TranslationServer.set_locale(saved_locale)
		if not OS.has_feature("web") and _config.get_value("display", "fullscreen", false):
			get_window().mode = Window.MODE_FULLSCREEN
		Fonts.apply(TranslationServer.get_locale())
	%Volume.value = clampi(int(_config.get_value("audio", "volume", 100)), 0, 100)
	_apply_volume(%Volume.value)
	_choices(%LanguageOptions, LANGUAGE_NAMES, _set_language)
	_choices(%DisplayOptions, DISPLAY_MODES, _set_display)
	_choices(%ScaleOptions, UiScale.OPTIONS, _set_scale)
	_refresh_text()
	%Volume.value_changed.connect(_set_volume)
	%HelpTab.pressed.connect(_show_page.bind(false))
	%SettingsTab.pressed.connect(_show_page.bind(true))
	%SaveAndTitle.pressed.connect(save_and_title_requested.emit)
	get_viewport().size_changed.connect(_apply_scale, CONNECT_DEFERRED)
	if get_window() != get_viewport():
		get_window().size_changed.connect(_apply_scale, CONNECT_DEFERRED)
	_apply_scale.call_deferred()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and %LanguageOptions.get_child_count() > 0:
		Fonts.apply(TranslationServer.get_locale())
		_refresh_text()

func _refresh_text() -> void:
	var language := TranslationServer.get_locale().get_slice("_", 0)
	var index := LANGUAGES.find("zh_CN" if language == "zh" else language)
	for i in LANGUAGES.size():
		%LanguageOptions.get_child(i).tooltip_text = tr(LANGUAGE_LABELS[i])
	%LanguageOptions.get_child(maxi(0, index)).button_pressed = true
	%ScaleOptions.get_child(_scale_index).button_pressed = true
	_present_bindings()

func _choices(row: HBoxContainer, labels: Array, select: Callable) -> void:
	var group := ButtonGroup.new()
	for i in labels.size():
		var button := Button.new()
		button.theme_type_variation = &"CraftTab"
		button.custom_minimum_size.y = 20
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		button.toggle_mode = true
		button.button_group = group
		button.text = labels[i]
		if row == %LanguageOptions:
			# 언어 선택지는 현재 언어를 읽을 수 없어도 알아볼 수 있게 표시한다.
			button.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
			button.add_theme_font_override("font", Fonts.FAMILIES[LANGUAGES[i].get_slice("_", 0)].front())
		button.pressed.connect(select.bind(i))
		row.add_child(button)

func _present_bindings() -> void:
	for table in [%BasicKeys, %LifeKeys]:
		for child in table.get_children():
			table.remove_child(child)
			child.queue_free()
	var keys := tr($Popup/Frame/Keys.text).split("\n")
	var actions := tr($Popup/Frame/Actions.text).split("\n")
	for i in mini(keys.size(), actions.size()):
		_binding(%BasicKeys if i < 6 else %LifeKeys, keys[i], actions[i])
	_binding(%LifeKeys, "E", tr("시설 사용 · 선물"))
	_binding(%LifeKeys, "Shift+E", tr("설치물 회수"))
	_binding(%LifeKeys, "R", tr("앉기 · 설치물 회전"))
	_binding(%LifeKeys, "F", tr("모닥불 옆에서 휴식"))

func _binding(table: GridContainer, key: String, action: String) -> void:
	var cap := Label.new()
	cap.text = key
	cap.theme_type_variation = &"QuickKey"
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	table.add_child(cap)
	cap.custom_minimum_size = Vector2(maxf(56, cap.get_minimum_size().x + 8), 16)
	var label := Label.new()
	label.text = action
	table.add_child(label)

func _store(section: String, key: String, value: Variant) -> void:
	_config.set_value(section, key, value)
	if _config.save(settings_path) != OK:
		show_save_status(tr("설정을 저장할 수 없습니다."))

func _set_language(index: int) -> void:
	TranslationServer.set_locale(LANGUAGES[index])
	_store("display", "language", LANGUAGES[index])

func _fullscreen() -> bool:
	return get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]

func _set_display(index: int) -> void:
	get_window().mode = Window.MODE_FULLSCREEN if index else Window.MODE_WINDOWED
	%DisplayOptions.get_child(int(_fullscreen())).button_pressed = true
	if not OS.has_feature("web"):
		_store("display", "fullscreen", _fullscreen())

func _apply_volume(value: float) -> void:
	AudioServer.set_bus_volume_linear(0, value / 100.0)
	%Percentage.text = "%d%%" % int(value)

func _set_volume(value: float) -> void:
	_apply_volume(value)
	_store("audio", "volume", int(value))

func _set_scale(index: int) -> void:
	_scale_index = index
	_store("display", "ui_scale", index)
	_apply_scale()
	scale_changed.emit()

func ui_zoom(screen: Rect2) -> float:
	return UiScale.factor(_scale_index, screen)

func _apply_scale() -> void:
	if not is_inside_tree() or get_window() == null:
		return
	var screen := UiScale.safe_area(get_viewport(), get_window())
	if not screen.has_area():
		return
	var zoom := ui_zoom(screen)
	UiScale.center(_frame, screen, zoom)
	%DisplayOptions.get_child(int(_fullscreen())).button_pressed = true
	if title_mode:
		return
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
	for panel: Control in [hud.get_node("Workbench/Frame"), hud.get_node("Cooking/Menu"), hud.get_node("Storage/Frame"), shop.get_node("%Trade")]:
		UiScale.center(panel, screen, zoom)
	var calendar: Control = hud.get_node("Calendar")
	for control: Control in [$HelpButton, calendar]:
		control.pivot_offset = Vector2(control.size.x, 0)
		control.scale = Vector2.ONE * zoom
	calendar.position.x = floorf($HelpButton.get_global_rect().position.x) - 6.0 - calendar.size.x

func _show_page(settings: bool) -> void:
	%Preferences.visible = settings
	%Guide.visible = not settings
	var tab: Button = %SettingsTab if settings else %HelpTab
	tab.button_pressed = true
	tab.grab_focus()

func open_help(settings := false) -> void:
	if get_tree().paused or not is_visible_in_tree() or $Popup.visible:
		return
	$HelpButton.hide()
	$Popup/Frame/SaveStatus.hide()
	_frame.size.y = _normal_height
	$Popup.show()
	_show_page(settings)
	_apply_scale()
	if not title_mode:
		get_tree().paused = true

func close_help() -> void:
	if $Popup.visible:
		$Popup.hide()
		if not title_mode:
			$HelpButton.show()
			get_tree().paused = false

func show_web_notice() -> void:
	$Popup/Frame/SaveAndExit.hide()
	%SaveAndTitle.hide()
	$Popup/Frame/WebNotice.show()
	%Back.position.x = _frame.size.x - 18 - %Back.size.x
	%Back.show()

func show_save_status(message: String) -> void:
	var status := $Popup/Frame/SaveStatus as Label
	status.text = message
	status.show()
	_frame.size.y = status.get_rect().end.y + 14
	_apply_scale()

func _on_save_and_exit_pressed() -> void:
	save_and_exit_requested.emit()

func _input(event: InputEvent) -> void:
	if $Popup.visible and event.is_action_pressed("cancel_work"):
		get_viewport().set_input_as_handled()
		close_help()
	elif not title_mode and is_visible_in_tree() and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
		get_viewport().set_input_as_handled()
		if $Popup.visible:
			close_help()
		else:
			open_help()

func _exit_tree() -> void:
	close_help()
