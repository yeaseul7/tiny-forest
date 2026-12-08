extends NinePatchRect

var full_title := ""
var rank_text := ""

func _ready() -> void:
	resized.connect(_fit_title)

func present(skill: Resource, level: int, done: int, total: int, npc_requests: bool) -> void:
	var at_cap: bool = level >= skill.level_cap
	custom_minimum_size.y = 64 if total > 0 else (54 if at_cap else 40)
	$Summary.offset_top = 43 if total > 0 else 30
	$Summary.offset_bottom = $Summary.offset_top + 15
	$Icon.texture = skill.icon
	rank_text = "Lv.%d" % level
	full_title = "%s  %s" % [tr(skill.title), rank_text]
	accessibility_name = full_title
	_fit_title()
	$Gauge.visible = total > 0
	$Gauge.max_value = maxi(1, total)
	$Gauge.value = done
	if total:
		var caption := tr("의뢰 %d / %d") if npc_requests else tr("목표 %d / %d")
		$Summary.text = caption % [done, total]
	else:
		$Summary.text = "MAX" if at_cap else ""

func _fit_title() -> void:
	var label: Label = $Title
	var width := size.x - label.offset_left + label.offset_right
	var font := label.get_theme_font("font")
	var text_width := font.get_string_size(full_title, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
	label.text = full_title if text_width <= width else rank_text
