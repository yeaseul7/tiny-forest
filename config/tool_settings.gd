extends Resource

@export var tool_name: String = "호미"
@export_range(0.1, 30.0, 0.1) var work_duration: float = 1.5
@export var work_range: Vector2i = Vector2i.ONE
@export var animation_prefix: StringName = &"hoe"
@export var supported_actions: PackedStringArray = PackedStringArray(["till"])
