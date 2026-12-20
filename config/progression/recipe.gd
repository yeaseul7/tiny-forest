extends Resource

@export var id: String
@export var product: Resource
@export_range(1, 99) var output_count := 1
@export var available := true
@export var category: String
@export_range(0, 9999) var batch_limit := 0
@export var skill: String
@export_range(1, 10) var required_level := 1
@export var duration_seconds := 2.0
@export var price: int
@export var initial: bool
@export var learn_on_level := false
@export var learning_hint: String
@export var listed_in_shop := true
@export var materials: Dictionary[String, int]
@export var icon: Texture2D
@export var description: String
