extends Resource

@export_range(1, 100) var farm_width: int = 20
@export_range(1, 100) var farm_height: int = 12
@export var bed_size: Vector2i = Vector2i(3, 3)
@export_range(8, 64) var tile_size: int = 32
@export_range(0.5, 20.0) var tiles_per_second: float = 5.0
@export var bare_hands: Resource = preload("res://config/bare_hands.tres")
@export var inventory_settings: Resource = preload("res://config/initial_inventory.tres")
