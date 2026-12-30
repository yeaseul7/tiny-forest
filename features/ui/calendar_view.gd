extends HBoxContainer

const Calendar := preload("res://game/game_calendar.gd")
const Icons := preload("res://features/ui/season_icons.gd")

var _calendar: Calendar
var _period := -1
var _clear := false
var _clock_face: StyleBoxFlat

func _ready() -> void:
	resized.connect(func(): pivot_offset.x = size.x)
	_clock_face = %Clock.get_theme_stylebox("panel").duplicate()
	%Clock.add_theme_stylebox_override("panel", _clock_face)

func present(calendar: Calendar) -> void:
	_calendar = calendar
	%SeasonIcon.texture = Icons.TEXTURES[calendar.season_id]
	%Date.text = tr("%s %d일차") % [calendar.season, calendar.day]
	%Term.text = "· " + calendar.term
	accessibility_name = %Date.text + " " + %Term.text
	# 시간대가 바뀌어도 날짜와 날씨 위치를 유지한다.
	var font: Font = %Time.get_theme_font("font")
	var size_px: int = %Time.get_theme_font_size("font_size")
	var width := 38.0
	for period in Calendar.PERIOD_LABELS:
		width = maxf(width, font.get_string_size(tr(period), HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x)
	%Time.custom_minimum_size.x = ceilf(width)
	_period = -1
	show_time()

func show_time() -> void:
	if _period != _calendar.period:
		_update_clock()

func _update_clock() -> void:
	_period = _calendar.period
	%Time.text = tr(Calendar.PERIOD_LABELS[_period])
	accessibility_description = %Time.text
	var phase := &"day"
	match _period:
		Calendar.Period.MORNING: phase = &"morning"
		Calendar.Period.EVENING: phase = &"sunset"
		Calendar.Period.NIGHT: phase = &"night"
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
