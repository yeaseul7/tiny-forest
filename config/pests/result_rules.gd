extends Resource

@export_range(1, 100) var good_percent := 50
@export_range(1, 100) var great_percent := 80
@export_range(1, 100) var perfect_percent := 100
@export var reward_item: Resource
@export_range(1, 99) var reward_quantity := 1

func grade(caught: int, total: int) -> String:
	if total == 0:
		return "FAIL"
	var score := caught * 100
	if score >= total * perfect_percent:
		return "PERFECT"
	if score >= total * great_percent:
		return "GREAT"
	if score >= total * good_percent:
		return "GOOD"
	return "FAIL"
