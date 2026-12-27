extends "res://tests/test_vine_crops.gd"

func run() -> void:
	await check_seasonal_crops({
		"garlic": ["winter", 1],
		"onion": ["winter", 1],
		"napa_cabbage": ["winter", 1],
		"winter_spinach": ["winter", 1],
		"seolhyang_strawberry": ["winter", 3],
	}, 9)
