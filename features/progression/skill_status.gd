extends NinePatchRect

# 보상 페이지를 넘겨도 게이지에는 현재 레벨 구간만 표시한다.
func present(progress: RefCounted, skill: Resource, level: int) -> void:
	var at_cap: bool = level >= skill.level_cap
	$Icon.texture = skill.icon
	$Title.text = "Lv.%d" % level
	$NextRank.text = "MAX" if at_cap else "Lv.%d" % (level + 1)
	$Lock.visible = not at_cap
	accessibility_name = "%s %s" % [tr(skill.title), $Title.text]
	var thresholds: PackedInt32Array = skill.xp_thresholds
	$Gauge.ratio = 1.0 if at_cap else clampf(inverse_lerp(thresholds[level - 1], thresholds[level], progress.xp.get(skill.id, 0)), 0.0, 1.0)
