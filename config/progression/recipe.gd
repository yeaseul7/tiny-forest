extends Resource

@export var id: String
@export var product: Resource
@export_range(1, 99) var output_count := 1
@export var available := true
@export var category: String
@export_range(0, 9999) var batch_limit := 0
@export var skill: String
@export_range(1, 10) var required_level := 1
@export var price: int
@export var initial: bool
@export var auto_learn: bool
@export var materials: Dictionary[String, int]
@export_range(0.1, 60.0) var seconds := 2.0
@export var icon: Texture2D
@export var description: String
