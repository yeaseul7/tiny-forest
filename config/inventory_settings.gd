extends Resource

const RarityRules = preload("res://config/crops/rarity_rules.gd")
@export var rarity: RarityRules = preload("res://config/crops/default_rarity.tres")
@export_range(1, 120) var chest_slots := 12
@export_range(1, 999) var stack_limit := 50
@export var items: Array[Resource] = []
@export var initial_quantities: Dictionary = {"spinach_seed": 5, "watering_can": 1}
@export var initial_slots: Array[String] = ["", "", "spinach_seed", "watering_can", "", "", "", "", "", ""]
@export_range(0, 9) var initial_selected_slot: int = 0
@export_range(0, 99999999) var initial_money: int = 0

func crops_by_produce() -> Dictionary[String, Resource]:
	var crops: Dictionary[String, Resource] = {}
	for item in items:
		var crop: Resource = item.crop
		if crop != null:
			crops[crop.id] = crop
			if not crop.rare_id.is_empty():
				crops[crop.rare_id] = crop
	return crops
