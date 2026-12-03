extends Resource

@export var product: Resource
@export_range(1, 99) var yield_quantity := 1

@export_range(1, 10) var size_class := 1
