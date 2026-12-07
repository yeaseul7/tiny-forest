extends RefCounted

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

func snapshot() -> Dictionary:
	return {"id": id, "type": ITEM, "x": cell.x, "y": cell.y, "facing": facing, "capacity": store.slots.size(), "slots": store.slots.duplicate(true)}
