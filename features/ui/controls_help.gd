extends Control

signal save_and_exit_requested
signal save_and_title_requested
signal scale_changed

const UiScale := preload("res://features/ui/ui_scale.gd")
const Fonts := preload("res://features/ui/locale_fonts.gd")
const LANGUAGES := ["ko", "en", "ja", "zh_CN"]
const LANGUAGE_NAMES := ["한국어", "English", "日本語", "简体中文"]
const LANGUAGE_LABELS := ["한국어", "영어", "일본어", "중국어 간체"]
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(704, 448), Vector2i(960, 600), Vector2i(1024, 640), Vector2i(1280, 720),
	Vector2i(1408, 896), Vector2i(1600, 900), Vector2i(1920, 1080),
	Vector2i(2112, 1344), Vector2i(2560, 1440),
]
const DISPLAY_MODES := ["창 모드", "전체 화면"]
# 전체 음량은 기존 저장 키를 유지한다. 각 소리의 거리 감쇠와 페이드는 재생 노드가 담당한다.
const VOLUME_KEYS := {&"Master": "volume", &"Music": "music", &"Effects": "effects", &"Ambience": "ambience"}
@export var title_mode := false
# 저장된 언어를 읽기 전의 게임 시작 언어를 메인 화면과 농장에서 공유한다.
static var _startup_locale := TranslationServer.get_locale()
var _volume_sliders: Dictionary[StringName, HSlider] = {}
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
		elif _config.has_section_key("display", "resolution"):
			_restore_window_size()
		Fonts.apply(TranslationServer.get_locale())
	_setup_sound()
	_choices(%LanguageOptions, LANGUAGE_NAMES, _set_language)
	_choices(%DisplayOptions, DISPLAY_MODES, _set_display)
	%Resolution.get_popup().theme_type_variation = &"ResolutionList"
	%Resolution.get_popup().visibility_changed.connect(_fit_resolution_list, CONNECT_DEFERRED)
	%Resolution.item_selected.connect(_select_resolution)
	_choices(%ScaleOptions, UiScale.OPTIONS, _set_scale)
	_refresh_text()
	for tab in [%SettingsTab, %SoundTab, %HelpTab]:
		tab.pressed.connect(_show_page.bind(tab))
	%RestoreDefaults.pressed.connect(_set_reset_prompt.bind(true))
	%CancelReset.pressed.connect(_set_reset_prompt.bind(false))
	%ConfirmReset.pressed.connect(_restore_defaults)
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

func _set_reset_prompt(open: bool) -> void:
	_frame.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if open else Control.FOCUS_BEHAVIOR_INHERITED
	$Popup/ResetOverlay.visible = open
	if open:
		%CancelReset.grab_focus()
	else:
		%RestoreDefaults.grab_focus()

func _restore_defaults() -> void:
	if not $Popup/ResetOverlay.is_visible_in_tree():
		return
	_set_reset_prompt(false)
	# 설정만 한 번에 저장하고, 저장 실패 시 현재 화면과 음량을 그대로 둔다.
	var defaults := ConfigFile.new()
	defaults.parse(_config.encode_to_text())
	for key in ["language", "fullscreen", "resolution", "ui_scale"]:
		defaults.set_value("display", key, null)
	for key in VOLUME_KEYS.values():
		defaults.set_value("audio", key, null)
	if defaults.save(settings_path) != OK:
		show_save_status(tr("설정을 저장할 수 없습니다."))
		return
	_config = defaults
	_scale_index = 0
	TranslationServer.set_locale(_startup_locale)
	if _fullscreen():
		get_window().mode = Window.MODE_WINDOWED
	_restore_window_size.call_deferred()
	for bus in _volume_sliders:
		var slider := _volume_sliders[bus]
		slider.set_value_no_signal(100)
		_apply_volume(slider.value, bus, slider.get_parent().get_node("Percentage"))
	$Popup/Frame/SaveStatus.hide()
	_frame.size.y = _normal_height
	_refresh_text()
	_apply_scale()
	scale_changed.emit()

func _set_language(index: int) -> void:
	TranslationServer.set_locale(LANGUAGES[index])
	_store("display", "language", LANGUAGES[index])

func _fullscreen() -> bool:
	return get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]

# 기본 논리 화면보다 작은 창에서는 내장 팝업도 실제 보이는 영역 안으로 옮긴다.
func _fit_resolution_list() -> void:
	var popup: PopupMenu = %Resolution.get_popup()
	if not popup.visible or not popup.is_embedded():
		return
	var area := Rect2i(UiScale.safe_area(get_viewport(), get_window())).grow(-4)
	popup.position = popup.position.clamp(area.position, (area.end - popup.size).max(area.position))

func _window_limit() -> Vector2i:
	var window := get_window()
	var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
	if not usable.has_area():
		return RESOLUTIONS.back()
	var borders := (window.get_size_with_decorations() - window.size).max(Vector2i.ZERO)
	return usable.size - borders

func _window_presets(limit: Vector2i) -> Array[Vector2i]:
	var sizes: Array[Vector2i] = []
	for preset in RESOLUTIONS:
		if preset.x <= limit.x and preset.y <= limit.y:
			sizes.append(preset)
	return sizes

