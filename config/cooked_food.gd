extends "res://config/item_definition.gd"

@export var ingredient: String
@export var side_ingredient: String
@export_range(1, 300) var cook_seconds: int
@export var farming_level := 1
@export var foraging_level := 1

func unlocked(inventory: RefCounted) -> bool:
	return inventory.progression.level("foraging") >= foraging_level and inventory.progression.level("farming") >= farming_level

func materials() -> Dictionary:
	var items := {ingredient: 1}
	if not side_ingredient.is_empty():
		items[side_ingredient] = 1
	return items

func can_prepare(inventory: RefCounted) -> bool:
	return inventory.quantity(ingredient) > 0 and (side_ingredient.is_empty() or inventory.quantity(side_ingredient) > 0)
