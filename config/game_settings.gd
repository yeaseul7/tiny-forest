extends Resource

@export_range(1, 512) var farm_width: int = 64
@export_range(1, 512) var farm_height: int = 64
@export var world_layout: Resource = preload("res://config/default_world_layout.tres")
@export var world_seed: int = 57319
@export var bed_size: Vector2i = Vector2i(3, 3)
@export_range(8, 64) var tile_size: int = 32
@export_range(0.5, 20.0) var tiles_per_second: float = 5.0
@export var bare_hands: Resource = preload("res://config/bare_hands.tres")
@export var inventory_settings: Resource = preload("res://config/initial_inventory.tres")
