extends "res://config/item_definition.gd"

@export var world_texture: Texture2D
@export var season: String
@export var habitat: StringName
@export var picked_texture: Texture2D

@export_range(1, 10) var required_gather_level := 1

func can_gather(progression: RefCounted) -> bool:
	return progression.level("foraging") >= required_gather_level
