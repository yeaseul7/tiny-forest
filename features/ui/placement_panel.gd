extends CenterContainer

func present(item: Resource) -> void:
	visible = item != null
	if item != null:
		%Rotate.visible = item.placement.rotatable
