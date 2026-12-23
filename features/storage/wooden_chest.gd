extends RefCounted

signal expanded

const Store = preload("res://features/inventory/stack_store.gd")
const ITEM := "wooden_chest"
var id: int
var cell: Vector2i
var facing: int
var store: Store

func _init(instance_id: int, position: Vector2i, capacity: int, limit: int, item_limits: Dictionary = {}, direction := 0) -> void:
	id = instance_id
	cell = position
	facing = direction
	store = Store.new(capacity, limit, 0, item_limits)
	store.storage_key = str(id)

func is_expanded() -> bool:
	return store.slots.size() == 24

func expand(inventory: RefCounted) -> bool:
	if store.slots.size() != 12 or not inventory.remove_item("chest_upgrade", 1):
		return false
	store.slots.resize(24)
	expanded.emit()
	return true

func snapshot() -> Dictionary:
	return {"id": id, "type": ITEM, "x": cell.x, "y": cell.y, "facing": facing, "capacity": store.slots.size(), "slots": store.slots.duplicate(true)}
