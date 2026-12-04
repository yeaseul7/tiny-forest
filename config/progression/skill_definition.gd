extends Resource

@export var id: String
@export var title: String
@export var icon: Texture2D
@export var requirements: PackedInt32Array
@export var action_xp: Dictionary[String, int]

@export_range(1, 10) var level_cap := 2

func level_for_xp(xp: int) -> int:
	var current := 1
	for required: int in requirements:
		if current >= level_cap or xp < required:
			break
		xp -= required
		current += 1
	return current
