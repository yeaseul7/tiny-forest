extends HBoxContainer

const Calendar := preload("res://game/game_calendar.gd")
const Icons := preload("res://features/ui/season_icons.gd")

var _calendar: Calendar
var _time_slot := -1
var _clear := false
var _clock_face: StyleBoxFlat

func _ready() -> void:
	_clock_face = %Clock.get_theme_stylebox("panel").duplicate()
	%Clock.add_theme_stylebox_override("panel", _clock_face)

func present(calendar: Calendar) -> void:
	_calendar = calendar
	%SeasonIcon.texture = Icons.TEXTURES[calendar.season_id]
	%Date.text = tr("%s %d일차") % [calendar.season, calendar.day]
	accessibility_name = %Date.text
	_time_slot = -1
	show_time()

func show_time() -> void:
	var slot := floori(_calendar.minute_of_day / 10.0)
	if slot == _time_slot:
		return
	_time_slot = slot
	%Time.text = tr("%02d:%02d") % [slot / 6, slot % 6 * 10]
	accessibility_description = %Time.text
	_update_clock()

func _update_clock() -> void:
	var hour := _calendar.hour
	var phase := &"morning"
	if hour >= 20:
		phase = &"night"
	elif hour >= 18:
		phase = &"sunset"
	elif hour >= 10:
		phase = &"day"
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
