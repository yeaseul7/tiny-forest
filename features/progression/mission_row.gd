extends HBoxContainer

func present(mission: Dictionary, value: int, complete: bool) -> void:
	name = mission.id
	var goal: int = mission.get("goal", 1)
	$Mark/Check.visible = complete
	$Goal.text = tr(mission.label)
	if goal > 1:
		$Goal.text += "  %d/%d" % [value, goal]
	if complete:
		$Goal.add_theme_color_override("font_color", Color("#516333"))
