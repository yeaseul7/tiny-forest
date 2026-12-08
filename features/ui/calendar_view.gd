extends HBoxContainer

const Calendar := preload("res://game/game_calendar.gd")
const Icons := preload("res://features/ui/season_icons.gd")

var _calendar: Calendar

func present(calendar: Calendar) -> void:
	_calendar = calendar
	%SeasonIcon.texture = Icons.TEXTURES[calendar.season_id]
	%Date.text = tr("%s %d일차") % [calendar.season, calendar.day]
	accessibility_name = %Date.text

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _calendar != null and is_node_ready():
		present(_calendar)

func show_weather(weather: Resource) -> void:
	%WeatherIcon.texture = weather.icon if weather != null else null
	%WeatherIcon.visible = weather != null
