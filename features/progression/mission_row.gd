extends HBoxContainer

@export var label_style: StringName = &"MissionText"

func present(mission: Dictionary, value: int, complete: bool) -> void:
	name = mission.id
	var goal: int = mission.get("goal", 1)
	var caption := tr(mission.label)
	if goal > 1:
		caption += "  %d/%d" % [value, goal]
	present_task(caption, complete)

func present_task(caption: String, complete: bool) -> void:
	$Mark.theme_type_variation = label_style
	$Mark/Check.self_modulate = get_theme_color(&"check_tint", label_style)
	$Mark/Check.visible = complete
	$Body/Goal.theme_type_variation = label_style
	$Body/Goal.text = caption
	if complete:
		$Body/Goal.add_theme_color_override("font_color", get_theme_color(&"completed_font_color", label_style))
	else:
		$Body/Goal.remove_theme_color_override("font_color")

func show_reward(caption: String) -> void:
	$Body/Reward.visible = not caption.is_empty()
	$Body/Reward/Amount.text = caption
