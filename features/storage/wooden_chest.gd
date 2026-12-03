extends RefCounted

const Store = preload("res://features/inventory/stack_store.gd")
const ITEM := "wooden_chest"
var id: int
var cell: Vector2i
var store: Store

func _init(instance_id: int, position: Vector2i, capacity: int, limit: int) -> void:
	id = instance_id
	cell = position
	store = Store.new(capacity, limit)

func snapshot() -> Dictionary:
	return {"id": id, "type": ITEM, "x": cell.x, "y": cell.y, "capacity": store.slots.size(), "slots": store.slots.duplicate(true)}
