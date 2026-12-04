extends Control

func _make_custom_tooltip(text: String) -> Object:
	var tip := RichTextLabel.new()
	tip.bbcode_enabled = true
	tip.fit_content = true
	tip.scroll_active = false
	tip.autowrap_mode = TextServer.AUTOWRAP_OFF
	tip.add_theme_font_override("normal_font", get_theme_font("font", &"TooltipLabel"))
	tip.add_theme_font_size_override("normal_font_size", get_theme_font_size("font_size", &"TooltipLabel"))
	tip.add_theme_color_override("default_color", get_theme_color("font_color", &"TooltipLabel"))
	var lines := text.split("\n", true, 1)
	tip.text = lines[0]
	if lines.size() > 1:
		tip.text += "\n" + preload("res://features/ui/season_icons.gd").inline_text(lines[1])
	return tip
