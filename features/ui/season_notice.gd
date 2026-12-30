extends HBoxContainer

const Seasons := preload("res://config/season_catalog.gd")
const Icons := preload("res://features/ui/season_icons.gd")

var _fade: Tween

func present(season_id: String) -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	$Icon.texture = Icons.TEXTURES[season_id]
	$Name.text = Seasons.label_for(season_id)
	modulate.a = 0.0
	show()
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", 1.0, 0.25)
	_fade.tween_interval(1.25)
	_fade.tween_property(self, "modulate:a", 0.0, 0.5)
	_fade.tween_callback(hide)