func _refresh_resolutions() -> void:
	var available := not OS.has_feature("web") and not _fullscreen()
	%ResolutionRow.visible = available
	%ResolutionRule.visible = available
	if not available:
		return
	var options: OptionButton = %Resolution
	var current := get_window().size
	options.clear()
	for preset in _window_presets(_window_limit()):
		options.add_item("%d × %d" % [preset.x, preset.y])
		options.set_item_metadata(options.item_count - 1, preset)
		if preset == current:
			options.select(options.item_count - 1)
	if options.item_count == 0 or options.get_selected_metadata() != current:
		# 창 테두리를 끌어 바꾼 크기는 표시만 하고 저장한 선택은 유지한다.
		options.add_item("%d × %d" % [current.x, current.y])
		options.select(options.item_count - 1)
		options.set_item_disabled(options.selected, true)

func _select_resolution(index: int) -> void:
	if _fullscreen() or OS.has_feature("web"):
		return
	var size_value: Variant = %Resolution.get_item_metadata(index)
	if size_value is Vector2i and size_value in RESOLUTIONS:
		_store("display", "resolution", size_value)
		_restore_window_size()

func _restore_window_size() -> void:
	if OS.has_feature("web") or _fullscreen():
		return
	var window := get_window()
	var initial := Vector2i(ProjectSettings.get_setting("display/window/size/window_width_override"),
			ProjectSettings.get_setting("display/window/size/window_height_override"))
	var saved: Variant = _config.get_value("display", "resolution", initial)
	var target: Vector2i = saved if saved is Vector2i and saved in RESOLUTIONS else initial
	if window.mode == Window.MODE_MAXIMIZED:
		window.mode = Window.MODE_WINDOWED
	var limit := _window_limit()
	if target.x > limit.x or target.y > limit.y:
		var sizes := _window_presets(limit)
		target = sizes.back() if not sizes.is_empty() else target.min(limit)
	if window.size != target:
		window.size = target
		window.move_to_center()
	_apply_scale.call_deferred()

func _set_display(index: int) -> void:
	var was_fullscreen := _fullscreen()
	get_window().mode = Window.MODE_FULLSCREEN if index else Window.MODE_WINDOWED
	%DisplayOptions.get_child(int(_fullscreen())).button_pressed = true
	if not OS.has_feature("web"):
		_store("display", "fullscreen", _fullscreen())
		if was_fullscreen and index == 0 and _config.has_section_key("display", "resolution"):
			_restore_window_size.call_deferred()
	_refresh_resolutions()

func _setup_sound() -> void:
	var rows := %SoundPanel.get_node("Rows")
	var master := rows.get_node("VolumeRow")
	var labels := {&"Master": "전체 음량", &"Music": "배경음", &"Effects": "효과음", &"Ambience": "환경음"}
	for bus in VOLUME_KEYS:
		var row := master
		if bus != &"Master":
			var rule := HSeparator.new()
			rule.theme_type_variation = &"RecipeDivider"
			rows.add_child(rule)
			row = master.duplicate(0)
			row.name = String(bus) + "Row"
			rows.add_child(row)
		var slider: HSlider = row.get_node("Volume")
		var percentage: Label = row.get_node("Percentage")
		row.get_node("Label").text = labels[bus]
		_volume_sliders[bus] = slider
		slider.accessibility_name = labels[bus]
		slider.value = clampi(int(_config.get_value("audio", VOLUME_KEYS[bus], 100)), 0, 100)
		_apply_volume(slider.value, bus, percentage)
		slider.value_changed.connect(_set_volume.bind(bus, percentage))

func _apply_volume(value: float, bus: StringName, percentage: Label) -> void:
	AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(bus), value / 100.0)
	percentage.text = "%d%%" % int(value)

func _set_volume(value: float, bus: StringName, percentage: Label) -> void:
	_apply_volume(value, bus, percentage)
	_store("audio", VOLUME_KEYS[bus], int(value))
	if bus == &"Effects" and value > 0 and not $EffectPreview.playing:
		$EffectPreview.play()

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
	UiScale.center($Popup/ResetOverlay/Confirm, screen, zoom)
	_refresh_resolutions()
	%AppliedScale.text = String.num(zoom * 100.0, 2).trim_suffix(".0") + "%"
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

func _show_page(tab: Button) -> void:
	%Preferences.visible = tab == %SettingsTab
	%SoundPanel.visible = tab == %SoundTab
	%Guide.visible = tab == %HelpTab
	tab.button_pressed = true
	tab.grab_focus()

func open_help(settings := false) -> void:
	if get_tree().paused or not is_visible_in_tree() or $Popup.visible:
		return
	$HelpButton.hide()
	$Popup/Frame/SaveStatus.hide()
	_frame.size.y = _normal_height
	$Popup.show()
	_show_page(%SettingsTab if settings else %HelpTab)
	_apply_scale()
	if not title_mode:
		# 재생 중인 곡과 환경음만 이어 두고 농장 시간과 작업은 멈춘다.
		get_tree().set_group(&"settings_audio", &"process_mode", Node.PROCESS_MODE_ALWAYS)
		get_tree().paused = true

func close_help() -> void:
	if $Popup.visible:
		if $Popup/ResetOverlay.visible:
			_set_reset_prompt(false)
		$Popup.hide()
		if not title_mode:
			$HelpButton.show()
			get_tree().paused = false
			get_tree().set_group(&"settings_audio", &"process_mode", Node.PROCESS_MODE_INHERIT)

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
	if $Popup/ResetOverlay.is_visible_in_tree():
		if event.is_action_pressed("cancel_work") or (event is InputEventKey and event.pressed and event.keycode == KEY_F1):
			get_viewport().set_input_as_handled()
			_set_reset_prompt(false)
		return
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
