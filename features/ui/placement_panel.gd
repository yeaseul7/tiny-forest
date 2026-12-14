extends CenterContainer

func present(item: Resource) -> void:
	visible = item != null
	if not visible:
		return
	var rotates: bool = item.placement.rotatable
	%Rotate.visible = rotates
	%RotateDivider.visible = rotates
	$Plaque.custom_minimum_size = Vector2(322 if rotates else 236, 29)
	$Plaque.tooltip_text = tr("밭 밖의 잔디나 흙길에서 빈 두 칸을 선택하세요.") if item.id == "workbench" else ""
