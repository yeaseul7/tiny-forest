extends Button

var tooltip_item: Resource

func _make_custom_tooltip(title: String) -> Object:
	return preload("res://features/inventory/item_tooltip.gd").new(title, tooltip_item)
