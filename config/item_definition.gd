extends Resource

enum Kind { TOOL, SEED, SEEDLING, FERTILIZER, CROP }

@export var id: String
@export var display_name: String
@export var kind: Kind = Kind.TOOL
@export var icon: Texture2D
@export var held_texture: Texture2D
@export var work_texture: Texture2D
@export_range(1, 9999) var max_quantity: int = 1
@export var consumable: bool = false
@export var tilling_tool: Resource
