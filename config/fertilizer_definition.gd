extends "res://config/item_definition.gd"

@export var grade: String
@export_range(1, 99) var time_reduction_percent: int = 10

@export_range(0, 100) var rare_percent: int = 15

func reduction_text() -> String:
	return "%d%%" % time_reduction_percent
