extends HBoxContainer

const Calendar := preload("res://game/game_calendar.gd")
const Icons := preload("res://features/ui/season_icons.gd")

var _calendar: Calendar
var _minute := -1
var _exact_time := ""
var _period := ""
var _hovered := false
var _clear := false
var _clock_face: StyleBoxFlat

func _ready() -> void:
	_clock_face = %Clock.get_theme_stylebox("panel").duplicate()
	%Clock.add_theme_stylebox_override("panel", _clock_face)
	%Clock.mouse_entered.connect(_set_hovered.bind(true))
	%Clock.mouse_exited.connect(_set_hovered.bind(false))
	%Clock.gui_input.connect(_clock_input)
	$Reveal.timeout.connect(_show_label)
	visibility_changed.connect(_reset_if_hidden)

func present(calendar: Calendar) -> void:
	_calendar = calendar
	%SeasonIcon.texture = Icons.TEXTURES[calendar.season_id]
	%Date.text = tr("%s %d일차") % [calendar.season, calendar.day]
	accessibility_name = %Date.text
	# 긴 번역에서 숫자로 전환해도 포인터 아래의 시계 폭은 그대로 유지한다.
	var font: Font = %Time.get_theme_font("font")
	var size_px: int = %Time.get_theme_font_size("font_size")
	var width := 38.0
	for period in ["아침", "낮", "오후", "저녁", "밤"]:
		width = maxf(width, font.get_string_size(tr(period), HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x)
	%Time.custom_minimum_size.x = ceilf(width)
	_minute = -1
	show_time()

func show_time() -> void:
	var minute := floori(_calendar.minute_of_day)
	if minute == _minute:
		return
	_minute = minute
	_exact_time = tr("%02d:%02d") % [minute / 60, minute % 60]
	accessibility_description = _exact_time
	_update_clock()

func _set_hovered(active: bool) -> void:
	_hovered = active
	_show_label()

func _clock_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		$Reveal.start()
		_show_label()
		%Clock.accept_event()

func _reset_if_hidden() -> void:
	if not is_visible_in_tree():
		$Reveal.stop()
		_set_hovered(false)

func _show_label() -> void:
	%Time.text = _exact_time if _hovered or not $Reveal.is_stopped() else _period

func _update_clock() -> void:
	var hour := _calendar.hour
	var phase := &"morning"
	_period = tr("아침")
	if hour >= 20:
		phase = &"night"
		_period = tr("밤")
	elif hour >= 18:
		phase = &"sunset"
		_period = tr("저녁")
	elif hour >= 10:
		phase = &"day"
		_period = tr("오후") if hour >= 15 else tr("낮")
	_show_label()
	_clock_face.bg_color = %Clock.get_theme_color(phase)
	%Moon.visible = _clear and phase == &"night"
	%WeatherIcon.visible = %WeatherIcon.texture != null and not %Moon.visible

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _calendar != null and is_node_ready():
		present(_calendar)

func show_weather(weather: Resource) -> void:
	%WeatherIcon.texture = weather.icon if weather != null else null
	_clear = weather != null and weather.id == &"clear"
	if _calendar != null:
		_update_clock()
