extends Resource

@export var product: Resource
@export_range(1, 99) var yield_quantity := 1

@export_range(1, 10) var size_class := 1

@export_range(0, 100) var twig_drop_percent := 60
@export var twig_drop_quantity := Vector2i(1, 2)
@export_range(1, 600) var shake_cooldown_seconds := 60
@export_range(1, 3600) var regrowth_seconds := 60
