extends HBoxContainer

const DialogueWrap := preload("res://features/ui/dialogue_wrap.gd")

@export var label_style: StringName = &"MissionText"

func present(mission: Dictionary, value: int, complete: bool) -> void:
	name = mission.id
	var goal: int = mission.get("goal", 1)
	var caption := tr(mission.label)
	var locked: bool = mission.get("locked", false)
	if goal > 1 or (mission.has("required_recipe") and not locked):
		caption += "  %d/%d" % [value, goal]
	present_task(caption, complete)
	$Body/Goal.language = DialogueWrap.language()
	if locked:
		$Mark.text = ""
		$Mark/Lock.show()
		var hint := Label.new()
		hint.name = "Hint"
		hint.theme_type_variation = label_style
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.language = DialogueWrap.language()
		hint.text = tr(mission.lock_hint)
		hint.self_modulate.a = 0.8
		$Body.add_child(hint)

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
